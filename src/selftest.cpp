// Offline checks for the pieces that must be bit-exact. No server needed.
#include <sys/stat.h>
#include <unistd.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "bus/bus.h"
#include <zlib.h>

#include "crypto/crypto.h"
#include "base/log.h"
#include "brain/brain.h"
#include "data/spells.h"
#include "game/caster.h"
#include "game/loot.h"
#include "game/names.h"
#include "game/mover.h"
#include "game/world.h"
#include "net/opcodes.h"
#include "spectator/spectator.h"
#include "nav/nav.h"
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

static void test_mover() {
  Loop loop;
  std::vector<uint32_t> sent;
  std::vector<Bytes> bodies;
  std::string finished;
  Mover mover(loop, Mover::Hooks{
                        [&](uint32_t opcode, ByteView body) {
                          sent.push_back(opcode);
                          bodies.emplace_back(body.begin(), body.end());
                          return true;
                        },
                        [] { return 1234u; }, nullptr, nullptr,
                        [&](bool arrived, const std::string& why) {
                          finished = arrived ? "arrived" : why;
                          if (arrived) {}
                        }});
  CHECK(!mover.follow({{0, 0, 0}, {10, 0, 0}}));  // Not placed yet.
  mover.place(7, {0, 0, 0}, 0);
  mover.set_speed(kRun, 100);  // Fast, to keep the test short.

  // An L-shaped run: 20 yd east, then 10 yd north.
  CHECK(mover.follow({{0, 0, 0}, {20, 0, 0}, {20, 10, 5}}));
  CHECK(sent.size() == 1 && sent[0] == op::MSG_MOVE_START_FORWARD);  // Already facing east.
  loop.after(120, [&] {
    // The server slows us mid-run; we acknowledge with the new speed.
    Writer order;
    order.u8(1).u8(7).u32(9).u8(0).f32(50);
    CHECK(mover.handle(op::SMSG_FORCE_RUN_SPEED_CHANGE, order));
    CHECK(mover.speed(kRun) == 50);
  });
  loop.after(1500, [&] { loop.stop(); });
  loop.run();
  CHECK(finished == "arrived" && !mover.moving());
  Vec3 at = mover.position();
  CHECK(at.x == 20 && at.y == 10 && at.z == 5);
  CHECK(sent.back() == op::MSG_MOVE_STOP);
  int facings = 0, acks = 0;
  for (uint32_t opcode : sent) {
    facings += opcode == op::MSG_MOVE_SET_FACING;
    acks += opcode == op::CMSG_FORCE_RUN_SPEED_CHANGE_ACK;
  }
  CHECK(facings == 1 && acks == 1);
  // The stop states the final position with no movement flags.
  Reader r(bodies.back());
  CHECK(r.packed_guid() == 7);
  MovementInfo info;
  CHECK(read_movement_info(r, &info) && r.done());
  CHECK(info.flags == 0 && info.time == 1234 && info.position.x == 20 && info.position.y == 10);

  // A stop mid-run reports where we actually got to.
  sent.clear();
  mover.set_speed(kRun, 10);
  CHECK(mover.follow({{20, 10, 5}, {120, 10, 5}}));
  loop.after(300, [&] {
    mover.stop();
    loop.stop();
  });
  loop.run();
  at = mover.position();
  CHECK(finished == "stopped" && at.x > 22 && at.x < 25 && sent.back() == op::MSG_MOVE_STOP);

  // Rooted: the path is kept, no ground is covered, and it resumes on release.
  CHECK(mover.follow({at, {at.x + 3, at.y, at.z}}));
  Writer root;
  root.u8(1).u8(7).u32(11);
  CHECK(mover.handle(op::SMSG_FORCE_MOVE_ROOT, root) && mover.rooted());
  float held = mover.position().x;
  loop.after(250, [&] {
    CHECK(mover.position().x == held && mover.moving());
    CHECK(mover.handle(op::SMSG_FORCE_MOVE_UNROOT, root) && !mover.rooted());
  });
  loop.after(900, [&] { loop.stop(); });
  loop.run();
  CHECK(finished == "arrived" && mover.position().x == at.x + 3);
}

