// Offline checks for the pieces that must be bit-exact. No server needed.
#include <unistd.h>

#include <cstdio>
#include <cstring>

#include "bus/bus.h"
#include <zlib.h>

#include "crypto/crypto.h"
#include "game/world.h"
#include "net/tcp.h"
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


static void packed(Writer& w, uint64_t guid) {
  uint8_t mask = 0;
  Bytes bytes;
  for (int i = 0; i < 8; ++i)
    if (auto b = static_cast<uint8_t>(guid >> (8 * i))) {
      mask = static_cast<uint8_t>(mask | (1u << i));
      bytes.push_back(b);
    }
  w.u8(mask).bytes(bytes);
}

struct Recorder : WorldListener {
  int creates = 0, values = 0, moves = 0, destroys = 0;
  std::vector<uint16_t> last_changed;
  void on_create(const Entity&, uint64_t) override { ++creates; }
  void on_values(const Entity&, const std::vector<uint16_t>& changed, uint64_t) override {
    ++values;
    last_changed = changed;
  }
  void on_move(const Entity&, uint64_t) override { ++moves; }
  void on_destroy(uint64_t, uint64_t) override { ++destroys; }
};

static void test_world() {
  const uint64_t wolf = 0xF130000123000456ull, chest = 0xF110000777000001ull;
  World world;
  Recorder recorder;
  world.set_listener(&recorder);

  // One packet: a living unit and a stationary game object.
  Writer w;
  w.u32(2);
  w.u8(2);  // Create.
  packed(w, wolf);
  w.u8(3);                             // Unit.
  w.u16(0x20);                         // Living.
  w.u32(0).u16(0).u32(1000);           // Movement flags, extra, time.
  w.f32(10).f32(20).f32(30).f32(1.5f); // Position, orientation.
  w.u32(0);                            // Fall time.
  for (int i = 0; i < 9; ++i) w.f32(static_cast<float>(i + 1));
  // Fields 0,1 (guid), 3 (entry), 0x18 (health), 0x20 (max health), 0x36 (level).
  w.u8(2).u32(0x0100000b).u32(0x00400001);
  w.u32(static_cast<uint32_t>(wolf)).u32(static_cast<uint32_t>(wolf >> 32)).u32(299);
  w.u32(42).u32(55).u32(2);
  w.u8(2);
  packed(w, chest);
  w.u8(5);            // Game object.
  w.u16(0x40 | 0x200); // Stationary, rotation.
  w.f32(1).f32(2).f32(3).f32(0);
  w.u64(0);
  w.u8(1).u32(0x8).u32(2843);  // Entry only.
  std::string error;
  CHECK(world.apply_update(w, false, 1000, &error));
  CHECK(world.entities().size() == 2 && recorder.creates == 2);
  const Entity* e = world.find(wolf);
  CHECK(e && e->type == ObjectType::unit && e->entry() == 299 && e->health() == 42 &&
        e->max_health() == 55 && e->level() == 2 && e->position.y == 20 && e->speeds[kRun] == 2);
  CHECK(world.find(chest) && world.find(chest)->entry() == 2843 && world.find(chest)->position.z == 3);
  CHECK(world.count(ObjectType::unit) == 1 && world.count(ObjectType::gameobject) == 1);

  // A compressed values update: the wolf drops to 7 health.
  Writer v;
  v.u32(1).u8(0);
  packed(v, wolf);
  v.u8(1).u32(0x01000000).u32(7);
  Bytes deflated(compressBound(v.data().size()));
  uLongf deflated_len = deflated.size();
  compress(deflated.data(), &deflated_len, v.data().data(), v.data().size());
  Writer c;
  c.u32(static_cast<uint32_t>(v.data().size())).bytes({deflated.data(), deflated_len});
  CHECK(world.apply_update(c, true, 1100, &error));
  CHECK(world.find(wolf)->health() == 7 && world.find(wolf)->max_health() == 55);
  CHECK(recorder.values == 1 && recorder.last_changed == std::vector<uint16_t>{0x18});

  // It runs 20 yards along +x over 4 s through one packed waypoint that sits
  // 2 yards to the side of the midpoint.
  Writer m;
  packed(m, wolf);
  m.u8(0).f32(10).f32(20).f32(30).u32(77).u8(0);
  m.u32(0x1000).u32(4000).u32(2);
  m.f32(30).f32(20).f32(30);
  m.u32(static_cast<uint32_t>((-8 & 0x7ff) << 11));  // y offset -2 yd => waypoint y = 22.
  CHECK(world.apply_monster_move(m, 2000));
  e = world.find(wolf);
  CHECK(e->spline.path.size() == 3 && e->spline.path[1].x == 20 && e->spline.path[1].y == 22);
  CHECK(e->spline.active(3000) && !e->spline.active(6000));
  Vec3 mid = e->position_at(4000), end = e->position_at(9000);
  CHECK(mid.x > 19.9f && mid.x < 20.1f && mid.y > 21.9f && end.x == 30 && end.y == 20);
  CHECK(world.units_near({10, 20, 30}, 5, 2000).size() == 1);
  CHECK(world.units_near({10, 20, 30}, 5, 6000).empty());

  // A stop pins it where the server says.
  Writer stop;
  packed(stop, wolf);
  stop.u8(0).f32(15).f32(21).f32(30).u32(78).u8(1);
  CHECK(world.apply_monster_move(stop, 3000));
  CHECK(world.find(wolf)->position_at(9000).x == 15);

  // Truncated input is refused without disturbing what is known.
  Bytes cut(w.data().begin(), w.data().begin() + 40);
  CHECK(!world.apply_update(cut, false, 3100, &error));
  CHECK(world.entities().size() == 2 && world.stats().decode_errors == 1);

  // Out of range removes it; the swap-remove keeps the other findable.
  Writer gone;
  gone.u32(1).u8(4).u32(1);
  packed(gone, wolf);
  CHECK(world.apply_update(gone, false, 3200, &error));
  CHECK(!world.find(wolf) && world.find(chest) && recorder.destroys == 1);
  Writer destroy;
  destroy.u64(chest).u8(0);
  world.apply_destroy(destroy, 3300);
  CHECK(world.entities().empty() && world.count(ObjectType::gameobject) == 0);
}

static void test_loop_and_resolver() {
  Loop loop;
  int fired = 0;
  std::vector<Loop::TimerId> ids;
  for (int i = 0; i < 1000; ++i) ids.push_back(loop.after(5, [&] { ++fired; }));
  for (size_t i = 0; i < ids.size(); i += 2) loop.cancel(ids[i]);
  int repeats = 0;
  Loop::TimerId repeating = 0;
  repeating = loop.after(1, [&] {
    if (++repeats == 3) loop.cancel(repeating);
  }, 1);
  // A host name goes through the resolver thread and still reports failure
  // through `closed` when nothing listens.
  TcpStream stream(loop);
  std::string closed_reason, error;
  TcpStream::Events events;
  events.closed = [&](const std::string& reason) { closed_reason = reason; };
  CHECK(stream.connect("localhost", 1, std::move(events), &error));
  loop.after(400, [&] { loop.stop(); });
  loop.run();
  CHECK(fired == 500);
  CHECK(repeats == 3);
  CHECK(!closed_reason.empty() && !stream.is_open());
}

int main() {
  test_primitives();
  test_srp6_roundtrip();
  test_realm_list();
  test_warden_handshake();
  test_bus();
  test_world();
  test_loop_and_resolver();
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
