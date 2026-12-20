// Offline checks for the pieces that must be bit-exact. No server needed.
#include <unistd.h>

#include <cstdio>
#include <cstring>

#include "bus/bus.h"
#include "crypto/crypto.h"
#include "net/auth.h"
#include "net/warden.h"

using namespace wb;

static int failures = 0;
#define CHECK(cond)                                              \
  do {                                                           \
    if (!(cond)) {                                               \
      printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond);     \
      ++failures;                                                \
    }                                                            \
  } while (0)

static void test_primitives() {
  CHECK(to_hex(sha1({view("abc")})) == "a9993e364706816aba3e25717850c26c9cd0d89d");
  // RFC 2202 case 2.
  CHECK(to_hex(hmac_sha1(view("Jefe"), view("what do ya want for nothing?"))) ==
        "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79");
  // RFC 6229: RC4 with key 0x0102030405, first keystream bytes.
  Rc4 rc4{ByteView(from_hex("0102030405"))};
  uint8_t stream[8] = {};
  rc4.apply(stream, sizeof stream);
  CHECK(to_hex(stream) == "b2396305f03dc027");
}

// Play both sides of SRP6: derive what a server holding the verifier would
// compute and require the client to reach the same key and proofs.
static void test_srp6_roundtrip();

static void test_realm_list() {
  Writer w;
  w.u32(0).u16(1);
  w.u8(1).u8(0).u8(0).cstr("Lotharen").cstr("127.0.0.1:8085").f32(0.5f).u8(3).u8(1).u8(1);
  w.u8(0x10).u8(0);
  std::vector<Realm> realms;
  std::string error;
  CHECK(parse_realm_list(w, &realms, &error));
  CHECK(realms.size() == 1 && realms[0].name == "Lotharen" && realms[0].host == "127.0.0.1" &&
        realms[0].port == 8085 && realms[0].id == 1 && realms[0].online());
  Bytes truncated(w.data().begin(), w.data().end() - 4);
  realms.clear();
  CHECK(!parse_realm_list(truncated, &realms, &error));
}

static void test_warden_handshake() {
  SessionKey key{};
  for (size_t i = 0; i < key.size(); ++i) key[i] = static_cast<uint8_t>(i * 7 + 1);
  // Mirror the server's side of the initial keystream.
  Sha1Digest left = sha1({ByteView(key).first(20)}), right = sha1({ByteView(key).subspan(20)});
  Sha1Digest previous{};
  Bytes material;
  while (material.size() < 32) {
    previous = sha1({left, previous, right});
    material.insert(material.end(), previous.begin(), previous.end());
  }
  Rc4 client_to_server{ByteView(material).first(16)}, server_to_client{ByteView(material).subspan(16, 16)};

  Warden warden(key, 0);
  Bytes request = from_hex("0079C0768D657977D697E10BAD956CCED1AE25BC51063B77BD363C3EFE0FC173F944490000");
  server_to_client.apply(request.data(), request.size());
  std::string error;
  auto reply = warden.handle(request, 10, &error);
  CHECK(reply && reply->size() == 1);
  if (reply) {
    client_to_server.apply(reply->data(), reply->size());
    CHECK((*reply)[0] == 0x01);
  }
  // An unknown module must be refused, not answered.
  Warden other(key, 0);
  Rc4 s2c{ByteView(material).subspan(16, 16)};
  Bytes bogus = from_hex("00FFC0768D657977D697E10BAD956CCED1AE25BC51063B77BD363C3EFE0FC173F944490000");
  s2c.apply(bogus.data(), bogus.size());
  CHECK(!other.handle(bogus, 10, &error));
}