static void test_caster() {
  const uint64_t me = 7, foe = 0xF130000123000456ull;
  World world;
  std::vector<Bytes> sent;
  bool connected = true;
  Caster caster(world, [&](uint32_t opcode, ByteView body) {
    if (!connected) return false;
    CHECK(opcode == op::CMSG_CAST_SPELL);
    sent.emplace_back(body.begin(), body.end());
    return true;
  });
  caster.set_self(me);

  Writer book;
  book.u8(0).u16(2).u32(635).u16(0).u32(21084).u16(0).u16(0);
  CHECK(caster.handle(op::SMSG_INITIAL_SPELLS, book, 0));
  CHECK(caster.knows(635) && caster.knows(21084) && !caster.knows(78));

  // Three presses of the same spell in a row: three packets, three identities.
  SpellTarget at_foe;
  at_foe.unit = foe;
  uint64_t a = caster.press(635, at_foe, 1000);
  uint64_t b = caster.press(635, at_foe, 1050);
  uint64_t c = caster.press(635, at_foe, 1100);
  CHECK(sent.size() == 3 && a != b && b != c);
  CHECK(caster.find(a)->wire_id != caster.find(b)->wire_id);
  // Wire form: id, spell, flags, unit mask, packed guid.
  Reader wire(sent[0]);
  CHECK(wire.u8() == caster.find(a)->wire_id && wire.u32() == 635 && wire.u8() == 0 &&
        wire.u32() == 0x2 && wire.packed_guid() == foe && wire.done());

  // The server starts the first, rejects the other two, then fires the first.
  auto start_or_go = [&](uint8_t wire_id, uint32_t time, bool go) {
    Writer w;
    w.u8(1).u8(7).u8(1).u8(7).u8(wire_id).u32(635).u32(0).u32(time);
    if (go) w.u8(1).u64(foe).u8(0);
    return w;
  };
  auto failed = [&](uint8_t wire_id, uint8_t reason) {
    Writer w;
    w.u8(wire_id).u32(635).u8(reason);
    return w;
  };
  CHECK(caster.handle(op::SMSG_SPELL_START, start_or_go(caster.find(a)->wire_id, 2500, false), 1200));
  CHECK(caster.handle(op::SMSG_CAST_FAILED, failed(caster.find(b)->wire_id, 0x77), 1210));
  CHECK(caster.handle(op::SMSG_CAST_FAILED, failed(caster.find(c)->wire_id, 0x77), 1220));
  CHECK(caster.find(a)->stage == Press::Stage::started && caster.find(a)->cast_time_ms == 2500);
  CHECK(caster.find(b)->stage == Press::Stage::failed && caster.find(b)->fail_reason == 0x77 &&
        !caster.find(b)->interrupted);
  CHECK(caster.handle(op::SMSG_SPELL_GO, start_or_go(caster.find(a)->wire_id, 0, true), 3700));
  CHECK(caster.find(a)->stage == Press::Stage::launched && caster.find(a)->hits == 1 &&
        caster.find(a)->resolved_ms == 3700);
  // The earlier failures are untouched by the later success.
  CHECK(caster.find(c)->stage == Press::Stage::failed);

  // A started cast that is then interrupted says so.
  uint64_t d = caster.press(635, at_foe, 5000);
  caster.handle(op::SMSG_SPELL_START, start_or_go(caster.find(d)->wire_id, 2500, false), 5100);
  Writer interrupt;
  interrupt.u8(1).u8(7).u8(caster.find(d)->wire_id).u32(635).u8(0x28);
  caster.handle(op::SMSG_SPELL_FAILURE, interrupt, 6000);
  CHECK(caster.find(d)->stage == Press::Stage::failed && caster.find(d)->interrupted);

  // Silence becomes unknown, never an assumed success or failure.
  uint64_t e = caster.press(21084, {}, 10000);
  caster.expire(20000);
  CHECK(caster.find(e)->stage == Press::Stage::sent);
  caster.expire(30000);
  CHECK(caster.find(e)->stage == Press::Stage::unknown);

  // With no connection the press is still recorded, as not sent.
  connected = false;
  uint64_t f = caster.press(635, at_foe, 31000);
  CHECK(caster.find(f)->stage == Press::Stage::not_sent);
  connected = true;

  // 129 unanswered presses: the first is still there and takes its own reply.
  uint64_t first = caster.press(635, at_foe, 40000);
  uint8_t first_wire = caster.find(first)->wire_id;
  for (int i = 0; i < 128; ++i) caster.press(635, at_foe, 40000);
  CHECK(caster.find(first) && caster.find(first)->pending());
  caster.handle(op::SMSG_CAST_FAILED, failed(first_wire, 0x61), 40050);
  CHECK(caster.find(first)->stage == Press::Stage::failed && caster.find(first)->fail_reason == 0x61);

  // A press left unanswered until its wire identity comes round again is
  // marked unknown, and a reply carrying that identity is then pinned on
  // neither press: the newer one must not inherit a result that may be the
  // older one's.
  uint64_t old = caster.press(635, at_foe, 41000);
  uint8_t old_wire = caster.find(old)->wire_id;
  uint64_t newest = 0;
  for (int i = 0; i < 255; ++i) newest = caster.press(635, at_foe, 41001);
  CHECK(caster.find(newest)->wire_id == old_wire && caster.find(newest)->ambiguous_wire);
  CHECK(caster.find(old) && caster.find(old)->stage == Press::Stage::unknown);
  caster.handle(op::SMSG_SPELL_GO, start_or_go(old_wire, 0, true), 41100);
  CHECK(caster.find(newest)->stage == Press::Stage::unknown && !caster.find(newest)->note.empty());
  // A different spell on a reused identity is distinguishable, so not ambiguous.
  caster.expire(100000);  // Everything above is now answered or unknown.

  // The cast underway survives a rejected second press, an unrelated
  // instant launch and a truncated packet, and ends on its own result.
  struct Casts : WorldListener {
    std::vector<CastEvent> events;
    void on_cast(const CastEvent& e) override { events.push_back(e); }
  } casts;
  World seen;
  seen.set_listener(&casts);
  Writer self_create;
  self_create.u32(1).u8(2);
  packed(self_create, me);
  self_create.u8(4).u16(0x40).f32(0).f32(0).f32(0).f32(0);
  self_create.u8(1).u32(0x8).u32(0);
  std::string create_error;
  CHECK(seen.apply_update(self_create, false, 0, &create_error));
  Caster healer(seen, [](uint32_t, ByteView) { return true; });
  healer.set_self(me);
  auto packet = [&](uint32_t spell, uint8_t wire_id, uint32_t time, bool go) {
    Writer w;
    w.u8(1).u8(7).u8(1).u8(7).u8(wire_id).u32(spell).u32(0).u32(time);
    if (go) w.u8(1).u64(foe).u8(0);
    return w;
  };
  uint64_t heal_a = healer.press(635, at_foe, 200000);
  uint8_t wire_a = healer.find(heal_a)->wire_id;
  healer.handle(op::SMSG_SPELL_START, packet(635, wire_a, 2500, false), 200100);
  CHECK(seen.find(me)->casting_spell == 635 && seen.find(me)->casting_until_ms == 202600);
  uint64_t heal_b = healer.press(635, at_foe, 200500);  // Same spell, mid-cast.
  Writer reject;
  reject.u8(healer.find(heal_b)->wire_id).u32(635).u8(0x8f);
  healer.handle(op::SMSG_CAST_FAILED, reject, 200600);
  CHECK(healer.find(heal_b)->stage == Press::Stage::failed);
  CHECK(seen.find(me)->casting_spell == 635);  // A is still being cast.
  healer.handle(op::SMSG_SPELL_GO, packet(20154, 0, 0, true), 200700);  // An unrelated proc.
  CHECK(seen.find(me)->casting_spell == 635 && healer.find(heal_a)->stage == Press::Stage::started);
  Writer truncated;
  truncated.u8(1).u8(7).u8(1).u8(7).u8(wire_a).u32(635).u32(0).u32(0).u8(3).u64(foe);
  healer.handle(op::SMSG_SPELL_GO, truncated, 200800);
  CHECK(seen.find(me)->casting_spell == 635 && healer.find(heal_a)->stage == Press::Stage::started);
  healer.handle(op::SMSG_SPELL_GO, packet(635, wire_a, 0, true), 202600);
  CHECK(seen.find(me)->casting_spell == 0 && healer.find(heal_a)->stage == Press::Stage::launched);
  // A spectator replaying the events reconstructs the same active cast.
  uint32_t replay_spell = 0;
  uint8_t replay_wire = 0;
  for (const CastEvent& ev : casts.events) {
    CHECK(ev.at_ms >= 200100 && ev.caster == me);
    if (ev.kind == CastEvent::started) {
      replay_spell = ev.spell, replay_wire = ev.wire_id;
    } else if (ev.spell == replay_spell && ev.wire_id == replay_wire) {
      replay_spell = 0;
    }
  }
  CHECK(casts.events.size() == 4 && casts.events[0].kind == CastEvent::started &&
        casts.events[0].cast_time_ms == 2500 && replay_spell == 0);

  // Cooldowns are recorded as observations only.
  Writer cooldown;
  cooldown.u64(me).u8(0).u32(635).u32(8000);
  caster.handle(op::SMSG_SPELL_COOLDOWN, cooldown, 50000);
  CHECK(caster.cooldown_left(635, 51000) == 7000 && caster.cooldown_left(635, 60000) == 0);
  size_t before = sent.size();
  caster.press(635, at_foe, 51000);  // Pressed on cooldown: still sent.
  CHECK(sent.size() == before + 1);
}

