#include "net/tcp.h"

#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/epoll.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cerrno>
#include <cstring>
#include <utility>

namespace wb {

bool TcpStream::connect(const std::string& host, uint16_t port, Events events, std::string* error) {
  close();
  addrinfo hints{};
  hints.ai_family = AF_INET;  // The 3.3.5a protocol is IPv4-only.
  hints.ai_socktype = SOCK_STREAM;
  addrinfo* found = nullptr;
  std::string service = std::to_string(port);
  if (int rc = getaddrinfo(host.c_str(), service.c_str(), &hints, &found); rc != 0 || !found) {
    if (error) *error = "resolve " + host + ": " + gai_strerror(rc);
    return false;
  }
  int fd = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
  if (fd < 0) {
    if (error) *error = std::string("socket: ") + strerror(errno);
    freeaddrinfo(found);
    return false;
  }
  int one = 1;
  setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
  int rc = ::connect(fd, found->ai_addr, found->ai_addrlen);
  int connect_errno = errno;
  freeaddrinfo(found);
  if (rc != 0 && connect_errno != EINPROGRESS) {
    if (error) *error = "connect " + host + ":" + service + ": " + strerror(connect_errno);
    ::close(fd);
    return false;
  }
  fd_ = fd;
  connecting_ = true;
  events_ = std::move(events);
  loop_.add(fd_, EPOLLOUT, [this](uint32_t ev) { on_events(ev); });
  return true;
}

void TcpStream::close() {
  if (fd_ < 0) return;
  loop_.remove(fd_);
  ::close(fd_);
  fd_ = -1;
  connecting_ = false;
  in_.clear();
  out_.clear();
  in_off_ = out_off_ = 0;
}

void TcpStream::fail(const std::string& reason) {
  close();
  // Move out first: the callback may destroy this stream.
  auto closed = std::move(events_.closed);
  events_ = {};
  if (closed) closed(reason);
}

void TcpStream::consume(size_t n) {
  in_off_ += n;
  if (in_off_ >= in_.size()) {
    in_.clear();
    in_off_ = 0;
  } else if (in_off_ > 65536 && in_off_ > in_.size() / 2) {
    in_.erase(in_.begin(), in_.begin() + static_cast<ptrdiff_t>(in_off_));
    in_off_ = 0;
  }
}

void TcpStream::update_interest() {
  if (fd_ < 0) return;
  loop_.modify(fd_, EPOLLIN | (out_off_ < out_.size() ? EPOLLOUT : 0u));
}

void TcpStream::write(ByteView data) {
  if (fd_ < 0 || data.empty()) return;
  if (!connecting_ && out_off_ == out_.size()) {
    // Fast path: nothing queued, hand the bytes straight to the kernel.
    ssize_t n = send(fd_, data.data(), data.size(), MSG_NOSIGNAL);
    if (n == static_cast<ssize_t>(data.size())) return;
    if (n < 0) {
      if (errno != EAGAIN && errno != EINTR) {
        // Report from the loop, not from inside the caller's stack.
        int saved = errno;
        loop_.after(0, [this, saved, fd = fd_] {
          if (fd_ == fd) fail(std::string("send: ") + strerror(saved));
        });
        return;
      }
      n = 0;
    }
    data = data.subspan(static_cast<size_t>(n));
  }
  out_.insert(out_.end(), data.begin(), data.end());
  if (!connecting_) update_interest();
}

void TcpStream::flush() {
  while (out_off_ < out_.size()) {
    ssize_t n = send(fd_, out_.data() + out_off_, out_.size() - out_off_, MSG_NOSIGNAL);
    if (n < 0) {
      if (errno == EINTR) continue;
      if (errno == EAGAIN) break;
      fail(std::string("send: ") + strerror(errno));
      return;
    }
    out_off_ += static_cast<size_t>(n);
  }
  if (out_off_ == out_.size()) {
    out_.clear();
    out_off_ = 0;
  }
  update_interest();
}

void TcpStream::on_events(uint32_t events) {
  if (connecting_) {
    int err = 0;
    socklen_t len = sizeof err;
    getsockopt(fd_, SOL_SOCKET, SO_ERROR, &err, &len);
    if (err != 0 || (events & (EPOLLERR | EPOLLHUP))) {
      fail(std::string("connect: ") + strerror(err ? err : ECONNREFUSED));
      return;
    }
    connecting_ = false;
    update_interest();
    const int fd = fd_;
    if (events_.open) events_.open();
    if (fd_ != fd) return;
    if (out_off_ < out_.size()) flush();
    return;
  }
  if (events & EPOLLOUT) {
    flush();
    if (fd_ < 0) return;
  }
  if (events & (EPOLLIN | EPOLLHUP | EPOLLERR)) {
    uint8_t buf[65536];
    ssize_t n = recv(fd_, buf, sizeof buf, 0);
    if (n == 0) {
      fail("closed by server");
      return;
    }
    if (n < 0) {
      if (errno == EAGAIN || errno == EINTR) return;
      fail(std::string("recv: ") + strerror(errno));
      return;
    }
    in_.insert(in_.end(), buf, buf + n);
    if (events_.data) events_.data();
  }
}

std::array<uint8_t, 4> TcpStream::local_ipv4() const {
  std::array<uint8_t, 4> out{127, 0, 0, 1};
  sockaddr_in addr{};
  socklen_t len = sizeof addr;
  if (fd_ >= 0 && getsockname(fd_, reinterpret_cast<sockaddr*>(&addr), &len) == 0)
    std::memcpy(out.data(), &addr.sin_addr, 4);
  return out;
}

}  // namespace wb
