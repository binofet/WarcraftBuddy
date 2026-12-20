// Little-endian wire reading and writing. Readers never throw: a short read
// latches !ok() and yields zeros, so a decoder checks once at the end.
#pragma once
#include <cstdint>
#include <cstring>
#include <span>
#include <string>
#include <string_view>
#include <type_traits>
#include <vector>

namespace wb {

using Bytes = std::vector<uint8_t>;
using ByteView = std::span<const uint8_t>;

inline ByteView view(std::string_view s) {
  return {reinterpret_cast<const uint8_t*>(s.data()), s.size()};
}

class Reader {
 public:
  explicit Reader(ByteView v) : p_(v.data()), end_(v.data() + v.size()) {}

  bool ok() const { return ok_; }
  size_t remaining() const { return static_cast<size_t>(end_ - p_); }
  bool done() const { return ok_ && p_ == end_; }

  template <class T>
  T le() {
    static_assert(std::is_arithmetic_v<T>);
    T v{};
    if (remaining() < sizeof(T)) {
      fail();
      return v;
    }
    std::memcpy(&v, p_, sizeof(T));  // Host is little-endian (x86-64, aarch64).
    p_ += sizeof(T);
    return v;
  }
  uint8_t u8() { return le<uint8_t>(); }
  uint16_t u16() { return le<uint16_t>(); }
  uint32_t u32() { return le<uint32_t>(); }
  uint64_t u64() { return le<uint64_t>(); }
  float f32() { return le<float>(); }

  ByteView take(size_t n) {
    if (remaining() < n) {
      fail();
      return {};
    }
    ByteView v{p_, n};
    p_ += n;
    return v;
  }
  void skip(size_t n) { take(n); }

  // NUL-terminated string; the terminator is consumed and not returned.
  std::string_view cstr() {
    const void* nul = std::memchr(p_, 0, remaining());
    if (!nul) {
      fail();
      return {};
    }
    std::string_view s(reinterpret_cast<const char*>(p_),
                       static_cast<size_t>(static_cast<const uint8_t*>(nul) - p_));
    p_ += s.size() + 1;
    return s;
  }

  // Packed GUID: a presence mask followed by the nonzero bytes.
  uint64_t packed_guid() {
    uint8_t mask = u8();
    uint64_t guid = 0;
    for (int i = 0; i < 8; ++i)
      if (mask & (1u << i)) guid |= static_cast<uint64_t>(u8()) << (8 * i);
    return guid;
  }

 private:
  void fail() {
    ok_ = false;
    p_ = end_;
  }
  const uint8_t* p_;
  const uint8_t* end_;
  bool ok_ = true;
};

class Writer {
 public:
  Writer() = default;
  explicit Writer(size_t reserve) { b_.reserve(reserve); }

  template <class T>
  Writer& le(T v) {
    static_assert(std::is_arithmetic_v<T>);
    const auto* p = reinterpret_cast<const uint8_t*>(&v);
    b_.insert(b_.end(), p, p + sizeof(T));
    return *this;
  }
  Writer& u8(uint8_t v) { return le(v); }
  Writer& u16(uint16_t v) { return le(v); }
  Writer& u32(uint32_t v) { return le(v); }
  Writer& u64(uint64_t v) { return le(v); }
  Writer& f32(float v) { return le(v); }
  Writer& bytes(ByteView v) {
    b_.insert(b_.end(), v.begin(), v.end());
    return *this;
  }
  Writer& str(std::string_view s) { return bytes(view(s)); }
  Writer& cstr(std::string_view s) { return str(s).u8(0); }
  Writer& zeros(size_t n) {
    b_.insert(b_.end(), n, 0);
    return *this;
  }

  const Bytes& data() const { return b_; }
  Bytes& data() { return b_; }
  operator ByteView() const { return b_; }

 private:
  Bytes b_;
};

}  // namespace wb