static void test_auras_and_combat() {
  const uint64_t wolf = 0xF130000123000456ull;
  World world;
  Writer create;
  create.u32(1).u8(2);
  packed(create, wolf);
  create.u8(3).u16(0x40).f32(1).f32(2).f32(3).f32(0);
  create.u8(1).u32(0x8).u32(299);
  std::string error;
  CHECK(world.apply_update(create, false, 1000, &error));

  // Full aura list: a self-cast untimed buff and a timed debuff from player 7.
  Writer all;
  packed(all, wolf);
  all.u8(0).u32(1111).u8(0x08 | 0x10).u8(5).u8(1);
  all.u8(3).u32(2222).u8(0x80 | 0x20).u8(1).u8(2).u8(1).u8(7).u32(12000).u32(9000);
  CHECK(world.apply_auras(all, true, 1000));
  const Entity* e = world.find(wolf);
  CHECK(e->auras.size() == 2 && e->aura(1111)->caster == wolf && !e->aura(1111)->expires_ms);
  CHECK(e->aura(2222)->harmful() && e->aura(2222)->stacks == 2 && e->aura(2222)->caster == 7 &&
        e->aura(2222)->expires_ms == 10000);
  // One slot refreshed, then removed.
  Writer one;
  packed(one, wolf);
  one.u8(3).u32(2222).u8(0x80 | 0x20).u8(1).u8(3).u8(1).u8(7).u32(12000).u32(12000);
  CHECK(world.apply_auras(one, false, 2000) && world.find(wolf)->aura(2222)->stacks == 3);
  Writer gone;
  packed(gone, wolf);
  gone.u8(3).u32(0);
  CHECK(world.apply_auras(gone, false, 3000) && !world.find(wolf)->aura(2222) &&
        world.find(wolf)->auras.size() == 1);

  // A malformed replacement leaves the previous set exactly as it was.
  Writer bad;
  packed(bad, wolf);
  bad.u8(5).u32(3333).u8(0x08 | 0x10).u8(1).u8(1);
  bad.u8(6).u32(4444).u8(0x80);  // Cut off mid-entry.
  size_t errors_before = world.stats().decode_errors;
  CHECK(!world.apply_auras(bad, true, 3500));
  CHECK(world.find(wolf)->auras.size() == 1 && world.find(wolf)->aura(1111) &&
        !world.find(wolf)->aura(3333) && world.stats().decode_errors == errors_before + 1);

  Writer swing;
  swing.u32(2);
  packed(swing, 7);
  packed(swing, wolf);
  swing.u32(13).u32(0xffffffff).u8(1);
  CHECK(world.apply_combat(op::SMSG_ATTACKERSTATEUPDATE, swing, 4000));
  Writer heal;
  packed(heal, 7);
  packed(heal, 9);
  heal.u32(635).u32(50).u32(20).u32(0).u8(0).u8(0);
  CHECK(world.apply_combat(op::SMSG_SPELLHEALLOG, heal, 4100));
  const auto& log = world.combat_log();
  CHECK(log.size() == 2 && log[0].kind == CombatEvent::melee && log[0].source == 7 &&
        log[0].target == wolf && log[0].amount == 13 && log[0].over == 0);
  CHECK(log[1].kind == CombatEvent::heal && log[1].source == 9 && log[1].target == 7 &&
        log[1].spell == 635 && log[1].amount == 50 && log[1].over == 20);
}

