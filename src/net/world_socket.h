// World server framing: RC4-obscured headers around plaintext bodies.
#pragma once
#include <functional>
#include <string>

#include "base/loop.h"
#include "crypto/crypto.h"
#include "net/tcp.h"

namespace wb {

class WorldSocket {
 public:
  struct Events {
    // `body` is only valid during the call. The handler may close() the
    // socket but must not destroy it; destruction waits for `closed` or a
    // deferred timer.
    std::function<void(uint16_t opcode, ByteView body)> packet;
    std::function<void(const std::string& reason)> closed;
  };

  explicit WorldSocket(Loop& loop) : stream_(loop) {}

  bool connect(const std::string& host, uint16_t port, Events events, std::string* error);
  void close() { stream_.close(); }
  bool is_open() const { return stream_.is_open(); }

  // Returns false when the packet could not be queued (closed or oversized).
  bool send(uint32_t opcode, ByteView body = {});

  // Headers are encrypted in both directions from the packet after
  // CMSG_AUTH_SESSION onward.
  void enable_encryption(const SessionKey& key);

  uint64_t packets_in() const { return packets_in_; }
  uint64_t packets_out() const { return packets_out_; }
  uint64_t bytes_in() const { return bytes_in_; }

 private:
  void on_data();

  TcpStream stream_;
  Events events_;
  bool encrypted_ = false;
  Rc4 send_, recv_;
  uint8_t header_[5]{};
  size_t header_have_ = 0;
  size_t header_len_ = 0;
  uint64_t packets_in_ = 0, packets_out_ = 0, bytes_in_ = 0;
};

}  // namespace wb
