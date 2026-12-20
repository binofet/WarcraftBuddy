#include "net/tcp.h"

#include <arpa/inet.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/epoll.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cerrno>
#include <cstring>
#include <thread>
#include <utility>

namespace wb {

bool TcpStream::connect(const std::string& host, uint16_t port, Events events, std::string* error) {
  close();
  sockaddr_in address{};
  address.sin_family = AF_INET;  // The 3.3.5a protocol is IPv4-only.
  address.sin_port = htons(port);
  if (inet_pton(AF_INET, host.c_str(), &address.sin_addr) == 1) {
    if (!start_connect(&address, error)) return false;
    events_ = std::move(events);
    return true;
  }

  int pair[2];
  if (socketpair(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0, pair) != 0) {
    if (error) *error = std::string("socketpair: ") + strerror(errno);
    return false;
  }
  // The thread owns only its copy of the name and the write end, so it is
  // safe for the stream to be closed or destroyed before it finishes.
  std::thread([host, port, out = pair[1]] {
    addrinfo hints{};
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_STREAM;
    addrinfo* found = nullptr;
    sockaddr_in resolved{};
    size_t size = 1;  // A one-byte datagram means failure.
    if (getaddrinfo(host.c_str(), nullptr, &hints, &found) == 0 && found) {
      std::memcpy(&resolved, found->ai_addr, sizeof resolved);
      resolved.sin_port = htons(port);
      size = sizeof resolved;
    }
    if (found) freeaddrinfo(found);
    send(out, &resolved, size, MSG_NOSIGNAL);
    ::close(out);
  }).detach();
  resolve_fd_ = pair[0];
  connecting_ = true;
  events_ = std::move(events);
  loop_.add(resolve_fd_, EPOLLIN, [this](uint32_t) { on_resolved(); });
  return true;
}

void TcpStream::on_resolved() {
  sockaddr_in address{};
  ssize_t n = recv(resolve_fd_, &address, sizeof address, 0);
  loop_.remove(resolve_fd_);
  ::close(resolve_fd_);
  resolve_fd_ = -1;
  std::string error = "cannot resolve host";
  if (n != static_cast<ssize_t>(sizeof address) || !start_connect(&address, &error)) fail(error);
}

bool TcpStream::start_connect(const void* address, std::string* error) {
  int fd = socket(AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
  if (fd < 0) {
    if (error) *error = std::string("socket: ") + strerror(errno);
    return false;
  }
  int one = 1;
  setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
  if (::connect(fd, static_cast<const sockaddr*>(address), sizeof(sockaddr_in)) != 0 &&
      errno != EINPROGRESS) {
    if (error) *error = std::string("connect: ") + strerror(errno);
    ::close(fd);
    return false;
  }
  fd_ = fd;
  connecting_ = true;
  loop_.add(fd_, EPOLLOUT, [this](uint32_t ev) { on_events(ev); });
  return true;
}

void TcpStream::close() {
  if (resolve_fd_ >= 0) {
    loop_.remove(resolve_fd_);
    ::close(resolve_fd_);
    resolve_fd_ = -1;
  }
  connecting_ = false;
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
  if (!is_open() || data.empty()) return;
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