static void test_brain() {
  using namespace brain;
  const uint64_t me = 7, near_wolf = 0xF130000123000001ull, far_wolf = 0xF130000123000002ull;
  Loop loop;
  World world;
  auto create = [&](uint64_t guid, uint8_t type, float x, float y, uint32_t health) {
    Writer w;
    w.u32(1).u8(2);
    packed(w, guid);
    w.u8(type).u16(0x40).f32(x).f32(y).f32(0).f32(0);
    w.u8(1).u32(1u << 24).u32(health);  // One mask word: field 0x18, health.
    std::string error;
    CHECK(world.apply_update(w, false, 1000, &error));
  };
  create(me, 4, 0, 0, 60);
  create(far_wolf, 3, 0, 30, 42);
  create(near_wolf, 3, 10, 0, 40);
  create(0xF130000123000003ull, 3, 500, 0, 42);  // Out of view.
  Caster caster(world, [](uint32_t, ByteView) { return true; });
  caster.set_self(me);
  Mover mover(loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; },
                                 nullptr, nullptr, nullptr});
  mover.place(me, {0, 0, 0}, 0);
  SpellTarget target;
  target.unit = near_wolf;
  caster.press(78, target, 1500, 99);

  Observation o;
  SelfView self{me, 0, 1, 1, 1, true, near_wolf};
  Party party;
  build_observation(self, world, caster, mover, party, {78, 6603}, 5, 2000, &o);
  CHECK(o.magic == kObservationMagic && o.version == kVersion && o.size == sizeof(Observation));
  CHECK(o.tick == 5 && o.guid == me && o.health == 60 && o.attacking && o.attack_target == near_wolf);
  CHECK(o.unit_count == 2 && o.units[0].guid == near_wolf && o.units[1].guid == far_wolf);
  CHECK(o.units[0].distance == 10 && std::fabs(o.units[0].bearing) < 0.001f && o.units[0].health == 40);
  CHECK(std::fabs(o.units[1].bearing - 1.5708f) < 0.001f && o.units[2].guid == 0);  // To the left.
  CHECK(o.bar[0].spell == 78 && !o.bar[0].known && o.bar[1].spell == 6603 && o.bar[2].spell == 0);
  CHECK(o.presses[0].spell == 78 && o.presses[0].tag == 99 && o.presses[0].stage == 1 &&
        o.presses[0].age_s == 0.5f && o.presses[1].id == 0);

  // An external brain: the observation goes out as one datagram, and the
  // service's actions come back and are applied. Other senders are ignored.
  std::string dir = strf("/tmp/wb-selftest-brain-%d", getpid());
  std::string error;
  struct Sink : ActionSink {
    std::vector<Action> got;
    uint64_t act(const Action& a, std::string*) override {
      got.push_back(a);
      return 1;
    }
  } sink;
  Bus character(loop), service(loop), stranger(loop);
  std::unique_ptr<Brain> brain_ptr;
  size_t observations = 0;
  CHECK(character.open(dir, "body", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    brain_ptr->on_message(m, sink);
    if (sink.got.size() == 2) loop.stop();
  }, &error));
  CHECK(service.open(dir, "service", [&](const bus::Message& m, const sockaddr_un& from, socklen_t len) {
    CHECK(m.kind == bus::kObservation && m.body.size() == sizeof(Observation) && m.sender_guid == me);
    Observation got;
    memcpy(&got, m.body.data(), sizeof(got));
    CHECK(got.tick == 5 && got.units[0].guid == near_wolf);
    ++observations;
    Writer reply;
    ActionsHeader header{kActionsMagic, kVersion, 2, got.tick};
    Action attack{}, cast{};
    attack.kind = kAttack, attack.guid = got.units[0].guid;
    cast.kind = kCast, cast.spell = 78, cast.tag = 7, cast.guid = got.units[0].guid;
    reply.bytes({reinterpret_cast<const uint8_t*>(&header), sizeof(header)});
    reply.bytes({reinterpret_cast<const uint8_t*>(&attack), sizeof(attack)});
    reply.bytes({reinterpret_cast<const uint8_t*>(&cast), sizeof(cast)});
    // The stranger tries first and must be ignored.
    stranger.send_to_path(character.path(), bus::kActions, 0, 0, 0, reply);
    service.reply(from, len, bus::kActions, 0, m.seq, 0, reply);
  }, &error));
  CHECK(stranger.open(dir, "stranger", [](const bus::Message&, const sockaddr_un&, socklen_t) {}, &error));
  CHECK(!make_brain("bogus", BrainContext{&character, dir, "body", me}, &error) && !error.empty());
  CHECK(!make_brain("none", BrainContext{&character, dir, "body", me}, &error) && error.empty());
  brain_ptr = make_brain("external:" + service.path(), BrainContext{&character, dir, "body", me}, &error);
  CHECK(brain_ptr != nullptr);
  brain_ptr->decide(o, sink);
  loop.after(1000, [&] { loop.stop(); });
  loop.run();
  CHECK(observations == 1 && sink.got.size() == 2);
  if (sink.got.size() == 2)
    CHECK(sink.got[0].kind == kAttack && sink.got[0].guid == near_wolf && sink.got[1].kind == kCast &&
          sink.got[1].spell == 78 && sink.got[1].tag == 7);
  CHECK(brain_ptr->status().find("rejected_senders=1") != std::string::npos);
  // With no service listening the character just carries on.
  service.close();
  brain_ptr->decide(o, sink);
  CHECK(brain_ptr->status().find("undelivered=1") != std::string::npos);
  character.close();
  stranger.close();
  rmdir(dir.c_str());
}

static void write_file(const std::string& path, const char* text) {
  FILE* f = fopen(path.c_str(), "w");
  fputs(text, f);
  fclose(f);
}

