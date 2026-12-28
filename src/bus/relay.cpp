#include "bus/relay.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#include <deque>
#include <map>
#include <set>
#include <string>
#include <vector>

#include "base/log.h"
#include "bus/bus.h"

namespace wb {
namespace {

// Frames on the pipe: u32 length of the rest, a letter, then its fields, each string with a u8 length before it.
//   L  names, one a line            everyone who runs on my side; sent when it changes
//   D  to, from, datagram           for a character on your side. from: a name, or \0 and the raw address of a program
//   R  address, from, datagram      a character's answer to such a program on your side, or its pictures for a camera
//   G  address                      that program is gone
constexpr size_t kMaxFrame = bus::kMaxDatagram + 1024, kMaxQueued = 16 << 20, kMaxNames = 4 << 20;
constexpr int kClientIdleS = 120;

volatile sig_atomic_t stop = 0;
void on_stop(int) { stop = 1; }

time_t now_s() {
  timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec;
}

bool address_of(const std::string& path, sockaddr_un* a, socklen_t* len) {
  if (path.empty() || path.size() >= sizeof a->sun_path) return false;
  memset(a, 0, sizeof *a);
  a->sun_family = AF_UNIX;
  memcpy(a->sun_path, path.data(), path.size());
  *len = static_cast<socklen_t>(offsetof(sockaddr_un, sun_path) + path.size() + (path[0] ? 1 : 0));
  return true;
}

class Relay {
 public:
  explicit Relay(std::string dir) : dir_(std::move(dir)) {}

  int run() {
    rlimit files;
    if (getrlimit(RLIMIT_NOFILE, &files) == 0) files.rlim_cur = files.rlim_max, setrlimit(RLIMIT_NOFILE, &files);
    struct sigaction s {};
    s.sa_handler = on_stop;
    sigaction(SIGTERM, &s, nullptr), sigaction(SIGINT, &s, nullptr);
    signal(SIGPIPE, SIG_IGN);
    mkdir(dir_.c_str(), 0700);
    fcntl(0, F_SETFL, fcntl(0, F_GETFL) | O_NONBLOCK), fcntl(1, F_SETFL, fcntl(1, F_GETFL) | O_NONBLOCK);
    ep_ = epoll_create1(EPOLL_CLOEXEC);
    watch(0, EPOLLIN);
    time_t looked = 0;
    while (!stop && !over_) {
      if (const time_t t = now_s(); t != looked) looked = t, look(t);
      epoll_event e[64];
      const int n = epoll_wait(ep_, e, 64, 500);
      for (int i = 0; i < n && !over_; ++i) {
        const int fd = e[i].data.fd;
        if (fd == 0) read_pipe();
        else if (fd == 1) flush();
        else if (auto p = proxy_at_.find(fd); p != proxy_at_.end()) from_here(fd, p->second);
        else if (auto c = client_at_.find(fd); c != client_at_.end()) answered(fd, c->second);
      }
    }
    for (const auto& p : proxies_) unlink(path(p.first).c_str());
    for (auto c = clients_.begin(); c != clients_.end();) c = forget(c);
    return 0;
  }

 private:
  struct Client { int fd; time_t used; };

  std::string path(const std::string& name) const { return dir_ + "/" + name + ".sock"; }
  void watch(int fd, uint32_t what) {
    epoll_event e{};
    e.events = what, e.data.fd = fd;
    if (epoll_ctl(ep_, EPOLL_CTL_ADD, fd, &e) != 0 && errno == EEXIST) epoll_ctl(ep_, EPOLL_CTL_MOD, fd, &e);
  }
  static bool good_name(const std::string& n) {
    if (n.empty() || n.size() > 48) return false;
    for (char c : n)
      if (!(c >= 'a' && c <= 'z') && !(static_cast<unsigned char>(c) >= 0x80) && !(c >= '0' && c <= '9')) return false;
    return true;
  }