static void test_bus() {
  Loop loop;
  std::string dir = "/tmp/wb-selftest-" + std::to_string(getpid());
  Bus a(loop), b(loop);
  std::string error, got;
  CHECK(a.open(dir, "Alpha", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    got.assign(reinterpret_cast<const char*>(m.body.data()), m.body.size());
    CHECK(m.sender_guid == 42 && m.kind == bus::kPolicy);
    loop.stop();
  }, &error));
  CHECK(b.open(dir, "Beta", nullptr, &error));
  Bus duplicate(loop);
  CHECK(!duplicate.open(dir, "alpha", nullptr, &error));  // Already running.
  CHECK(b.list_peer_paths().size() == 1);
  CHECK(b.send_to_path(bus::socket_path(dir, "ALPHA"), bus::kPolicy, 0, 1, 42, view("hello")));
  loop.after(1000, [&] { loop.stop(); });
  loop.run();
  CHECK(got == "hello");
  a.close();
  b.close();
  rmdir(dir.c_str());
}

int main() {
  test_primitives();
  test_srp6_roundtrip();
  test_realm_list();
  test_warden_handshake();
  test_bus();
  printf(failures ? "%d check(s) failed\n" : "all checks passed\n", failures);
  return failures ? 1 : 0;
}

#include <openssl/bn.h>
#include <unistd.h>

static void test_srp6_roundtrip() {
  const std::string user = "TESTER", pass = "SECRET";
  BN_CTX* ctx = BN_CTX_new();
  BIGNUM *N = BN_new(), *g = BN_new(), *x = BN_new(), *v = BN_new(), *b = BN_new(), *B = BN_new(),
         *A = BN_new(), *u = BN_new(), *S = BN_new(), *t = BN_new();
  BN_lebin2bn(srp6_modulus_le().data(), 32, N);
  BN_set_word(g, 7);
  Srp6Challenge c{};
  for (size_t i = 0; i < 32; ++i) c.salt[i] = static_cast<uint8_t>(0xa0 + i);
  Sha1Digest identity = sha1({view(user + ":" + pass)});
  Sha1Digest x_hash = sha1({c.salt, identity});
  BN_lebin2bn(x_hash.data(), 20, x);
  BN_mod_exp(v, g, x, N, ctx);
  // Server: B = 3v + g^b.
  BN_set_word(b, 0x1234567);
  BN_mod_exp(B, g, b, N, ctx);
  BN_copy(t, v);
  BN_mul_word(t, 3);
  BN_mod_add(B, B, t, N, ctx);
  BN_bn2lebinpad(B, c.server_public.data(), 32);

  std::array<uint8_t, 32> a{};
  a[0] = 0x99;
  a[5] = 0x42;
  auto proof = srp6_prove(user, pass, c, &a);
  CHECK(proof.has_value());
  if (proof) {
    // Server: S = (A * v^u) ^ b.
    BN_lebin2bn(proof->client_public.data(), 32, A);
    Sha1Digest u_hash = sha1({proof->client_public, c.server_public});
    BN_lebin2bn(u_hash.data(), 20, u);
    BN_mod_exp(t, v, u, N, ctx);
    BN_mod_mul(t, t, A, N, ctx);
    BN_mod_exp(S, t, b, N, ctx);
    std::array<uint8_t, 32> shared{};
    BN_bn2lebinpad(S, shared.data(), 32);
    Bytes even, odd;
    for (size_t i = 0; i < 32; i += 2) {
      even.push_back(shared[i]);
      odd.push_back(shared[i + 1]);
    }
    Sha1Digest e = sha1({even}), o = sha1({odd});
    SessionKey key{};
    for (size_t i = 0; i < 20; ++i) {
      key[2 * i] = e[i];
      key[2 * i + 1] = o[i];
    }
    CHECK(shared[0] != 0);  // Otherwise this vector would exercise the zero-strip path.
    CHECK(key == proof->key);
    CHECK(sha1({proof->client_public, proof->client_proof, key}) == proof->server_proof);
  }
  for (BIGNUM* n : {N, g, x, v, b, B, A, u, S, t}) BN_free(n);
  BN_CTX_free(ctx);
}