static void test_lua_brain() {
  using namespace brain;
  std::string dir = strf("/tmp/wb-selftest-lua-%d", getpid());
  mkdir(dir.c_str(), 0700);
  std::string script = dir + "/policy.lua", error;
  write_file(dir + "/helper.lua", "local m = {} function m.double(x) return x * 2 end return m");
  write_file(script, R"(
    local helper = include("helper")
    count = (count or 0) + 1            -- Survives a reload.
    seen = {}
    function decide(obs)
      seen.sandbox = io == nil and os == nil and loadstring == nil and dofile == nil and string.dump == nil
      seen.units = #obs.units
      seen.doubled = helper.double(obs.health)
      local wolf = obs.units[1]
      if obs.tick == 1 then
        assert(wolf.guid == "f130000123000001" and obs.attack_target == nil and wolf.distance == 10)
        assert(obs.bar[1].spell == 78 and obs.presses[1] == nil and wb.name == "Tester")
        assert(wb.attack(wolf.guid) == true)
        press = wb.cast(78, wolf.guid, 42)
        local ok, why = wb.approach("00000000deadbeef", 3)
        assert(ok == nil and why == "no such unit")
      elseif obs.tick == 2 then
        error("deliberate")
      elseif obs.tick == 3 then
        while true do end
      else
        wb.stop()
      end
    end
    function on_input(text) wb.face(tonumber(text)) end
    function on_message(peer, text) heard = peer .. ":" .. text end
  )");

  struct Sink : ActionSink {
    std::vector<Action> got;
    uint64_t act(const Action& a, std::string* why) override {
      if (a.kind == kApproach) return *why = "no such unit", 0;
      got.push_back(a);
      return a.kind == kCast ? 17 : 1;
    }
  } sink;
  Loop loop;
  Bus bus(loop);
  BrainContext context{&bus, dir, "Tester", 7};
  CHECK(!make_brain("lua:" + dir + "/missing.lua", context, &error) && !error.empty());
  std::unique_ptr<Brain> lua = make_brain("lua:" + script, context, &error);
  CHECK(lua != nullptr);
  auto has = [&](const char* text) { return lua->status().find(text) != std::string::npos; };
  CHECK(has("revision=1") && has("lua_errors=0"));

  Observation o{};
  o.magic = kObservationMagic, o.version = kVersion, o.size = sizeof(o);
  o.guid = 7, o.health = 60, o.unit_count = 1;
  o.bar[0].spell = 78, o.bar[0].known = 1;
  o.units[0].guid = 0xF130000123000001ull, o.units[0].distance = 10, o.units[0].health = 42;

  o.tick = 1;
  lua->decide(o, sink);
  CHECK(has("lua_errors=0"));
  CHECK(sink.got.size() == 2 && sink.got[0].kind == kAttack && sink.got[0].guid == o.units[0].guid);
  if (sink.got.size() == 2)
    CHECK(sink.got[1].kind == kCast && sink.got[1].spell == 78 && sink.got[1].tag == 42 &&
          sink.got[1].guid == o.units[0].guid);

  // An error or a runaway loop costs that tick only.
  o.tick = 2;
  lua->decide(o, sink);
  CHECK(has("lua_errors=1") && has("deliberate"));
  o.tick = 3;
  lua->decide(o, sink);
  CHECK(has("lua_errors=2") && has("instruction budget exceeded"));
  o.tick = 4;
  lua->decide(o, sink);
  CHECK(has("lua_errors=2") && sink.got.size() == 3 && sink.got[2].kind == kStop);

  CHECK(lua->input("1.5", sink, &error) && sink.got.back().kind == kFace && sink.got.back().param == 1.5f);
  CHECK(!lua->input("not a number", sink, &error) && !error.empty());

  // A file that does not compile changes nothing; a good one takes over and
  // keeps the globals.
  write_file(script, "function decide(obs) this is not lua");
  CHECK(!lua->reload(&error) && has("revision=1"));
  size_t before = sink.got.size();
  o.tick = 5;
  lua->decide(o, sink);
  CHECK(sink.got.size() == before + 1 && sink.got.back().kind == kStop);  // Old policy still running.
  write_file(script, "count = count + 1  function decide(obs) if count == 2 and press == 17 then wb.stop_attack() end end");
  CHECK(lua->reload(&error) && has("revision=2"));
  lua->decide(o, sink);
  CHECK(sink.got.back().kind == kStopAttack);

  unlink((dir + "/helper.lua").c_str());
  unlink(script.c_str());
  rmdir(dir.c_str());
}

static void test_party() {
  using namespace brain;
  const uint64_t me = 0x84, healer = 0x85, far_friend = 0x86, wolf = 0xF130000123000001ull;
  auto group_list = [&](bool with_far) {
    Writer w;
    w.u8(0).u8(0).u8(0).u8(0).u64(0x1F50000000000001ull).u32(3).u32(with_far ? 2 : 1);
    w.cstr("Brenwyn").u64(healer).u8(1).u8(0).u8(0).u8(0);
    if (with_far) w.cstr("Farfriend").u64(far_friend).u8(1).u8(0).u8(0).u8(0);
    w.u64(me).u8(0).u64(0).u8(2).u8(0).u8(0).u8(0);
    return w;
  };
  Party party;
  Writer invite;
  invite.u8(1).cstr("Dalrend").u32(0).u8(0).u32(0);
  CHECK(party.apply_invite(invite) && party.invite_from == "Dalrend");
  CHECK(party.apply_group_list(group_list(true)));
  CHECK(party.in_group && party.leader == me && party.members.size() == 2 && party.invite_from.empty());
  CHECK(party.members[0].name == "Brenwyn" && party.members[0].online && party.find(far_friend));

  // Stats for the member out of view; a truncated list changes nothing.
  Writer stats;
  packed(stats, far_friend);
  stats.u32(0x001 | 0x002 | 0x004 | 0x100).u16(1).u32(30).u32(80).u16(static_cast<uint16_t>(-8900)).u16(100);
  CHECK(party.apply_member_stats(stats, false));
  CHECK(party.find(far_friend)->health == 30 && party.find(far_friend)->x == -8900 && party.find(far_friend)->y == 100);
  Writer cut = group_list(true);
  cut.data().resize(cut.data().size() - 20);
  CHECK(!party.apply_group_list(cut) && party.members.size() == 2);
  CHECK(party.apply_group_list(group_list(true)) && party.find(far_friend)->health == 30);  // Stats kept.

  // In the observation: the member in view is read from the world, the far
  // one from stats, and a member in view keeps a unit slot.
  Loop loop;
  World world;
  auto create = [&](uint64_t guid, uint8_t type, float x, float y, uint32_t health) {
    Writer w;
    w.u32(1).u8(2);
    packed(w, guid);
    w.u8(type).u16(0x40).f32(x).f32(y).f32(0).f32(0);
    w.u8(1).u32(1u << 24).u32(health);
    std::string error;
    CHECK(world.apply_update(w, false, 1000, &error));
  };
  create(me, 4, -8850, 100, 60);
  create(healer, 4, -8850, 150, 68);  // 50 yd away, farther than every wolf.
  for (uint32_t i = 0; i < 30; ++i) create(wolf + i, 3, -8850 + static_cast<float>(i + 1), 100, 42);
  Caster caster(world, [](uint32_t, ByteView) { return true; });
  Mover mover(loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr, nullptr, nullptr});
  mover.place(me, {-8850, 100, 0}, 0);
  Observation o;
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o);
  CHECK(o.party_leader == me && o.is_leader && o.party_count == 2 && o.unit_count == kUnitSlots);
  CHECK(o.party[0].guid == healer && o.party[0].in_view && o.party[0].health == 68 &&
        o.party[0].distance == 50 && std::string(o.party[0].name) == "Brenwyn");
  CHECK(o.party[0].unit_slot == kUnitSlots - 1 && o.units[kUnitSlots - 1].guid == healer &&
        o.units[kUnitSlots - 1].in_party && !o.units[0].in_party && o.units[0].distance == 1);
  CHECK(o.party[1].guid == far_friend && !o.party[1].in_view && o.party[1].unit_slot == 255 &&
        o.party[1].health == 30 && o.party[1].has_position && o.party[1].distance == 50);

  // A member beyond the brain's view radius but still known to the world
  // model is observed all the same.
  create(far_friend, 4, -8850, 190, 55);
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 2, 2000, &o);
  CHECK(o.party[1].in_view && o.party[1].health == 55 && o.party[1].distance == 90 &&
        o.units[o.party[1].unit_slot].guid == far_friend && o.unit_count == kUnitSlots);
  Writer far_gone;
  far_gone.u64(far_friend).u8(0);
  world.apply_destroy(far_gone, 2000);
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o);

  // Lua sees the party, answers an invitation, and tells its members.
  std::string dir = strf("/tmp/wb-selftest-party-%d", getpid()), error;
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/p.lua", R"(
    function on_invite(name) if name == "Dalrend" then wb.accept_invite() else wb.decline_invite() end end
    function decide(obs)
      local m = obs.party[1]
      assert(obs.is_leader and obs.party_leader == obs.guid and #obs.party == 2)
      assert(m.name == "Brenwyn" and m.in_view and obs.units[m.unit].guid == m.guid and obs.units[m.unit].in_party)
      assert(obs.party[2].in_view == false and obs.party[2].z == nil and obs.party[2].distance == 50)
      assert(wb.tell_party("target none") == 1)   -- One member is listening.
      assert(wb.invite("Someone") == true)
      wb.leave_party()
    end
  )");
  struct Sink : ActionSink {
    std::vector<uint8_t> kinds;
    std::string invited;
    uint64_t act(const Action& a, std::string*) override { return kinds.push_back(a.kind), 1; }
    bool invite(std::string_view name) override { return invited = std::string(name), true; }
  } sink;
  Bus bus(loop), brenwyn(loop);
  std::string heard;
  CHECK(bus.open(dir, "Dalrend", [](const bus::Message&, const sockaddr_un&, socklen_t) {}, &error));
  CHECK(brenwyn.open(dir, "Brenwyn", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    if (m.kind == bus::kPolicy) heard.assign(reinterpret_cast<const char*>(m.body.data()), m.body.size());
  }, &error));
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/p.lua", BrainContext{&bus, dir, "Dalrend", me}, &error);
  CHECK(lua != nullptr);
  lua->on_invite("Dalrend", sink);
  lua->on_invite("Stranger", sink);
  CHECK(sink.kinds.size() == 2 && sink.kinds[0] == kAcceptInvite && sink.kinds[1] == kDeclineInvite);
  lua->decide(o, sink);
  CHECK(lua->status().find("lua_errors=0") != std::string::npos);
  CHECK(sink.invited == "Someone" && sink.kinds.back() == kLeaveParty);
  loop.after(50, [&] { loop.stop(); });
  loop.run();
  CHECK(heard == "target none");
  bus.close();
  brenwyn.close();
  unlink((dir + "/p.lua").c_str());
  rmdir(dir.c_str());
}