  // Who runs here, once a second: every socket somebody is bound to that is not one of ours.
  void look(time_t t) {
    std::string names;
    if (DIR* d = opendir(dir_.c_str())) {
      std::set<std::string> live;
      const int probe = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
      while (dirent* e = readdir(d)) {
        std::string n = e->d_name;
        if (n.size() < 6 || n.compare(n.size() - 5, 5, ".sock") != 0) continue;
        n.resize(n.size() - 5);
        if (!good_name(n) || proxies_.count(n)) continue;
        sockaddr_un a;
        socklen_t len;
        if (address_of(path(n), &a, &len) && connect(probe, reinterpret_cast<sockaddr*>(&a), len) == 0) live.insert(n);
      }
      close(probe);
      closedir(d);
      for (const std::string& n : live) names += n + "\n";
    }
    if (names != told_ || !told_once_) told_ = names, told_once_ = true, send('L', {}, {reinterpret_cast<const uint8_t*>(names.data()), names.size()}, true);
    for (auto i = clients_.begin(); i != clients_.end();)
      if (t - i->second.used > kClientIdleS) i = forget(i);
      else ++i;
  }

  void theirs(const std::string& text) {
    std::set<std::string> names;
    for (size_t a = 0, b; (b = text.find('\n', a)) != std::string::npos; a = b + 1)
      if (std::string n = text.substr(a, b - a); good_name(n)) names.insert(n);
    for (auto i = proxies_.begin(); i != proxies_.end();)
      if (!names.count(i->first)) proxy_at_.erase(i->second), close(i->second), unlink(path(i->first).c_str()), i = proxies_.erase(i);
      else ++i;
    for (const std::string& n : names)
      if (!proxies_.count(n)) proxy(n);
    fprintf(stderr, "relay: %zu there\n", proxies_.size());
  }
  // A socket in the name of one who runs on the other side. Never in the place of one who runs here.
  int proxy(const std::string& name) {
    sockaddr_un a;
    socklen_t len;
    if (!address_of(path(name), &a, &len)) return -1;
    const int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0) return -1;
    if (connect(fd, reinterpret_cast<sockaddr*>(&a), len) == 0) return close(fd), -1;
    if (errno == ECONNREFUSED) unlink(path(name).c_str());
    if (bind(fd, reinterpret_cast<sockaddr*>(&a), len) != 0) return close(fd), -1;
    chmod(path(name).c_str(), 0600);
    proxies_[name] = fd, proxy_at_[fd] = name;
    watch(fd, EPOLLIN);
    return fd;
  }

  // The socket that asks here for a program of theirs. A camera asks from the very socket its pictures go to, names it in
  // `spectate on <socket>`, looks for it in the list of subscribers, and counts pictures against answers: so one socket
  // of ours stands for one of theirs, in both, and has a name when theirs has one.
  std::string stand_in(const std::string& id, int fd) const {
    return id[0] == '/' ? dir_ + strf("/view-%d-%d", static_cast<int>(getpid()), fd) : std::string();
  }
  Client* client(const std::string& id) {
    if (id.empty()) return nullptr;
    auto c = clients_.find(id);
    if (c == clients_.end()) {
      const int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
      if (fd < 0) return nullptr;
      sockaddr_un at{};
      at.sun_family = AF_UNIX;
      socklen_t len = sizeof(sa_family_t);
      const std::string name = stand_in(id, fd);
      if (!name.empty()) unlink(name.c_str()), address_of(name, &at, &len);
      if (bind(fd, reinterpret_cast<sockaddr*>(&at), len) != 0) return close(fd), nullptr;
      if (!name.empty()) chmod(name.c_str(), 0600);
      c = clients_.emplace(id, Client{fd, 0}).first, client_at_[fd] = id;
      watch(fd, EPOLLIN);
    }
    c->second.used = now_s();
    return &c->second;
  }
  std::map<std::string, Client>::iterator forget(std::map<std::string, Client>::iterator c) {
    if (const std::string name = stand_in(c->first, c->second.fd); !name.empty()) unlink(name.c_str());
    client_at_.erase(c->second.fd), close(c->second.fd);
    return clients_.erase(c);
  }
  // The same datagram with `from` in place of every `to`.
  static std::string reworded(const uint8_t* data, size_t n, const std::string& to, const std::string& from) {
    std::string out(reinterpret_cast<const char*>(data), n);
    for (size_t at = bus::kHeaderSize; (at = out.find(to, at)) != std::string::npos; at += from.size()) out.replace(at, to.size(), from);
    return out;
  }
  static uint16_t kind_of(const uint8_t* data, size_t n) {
    uint16_t kind = 0;
    if (n >= bus::kHeaderSize) memcpy(&kind, data + 4, 2);
    return kind;
  }

