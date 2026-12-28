#include "net/way.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <signal.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>
#include <zlib.h>

#include <map>
#include <string>

namespace wb {
namespace {

// Inside the compressed stream: u32 connection, u16 length, then that many bytes. Length 0xFFFF: the connection opens, a u16
// port follows. Length 0: it is over.
constexpr uint16_t kOpen = 0xFFFF;
constexpr size_t kChunk = 32768, kFullLine = 4 << 20, kFullSocket = 4 << 20;
constexpr int kGatherMs = 40;

volatile sig_atomic_t stop = 0;
void on_stop(int) { stop = 1; }
void quick(int fd) { fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK); }
int64_t now_ms() {
  timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1000LL + t.tv_nsec / 1000000;
}

class Way {
 public:
  explicit Way(const std::vector<uint16_t>& ports) : ports_(ports) {
    deflateInit(&z_out_, 6);
    inflateInit(&z_in_);
  }
  ~Way() { deflateEnd(&z_out_), inflateEnd(&z_in_); }

  int run() {
    struct sigaction s {};
    s.sa_handler = on_stop;
    sigaction(SIGTERM, &s, nullptr), sigaction(SIGINT, &s, nullptr);
    signal(SIGPIPE, SIG_IGN);
    quick(0), quick(1);
    ep_ = epoll_create1(EPOLL_CLOEXEC);
    watch(0, EPOLLIN);
    for (uint16_t port : ports_) {
      const int fd = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0), on = 1;
      setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
      sockaddr_in at = here(port);
      if (bind(fd, reinterpret_cast<sockaddr*>(&at), sizeof at) != 0 || listen(fd, 1024) != 0) {
        fprintf(stderr, "way: port %u: %s\n", port, strerror(errno));
        return 1;
      }
      doors_[fd] = port;
      watch(fd, EPOLLIN);
    }
    while (!stop && !over_) {
      epoll_event e[128];
      const int64_t wait = plain_.empty() ? 1000 : std::max<int64_t>(0, due_ - now_ms());
      const int n = epoll_wait(ep_, e, 128, static_cast<int>(wait));
      for (int i = 0; i < n && !over_; ++i) {
        const int fd = e[i].data.fd;
        if (fd == 0) from_line();
        else if (fd == 1) to_line();
        else if (auto d = doors_.find(fd); d != doors_.end()) come_in(fd, d->second);
        else if (auto c = id_at_.find(fd); c != id_at_.end()) turn(c->second, e[i].events);
      }
      if (!plain_.empty() && (now_ms() >= due_ || plain_.size() > 256 << 10)) pack();
    }
    return 0;
  }

 private:
  struct Peer { int fd; std::string left; uint32_t watched = 0; bool ending = false; };

  static sockaddr_in here(uint16_t port) {
    sockaddr_in at{};
    at.sin_family = AF_INET, at.sin_port = htons(port), at.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    return at;
  }
  void watch(int fd, uint32_t what) {
    epoll_event e{};
    e.events = what, e.data.fd = fd;
    if (epoll_ctl(ep_, EPOLL_CTL_ADD, fd, &e) != 0 && errno == EEXIST) epoll_ctl(ep_, EPOLL_CTL_MOD, fd, &e);
  }
  void rewatch(Peer& p) {
    const uint32_t what = (full_ || p.ending ? 0u : EPOLLIN) | (p.left.empty() ? 0u : EPOLLOUT);
    if (what != p.watched || !what) watch(p.fd, p.watched = what);
  }
  void add(uint32_t id, uint16_t n, const void* data, size_t size) {
    if (plain_.empty()) due_ = now_ms() + kGatherMs;
    plain_.append(reinterpret_cast<const char*>(&id), 4), plain_.append(reinterpret_cast<const char*>(&n), 2);
    plain_.append(static_cast<const char*>(data), size);
  }
  uint32_t keep(uint32_t id, int fd) {
    const int on = 1;
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
    peers_[id].fd = fd, id_at_[fd] = id;
    return id;
  }
  void come_in(int door, uint16_t port) {
    for (int fd; (fd = accept4(door, nullptr, nullptr, SOCK_NONBLOCK | SOCK_CLOEXEC)) >= 0;) {
      add(keep(++last_, fd), kOpen, &port, 2);
      rewatch(peers_[last_]);
    }
  }
  void drop(uint32_t id, bool tell) {
    auto p = peers_.find(id);
    if (p == peers_.end()) return;
    id_at_.erase(p->second.fd), close(p->second.fd), peers_.erase(p);
    if (tell) add(id, 0, "", 0);
  }
  void turn(uint32_t id, uint32_t what) {
    Peer& p = peers_[id];
    if (what & EPOLLOUT) {
      if (!hand_over(p)) return drop(id, true);
      if (p.ending && p.left.empty()) return drop(id, false);
      rewatch(p);
    }
    if (what & (EPOLLIN | EPOLLHUP | EPOLLERR)) {
      char part[kChunk];
      const ssize_t n = read(p.fd, part, sizeof part);
      if (n > 0) return p.ending ? void() : add(id, static_cast<uint16_t>(n), part, static_cast<size_t>(n));
      if (n < 0 && (errno == EAGAIN || errno == EINTR)) return;
      drop(id, !p.ending);
    }
  }
  static bool hand_over(Peer& p) {
    while (!p.left.empty()) {
      const ssize_t n = write(p.fd, p.left.data(), p.left.size());
      if (n < 0) return errno == EAGAIN || errno == EINTR || errno == EINPROGRESS || errno == ENOTCONN;
      p.left.erase(0, static_cast<size_t>(n));
    }
    return true;
  }