static void test_names_and_loot() {
  using namespace brain;
  // Names: asked for once, then served from the cache.
  Names& names = Names::get();
  CHECK(!names.creature(299) && names.take_wanted_creatures(8) == std::vector<uint32_t>{299});
  CHECK(!names.creature(299) && names.take_wanted_creatures(8).empty());
  Writer wolf;
  wolf.u32(299).cstr("Young Wolf").u8(0).u8(0).u8(0).cstr("").cstr("").u32(0).u32(1).u32(1).u32(0);
  CHECK(names.apply_creature(wolf) && names.creature(299) && names.creature(299)->name == "Young Wolf" &&
        names.creature(299)->type == 1);
  Writer missing;
  missing.u32(77777 | 0x80000000u);
  names.creature(77777);
  names.take_wanted_creatures(8);
  CHECK(names.apply_creature(missing) && !names.creature(77777) && names.take_wanted_creatures(8).empty());
  Writer fang;
  fang.u32(7073).u32(15).u32(0).u32(0xffffffff).cstr("Broken Fang").u8(0).u8(0).u8(0).u32(6002).u32(0);
  names.item(7073);
  CHECK(names.apply_item(fang) && names.item(7073)->name == "Broken Fang" && names.item(7073)->quality == 0);
  Writer cut;
  cut.u32(300).cstr("Half");
  CHECK(!names.apply_creature(cut) && !names.creature(300));

  // Loot: open, take the money and both items, close.
  const uint64_t corpse = 0xF130000123000001ull;
  std::vector<uint32_t> sent;
  Looter looter([&](uint32_t opcode, ByteView) { return sent.push_back(opcode), true; });
  auto response = [&](uint64_t guid, uint32_t gold, bool second_needs_roll) {
    Writer w;
    w.u64(guid).u8(1).u32(gold).u8(2);
    w.u8(0).u32(7073).u32(1).u32(0).u32(0).u32(0).u8(0);
    w.u8(1).u32(2672).u32(2).u32(0).u32(0).u32(0).u8(second_needs_roll ? 1 : 0);
    return w;
  };
  auto removed = [](uint8_t slot) {
    Writer w;
    w.u8(slot);
    return w;
  };
  uint64_t first = looter.open(corpse, 1000);
  CHECK(sent == std::vector<uint32_t>{op::CMSG_LOOT} && looter.last()->stage == LootAttempt::Stage::opening);
  CHECK(looter.handle(op::SMSG_LOOT_RESPONSE, response(corpse, 12, false), 1100));
  CHECK(looter.last()->stage == LootAttempt::Stage::taking && looter.last()->gold == 12 &&
        looter.last()->items.size() == 2 && sent.size() == 4 && sent[1] == op::CMSG_LOOT_MONEY &&
        sent[2] == op::CMSG_AUTOSTORE_LOOT_ITEM);
  looter.handle(op::SMSG_LOOT_REMOVED, removed(0), 1150);
  looter.handle(op::SMSG_LOOT_CLEAR_MONEY, {}, 1160);
  CHECK(looter.last()->stage == LootAttempt::Stage::taking);  // One item still to come.
  looter.handle(op::SMSG_LOOT_REMOVED, removed(1), 1200);
  CHECK(looter.last()->id == first && looter.last()->stage == LootAttempt::Stage::done &&
        looter.last()->taken() == 2 && looter.last()->gold_taken && sent.back() == op::CMSG_LOOT_RELEASE);

  // The server refuses (too far, not ours): failed, with its code.
  looter.open(corpse + 1, 2000);
  Writer refused;
  refused.u64(corpse + 1).u8(0).u8(4);
  looter.handle(op::SMSG_LOOT_RESPONSE, refused, 2050);
  CHECK(looter.last()->stage == LootAttempt::Stage::failed && looter.last()->error == 4);

  // No answer at all: unknown, never assumed either way.
  looter.open(corpse + 2, 3000);
  looter.expire(7000);
  CHECK(looter.last()->stage == LootAttempt::Stage::opening);
  looter.expire(9000);
  CHECK(looter.last()->stage == LootAttempt::Stage::unknown);

  // An item that needs a roll is left; the window is closed with it inside
  // and the attempt says so.
  looter.open(corpse + 3, 10000);
  looter.handle(op::SMSG_LOOT_RESPONSE, response(corpse + 3, 0, true), 10050);
  looter.handle(op::SMSG_LOOT_REMOVED, removed(0), 10100);
  CHECK(looter.last()->stage == LootAttempt::Stage::done && looter.last()->taken() == 1 &&
        looter.last()->items.size() == 2);
  // A full bag: the item never leaves, and the window is closed on timeout.
  looter.open(corpse + 4, 20000);
  looter.handle(op::SMSG_LOOT_RESPONSE, response(corpse + 4, 0, false), 20050);
  Writer bag_full;
  bag_full.u8(50).u64(0).u64(0).u8(0);
  looter.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, bag_full, 20100);
  looter.handle(op::SMSG_LOOT_REMOVED, removed(1), 20150);
  CHECK(looter.last()->stage == LootAttempt::Stage::taking && looter.last()->inventory_errors == 1);
  size_t before = sent.size();
  looter.expire(26000);
  CHECK(looter.last()->stage == LootAttempt::Stage::done && looter.last()->taken() == 1 &&
        !looter.last()->note.empty() && sent.size() == before + 1 && sent.back() == op::CMSG_LOOT_RELEASE);

  // In the observation.
  Loop loop;
  World world;
  Writer create;
  create.u32(1).u8(2);
  packed(create, 7);
  create.u8(4).u16(0x40).f32(0).f32(0).f32(0).f32(0);
  create.u8(1).u32(1u << 24).u32(60);
  std::string error;
  CHECK(world.apply_update(create, false, 1000, &error));
  Caster caster(world, [](uint32_t, ByteView) { return true; });
  Mover mover(loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr, nullptr, nullptr});
  mover.place(7, {0, 0, 0}, 0);
  Party party;
  Observation o;
  build_observation(SelfView{7, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {78}, 1, 27000, &o, &looter);
  CHECK(o.loot.guid == corpse + 4 && o.loot.stage == 3 && o.loot.items_taken == 1 && o.loot.items_left == 1 &&
        o.loot.age_s == 7 && o.bar[0].spell == 78 && !o.bar[0].has_data);
}

