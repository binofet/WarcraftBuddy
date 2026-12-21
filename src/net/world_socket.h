// World server framing: RC4-obscured headers around plaintext bodies.
#pragma once
#include <functional>
#include <string>
#include <vector>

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

  // A short record of the wire around an event (a map change), for
  // diagnosis: capture(n) notes the next n packets either way.
  struct Wire {
    uint64_t ms;
    uint16_t opcode;
    bool out;
    uint8_t size;
    uint8_t head[12];   // The body's first bytes.
  };
  void capture(size_t packets) {
    if (wire_.size() > 600) wire_.erase(wire_.begin(), wire_.begin() + 300);
    capture_left_ = packets;
  }
  const std::vector<Wire>& wire() const { return wire_; }

  uint64_t packets_in() const { return packets_in_; }
  uint64_t packets_out() const { return packets_out_; }
  uint64_t bytes_in() const { return bytes_in_; }

 private:
  void on_data();

  TcpStream stream_;
  Events events_;
  void note(uint32_t opcode, ByteView body, bool out);
  std::vector<Wire> wire_;
  size_t capture_left_ = 0;
  bool encrypted_ = false;
  Rc4 send_, recv_;
  uint8_t header_[5]{};
  size_t header_have_ = 0;
  size_t header_len_ = 0;
  uint64_t packets_in_ = 0, packets_out_ = 0, bytes_in_ = 0;
};

}  // namespace wb
