// The legacy primitives the 3.3.5a protocol requires: SHA-1, HMAC-SHA1, RC4
// and the WoW flavour of SRP6. None of this is modern cryptography; it is what
// the server speaks.
#pragma once
#include <array>
#include <initializer_list>
#include <optional>
#include <string>

#include "base/bytes.h"

namespace wb {

using Sha1Digest = std::array<uint8_t, 20>;
using SessionKey = std::array<uint8_t, 40>;

Sha1Digest sha1(std::initializer_list<ByteView> parts);
Sha1Digest hmac_sha1(ByteView key, ByteView data);
void random_bytes(uint8_t* out, size_t n);

class Rc4 {
 public:
  Rc4() = default;
  explicit Rc4(ByteView key) { init(key); }
  void init(ByteView key);
  void apply(uint8_t* data, size_t n);
  void drop(size_t n);

 private:
  uint8_t s_[256]{};
  uint8_t i_ = 0, j_ = 0;
};

struct Srp6Challenge {
  std::array<uint8_t, 32> server_public;  // B, little-endian
  std::array<uint8_t, 32> salt;
};

struct Srp6Proof {
  std::array<uint8_t, 32> client_public;  // A, little-endian
  Sha1Digest client_proof;                // M1
  Sha1Digest server_proof;                // expected M2
  SessionKey key;
};

// `username` and `password` must already be upper-cased as the server stores
// them. `fixed_private` (little-endian a) exists for tests; production passes
// nullptr and draws a fresh exponent.
std::optional<Srp6Proof> srp6_prove(const std::string& username, const std::string& password,
                                    const Srp6Challenge& challenge,
                                    const std::array<uint8_t, 32>* fixed_private = nullptr);

// The fixed 256-bit group, little-endian, as it appears on the wire.
const std::array<uint8_t, 32>& srp6_modulus_le();

std::string to_hex(ByteView data);
Bytes from_hex(std::string_view hex);

}  // namespace wb