// Needs the client's DBC files; set WB_DBC_DIR to exercise it.
static void test_spell_data() {
  const char* dir = getenv("WB_DBC_DIR");
  if (!dir || !*dir) {
    fprintf(stderr, "spell data: skipped (set WB_DBC_DIR to the dbc directory)\n");
    return;
  }
  const SpellData* spells = spell_data(dir);
  CHECK(spells != nullptr && spell_data("/nonexistent") == nullptr && spell_data("") == nullptr);
  if (!spells) return;
  SpellInfo holy, strike, none;
  CHECK(spells->find(635, &holy) && holy.name == "Holy Light" && holy.rank == "Rank 1");
  CHECK(holy.power_type == 0 && holy.cost == 0 && holy.cost_percent == 29 && holy.cast_time_ms == 2500 &&
        holy.range_max == 40 && holy.cost_for(60) == 17);
  CHECK(spells->find(78, &strike) && strike.name == "Heroic Strike" && strike.power_type == 1 &&
        strike.cost == 150 && strike.cast_time_ms == 0);
  CHECK(!spells->find(2000000, &none) && spells->label(635) == "Holy Light (Rank 1)" && spells->label(2000000).empty());
  fprintf(stderr, "spell data: %zu spells\n", spells->count());
}

// A consumer that takes a snapshot and then follows the stream ends up with
// the same entities as the world model it is watching.
static void test_spectator() {
  const uint64_t me = 7, wolf = 0xF130000123000001ull, bear = 0xF130000123000002ull;
  std::string dir = strf("/tmp/wb-selftest-spec-%d", getpid());
  Loop loop;
  World world;
  Bus character(loop), viewer(loop);
  Spectator spectator(loop, character, world);
  world.set_listener(&spectator);
  spectator.set_identity(me, 0);
  SpectatorMirror live, replay;
  std::string error, text;
  CHECK(character.open(dir, "body", [](const bus::Message&, const sockaddr_un&, socklen_t) {}, &error));
  CHECK(viewer.open(dir + "/spectators", "viewer", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    CHECK(m.kind == bus::kSpectate && m.sender_guid == me);
    CHECK(live.apply(m.body, &text));
  }, &error));

  auto create = [&](uint64_t guid, uint8_t type, float x, uint32_t health, uint64_t now) {
    Writer w;
    w.u32(1).u8(2);
    packed(w, guid);
    w.u8(type).u16(0x40).f32(x).f32(0).f32(0).f32(0);
    w.u8(1).u32(1u << 24).u32(health);
    CHECK(world.apply_update(w, false, now, &error));
  };
  auto set_health = [&](uint64_t guid, uint32_t health, uint64_t now) {
    Writer w;
    w.u32(1).u8(0);
    packed(w, guid);
    w.u8(1).u32(1u << 24).u32(health);
    CHECK(world.apply_update(w, false, now, &error));
  };
  auto auras = [&](uint64_t guid, uint32_t spell, uint64_t now) {
    Writer w;
    packed(w, guid);
    w.u8(0).u32(spell).u8(0x80 | 0x20).u8(1).u8(1).u8(1).u8(7).u32(12000).u32(9000);
    CHECK(world.apply_auras(w, true, now));
  };

  // Nobody watching: nothing is encoded.
  create(me, 4, 0, 60, 1000);
  create(wolf, 3, 10, 42, 1000);
  auras(wolf, 2222, 1000);
  world.begin_cast(wolf, 5555, 9, 3000, 1500);
  CHECK(spectator.status().find("records=0") != std::string::npos);

  // Subscribe mid-cast, with an aura already up; record to a file as well.
  std::string file = dir + "/run.wbspec";
  CHECK(spectator.record(file, &error));
  CHECK(!spectator.record(file, &error));  // Never overwrites a recording.
  CHECK(spectator.record(file + "2", &error));
  spectator.subscribe(viewer.path());
  create(bear, 3, 30, 300, 2000);
  set_health(wolf, 20, 2100);
  world.apply_self_move(me, {5, 1, 0}, 0.5f, 1, 2200);
  auras(bear, 3333, 2300);
  Writer swing;
  swing.u32(2);
  packed(swing, me);
  packed(swing, wolf);
  swing.u32(13).u32(0).u8(1);
  CHECK(world.apply_combat(op::SMSG_ATTACKERSTATEUPDATE, swing, 2400));
  world.end_cast(wolf, 5555, 9, true, 4500);
  world.begin_cast(bear, 6666, 3, 2000, 4600);
  Writer gone;
  gone.u64(wolf).u8(0);
  world.apply_destroy(gone, 4700);
  spectator.flush();
  loop.after(100, [&] { loop.stop(); });
  loop.run();

  auto same = [&](const SpectatorMirror& mirror) {
    CHECK(mirror.synced() && mirror.gaps() == 0 && mirror.observer() == me);
    CHECK(mirror.entities().size() == world.entities().size());
    for (const Entity& e : world.entities()) {
      const Entity* m = mirror.find(e.guid);
      CHECK(m != nullptr);
      if (!m) continue;
      CHECK(m->type == e.type && m->health() == e.health() && m->move_flags == e.move_flags);
      CHECK(m->position.x == e.position.x && m->position.y == e.position.y && m->orientation == e.orientation);
      CHECK(m->casting_spell == e.casting_spell && m->casting_wire_id == e.casting_wire_id &&
            m->casting_until_ms == e.casting_until_ms);
      CHECK(m->auras.size() == e.auras.size());
      for (size_t i = 0; i < e.auras.size() && i < m->auras.size(); ++i)
        CHECK(m->auras[i].spell == e.auras[i].spell && m->auras[i].expires_ms == e.auras[i].expires_ms &&
              m->auras[i].caster == e.auras[i].caster);
      for (size_t i = 0; i < e.fields.size(); ++i) CHECK(m->u32(static_cast<uint16_t>(i)) == e.fields[i]);
    }
    CHECK(mirror.combat().size() == 1 && mirror.combat()[0].source == me && mirror.combat()[0].amount == 13);
  };
  CHECK(world.entities().size() == 2 && !world.find(wolf) && world.find(bear)->casting_spell == 6666);
  same(live);
  CHECK(text.find("starts spell 6666") != std::string::npos && text.find("hits") != std::string::npos);

  // The recording replays to the same state.
  spectator.stop_recording();
  FILE* f = fopen((file + "2").c_str(), "rb");
  char magic[8];
  CHECK(f && fread(magic, 1, 8, f) == 8 && memcmp(magic, spectate::kFileMagic, 8) == 0);
  uint32_t length = 0;
  Bytes batch;
  while (f && fread(&length, 4, 1, f) == 1) {
    batch.resize(length);
    CHECK(fread(batch.data(), 1, length, f) == length && replay.apply(batch));
  }
  if (f) fclose(f);
  same(replay);

  // A dead subscriber is dropped.
  CHECK(spectator.status().find("subscriber=") != std::string::npos);
  viewer.close();
  set_health(bear, 250, 5000);
  spectator.flush();
  CHECK(spectator.status().find("subscriber=") == std::string::npos);

  character.close();
  unlink(file.c_str());
  unlink((file + "2").c_str());
  rmdir((dir + "/spectators").c_str());
  rmdir(dir.c_str());
}

