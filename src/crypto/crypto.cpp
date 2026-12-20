#include "crypto/crypto.h"

#include <openssl/bn.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>

#include <cstdlib>

namespace wb {

Sha1Digest sha1(std::initializer_list<ByteView> parts) {
  Sha1Digest out{};
  EVP_MD_CTX* ctx = EVP_MD_CTX_new();
  EVP_DigestInit_ex(ctx, EVP_sha1(), nullptr);
  for (ByteView part : parts) EVP_DigestUpdate(ctx, part.data(), part.size());
  unsigned int len = 0;
  EVP_DigestFinal_ex(ctx, out.data(), &len);
  EVP_MD_CTX_free(ctx);
  return out;
}

Sha1Digest hmac_sha1(ByteView key, ByteView data) {
  Sha1Digest out{};
  unsigned int len = 0;
  HMAC(EVP_sha1(), key.data(), static_cast<int>(key.size()), data.data(), data.size(), out.data(),
       &len);
  return out;
}

void random_bytes(uint8_t* out, size_t n) {
  if (RAND_bytes(out, static_cast<int>(n)) != 1) abort();
}

// RC4 is implemented here because OpenSSL 3 only offers it through the legacy
// provider, which is not reliably installed.
void Rc4::init(ByteView key) {
  for (int k = 0; k < 256; ++k) s_[k] = static_cast<uint8_t>(k);
  uint8_t j = 0;
  for (int k = 0; k < 256; ++k) {
    j = static_cast<uint8_t>(j + s_[k] + key[static_cast<size_t>(k) % key.size()]);
    std::swap(s_[k], s_[j]);
  }
  i_ = j_ = 0;
}

void Rc4::apply(uint8_t* data, size_t n) {
  for (size_t k = 0; k < n; ++k) {
    i_ = static_cast<uint8_t>(i_ + 1);
    j_ = static_cast<uint8_t>(j_ + s_[i_]);
    std::swap(s_[i_], s_[j_]);
    data[k] ^= s_[static_cast<uint8_t>(s_[i_] + s_[j_])];
  }
}

void Rc4::drop(size_t n) {
  uint8_t sink[256];
  while (n) {
    size_t chunk = n < sizeof sink ? n : sizeof sink;
    apply(sink, chunk);
    n -= chunk;
  }
}

namespace {

constexpr char kModulusHex[] = "894B645E89E1535BBDAD5B8B290650530801B18EBFBF5E8FAB3C82872A3E9BB7";

struct Bn {
  BIGNUM* v = BN_new();
  ~Bn() { BN_clear_free(v); }
  Bn() = default;
  Bn(const Bn&) = delete;
  Bn& operator=(const Bn&) = delete;
  operator BIGNUM*() { return v; }
};

void from_le(Bn& out, ByteView le) { BN_lebin2bn(le.data(), static_cast<int>(le.size()), out); }

std::array<uint8_t, 32> to_le32(BIGNUM* n) {
  std::array<uint8_t, 32> out{};
  BN_bn2lebinpad(n, out.data(), 32);
  return out;
}

// AzerothCore strips leading zero bytes (rounded up to an even count), then
// hashes the even and odd bytes separately and interleaves the digests.
SessionKey interleave(const std::array<uint8_t, 32>& shared) {
  size_t start = 0;
  while (start < shared.size() && shared[start] == 0) ++start;
  start += start % 2;
  Bytes even, odd;
  for (size_t i = start; i + 1 < shared.size(); i += 2) {
    even.push_back(shared[i]);
    odd.push_back(shared[i + 1]);
  }
  Sha1Digest e = sha1({even}), o = sha1({odd});
  SessionKey key{};
  for (size_t i = 0; i < 20; ++i) {
    key[2 * i] = e[i];
    key[2 * i + 1] = o[i];
  }
  return key;
}

}  // namespace

const std::array<uint8_t, 32>& srp6_modulus_le() {
  static const std::array<uint8_t, 32> le = [] {
    BIGNUM* n = nullptr;
    BN_hex2bn(&n, kModulusHex);
    auto out = to_le32(n);
    BN_free(n);
    return out;
  }();
  return le;
}

std::optional<Srp6Proof> srp6_prove(const std::string& username, const std::string& password,
                                    const Srp6Challenge& c,
                                    const std::array<uint8_t, 32>* fixed_private) {
  BN_CTX* ctx = BN_CTX_new();
  Bn N, g, B, a, A, u, x, v, base, exponent, S, tmp;
  from_le(N, srp6_modulus_le());
  BN_set_word(g, 7);
  from_le(B, c.server_public);

  std::optional<Srp6Proof> result;
  do {
    if (BN_is_zero(B) || BN_cmp(B, N) >= 0) break;
    if (fixed_private) {
      from_le(a, *fixed_private);
    } else {
      // Uniform in [1, N-1].
      BN_copy(tmp, N);
      BN_sub_word(tmp, 1);
      BN_rand_range(a, tmp);
      BN_add_word(a, 1);
    }
    BN_mod_exp(A, g, a, N, ctx);
    Srp6Proof p{};
    p.client_public = to_le32(A);

    Sha1Digest u_hash = sha1({p.client_public, c.server_public});
    from_le(u, u_hash);
    if (BN_is_zero(u)) break;

    std::string identity_text = username + ":" + password;
    Sha1Digest identity = sha1({view(identity_text)});
    Sha1Digest x_hash = sha1({c.salt, identity});
    from_le(x, x_hash);
    BN_mod_exp(v, g, x, N, ctx);

    // S = (B - 3*g^x) ^ (a + u*x) mod N
    BN_mul_word(v, 3);
    BN_mod_sub(base, B, v, N, ctx);
    BN_mul(exponent, u, x, ctx);
    BN_add(exponent, exponent, a);
    BN_mod_exp(S, base, exponent, N, ctx);
    if (BN_is_zero(S)) break;
    p.key = interleave(to_le32(S));

    Sha1Digest group = sha1({srp6_modulus_le()});
    const uint8_t generator[1] = {7};
    Sha1Digest g_hash = sha1({generator});
    for (size_t i = 0; i < group.size(); ++i) group[i] ^= g_hash[i];
    Sha1Digest user_hash = sha1({view(username)});
    p.client_proof =
        sha1({group, user_hash, c.salt, p.client_public, c.server_public, p.key});
    p.server_proof = sha1({p.client_public, p.client_proof, p.key});
    result = p;
  } while (false);
  BN_CTX_free(ctx);
  return result;
}

std::string to_hex(ByteView data) {
  static const char digits[] = "0123456789abcdef";
  std::string out;
  out.reserve(data.size() * 2);
  for (uint8_t b : data) {
    out.push_back(digits[b >> 4]);
    out.push_back(digits[b & 15]);
  }
  return out;
}

Bytes from_hex(std::string_view hex) {
  auto nibble = [](char c) -> int {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
  };
  Bytes out;
  if (hex.size() % 2) return out;
  out.reserve(hex.size() / 2);
  for (size_t i = 0; i < hex.size(); i += 2) {
    int hi = nibble(hex[i]), lo = nibble(hex[i + 1]);
    if (hi < 0 || lo < 0) return {};
    out.push_back(static_cast<uint8_t>(hi << 4 | lo));
  }
  return out;
}

}  // namespace wb
