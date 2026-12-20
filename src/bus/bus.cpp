#include "bus/bus.h"

#include <dirent.h>
#include <poll.h>
#include <sys/epoll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cerrno>
#include <cstdlib>
#include <cstring>

#include "base/log.h"

namespace wb {
namespace bus {

std::string default_runtime_dir() {
  if (const char* dir = getenv("WB_RUNTIME_DIR"); dir && *dir) return dir;
  if (const char* xdg = getenv("XDG_RUNTIME_DIR"); xdg && *xdg) return std::string(xdg) + "/wb";
  return "/tmp/wb-" + std::to_string(getuid());
}

std::string socket_path(const std::string& runtime_dir, const std::string& character) {
  std::string name;
  for (char c : character)
    name.push_back(c >= 'A' && c <= 'Z' ? static_cast<char>(c - 'A' + 'a') : c);
  return runtime_dir + "/" + name + ".sock";
}

}  // namespace bus

namespace {

bool make_address(const std::string& path, sockaddr_un* addr, socklen_t* len) {
  if (path.size() >= sizeof addr->sun_path) return false;
  std::memset(addr, 0, sizeof *addr);
  addr->sun_family = AF_UNIX;
  std::memcpy(addr->sun_path, path.data(), path.size());
  *len = static_cast<socklen_t>(offsetof(sockaddr_un, sun_path) + path.size() + 1);
  return true;
}

size_t encode(uint8_t* out, uint16_t kind, uint16_t flags, uint32_t seq, uint64_t guid,
              ByteView body) {
  if (body.size() > bus::kMaxDatagram - bus::kHeaderSize) return 0;
  std::memcpy(out, &bus::kMagic, 4);
  std::memcpy(out + 4, &kind, 2);
  std::memcpy(out + 6, &flags, 2);
  std::memcpy(out + 8, &seq, 4);
  std::memcpy(out + 12, &guid, 8);
  if (!body.empty()) std::memcpy(out + bus::kHeaderSize, body.data(), body.size());
  return bus::kHeaderSize + body.size();
}

bool decode(const uint8_t* data, size_t n, bus::Message* m) {
  uint32_t magic;
  if (n < bus::kHeaderSize) return false;
  std::memcpy(&magic, data, 4);
  if (magic != bus::kMagic) return false;
  std::memcpy(&m->kind, data + 4, 2);
  std::memcpy(&m->flags, data + 6, 2);
  std::memcpy(&m->seq, data + 8, 4);
  std::memcpy(&m->sender_guid, data + 12, 8);
  m->body = {data + bus::kHeaderSize, n - bus::kHeaderSize};
  return true;
}

// A socket file nobody is bound to refuses connections.
bool is_stale(const sockaddr_un& addr, socklen_t len) {
  int probe = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
  if (probe < 0) return false;
  bool stale = connect(probe, reinterpret_cast<const sockaddr*>(&addr), len) != 0 &&
               errno == ECONNREFUSED;
  close(probe);
  return stale;
}

}  // namespace

bool Bus::open(const std::string& runtime_dir, const std::string& character, Handler handler,
               std::string* error) {
  close();
  mkdir(runtime_dir.c_str(), 0700);
  std::string path = bus::socket_path(runtime_dir, character);
  sockaddr_un addr{};
  socklen_t len = 0;
  if (!make_address(path, &addr, &len)) {
    *error = "runtime path too long: " + path;
    return false;
  }
  struct stat st {};
  if (lstat(path.c_str(), &st) == 0) {
    if (!is_stale(addr, len)) {
      *error = character + " is already running (" + path + ")";
      return false;
    }
    unlink(path.c_str());
  }
  int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
  if (fd < 0 || bind(fd, reinterpret_cast<const sockaddr*>(&addr), len) != 0) {
    *error = "bind " + path + ": " + strerror(errno);
    if (fd >= 0) ::close(fd);
    return false;
  }
  chmod(path.c_str(), 0600);
  fd_ = fd;
  dir_ = runtime_dir;
  path_ = path;
  handler_ = std::move(handler);
  loop_.add(fd_, EPOLLIN, [this](uint32_t) { on_readable(); });
  return true;
}

void Bus::close() {
  if (fd_ < 0) return;
  loop_.remove(fd_);
  ::close(fd_);
  unlink(path_.c_str());
  fd_ = -1;
}

void Bus::on_readable() {
  uint8_t buf[bus::kMaxDatagram];
  // Bounded batch so a chatty peer cannot monopolise the loop.
  for (int i = 0; i < 64 && fd_ >= 0; ++i) {
    sockaddr_un from{};
    socklen_t from_len = sizeof from;
    ssize_t n = recvfrom(fd_, buf, sizeof buf, 0, reinterpret_cast<sockaddr*>(&from), &from_len);
    if (n < 0) return;
    bus::Message message;
    if (!decode(buf, static_cast<size_t>(n), &message)) continue;
    if (from_len > offsetof(sockaddr_un, sun_path) && from.sun_path[0] != '\0')
      message.from.assign(from.sun_path,
                          strnlen(from.sun_path, from_len - offsetof(sockaddr_un, sun_path)));
    if (handler_) handler_(message, from, from_len);
  }
}

bool Bus::reply(const sockaddr_un& to, socklen_t to_len, uint16_t kind, uint16_t flags,
                uint32_t seq, uint64_t sender_guid, ByteView body) {
  if (fd_ < 0 || to_len <= sizeof(sa_family_t)) return false;
  uint8_t buf[bus::kMaxDatagram];
  size_t n = encode(buf, kind, flags, seq, sender_guid, body);
  // Non-blocking: a peer with a full queue loses the datagram rather than
  // stalling this character.
  return n && sendto(fd_, buf, n, MSG_NOSIGNAL, reinterpret_cast<const sockaddr*>(&to), to_len) ==
                  static_cast<ssize_t>(n);
}

bool Bus::send_to_path(const std::string& path, uint16_t kind, uint16_t flags, uint32_t seq,
                       uint64_t sender_guid, ByteView body) {
  sockaddr_un addr{};
  socklen_t len = 0;
  if (!make_address(path, &addr, &len)) return false;
  if (reply(addr, len, kind, flags, seq, sender_guid, body)) return true;
  if (errno == ECONNREFUSED) unlink(path.c_str());  // Its owner is gone.
  return false;
}

std::vector<std::string> Bus::list_peer_paths() const {
  std::vector<std::string> out;
  DIR* dir = opendir(dir_.c_str());
  if (!dir) return out;
  while (dirent* entry = readdir(dir)) {
    std::string_view name = entry->d_name;
    if (!name.ends_with(".sock")) continue;
    std::string path = dir_ + "/" + std::string(name);
    if (path != path_) out.push_back(std::move(path));
  }
  closedir(dir);
  return out;
}

bool bus_ctl(const std::string& socket_path, const std::string& command, int timeout_ms,
             std::string* reply, std::string* error) {
  sockaddr_un to{};
  socklen_t to_len = 0;
  if (!make_address(socket_path, &to, &to_len)) {
    *error = "socket path too long";
    return false;
  }
  int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
  // Autobind to an abstract address so the character can answer without this
  // tool leaving a file behind.
  sockaddr_un self{};
  self.sun_family = AF_UNIX;
  if (fd < 0 || bind(fd, reinterpret_cast<const sockaddr*>(&self), sizeof(sa_family_t)) != 0) {
    *error = std::string("socket: ") + strerror(errno);
    if (fd >= 0) close(fd);
    return false;
  }
  uint8_t buf[bus::kMaxDatagram];
  size_t n = encode(buf, bus::kCtlRequest, 0, 1, 0, view(command));
  if (!n || sendto(fd, buf, n, 0, reinterpret_cast<const sockaddr*>(&to), to_len) < 0) {
    *error = errno == ECONNREFUSED || errno == ENOENT ? "not running"
                                                      : std::string("send: ") + strerror(errno);
    close(fd);
    return false;
  }
  pollfd pfd{fd, POLLIN, 0};
  bool ok = false;
  if (poll(&pfd, 1, timeout_ms) == 1) {
    ssize_t got = recv(fd, buf, sizeof buf, 0);
    bus::Message message;
    if (got > 0 && decode(buf, static_cast<size_t>(got), &message) &&
        message.kind == bus::kCtlReply) {
      reply->assign(reinterpret_cast<const char*>(message.body.data()), message.body.size());
      ok = true;
    }
  }
  if (!ok) *error = "no reply";
  close(fd);
  return ok;
}

}  // namespace wb