  void pack() {
    char part[65536];
    z_out_.next_in = reinterpret_cast<Bytef*>(plain_.data()), z_out_.avail_in = static_cast<uInt>(plain_.size());
    do {
      z_out_.next_out = reinterpret_cast<Bytef*>(part), z_out_.avail_out = sizeof part;
      deflate(&z_out_, Z_SYNC_FLUSH);
      line_.append(part, sizeof part - z_out_.avail_out);
    } while (z_out_.avail_out == 0);
    plain_.clear();
    to_line();
  }
  void to_line() {
    size_t at = 0;
    while (at < line_.size()) {
      const ssize_t n = write(1, line_.data() + at, line_.size() - at);
      if (n < 0) {
        if (errno == EINTR) continue;
        if (errno != EAGAIN) over_ = true;
        break;
      }
      at += static_cast<size_t>(n);
    }
    line_.erase(0, at);
    if (!line_.empty()) watch(1, EPOLLOUT), waiting_ = true;
    else if (waiting_) epoll_ctl(ep_, EPOLL_CTL_DEL, 1, nullptr), waiting_ = false;
    if (const bool full = line_.size() > (full_ ? kFullLine / 2 : kFullLine); full != full_) {   // A slow line slows the talkers.
      full_ = full;
      for (auto& p : peers_) rewatch(p.second);
    }
  }
  void from_line() {
    char part[65536], out[65536];
    const ssize_t n = read(0, part, sizeof part);
    if (n == 0 || (n < 0 && errno != EAGAIN && errno != EINTR)) over_ = true;
    if (n <= 0) return;
    z_in_.next_in = reinterpret_cast<Bytef*>(part), z_in_.avail_in = static_cast<uInt>(n);
    do {
      z_out(out);
      if (over_) return;
    } while (z_in_.avail_in || z_in_.avail_out == 0);
    size_t at = 0;
    while (in_.size() - at >= 6) {
      uint32_t id;
      uint16_t len;
      memcpy(&id, in_.data() + at, 4), memcpy(&len, in_.data() + at + 4, 2);
      const size_t size = len == kOpen ? 2 : len;
      if (in_.size() - at - 6 < size) break;
      take(id, len, in_.data() + at + 6);
      at += 6 + size;
    }
    in_.erase(0, at);
  }
  void z_out(char (&out)[65536]) {
    z_in_.next_out = reinterpret_cast<Bytef*>(out), z_in_.avail_out = sizeof out;
    const int r = inflate(&z_in_, Z_SYNC_FLUSH);
    if (r != Z_OK && r != Z_BUF_ERROR) fprintf(stderr, "way: the stream is broken (%d)\n", r), over_ = true;
    in_.append(out, sizeof out - z_in_.avail_out);
  }
  void take(uint32_t id, uint16_t len, const char* data) {
    if (len == kOpen) {
      if (!ports_.empty()) return;   // Only the side that listens opens.
      uint16_t port;
      memcpy(&port, data, 2);
      const int fd = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
      sockaddr_in at = here(port);
      if (fd < 0 || (connect(fd, reinterpret_cast<sockaddr*>(&at), sizeof at) != 0 && errno != EINPROGRESS)) {
        if (fd >= 0) close(fd);
        return add(id, 0, "", 0);
      }
      keep(id, fd);
      return rewatch(peers_[id]);
    }
    auto p = peers_.find(id);
    if (p == peers_.end()) return;
    if (len == 0) {
      p->second.ending = true;
      if (p->second.left.empty()) return drop(id, false);
      return rewatch(p->second);
    }
    p->second.left.append(data, len);
    if (!hand_over(p->second) || p->second.left.size() > kFullSocket) return drop(id, true);
    rewatch(p->second);
  }

  std::vector<uint16_t> ports_;
  std::map<int, uint16_t> doors_;
  std::map<uint32_t, Peer> peers_;
  std::map<int, uint32_t> id_at_;
  std::string plain_, line_, in_;   // To be packed; packed and to be sent; unpacked and not yet whole.
  z_stream z_out_{}, z_in_{};
  int64_t due_ = 0;
  uint32_t last_ = 0;
  int ep_ = -1;
  bool over_ = false, full_ = false, waiting_ = false;
};

}  // namespace

int way(const std::vector<uint16_t>& ports) { return Way(ports).run(); }

}  // namespace wb
