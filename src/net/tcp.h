// Non-blocking buffered TCP client stream driven by a Loop.
#pragma once
#include <array>
#include <functional>
#include <string>

#include "base/bytes.h"
#include "base/loop.h"

namespace wb {

class TcpStream {
 public:
  struct Events {
    std::function<void()> open;
    // Bytes are available in in(); the handler consume()s what it used.
    std::function<void()> data;
    // The stream is already closed when this runs. It is the last callback,
    // and the only one after which the owner may destroy the stream.
    std::function<void(const std::string& reason)> closed;
  };

  explicit TcpStream(Loop& loop) : loop_(loop) {}
  ~TcpStream() { close(); }
  TcpStream(const TcpStream&) = delete;
  TcpStream& operator=(const TcpStream&) = delete;

  // Name resolution is synchronous; wb talks to numeric or local addresses.
  // On failure returns false with *error set and never calls `closed`.
  bool connect(const std::string& host, uint16_t port, Events events, std::string* error);

  void write(ByteView data);
  void close();  // Silent: no callback.
  bool is_open() const { return fd_ >= 0; }

  ByteView in() const { return {in_.data() + in_off_, in_.size() - in_off_}; }
  void consume(size_t n);

  std::array<uint8_t, 4> local_ipv4() const;

 private:
  void on_events(uint32_t events);
  void fail(const std::string& reason);
  void flush();
  void update_interest();

  Loop& loop_;
  Events events_;
  int fd_ = -1;
  bool connecting_ = false;
  Bytes in_;
  size_t in_off_ = 0;
  Bytes out_;
  size_t out_off_ = 0;
};

}  // namespace wb