// Needs the realm's mmaps; skipped unless WB_NAV_DIR points at them.
static void test_nav() {
  const char* dir = getenv("WB_NAV_DIR");
  if (!dir || !*dir) {
    printf("nav: skipped (set WB_NAV_DIR to the mmaps directory)\n");
    return;
  }
  NavMap* map = nav_map(dir, 0);
  CHECK(map && map->ok());
  if (!map || !map->ok()) return;
  // The human starting spot in Northshire Valley.
  Vec3 spawn{-8949.95f, -132.49f, 90.0f};
  CHECK(map->ground(&spawn, 10));
  CHECK(std::fabs(spawn.z - 83.53f) < 1.5f);
  NavMap::Path path;
  std::string error;
  Vec3 goal{-8900.0f, -120.0f, 82.0f};
  bool found = map->find_path(spawn, goal, &path, &error);
  CHECK(found);
  if (found) {
    CHECK(path.points.size() >= 2 && path.length > 40 && path.length < 200);
    CHECK(distance(path.points.front(), spawn) < 3);
    printf("nav: ground z %.2f, %zu waypoints, %.1f yd%s, %zu tiles mapped\n", spawn.z,
           path.points.size(), path.length, path.partial ? " (partial)" : "", map->tiles_loaded());
  } else {
    printf("nav: %s\n", error.c_str());
  }
  Vec3 nowhere{-8949.95f, -132.49f, 400.0f};
  CHECK(!map->ground(&nowhere, 4));
}

int main() {
  test_primitives();
  test_srp6_roundtrip();
  test_realm_list();
  test_warden_handshake();
  test_bus();
  test_world();
  test_loop_and_resolver();
  test_mover();
  test_caster();
  test_auras_and_combat();
  test_brain();
  test_lua_brain();
  test_party();
  test_names_and_loot();
  test_spell_data();
  test_spectator();
  test_nav();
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