  // Something for `to`, who runs on the other side.
  void from_here(int fd, const std::string& to) {
    for (int i = 0; i < 32; ++i) {
      sockaddr_un a{};
      socklen_t len = sizeof a;
      const ssize_t n = recvfrom(fd, buf_, sizeof buf_, 0, reinterpret_cast<sockaddr*>(&a), &len);
      if (n < 0) return;
      const size_t head = offsetof(sockaddr_un, sun_path);
      std::string from = len > head ? std::string(a.sun_path, a.sun_path[0] ? strnlen(a.sun_path, len - head) : len - head) : std::string();
      const std::string start = dir_ + "/";
      if (from.size() > start.size() + 5 && from.compare(0, start.size(), start) == 0 && from.compare(from.size() - 5, 5, ".sock") == 0)
        from = from.substr(start.size(), from.size() - start.size() - 5);
      else from.insert(from.begin(), '\0');
      send('D', {to, from}, {buf_, static_cast<size_t>(n)}, false);
    }
  }
  // A character here answers a program on the other side.
  void answered(int fd, const std::string& client) {
    for (int i = 0; i < 32; ++i) {
      sockaddr_un a{};
      socklen_t len = sizeof a;
      const ssize_t n = recvfrom(fd, buf_, sizeof buf_, 0, reinterpret_cast<sockaddr*>(&a), &len);
      if (n < 0) return;
      std::string from(a.sun_path, strnlen(a.sun_path, sizeof a.sun_path));
      if (from.size() < dir_.size() + 7) continue;
      from = from.substr(dir_.size() + 1, from.size() - dir_.size() - 6);
      if (auto c = clients_.find(client); c != clients_.end()) c->second.used = now_s();
      const std::string ours = client[0] == '/' ? stand_in(client, fd) : std::string();
      if (!ours.empty() && kind_of(buf_, static_cast<size_t>(n)) == bus::kCtlReply) {
        const std::string text = reworded(buf_, static_cast<size_t>(n), ours, client);
        send('R', {client, from}, {reinterpret_cast<const uint8_t*>(text.data()), text.size()}, false);
      } else {
        send('R', {client, from}, {buf_, static_cast<size_t>(n)}, false);
      }
    }
  }

  void take(char kind, const std::string& a, const std::string& b, const uint8_t* data, size_t n) {
    sockaddr_un to;
    socklen_t len;
    if (kind == 'L') return theirs({reinterpret_cast<const char*>(data), n});
    if (kind == 'G') {
      if (auto c = clients_.find(a); c != clients_.end()) forget(c);   // The next picture for it is refused, and its character stops sending.
      return;
    }
    if (kind == 'D') {
      if (!good_name(a) || proxies_.count(a) || !address_of(path(a), &to, &len) || b.empty()) return;
      int fd = -1;
      if (b[0]) {
        if (!good_name(b)) return;
        auto p = proxies_.find(b);
        fd = p != proxies_.end() ? p->second : proxy(b);
      } else {
        Client* c = client(b.substr(1));
        if (!c) return;
        fd = c->fd;
      }
      std::string changed;
      if (kind_of(data, n) == bus::kCtlRequest) {
        const std::string text(reinterpret_cast<const char*>(data) + bus::kHeaderSize, n - bus::kHeaderSize);
        const size_t at = text.rfind("spectate on /", 0) == 0 ? 12 : text.rfind("spectate off /", 0) == 0 ? 13 : 0;
        const std::string camera = at ? text.substr(at, text.find_first_of(" \n", at) - at) : std::string();
        if (Client* c = camera.empty() || camera.size() > 200 ? nullptr : client(camera); c)
          changed = reworded(data, n, camera, stand_in(camera, c->fd)), data = reinterpret_cast<const uint8_t*>(changed.data()), n = changed.size();
      }
      if (fd >= 0) sendto(fd, data, n, MSG_NOSIGNAL, reinterpret_cast<sockaddr*>(&to), len);
    } else if (kind == 'R') {
      auto p = proxies_.find(b);
      if (p == proxies_.end() || !address_of(a, &to, &len)) return;
      // A burst that lay on the line together fills a camera's queue faster than it reads: a little patience, then it is lost.
      for (int i = 0; sendto(p->second, data, n, MSG_NOSIGNAL, reinterpret_cast<sockaddr*>(&to), len) < 0; ++i) {
        if (errno == ECONNREFUSED || errno == ENOENT) send('G', {a}, {}, false);
        if (errno != EAGAIN || i == 20) break;
        usleep(1000);
      }
    }
  }

