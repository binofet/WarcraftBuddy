#include "net/world_socket.h"

#include <cstring>

namespace wb {
namespace {

constexpr size_t kMaxInbound = 1 << 20;
constexpr size_t kMaxOutbound = 10240;  // The server drops larger client packets.

// AuthCrypt.cpp, build 12340, seen from the client's side.
Rc4 header_cipher(const SessionKey& key, bool sending) {
  static const uint8_t decrypt_seed[16] = {0xcc, 0x98, 0xae, 0x04, 0xe8, 0x97, 0xea, 0xca,
                                           0x12, 0xdd, 0xc0, 0x93, 0x42, 0x91, 0x53, 0x57};
  static const uint8_t encrypt_seed[16] = {0xc2, 0xb3, 0x72, 0x3c, 0xc6, 0xae, 0xd9, 0xb5,
                                           0x34, 0x3c, 0x53, 0xee, 0x2f, 0x43, 0x67, 0xce};
  Sha1Digest digest = hmac_sha1(sending ? ByteView(encrypt_seed) : ByteView(decrypt_seed), key);
  Rc4 cipher{ByteView(digest)};
  cipher.drop(1024);
  return cipher;
}

}  // namespace

bool WorldSocket::connect(const std::string& host, uint16_t port, Events events,
                          std::string* error) {
  events_ = std::move(events);
  encrypted_ = false;
  header_have_ = header_len_ = 0;
  TcpStream::Events stream_events;
  stream_events.data = [this] { on_data(); };
  stream_events.closed = [this](const std::string& reason) {
    if (events_.closed) events_.closed(reason);
  };
  return stream_.connect(host, port, std::move(stream_events), error);
}

void WorldSocket::enable_encryption(const SessionKey& key) {
  send_ = header_cipher(key, true);
  recv_ = header_cipher(key, false);
  encrypted_ = true;
}

void WorldSocket::note(uint32_t opcode, ByteView body, bool out) {
  --capture_left_;
  Wire w{Loop::clock_ms(), static_cast<uint16_t>(opcode), out, static_cast<uint8_t>(std::min<size_t>(body.size(), 255)), {}};
  std::memcpy(w.head, body.data(), std::min<size_t>(body.size(), sizeof w.head));
  wire_.push_back(w);
}

bool WorldSocket::send(uint32_t opcode, ByteView body) {
  if (!stream_.is_open() || body.size() + 4 >= kMaxOutbound) return false;
  if (capture_left_) note(opcode, body, true);
  uint8_t packet[kMaxOutbound + 6];
  auto size = static_cast<uint16_t>(body.size() + 4);
  packet[0] = static_cast<uint8_t>(size >> 8);  // Size is big-endian,
  packet[1] = static_cast<uint8_t>(size);
  std::memcpy(packet + 2, &opcode, 4);  // the opcode little-endian.
  if (encrypted_) send_.apply(packet, 6);
  if (!body.empty()) std::memcpy(packet + 6, body.data(), body.size());
  stream_.write({packet, body.size() + 6});
  ++packets_out_;
  return true;
}

void WorldSocket::on_data() {
  while (stream_.is_open()) {
    ByteView in = stream_.in();
    // Header bytes are decrypted exactly once, as they arrive, because the
    // first byte decides whether the header is four or five bytes long.
    if (header_have_ == 0) {
      if (in.empty()) return;
      header_[0] = in[0];
      if (encrypted_) recv_.apply(header_, 1);
      header_have_ = 1;
      header_len_ = (header_[0] & 0x80) ? 5 : 4;
      stream_.consume(1);
      continue;
    }
    if (header_have_ < header_len_) {
      size_t need = header_len_ - header_have_;
      if (in.size() < need) return;
      std::memcpy(header_ + header_have_, in.data(), need);
      if (encrypted_) recv_.apply(header_ + header_have_, need);
      header_have_ = header_len_;
      stream_.consume(need);
      continue;
    }
    size_t size = header_len_ == 5 ? (static_cast<size_t>(header_[0] & 0x7f) << 16 |
                                      static_cast<size_t>(header_[1]) << 8 | header_[2])
                                   : (static_cast<size_t>(header_[0]) << 8 | header_[1]);
    if (size < 2 || size > kMaxInbound) {
      stream_.close();
      if (events_.closed) events_.closed("invalid world packet size");
      return;
    }
    size_t body_len = size - 2;
    if (in.size() < body_len) return;
    auto opcode = static_cast<uint16_t>(header_[header_len_ - 2] | header_[header_len_ - 1] << 8);
    header_have_ = 0;
    ++packets_in_;
    bytes_in_ += header_len_ + body_len;
    if (capture_left_) note(opcode, in.first(body_len), false);
    if (events_.packet) events_.packet(opcode, in.first(body_len));
    if (!stream_.is_open()) return;  // The handler closed us; the buffer is gone.
    stream_.consume(body_len);
  }
}

}  // namespace wb