  void read_pipe() {
    uint8_t part[65536];
    for (int i = 0; i < 16; ++i) {
      const ssize_t n = read(0, part, sizeof part);
      if (n == 0) { over_ = true; return; }
      if (n < 0) { if (errno != EAGAIN && errno != EINTR) over_ = true; break; }
      in_.append(reinterpret_cast<char*>(part), static_cast<size_t>(n));
    }
    size_t at = 0;
    while (in_.size() - at >= 5) {
      uint32_t n;
      memcpy(&n, in_.data() + at, 4);
      const char kind = in_[at + 4];
      if (n < 1 || n > (kind == 'L' ? kMaxNames : kMaxFrame)) { fprintf(stderr, "relay: a frame of %u bytes: broken off\n", n); over_ = true; return; }
      if (in_.size() - at < 4 + n) break;
      size_t p = at + 5;
      const size_t end = at + 4 + n;
      std::string f[2];
      bool ok = true;
      for (int k = 0; k < (kind == 'L' ? 0 : kind == 'G' ? 1 : 2); ++k) {
        const size_t len = p < end ? static_cast<uint8_t>(in_[p]) : 256;
        if (p + 1 + len > end) { ok = false; break; }
        f[k] = in_.substr(p + 1, len), p += 1 + len;
      }
      if (ok) take(kind, f[0], f[1], reinterpret_cast<const uint8_t*>(in_.data()) + p, end - p);
      at = end;
    }
    in_.erase(0, at);
  }

  void send(char kind, const std::vector<std::string>& fields, ByteView data, bool must) {
    if (!must && queued_ > kMaxQueued) return;   // A slow line loses datagrams, as a full socket does.
    std::string f(4, '\0');
    f += kind;
    for (const std::string& s : fields) {
      if (s.size() > 255) return;
      f += static_cast<char>(s.size()), f += s;
    }
    f.append(reinterpret_cast<const char*>(data.data()), data.size());
    const uint32_t n = static_cast<uint32_t>(f.size() - 4);
    memcpy(f.data(), &n, 4);
    queued_ += f.size(), out_.push_back(std::move(f));
    flush();
  }
  void flush() {
    while (!out_.empty()) {
      const std::string& f = out_.front();
      const ssize_t n = write(1, f.data() + sent_, f.size() - sent_);
      if (n < 0) {
        if (errno == EINTR) continue;
        if (errno != EAGAIN) over_ = true;
        else watch(1, EPOLLOUT), waiting_ = true;
        return;
      }
      sent_ += static_cast<size_t>(n);
      if (sent_ < f.size()) continue;
      queued_ -= f.size(), sent_ = 0, out_.pop_front();
    }
    if (waiting_) epoll_ctl(ep_, EPOLL_CTL_DEL, 1, nullptr), waiting_ = false;
  }

  std::string dir_, told_, in_;
  bool told_once_ = false, over_ = false, waiting_ = false;
  int ep_ = -1;
  std::map<std::string, int> proxies_;           // One of theirs -> the socket in its name.
  std::map<int, std::string> proxy_at_;
  std::map<std::string, Client> clients_;        // A program on their side -> the socket that asks for it here.
  std::map<int, std::string> client_at_;
  std::deque<std::string> out_;
  size_t queued_ = 0, sent_ = 0;
  uint8_t buf_[bus::kMaxDatagram];
};

}  // namespace

int relay(const std::string& runtime_dir) { return Relay(runtime_dir).run(); }

}  // namespace wb
