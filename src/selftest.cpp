// Offline checks for the pieces that must be bit-exact. No server needed.
#include <set>
#include <arpa/inet.h>
#include <netinet/tcp.h>
#include <netinet/in.h>
#include <signal.h>
#include <sys/wait.h>
#include <sys/un.h>
#include <sys/socket.h>
#include <fstream>
#include <ctime>
#include <filesystem>

extern "C" {
#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"
}
#include <atomic>
#include <thread>
#include <fcntl.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cmath>
#include <chrono>
#include <cstdio>
#include <map>
#include <cstdlib>
#include <cstring>

#include "bus/bus.h"
#include "bus/relay.h"
#include "net/way.h"
#include <zlib.h>

#include "crypto/crypto.h"
#include "base/disk.h"
#include "base/log.h"
#include "brain/advisor.h"
#include "brain/lua_pool.h"
#include "brain/brain.h"
#include "brain/recorder.h"
#include "brain/senses.h"
#include "data/spells.h"
#include "data/taxi.h"
#include "data/transports.h"
#include "game/caster.h"
#include "game/character.h"
#include "game/config.h"
#include "game/errands.h"
#include "game/items.h"
#include "game/loot.h"
#include "game/names.h"
#include "game/mover.h"
#include "game/step_check.h"
#include "game/world.h"
#include "net/opcodes.h"
#include "spectator/spectator.h"
#include "nav/nav.h"
#include "nav/terrain.h"
#include "nav/vmap.h"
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

  // Running by itself when the server sets it on a path (a flight begun while walking): only the path moves it,
  // and it stands when that is over.
  Writer runs;
  packed(runs, wolf);
  runs.u32(moveflag::kForward).u16(0).u32(3005).f32(15).f32(21).f32(30).f32(1.5f).u32(0);
  CHECK(world.apply_player_move(runs, 3005) && world.find(wolf)->move_flags == moveflag::kForward);
  CHECK(world.apply_monster_move(m, 3006));
  CHECK(world.find(wolf)->move_flags == 0 && world.find(wolf)->spline.active(3020));

  // It walks on, and jumps to another place in the middle of it (Archmage Arugal): it stands there, whatever
  // flags of the walk the message still carries.
  CHECK(world.apply_monster_move(m, 3010) && world.find(wolf)->spline.active(3020));
  Writer jump;
  packed(jump, wolf);
  jump.u32(0x08000001).u16(0).u32(3050).f32(15).f32(21).f32(30).f32(1.5f).u32(0);
  CHECK(world.apply_player_move(jump, 3050, true));
  e = world.find(wolf);
  CHECK(!e->spline.active(3060) && e->position_at(9000).x == 15 && e->position_at(9000).y == 21 && e->move_flags == 0);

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

// Repeating timers keep their own phase, also when one long callback makes
// several due at once; a turn missed altogether is not made up for.
static void test_repeating_timers_stay_apart() {
  Loop loop;
  std::vector<uint64_t> a, b;
  bool slept = false;
  uint64_t start = Loop::clock_ms();
  loop.after(20, [&] {
    a.push_back(Loop::clock_ms() - start);
    if (!slept) slept = true, usleep(130 * 1000);   // Both come due meanwhile, twice over.
  }, 60);
  loop.after(50, [&] { b.push_back(Loop::clock_ms() - start); }, 60);
  loop.after(600, [&] { loop.stop(); });
  loop.run();
  CHECK(a.size() >= 7 && a.size() <= 10 && b.size() >= 7 && b.size() <= 10);
  // 30 ms apart in every later round: at least half of that on a busy machine, most of the time.
  int apart = 0, rounds = 0;
  for (uint64_t x : a) {
    if (x < 200) continue;
    uint64_t nearest = 1000;
    for (uint64_t y : b) nearest = std::min(nearest, x > y ? x - y : y - x);
    ++rounds, apart += nearest >= 15;
  }
  CHECK(rounds >= 4 && apart * 2 > rounds);
}

// A flight that begins while we walk: ending our walk states our position, and
// that statement empties the world's copy of the path the server gave us (as
// World::apply_self_move does). The carry must still follow the path.
static void test_carry_while_walking() {
  Loop loop;
  Entity me;
  std::string finished;
  Mover* self = nullptr;
  bool walked_again = false;
  int told = 0;
  Mover mover(loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr,
                                 [&](const Vec3&, float, uint32_t) { me.spline = {}; ++told; },
                                 [&](bool, const std::string& why) {
                                   finished = why;
                                   walked_again = self->follow({{0, 0, 0}, {0, 50, 0}});   // A route that tries again at once.
                                 }});
  self = &mover;
  mover.place(7, {0, 0, 0}, 0);
  CHECK(mover.follow({{0, 0, 0}, {50, 0, 0}}) && mover.moving());
  me.position = {0, 0, 0};
  me.spline.path = {{0, 0, 0}, {1000, 0, 100}, {2000, 0, 0}};
  me.spline.duration_ms = 88000;
  me.spline.start_ms = Loop::clock_ms() - 44000;
  mover.carry(me);
  CHECK(finished == "moved by the server" && !walked_again);
  Vec3 at = mover.position();
  CHECK(mover.held() && at.x > 900 && at.x < 1100);
  // The world's copy keeps the path too: it is what a watcher is shown.
  CHECK(me.spline.path.size() == 3);

  // Landed, our own steps are told to the world as before.
  self->place(7, {0, 0, 0}, 0);
  CHECK(mover.follow({{0, 0, 0}, {50, 0, 0}}));
  me.spline.path = {{0, 0, 0}, {1000, 0, 100}, {2000, 0, 0}};
  // The step above emptied the whole path, its length in time too. Short, so that it does not begin before the
  // clock does: on a machine up for less than 88 s it never ended.
  me.spline.duration_ms = 1;
  me.spline.start_ms = Loop::clock_ms() - 2;   // Over by now.
  mover.carry(me);
  CHECK(me.spline.path.size() == 3);
  mover.position();   // Notices the landing.
  int before = told;
  mover.report();
  CHECK(told == before + 1 && me.spline.path.empty());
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
  {
    // The server moves us (a fear): we go where it puts us and start no walk
    // of our own until it is over.
    Entity me;
    me.position = {0, 0, 0};
    me.spline.path = {{0, 0, 0}, {10, 0, 0}};
    me.spline.duration_ms = 1000;
    me.spline.start_ms = Loop::clock_ms() - 500;
    mover.carry(me);
    Vec3 at = mover.position();
    CHECK(at.x > 4 && at.x < 7 && mover.held());
    CHECK(!mover.follow({{0, 0, 0}, {10, 0, 0}}) && sent.empty());
    me.spline.start_ms = Loop::clock_ms() - 2000;
    mover.carry(me);
    CHECK(mover.position().x == 10 && mover.held());   // Still the server's for a moment: the next leg may follow.
    mover.place(7, {10, 0, 0}, 0);
    CHECK(!mover.held());
    Writer w(8);
    w.u8(0x01).u8(7).u8(0);   // Control of guid 7 taken away, then given back.
    CHECK(mover.handle(op::SMSG_CLIENT_CONTROL_UPDATE, w) && mover.held());
    Writer back(8);
    back.u8(0x01).u8(7).u8(1);
    CHECK(mover.handle(op::SMSG_CLIENT_CONTROL_UPDATE, back) && !mover.held());
    CHECK(sent.size() == 1 && sent[0] == op::MSG_MOVE_HEARTBEAT);   // Ours again: we say where we stand.
    mover.place(7, {0, 0, 0}, 0);
    sent.clear();
    bodies.clear();
  }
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

  // Walking pace, taken up on the way: the ground covered so far was run, the rest is walked.
  sent.clear(), bodies.clear();
  mover.place(7, {0, 0, 0}, 0);
  mover.set_speed(kRun, 100), mover.set_speed(kWalk, 10);
  CHECK(!mover.walking() && mover.follow({{0, 0, 0}, {40, 0, 0}}));
  float turned = 0, later = 0;
  loop.after(100, [&] { CHECK(mover.walk(true) && mover.walk(true)); turned = mover.position().x; });
  loop.after(300, [&] { later = mover.position().x; loop.stop(); });
  loop.run();
  CHECK(turned > 7 && later - turned > 1 && later - turned < 5);
  CHECK(std::count(sent.begin(), sent.end(), op::MSG_MOVE_SET_WALK_MODE) == 1);
  mover.stop();
  CHECK(mover.walking());   // Standing still, too.
  Reader pace(bodies.back());
  pace.packed_guid();
  MovementInfo slow;
  CHECK(read_movement_info(pace, &slow) && slow.flags == moveflag::kWalking);
  CHECK(mover.walk(false) && !mover.walking() && sent.back() == op::MSG_MOVE_SET_RUN_MODE);
  mover.walk(true);
  mover.place(7, {0, 0, 0}, 0, true);
  CHECK(!mover.walking());  // Another map: nobody walks into a match.
  mover.place(7, {20, 10, 5}, 0);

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

  // A route that begins behind us, on the line we stand on (asked for a moment ago, off the loop): no step back to
  // its beginning and no turn, on from here.
  sent.clear();
  CHECK(mover.follow({{20, 10, 5}, {120, 10, 5}}) && sent.size() == 1 && sent.back() == op::MSG_MOVE_START_FORWARD);
  loop.after(200, [&] {
    CHECK(mover.position().x > at.x);
    mover.stop();
    loop.stop();
  });
  loop.run();
  // One that begins beside us is walked to first, as before; so is one on the floor above.
  at = mover.position();
  sent.clear();
  CHECK(mover.follow({{at.x - 2, at.y + 2, at.z}, {at.x + 50, at.y + 2, at.z}}) && sent.front() == op::MSG_MOVE_SET_FACING);
  mover.stop();
  sent.clear();
  CHECK(mover.follow({{at.x - 2, at.y, at.z + 6}, {at.x + 50, at.y, at.z + 6}}) && sent.front() == op::MSG_MOVE_SET_FACING);
  mover.stop();
  at = mover.position();

  // About-turns are counted from what is sent: to and fro three times is three, a quarter turn none.
  {
    unsigned before = mover.about_turns(10000);
    for (int i = 0; i < 3; ++i) {
      CHECK(mover.follow({at, {at.x + (i % 2 ? 30.0f : -30.0f), at.y, at.z}}));
      mover.stop();
    }
    CHECK(mover.about_turns(10000) >= before + 2 && mover.about_turns(10000) <= before + 3);
    unsigned now_turns = mover.about_turns(10000);
    CHECK(mover.follow({at, {at.x, at.y + 30, at.z}}));
    mover.stop();
    CHECK(mover.about_turns(10000) == now_turns);
    at = mover.position();
  }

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

  // Stunned, then feared: the release comes in the creatures' form, unacknowledged.
  // Another's changes nothing here.
  Writer own, other, fast;
  own.u8(1).u8(7);
  other.u8(1).u8(9);
  fast.u8(1).u8(7).f32(4.5f);
  CHECK(mover.handle(op::SMSG_FORCE_MOVE_ROOT, root) && mover.rooted());
  sent.clear();
  CHECK(!mover.handle(op::SMSG_SPLINE_MOVE_UNROOT, other) && mover.rooted());
  CHECK(mover.handle(op::SMSG_SPLINE_MOVE_UNROOT, own) && !mover.rooted() && sent.empty());
  CHECK(mover.handle(op::SMSG_SPLINE_MOVE_ROOT, own) && mover.rooted());
  CHECK(mover.handle(op::SMSG_SPLINE_MOVE_UNROOT, own) && !mover.rooted());
  CHECK(mover.handle(op::SMSG_SPLINE_SET_RUN_SPEED, fast) && sent.empty());
}

static void test_trade_cast() {
  // An enchant on the other side's not-traded item: mask 0x1000 and the slot's number, 6, as a packed guid.
  World world;
  std::vector<Bytes> sent;
  Caster caster(world, [&](uint32_t opcode, ByteView body) {
    CHECK(opcode == op::CMSG_CAST_SPELL);
    sent.emplace_back(body.begin(), body.end());
    return true;
  });
  SpellTarget slot;
  slot.trade_slot = true;
  uint64_t id = caster.press(7788, slot, 1000, 42);
  CHECK(id && sent.size() == 1 && sent[0].size() == 12);
  Reader wire(sent[0]);
  wire.u8();
  CHECK(wire.u32() == 7788 && wire.u8() == 0 && wire.u32() == 0x1000 && wire.u8() == 1 && wire.u8() == 6 && wire.done());
  CHECK(caster.find(id)->tag == 42 && caster.find(id)->pending());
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
  {   // A new rank in place of the old: as many spells as before, and yet another book.
    size_t n = caster.known().size();
    uint32_t old = *caster.known().begin(), times = caster.replaced();
    Writer up, down;
    up.u32(old), up.u32(900001);
    down.u32(900001), down.u32(old);
    CHECK(caster.handle(op::SMSG_SUPERCEDED_SPELL, up, 0) && caster.known().size() == n && !caster.knows(old) && caster.replaced() == times + 1);
    CHECK(caster.handle(op::SMSG_SUPERCEDED_SPELL, down, 0) && caster.knows(old) && !caster.knows(900001));
  }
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

  // Channels: MSG_CHANNEL_START says what and for how long, and the answer
  // wb.channeling gives is the spell and the seconds left. A message cut short
  // concludes nothing, and does not end the program.
  {
    Writer create;
    create.u32(1).u8(2);
    packed(create, me);
    create.u8(4).u16(0x40).f32(0).f32(0).f32(0).f32(0);
    create.u8(1).u32(1u << 22).u32(0);  // One mask word: field 0x16, no channel yet.
    std::string error;
    CHECK(world.apply_update(create, false, 100000, &error));

    uint32_t spell = 1;
    double left = 0;
    world.channeling(me, 100000, &spell, &left);
    CHECK(spell == 0 && left == -1);  // Channeling nothing: nil, and no seconds.

    Writer start;  // The server: this unit channels 740 for five seconds.
    packed(start, me);
    start.u32(740).u32(5000);
    CHECK(caster.handle(op::MSG_CHANNEL_START, start, 110000));
    world.channeling(me, 111000, &spell, &left);
    CHECK(spell == 740 && left == 4.0);  // A second of the five gone.
    world.channeling(me, 115500, &spell, &left);
    CHECK(spell == 0 && left == -1);  // Past the end the server named, and the unit's own field never said so: not for good.

    Writer field;  // The field's own update: the same spell.
    field.u32(1).u8(0);
    packed(field, me);
    field.u8(1).u32(1u << 22).u32(740);
    CHECK(world.apply_update(field, false, 112000, &error));
    world.channeling(me, 112000, &spell, &left);
    CHECK(spell == 740 && left == 3.0);
    world.channeling(me, 115500, &spell, &left);
    CHECK(spell == 740 && left == 0.0);  // Past the end, and the field still says so: no time left.

    Writer stop;  // The update that says 0 ends the channel, and the field goes with it.
    packed(stop, me);
    stop.u32(0);
    CHECK(caster.handle(op::MSG_CHANNEL_UPDATE, stop, 116000));
    Writer cleared;
    cleared.u32(1).u8(0);
    packed(cleared, me);
    cleared.u8(1).u32(1u << 22).u32(0);
    CHECK(world.apply_update(cleared, false, 116000, &error));
    world.channeling(me, 116000, &spell, &left);
    CHECK(spell == 0 && left == -1);  // The channel is over.

    Writer endless;  // A channel with no end: the server gives -1 for the duration.
    packed(endless, me);
    endless.u32(2948).u32(0xffffffffu);
    CHECK(caster.handle(op::MSG_CHANNEL_START, endless, 120000));
    Writer runs;
    runs.u32(1).u8(0);
    packed(runs, me);
    runs.u8(1).u32(1u << 22).u32(2948);
    CHECK(world.apply_update(runs, false, 120000, &error));
    world.channeling(me, 130000, &spell, &left);
    CHECK(spell == 2948 && left == -1);  // It runs on: no end to count.
    Writer end_again;
    packed(end_again, me);
    end_again.u32(0);
    CHECK(caster.handle(op::MSG_CHANNEL_UPDATE, end_again, 140000));
    CHECK(world.apply_update(cleared, false, 140000, &error));
    world.channeling(me, 140000, &spell, &left);
    CHECK(spell == 0 && left == -1);

    Writer cut;  // Cut short: what is there is read, nothing concluded.
    packed(cut, me);
    cut.u32(740);  // The duration is missing.
    CHECK(caster.handle(op::MSG_CHANNEL_START, cut, 150000));
    world.channeling(me, 150000, &spell, &left);
    CHECK(spell == 0 && left == -1);
    Writer cut_time;
    packed(cut_time, me);  // Not even the time.
    CHECK(caster.handle(op::MSG_CHANNEL_UPDATE, cut_time, 151000));
    world.channeling(me, 151000, &spell, &left);
    CHECK(spell == 0 && left == -1);
  }
  // The aura states the server reports for a unit: state n is bit n-1 of the mask.
  // A field update carrying them lands on the unit; a cut-off update reads what is
  // there and concludes nothing more.
  {
    Writer states;
    states.u32(1).u8(0);
    packed(states, me);
    states.u8(2).u32(0).u32(1u << 29);  // Two mask words: field 0x3d lives in the second.
    states.u32(0x49);  // States 1, 4 and 7: defense, frozen and the hunter's parry.
    std::string error;
    CHECK(world.apply_update(states, false, 155000, &error));
    CHECK(world.find(me)->u32(field::UNIT_AURA_STATE) == 0x49);

    Writer cut_states;  // Two fields, the second value missing.
    cut_states.u32(1).u8(0);
    packed(cut_states, me);
    cut_states.u8(2).u32(1u << 22).u32(1u << 29);  // Fields 0x16 and 0x3d.
    cut_states.u32(111);  // The first value is there...
    CHECK(!world.apply_update(cut_states, false, 156000, &error));
    CHECK(world.find(me)->u32(field::UNIT_CHANNEL_SPELL) == 111);  // What was there was read.
    CHECK(world.find(me)->u32(field::UNIT_AURA_STATE) == 0x49);    // The cut part concluded nothing.
  }

  // Totems: SMSG_TOTEM_CREATED says a totem stands — the slot, its guid, how long it
  // lasts and the spell that placed it — and wb.totems lists what stands. The server
  // sends it only for our own totems. A totem whose guid receives a destroy packet
  // leaves the list; a message cut short concludes nothing, and does not end the
  // program.
  {
    const uint64_t fire = 0xF130000000000777ull;
    Writer created;
    created.u8(0);         // The fire totem's slot.
    created.u64(fire);     // Its guid, as the packet gives it: plain, not packed.
    created.u32(120000);   // Two minutes.
    created.u32(283);      // Fire Nova.
    CHECK(caster.handle(op::SMSG_TOTEM_CREATED, created, 200000));
    auto standing = world.totems(200000);
    CHECK(standing.size() == 1);
    if (standing.size() == 1) {
      CHECK(standing[0].slot == 0 && standing[0].spell == 283 && standing[0].guid == fire);
      CHECK(standing[0].left_s == 120.0);
      CHECK(!standing[0].placed);   // The server has not shown the object yet.
    }

    Writer place;   // The server shows the totem's object: a unit standing at 10, 20, 30.
    place.u32(1).u8(2);
    packed(place, fire);
    place.u8(3).u16(0x40).f32(10).f32(20).f32(30).f32(0);
    place.u8(1).u32(0);
    std::string error;
    CHECK(world.apply_update(place, false, 201000, &error));
    standing = world.totems(201000);
    CHECK(standing.size() == 1 && standing[0].placed);
    if (standing.size() == 1) {
      CHECK(standing[0].x == 10 && standing[0].y == 20 && standing[0].z == 30);
      CHECK(standing[0].left_s == 119.0);
    }

    Writer replaced;   // A new totem in the same slot replaces the one that was.
    const uint64_t stream = 0xF130000000000888ull;
    replaced.u8(0);
    replaced.u64(stream);
    replaced.u32(60000);
    replaced.u32(5675);   // Healing Stream.
    CHECK(caster.handle(op::SMSG_TOTEM_CREATED, replaced, 202000));
    standing = world.totems(202000);
    CHECK(standing.size() == 1);
    if (standing.size() == 1) {
      CHECK(standing[0].guid == stream && standing[0].spell == 5675);
      CHECK(standing[0].left_s == 60.0);
      CHECK(!standing[0].placed);   // The new totem's object has not been shown yet.
    }

    Writer second;   // Another slot: both stand.
    const uint64_t earth = 0xF130000000000999ull;
    second.u8(1);
    second.u64(earth);
    second.u32(30000);
    second.u32(283);
    CHECK(caster.handle(op::SMSG_TOTEM_CREATED, second, 202500));
    CHECK(world.totems(202500).size() == 2);

    Writer destroy;   // The stream totem's object is destroyed: it leaves the list.
    destroy.u64(stream);
    world.apply_destroy(destroy, 203000);
    standing = world.totems(203000);
    CHECK(standing.size() == 1 && standing[0].guid == earth);
    if (standing.size() == 1) CHECK(standing[0].left_s == 29.5);

    Writer cut;   // Cut short: a slot and a guid, no duration or spell — nothing concluded.
    cut.u8(2);
    cut.u64(0xF130000000000AAAull);
    CHECK(caster.handle(op::SMSG_TOTEM_CREATED, cut, 204000));
    CHECK(world.totems(204000).size() == 1);
  }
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
  swing.u32(0x202);
  packed(swing, 7);
  packed(swing, wolf);
  swing.u32(13).u32(0xffffffff).u8(1);
  CHECK(world.apply_combat(op::SMSG_ATTACKERSTATEUPDATE, swing, 4000));
  {  // Threat: two on the list, the second overtakes, the first drops off, then peace.
    CHECK(!world.threat(wolf));
    Writer list, high, gone, peace, cut;
    packed(list, wolf);
    list.u32(2);
    packed(list, 7); list.u32(100);
    packed(list, 9); list.u32(250);
    CHECK(world.apply_threat(op::SMSG_THREAT_UPDATE, list, 4000));
    CHECK(world.threat(wolf) && world.threat(wolf)->list.size() == 2 && world.threat(wolf)->list[0].first == 9 &&
          world.threat(wolf)->holder == 0);
    packed(high, wolf); packed(high, 7);
    high.u32(2);
    packed(high, 7); high.u32(400);
    packed(high, 9); high.u32(260);
    CHECK(world.apply_threat(op::SMSG_HIGHEST_THREAT_UPDATE, high, 4100));
    CHECK(world.threat(wolf)->holder == 7 && world.threat(wolf)->list[0].second == 400);
    packed(cut, wolf); cut.u32(3); packed(cut, 7);   // A list cut short changes nothing.
    CHECK(!world.apply_threat(op::SMSG_THREAT_UPDATE, cut, 4150) && world.threat(wolf)->list.size() == 2);
    packed(gone, wolf); packed(gone, 7);
    CHECK(world.apply_threat(op::SMSG_THREAT_REMOVE, gone, 4200));
    CHECK(world.threat(wolf)->list.size() == 1 && world.threat(wolf)->holder == 0);
    packed(peace, wolf);
    CHECK(world.apply_threat(op::SMSG_THREAT_CLEAR, peace, 4300) && !world.threat(wolf));
  }
  Writer heal;
  packed(heal, 7);
  packed(heal, 9);
  heal.u32(635).u32(50).u32(20).u32(0).u8(1).u8(0);
  CHECK(world.apply_combat(op::SMSG_SPELLHEALLOG, heal, 4100));
  {
    Writer dot, hot, mana;   // A damage tick, a heal tick, and a mana gain that is neither.
    packed(dot, wolf), packed(dot, 9);
    dot.u32(172).u32(1).u32(3).u32(40).u32(0xffffffff).u32(32).u32(0).u32(0).u8(0);
    packed(hot, 7), packed(hot, 9);
    hot.u32(139).u32(1).u32(8).u32(30).u32(12).u32(0).u8(1);
    packed(mana, 7), packed(mana, 9);
    mana.u32(1454).u32(1).u32(24).u32(0).u32(55);
    World periodic;
    CHECK(periodic.apply_combat(op::SMSG_PERIODICAURALOG, dot, 4200));
    CHECK(periodic.apply_combat(op::SMSG_PERIODICAURALOG, hot, 4300));
    CHECK(!periodic.apply_combat(op::SMSG_PERIODICAURALOG, mana, 4400));
    const auto& ticks = periodic.combat_log();
    CHECK(ticks.size() == 2 && ticks[0].kind == CombatEvent::spell_damage && ticks[0].source == 9 &&
          ticks[0].target == wolf && ticks[0].spell == 172 && ticks[0].amount == 40 && ticks[0].over == 0);
    CHECK(!ticks[0].critical && ticks[1].critical);
    CHECK(ticks[1].kind == CombatEvent::heal && ticks[1].target == 7 && ticks[1].amount == 30 && ticks[1].over == 12);
  }
  const auto& log = world.combat_log();
  CHECK(log.size() == 2 && log[0].kind == CombatEvent::melee && log[0].source == 7 &&
        log[0].target == wolf && log[0].amount == 13 && log[0].over == 0);
  CHECK(log[0].critical && log[1].critical);
  CHECK(log[1].kind == CombatEvent::heal && log[1].source == 9 && log[1].target == 7 &&
        log[1].spell == 635 && log[1].amount == 50 && log[1].over == 20);
  for (uint32_t flags : {0u, 2u}) {
    Writer spell;
    packed(spell, wolf);
    packed(spell, 7);
    spell.u32(172).u32(40).u32(0).u8(32).u32(0).u32(0).u8(0).u8(0).u32(0).u32(flags).u8(0);
    CHECK(world.apply_combat(op::SMSG_SPELLNONMELEEDAMAGELOG, spell, 4400));
    CHECK(world.combat_log().back().critical == (flags != 0));
  }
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
    CHECK(m.kind == bus::kObservation && m.body.size() == sizeof(Observation) + sizeof(Senses) && m.sender_guid == me);
    Observation got;
    memcpy(&got, m.body.data(), sizeof(got));
    CHECK(got.tick == 5 && got.units[0].guid == near_wolf);
    Senses felt;
    memcpy(&felt, m.body.data() + got.size, sizeof(felt));
    CHECK(felt.magic == kSensesMagic && felt.size == sizeof(Senses) && felt.combo_points == 3);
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
  CHECK(brain_ptr != nullptr && brain_ptr->wants_senses());
  Senses senses{};
  senses.magic = kSensesMagic, senses.size = sizeof(senses), senses.combo_points = 3;
  brain_ptr->sense(senses);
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
  CHECK(has("\nincluded=helper:") && lua->sources() == 2);   // The script and its helper.

  {  // wb.keep / wb.kept: a table that outlives the Lua state, one file per character.
    setenv("WB_KEPT_DIR", (dir + "/kept").c_str(), 1);
    setenv("WB_LIVES_FILE", (dir + "/lives.jsonl").c_str(), 1);
    std::string keeper = dir + "/keeper.lua";
    FILE* f = fopen(keeper.c_str(), "w");
    fputs(R"(
      function on_input(text)
        if text == "keep" then
          wb.keep({deaths = 3, danger = {["12:34"] = 1.5, [7] = "a \"quoted\"\n line"}, alive = true, skip = function() end})
          wb.keep_shared({role = "soldier", at = {1, 2}})
          assert(not pcall(wb.keep_shared, {big = string.rep("x", 9000)}))   -- Small on purpose.
        elseif text == "check" then
          local k = wb.kept()
          assert(k.deaths == 3 and k.danger["12:34"] == 1.5 and k.danger[7] == "a \"quoted\"\n line" and k.alive == true and k.skip == nil)
          assert(next(wb.kept("Nobody")) == nil and next(wb.kept("../x")) == nil)
          assert(wb.kept("Keeper").deaths == 3 and wb.played() == nil and wb.bobber() == nil)
          assert(wb.watched() == nil and select("#", wb.show("a trip\nx=1", 1/0), wb.show(), wb.show("fishing", 0/0)) >= 0)
          assert(not pcall(wb.life_event, {event = "wedding", stage = "moment"}) and not wb.life_event({event = "birth", stage = "moment", f = print}))
          assert(wb.life_event({event = "birth", stage = "notice", moment_in = 120, id = "a \"b\"\n", parents = {{name = "X"}, {name = "Y"}}, deeds = {{n = 1.5}}}))
          assert(wb.kept_shared().role == "soldier" and wb.kept_shared("Keeper").at[2] == 2 and wb.kept_shared("Keeper").deaths == nil)
          assert(next(wb.kept_shared("Nobody")) == nil and wb.kept().role == nil)
          local bolt = wb.recipe(3915)   -- Tailoring: Brown Linen Shirt, from linen cloth and thread.
          if bolt then assert(bolt.skill == 197 and bolt.makes == 4344 and #bolt.reagents == 2 and bolt.reagents[1].item == 2996 and bolt.colour == nil) end
          assert(wb.recipe(133) == nil)
          if wb.ground_levels(0, 725, -885, "horde") then   -- With the index installed: the Alterac foothills.
            local typical, highest = wb.ground_levels(0, 725, -885, "horde")
            assert(typical >= 30 and highest >= typical and wb.ground_levels(0, 725, -885, "alliance") >= 30)
            assert(wb.ground_levels(0, -30, -900, "horde") == nil or wb.ground_levels(0, -30, -900, "horde") < 30)
          end
          wb.stop()
        elseif text == "list" then
          local l = wb.kept_list()
          assert(#l == 1 and l[1] == "keeper")
          wb.stop()
        elseif text == "empty" then
          assert(next(wb.kept()) == nil)
          wb.stop()
        elseif text == "clock" then
          assert(seen > 49990 and seen < 50012)   -- Carried on across a restart of the machine.
          wb.stop()
        end
      end
      function decide(obs) seen = obs.time end
    )", f);
    fclose(f);
    Sink kept_sink;
    BrainContext first{&bus, dir, "Keeper", 8}, heir{&bus, dir, "Heir", 9};
    std::unique_ptr<Brain> one = make_brain("lua:" + keeper, first, &error);
    CHECK(one && one->input("empty", kept_sink, &error) && kept_sink.got.size() == 1);
    CHECK(one->input("keep", kept_sink, &error));
    CHECK(one->input("check", kept_sink, &error) && kept_sink.got.size() == 2);   // Readable before it is written.
    one.reset();                                                                  // Closing writes it.
    std::unique_ptr<Brain> two = make_brain("lua:" + keeper, first, &error);
    CHECK(two && two->input("check", kept_sink, &error) && kept_sink.got.size() == 3);
    two->input("list", kept_sink, &error);
    CHECK(kept_sink.got.size() == 4);
    std::unique_ptr<Brain> other = make_brain("lua:" + keeper, heir, &error);
    CHECK(other && other->input("empty", kept_sink, &error) && kept_sink.got.size() == 5);
    Observation early{};
    early.magic = kObservationMagic, early.version = kVersion, early.size = sizeof(early);
    early.guid = 9, early.health = 60, early.tick = 1, early.time_ms = 1000;
    other->decide(early, kept_sink);
    CHECK(other->input("clock", kept_sink, &error) && kept_sink.got.size() == 6);
    unsetenv("WB_KEPT_DIR");
    {   // One line for each good call (the check runs twice), none for the refused ones.
      Disk::get().settle();
      std::ifstream lives(dir + "/lives.jsonl");
      std::string all((std::istreambuf_iterator<char>(lives)), {});
      CHECK(std::count(all.begin(), all.end(), '\n') == 2 && all.find("wedding") == std::string::npos);
      CHECK(all.find("\"parents\":[{\"name\":\"X\"},{\"name\":\"Y\"}]") != std::string::npos && all.find("\"id\":\"a \\\"b\\\"\\u000a\"") != std::string::npos);
      CHECK(all.find("\"moment_at\":") != std::string::npos && all.find("moment_in") == std::string::npos && all.find("[{\"n\":1.5}]") != std::string::npos);
      unlink((dir + "/lives.jsonl").c_str());
      unsetenv("WB_LIVES_FILE");
    }
  }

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

  // A policy that fills its memory to the brim: building the next observation needs some too, outside the policy's own
  // call. It costs thoughts, never the program (28 Dec 2026: fifty characters gone at a time).
  {
    const std::string hoard = dir + "/hoard.lua";
    write_file(hoard, "local held, n = {}, 0\n"
                      "function decide(obs) if n < 0 then return end while true do n = n + 1 held[n] = string.rep('x', 60) .. n end end\n"
                      "function on_input(t) if t == 'free' then held, n = {}, -1 end end\n");
    std::unique_ptr<Brain> full = make_brain("lua:" + hoard, context, &error);
    CHECK(full != nullptr);
    if (full) {
      for (int i = 0; i < 40; ++i) o.tick = 100 + i, full->decide(o, sink);
      CHECK(full->status().find("not enough memory") != std::string::npos);
      auto errors = [&] { const std::string now = full->status(); return atoi(now.c_str() + now.find("lua_errors=") + 11); };
      for (int i = 0; i < 20 && !full->input("free", sink, &error); ++i) {}
      const int until_now = errors();
      for (int i = 0; i < 5; ++i) o.tick = 200 + i, full->decide(o, sink);
      CHECK(until_now > 0 && errors() == until_now);   // And it thinks again once there is room.
    }
    unlink(hoard.c_str());
  }

  // A file that does not compile changes nothing; a good one takes over and
  // keeps the globals.
  write_file(script, "function decide(obs) this is not lua");
  CHECK(!lua->reload(&error) && has("revision=1"));
  size_t before = sink.got.size();
  o.tick = 5;
  lua->decide(o, sink);
  CHECK(sink.got.size() == before + 1 && sink.got.back().kind == kStop);  // Old policy still running.
  write_file(script, "include('helper') count = count + 1  function decide(obs) if count == 2 and press == 17 then wb.stop_attack() end end");
  auto helper_hash = [&] { std::string t = lua->status(); return t.substr(t.find("included=helper:"), 28); };
  std::string first_helper = helper_hash();
  write_file(dir + "/helper.lua", "local m = {} function m.double(x) return x + x end return m");
  CHECK(lua->reload(&error) && has("revision=2"));
  CHECK(has("\nincluded=helper:") && helper_hash() != first_helper);  // An edited include shows, though the script is the same.
  lua->decide(o, sink);
  CHECK(sink.got.back().kind == kStopAttack);

  unlink((dir + "/helper.lua").c_str());
  unlink(script.c_str());
  rmdir(dir.c_str());
}

static std::string text_of(const std::string& path) {
  std::ifstream in(path);
  return {std::istreambuf_iterator<char>(in), {}};
}

// A file slower than any disk: a pipe that nobody reads until `go`, holding far less than is written to it.
struct SlowFile {
  static constexpr size_t kBytes = 1 << 20;
  std::atomic<bool> go{false};
  std::atomic<size_t> came{0};
  bool forced = false;                // Nobody said go for ten seconds: read anyway, so that a loop that stands still fails and does not hang.
  int ends[2] = {-1, -1};
  Disk::FilePtr file;
  std::thread reader;
  SlowFile() {
    CHECK(pipe2(ends, O_CLOEXEC) == 0);
    file = std::make_shared<Disk::File>(ends[1], "a slow file");
    reader = std::thread([this] {
      for (int i = 0; i < 1000 && !go; ++i) usleep(10000);
      forced = !go;
      std::vector<char> buffer(65536);
      while (came < kBytes) {
        ssize_t n = read(ends[0], buffer.data(), buffer.size());
        if (n <= 0) break;
        came += static_cast<size_t>(n);
      }
    });
  }
  ~SlowFile() { go = true, reader.join(), ::close(ends[0]); }
};

// The disk's thread: while a write of it stands still for a second, the loop answers as ever, and what
// the policies wrote reads back; afterwards every file holds what it was given, in order.
static void test_disk() {
  std::string dir = strf("/tmp/wb-selftest-disk-%d", getpid()), error;
  mkdir(dir.c_str(), 0700);
  Disk& disk = Disk::get();
  disk.settle();
  {
    SlowFile slow;
    Loop loop;
    Bus character(loop), asker(loop);
    int asked = 0, answered = 0, asked_then = -1, answered_then = -1;
    CHECK(character.open(dir, "body", [&](const bus::Message& m, const sockaddr_un& from, socklen_t length) {
      character.reply(from, length, m.kind, 0, m.seq, 1, view("yes"));
    }, &error));
    CHECK(asker.open(dir, "asker", [&](const bus::Message&, const sockaddr_un&, socklen_t) { ++answered; }, &error));
    disk.write(slow.file, Bytes(SlowFile::kBytes, 7));

    // Behind it: a recording, a kept file written twice, one taken down, a line more in a shared log.
    std::string lines, shown;
    Disk::FilePtr recording = Disk::create(dir + "/recording", &error);
    CHECK(recording && !Disk::create(dir + "/recording", &error) && !error.empty());   // Never one that exists.
    for (int i = 0; i < 1000; ++i) {
      std::string line = strf("line %d\n", i);
      lines += line;
      disk.write(recording, view(line));
    }
    disk.close(recording);
    disk.replace(dir + "/deep/kept/a.lua", "return 1");
    disk.replace(dir + "/deep/kept/a.lua", "return 2");
    disk.replace(dir + "/deep/kept/b.lua", "return 3");
    disk.remove(dir + "/deep/kept/b.lua");
    disk.append(dir + "/shared", "one\n");
    disk.append(dir + "/shared", "two\n");

    Loop::TimerId each = loop.after(10, [&] {
      ++asked;
      CHECK(asker.send_to_path(bus::socket_path(dir, "body"), bus::kPolicy, 0, static_cast<uint32_t>(asked), 1, view("?")));
    }, 10);
    loop.after(1000, [&] {
      asked_then = asked, answered_then = answered;
      CHECK(disk.waiting() > SlowFile::kBytes && recording->waiting == lines.size() && !recording->closed);
      CHECK(text_of(dir + "/recording").empty() && access((dir + "/deep").c_str(), F_OK) != 0);   // Nothing got past it.
      CHECK(disk.read(dir + "/deep/kept/a.lua", &shown, 100) && shown == "return 2");
      CHECK(!disk.read(dir + "/deep/kept/b.lua", &shown, 100));
      CHECK(disk.list(dir + "/deep/kept") == std::vector<std::string>{"a.lua"});
      slow.go = true;
      loop.cancel(each);
      loop.after(50, [&] { loop.stop(); });
    });
    loop.run();
    disk.settle();
    CHECK(!slow.forced && asked_then > 0 && asked_then - answered_then <= 1 && answered == asked);
    printf("disk: %d of %d questions answered while a write stood still for a second\n", answered_then, asked_then);
    CHECK(disk.waiting() == 0 && recording->waiting == 0 && recording->closed && !recording->error);
    CHECK(slow.came == SlowFile::kBytes || (usleep(200000), slow.came == SlowFile::kBytes));   // The last of it is still in the pipe.
    CHECK(text_of(dir + "/recording") == lines && text_of(dir + "/shared") == "one\ntwo\n");
    CHECK(text_of(dir + "/deep/kept/a.lua") == "return 2" && access((dir + "/deep/kept/b.lua").c_str(), F_OK) != 0);
    std::vector<std::string> left = disk.list(dir + "/deep/kept");   // "." and ".." too, and no temporary file.
    CHECK(left.size() == 3 && std::count(left.begin(), left.end(), "a.lua") == 1);
    CHECK(disk.status().find("disk_waiting_bytes=0\n") == 0);
    asker.close();
    character.close();
  }
  {   // A disk that is full: the recording says so and ends after a whole batch.
    Loop loop;
    World world;
    Bus bus(loop);
    Spectator spectator(loop, bus, world);
    rlimit before{};
    getrlimit(RLIMIT_FSIZE, &before);
    rlimit tight = before;
    CHECK(spectator.record(dir + "/full", &error));
    disk.settle();
    auto whole = std::filesystem::file_size(dir + "/full");
    tight.rlim_cur = static_cast<rlim_t>(whole) + 20;   // Part of the next batch fits.
    setrlimit(RLIMIT_FSIZE, &tight);
    spectator.on_clear(1000);
    spectator.flush();
    disk.settle();
    setrlimit(RLIMIT_FSIZE, &before);
    CHECK(spectator.active());           // It learns of it at its next batch.
    spectator.on_clear(1100);
    spectator.flush();
    CHECK(!spectator.active() && spectator.status().find("recording_failed=" + dir + "/full: ") != std::string::npos);
    disk.settle();
    CHECK(std::filesystem::file_size(dir + "/full") == whole);
    CHECK(spectator.record(dir + "/again", &error) && spectator.status().find("recording_failed") == std::string::npos);
    spectator.stop_recording();
    disk.settle();
  }
  {   // The end of a program: what waits is written first, and what comes later at once.
    SlowFile slow;
    Disk own;
    own.write(slow.file, Bytes(SlowFile::kBytes, 7));
    own.replace(dir + "/last", "words");
    std::thread later([&] { usleep(100000), slow.go = true; });
    own.finish();
    CHECK(text_of(dir + "/last") == "words" && own.waiting() == 0);
    own.replace(dir + "/last", "after");
    CHECK(text_of(dir + "/last") == "after");
    later.join();
  }
  std::filesystem::remove_all(dir);
}

// A character runs one revision of its policy: what changes on disk after the load is not seen until the reload,
// in a file already included, in one not needed yet, and in one that was not there.
static void test_policy_revision() {
  using namespace brain;
  namespace fs = std::filesystem;
  const std::string base = strf("/tmp/wb-selftest-revision-%d", getpid()), dir = base + "/brains";
  fs::create_directories(dir + "/world/_agent");
  fs::create_directories(dir + "/classes");
  fs::create_directories(dir + "/notes/deep");
  auto write_all = [&](const char* n) {
    std::string text = strf("return '%s'", n);
    for (const char* name : {"/world/early", "/world/late", "/shared", "/classes/late"}) write_file(dir + name + ".lua", text.c_str());
  };
  write_all("one");
  write_file(dir + "/notes/deep/far.lua", "return 'far'");
  write_file(dir + "/world/policy.lua", R"(
    include("early")
    function decide() end
    function on_input(name)
      pcall(include, name)
    end
  )");
  struct Sink : ActionSink {
    uint64_t act(const Action&, std::string*) override { return 1; }
  } sink;
  Loop loop;
  Bus bus(loop);
  std::string error;
  auto brain_in = [&](const std::string& path) { return make_brain("lua:" + dir + path, BrainContext{&bus, dir, "Tester", 7}, &error); };
  std::unique_ptr<Brain> lua = brain_in("/world/policy.lua"), other = brain_in("/world/policy.lua");
  CHECK(lua && other);
  if (!lua || !other) return;
  auto field = [](Brain& b, const std::string& key) {
    std::string t = "\n" + b.status();
    size_t at = t.find("\n" + key + "=");
    if (at == std::string::npos) return std::string();
    at += key.size() + 2;
    return t.substr(at, t.find('\n', at) - at);
  };
  auto asks = [&](Brain& b, const char* name) {   // The hash of the text it was given; "" when there is none.
    CHECK(b.input(name, sink, &error));
    std::string t = " " + field(b, "included") + " ", key = std::string(" ") + name + ":";
    size_t at = t.find(key);
    return at == std::string::npos ? std::string() : t.substr(at + key.size(), 12);
  };
  const std::string first = field(*lua, "files_sha1");
  CHECK(first.size() == 12 && first == field(*other, "files_sha1") && field(*lua, "files") == "5");
  CHECK(field(*lua, "files_changed_on_disk") == "0" && field(*lua, "lua_errors") == "0");
  const std::string one = asks(*lua, "early");
  CHECK(one.size() == 12);

  write_all("two!");   // Another length too: a coarse clock cannot hide the change.
  write_file(dir + "/world/new.lua", "return 'new'");
  CHECK(field(*lua, "files_changed_on_disk") == "5" && field(*lua, "files_sha1") == first);
  CHECK(asks(*lua, "late") == one && asks(*lua, "shared") == one && asks(*lua, "classes/late") == one);
  CHECK(asks(*lua, "early") == one && asks(*lua, "new").empty() && asks(*lua, "far").empty());

  CHECK(lua->reload(&error));
  const std::string second = field(*lua, "files_sha1"), two = asks(*lua, "early");
  CHECK(second != first && second.size() == 12 && field(*lua, "files_changed_on_disk") == "0" && field(*lua, "files") == "6");
  CHECK(two != one && asks(*lua, "late") == two && asks(*lua, "shared") == two && asks(*lua, "classes/late") == two);
  CHECK(!asks(*lua, "new").empty());
  CHECK(asks(*other, "late") == one && field(*other, "files_sha1") == first);   // Not reloaded: still the first.

  // A reload that does not compile changes nothing, the texts included.
  write_all("three");
  write_file(dir + "/world/policy.lua", "this is not lua");
  CHECK(!other->reload(&error) && field(*other, "files_sha1") == first && asks(*other, "shared") == one);

  // A character's own copy in _agent/ finds files beside it, one up and two up. The others do not read it.
  write_file(dir + "/world/_agent/mine.lua", "a, b = include('late'), include('shared') function decide() end");
  std::unique_ptr<Brain> own = brain_in("/world/_agent/mine.lua");
  CHECK(own && field(*own, "lua_errors") == "0" && field(*own, "included").find("shared:") != std::string::npos);
  CHECK(field(*lua, "files_changed_on_disk") == "5");
  std::error_code ec;
  fs::remove_all(base, ec);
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

  // A full list: the farthest wolf, in a fight with a member, is shown before
  // nearer ones that are not, and what nobody can select gives its place up.
  auto shown = [&](uint64_t guid) {
    for (int i = 0; i < o.unit_count; ++i)
      if (o.units[i].guid == guid) return true;
    return false;
  };
  auto set_fields = [&](uint64_t guid, uint64_t target, uint32_t flags) {
    static_assert(field::UNIT_TARGET < 32 && field::UNIT_FLAGS >= 32 && field::UNIT_FLAGS < 64);
    Writer w;
    w.u32(1).u8(0);
    packed(w, guid);
    w.u8(2).u32(3u << field::UNIT_TARGET).u32(1u << (field::UNIT_FLAGS - 32)).u64(target).u32(flags);
    std::string why;
    CHECK(world.apply_update(w, false, 2000, &why));
  };
  const uint64_t last = wolf + 29;
  CHECK(!shown(last) && shown(wolf));
  set_fields(last, healer, field::kUnitFlagInCombat);
  set_fields(wolf, 0, 0x02000000);
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o);
  CHECK(shown(last) && o.unit_count == kUnitSlots);
  set_fields(last, 0, 0);
  set_fields(wolf, 0, 0);
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o);
  CHECK(!shown(last) && shown(wolf));
  {
    // Beyond the slots: peaceful bystanders stay out; creatures in a fight with one of us are all there, nearest
    // first, each once, whoever keeps the list (Lua's obs.units goes on with it).
    std::vector<ObsUnit> beyond;
    build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o, nullptr, nullptr, nullptr, &beyond);
    CHECK(beyond.empty() && o.unit_count == kUnitSlots);
    for (uint32_t i = 0; i < 26; ++i) set_fields(wolf + i, healer, field::kUnitFlagInCombat);
    build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o, nullptr, nullptr, nullptr, &beyond);
    size_t in_slots = 0;
    for (uint32_t i = 0; i < 26; ++i) in_slots += shown(wolf + i);
    CHECK(o.unit_count == kUnitSlots && !beyond.empty() && in_slots + beyond.size() == 26);
    for (size_t i = 0; i < beyond.size(); ++i) {
      CHECK(!shown(beyond[i].guid) && beyond[i].guid >= wolf && beyond[i].guid < wolf + 26 && beyond[i].target == healer);
      CHECK(i == 0 || beyond[i - 1].distance <= beyond[i].distance);
    }
    for (uint32_t i = 0; i < 26; ++i) set_fields(wolf + i, 0, 0);
    build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o, nullptr, nullptr, nullptr, &beyond);
    CHECK(beyond.empty());
  }
  // The dead give their places up to the living.
  auto set_health = [&](uint64_t guid, uint32_t health) {
    static_assert(field::UNIT_HEALTH < 32);
    Writer w;
    w.u32(1).u8(0);
    packed(w, guid);
    w.u8(1).u32(1u << field::UNIT_HEALTH).u32(health);
    std::string why;
    CHECK(world.apply_update(w, false, 2000, &why));
  };
  for (uint32_t i = 0; i < 10; ++i) set_health(wolf + i, 0);
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o);
  CHECK(shown(last) && !shown(wolf + 9));
  for (uint32_t i = 0; i < 10; ++i) set_health(wolf + i, 42);
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o);
  CHECK(!shown(last) && shown(wolf));

  // Free-for-all: only where both carry the mark is one of any side an enemy,
  // never one of our own group, and it is shown before twenty-four others.
  auto set_mark = [&](uint64_t guid, uint32_t bytes) {
    static_assert(field::UNIT_BYTES_2 >= 96 && field::UNIT_BYTES_2 < 128);
    Writer w;
    w.u32(1).u8(0);
    packed(w, guid);
    w.u8(4).u32(0).u32(0).u32(0).u32(1u << (field::UNIT_BYTES_2 - 96)).u32(bytes);
    std::string why;
    CHECK(world.apply_update(w, false, 2000, &why));
  };
  auto set_owner = [&](uint64_t guid, uint64_t owner) {
    static_assert(field::UNIT_SUMMONED_BY < 31);
    Writer w;
    w.u32(1).u8(0);
    packed(w, guid);
    w.u8(1).u32(3u << field::UNIT_SUMMONED_BY).u64(owner);
    std::string why;
    CHECK(world.apply_update(w, false, 2000, &why));
  };
  auto seen = [&](uint64_t guid) -> const ObsUnit* {
    for (int i = 0; i < o.unit_count; ++i)
      if (o.units[i].guid == guid) return &o.units[i];
    return nullptr;
  };
  auto look = [&] { build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 2000, &o); };
  set_owner(last, 0x777);
  set_mark(last, 0x400);
  set_mark(healer, 0x400);
  look();
  CHECK(!o.corpse.ffa && !seen(last));             // It alone is marked: as ever.
  set_mark(me, 0x400);
  look();
  CHECK(o.corpse.ffa && o.units[0].guid == last && o.units[0].hostile && o.units[0].ffa && o.unit_count == kUnitSlots);
  CHECK(seen(healer) && seen(healer)->ffa && !seen(healer)->hostile);
  set_owner(last, me);
  look();
  CHECK(!seen(last) || !seen(last)->hostile);      // Our own pet carries the mark, too.
  set_owner(last, healer);
  look();
  CHECK(!seen(last) || !seen(last)->hostile);
  set_owner(last, 0);
  set_mark(last, 0), set_mark(healer, 0), set_mark(me, 0);
  look();
  CHECK(!o.corpse.ffa && !seen(last) && seen(wolf));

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

  // A box in our bags is opened by its place there, and answered with the same window.
  const uint64_t box = 0x4000000000000123ull;
  sent.clear();
  uint64_t opened = looter.open_item(box, 19, 2, 1300);
  CHECK(sent == std::vector<uint32_t>{op::CMSG_OPEN_ITEM} && looter.last()->id == opened &&
        looter.last()->stage == LootAttempt::Stage::opening);
  CHECK(looter.handle(op::SMSG_LOOT_RESPONSE, response(box, 0, false), 1400));
  looter.handle(op::SMSG_LOOT_REMOVED, removed(0), 1450);
  looter.handle(op::SMSG_LOOT_REMOVED, removed(1), 1500);
  CHECK(looter.last()->id == opened && looter.last()->stage == LootAttempt::Stage::done && looter.last()->taken() == 2 &&
        sent.back() == op::CMSG_LOOT_RELEASE);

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
  // A full bag: the refused item never leaves; once the rest is taken the window is closed at once,
  // not on the timeout.
  looter.open(corpse + 4, 20000);
  looter.handle(op::SMSG_LOOT_RESPONSE, response(corpse + 4, 0, false), 20050);
  Writer bag_full;
  bag_full.u8(50).u64(0).u64(0).u8(0);
  size_t before = sent.size();
  looter.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, bag_full, 20100);
  CHECK(looter.last()->stage == LootAttempt::Stage::taking && looter.last()->inventory_errors == 1);
  looter.handle(op::SMSG_LOOT_REMOVED, removed(1), 20150);
  CHECK(looter.last()->stage == LootAttempt::Stage::done && looter.last()->taken() == 1 &&
        looter.last()->inventory_errors == 1 && sent.size() == before + 1 && sent.back() == op::CMSG_LOOT_RELEASE);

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

// Emits a value-update mask and the values for the given fields.
static void put_values(Writer& w, const std::map<uint16_t, uint32_t>& fields) {
  auto blocks = static_cast<uint8_t>(fields.rbegin()->first / 32 + 1);
  std::vector<uint32_t> mask(blocks);
  for (const auto& [index, value] : fields) mask[index / 32] |= 1u << (index % 32);
  w.u8(blocks);
  for (uint32_t m : mask) w.u32(m);
  for (const auto& [index, value] : fields) w.u32(value);
}
static bool put_object(World& world, uint64_t guid, uint8_t type, std::map<uint16_t, uint32_t> fields) {
  Writer w;
  w.u32(1).u8(2);
  packed(w, guid);
  w.u8(type).u16(0x40).f32(0).f32(0).f32(0).f32(0);
  fields[0] = static_cast<uint32_t>(guid), fields[1] = static_cast<uint32_t>(guid >> 32);
  put_values(w, fields);
  std::string error;
  return world.apply_update(w, false, 1000, &error);
}
static bool change_object(World& world, uint64_t guid, const std::map<uint16_t, uint32_t>& fields) {
  Writer w;
  w.u32(1).u8(0);
  packed(w, guid);
  put_values(w, fields);
  std::string error;
  return world.apply_update(w, false, 2000, &error);
}

static void test_battlefield() {
  World world;
  uint64_t self = 0x84;
  struct Sent { uint32_t opcode; Bytes body; };
  std::vector<Sent> sent;
  Errands errands(world, &self, [&](uint32_t opcode, ByteView body) {
    return sent.push_back({opcode, Bytes(body.begin(), body.end())}), true;
  });
  auto last = [&]() -> const Errand& { return errands.errands().back(); };
  auto status = [&](uint32_t slot, uint32_t type, uint32_t state, uint64_t at) {
    Writer w;
    w.u32(slot).u8(0).u8(0).u32(type).u16(0x1F90).u8(10).u8(19).u32(7).u8(0).u32(state);
    if (state == 1) w.u32(60000).u32(4000);
    if (state == 2) w.u32(489).u64(0).u32(80000);
    if (state == 3) w.u32(489).u64(0).u32(0).u32(15000).u8(1);
    return errands.handle(op::SMSG_BATTLEFIELD_STATUS, w, at);
  };

  // Queue: the slot turning up queued is what makes the request done.
  errands.bg_join(2, false, 1000);
  CHECK(sent.back().opcode == op::CMSG_BATTLEMASTER_JOIN && sent.back().body.size() == 17 &&
        sent.back().body[0] == 0x84 && sent.back().body[8] == 2 && sent.back().body[16] == 0);
  CHECK(last().stage == Errand::Stage::sent && !errands.bg_slot(2));
  CHECK(status(0, 2, 1, 1100) && last().stage == Errand::Stage::done);
  CHECK(errands.bg_slot(0)->status == BgSlot::Status::queued && errands.bg_slot(2)->average_wait_ms == 60000);

  // A refusal carries the server's code; silence ends as unknown.
  errands.bg_join(3, true, 2000);
  CHECK(sent.back().body[16] == 1);
  Writer refused;
  refused.u32(static_cast<uint32_t>(-9));
  errands.handle(op::SMSG_GROUP_JOINED_BATTLEGROUND, refused, 2050);
  CHECK(last().stage == Errand::Stage::failed && last().code == 9);
  errands.bg_join(1, false, 3000);
  errands.poll(9000);
  CHECK(last().stage == Errand::Stage::unknown);

  // Invited, then in: entering is done when the server says the battle is on.
  CHECK(status(0, 2, 2, 10000) && errands.bg_slot(2)->status == BgSlot::Status::invited && errands.bg_slot(2)->map == 489);
  errands.bg_enter(0, 10100);
  CHECK(sent.back().opcode == op::CMSG_BATTLEFIELD_PORT && sent.back().body.size() == 9 && sent.back().body[2] == 2 &&
        sent.back().body[6] == 0x90 && sent.back().body[7] == 0x1F && sent.back().body[8] == 1);
  CHECK(status(0, 2, 3, 12000) && last().stage == Errand::Stage::done && errands.bg_active() &&
        errands.bg_active()->team == 1);

  // What the map publishes, and the scoreboard.
  Writer init;
  init.u32(489).u32(3277).u32(0).u16(2).u32(1581).u32(1).u32(1582).u32(0);
  errands.handle(op::SMSG_INIT_WORLD_STATES, init, 12100);
  Writer update;
  update.u32(1582).u32(2);
  errands.handle(op::SMSG_UPDATE_WORLD_STATE, update, 12200);
  bool known = false;
  CHECK(errands.world_state(1581) == 1 && errands.world_state(1582, &known) == 2 && known);
  errands.world_state(99, &known);
  CHECK(!known);
  errands.ask_scores();
  CHECK(sent.back().opcode == op::MSG_PVP_LOG_DATA && sent.back().body.empty());
  Writer board;
  board.u8(0).u8(1).u8(1).u32(2);
  board.u64(0x84).u32(3).u32(5).u32(1).u32(40).u32(9000).u32(0).u32(2).u32(1).u32(0);
  board.u64(0x90).u32(0).u32(1).u32(4).u32(0).u32(2000).u32(7000).u32(2).u32(0).u32(2);
  errands.handle(op::MSG_PVP_LOG_DATA, board, 12300);
  CHECK(errands.scores().known && errands.scores().ended && errands.scores().winner == 1 &&
        errands.scores().players.size() == 2 && errands.scores().players[1].healing == 7000 &&
        errands.scores().players[0].objectives == std::vector<uint32_t>({1, 0}));
  Writer cut(board);
  Bytes shorter(ByteView(cut).begin(), ByteView(cut).end() - 3);
  errands.handle(op::MSG_PVP_LOG_DATA, shorter, 12400);
  CHECK(errands.scores().at_ms == 12300);  // A truncated board changes nothing.

  // Dead in a battle: waiting by a spirit guide.
  errands.spirit_queue(0xF130000000000001ull, 13000);
  Writer raise;
  raise.u64(0xF130000000000001ull).u32(21000);
  errands.handle(op::SMSG_AREA_SPIRIT_HEALER_TIME, raise, 13100);
  CHECK(last().stage == Errand::Stage::done && errands.spirit_raise_at_ms() == 34100);

  // Leaving the battle.
  errands.bg_leave(0, 14000);
  CHECK(sent.back().opcode == op::CMSG_LEAVE_BATTLEFIELD && sent.back().body.size() == 8);
  Writer empty;
  empty.u32(0).u64(0);
  errands.handle(op::SMSG_BATTLEFIELD_STATUS, empty, 14500);
  CHECK(last().stage == Errand::Stage::done && !errands.bg_slot(0) && !errands.scores().known);
  errands.bg_leave(0, 15000);
  CHECK(last().stage == Errand::Stage::not_sent && last().note == "not queued for that");

  // Declining an invitation is a port packet with "no".
  status(1, 3, 2, 16000);
  errands.bg_leave(3, 16100);
  CHECK(sent.back().opcode == op::CMSG_BATTLEFIELD_PORT && sent.back().body[8] == 0);
}

static void test_items_and_quests() {
  using namespace brain;
  // What the server says about an item: enough to sell, wear and use it.
  Names& names = Names::get();
  auto item_packet = [](uint32_t entry, const char* name, uint32_t sell, uint32_t inventory_type,
                        float low, float high, uint32_t delay, uint32_t spell,
                        uint32_t trigger = 0, uint32_t classes = 0xffffffff, uint32_t slots = 0,
                        uint32_t learned = 0) {
    Writer w;
    w.u32(entry).u32(2).u32(8).u32(0xffffffff).cstr(name).u8(0).u8(0).u8(0).u32(1).u32(1);
    w.u32(0).u32(0).u32(sell * 5).u32(sell).u32(inventory_type).u32(classes).u32(0xffffffff);
    w.u32(2).u32(1);                    // Item level, required level.
    for (int i = 0; i < 7; ++i) w.u32(0);
    w.u32(0).u32(1).u32(slots);         // Carry limit, stack size, bag slots.
    w.u32(1).u32(4).u32(1);             // One stat.
    w.u32(0).u32(0);
    w.f32(low).f32(high).u32(0).f32(0).f32(0).u32(0);
    w.u32(7);                           // Armor.
    for (int i = 0; i < 6; ++i) w.u32(0);
    w.u32(delay).u32(0).f32(0);
    for (int i = 0; i < 5; ++i)
      w.u32(i == 1 ? spell : i == 2 ? learned : 0).u32(i == 1 ? trigger : i == 2 && learned ? 6 : 0)
          .u32(0).u32(0).u32(0).u32(0);
    w.u32(0).cstr("");
    return w;
  };
  CHECK(names.apply_item(item_packet(49778, "Worn Greatsword", 9, 17, 3, 5, 2000, 0)));
  const ItemName* sword = names.item(49778);
  CHECK(sword && sword->complete && sword->sell_price == 9 && sword->inventory_type == 17 &&
        sword->dps() == 2 && sword->armor == 7 && sword->required_level == 1 && !sword->use_spell);
  CHECK(names.apply_item(item_packet(118, "Minor Healing Potion", 5, 0, 0, 0, 0, 439)) &&
        names.item(118)->use_spell == 439 && names.item(118)->worn_spells.empty());
  // A mage's trousers: whose they are, what they add, and the spell power on them while worn.
  CHECK(names.apply_item(item_packet(16915, "Netherwind Pants", 9, 7, 0, 0, 0, 14798, 1, 128)));
  const ItemName* pants = names.item(16915);
  CHECK(pants && pants->complete && pants->classes == 128 && pants->stats.size() == 1 && pants->stats[0].first == 4 &&
        pants->stats[0].second == 1 && pants->worn_spells == std::vector<uint32_t>{14798} && !pants->use_spell);
  // A recipe: using it casts the general spell, and another names what is learned. A bag: its size.
  CHECK(names.apply_item(item_packet(2406, "Pattern: Fine Leather Boots", 9, 0, 0, 0, 0, 483, 0, 0xffffffff, 0, 2158)) &&
        names.item(2406)->use_spell == 483 && names.item(2406)->teaches == 2158 && !names.item(2406)->bag_slots);
  CHECK(names.apply_item(item_packet(4496, "Small Brown Pouch", 9, 18, 0, 0, 0, 0, 0, 0xffffffff, 6)) &&
        names.item(4496)->bag_slots == 6 && !names.item(4496)->teaches);
  Writer short_item;
  short_item.u32(4865).u32(15).u32(0).u32(0xffffffff).cstr("Ruined Pelt").u8(0).u8(0).u8(0).u32(1).u32(0).u32(0);
  CHECK(names.apply_item(short_item) && names.item(4865)->name == "Ruined Pelt" && !names.item(4865)->complete &&
        names.item(4865)->sell_price == 0);

  // What the server says about a quest.
  Writer quest;
  quest.u32(33).u32(2).u32(2);
  quest.u32(1).u32(12).u32(1).u32(2);   // Lowest level, zone; a group quest, for two.
  for (int i = 0; i < 19; ++i) quest.u32(0);
  for (int i = 0; i < 4 * 2 + 6 * 2 + 15; ++i) quest.u32(0);
  quest.u32(0).f32(0).f32(0).u32(0);
  quest.cstr("Wolves Across the Border").cstr("Bring 8 pieces of meat.").cstr("d").cstr("").cstr("");
  quest.u32(299).u32(6).u32(0).u32(0);
  for (int i = 0; i < 3; ++i) quest.u32(0).u32(0).u32(0).u32(0);
  quest.u32(4865).u32(8);
  for (int i = 0; i < 5; ++i) quest.u32(0).u32(0);
  quest.cstr("Wolves slain").cstr("").cstr("").cstr("");
  names.quest(33);
  CHECK(names.take_wanted_quests(4) == std::vector<uint32_t>{33} && names.apply_quest(quest));
  const QuestInfo* info = names.quest(33);
  CHECK(info && info->title == "Wolves Across the Border" && info->needs.size() == 2 &&
        info->needs[0].kind == QuestObjective::creature && info->needs[0].target == 299 &&
        info->needs[0].count == 6 && info->needs[0].text == "Wolves slain" &&
        info->needs[1].kind == QuestObjective::item && info->needs[1].count == 8);
  CHECK(info && info->min_level == 1 && info->sort == 12 && info->type == 1 && info->players == 2 && info->next_in_chain == 0);

  // Far down in an item's answer: the kind of tool it is. And a workplace, with how near one has to stand.
  Writer hammer = item_packet(5956, "Blacksmith Hammer", 3, 0, 0, 0, 0, 0);
  for (int i = 0; i < 15; ++i) hammer.u32(i == 14 ? 512 : 0);
  hammer.u32(162);
  CHECK(names.apply_item(hammer) && names.item(5956)->complete && names.item(5956)->tool == 162 && !names.item(118)->tool);
  Writer anvil;
  anvil.u32(1744).u32(8).u32(273).cstr("Anvil").cstr("").cstr("").cstr("").cstr("").cstr("").cstr("").u32(1).u32(10);
  for (int i = 2; i < 24; ++i) anvil.u32(0);
  anvil.f32(1);
  CHECK(names.apply_object(anvil));

  // A character with a worn sword, a pelt in the pack, a bag with a potion
  // in it, and one quest.
  const uint64_t me = 7, sword_guid = 0x4000000000000a01ull, pelt = 0x4000000000000a02ull,
                 bag = 0x4000000000000a03ull, potion = 0x4000000000000a04ull,
                 npc = 0xF130000001000009ull;
  auto slot = [](int n) { return static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * n); };
  auto low = [](uint64_t g) { return static_cast<uint32_t>(g); };
  auto high = [](uint64_t g) { return static_cast<uint32_t>(g >> 32); };
  World world;
  CHECK(put_object(world, me, 4, {{field::UNIT_HEALTH, 60}, {field::UNIT_LEVEL, 3},
      {slot(15), low(sword_guid)}, {static_cast<uint16_t>(slot(15) + 1), high(sword_guid)},
      {slot(19), low(bag)}, {static_cast<uint16_t>(slot(19) + 1), high(bag)},
      {slot(23), low(pelt)}, {static_cast<uint16_t>(slot(23) + 1), high(pelt)},
      {field::PLAYER_QUEST_LOG, 33}, {static_cast<uint16_t>(field::PLAYER_QUEST_LOG + 2), 3},
      {field::PLAYER_COINAGE, 120}}));
  CHECK(put_object(world, sword_guid, 1, {{3, 49778}, {field::ITEM_DURABILITY, 20}, {field::ITEM_MAX_DURABILITY, 25}}));
  CHECK(put_object(world, pelt, 1, {{3, 4865}, {field::ITEM_STACK_COUNT, 2}}));
  CHECK(put_object(world, bag, 2, {{3, 4496}, {field::CONTAINER_NUM_SLOTS, 4},
      {static_cast<uint16_t>(field::CONTAINER_SLOTS + 2), low(potion)},
      {static_cast<uint16_t>(field::CONTAINER_SLOTS + 3), high(potion)}}));
  CHECK(put_object(world, potion, 1, {{3, 118}, {field::ITEM_STACK_COUNT, 3}}));

  Holdings held = holdings(world, me);
  CHECK(held.items.size() == 4 && held.free_slots == 15 + 3 && held.damaged() == 1 && held.count_of(4865) == 2);
  const HeldItem* in_bag = held.find(potion);
  CHECK(in_bag && in_bag->bag == 19 && in_bag->slot == 1 && in_bag->count == 3 && !in_bag->worn());
  CHECK(held.find(sword_guid)->worn() && held.find(bag)->is_bag() && held.first_of(4865)->slot == 23);
  std::vector<LoggedQuest> log = quest_log(world, me);
  CHECK(log.size() == 1 && log[0].id == 33 && log[0].counts[0] == 3 && !log[0].complete);

  struct Sent { uint32_t opcode; Bytes body; };
  std::vector<Sent> sent;
  uint64_t self = me;
  Errands errands(world, &self, [&](uint32_t opcode, ByteView body) {
    return sent.push_back({opcode, Bytes(body.begin(), body.end())}), true;
  });
  auto last = [&]() -> const Errand& { return errands.errands().back(); };
  using Stage = Errand::Stage;

  // Wearing: found by position, refused by the server, or seen to be worn.
  errands.equip(pelt, 100);
  CHECK(sent.back().opcode == op::CMSG_AUTOEQUIP_ITEM && sent.back().body == Bytes({255, 23}) && last().pending());
  Writer refuse;
  refuse.u8(3).u64(pelt).u64(0).u8(0);
  CHECK(errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, refuse, 150) && last().stage == Stage::failed && last().code == 3);
  CHECK(!errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, refuse, 160));  // Nobody's now: loot may want it.
  size_t before = sent.size();
  errands.equip(0x4000000000000fffull, 200);
  CHECK(sent.size() == before && last().stage == Stage::not_sent && !last().note.empty());
  errands.equip(potion, 300);
  CHECK(sent.back().body == Bytes({19, 1}));
  CHECK(change_object(world, me, {{slot(4), low(potion)}, {static_cast<uint16_t>(slot(4) + 1), high(potion)}}));
  CHECK(change_object(world, bag, {{static_cast<uint16_t>(field::CONTAINER_SLOTS + 2), 0},
                                   {static_cast<uint16_t>(field::CONTAINER_SLOTS + 3), 0}}));
  errands.poll(350);
  CHECK(last().stage == Stage::done);

  // Taking off: only what is worn; done when seen in a bag, failed when refused.
  before = sent.size();
  errands.unequip(pelt, 360);
  CHECK(sent.size() == before && last().stage == Stage::not_sent && last().note == "not worn");
  uint8_t sword_slot = holdings(world, me).find(sword_guid)->slot;
  errands.unequip(sword_guid, 370);
  CHECK(sent.back().opcode == op::CMSG_AUTOSTORE_BAG_ITEM && sent.back().body == Bytes({255, sword_slot, 0}) && last().pending());
  Writer full;
  full.u8(50).u64(sword_guid).u64(0).u8(0);
  CHECK(errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, full, 380) && last().stage == Stage::failed && last().code == 50);

  // Vendors: nothing can be sold or bought before a list has arrived.
  errands.sell(pelt, 0, 400);
  CHECK(last().stage == Stage::not_sent);
  errands.vendor_list(npc, 500);
  Writer list;
  list.u64(npc).u8(2);
  list.u32(1).u32(159).u32(0).u32(0xffffffff).u32(25).u32(0).u32(5).u32(0);
  list.u32(2).u32(2512).u32(0).u32(3).u32(10).u32(0).u32(200).u32(0);
  CHECK(errands.handle(op::SMSG_LIST_INVENTORY, list, 550) && last().stage == Stage::done && last().count == 2);
  CHECK(errands.vendor().npc == npc && errands.vendor().items.size() == 2 &&
        errands.vendor().items[1].available == 3 && errands.vendor().items[0].price == 25);
  errands.buy(2512, 1, 600);
  CHECK(sent.back().opcode == op::CMSG_BUY_ITEM && sent.back().body.size() == 21 && sent.back().body[12] == 2);
  Writer bought;
  bought.u64(npc).u32(2).u32(2).u32(1);
  errands.handle(op::SMSG_BUY_ITEM, bought, 650);
  CHECK(last().stage == Stage::done);
  before = sent.size();
  errands.buy(99999, 1, 700);
  CHECK(sent.size() == before && last().stage == Stage::not_sent);
  errands.buy(159, 2, 800);
  Writer poor;
  poor.u64(npc).u32(159).u8(2);
  errands.handle(op::SMSG_BUY_FAILED, poor, 850);
  CHECK(last().stage == Stage::failed && last().code == 2);
  errands.sell(sword_guid, 0, 900);
  Writer no_sale;
  no_sale.u64(npc).u64(sword_guid).u8(1);
  errands.handle(op::SMSG_SELL_ITEM, no_sale, 950);
  CHECK(last().stage == Stage::failed && last().code == 1);
  errands.sell(pelt, 0, 1000);
  CHECK(sent.back().opcode == op::CMSG_SELL_ITEM && last().pending() && last().arg == 4865);
  errands.poll(1100);
  CHECK(last().pending());
  CHECK(change_object(world, me, {{slot(23), 0}, {static_cast<uint16_t>(slot(23) + 1), 0}}));
  errands.poll(1200);
  CHECK(last().stage == Stage::done);

  // Part of a stack: done when the stack shrinks. An item never held proves
  // nothing by its absence.
  errands.sell(potion, 1, 1300);
  errands.poll(1350);
  CHECK(last().pending());
  CHECK(change_object(world, potion, {{field::ITEM_STACK_COUNT, 2}}));
  errands.poll(1400);
  CHECK(last().stage == Stage::done);
  errands.sell(0x4000000000000fffull, 0, 1500);
  errands.poll(1600);
  CHECK(last().pending());
  errands.poll(1500 + 6000);
  CHECK(last().stage == Stage::unknown);

  // Repairs: judged by what the items then show.
  errands.repair(npc, 2000);
  errands.poll(2100);
  CHECK(last().pending());
  CHECK(change_object(world, sword_guid, {{field::ITEM_DURABILITY, 25}}));
  errands.poll(2200);
  CHECK(last().stage == Stage::done);
  CHECK(change_object(world, sword_guid, {{field::ITEM_DURABILITY, 10}}));
  errands.repair(npc, 3000);
  errands.poll(3000 + 6000);
  CHECK(last().stage == Stage::failed && !last().note.empty());

  // Quests: the menu, an accept seen in the log, a refusal, and a turn-in
  // walked through both of the server's windows.
  errands.quest_hello(npc, 10000);
  Writer menu;
  menu.u64(npc).u32(0).u32(1).u32(1);
  menu.u32(0).u8(0).u8(0).u32(0).cstr("Let me browse.").cstr("");
  menu.u32(2);
  menu.u32(783).u32(2).u32(1).u32(0).u8(0).cstr("A Threat Within");
  menu.u32(33).u32(4).u32(2).u32(0).u8(0).cstr("Wolves Across the Border");
  CHECK(errands.handle(op::SMSG_GOSSIP_MESSAGE, menu, 10050) && last().stage == Stage::done && last().count == 2);
  CHECK(errands.dialog().npc == npc && errands.dialog().quests.size() == 2 &&
        errands.dialog().quests[0].id == 783 && errands.dialog().quests[0].icon == 2);
  // The menu's talk option: chosen by index with the menu id echoed, done when the server closes the menu.
  CHECK(errands.dialog().menu == 0 && errands.dialog().options.size() == 1 && errands.dialog().options[0].text == "Let me browse.");
  errands.gossip_select(npc, 0, 10060);
  CHECK(sent.back().opcode == op::CMSG_GOSSIP_SELECT_OPTION && sent.back().body.size() == 16 && last().pending());
  CHECK(errands.handle(op::SMSG_GOSSIP_COMPLETE, Writer(), 10070) && last().stage == Stage::done && last().note == "menu closed");
  errands.gossip_select(npc, 0, 10080);
  CHECK(last().stage == Stage::failed);  // The menu is closed: nothing is sent.
  CHECK(sent.back().opcode == op::CMSG_GOSSIP_SELECT_OPTION);
  errands.quest_accept(npc, 783, 10100);
  CHECK(sent.back().opcode == op::CMSG_QUESTGIVER_ACCEPT_QUEST && sent.back().body.size() == 16 && last().pending());
  CHECK(change_object(world, me, {{static_cast<uint16_t>(field::PLAYER_QUEST_LOG + 5), 783}}));
  errands.poll(10200);
  CHECK(last().stage == Stage::done);
  errands.quest_accept(npc, 5, 10300);
  Writer invalid;
  invalid.u32(1);
  errands.handle(op::SMSG_QUESTGIVER_QUEST_INVALID, invalid, 10350);
  CHECK(last().stage == Stage::failed && last().code == 1);

  auto request_items = [&](uint32_t id, uint32_t completion) {
    Writer w;
    w.u64(npc).u32(id).cstr("Title").cstr("Have you got them?");
    for (int i = 0; i < 6; ++i) w.u32(0);
    w.u32(1).u32(4865).u32(8).u32(0);
    w.u32(completion).u32(4).u32(8).u32(16);
    return w;
  };
  errands.quest_turn_in(npc, 33, 1, 11000);
  CHECK(sent.back().opcode == op::CMSG_QUESTGIVER_COMPLETE_QUEST);
  errands.handle(op::SMSG_QUESTGIVER_REQUEST_ITEMS, request_items(33, 3), 11050);
  CHECK(sent.back().opcode == op::CMSG_QUESTGIVER_REQUEST_REWARD && last().pending());
  Writer offer;
  offer.u64(npc).u32(33).cstr("Title").cstr("Well done.").u8(1).u32(0).u32(0).u32(1).u32(0).u32(1);
  offer.u32(2).u32(80).u32(1).u32(0).u32(2690).u32(1).u32(0);
  offer.u32(0).u32(50).u32(170);
  errands.handle(op::SMSG_QUESTGIVER_OFFER_REWARD, offer, 11100);
  CHECK(sent.back().opcode == op::CMSG_QUESTGIVER_CHOOSE_REWARD && sent.back().body.size() == 16 &&
        sent.back().body[12] == 1 && last().pending() && errands.dialog().reward_choices.size() == 2);
  Writer complete;
  complete.u32(33).u32(170).u32(50).u32(0).u32(0).u32(0);
  errands.handle(op::SMSG_QUESTGIVER_QUEST_COMPLETE, complete, 11150);
  CHECK(last().stage == Stage::done && last().xp == 170 && last().money == 50);
  errands.quest_turn_in(npc, 783, 0, 12000);
  errands.handle(op::SMSG_QUESTGIVER_REQUEST_ITEMS, request_items(783, 0), 12050);
  CHECK(last().stage == Stage::failed && !last().note.empty());
  errands.quest_turn_in(npc, 783, 0, 13000);
  errands.poll(13000 + 6000);
  CHECK(last().stage == Stage::unknown);

  Writer status;
  status.u32(2).u64(npc).u8(10).u64(npc + 1).u8(8);
  errands.handle(op::SMSG_QUESTGIVER_STATUS_MULTIPLE, status, 14000);
  CHECK(errands.giver_status(npc) == 10 && errands.giver_status(npc + 1) == 8 && errands.giver_status(5) == 0);

  // Trainers: a list, a spell learned, a spell refused.
  errands.learn(100, 15000);
  CHECK(last().stage == Stage::not_sent);
  errands.trainer_list(npc, 15100);
  Writer trainer;
  trainer.u64(npc).u32(0).u32(2);
  trainer.u32(100).u8(0).u32(10).u32(0).u32(0).u8(4);
  for (int i = 0; i < 5; ++i) trainer.u32(0);
  trainer.u32(772).u8(1).u32(100).u32(0).u32(0).u8(6);
  for (int i = 0; i < 5; ++i) trainer.u32(0);
  trainer.cstr("Hello, warrior.");
  CHECK(errands.handle(op::SMSG_TRAINER_LIST, trainer, 15150) && last().stage == Stage::done && last().count == 2);
  CHECK(errands.trainer().spells.size() == 2 && errands.trainer().spells[0].cost == 10 &&
        errands.trainer().spells[1].state == 1 && errands.trainer().spells[1].required_level == 6);
  errands.learn(100, 15200);
  CHECK(sent.back().opcode == op::CMSG_TRAINER_BUY_SPELL && sent.back().body.size() == 12);
  Writer learned;
  learned.u64(npc).u32(100);
  errands.handle(op::SMSG_TRAINER_BUY_SUCCEEDED, learned, 15250);
  CHECK(last().stage == Stage::done && errands.trainer().spells[0].state == 2);
  errands.learn(772, 15300);
  Writer not_learned;
  not_learned.u64(npc).u32(772).u32(1);
  errands.handle(op::SMSG_TRAINER_BUY_FAILED, not_learned, 15350);
  CHECK(last().stage == Stage::failed && last().code == 1);

  // Death: release is done when the character is seen to be a ghost, and the
  // body is back when it is seen alive and no longer one.
  CHECK(change_object(world, me, {{field::UNIT_HEALTH, 0}}));
  CHECK(!errands.ghost());
  // A soulstone: the server names its spell on our body, and it brings us back without a release.
  CHECK(errands.self_raise() == 0);
  CHECK(change_object(world, me, {{field::PLAYER_SELF_RES_SPELL, 3026}}));
  CHECK(errands.self_raise() == 3026);
  errands.raise_self(15900);
  CHECK(sent.back().opcode == op::CMSG_SELF_RES && last().pending() && last().arg == 3026);
  CHECK(change_object(world, me, {{field::UNIT_HEALTH, 400}, {field::PLAYER_SELF_RES_SPELL, 0}}));
  errands.poll(15950);
  CHECK(last().stage == Stage::done && errands.self_raise() == 0);
  CHECK(change_object(world, me, {{field::UNIT_HEALTH, 0}}));
  errands.release(16000);
  CHECK(sent.back().opcode == op::CMSG_REPOP_REQUEST && last().pending());
  CHECK(change_object(world, me, {{field::UNIT_HEALTH, 1}, {field::PLAYER_FLAGS, 0x10}}));
  errands.poll(16100);
  CHECK(last().stage == Stage::done && errands.ghost() && sent.back().opcode == op::MSG_CORPSE_QUERY);
  Writer where;
  where.u8(1).u32(0).f32(30).f32(40).f32(5).u32(0).u32(0);
  Writer wait;
  wait.u32(30000);
  CHECK(errands.handle(op::MSG_CORPSE_QUERY, where, 16200) && errands.handle(op::SMSG_CORPSE_RECLAIM_DELAY, wait, 16200));
  CHECK(errands.corpse().known && errands.corpse().position.y == 40 && errands.corpse().reclaim_after_ms == 46200);
  const uint64_t my_corpse = 0xF101000000000007ull;
  CHECK(put_object(world, my_corpse, 7, {{field::CORPSE_OWNER, 7}}));
  errands.reclaim(17000);
  CHECK(sent.back().opcode == op::CMSG_RECLAIM_CORPSE && last().guid == my_corpse);
  errands.poll(17000 + 6000);
  CHECK(last().stage == Stage::unknown);  // The server said nothing and nothing changed.
  {
    static Observation ghost_view;
    Loop ghost_loop;
    Mover ghost_mover(ghost_loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr, nullptr, nullptr});
    ghost_mover.place(me, {0, 0, 0}, 0);
    Caster ghost_caster(world, [](uint32_t, ByteView) { return true; });
    Party nobody;
    build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, ghost_caster, ghost_mover, nobody, {}, 1, 26200,
                      &ghost_view, nullptr, nullptr, &errands);
    CHECK(ghost_view.ghost && ghost_view.corpse.known && ghost_view.corpse.same_map &&
          ghost_view.corpse.distance == 50 && ghost_view.corpse.wait_s == 20 && ghost_view.errands[0].kind == 12);
  }
  errands.reclaim(30000);
  CHECK(change_object(world, me, {{field::UNIT_HEALTH, 30}, {field::PLAYER_FLAGS, 0}}));
  errands.poll(30100);
  CHECK(last().stage == Stage::done && !errands.corpse().known);

  {
    // Released, but the ghost's aura never came: 1 health and no mark. The server knows of a body, so we are dead,
    // and a second release brings the aura.
    Errands lost(world, &self, [](uint32_t, ByteView) { return true; });
    Writer no_body;
    no_body.u8(0);
    CHECK(!lost.dead() && !lost.wants_corpse());
    CHECK(change_object(world, me, {{field::UNIT_HEALTH, 0}}));
    CHECK(lost.dead());
    lost.release(30200);
    CHECK(change_object(world, me, {{field::UNIT_HEALTH, 1}}));
    lost.poll(30300);
    CHECK(lost.errands().back().pending() && !lost.ghost() && !lost.dead() && lost.wants_corpse());
    CHECK(lost.handle(op::MSG_CORPSE_QUERY, where, 30400));
    CHECK(lost.dead() && !lost.wants_corpse() && !lost.corpse_outlived());
    {
      static Observation lost_view;
      Loop lost_loop;
      Mover lost_mover(lost_loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr, nullptr, nullptr});
      lost_mover.place(me, {0, 0, 0}, 0);
      Caster lost_caster(world, [](uint32_t, ByteView) { return true; });
      Party nobody;
      build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, lost_caster, lost_mover, nobody, {}, 1, 30400,
                        &lost_view, nullptr, nullptr, &lost);
      CHECK(lost_view.dead && !lost_view.ghost && lost_view.health == 1);
    }
    // A login begins with nothing known, and finds it out the same way.
    {
      Errands fresh(world, &self, [](uint32_t, ByteView) { return true; });
      CHECK(!fresh.dead() && fresh.wants_corpse());
      CHECK(fresh.handle(op::MSG_CORPSE_QUERY, where, 30460) && fresh.dead());
    }
    lost.release(30500);
    CHECK(change_object(world, me, {{field::PLAYER_FLAGS, 0x10}}));
    lost.poll(30600);
    CHECK(lost.errands().back().stage == Stage::done && lost.ghost() && !lost.dead());
    CHECK(change_object(world, me, {{field::UNIT_HEALTH, 30}, {field::PLAYER_FLAGS, 0}}));
    CHECK(!lost.dead() && lost.corpse_outlived());
    lost.forget_corpse();
    // Alive with 1 health: no body, not dead.
    CHECK(change_object(world, me, {{field::UNIT_HEALTH, 1}}));
    CHECK(lost.wants_corpse() && lost.handle(op::MSG_CORPSE_QUERY, no_body, 30700) && !lost.dead());
    CHECK(change_object(world, me, {{field::UNIT_HEALTH, 30}}));
  }
  errands.spirit_healer(npc, 31000);
  CHECK(sent.back().opcode == op::CMSG_SPIRIT_HEALER_ACTIVATE);
  errands.poll(31050);
  CHECK(last().stage == Stage::done);  // Already alive: the fields say so.

  // What the server says about a game object, and the loot that shows up
  // unasked once it has been opened.
  Writer crate;
  crate.u32(161557).u32(3).u32(49).cstr("Milly's Harvest").u8(0).u8(0).u8(0).cstr("").cstr("").cstr("");
  crate.u32(43);
  for (int i = 1; i < 24; ++i) crate.u32(0);
  crate.f32(1).u32(11119);
  for (int i = 1; i < 6; ++i) crate.u32(0);
  names.object(161557);
  CHECK(names.take_wanted_objects(8) == std::vector<uint32_t>{161557} && names.apply_object(crate));
  CHECK(names.object(161557)->name == "Milly's Harvest" && names.object(161557)->type == 3 &&
        names.object(161557)->lock() == 43 && names.object(161557)->quest_items[0] == 11119);
  {
    const uint64_t box = 0xF11000276F000001ull;
    std::vector<uint32_t> ops;
    Looter expecting([&](uint32_t opcode, ByteView) { return ops.push_back(opcode), true; });
    uint64_t attempt = expecting.expect(box, 1000, 10000);
    CHECK(ops.empty() && expecting.last()->stage == LootAttempt::Stage::opening);
    CHECK(expecting.expect(box, 2000, 10000) == attempt);  // Pressed again: still one attempt.
    expecting.expire(9000);
    CHECK(expecting.last()->pending());
    Writer inside;
    inside.u64(box).u8(1).u32(0).u8(1).u8(0).u32(11119).u32(1).u32(0).u32(0).u32(0).u8(0);
    expecting.handle(op::SMSG_LOOT_RESPONSE, inside, 9500);
    CHECK(ops == std::vector<uint32_t>{op::CMSG_AUTOSTORE_LOOT_ITEM});
    Writer gone;
    gone.u8(0);
    expecting.handle(op::SMSG_LOOT_REMOVED, gone, 9600);
    CHECK(expecting.last()->stage == LootAttempt::Stage::done && ops.back() == op::CMSG_LOOT_RELEASE);
    expecting.expect(box + 1, 20000, 3000);
    expecting.expire(24000);
    CHECK(expecting.last()->stage == LootAttempt::Stage::unknown);
  }

  // Using an item is a press: the server names the spell when we did not.
  std::vector<Sent> cast_sent;
  Caster caster(world, [&](uint32_t opcode, ByteView body) {
    return cast_sent.push_back({opcode, Bytes(body.begin(), body.end())}), true;
  });
  caster.set_self(me);
  uint64_t press = caster.press_item(255, 4, potion, 0, 20000);
  CHECK(cast_sent.back().opcode == op::CMSG_USE_ITEM && cast_sent.back().body[0] == 255 && cast_sent.back().body[1] == 4);
  uint8_t wire = cast_sent.back().body[2];
  Writer go;
  packed(go, potion);
  packed(go, me);
  go.u8(wire).u32(439).u32(0x100).u32(20100).u8(1).u64(me).u8(0);
  caster.handle(op::SMSG_SPELL_GO, go, 20100);
  CHECK(caster.presses().back().id == press && caster.presses().back().stage == Press::Stage::launched &&
        caster.presses().back().spell == 439 && caster.presses().back().item == potion);
  caster.press_item(19, 1, potion, 439, 21000);
  // A spell or an item aimed at a game object, and an item aimed at a unit.
  SpellTarget at_object;
  at_object.object = 0xF11000276F000001ull;
  caster.press(6478, at_object, 20500);
  CHECK(cast_sent.back().opcode == op::CMSG_CAST_SPELL && cast_sent.back().body[6] == 0x00 &&
        cast_sent.back().body[7] == 0x08);  // Target mask 0x800.
  SpellTarget at_unit;
  at_unit.unit = npc;
  caster.press_item(255, 4, potion, 439, 20600, 0, at_unit);
  CHECK(cast_sent.back().opcode == op::CMSG_USE_ITEM && cast_sent.back().body[20] == 0x02);
  CHECK(caster.fail_item(potion, 38, 21050) && caster.presses().back().stage == Press::Stage::failed &&
        caster.presses().back().item_error == 38 && !caster.fail_item(potion, 38, 21060));
  SpellTarget on_ground;   // A feast put down on a spot: the ground's mask and three coordinates after "not on a transport".
  on_ground.has_destination = true;
  on_ground.destination = {1.5f, 2.5f, 3.5f};
  caster.press_item(255, 4, potion, 439, 20700, 0, on_ground);
  {
    Reader r(cast_sent.back().body);
    r.skip(20);
    CHECK(r.u32() == 0x40 && r.u8() == 0 && r.f32() == 1.5f && r.f32() == 2.5f && r.f32() == 3.5f && r.ok() && r.remaining() == 0);
  }

  // All of it reaches the brain.
  Loop loop;
  Mover mover(loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr, nullptr, nullptr});
  mover.place(me, {0, 0, 0}, 0);
  Party party;
  // Two crates: the farther one is marked by the server, so it comes first.
  CHECK(put_object(world, 0xF11000276F000003ull, 5, {{3, 161557}, {field::GAMEOBJECT_BYTES_1, 0x0301}}));
  CHECK(put_object(world, 0xF11000276F000002ull, 5, {{3, 161557}, {field::GAMEOBJECT_BYTES_1, 0x0301},
                                                    {field::GAMEOBJECT_DYNAMIC, 0x9}}));
  static Observation o;
  build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {}, 1, 22000, &o, nullptr,
                    nullptr, &errands);
  CHECK(o.objects[0].guid == 0xF11000276F000002ull && o.objects[0].marked && o.objects[0].type == 3 &&
        o.objects[0].ready && o.objects[1].guid == 0xF11000276F000003ull && !o.objects[1].marked);
  CHECK(o.money == 120 && o.item_count == 3 && o.quest_count == 2 && o.free_slots == 16 + 4);
  CHECK(o.items[0].worn && o.items[2].guid == bag && o.items[0].known);
  CHECK(o.quests[0].id == 33 && o.quests[0].known && o.quests[0].objectives[0].kind == 1 &&
        o.quests[0].objectives[0].have == 3 && o.quests[0].objectives[0].need == 6 &&
        o.quests[0].objectives[1].kind == 3 && o.quests[0].objectives[1].have == 0 &&
        o.quests[0].objectives[1].need == 8 && o.quests[1].id == 783 && !o.quests[1].known);
  CHECK(o.errands[0].kind == 13 && o.errands[0].stage == 2 && o.errands[1].kind == 12 && !o.ghost && !o.corpse.known);

  // And a Lua policy can read it and act on it.
  std::string dir = strf("/tmp/wb-selftest-items-%d", getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua", R"(
    function decide(obs)
      local quest = obs.quests[1]
      assert(quest.title == "Wolves Across the Border" and quest.objectives[1].kind == "creature")
      assert(quest.objectives[1].have == 3 and not quest.objectives[1].done and obs.free_slots == 20)
      assert(obs.errands[1].kind == "spirit_healer" and obs.errands[1].stage == "done" and not obs.ghost)
      assert(obs.corpse == nil and wb.trainer_spells().spells[1].state == "known")
      assert(wb.item(49778).dps == 2 and not wb.item(49778).teaches and not wb.item(49778).slots and
             wb.item(2406).teaches == 2158 and wb.item(4496).slots == 6 and wb.quest(33).level == 2 and wb.vendor_items().items[2].price == 10)
      assert(wb.dialog().quests[1].on_offer and wb.dialog().quests[1].id == 783)
      assert(obs.objects[1].marked and obs.objects[1].name == "Milly's Harvest" and #obs.objects == 2)
      for _, item in ipairs(obs.items) do
        if item.worn and item.name == "Worn Greatsword" then wb.sell(item.guid) end
        if item.entry == 118 then wb.use_item(item.guid) end
      end
      wb.buy(159, 5)
      wb.quest_turn_in(wb.dialog().npc, 33, 1)
      assert(wb.object(1744).place == 1 and wb.object(1744).reach == 10 and not wb.object(161557).place)
      assert(wb.item(5956).name == "Blacksmith Hammer" and not wb.item(118).tool_for)
      wb.unlearn(164)
    end
  )");
  struct Sink : ActionSink {
    std::vector<Action> got;
    uint64_t act(const Action& a, std::string*) override { return got.push_back(a), 1; }
  } sink;
  Bus bus(loop);
  std::string error;
  BrainContext context{&bus, dir, "Tester", me, nullptr, &errands};
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  if (lua) {
    lua->decide(o, sink);
    if (lua->status().find("lua_errors=0") == std::string::npos) fprintf(stderr, "%s\n", lua->status().c_str());
    CHECK(lua->status().find("lua_errors=0") != std::string::npos && sink.got.size() == 5);
    if (sink.got.size() == 5)
      CHECK(sink.got[0].kind == kUseItem && sink.got[0].guid == potion && sink.got[1].kind == kSell &&
            sink.got[1].guid == sword_guid && sink.got[2].kind == kBuy && sink.got[2].spell == 159 &&
            sink.got[2].param == 5 && sink.got[3].kind == kQuestTurnIn && sink.got[3].guid == npc &&
            sink.got[3].spell == 33 && sink.got[3].param == 1 &&
            sink.got[4].kind == kUnlearnSkill && sink.got[4].spell == 164);
  }
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// The bank: a list of its own that no rule for carried things sees, and stacks that change sides.
static void test_bank() {
  using namespace brain;
  using Stage = Errand::Stage;
  const uint64_t me = 7, npc = 0xF130000000003309ull, ore = 0x4000000000000b01ull, sword = 0x4000000000000b02ull,
                 ore_there = 0x4000000000000b03ull, box = 0x4000000000000b04ull, gem = 0x4000000000000b05ull,
                 robe = 0x4000000000000b06ull;
  auto slot = [](int n) { return static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * n); };
  auto inside = [](int n) { return static_cast<uint16_t>(field::CONTAINER_SLOTS + 2 * n); };
  auto place = [](std::map<uint16_t, uint32_t> fields, uint16_t at, uint64_t g) {
    fields[at] = static_cast<uint32_t>(g), fields[static_cast<uint16_t>(at + 1)] = static_cast<uint32_t>(g >> 32);
    return fields;
  };
  World world;
  // Carried: ore in the backpack's first place, a sword in its second. In the bank: ore in the first place, a robe
  // in the last (slot 66), a bag of four in the first bag place (67) with a gem in its third.
  std::map<uint16_t, uint32_t> body = {{field::UNIT_HEALTH, 60}, {field::UNIT_LEVEL, 3}};
  body = place(place(body, slot(23), ore), slot(24), sword);
  Holdings without = (put_object(world, me, 4, body), holdings(world, me));
  body = place(place(place(body, slot(39), ore_there), slot(66), robe), slot(67), box);
  body = place(body, slot(74), 0x4000000000000bffull);   // Sold, and still to be bought back: nobody's.
  CHECK(put_object(world, me, 4, body));
  CHECK(put_object(world, ore, 1, {{3, 2770}, {field::ITEM_STACK_COUNT, 5}}));
  CHECK(put_object(world, sword, 1, {{3, 49778}}));
  CHECK(put_object(world, ore_there, 1, {{3, 2770}, {field::ITEM_STACK_COUNT, 10}}));
  CHECK(put_object(world, robe, 1, {{3, 6096}}));
  CHECK(put_object(world, box, 2, place({{3, 4496}, {field::CONTAINER_NUM_SLOTS, 4}}, inside(2), gem)));
  CHECK(put_object(world, gem, 1, {{3, 774}, {field::ITEM_STACK_COUNT, 2}}));

  Holdings held = holdings(world, me);
  CHECK(held.items.size() == 2 && held.free_slots == 14 && held.free_slots == without.free_slots && held.free_slot == 25 &&
        held.count_of(2770) == 5 && !held.find(ore_there) && !held.find(robe) && !held.find(box) && !held.find(gem));
  Banked stored = banked(world, me);
  CHECK(stored.items.size() == 4 && stored.free_slots == 26 + 3 && stored.count_of(2770) == 10 && !stored.find(ore) &&
        !stored.find(0x4000000000000bffull) && banked(world, 99).items.empty());
  const HeldItem *a = stored.find(robe), *b = stored.find(gem);
  CHECK(a && a->bag == 255 && a->slot == 66 && !a->worn() && !a->is_bag() && b && b->bag == 67 && b->slot == 2 && b->count == 2);

  struct Sent { uint32_t opcode; Bytes body; };
  std::vector<Sent> sent;
  uint64_t self = me;
  Errands errands(world, &self, [&](uint32_t opcode, ByteView out) {
    return sent.push_back({opcode, Bytes(out.begin(), out.end())}), true;
  });
  auto last = [&]() -> const Errand& { return errands.errands().back(); };

  // Nothing moves before a bank was opened. Another banker's answer is not ours.
  errands.deposit(ore, 100);
  CHECK(sent.empty() && last().stage == Stage::not_sent && last().note == "no bank opened yet");
  errands.bank(npc, 200);
  Writer guid, other;
  guid.u64(npc), other.u64(npc + 1);
  CHECK(sent.back().opcode == op::CMSG_BANKER_ACTIVATE && sent.back().body == Bytes(guid.data().begin(), guid.data().end()));
  CHECK(errands.handle(op::SMSG_SHOW_BANK, other, 210) && last().pending());
  CHECK(errands.handle(op::SMSG_SHOW_BANK, guid, 220) && last().stage == Stage::done && errands.banker() == npc);

  // Each way takes only what lies on its side: the wrong one would turn the server's hand round.
  size_t before = sent.size();
  errands.deposit(robe, 300);
  CHECK(sent.size() == before && last().stage == Stage::not_sent && last().note == "not holding that item");
  errands.withdraw(ore, 310);
  CHECK(sent.size() == before && last().stage == Stage::not_sent && last().note == "not in the bank");

  // Into a free place, the thing itself.
  errands.deposit(sword, 400);
  CHECK(sent.back().opcode == op::CMSG_AUTOBANK_ITEM && sent.back().body == Bytes({255, 24}) && last().pending() && last().arg == 49778);
  errands.poll(410);
  CHECK(last().pending());
  CHECK(change_object(world, me, place({}, slot(24), 0)));
  errands.poll(420);
  CHECK(last().pending());   // Gone from our bags is not yet seen in the bank.
  CHECK(change_object(world, me, place({}, slot(40), sword)));
  errands.poll(430);
  CHECK(last().stage == Stage::done && !holdings(world, me).find(sword) && banked(world, me).find(sword));

  // Onto a stack that lies there: ours is no more, theirs has grown.
  errands.deposit(ore, 500);
  CHECK(sent.back().body == Bytes({255, 23}) && last().count == 5);
  CHECK(change_object(world, ore_there, {{field::ITEM_STACK_COUNT, 15}}));
  errands.poll(510);
  CHECK(last().pending());   // Still in our bag.
  CHECK(change_object(world, me, place({}, slot(23), 0)));
  errands.poll(520);
  CHECK(last().stage == Stage::done && holdings(world, me).items.empty());

  // Out of a bag in the bank: refused first, then it comes.
  errands.withdraw(gem, 600);
  CHECK(sent.back().opcode == op::CMSG_AUTOSTORE_BANK_ITEM && sent.back().body == Bytes({67, 2}) && last().pending());
  Writer full;
  full.u8(50).u64(gem).u64(0).u8(0);
  CHECK(errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, full, 610) && last().stage == Stage::failed && last().code == 50);
  CHECK(!errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, full, 615));
  errands.withdraw(gem, 620);
  CHECK(change_object(world, box, place({}, inside(2), 0)) && change_object(world, me, place({}, slot(23), gem)));
  errands.poll(630);
  CHECK(last().stage == Stage::done && holdings(world, me).count_of(774) == 2 && banked(world, me).free_slots == 25 + 4);
  Writer no_room;
  no_room.u8(51).u64(gem).u64(0).u8(0);
  errands.deposit(gem, 700);
  CHECK(errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, no_room, 710) && last().stage == Stage::failed && last().code == 51);

  // Places for a bag. One is bought and has a bag; the banker is asked for the second, and his answer counts.
  const uint64_t sack = 0x4000000000000b07ull, pouch = 0x4000000000000b08ull;
  auto bought = [&](uint32_t n) { return change_object(world, me, {{field::PLAYER_BYTES_2, 0x02000005u | n << 16}}); };
  auto answer = [&](uint32_t result, uint64_t at) {
    Writer w(4);
    w.u32(result);
    return errands.handle(op::SMSG_BUY_BANK_SLOT_RESULT, w, at);
  };
  CHECK(banked(world, me).bag_places == 0 && bought(1) && banked(world, me).bag_places == 1 && banked(world, me).next_bag_slot == 68);
  errands.buy_bank_slot(720);
  CHECK(sent.back().opcode == op::CMSG_BUY_BANK_SLOT && sent.back().body == Bytes(guid.data().begin(), guid.data().end()) &&
        last().pending() && last().arg == 2);
  CHECK(answer(1, 721) && last().stage == Stage::failed && last().code == 1 && last().note == "not enough money");
  errands.buy_bank_slot(722);
  CHECK(answer(0, 723) && last().stage == Stage::failed && last().code == 0);

  // A bag of six from the backpack goes to the exact place. Not bought: the server refuses it, naming the bag.
  CHECK(put_object(world, sack, 2, {{3, 4496}, {field::CONTAINER_NUM_SLOTS, 6}}) && change_object(world, me, place({}, slot(30), sack)));
  uint32_t room_before = banked(world, me).free_slots;
  errands.bank_bag(sack, -1, 730);
  CHECK(sent.back().opcode == op::CMSG_SWAP_ITEM && sent.back().body == Bytes({255, 68, 255, 30}) && last().pending() && last().count == 68);
  Writer unbought;
  unbought.u8(34).u64(sack).u64(0).u8(0);
  CHECK(errands.handle(op::SMSG_INVENTORY_CHANGE_FAILURE, unbought, 731) && last().stage == Stage::failed && last().code == 34);
  errands.buy_bank_slot(732);
  CHECK(answer(3, 733) && last().stage == Stage::done && last().code == 0 && bought(2) && banked(world, me).bag_places == 2);
  CHECK(banked(world, me).free_slots == room_before);   // A bought place alone holds nothing.
  errands.bank_bag(sack, -1, 740);
  errands.poll(741);
  CHECK(last().pending());
  CHECK(change_object(world, me, place(place({}, slot(30), 0), slot(68), sack)));
  errands.poll(742);
  CHECK(last().stage == Stage::done && banked(world, me).free_slots == room_before + 6 && !holdings(world, me).find(sack) &&
        banked(world, me).next_bag_slot == 69);

  // What lies in the new bag is found, and its place is no longer free.
  CHECK(change_object(world, sack, place({}, inside(5), gem)) && change_object(world, me, place({}, slot(23), 0)));
  const Banked fuller = banked(world, me);
  const HeldItem* moved = fuller.find(gem);
  CHECK(moved && moved->bag == 68 && moved->slot == 5 && fuller.free_slots == room_before + 5);
  CHECK(change_object(world, sack, place({}, inside(5), 0)) && change_object(world, me, place({}, slot(23), gem)));

  // A bag lying among the bank's goods can be hung too, and a place named. One that hangs already stays, and
  // no place outside the seven is asked for.
  CHECK(put_object(world, pouch, 2, {{3, 4496}, {field::CONTAINER_NUM_SLOTS, 6}}) && change_object(world, me, place({}, slot(50), pouch)));
  errands.bank_bag(pouch, 70, 750);
  CHECK(sent.back().body == Bytes({255, 70, 255, 50}) && last().count == 70);
  CHECK(change_object(world, me, place(place({}, slot(50), 0), slot(70), pouch)));
  errands.poll(751);
  CHECK(last().stage == Stage::done);
  before = sent.size();
  errands.bank_bag(sack, -1, 760);
  CHECK(last().stage == Stage::not_sent && last().note == "hangs in the bank already");
  errands.bank_bag(gem, 66, 761);
  CHECK(last().stage == Stage::not_sent);
  CHECK(bought(7));
  errands.buy_bank_slot(762);
  CHECK(last().stage == Stage::not_sent && last().note == "every place for a bag is bought" && sent.size() == before);

  // Out of his reach the server says nothing; a new connection has to open the bank again.
  errands.deposit(gem, 800);
  errands.poll(800 + 6000);
  CHECK(last().stage == Stage::unknown);
  errands.reset(7000);
  CHECK(!errands.banker());
  errands.buy_bank_slot(7010);
  CHECK(last().stage == Stage::not_sent && last().note == "no bank opened yet");

  // A policy sees both lists apart, and its three requests reach the body as asked.
  std::string dir = strf("/tmp/wb-selftest-bank-%d", getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua", R"(
    function decide(obs)
      local there, free, places, price = wb.bank_items()
      assert(places == 2 and price == 100000)
      assert(#there == 1 and free == 12 and there[1].entry == 6096 and there[1].slot == 66 and there[1].worn == false)
      assert(#wb.items() == 0 and #obs.items == 0 and obs.free_slots == 3)
      local ok, id = wb.bank("f130000000003309")
      assert(ok == true and id == 1)
      wb.deposit("4000000000000b01")
      wb.withdraw(there[1].guid)
      assert(wb.buy_bank_slot() == true)
      wb.bank_bag("4000000000000b04")
      wb.bank_bag("4000000000000b04", 70)
    end
  )");
  struct Sink : ActionSink {
    std::vector<std::pair<Bank, uint64_t>> got;
    uint64_t act(const Action&, std::string*) override { return 0; }
    uint64_t bank(Bank what, uint64_t g, int s, std::string*) override { return got.push_back({what, g}), slots.push_back(s), got.size(); }
    std::vector<int> slots;
  } sink;
  BookView book;
  book.all_items = [] { return std::vector<ObsItem>(); };
  book.bank_items = [&](BookView::BankRoom* room) {
    std::vector<ObsItem> all(1);
    all[0].guid = robe, all[0].entry = 6096, all[0].count = 1, all[0].bag = 255, all[0].slot = 66;
    *room = {12, 2, 100000};
    return all;
  };
  BrainContext context{nullptr, dir, "Tester", me};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  if (lua) {
    auto o = std::make_unique<Observation>();
    o->guid = me, o->free_slots = 3;
    lua->decide(*o, sink);
    if (lua->status().find("lua_errors=0") == std::string::npos) fprintf(stderr, "%s\n", lua->status().c_str());
    CHECK(sink.got == (std::vector<std::pair<ActionSink::Bank, uint64_t>>{
                          {ActionSink::Bank::open, npc}, {ActionSink::Bank::deposit, ore}, {ActionSink::Bank::withdraw, robe},
                          {ActionSink::Bank::buy_place, 0}, {ActionSink::Bank::hang_bag, box}, {ActionSink::Bank::hang_bag, box}}));
    CHECK(sink.slots == (std::vector<int>{-1, -1, -1, -1, -1, 70}));
  }
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// The post and the auction house: every request's bytes, every reply decoded,
// and each errand settled by what the server said.
static void test_post() {
  using namespace brain;
  using Stage = Errand::Stage;
  World world;
  uint64_t self = 0x84;
  struct Sent { uint32_t opcode; Bytes body; };
  std::vector<Sent> sent;
  Errands errands(world, &self, [&](uint32_t opcode, ByteView body) {
    return sent.push_back({opcode, Bytes(body.begin(), body.end())}), true;
  });
  auto last = [&]() -> const Errand& { return errands.errands().back(); };
  auto was = [&](uint32_t opcode, const Bytes& body) { return sent.back().opcode == opcode && sent.back().body == body; };
  const uint64_t box = 0xF110000000000123ull, npc = 0xF130000000002211ull;
  const uint64_t ore = 0x4000000000000a01ull, bar = 0x4000000000000a02ull, friend_guid = 0x99;
  CHECK(std::string(errand_kind_name(Errand::Kind::mail_list)) == "mail_list" &&
        std::string(errand_kind_name(Errand::Kind::auction_cancel)) == "auction_cancel" &&
        std::string(errand_kind_name(static_cast<Errand::Kind>(kErrandKinds - 1))) == "bank_bag" &&
        std::string(errand_kind_name(static_cast<Errand::Kind>(200))) == "none");

  // --- Mail. Nothing can be taken before a list has arrived.
  errands.mail_take(box, 7, 50);
  CHECK(sent.empty() && last().stage == Stage::not_sent && !last().note.empty());
  errands.mail_list(box, 100);
  CHECK(was(op::CMSG_GET_MAIL_LIST, {0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1}) && last().pending());

  // Two mails: one from a player with money and two items, one from the auction house.
  auto mail_item = [](Writer& w, uint8_t slot, uint32_t low, uint32_t entry, uint32_t count, uint32_t charges) {
    w.u8(slot).u32(low).u32(entry);
    for (int i = 0; i < 7; ++i) w.u32(i == 0 ? 66u : 0u).u32(0).u32(0);
    w.u32(static_cast<uint32_t>(-5)).u32(11).u32(count).u32(charges).u32(40).u32(35).u8(0);
  };
  Writer list;
  list.u32(3).u8(2);
  list.u16(0).u32(7).u8(0).u64(friend_guid).u32(0).u32(0).u32(41).u32(500).u32(0x10).f32(29.5f).u32(0);
  list.cstr("Ore for you").cstr("As promised.").u8(2);
  mail_item(list, 0, 0xa01, 2770, 20, 0);
  mail_item(list, 1, 0xa02, 2840, 5, 3);
  list.u16(0).u32(8).u8(2).u32(2).u32(0).u32(0).u32(62).u32(12345).u32(0).f32(30.0f).u32(0);
  list.cstr("2770:0:1").cstr("").u8(0);
  CHECK(list.data().size() == 5 + (2 + 4 + 1 + 8 + 28 + 12 + 13 + 1 + 2 * 118) + (2 + 4 + 1 + 4 + 28 + 9 + 1 + 1));
  // Cut short anywhere, it changes nothing and the request is left unknown.
  for (size_t cut : {size_t{4}, size_t{30}, list.data().size() - 1, list.data().size() - 60}) {
    Errands scratch(world, &self, [](uint32_t, ByteView) { return true; });
    scratch.mail_list(box, 100);
    CHECK(scratch.handle(op::SMSG_MAIL_LIST_RESULT, ByteView(list.data().data(), cut), 120) &&
          !scratch.inbox().at_ms && scratch.inbox().mails.empty() && scratch.errands().back().stage == Stage::unknown);
  }
  CHECK(errands.handle(op::SMSG_MAIL_LIST_RESULT, list, 150) && last().stage == Stage::done && last().count == 2 &&
        last().arg == 3);
  const Inbox& in = errands.inbox();
  CHECK(in.mailbox == box && in.at_ms == 150 && in.total == 3 && in.mails.size() == 2);
  if (in.mails.size() == 2) {
    const Mail& a = in.mails[0];
    const Mail& b = in.mails[1];
    CHECK(a.id == 7 && a.type == 0 && a.sender == friend_guid && a.cod == 0 && a.stationery == 41 && a.money == 500 &&
          a.flags == 0x10 && a.days_left == 29.5f && a.subject == "Ore for you" && a.body == "As promised." &&
          a.items.size() == 2);
    if (a.items.size() == 2)
      CHECK(a.items[0].slot == 0 && a.items[0].guid_low == 0xa01 && a.items[0].entry == 2770 && a.items[0].count == 20 &&
            a.items[0].enchants[0].id == 66 && a.items[0].random_property == -5 && a.items[0].suffix_factor == 11 &&
            a.items[1].slot == 1 && a.items[1].guid_low == 0xa02 && a.items[1].entry == 2840 && a.items[1].count == 5 &&
            a.items[1].charges == 3 && a.items[1].max_durability == 40 && a.items[1].durability == 35);
    CHECK(b.id == 8 && b.type == 2 && b.sender == 2 && b.money == 12345 && b.stationery == 62 && b.days_left == 30.0f &&
          b.subject == "2770:0:1" && b.body.empty() && b.items.empty());
  }

  // Taking: one request for the money and one for each item, done when all three are confirmed.
  size_t before = sent.size();
  errands.mail_take(box, 7, 200);
  CHECK(sent.size() == before + 3 && last().pending() && last().count == 3);
  if (sent.size() == before + 3) {
    CHECK(sent[before].opcode == op::CMSG_MAIL_TAKE_MONEY &&
          sent[before].body == Bytes({0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 7, 0, 0, 0}));
    CHECK(sent[before + 1].opcode == op::CMSG_MAIL_TAKE_ITEM &&
          sent[before + 1].body == Bytes({0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 7, 0, 0, 0, 0x01, 0x0a, 0, 0}));
    CHECK(sent[before + 2].opcode == op::CMSG_MAIL_TAKE_ITEM &&
          sent[before + 2].body == Bytes({0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 7, 0, 0, 0, 0x02, 0x0a, 0, 0}));
  }
  auto mail_result = [&](uint32_t mail, uint32_t action, uint32_t error, std::initializer_list<uint32_t> more, uint64_t at) {
    Writer w;
    w.u32(mail).u32(action).u32(error);
    for (uint32_t v : more) w.u32(v);
    return errands.handle(op::SMSG_SEND_MAIL_RESULT, w, at);
  };
  CHECK(mail_result(7, 1, 0, {}, 210) && last().pending() && last().count == 2 && in.mails[0].money == 0);
  // An item answer without its item fields is no answer.
  CHECK(mail_result(7, 2, 0, {0xa01}, 215) && last().pending() && last().count == 2 && in.mails[0].items.size() == 2);
  CHECK(mail_result(7, 2, 0, {0xa01, 20}, 220) && last().pending() && in.mails[0].items.size() == 1);
  CHECK(mail_result(7, 2, 0, {0xa02, 5}, 230) && last().stage == Stage::done && last().money == 500 &&
        in.mails[0].items.empty() && last().resolved_ms == 230);
  errands.mail_take(box, 7, 240);
  CHECK(last().stage == Stage::not_sent);   // Nothing is left on it.
  // Full bags: the server's own refusal, with the inventory error it named.
  errands.mail_take(box, 8, 250);
  CHECK(was(op::CMSG_MAIL_TAKE_MONEY, {0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 8, 0, 0, 0}) && last().count == 1);
  CHECK(mail_result(8, 1, 1, {50}, 260) && last().stage == Stage::failed && last().code == 1 &&
        last().note.find("50") != std::string::npos && in.mails[1].money == 12345);

  // Sending: mailbox, three strings, stationery, the items by guid, money, cash on delivery.
  errands.mail_send(box, "Thrall", "Hi", "Yo", 0x01020304, 9, {ore, bar}, 300);
  CHECK(was(op::CMSG_SEND_MAIL, {0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 'T', 'h', 'r', 'a', 'l', 'l', 0, 'H', 'i', 0, 'Y', 'o', 0,
                                 41, 0, 0, 0, 0, 0, 0, 0, 2,
                                 0, 0x01, 0x0a, 0, 0, 0, 0, 0, 0x40, 1, 0x02, 0x0a, 0, 0, 0, 0, 0, 0x40,
                                 0x04, 0x03, 0x02, 0x01, 9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}));
  CHECK(last().pending() && last().arg == 0x01020304 && last().count == 2);
  CHECK(mail_result(0, 0, 4, {}, 310) && last().stage == Stage::failed && last().code == 4 &&
        last().note == "recipient not found");
  errands.mail_send(box, "Thrall", "", "", 0, 0, {}, 320);
  CHECK(sent.back().body.size() == 8 + 7 + 1 + 1 + 8 + 1 + 8 + 9);
  CHECK(mail_result(0, 0, 0, {}, 330) && last().stage == Stage::done && last().code == 0);
  CHECK(mail_result(0, 0, 0, {}, 331));   // Nobody's: nothing to settle, nothing breaks.

  // Marking read, returning and deleting.
  CHECK(errands.mail_read(box, 8) && was(op::CMSG_MAIL_MARK_AS_READ, {0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 8, 0, 0, 0}) &&
        (in.mails[1].flags & 1));
  errands.mail_return(box, 7, 340);
  CHECK(was(op::CMSG_MAIL_RETURN_TO_SENDER, {0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 7, 0, 0, 0, 0x99, 0, 0, 0, 0, 0, 0, 0}));
  CHECK(mail_result(7, 3, 6, {}, 345) && last().stage == Stage::failed && last().code == 6 && in.mails.size() == 2);
  errands.mail_delete(box, 7, 350);
  CHECK(was(op::CMSG_MAIL_DELETE, {0x23, 0x01, 0, 0, 0, 0, 0x10, 0xF1, 7, 0, 0, 0, 0, 0, 0, 0}) && last().pending());
  CHECK(mail_result(99, 4, 0, {}, 355) && last().pending() && in.mails.size() == 2);   // About another mail.
  CHECK(mail_result(7, 4, 0, {}, 360) && last().stage == Stage::done && in.mails.size() == 1 && in.mails[0].id == 8 &&
        in.total == 2);
  errands.mail_delete(box, 8, 370);
  errands.poll(370 + 5001);
  CHECK(last().stage == Stage::unknown);   // The server never answered.

  // What the server volunteers about mail waiting.
  Writer got_mail;
  got_mail.u32(0);
  CHECK(errands.handle(op::SMSG_RECEIVED_MAIL, got_mail, 6000) && errands.mail_notice().received_ms == 6000);
  errands.ask_mail_time();
  CHECK(was(op::MSG_QUERY_NEXT_MAIL_TIME, {}));
  Writer next;
  next.f32(0).u32(1).u64(friend_guid).u32(0).u32(0).u32(41).f32(-3.0f);
  CHECK(errands.handle(op::MSG_QUERY_NEXT_MAIL_TIME, ByteView(next.data().data(), 20), 6050) && !errands.mail_notice().asked_ms);
  CHECK(errands.handle(op::MSG_QUERY_NEXT_MAIL_TIME, next, 6100) && errands.mail_notice().asked_ms == 6100 &&
        errands.mail_notice().senders == 1);

  // --- The auction house.
  errands.auction_hello(npc, 7000);
  CHECK(was(op::MSG_AUCTION_HELLO, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1}));
  Writer hello;
  hello.u64(npc).u32(6).u8(1);
  CHECK(errands.handle(op::MSG_AUCTION_HELLO, ByteView(hello.data().data(), 12), 7005) && last().pending());
  CHECK(errands.handle(op::MSG_AUCTION_HELLO, hello, 7010) && last().stage == Stage::done && last().arg == 6 &&
        errands.auction_house().house == 6 && errands.auction_house().enabled);

  // A search: offset, name, levels, slot, class, subclass, quality, usable, everything-at-once, then sort columns.
  AuctionQuery q;
  q.start = 50;
  q.name = "ore";
  q.min_level = 10, q.max_level = 20;
  q.inventory_type = 13, q.item_class = 7, q.subclass = 0x0102, q.quality = 2;
  q.usable = true;
  q.sort = {{2, false}, {9, true}};
  errands.auction_list(npc, q, 7100);
  CHECK(was(op::CMSG_AUCTION_LIST_ITEMS, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 50, 0, 0, 0, 'o', 'r', 'e', 0, 10, 20,
                                          13, 0, 0, 0, 7, 0, 0, 0, 0x02, 0x01, 0, 0, 2, 0, 0, 0, 1, 0, 2, 2, 0, 9, 1}));
  errands.auction_list(npc, AuctionQuery{}, 7110);   // Anything at all, unsorted.
  CHECK(was(op::CMSG_AUCTION_LIST_ITEMS, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 0, 0, 0, 0, 0, 0, 0,
                                          0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
                                          0xff, 0xff, 0xff, 0xff, 0, 0, 0}));
  auto auction = [](Writer& w, uint32_t id, uint32_t entry, uint32_t count, uint64_t owner, uint32_t start,
                    uint32_t step, uint32_t buyout, uint32_t left_ms, uint64_t bidder, uint32_t bid) {
    w.u32(id).u32(entry);
    for (int i = 0; i < 7; ++i) w.u32(i == 6 ? 77u : 0u).u32(i == 6 ? 5u : 0u).u32(i == 6 ? 1u : 0u);
    w.u32(static_cast<uint32_t>(-12)).u32(21).u32(count).u32(0xffffffff).u32(0);
    w.u64(owner).u32(start).u32(step).u32(buyout).u32(left_ms).u64(bidder).u32(bid);
  };
  Writer page;
  page.u32(2);
  auction(page, 901, 2770, 20, 0x55, 1000, 0, 5000, 3600000, 0, 0);
  auction(page, 902, 2840, 5, 0x56, 200, 13, 0, 1800000, 0x57, 260);
  page.u32(73).u32(300);
  CHECK(page.data().size() == 4 + 2 * 148 + 8);
  for (size_t cut : {size_t{3}, size_t{4}, size_t{4 + 148}, page.data().size() - 1, page.data().size() - 8}) {
    Errands scratch(world, &self, [](uint32_t, ByteView) { return true; });
    scratch.auction_list(npc, AuctionQuery{}, 100);
    CHECK(scratch.handle(op::SMSG_AUCTION_LIST_RESULT, ByteView(page.data().data(), cut), 120) &&
          !scratch.auctions().at_ms && scratch.auctions().items.empty() && scratch.errands().back().stage == Stage::unknown);
  }
  Writer liar;   // Claims a million auctions and holds none.
  liar.u32(1000000).u32(0).u32(0);
  {
    Errands scratch(world, &self, [](uint32_t, ByteView) { return true; });
    CHECK(scratch.handle(op::SMSG_AUCTION_LIST_RESULT, liar, 120) && !scratch.auctions().at_ms);
  }
  // Replies come in the order asked: the first search gets the first page.
  CHECK(errands.handle(op::SMSG_AUCTION_LIST_RESULT, page, 7150));
  {
    const Errand& first = errands.errands()[errands.errands().size() - 2];
    CHECK(first.kind == Errand::Kind::auction_list && first.stage == Stage::done && first.count == 2 && first.arg == 73 &&
          last().pending());
  }
  const AuctionPage& found = errands.auctions();
  CHECK(found.npc == npc && found.at_ms == 7150 && found.total == 73 && found.search_delay_ms == 300 && found.items.size() == 2);
  if (found.items.size() == 2) {
    const Auction& a = found.items[0];
    const Auction& b = found.items[1];
    CHECK(a.id == 901 && a.entry == 2770 && a.count == 20 && a.charges == 0xffffffff && a.owner == 0x55 &&
          a.start_bid == 1000 && a.min_increment == 0 && a.buyout == 5000 && a.time_left_ms == 3600000 && a.bidder == 0 &&
          a.bid == 0 && a.random_property == -12 && a.suffix_factor == 21 && a.enchants[6].id == 77 &&
          a.enchants[6].duration == 5 && a.enchants[6].charges == 1 && a.enchants[0].id == 0);
    CHECK(b.id == 902 && b.entry == 2840 && b.count == 5 && b.owner == 0x56 && b.start_bid == 200 && b.min_increment == 13 &&
          b.buyout == 0 && b.time_left_ms == 1800000 && b.bidder == 0x57 && b.bid == 260);
  }
  Writer none;
  none.u32(0).u32(0).u32(300);
  CHECK(errands.handle(op::SMSG_AUCTION_LIST_RESULT, none, 7160) && last().stage == Stage::done && last().count == 0 &&
        errands.auctions().items.empty() && errands.auctions().at_ms == 7160);

  // Our own auctions and our bids are separate lists.
  errands.auction_mine(npc, 7200);
  CHECK(was(op::CMSG_AUCTION_LIST_OWNER_ITEMS, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 0, 0, 0, 0}));
  CHECK(errands.handle(op::SMSG_AUCTION_OWNER_LIST_RESULT, page, 7210) && last().stage == Stage::done &&
        errands.auctions_mine().items.size() == 2 && errands.auctions().items.empty());
  errands.auction_bids(npc, 7220);
  CHECK(was(op::CMSG_AUCTION_LIST_BIDDER_ITEMS, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 0, 0, 0, 0, 0, 0, 0, 0}));
  CHECK(errands.handle(op::SMSG_AUCTION_BIDDER_LIST_RESULT, none, 7230) && last().stage == Stage::done &&
        errands.auctions_bid().at_ms == 7230 && errands.auctions_bid().items.empty());

  // Selling: the stacks with their counts, then bid, buyout and minutes.
  auto command = [&](uint32_t id, uint32_t action, uint32_t error, std::initializer_list<uint32_t> more, uint64_t at) {
    Writer w;
    w.u32(id).u32(action).u32(error);
    for (uint32_t v : more) w.u32(v);
    return errands.handle(op::SMSG_AUCTION_COMMAND_RESULT, w, at);
  };
  errands.auction_sell(npc, {{ore, 20}}, 1000, 5000, 720, 7300);
  CHECK(was(op::CMSG_AUCTION_SELL_ITEM, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 1, 0, 0, 0,
                                         0x01, 0x0a, 0, 0, 0, 0, 0, 0x40, 20, 0, 0, 0,
                                         0xe8, 0x03, 0, 0, 0x88, 0x13, 0, 0, 0xd0, 0x02, 0, 0}));
  CHECK(last().pending() && last().guid == ore && last().count == 20);
  Writer short_result;
  short_result.u32(903).u32(0);
  CHECK(errands.handle(op::SMSG_AUCTION_COMMAND_RESULT, short_result, 7305) && last().pending() &&
        !errands.auction_reply().at_ms);
  CHECK(command(903, 0, 0, {}, 7310) && last().stage == Stage::done && last().arg == 903 &&
        errands.auction_reply().auction == 903);
  errands.auction_sell(npc, {{ore, 5}, {bar, 3}}, 10, 0, 2880, 7320);
  CHECK(sent.back().body.size() == 8 + 4 + 2 * 12 + 12 && sent.back().body[8] == 2 && last().count == 8);
  CHECK(command(0, 0, 1, {}, 7325) && last().pending());   // The inventory error must come with its code.
  CHECK(command(0, 0, 1, {22}, 7330) && last().stage == Stage::failed && last().code == 1 &&
        errands.auction_reply().inventory_error == 22 && last().note.find("22") != std::string::npos);

  // Bidding, which is also how a buyout is made.
  errands.auction_bid(npc, 902, 273, 7400);
  CHECK(was(op::CMSG_AUCTION_PLACE_BID, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 0x86, 0x03, 0, 0, 0x11, 0x01, 0, 0}));
  CHECK(command(902, 2, 5, {0x57, 0}, 7405) && last().pending());   // A higher bid names who, how much and the step.
  CHECK(command(902, 2, 5, {0x57, 0, 300, 15}, 7410) && last().stage == Stage::failed && last().code == 5 &&
        errands.auction_reply().bidder == 0x57 && errands.auction_reply().bid == 300 &&
        errands.auction_reply().min_increment == 15);
  errands.auction_bid(npc, 902, 315, 7420);
  CHECK(command(902, 2, 0, {16}, 7430) && last().stage == Stage::done && errands.auction_reply().min_increment == 16);
  errands.auction_bid(npc, 901, 1, 7440);
  CHECK(command(0, 2, 3, {}, 7450) && last().stage == Stage::failed && last().code == 3 && last().note == "not enough money");

  // Cancelling one of ours.
  errands.auction_cancel(npc, 903, 7500);
  CHECK(was(op::CMSG_AUCTION_REMOVE_ITEM, {0x11, 0x22, 0, 0, 0, 0, 0x30, 0xF1, 0x87, 0x03, 0, 0}));
  CHECK(command(903, 1, 0, {}, 7510) && last().stage == Stage::done);
  errands.auction_cancel(npc, 904, 7520);
  CHECK(command(0, 1, 2, {}, 7530) && last().stage == Stage::failed && last().code == 2);

  // Outbid on one, sold another.
  Writer outbid, sold;
  outbid.u32(6).u32(902).u64(0x58).u32(400).u32(20).u32(2840).u32(0);
  sold.u32(903).u32(5000).u32(0).u64(0).u32(2770).u32(0).f32(0);
  CHECK(errands.handle(op::SMSG_AUCTION_BIDDER_NOTIFICATION, ByteView(outbid.data().data(), 27), 7600) &&
        errands.auction_notices().empty());
  CHECK(errands.handle(op::SMSG_AUCTION_BIDDER_NOTIFICATION, outbid, 7610) &&
        errands.handle(op::SMSG_AUCTION_OWNER_NOTIFICATION, sold, 7620) && errands.auction_notices().size() == 2);
  if (errands.auction_notices().size() == 2) {
    const AuctionNotice& a = errands.auction_notices()[0];
    const AuctionNotice& b = errands.auction_notices()[1];
    CHECK(!a.ours && a.house == 6 && a.auction == 902 && a.bidder == 0x58 && a.bid == 400 && a.min_increment == 20 &&
          a.item == 2840 && b.ours && b.auction == 903 && b.bid == 5000 && b.item == 2770);
  }
  CHECK(!errands.handle(op::SMSG_AUCTION_REMOVED_NOTIFICATION, none, 7700));   // Not ours to read.

  // A dropped connection leaves what was asked unknown and forgets the lists.
  errands.auction_bid(npc, 901, 5000, 7800);
  errands.reset(7810);
  CHECK(last().stage == Stage::unknown && !errands.inbox().at_ms && !errands.auctions_mine().at_ms);

  // A Lua policy reads the inbox and a page, and every request reaches the body as asked.
  errands.mail_list(box, 8000);
  errands.handle(op::SMSG_MAIL_LIST_RESULT, list, 8010);
  errands.auction_list(npc, AuctionQuery{}, 8020);
  errands.handle(op::SMSG_AUCTION_LIST_RESULT, page, 8030);
  std::string dir = strf("/tmp/wb-selftest-post-%d", getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua", R"(
    function decide(obs)
      local box, npc = "f110000000000123", "f130000000002211"
      local mail, lots = wb.mail(), wb.auctions()
      assert(#mail == 2 and mail[1].id == 7 and mail[1].money == 500 and mail[1].subject == "Ore for you")
      assert(mail[1].sender == "0000000000000099" and mail[1].days_left == 29.5 and not mail[1].read)
      assert(#mail[1].items == 2 and mail[1].items[2].slot == 1 and mail[1].items[2].entry == 2840 and mail[1].items[2].count == 5)
      assert(mail[2].type == 2 and mail[2].cod == 0 and #mail[2].items == 0)
      assert(#lots == 2 and lots[2].id == 902 and lots[2].entry == 2840 and lots[2].count == 5 and lots[2].bid == 260)
      assert(lots[2].min_increment == 13 and lots[2].buyout == 0 and lots[2].seconds_left == 1800 and lots[2].total == 73)
      assert(lots[2].owner == "0000000000000056" and lots[2].bidder == "0000000000000057" and lots[1].bidder == nil)
      assert(wb.auctions("mine") == nil and wb.mail_waiting() == false and #wb.auction_notices() == 2)
      local ok, id = wb.mail_list(box)
      assert(ok == true and id == 1)
      wb.mail_take(box, 7)
      wb.mail_delete(box, 8)
      wb.mail_return(box, 8)
      ok, id = wb.mail_send(box, "Thrall", "Hi", "Yo", 1234, { "4000000000000a01", "4000000000000a02" })
      assert(ok == true and id == 77)
      ok, id = wb.auction_search(npc, { name = "ore", min_level = 10, max_level = 20, class = 7, subclass = 0,
                                        quality = 2, usable = true, start = 50, sort = 2, descending = true })
      assert(ok == true and id == 78)
      wb.auction_search(npc)
      ok, id = wb.auction_sell(npc, "4000000000000a01", 20, 1000, 5000, 12)
      assert(ok == true and id == 79)
      wb.auction_bid(npc, 902, 4000000000)
      wb.auction_mine(npc)
      wb.auction_bids(npc)
      wb.auction_cancel(npc, 903)
      wb.auction_hello(npc)
      wb.mail_check()
    end
  )");
  struct Sink : ActionSink {
    std::vector<Action> got;
    std::vector<Letter> letters;
    std::vector<AuctionQuery> searches;
    std::vector<std::array<uint64_t, 6>> sales;
    uint64_t act(const Action& a, std::string*) override { return got.push_back(a), 1; }
    uint64_t mail_send(const Letter& l, std::string*) override { return letters.push_back(l), 77; }
    uint64_t auction_search(uint64_t, const AuctionQuery& query, std::string*) override { return searches.push_back(query), 78; }
    uint64_t auction_sell(uint64_t n, uint64_t item, uint32_t count, uint32_t bid, uint32_t buyout, uint32_t minutes,
                          std::string*) override {
      return sales.push_back({n, item, count, bid, buyout, minutes}), 79;
    }
  } sink;
  Loop loop;
  Bus bus(loop);
  std::string error;
  BrainContext context{&bus, dir, "Tester", self, nullptr, &errands};
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  if (lua) {
    Observation o{};
    o.guid = self;
    lua->decide(o, sink);
    if (lua->status().find("lua_errors=0") == std::string::npos) fprintf(stderr, "%s\n", lua->status().c_str());
    CHECK(lua->status().find("lua_errors=0") != std::string::npos && sink.got.size() == 10);
    if (sink.got.size() == 10)
      CHECK(sink.got[0].kind == kMailList && sink.got[0].guid == box && sink.got[1].kind == kMailTake &&
            sink.got[1].spell == 7 && sink.got[2].kind == kMailDelete && sink.got[2].spell == 8 &&
            sink.got[3].kind == kMailReturn && sink.got[4].kind == kAuctionBid && sink.got[4].guid == npc &&
            sink.got[4].spell == 902 && sink.got[4].target == 4000000000ull && sink.got[5].kind == kAuctionMine &&
            sink.got[6].kind == kAuctionBids && sink.got[7].kind == kAuctionCancel && sink.got[7].spell == 903 &&
            sink.got[8].kind == kAuctionHello && sink.got[9].kind == kMailCheck);
    CHECK(sink.letters.size() == 1 && sink.searches.size() == 2 && sink.sales.size() == 1);
    if (sink.letters.size() == 1 && sink.searches.size() == 2 && sink.sales.size() == 1) {
      const ActionSink::Letter& l = sink.letters[0];
      CHECK(l.mailbox == box && l.to == "Thrall" && l.subject == "Hi" && l.body == "Yo" && l.money == 1234 && l.cod == 0 &&
            l.items == std::vector<uint64_t>({ore, bar}));
      const AuctionQuery& s = sink.searches[0];
      CHECK(s.name == "ore" && s.min_level == 10 && s.max_level == 20 && s.item_class == 7 && s.subclass == 0 &&
            s.inventory_type == 0xffffffff && s.quality == 2 && s.usable && !s.get_all && s.start == 50 &&
            s.sort.size() == 1 && s.sort[0].first == 2 && s.sort[0].second);
      const AuctionQuery& any = sink.searches[1];
      CHECK(any.name.empty() && any.item_class == 0xffffffff && any.quality == 0xffffffff && any.sort.empty() && !any.usable);
      CHECK(sink.sales[0] == (std::array<uint64_t, 6>{npc, ore, 20, 1000, 5000, 720}));
    }
  }
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// The lit-up question, asked of the states a unit carries and the states a spell names.
static void test_lit_up_logic() {
  CHECK(!aura_state_lit(0, 1, 0));           // Riposte with no states: not lit.
  CHECK(aura_state_lit(1, 1, 0));            // The defense state a parry or block lights.
  CHECK(!aura_state_lit(2, 1, 0));           // Another state carried, not the one wanted.
  CHECK(aura_state_lit(64, 7, 0));           // The hunter's parry state.
  CHECK(!aura_state_lit(0xffffffffu, 0, 0)); // A spell that names no state: nothing to light.
  CHECK(!aura_state_lit(4096, 0, 12));       // A spell that names only a forbidden state.
  CHECK(aura_state_lit(1, 1, 2));            // Wanted state carried, forbidden state absent.
  CHECK(!aura_state_lit(3, 1, 2));           // Wanted state carried, forbidden state carried too.
  CHECK(!aura_state_lit(0, 33, 0));          // A state the mask cannot carry: not lit.
}

// wb.lit_up and wb.aura_state, answered from the states a book reports and the client's
// spell data. Needs WB_DBC_DIR like the spell data tests.
static void test_lit_up_word() {
  using namespace brain;
  const char* dir_env = getenv("WB_DBC_DIR");
  if (!dir_env || !*dir_env) {
    fprintf(stderr, "lit up: skipped (set WB_DBC_DIR to the dbc directory)\n");
    return;
  }
  const SpellData* spells = spell_data(dir_env);
  if (!spells) {
    fprintf(stderr, "lit up: skipped (the dbc directory holds no spell data)\n");
    return;
  }
  std::string dir = "/tmp/wb-selftest-litup-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) local phase = litup_phase or 0 litup_phase = phase + 1 "
             "if phase == 0 then "
             "  assert(wb.aura_state() == 0) assert(wb.aura_state('f130000123000001') == nil) "
             "  assert(wb.lit_up(14251) == false) assert(wb.lit_up(635) == false) "
             "  assert(wb.lit_up(999999) == nil) "
             "elseif phase == 1 then "
             "  assert(wb.aura_state() == 1) assert(wb.lit_up(14251) == true) "
             "  assert(wb.lit_up(19306) == false) "
             "else "
             "  assert(wb.aura_state() == 64) assert(wb.lit_up(19306) == true) "
             "  assert(wb.lit_up(1784) == false) "
             "end "
             "wb.cast(1, 'f130000123000001', 1) end");
  uint32_t states = 0;
  BookView book;
  book.aura_state = [&states](uint64_t guid, uint32_t* out) {
    if (guid) return false;  // Another unit: not known here.
    *out = states;
    return true;
  };
  struct Sink : ActionSink {
    int said = 0;
    uint64_t act(const Action&, std::string*) override { return ++said, 1; }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  context.spells = spells;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  Observation o{};   // Zeroed: the policy asks the book and the spell data, not obs.
  if (lua) lua->decide(o, sink);
  states = 1;
  if (lua) lua->decide(o, sink);
  states = 64;
  if (lua) lua->decide(o, sink);
  CHECK(sink.said == 3);
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// Needs the client's DBC files; set WB_DBC_DIR to exercise it.
static void test_senses(const SpellData& spells);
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
  CHECK(spells->map_kind(0) == 0 && spells->map_kind(369) == 0 && spells->map_kind(33) == 1 && spells->map_kind(509) == 2 &&
        spells->map_kind(489) == 3 && spells->map_kind(559) == 4 && spells->map_kind(99999) == -1);
  {  // How far, how long, and what follows: a bomb's mark and its burst, and a tick every three seconds.
    SpellInfo mark, burst, rot;
    CHECK(spells->find(25698, &mark) && mark.duration_ms == 7000 && mark.triggers[0] == 25699 && mark.radius[0] == 0);
    { SpellInfo bolt, blow; CHECK(spells->find(116, &bolt) && bolt.prevention == 1); CHECK(spells->find(78, &blow) && blow.prevention == 2);
    SpellInfo veins; CHECK(bolt.gcd_ms == 1500 && spells->find(12472, &veins) && veins.gcd_ms == 0); }
    CHECK(spells->find(25699, &burst) && burst.radius[0] == 20 && burst.points[0] == 4688 && burst.spread[0] > 0);
    CHECK(spells->find(172, &rot) && rot.name == "Corruption" && rot.period_ms[0] == 3000);
    SpellInfo brand;
    CHECK(spells->find(16071, &brand) && brand.name == "Curse of the Firebrand" && brand.period_ms[0] == 60000);
  }
  {  // The states a spell asks for: Riposte lights when a parry or block lights the defense state;
     // Execute wants a target under a fifth of its health; Stealth wants no state 12 on us.
    SpellInfo riposte, execute, stealth;
    CHECK(spells->find(14251, &riposte) && riposte.name == "Riposte" && riposte.caster_aura_state == 1 &&
          riposte.target_aura_state == 0 && riposte.caster_aura_state_not == 0 && riposte.target_aura_state_not == 0);
    CHECK(spells->find(5308, &execute) && execute.name == "Execute" && execute.target_aura_state == 2 &&
          execute.caster_aura_state == 0);
    CHECK(spells->find(1784, &stealth) && stealth.name == "Stealth" && stealth.caster_aura_state_not == 12 &&
          stealth.caster_aura_state == 0);
  }
  {  // What a recipe needs beside its reagents: a copper bar the forge, a copper rod's enchantment that rod or a better.
    SpellData::Recipe smelt, health, shirt;
    CHECK(spells->recipe(2657, &smelt) && smelt.place == 3 && spells->place_name(3) == "Forge" && !smelt.tool[0]);
    CHECK(spells->recipe(7418, &health) && !health.place && health.tool[0] == 6 && spells->tool_name(6) == "Runed Copper Rod");
    CHECK(spells->recipe(3915, &shirt) && !shirt.place && !shirt.tool[0] && !shirt.tool_item[0]);
    CHECK(spells->serves_as(7) == std::vector<uint32_t>({6, 7}) && spells->serves_as(6) == std::vector<uint32_t>{6} &&
          spells->serves_as(0).empty());
  }
  // Factions, locks and trigger volumes from the same files.
  CHECK(spells->hostile(1, 2) && spells->hostile(2, 1) && !spells->hostile(1, 1) && !spells->hostile(1, 12) &&
        spells->hostile(2, 12) && !spells->hostile(1, 0));
  CHECK(spells->lock_accepts(43, 13) && !spells->lock_accepts(43, 17) && spells->lock_accepts(1479, 17));
  {  // Lock.dbc as wb.lock gives it: the Shadowforge Lock (key 11000 or Lockpicking 250), a brazier (the torch).
    SpellData::LockWay ways[8];
    uint32_t n = 0;
    CHECK(spells->lock_ways(680, ways, &n) && n == 5);   // The key, Lockpicking 250, and three scripted kinds.
    bool key = false, pick = false;
    for (uint32_t i = 0; i < n; ++i) {
      key = key || (ways[i].kind == 1 && ways[i].index == 11000);
      pick = pick || (ways[i].kind == 2 && ways[i].index == 1 && ways[i].skill == 250);
    }
    CHECK(key && pick);
    CHECK(spells->lock_ways(799, ways, &n) && n == 1 && ways[0].kind == 1 && ways[0].index == 11885);
    CHECK(!spells->lock_ways(4000000, ways, &n) && n == 0);
    // Friendly is not "not hostile": a human (template 1) is friendly to Stormwind
    // (12) and not to Undercity (68), which an orc (2) is friendly to.
    CHECK(spells->friendly(1, 12));
    CHECK(!spells->friendly(1, 68));
    CHECK(spells->friendly(2, 68));
    CHECK(!spells->friendly(2, 12));
    CHECK(!spells->friendly(1, 4000000));
  }
  {  // Talents: three trees a class, rows that start at 0, prerequisites inside the class.
    for (uint32_t cls : {1u, 2u, 3u, 4u, 5u, 7u, 8u, 9u, 11u}) {
      std::vector<TalentInfo> all = spells->talents(cls);
      CHECK(all.size() > 60 && all.size() < 110);
      uint32_t tabs = 0, top_row[4] = {}, points = 0;
      for (const TalentInfo& t : all) {
        CHECK(t.tab >= 1 && t.tab <= 3 && t.max_rank >= 1 && t.max_rank <= 5 && t.row <= 10 && t.col <= 3);
        tabs |= 1u << t.tab;
        if (t.row == 0) ++top_row[t.tab];
        points += t.max_rank;
        SpellInfo info;
        CHECK(spells->find(t.rank_spell[0], &info) && !info.name.empty());
        if (t.needs) {
          bool found = false;
          for (const TalentInfo& o : all) found = found || (o.id == t.needs && o.tab == t.tab && o.max_rank >= t.requires_ranks);
          CHECK(found);
        }
      }
      CHECK(tabs == 0xe && top_row[1] && top_row[2] && top_row[3] && points > 200);
    }
    std::vector<TalentInfo> mage = spells->talents(8);
    bool frost = false;
    for (const TalentInfo& t : mage) frost = frost || (t.tab == 3 && t.tab_name == "Frost");
    CHECK(frost && spells->talents(0).empty() && spells->talents(99).empty());
  }
  CHECK(spells->area_triggers(489).size() == 12 && spells->area_triggers(489)[0].contains(1540, 1481, 353) &&
        !spells->area_triggers(489)[0].contains(1560, 1481, 353));
  test_senses(*spells);
  fprintf(stderr, "spell data: %zu spells\n", spells->count());
}

// Who joins in mid-air finds the flight in the snapshot. Nobody else hears of it again.
static void test_joining_a_flight() {
  const uint64_t me = 0x0600000000000223ull;
  std::string dir = strf("/tmp/wb-selftest-fly-%d", getpid()), error;
  Loop loop;
  World world;
  Bus character(loop), first(loop), second(loop);
  Spectator spectator(loop, character, world);
  world.set_listener(&spectator);
  spectator.set_identity(me, 0);
  SpectatorMirror seen[2];
  size_t batches[2] = {};
  CHECK(character.open(dir, "body", [](const bus::Message&, const sockaddr_un&, socklen_t) {}, &error));
  CHECK(first.open(dir + "/spectators", "first", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    ++batches[0];
    CHECK(seen[0].apply(m.body));
  }, &error));
  CHECK(second.open(dir + "/spectators", "second", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    ++batches[1];
    CHECK(seen[1].apply(m.body));
  }, &error));
  Writer w;
  w.u32(1).u8(2);
  packed(w, me);
  w.u8(4).u16(0x40).f32(0).f32(0).f32(50).f32(0);
  w.u8(1).u32(1u << 24).u32(60);
  CHECK(world.apply_update(w, false, Loop::clock_ms(), &error));
  Writer m;
  packed(m, me);
  m.u8(0).f32(0).f32(0).f32(50).u32(7).u8(0).u32(0x2000).u32(60000).u32(3);
  m.f32(100).f32(0).f32(50).f32(100).f32(100).f32(50).f32(100).f32(200).f32(50);
  uint64_t began = Loop::clock_ms() - 20000;
  CHECK(world.apply_monster_move(m, began));
  spectator.subscribe(first.path(), true);
  spectator.subscribe(second.path(), true);
  for (int i = 0; i < 3; ++i) spectator.subscribe(second.path(), true);   // It takes a fresh picture again and again.
  spectator.flush();
  loop.after(100, [&] { loop.stop(); });
  loop.run();
  CHECK(batches[0] == 1 && batches[1] == 4 && seen[0].packets() == 0 && seen[1].packets() == 0);
  for (SpectatorMirror& mirror : seen) {
    const Entity* e = mirror.find(me);
    CHECK(e && e->spline.flags == 0x2000 && e->spline.path.size() == 4 && e->spline.duration_ms == 60000 && e->spline.start_ms == began);
  }
  first.close();
  second.close();
  character.close();
  rmdir((dir + "/spectators").c_str());
  rmdir(dir.c_str());
}

// A flight goes along a curve through its points, each piece in the time its length takes.
static void test_flight_curve() {
  Entity e;
  e.guid = 7;
  e.has_position = true;
  e.spline.flags = 0x2000;
  e.spline.start_ms = 1000;
  e.spline.duration_ms = 4000;
  e.spline.path = {{0, 0, 50}, {100, 0, 50}, {200, 0, 50}, {200, 100, 50}, {200, 200, 50}};   // One corner, the same both ways.
  Vec3 corner = e.position_at(3000), before = e.position_at(2500), after = e.position_at(3500);
  CHECK(std::fabs(corner.x - 200) < 1 && std::fabs(corner.y) < 1 && corner.z == 50);
  CHECK(before.y < -5 && after.x > 205);   // It swings out before the corner and after it.
  CHECK(e.position_at(1000).x == 0 && e.position_at(5000).y == 200);
  e.spline.flags = 0x1000;   // A walk along the same points turns sharply.
  CHECK(std::fabs(e.position_at(2500).y) < 0.01f && std::fabs(e.position_at(2500).x - 150) < 0.01f);

  // Somebody comes into view in the air: the server tells all its points, with one more at either end.
  World world;
  std::string error;
  Writer w;
  w.u32(1).u8(2);
  packed(w, 9);
  w.u8(4).u16(0x20).u32(0x08000000).u16(0).u32(0).f32(150).f32(-6).f32(50).f32(0).u32(0);
  for (int i = 0; i < 9; ++i) w.f32(7);
  w.u32(0x2000).u32(1500).u32(4000).u32(5).f32(1).f32(1).f32(0).u32(0).u32(7);
  w.f32(-1).f32(0).f32(50);
  for (const Vec3& p : e.spline.path) w.f32(p.x).f32(p.y).f32(p.z);
  w.f32(200).f32(200).f32(50).u8(1).f32(200).f32(200).f32(50);
  w.u8(1).u32(1u << 24).u32(60);
  CHECK(world.apply_update(w, false, 9000, &error));
  const Entity* other = world.find(9);
  CHECK(other && other->spline.path.size() == 5 && other->spline.path[0].x == 0 && other->spline.path[4].y == 200);
  CHECK(other && std::fabs(other->position_at(9000).x - before.x) < 0.01f && std::fabs(other->position_at(9000).y - before.y) < 0.01f);
  CHECK(other && std::fabs(other->position_at(9500).x - corner.x) < 0.01f && !other->spline.active(11500));
}

// A consumer that takes a snapshot and then follows the stream ends up with
// the same entities as the world model it is watching.
static void test_spectator() {
  {   // The items packets name, each in its own place.
    Writer window, start, won, push, chat;
    window.u64(1).u8(1).u32(50).u8(2);
    for (uint32_t item : {2318u, 7718u}) window.u8(0).u32(item).u32(1).u32(0).u32(0).u32(0).u8(0);
    CHECK((spectate::items_named(op::SMSG_LOOT_RESPONSE, window) == std::vector<uint32_t>{2318, 7718}));
    start.u64(1).u32(189).u32(0).u32(7717).u32(0);
    CHECK((spectate::items_named(op::SMSG_LOOT_START_ROLL, start) == std::vector<uint32_t>{7717}));
    won.u64(1).u32(0).u32(7717).u32(0);
    CHECK((spectate::items_named(op::SMSG_LOOT_ROLL_WON, won) == std::vector<uint32_t>{7717}));
    push.u64(1).u32(0).u32(0).u32(1).u8(255).u32(23).u32(7717).u32(0);
    CHECK((spectate::items_named(op::SMSG_ITEM_PUSH_RESULT, push) == std::vector<uint32_t>{7717}));
    std::string line = "|cff0070dd|Hitem:7717:0:0|h[Ravager]|h|r and |Hitem:2318:0|h[Light Leather]|h";
    chat.bytes(ByteView(reinterpret_cast<const uint8_t*>(line.data()), line.size()));
    CHECK((spectate::items_named(op::SMSG_MESSAGECHAT, chat) == std::vector<uint32_t>{7717, 2318}));
    CHECK(spectate::items_named(op::SMSG_LOOT_ROLL, Bytes{1, 2, 3}).empty());   // Cut short: nothing.
  }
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
  CHECK(spectator.status().find("packet") == std::string::npos && spectator.status(true).find("packet_next_seq=1") != std::string::npos);

  // Subscribe mid-cast, with an aura already up; record to a file as well.
  std::string file = dir + "/run.wbspec";
  CHECK(spectator.record(file, &error));
  CHECK(!spectator.record(file, &error));  // Never overwrites a recording.
  CHECK(spectator.record(file + "2", &error));
  spectator.subscribe(viewer.path());
  // A second viewer asks for the packets too: a stream of its own, and the first one's is as it was.
  Bus packet_viewer(loop);
  SpectatorMirror with_packets;
  std::string packet_text;
  std::map<uint64_t, Bytes> more;
  CHECK(packet_viewer.open(dir + "/spectators", "packets", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    CHECK(with_packets.apply(m.body, &packet_text));
    // What only packet consumers get, behind each entity.
    Reader r(m.body);
    r.skip(spectate::kBatchHeader);
    for (uint16_t before = 0; r.remaining() >= spectate::kRecordHeader;) {
      uint16_t type = r.u16();
      r.u16();
      size_t size = r.u32() - spectate::kRecordHeader;
      r.u64();
      uint64_t guid = r.u64();
      ByteView body = r.take(size);
      if (type == spectate::kMore) more[guid] = Bytes(body.begin(), body.end());
      CHECK((before == spectate::kEntity) == (type == spectate::kMore));
      before = type;
    }
  }, &error));
  CHECK(!spectator.wants_packets());
  spectator.packet(0, op::SMSG_ATTACKERSTATEUPDATE, Bytes{1, 2, 3}, 1900);   // Nobody asked yet: nothing.
  spectator.subscribe(packet_viewer.path(), true);
  CHECK(spectator.wants_packets());
  spectator.packet(0, op::SMSG_ATTACKERSTATEUPDATE, Bytes{1, 2, 3}, 1950);
  spectator.packet(0, op::SMSG_AUTH_RESPONSE, Bytes{9}, 1951);               // The session's own: left out.
  spectator.packet(0, op::SMSG_MESSAGECHAT, Bytes{7, 0, 0}, 1952);           // A whisper: left out.
  spectator.packet(0, op::SMSG_MESSAGECHAT, Bytes{1, 0, 0}, 1953);           // Said aloud: kept.
  spectator.packet(1, op::MSG_MOVE_HEARTBEAT, Bytes{4, 5}, 1954);            // Our own movement: kept.
  spectator.packet(1, op::CMSG_MESSAGECHAT, Bytes{6}, 1955);                 // Anything else we send: left out.
  spectator.packet(0, op::SMSG_COMPRESSED_UPDATE_OBJECT, Bytes(90000, 0x5a), 1956);   // Too big for one batch: three pieces.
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
  CHECK(live.packets() == 0 && text.find("packet") == std::string::npos);
  CHECK(with_packets.synced() && with_packets.gaps() == 0 && with_packets.entities().size() == world.entities().size());
  CHECK(with_packets.packets() == 4 && with_packets.packet_bytes() == 3 + 3 + 2 + 90000);
  CHECK(packet_text.find("received 0x14a 3 bytes") != std::string::npos && packet_text.find("sent 0x0ee 2 bytes") != std::string::npos);
  CHECK(packet_text.find("(more follow)") != std::string::npos && packet_text.find("starts spell 6666") != std::string::npos);
  CHECK(text.find("starts spell 6666") != std::string::npos && text.find("hits") != std::string::npos);

  // The recording replays to the same state.
  spectator.stop_recording();
  Disk::get().settle();
  CHECK(spectator.status().find("recording_") == std::string::npos);   // Written and closed: nothing left to say.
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

  // A ship: its clock runs on from what the server said, and its passenger's place is on it.
  CHECK(more.count(me) && more.count(bear));
  const uint64_t ship = 0x1fc0000000000002, rider = 0x77, turned = 0x1122334455667788;
  uint64_t now = Loop::clock_ms();
  Writer sails;
  sails.u32(1).u8(2);
  packed(sails, ship);
  sails.u8(5).u16(0x252).f32(1).f32(2).f32(3).f32(4).u32(2).u32(193000000).u64(turned).u8(0);
  CHECK(world.apply_update(sails, false, now, &error));
  create(rider, 4, 20, 60, now);
  Writer aboard;
  packed(aboard, rider);
  aboard.u32(0x200).u16(0).u32(1).f32(20).f32(0).f32(0).f32(1);
  packed(aboard, ship);
  aboard.f32(12.5f).f32(1.5f).f32(6).f32(0.25f).u32(1).u8(0xff).u32(0);
  CHECK(world.apply_player_move(aboard, now));
  more.clear();
  spectator.subscribe(packet_viewer.path(), true);   // Somebody who joins now.
  loop.after(100, [&] { loop.stop(); });
  loop.run();
  Reader s(more[ship]);
  s.skip(8 + 16 + 36);
  CHECK(s.u64() == turned && s.u32() == 0);
  uint32_t clock = s.u32();
  CHECK(s.ok() && s.remaining() == 0 && clock >= 193000000 && clock <= 193000000 + (Loop::clock_ms() - now));
  Reader p(more[rider]);
  CHECK(p.u64() == ship && p.f32() == 12.5f && p.f32() == 1.5f && p.f32() == 6 && p.f32() == 0.25f);
  p.skip(36 + 12);
  CHECK(p.u32() == 0 && p.remaining() == 0);

  // A dead subscriber is dropped.
  CHECK(spectator.status().find("subscriber=") != std::string::npos);
  viewer.close();
  packet_viewer.close();
  set_health(bear, 250, 5000);
  spectator.flush();
  CHECK(spectator.status().find("subscriber=") == std::string::npos && !spectator.wants_packets());

  character.close();
  unlink(file.c_str());
  unlink((file + "2").c_str());
  rmdir((dir + "/spectators").c_str());
  rmdir(dir.c_str());
}

// Needs the client's DBC files; set WB_DBC_DIR to exercise it. The two
// templates are public world data, given here so no index file is needed.
static void test_taxi() {
  // By hand: 1 -> 2 -> 3 costs 30, 1 -> 3 direct costs 50, 4 is reachable only through 5, which is not known.
  Taxi t;
  for (uint32_t id = 1; id <= 5; ++id) t.add_node({id, 0, {}, "n", 1, 1});
  t.add_leg(1, 2, 10), t.add_leg(2, 3, 20), t.add_leg(1, 3, 50), t.add_leg(1, 5, 5), t.add_leg(5, 4, 5), t.add_leg(3, 1, 7);
  std::vector<uint32_t> known = {0x1u | 0x2u | 0x4u | 0x8u};   // 1, 2, 3, 4
  uint32_t cost = 0;
  std::vector<uint32_t> way = t.route(1, 3, known, &cost);
  CHECK(way == (std::vector<uint32_t>{1, 2, 3}) && cost == 30);
  CHECK(t.route(1, 4, known).empty());                 // only through a node we do not know
  CHECK(t.route(1, 5, known).empty());                 // the goal itself is not known
  CHECK(t.route(1, 1, known).empty() && t.route(3, 2, known).size() == 3);   // 3 -> 1 -> 2
  known[0] |= 0x10u;
  CHECK(t.route(1, 4, known, &cost) == (std::vector<uint32_t>{1, 5, 4}) && cost == 10);
  CHECK(Taxi::in_mask(known, 5) && !Taxi::in_mask(known, 6) && !Taxi::in_mask(known, 0) && !Taxi::in_mask(known, 33));
  if (const Taxi* real = Taxi::get()) {
    const TaxiNode* sw = real->node(2);
    CHECK(sw && sw->name.find("Stormwind") == 0 && sw->alliance_mount && !sw->horde_mount && sw->map == 0);
    std::vector<uint32_t> all(14, 0xffffffffu);
    CHECK(real->route(2, 6, all, &cost).size() >= 2 && cost > 0);   // Stormwind to Ironforge
  } else {
    fprintf(stderr, "taxi: the client tables skipped (set WB_DBC_DIR to the dbc directory)\n");
  }
}

// A throw ends before a wall, though there is walkable ground again behind it.
static void test_throw_stops_at_a_wall() {
  for (bool wall : {false, true}) {
    Loop loop;
    Mover::Hooks hooks;
    hooks.send = [](uint32_t, ByteView) { return true; };
    hooks.ticks = [] { return 1u; };
    hooks.ground = [](Vec3* p) { p->z = 0; return true; };
    if (wall) hooks.clear = [](const Vec3& from, const Vec3& to) { return !(from.x < 4.2f && to.x >= 4.2f); };
    Mover mover(loop, std::move(hooks));
    mover.place(7, {0, 0, 0}, 0);
    Writer w(32);   // Along x at 100 yd/s for about a tenth of a second: ten yards.
    w.u8(1).u8(7).u32(1).f32(1).f32(0).f32(100).f32(-0.96f);
    CHECK(mover.handle(op::SMSG_MOVE_KNOCK_BACK, w));
    loop.after(200, [&] { loop.stop(); });
    loop.run();
    float x = mover.position().x;
    CHECK(wall ? x > 2.5f && x < 3.8f : x > 9.5f && x < 10.5f);
  }
}

// A walk on the deck of a ship that sails and turns under us: aboard, about, and off again.
// Riding along in a player's sidecar: seated by the server, carried by the vehicle, put down again.
static void test_ride_along() {
  Loop loop;
  struct Said { uint32_t opcode; MovementInfo info; uint32_t tail; };
  std::vector<Said> said;
  Mover mover(loop, Mover::Hooks{[&](uint32_t opcode, ByteView body) {
                                   Reader r(body);
                                   Said s{opcode, {}, 0};
                                   CHECK(r.packed_guid() == 7);
                                   if (opcode == op::CMSG_FORCE_MOVE_ROOT_ACK || opcode == op::CMSG_FORCE_MOVE_UNROOT_ACK) s.tail = r.u32();
                                   CHECK(read_movement_info(r, &s.info));
                                   if (opcode == op::CMSG_MOVE_SPLINE_DONE) s.tail = r.u32();
                                   CHECK(r.done());
                                   said.push_back(s);
                                   return true;
                                 },
                                 [] { return 1234u; }, nullptr, nullptr, nullptr});
  auto run = [&](uint64_t ms) { loop.after(ms, [&] { loop.stop(); }); loop.run(); };
  auto root = [&](bool on) {
    Writer w(16);
    w.u8(1).u8(7).u32(on ? 1 : 2);
    CHECK(mover.handle(on ? op::SMSG_FORCE_MOVE_ROOT : op::SMSG_FORCE_MOVE_UNROOT, w));
  };
  // The way into the seat as the server words it: a path in the vehicle's frame, facing its bow at the end.
  Writer w(64);
  w.u8(0).f32(3).f32(0).f32(0).u32(55).u8(4).f32(0).u32(0).u32(40).u32(1).f32(0.5f).f32(-1).f32(0.25f);
  Reader r(w);
  World::MonsterMove move;
  CHECK(World::read_monster_move(r, 1000, &move) && r.done() && move.spline.id == 55 && move.spline.duration_ms == 40 &&
        move.has_final_angle && distance(move.spline.path.back(), {0.5f, -1, 0.25f}) == 0);

  Vec3 bike{100, 200, 10};
  float turn = 0;
  auto where = [&](Vec3* at, float* facing) { *at = bike, *facing = turn; return true; };
  mover.place(7, {103, 200, 10}, 1);
  CHECK(mover.vehicle() == 0);
  root(true);
  mover.sit(99, 1, move.spline.path.back(), move.final_angle, move.spline.id, move.spline.duration_ms, where);
  int seat = -1;
  CHECK(mover.vehicle(&seat) == 99 && seat == 1 && mover.riding() == 0);   // No boat: nothing of the boats' applies.
  CHECK(said.size() == 2 && said[1].opcode == op::MSG_MOVE_HEARTBEAT && said[1].info.transport == 99 &&
        said[1].info.flags == (moveflag::kOnTransport | moveflag::kRoot) && distance(said[1].info.transport_offset, {0.5f, -1, 0.25f}) == 0);
  run(60);
  CHECK(said.size() == 3 && said[2].opcode == op::CMSG_MOVE_SPLINE_DONE && said[2].tail == 55 && said[2].info.transport == 99);
  // Driven off: we are where the vehicle is, and say nothing. No walk, no stepping off by ourselves.
  bike = {500, -300, 40}, turn = 1.5707963f;
  CHECK(distance(mover.position(), {501, -299.5f, 40.25f}) < 0.01f && std::fabs(mover.orientation() - turn) < 0.01f);
  mover.alight({0, 0, 0});
  CHECK(!mover.follow({{501, -299, 40}, {510, -299, 40}}) && !mover.board(98, {0, 0, 0}, where) && mover.vehicle() == 99);
  run(1100);
  CHECK(said.size() == 3);

  // Out: the root ends, and the server moves us to the ground beside it.
  root(false);
  Entity self;
  self.position = {501, -299.5f, 40.25f};
  self.spline.id = 56, self.spline.start_ms = Loop::clock_ms(), self.spline.duration_ms = 40;
  self.spline.path = {self.position, {503, -300, 40}};
  mover.carry(self);
  CHECK(mover.vehicle() == 0 && !mover.rooted());
  run(60);
  CHECK(said.back().opcode == op::CMSG_MOVE_SPLINE_DONE && said.back().tail == 56 && said.back().info.flags == 0 &&
        distance(said.back().info.position, {503, -300, 40}) < 0.01f);
  run(420);   // The body is ours again a moment after such a path ends.
  CHECK(mover.follow({{503, -300, 40}, {510, -300, 40}}));
  mover.stop();
}

static void test_deck_walk() {
  Loop loop;
  struct Said { uint32_t opcode; MovementInfo info; uint64_t ms; };
  std::vector<Said> said;
  std::string finished;
  Mover mover(loop, Mover::Hooks{
                        [&](uint32_t opcode, ByteView body) {
                          Reader r(body);
                          Said s{opcode, {}, Loop::clock_ms()};
                          CHECK(r.packed_guid() == 7 && read_movement_info(r, &s.info) && r.done());   // As the server reads it.
                          said.push_back(s);
                          return true;
                        },
                        [] { return 1234u; }, nullptr, nullptr,
                        [&](bool arrived, const std::string& why) { finished = arrived ? "arrived" : why; }});
  Vec3 ship{100, 200, 10};
  float turn = 1.5707963f;   // The bow to the north: x on deck is y in the world.
  auto where = [&](Vec3* at, float* facing) { *at = ship, *facing = turn; return true; };
  auto run = [&](uint64_t ms) { loop.after(ms, [&] { loop.stop(); }); loop.run(); };
  auto near = [](float a, float b) { return std::fabs(a - b) < 0.05f; };
  auto count = [&](uint32_t opcode) { return std::count_if(said.begin(), said.end(), [&](const Said& s) { return s.opcode == opcode; }); };
  // Every word said aboard agrees with itself: the place in the world is the place on deck, carried by the ship.
  auto agree = [&] {
    for (const Said& s : said) {
      if (!(s.info.flags & moveflag::kOnTransport)) continue;
      float facing = s.info.transport_orientation;
      Vec3 w = to_world(ship, turn, s.info.transport_offset, &facing);
      CHECK(s.info.transport == 99 && distance(w, s.info.position) < 0.01f && near(facing, s.info.orientation));
    }
  };
  mover.set_speed(kWalk, 20), mover.set_speed(kRun, 100);
  mover.place(7, {100, 200, 10}, 0);
  CHECK(!mover.deck_walk({{1, 0, 0}}));   // Not aboard.
  CHECK(mover.board(99, {0, 0, 5}, where) && said.size() == 1 && !mover.moving());
  CHECK(said[0].opcode == op::MSG_MOVE_HEARTBEAT && said[0].info.flags == moveflag::kOnTransport);
  CHECK(std::cos(said[0].info.orientation) > 0.999f && near(std::remainder(said[0].info.transport_orientation, 6.2831853f), -1.5707963f));   // Facing as on land.
  CHECK(!mover.deck_walk({}) && !mover.follow({{100, 200, 10}, {110, 200, 10}}) && !mover.deck_walk({{NAN, 0, 0}}));

  // Four yards towards the bow, three to port, a yard up: walked, and told as on land.
  said.clear();
  CHECK(mover.deck_walk({{4, 0, 5}, {4, 3, 6}}) && mover.moving() && mover.walking());
  CHECK(said.size() == 3 && said[0].opcode == op::MSG_MOVE_SET_WALK_MODE && said[1].opcode == op::MSG_MOVE_SET_FACING &&
        said[2].opcode == op::MSG_MOVE_START_FORWARD);
  CHECK(said[2].info.flags == (moveflag::kOnTransport | moveflag::kForward | moveflag::kWalking));
  CHECK(near(mover.remaining_yards(), 4 + std::sqrt(10.0f)));
  run(120);
  CHECK(finished.empty() && mover.ride_offset().x > 1 && mover.ride_offset().x < 4 && mover.ride_offset().y == 0);
  agree();
  run(600);
  CHECK(finished == "arrived" && !mover.moving() && !mover.walking() && mover.riding() == 99);
  CHECK(distance(mover.ride_offset(), {4, 3, 6}) == 0 && distance(mover.position(), {97, 204, 16}) < 0.01f);
  CHECK(count(op::MSG_MOVE_STOP) == 1 && count(op::MSG_MOVE_SET_RUN_MODE) == 1 && count(op::MSG_MOVE_SET_FACING) == 2 &&
        count(op::MSG_MOVE_HEARTBEAT) >= 1);
  CHECK(said.back().info.flags == moveflag::kOnTransport && near(said.back().info.transport_orientation, 1.5707963f));
  agree();

  // The ship sails and turns: standing we keep our place and our facing on it.
  said.clear();
  ship = {500, -300, 40}, turn = 3.0f;
  run(1050);
  CHECK(!said.empty() && said.back().opcode == op::MSG_MOVE_HEARTBEAT && distance(mover.ride_offset(), {4, 3, 6}) == 0);
  agree();
  // To look out over the rail is kept as well, not turned back a second later.
  mover.face(0.5f);
  CHECK(said.back().opcode == op::MSG_MOVE_SET_FACING && near(said.back().info.orientation, 0.5f));
  run(1050);
  CHECK(said.back().opcode == op::MSG_MOVE_HEARTBEAT && near(said.back().info.orientation, 0.5f));
  agree();

  // Another way in the middle of one, then a stop: we stand where we had come to.
  said.clear(), finished.clear();
  CHECK(mover.deck_walk({{40, 3, 6}}));
  run(100);
  CHECK(mover.deck_walk({{-40, 3, 6}}) && finished == "replaced" && count(op::MSG_MOVE_STOP) == 0);
  run(200);
  mover.stop();
  CHECK(finished == "stopped" && !mover.moving() && count(op::MSG_MOVE_STOP) == 1 && mover.riding() == 99);
  float stood = mover.ride_offset().x;
  CHECK(stood < 4.5f && stood > -4);
  size_t so_far = said.size();
  run(1050);
  CHECK(mover.ride_offset().x == stood && said.size() > so_far);   // Still told once a second, so that the server carries us.
  agree();

  // Somebody's own choice of pace is left alone.
  CHECK(mover.walk(true) && mover.deck_walk({{0, 3, 6}}));
  run(500);
  CHECK(finished == "arrived" && mover.walking());
  mover.walk(false);

  // Off by the edge: the last word is a stop on land, no longer on the ship.
  said.clear(), finished.clear();
  Vec3 pier{501, -310, 46};
  CHECK(mover.deck_walk({{2, 3, 6}}, &pier));
  run(400);
  CHECK(finished == "arrived" && !mover.riding() && !mover.moving() && distance(mover.position(), pier) == 0);
  CHECK(count(op::MSG_MOVE_STOP) == 1);
  for (const Said& s : said)
    if (s.opcode == op::MSG_MOVE_STOP) CHECK(!(s.info.flags & moveflag::kOnTransport) && distance(s.info.position, pier) == 0);
  so_far = said.size();
  run(1100);
  CHECK(said.size() == so_far && mover.follow({pier, {510, -310, 46}}));   // The ride's clock is over, and we walk on land.
  mover.stop();

  // The ship sails while we walk to the edge: we stay aboard.
  CHECK(mover.board(99, {0, 0, 5}, where) && mover.deck_walk({{6, 0, 5}}, &pier));
  finished.clear();
  run(50);
  ship.x += 3;
  run(500);
  CHECK(finished == "the transport has sailed" && mover.riding() == 99 && distance(mover.ride_offset(), {6, 0, 5}) == 0);

  // Another map in the middle of a walk: it ends without a word, still aboard.
  CHECK(mover.deck_walk({{60, 0, 5}}));
  said.clear();
  mover.place(7, ship, 0, true, true);
  CHECK(said.empty() && finished == "moved by the server" && !mover.moving() && !mover.walking() && mover.riding() == 99);
  // The old way off, in the middle of a walk.
  CHECK(mover.deck_walk({{60, 0, 5}}));
  mover.alight(pier);
  CHECK(!mover.riding() && !mover.moving() && !mover.walking() && said.back().info.flags == 0 && distance(mover.position(), pier) == 0);

  // Moved by the server without the ship: the ride is over, on this map as on another, in a walk as standing.
  for (bool new_map : {false, true}) {
    CHECK(mover.board(99, {0, 0, 5}, where) && mover.deck_walk({{60, 0, 5}}));
    said.clear();
    mover.place(7, {1630, -4374, 31}, 0, new_map);
    CHECK(!mover.riding() && !mover.moving());
    run(1100);
    CHECK(said.empty() && distance(mover.position(), {1630, -4374, 31}) == 0);   // No word from the sea a second later.
  }
}

static // Two machines in one: two folders, a relay for each, a pipe between them.
void test_relay() {
  const std::string base = strf("/tmp/wb-selftest-relay-%d", getpid()), a = base + "a", b = base + "b";
  mkdir(a.c_str(), 0700), mkdir(b.c_str(), 0700);
  int line[2];
  CHECK(socketpair(AF_UNIX, SOCK_STREAM, 0, line) == 0);
  pid_t kids[2];
  for (int k = 0; k < 2; ++k)
    if ((kids[k] = fork()) == 0) {
      dup2(line[k], 0), dup2(line[k], 1);
      close(line[0]), close(line[1]);
      if (!freopen("/dev/null", "w", stderr)) _exit(1);
      _exit(relay(k ? b : a));
    }
  close(line[0]), close(line[1]);
  auto bound = [](const std::string& path) {
    const int fd = socket(AF_UNIX, SOCK_DGRAM, 0);
    sockaddr_un at{};
    at.sun_family = AF_UNIX;
    strcpy(at.sun_path, path.c_str());
    timeval wait{3, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof wait);
    CHECK(bind(fd, reinterpret_cast<sockaddr*>(&at), sizeof at) == 0);
    return fd;
  };
  auto say = [](int fd, const std::string& to, const std::string& what) {
    sockaddr_un at{};
    at.sun_family = AF_UNIX;
    strcpy(at.sun_path, to.c_str());
    return sendto(fd, what.data(), what.size(), 0, reinterpret_cast<sockaddr*>(&at), sizeof at) == static_cast<ssize_t>(what.size());
  };
  auto hear = [](int fd, std::string* from) {
    char text[256];
    sockaddr_un at{};
    socklen_t len = sizeof at;
    const ssize_t n = recvfrom(fd, text, sizeof text, 0, reinterpret_cast<sockaddr*>(&at), &len);
    *from = at.sun_path;
    return std::string(text, n > 0 ? static_cast<size_t>(n) : 0);
  };
  const int anna = bound(a + "/anna.sock"), bob = bound(b + "/bob.sock");
  auto there = [](const std::string& path, bool yes) {
    for (int i = 0; i < 60 && (access(path.c_str(), F_OK) == 0) != yes; ++i) usleep(100000);
    return (access(path.c_str(), F_OK) == 0) == yes;
  };
  CHECK(there(a + "/bob.sock", true) && there(b + "/anna.sock", true));
  std::string from;
  CHECK(say(anna, a + "/bob.sock", "hello") && hear(bob, &from) == "hello" && from == b + "/anna.sock");
  CHECK(say(bob, from, "you too") && hear(anna, &from) == "you too" && from == a + "/bob.sock");
  // A program with no name of its own (wb ctl, a camera) asks one of the others and is answered, big as it may be.
  std::string got, error;
  std::thread answer([&] {
    uint8_t in[256];
    sockaddr_un at{};
    socklen_t len = sizeof at;
    const ssize_t n = recvfrom(bob, in, sizeof in, 0, reinterpret_cast<sockaddr*>(&at), &len);
    if (n < 20) return;
    std::vector<uint8_t> out(in, in + 20);
    out[4] = bus::kCtlReply, out[5] = 0, out.resize(50020, 'x');
    sendto(bob, out.data(), out.size(), 0, reinterpret_cast<sockaddr*>(&at), len);
  });
  CHECK(bus_ctl(a + "/bob.sock", "status", 3000, &got, &error) && got == std::string(50000, 'x'));
  answer.join();
  // A camera here has a character there send its pictures; the socket it names is one of this side.
  const int camera = bound(a + "/camera.view");
  std::thread pictures([&] {
    uint8_t in[512];
    sockaddr_un at{};
    socklen_t len = sizeof at;
    const ssize_t n = recvfrom(bob, in, sizeof in, 0, reinterpret_cast<sockaddr*>(&at), &len);
    const std::string text(reinterpret_cast<char*>(in) + 20, n > 20 ? static_cast<size_t>(n) - 20 : 0);
    CHECK(text.rfind("spectate on " + b + "/view-", 0) == 0 && text.ends_with(" packets"));
    if (text.size() < 21) return;
    const std::string to = text.substr(12, text.size() - 20);
    for (int i = 0; i < 200; ++i)
      while (!say(bob, to, strf("picture %d", i)) && errno == EAGAIN) usleep(200);
    std::string list(reinterpret_cast<char*>(in), 20);   // The camera asks who watches, and looks for its own name.
    list[4] = bus::kCtlReply;
    CHECK(std::string(at.sun_path) == to && say(bob, to, list + "subscriber=" + to + " packets batches=200"));
    for (int i = 0; i < 100 && say(bob, to, "more"); ++i) usleep(30000);   // Until the camera is gone and we are told.
    CHECK(!say(bob, to, "more"));
  });
  got.clear();
  std::vector<uint8_t> ask(20);
  std::memcpy(ask.data(), &bus::kMagic, 4), ask[4] = bus::kCtlRequest;
  CHECK(say(camera, a + "/bob.sock", std::string(ask.begin(), ask.end()) + "spectate on " + a + "/camera.view packets"));
  bool all = true;
  for (int i = 0; i < 200; ++i) all = all && hear(camera, &from) == strf("picture %d", i) && from == a + "/bob.sock";
  CHECK(all);
  CHECK(hear(camera, &from).substr(20) == "subscriber=" + a + "/camera.view packets batches=200");
  close(camera), unlink((a + "/camera.view").c_str());
  pictures.join();
  // Who ends there is gone here; and nobody's own name is taken.
  close(bob), unlink((b + "/bob.sock").c_str());
  CHECK(there(a + "/bob.sock", false) && access((a + "/anna.sock").c_str(), F_OK) == 0);
  kill(kids[0], SIGTERM);   // One ends: so does the other, and takes the names away.
  for (pid_t k : kids) waitpid(k, nullptr, 0);
  CHECK(access((b + "/anna.sock").c_str(), F_OK) != 0);
  close(anna), unlink((a + "/anna.sock").c_str());
  CHECK(rmdir(a.c_str()) == 0 && rmdir(b.c_str()) == 0);
}

// Forty clients through the way to a server that answers in tiny pieces: everything arrives, each at its own.
void test_way() {
  auto listening = [](uint16_t* port) {
    const int fd = socket(AF_INET, SOCK_STREAM, 0);
    sockaddr_in at{};
    at.sin_family = AF_INET, at.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t len = sizeof at;
    CHECK(bind(fd, reinterpret_cast<sockaddr*>(&at), sizeof at) == 0 && listen(fd, 64) == 0);
    getsockname(fd, reinterpret_cast<sockaddr*>(&at), &len);
    *port = ntohs(at.sin_port);
    return fd;
  };
  uint16_t port;
  const int server = listening(&port);
  int line[2];
  CHECK(socketpair(AF_UNIX, SOCK_STREAM, 0, line) == 0);
  const pid_t far = fork();
  if (far == 0) {
    dup2(line[1], 0), dup2(line[1], 1), close(line[0]), close(line[1]);
    _exit(way({}));
  }
  close(line[1]);
  // The near end spoken by hand: what `way` with ports would send, compressed.
  z_stream out{}, in{};
  deflateInit(&out, 6), inflateInit(&in);
  auto put = [&](const std::string& plain) {
    std::string packed(plain.size() + 256, 0);
    out.next_in = reinterpret_cast<Bytef*>(const_cast<char*>(plain.data())), out.avail_in = static_cast<uInt>(plain.size());
    out.next_out = reinterpret_cast<Bytef*>(packed.data()), out.avail_out = static_cast<uInt>(packed.size());
    deflate(&out, Z_SYNC_FLUSH);
    const size_t n = packed.size() - out.avail_out;
    CHECK(write(line[0], packed.data(), n) == static_cast<ssize_t>(n));
  };
  auto frame = [](uint32_t id, uint16_t len, const std::string& data) {
    std::string f(6, 0);
    memcpy(f.data(), &id, 4), memcpy(f.data() + 4, &len, 2);
    return f + data;
  };
  std::string all;
  for (uint32_t id = 1; id <= 40; ++id) all += frame(id, 0xFFFF, std::string(reinterpret_cast<char*>(&port), 2)) + frame(id, 4, strf("%04u", id));
  put(all);
  std::thread serve([&] {
    for (int i = 0; i < 40; ++i) {
      const int fd = accept(server, nullptr, nullptr);
      char who[5] = {};
      CHECK(recv(fd, who, 4, MSG_WAITALL) == 4);
      const int on = 1;
      setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
      for (int k = 0; k < 300; ++k) CHECK(write(fd, strf("%s:%03d ", who, k).c_str(), 9) == 9);
      close(fd);
    }
  });
  std::map<uint32_t, std::string> got;
  std::set<uint32_t> ended;
  std::string plain;
  size_t wire = 0;
  timeval wait{5, 0};
  setsockopt(line[0], SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof wait);
  while (ended.size() < 40) {
    char part[4096], text[65536];
    const ssize_t n = recv(line[0], part, sizeof part, 0);
    if (n <= 0) break;
    wire += static_cast<size_t>(n);
    in.next_in = reinterpret_cast<Bytef*>(part), in.avail_in = static_cast<uInt>(n);
    do {
      in.next_out = reinterpret_cast<Bytef*>(text), in.avail_out = sizeof text;
      inflate(&in, Z_SYNC_FLUSH);
      plain.append(text, sizeof text - in.avail_out);
    } while (in.avail_in || in.avail_out == 0);
    for (uint32_t id; plain.size() >= 6;) {
      uint16_t len;
      memcpy(&id, plain.data(), 4), memcpy(&len, plain.data() + 4, 2);
      if (plain.size() < 6u + len) break;
      if (len == 0) ended.insert(id);
      got[id] += plain.substr(6, len), plain.erase(0, 6u + len);
    }
  }
  serve.join();
  bool whole = ended.size() == 40;
  for (uint32_t id = 1; id <= 40; ++id) {
    std::string want;
    for (int k = 0; k < 300; ++k) want += strf("%04u:%03d ", id, k);
    whole = whole && got[id] == want;
  }
  CHECK(whole);
  CHECK(wire < 40 * 300 * 9 / 2);   // And in half the bytes at most, tiny as the pieces were.
  close(line[0]), close(server);
  int how = 0;
  CHECK(waitpid(far, &how, 0) == far && WIFEXITED(how) && WEXITSTATUS(how) == 0);
  deflateEnd(&out), inflateEnd(&in);
}

void test_lua_pool() {
  LuaPool pool;
  struct Block { unsigned char* at; size_t size; unsigned char mark; };
  std::vector<Block> held;
  uint32_t dice = 7;
  auto roll = [&](uint32_t n) { dice = dice * 1664525u + 1013904223u; return (dice >> 8) % n; };
  auto whole = [](const Block& b, size_t n) {
    for (size_t i = 0; i < n; ++i) if (b.at[i] != b.mark) return false;
    return true;
  };
  bool good = true;
  for (int i = 0; i < 200000; ++i) {
    const size_t size = 1 + roll(roll(8) ? 600 : 5000);
    if (held.size() < 2000 && roll(2)) {
      Block b{static_cast<unsigned char*>(pool.resize(nullptr, 0, size)), size, static_cast<unsigned char>(i)};
      good = good && b.at && reinterpret_cast<uintptr_t>(b.at) % 16 == 0;
      memset(b.at, b.mark, size), held.push_back(b);
    } else if (!held.empty()) {
      Block& b = held[roll(static_cast<uint32_t>(held.size()))];
      good = good && whole(b, b.size);
      if (roll(2)) {   // Another size: what was there stays.
        b.at = static_cast<unsigned char*>(pool.resize(b.at, b.size, size));
        good = good && whole(b, std::min(b.size, size));
        b.size = size, memset(b.at, b.mark, size);
      } else {
        pool.resize(b.at, b.size, 0), b = held.back(), held.pop_back();
      }
    }
  }
  CHECK(good);
  for (const Block& b : held) pool.resize(b.at, b.size, 0);
  // What was given back serves again: a thousand small ones take hardly any new memory.
  const size_t slabs = pool.slabs();
  std::vector<void*> again;
  for (int i = 0; i < 1000; ++i) again.push_back(pool.resize(nullptr, 0, 40));
  for (void* p : again) pool.resize(p, 40, 0);
  CHECK(slabs > 0 && pool.slabs() <= slabs + 1);

  // What nobody holds goes back: to the depot, and its pages to the system. One slab a size may stay.
  const size_t lent = SlabDepot::get().lent();
  {
    LuaPool other;
    std::vector<void*> many;
    for (int i = 0; i < 400000; ++i) many.push_back(other.resize(nullptr, 0, 40)), memset(many.back(), 1, 40);
    void* big = other.resize(nullptr, 0, 100000);
    CHECK(other.slabs() > 200 && SlabDepot::get().lent() == lent + other.slabs() && other.held() == other.slabs() * LuaPool::kSlab + 100000);
    big = other.resize(big, 100000, 200000);
    CHECK(other.held() == other.slabs() * LuaPool::kSlab + 200000);
    other.resize(big, 200000, 0);
    auto resident = [] {   // Pages of ours in memory.
      FILE* f = fopen("/proc/self/statm", "r");
      size_t all = 0, in = 0;
      if (f && fscanf(f, "%zu %zu", &all, &in) != 2) in = 0;
      if (f) fclose(f);
      return in * static_cast<size_t>(sysconf(_SC_PAGESIZE));
    };
    const size_t full = resident(), had = other.held();
    for (void* p : many) other.resize(p, 40, 0);
    CHECK(other.slabs() == 1 && SlabDepot::get().lent() == lent + 1);
    CHECK(resident() + had * 9 / 10 < full);
    // A slab from the depot is as good as new for another size.
    many.clear();
    for (int i = 0; i < 20000; ++i) many.push_back(other.resize(nullptr, 0, 512)), memset(many.back(), 2, 512);
    for (void* p : many) other.resize(p, 512, 0);
    CHECK(other.slabs() == 2);
  }
  CHECK(SlabDepot::get().lent() == lent);
}

// `brain memory`: the tables by name, what hangs on each, and what nothing holds any more.
void test_lua_memory() {
  std::string dir = strf("/tmp/wb-selftest-memory-%d", getpid()), error;
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "memory = memory or {} memory.quest = {spots = {}, few = {1, 2, 3}}\n"
             "for i = 1, 3000 do memory.quest.spots['k' .. i] = {x = i, y = i} end\n"
             "local facts = {} for i = 1, 1000 do facts[i] = {i} end\n"
             "local both = memory.quest.spots\n"
             "function decide(obs) for i = 1, 200 do local t = {i, facts[i], both.k1} end end");
  Loop loop;
  Bus bus(loop);
  BrainContext context{&bus, dir, "Sizes", 7, nullptr, nullptr};
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  if (lua) {
    std::string text = lua->memory(50);
    auto row = [&](const std::string& name, double* kb) {
      std::istringstream in(text);
      for (std::string line; std::getline(in, line);) {
        size_t entries = 0, tables = 0;
        int at = 0;
        if (sscanf(line.c_str(), "%lf %zu %zu %n", kb, &entries, &tables, &at) == 3 && line.substr(static_cast<size_t>(at)) == name) return std::pair(entries, tables);
      }
      return std::pair(size_t{0}, size_t{0});
    };
    double spots = 0, few = 0, quest = 0;
    CHECK(row("memory.quest.spots", &spots) == std::pair(size_t{3000}, size_t{3001}));
    CHECK(row("memory.quest.few", &few) == std::pair(size_t{3}, size_t{1}));
    CHECK(row("memory.quest", &quest) == std::pair(size_t{2}, size_t{1}));   // Without what has a name of its own.
    bool named = false;
    for (size_t at = text.find(": facts"); at != std::string::npos; at = text.find(": facts", at + 1)) named = true;
    CHECK(named && text.find(": both") == std::string::npos);
    // 3,000 tables of 64 bytes, each with two nodes of 40, their names, and 4,096 nodes of the outer one.
    CHECK(spots > 500 && spots < 750 && few < 1 && quest < 1);
    auto number = [&](const char* key) { size_t i = text.find(key); return i == std::string::npos ? -1.0 : atof(text.c_str() + i + strlen(key)); };
    CHECK(number("found_kb=") > spots && number("found_kb=") <= number("lua_used_kb=") && number("functions_kb=") > 0);
    CHECK(lua->memory(1).find("memory.quest.spots") != std::string::npos && lua->memory(1).find("few") == std::string::npos);
    CHECK(lua->status().find("lua_held_kb=") != std::string::npos);
    // Reading changes nothing: the policy goes on, and a second reading says the same.
    CHECK(lua->memory(50) == text);
    // Read anew, the file has one list of its own by that name; the old one is waste, not a second.
    CHECK(lua->reload(&error));
    text = lua->memory(50);
    size_t lists = 0;
    for (size_t at = text.find(": facts"); at != std::string::npos; at = text.find(": facts", at + 1)) ++lists;
    CHECK(lists == 1);
  }
  unlink((dir + "/policy.lua").c_str()), rmdir(dir.c_str());
}

static void test_step_check() {
  using Is = StepCheck::Is;
  StepCheck h;
  CHECK(h.answer(5, 5, 1000) == Is::fine);   // Nobody asked.
  auto minute = [&, now = uint64_t{0}](Vec3 told, int x, int y) mutable { now += 60000; h.ask(told); return h.answer(x, y, now); };
  CHECK(minute({10.9f, -20.9f, 0}, 10, -20) == Is::fine);   // Whole yards, cut towards nought.
  // Carried (a flight, a fear): it differs, and its place moves.
  CHECK(minute({10, -20, 0}, 500, 0) == Is::fine && minute({40, -20, 0}, 900, 0) == Is::fine);
  // Standing a yard from where it has us is no step it did not take.
  h = {};
  CHECK(minute({901, 0, 0}, 900, 0) == Is::fine && minute({901, 0, 0}, 900, 0) == Is::fine && !h.since_ms());
  // Teleported between question and answer, and between two answers.
  h.moved();
  h.ask({950, 0, 0});
  h.moved();
  CHECK(h.answer(900, 0, 1) == Is::fine && minute({980, 0, 0}, 900, 0) == Is::fine && !h.since_ms());
  // Unheard: we told it two places, it holds one.
  CHECK(minute({990, 0, 0}, 900, 0) == Is::unheard && h.since_ms() && h.x() == 900);
  CHECK(minute({999, 0, 0}, 900, 0) == Is::still_unheard);
  // A new login puts us where it held us: that alone proves nothing. A step it took does.
  h.moved();
  CHECK(minute({900, 0, 0}, 900, 0) == Is::fine && h.since_ms());
  CHECK(minute({905, 0, 0}, 905, 0) == Is::heard_again && !h.since_ms());
}

static void test_transports() {
  {  // A passenger's offset and its place in the world convert both ways, at any facing.
    for (float facing : {0.0f, 0.7f, 1.5707964f, 3.1415927f, 4.4f, 6.2f}) {
      Vec3 ship{6594.6f, 769.8f, 0.0f}, offset{-12.5f, 4.25f, 6.0f};
      float o = 5.5f;
      Vec3 world = to_world(ship, facing, offset, &o);
      CHECK(std::fabs(distance(world, ship) - distance(offset, Vec3{})) < 0.01f && world.z == 6.0f);
      Vec3 back = to_offset(ship, facing, world, &o);
      CHECK(distance(back, offset) < 0.01f && std::fabs(o - 5.5f) < 0.001f);
    }
    float o = 0;
    Vec3 quarter = to_world({100, 200, 5}, 1.5707964f, {10, 0, 1}, &o);   // facing north, ten yards ahead
    CHECK(std::fabs(quarter.x - 100) < 0.001f && std::fabs(quarter.y - 210) < 0.001f && quarter.z == 6 &&
          std::fabs(o - 1.5707964f) < 0.001f);
  }
  const char* dir = getenv("WB_DBC_DIR");
  if (!dir || !*dir) {
    fprintf(stderr, "transports: skipped (set WB_DBC_DIR to the dbc directory)\n");
    return;
  }
  {  // The Mesa Elevator at the foot of Thunder Bluff: up 71.5 yards and down in half a minute, a rest at each end.
    Transports lifts;
    CHECK(!lifts.load_lifts("/nonexistent") && lifts.load_lifts(dir));
    const LiftPath* mesa = lifts.lift(47296);
    CHECK(mesa && mesa->period_ms == 30000 && mesa->stops.size() == 2 && !lifts.lift(1));
    if (mesa) {
      bool moving = true;
      CHECK(std::fabs(mesa->at(15000, &moving).z - 71.476f) < 0.01f && !moving);
      CHECK(mesa->at(0).z == 0 && mesa->at(30000).z == 0 && mesa->at(45000).z > 71);
      for (const TransportStop& s : mesa->stops) CHECK(s.pos.z < 0.1f || s.pos.z > 71.4f);
    }
  }
  Transports transports;
  CHECK(!transports.load_nodes("/nonexistent") && !transports.load_nodes(""));
  CHECK(transports.load_nodes(dir));
  const uint32_t kBoat = 176244, kZeppelin = 164871;   // Moonspray, The Thundercaller
  CHECK(!transports.add({kBoat, 293, 0, 1, false, "no speed"}) && !transports.add({kBoat, 293, 30, 0, false, "no acceleration"}) &&
        !transports.add({kBoat, 4000000, 30, 1, false, "no path"}) && transports.path(kBoat) == nullptr);
  CHECK(transports.add({kBoat, 293, 30, 1, false, "Ship, Night Elf (Moonspray)"}) &&
        transports.add({kZeppelin, 302, 30, 1, false, "Zeppelin (The Thundercaller)"}));
  const TransportPath* boat = transports.path(kBoat);
  const TransportPath* zeppelin = transports.path(kZeppelin);
  CHECK(boat && zeppelin && transports.path(1) == nullptr && transports.named("Thundercaller") == zeppelin);
  if (!boat || !zeppelin) return;
  uint32_t map = 0;
  transports.position_at(1, 0, &map);
  CHECK(map == 0xffffffffu);

  // Every wait is a minute, the transport is at its dock for all of it, and
  // it glides in: a millisecond before arriving it is all but there.
  auto docks = [&](const TransportPath* p) {
    for (const TransportStop& stop : p->stops) {
      CHECK(stop.depart_ms == stop.arrive_ms + 60000 && stop.depart_ms <= p->period_ms);
      for (uint32_t ms : {stop.arrive_ms, stop.arrive_ms + 30000, stop.depart_ms - 1, stop.arrive_ms + p->period_ms}) {
        uint32_t at_map = 0;
        float facing = 0;
        bool moving = true;
        Vec3 at = p->at(ms, &at_map, &facing, &moving);
        CHECK(!moving && at_map == stop.map && distance(at, stop.pos) < 0.01f && std::fabs(facing - stop.orientation) < 0.001f);
        CHECK(distance(transports.position_at(p->tmpl.entry, ms, &at_map), at) == 0 && at_map == stop.map);
      }
      bool moving = false;
      CHECK(distance(p->at(stop.arrive_ms - 1, nullptr, nullptr, &moving), stop.pos) < 0.5f && moving);
      CHECK(distance(p->at(stop.depart_ms + 1000, nullptr, nullptr, &moving), stop.pos) < 1.0f && moving);
    }
  };
  // Rut'theran Village to Auberdine: two docks on Kalimdor, at the path's own stop nodes.
  CHECK(boat->period_ms > 200000 && boat->period_ms < 400000 && !boat->changes_map && boat->maps == std::vector<uint32_t>{1});
  CHECK(boat->stops.size() == 2);
  if (boat->stops.size() == 2) {
    const TransportStop& rut = boat->stops[0];
    const TransportStop& aub = boat->stops[1];
    CHECK(rut.map == 1 && distance(rut.pos, Vec3{8534.3f, 1018.0f, 0.0f}) < 0.5f && distance(rut.pos, Vec3{8553, 1020, 0}) < 30);
    CHECK(aub.map == 1 && distance(aub.pos, Vec3{6594.6f, 769.8f, 0.0f}) < 0.5f && distance(aub.pos, Vec3{6420, 818, 0}) < 200);
    CHECK(rut.arrive_ms < rut.depart_ms && rut.depart_ms < aub.arrive_ms && aub.arrive_ms < aub.depart_ms);
    docks(boat);
  }
  // Orgrimmar to Undercity: a dock on each continent.
  CHECK(zeppelin->changes_map && zeppelin->maps == (std::vector<uint32_t>{0, 1}) && zeppelin->stops.size() == 2);
  if (zeppelin->stops.size() == 2) {
    CHECK(zeppelin->stops[0].map == 1 && distance(zeppelin->stops[0].pos, Vec3{1318.1f, -4658.0f, 71.9f}) < 0.5f);
    CHECK(zeppelin->stops[1].map == 0 && distance(zeppelin->stops[1].pos, Vec3{2062.4f, 293.0f, 115.0f}) < 0.5f);
    docks(zeppelin);
  }
  // It moves smoothly. The server jumps it only between maps and from the end
  // of the loop back to its start (600 yards of open sea, for this boat).
  for (const TransportPath* p : {boat, zeppelin}) {
    uint32_t last_map = 0, jumps = 0, map_changes = 0;
    Vec3 last = p->at(0, &last_map);
    float fastest = 0;
    for (uint32_t ms = 500; ms < p->period_ms; ms += 500) {
      uint32_t at_map = 0;
      float facing = -1;
      Vec3 at = p->at(ms, &at_map, &facing);
      CHECK(facing >= 0 && facing < 6.2832f && std::isfinite(at.x) && std::isfinite(at.y) && std::isfinite(at.z));
      if (at_map != last_map) ++map_changes;
      else if (distance(at, last) > 60) ++jumps;
      else fastest = std::max(fastest, distance(at, last));
      last = at, last_map = at_map;
    }
    CHECK(jumps == 0 && map_changes == (p->changes_map ? 1u : 0u));
    // 30 yards a second sampled twice a second, give or take: the server
    // spreads a piece's time evenly over its curve, which bunches up where
    // the path's nodes are unevenly spaced.
    CHECK(fastest > 14.0f && fastest < 30.0f);
  }
  CHECK(distance(boat->at(boat->period_ms - 1), boat->at(boat->period_ms)) > 500 &&
        distance(boat->at(boat->period_ms), boat->at(0)) == 0);
  // The index from tools/transports.py, when one has been built, agrees.
  if (const Transports* built = Transports::get()) {
    const TransportPath* named = built->named("Moonspray");
    CHECK(named && named->tmpl.entry == kBoat && named->period_ms == boat->period_ms && named->stops.size() == 2);
    const TransportPath* thunder = built->path(kZeppelin);
    CHECK(thunder && thunder->period_ms == zeppelin->period_ms && thunder->changes_map);
  } else {
    fprintf(stderr, "transport index: skipped (build it with tools/transports.py)\n");
  }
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
  Vec3 unmapped = spawn;
  CHECK(!map->ground(&unmapped, 10));  // Heights never map a tile themselves.
  map->load(spawn);
  CHECK(map->ground(&spawn, 10));
  {
    // The nearest mesh point: a spot six yards in the air above the spawn comes down onto it, and a
    // spot on the mesh stays where it is.
    Vec3 above = spawn; above.z += 6;
    CHECK(map->nearest(&above, 8) && std::fabs(above.z - spawn.z) < 1.0f && std::hypot(above.x - spawn.x, above.y - spawn.y) < 1.0f);
    Vec3 on = spawn;
    CHECK(map->nearest(&on, 8) && std::hypot(on.x - spawn.x, on.y - spawn.y) < 0.5f);
    Vec3 high = spawn; high.z += 60;
    CHECK(!map->nearest(&high, 8));
  }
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
    // Tiles taken out for idleness come back when asked for, and the same way is found again.
    size_t had = map->tiles_loaded();
    map->release_all();
    CHECK(map->tiles_loaded() == 0);
    Vec3 gone = spawn;
    CHECK(!map->ground(&gone, 20));
    NavMap::Path second;
    CHECK(map->find_path(spawn, goal, &second, &error));
    CHECK(map->tiles_loaded() == had);
    CHECK(second.points.size() == path.points.size() && std::fabs(second.length - path.length) < 0.01f);
    map->release_all();
    map->load(spawn);
    Vec3 back = spawn;
    CHECK(map->ground(&back, 20) && std::fabs(back.z - spawn.z) < 0.01f);
  } else {
    printf("nav: %s\n", error.c_str());
  }
  {  // Exact terrain beside the mesh: they agree to within the mesh's error out of doors.
    std::string maps = std::string(dir) + "/../maps";
    float exact = 0;
    bool have = terrain_height(maps, 0, spawn.x, spawn.y, &exact);
    if (have) {
      CHECK(std::fabs(exact - spawn.z) < 1.0f);
      float worst = 0;
      int both = 0;
      for (int i = 0; i < 40; ++i) {
        Vec3 p{spawn.x - static_cast<float>(i) * 2.0f, spawn.y + static_cast<float>(i % 7) * 3.0f, spawn.z};
        float t;
        if (map->ground(&p, 10) && terrain_height(maps, 0, p.x, p.y, &t) && std::fabs(t - p.z) < 3.0f) {
          ++both;
          worst = std::max(worst, std::fabs(t - p.z));
        }
      }
      CHECK(both > 10);
      printf("terrain: %.2f at the spawn against the mesh's %.2f; the mesh is up to %.2f yd off over %d points\n",
             exact, spawn.z, worst, both);
      CHECK(!terrain_height(maps, 0, 1e7f, 0, &exact) && !terrain_height(maps, 9999, 0, 0, &exact));
    } else {
      printf("terrain: skipped (no maps directory beside the mmaps)\n");
    }
  }
  {  // Avoided ground: the route goes round a circle laid on its own middle, same ends, no shorter.
    Vec3 far{-9040.0f, -45.0f, 88.0f};
    NavMap::Path straight, round;
    bool one = map->find_path(spawn, far, &straight, &error);
    CHECK(one && straight.points.size() > 2);
    if (one) {
      // The point half-way along the plain route.
      float want = straight.length / 2, run = 0;
      Vec3 mid = straight.points[0];
      for (size_t i = 1; i < straight.points.size(); ++i) {
        float leg = distance(straight.points[i - 1], straight.points[i]);
        if (run + leg >= want && leg > 0) {
          float t = (want - run) / leg;
          const Vec3& a = straight.points[i - 1];
          const Vec3& b = straight.points[i];
          mid = {a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t};
          break;
        }
        run += leg;
      }
      std::vector<NavMap::Avoid> avoid{{mid.x, mid.y, 12.0f}};
      bool two = map->find_path(spawn, far, &round, &error, 0, &avoid);
      CHECK(two);
      if (two) {
        auto nearest = [&](const NavMap::Path& p) {
          float best = 1e9f;
          for (size_t i = 1; i < p.points.size(); ++i)
            for (int k = 0; k <= 20; ++k) {
              float t = static_cast<float>(k) / 20;
              float x = p.points[i - 1].x + (p.points[i].x - p.points[i - 1].x) * t;
              float y = p.points[i - 1].y + (p.points[i].y - p.points[i - 1].y) * t;
              best = std::min(best, std::hypot(x - mid.x, y - mid.y));
            }
          return best;
        };
        CHECK(distance(round.points.back(), straight.points.back()) < 0.01f);
        CHECK(round.length >= straight.length - 0.01f);
        printf("nav: avoid 12 yd at the middle: %.1f -> %.1f yd, nearest pass %.1f -> %.1f yd\n", straight.length,
               round.length, nearest(straight), nearest(round));
        CHECK(nearest(round) > nearest(straight) + 3.0f);
      }
    }
  }
  {  // Lanes: same ends, corners moved by no more than the lane, and a route that still holds.
    Vec3 far{-9040.0f, -45.0f, 88.0f};
    NavMap::Path tight, wide;
    bool both = map->find_path(spawn, far, &tight, &error) && map->find_path(spawn, far, &wide, &error, 2.0f);
    CHECK(both);
    if (both) {
      CHECK(wide.points.size() >= tight.points.size() && tight.points.size() > 2);
      CHECK(distance(tight.points.front(), wide.points.front()) < 0.01f &&
            distance(tight.points.back(), wide.points.back()) < 0.01f);
      size_t shifted = 0;
      float most = 0;
      // Every point of the laned route stays within the lane of the tight route's line.
      for (const Vec3& w : wide.points) {
        float d = 1e9f;
        for (size_t i = 0; i + 1 < tight.points.size(); ++i) {
          Vec3 a = tight.points[i], b = tight.points[i + 1];
          float vx = b.x - a.x, vy = b.y - a.y, len2 = vx * vx + vy * vy;
          float t = len2 > 0 ? ((w.x - a.x) * vx + (w.y - a.y) * vy) / len2 : 0;
          t = t < 0 ? 0 : t > 1 ? 1 : t;
          float ex = a.x + vx * t - w.x, ey = a.y + vy * t - w.y;
          d = std::min(d, std::sqrt(ex * ex + ey * ey));
        }
        if (d > 0.3f) ++shifted;
        if (d > most) most = d;
      }
      CHECK(shifted > 0 && most < 3.5f && wide.length < tight.length * 1.25f);
      printf("nav: lane of 2 yd moved %zu of %zu waypoints, at most %.1f yd; %.0f yd against %.0f\n", shifted,
             wide.points.size(), most, wide.length, tight.length);
    }
  }
  // Two maps of one world: where the first has no whole way the second is asked, a goal neither reaches stays
  // unreached, and `second` false leaves the first map's answer. The first here is an empty world.
  {
    std::string both = "/tmp/wb-selftest-maps-" + std::to_string(getpid());
    mkdir(both.c_str(), 0700); mkdir((both + "/mmaps").c_str(), 0700);
    std::error_code ignored;
    std::filesystem::copy_file(std::string(dir) + "/000.mmap", both + "/mmaps/000.mmap", std::filesystem::copy_options::overwrite_existing, ignored);
    std::filesystem::remove(both + "/mmaps-second", ignored);
    std::filesystem::create_directory_symlink(std::filesystem::absolute(dir), both + "/mmaps-second", ignored);
    NavMap two(both + "/mmaps", 0);
    Vec3 a{-1545.0f, -1837.0f, 68.0f}, b{-1500.0f, -1750.0f, 68.0f};
    NavMap::Path way;
    CHECK(two.find_path(a, b, &way, &error) && !way.partial && way.second);
    CHECK(!two.find_path(a, b, &way, &error, 0, nullptr, false));
    CHECK(!two.find_path(a, {-1500.0f, -1750.0f, 900.0f}, &way, &error));
    // In Dun Morogh the second map climbs 56 degrees, which no player can: refused, and again from memory.
    NavMap steep(dir, 0);
    Vec3 low{-5642.0f, -87.9f, 439.8f}, high{-5675.2f, -74.4f, 446.8f};
    CHECK(steep.find_path(high, low, &way, &error) && !way.partial);
    for (int again = 0; again < 2; ++again) CHECK(!two.find_path(high, low, &way, &error));
    Vec3 on = a;
    CHECK(two.ground(&on) && std::fabs(on.z - 68.4f) < 1.0f);
    std::filesystem::remove_all(both, ignored);
  }
  {  // A spot in the sealed gap beside the ramp to General Rajaxx (24 Dec 2026): no route may lead in through the wall.
    NavMap ruins(dir, 509);
    if (ruins.ok()) {
      NavMap::Path in, over;
      CHECK(!ruins.find_path({-8844.5f, 1570.2f, 39.5f}, {-8844.5f, 1554.2f, 39.5f}, &in, &error) || in.partial);
      CHECK(!ruins.find_path({-8884.4f, 1566.8f, 28.4f}, {-8880.0f, 1549.2f, 24.9f}, &in, &error) || in.partial);
      CHECK(ruins.find_path({-8429.7f, 1512.1f, 31.9f}, {-8982.0f, 1554.0f, 22.5f}, &over, &error) && !over.partial);
      // Under the ramp's edge, on a strip that joins nothing: up onto the ramp and on.
      CHECK(ruins.find_path({-8725.3f, 1564.5f, 23.3f}, {-8765.2f, 1601.1f, 21.5f}, &over, &error) && !over.partial);
    }
  }
  {  // Six polygons in Blackwing Lair, 2.4 yards above the edge of a ramp, join nothing (27 Dec 2026): no route from the ramp may begin up there.
    NavMap lair(dir, 469);
    if (lair.ok()) {
      NavMap::Path way;
      CHECK(!lair.find_path({-7525.7f, -1007.4f, 423.7f}, {-7528.5f, -1000.5f, 427.1f}, &way, &error) ||
            (way.partial && !way.points.empty() && way.points.front().z < 426.0f));
      // Beside the ramp's own ground, under the ledge: the way on begins on the ramp.
      CHECK(lair.find_path({-7526.0f, -1003.0f, 424.8f}, {-7541.0f, -952.0f, 428.0f}, &way, &error) && !way.partial &&
            way.points.front().z < 426.0f);
    }
  }
  {  // A ruin's wall at Ukorz's door in Zul'Farrak is thinner than a step, with a scrap of ground behind it (30 Dec 2026):
     // no route may begin behind it. Needs vmaps/ beside the mmaps.
    NavMap farrak(dir, 209);
    const float here[3] = {1775.3f, 1068.0f, 46.4f}, behind[3] = {1776.2f, 1067.2f, 46.4f};
    bool known = false;
    if (farrak.ok() && !sight(std::string(dir) + "/..", 209, here, behind, &known) && known) {
      NavMap::Path way;
      CHECK(!farrak.find_path({1775.3f, 1068.0f, 45.6f}, {1776.5f, 1067.8f, 45.4f}, &way, &error) ||
            (way.partial && !way.points.empty() && way.points.front().x < 1775.7f));
    }
  }
  Vec3 nowhere{-8949.95f, -132.49f, 400.0f};
  CHECK(!map->ground(&nowhere, 4));

  // Off the loop. A route over tiles already mapped answers inside plan().
  Loop loop;
  int warm = 0;
  uint64_t ticket = Router::get().plan(loop, dir, 0, spawn, goal,
      [&](bool ok, NavMap::Path& p, const std::string&, uint64_t) { warm += ok && p.points.size() >= 2; });
  CHECK(ticket == 0 && warm == 1);
  // A cold one (Kalimdor, nothing mapped) comes back later, on the loop, and
  // the loop keeps turning while it is planned.
  Vec3 durotar{-618.5f, -4251.7f, 38.7f}, razor_hill{300.0f, -4700.0f, 16.0f};
  int cold = 0, turns = 0;
  uint64_t cold_us = 0;
  uint64_t before = Loop::clock_ms();
  ticket = Router::get().plan(loop, dir, 1, durotar, razor_hill,
      [&](bool ok, NavMap::Path& p, const std::string&, uint64_t us) {
        cold += ok && p.points.size() >= 2;
        cold_us = us;
        loop.stop();
      }, 0);
  uint64_t asked_ms = Loop::clock_ms() - before;
  CHECK(ticket != 0 && cold == 0 && asked_ms < 5);
  // A cancelled plan never answers.
  int dropped = 0;
  uint64_t gone = Router::get().plan(loop, dir, 1, razor_hill, durotar,
      [&](bool, NavMap::Path&, const std::string&, uint64_t) { ++dropped; }, 0);
  Router::get().cancel(gone);
  Loop::TimerId spin = loop.after(1, [&] { ++turns; }, 1);
  Loop::TimerId guard = loop.after(20000, [&] { loop.stop(); });
  loop.run();
  loop.cancel(spin);
  loop.cancel(guard);
  CHECK(cold == 1 && dropped == 0);
  CHECK(cold_us < 3000 || turns >= static_cast<int>(cold_us / 3000));
  printf("nav: cold route planned off the loop in %.1f ms; asking took %llu ms; the loop turned %d times meanwhile\n",
         static_cast<double>(cold_us) / 1000.0, static_cast<unsigned long long>(asked_ms), turns);
  // Posting from another thread.
  int posted = 0;
  std::thread([&] { loop.post([&] { ++posted; loop.stop(); }); }).detach();
  guard = loop.after(5000, [&] { loop.stop(); });
  loop.run();
  loop.cancel(guard);
  CHECK(posted == 1);
}

// WB_BENCH=1 build/wb_selftest: what one brain tick costs with a busy view.
// Writes a small recording whose every value is known, and reads it back. With `keep` the file
// stays there, for tools/record/check.py to hold the Python reader to the same values.
// The server's inside/outside rule over its own vmaps. Needs the realm's data: vmaps/ and
// maps/ beside the mmaps WB_NAV_DIR names, and WB_DBC_DIR.
static void test_outdoors() {
  using namespace brain;
  const char* nav = getenv("WB_NAV_DIR");
  const char* dbc = getenv("WB_DBC_DIR");
  struct stat st {};
  if (!nav || !*nav || !dbc || stat((std::string(nav) + "/../vmaps/000.vmtree").c_str(), &st) != 0) {
    printf("outdoors: skipped (set WB_NAV_DIR and WB_DBC_DIR; vmaps/ and maps/ sit beside the mmaps)\n");
    return;
  }
  std::string data = std::string(nav) + "/..";
  using Clock = std::chrono::steady_clock;
  auto micros = [](Clock::time_point since) {
    return static_cast<double>(std::chrono::duration_cast<std::chrono::nanoseconds>(Clock::now() - since).count()) / 1000.0;
  };
  auto resident_kb = [] {   // In all, and the part that is file pages shared with every other process.
    long pages = 0, shared = 0, ignore = 0;
    FILE* f = fopen("/proc/self/statm", "r");
    if (f && fscanf(f, "%ld %ld %ld", &ignore, &pages, &shared) != 3) pages = shared = 0;
    if (f) fclose(f);
    long kb = sysconf(_SC_PAGESIZE) / 1024;
    return std::pair<long, long>{pages * kb, shared * kb};
  };
  struct Spot {
    const char* what;
    uint32_t map;
    float x, y, z;
    bool outdoors;
  };
  const Spot spots[] = {
      {"Warsong Gulch midfield", 489, 1227, 1476, 307.5f, true},
      // The flag stands on a dais 0.6 yd above the room's floor: a yard above it is in the room.
      {"Alliance flag room", 489, 1540, 1481, 353, false},
      {"Horde flag room", 489, 916, 1434, 346, false},
      {"Blackrock Depths", 230, 592, 25, -72, false},
      {"Elwynn Forest", 0, -9449, 64, 56.1f, true},
      {"Stormwind trade district", 0, -8833, 628, 94, true},
      {"Stormwind auction house", 0, -8816, 660, 98.5f, false},
      {"Lion's Pride Inn, Goldshire", 0, -9462.66f, 16.19f, 57.2f, false},
      // Every room of Ironforge, the Undercity and Orgrimmar's Drag is marked outside in
      // WMOAreaTable.dbc: a mount works there, as it does in the game.
      {"Ironforge", 0, -4918, -940, 502, true},
      {"Undercity", 0, 1586, 240, -52, true},
      {"Orgrimmar", 1, 1629, -4373, 31.5f, true},
      {"Dalaran streets", 571, 5804, 624, 648, true},
  };
  uint32_t last_map = ~0u;
  for (const Spot& spot : spots) {
    auto before = resident_kb();
    auto start = Clock::now();
    bool known = false;
    OutdoorsInfo info;
    bool out = outdoors(data, dbc, spot.map, spot.x, spot.y, spot.z, &known, &info);
    double first = micros(start);
    auto after = resident_kb();
    start = Clock::now();
    for (int i = 0; i < 1000; ++i) outdoors(data, dbc, spot.map, spot.x, spot.y, spot.z, nullptr);
    double again = micros(start) / 1000.0;
    CHECK(known && out == spot.outdoors);
    printf("outdoors: %-28s %s%s\n          first %.0f us%s, then %.2f us; +%ld kB resident, %ld kB of it shared file pages\n", spot.what,
           outdoors_text(info).c_str(), known && out == spot.outdoors ? "" : "   <-- NOT AS EXPECTED", first,
           spot.map != last_map ? " (opens the map)" : "", again, after.first - before.first, after.second - before.second);
    last_map = spot.map;
  }
  bool known = true;
  // Under the floor of the flag room there is no room: the terrain's area decides, as on the server.
  CHECK(outdoors(data, dbc, 489, 1540, 1481, 345, &known) && known);
  // Building water (Blackfathom Deeps, 24 Dec 2026): the pool five drowned in is no part of the terrain grid.
  {
    float level = 0, floor = 0;
    struct { float x, y, z; } wet[] = {{-373.5f, 222.2f, -65.5f}, {-416.4f, 284.9f, -68.0f}, {-405.0f, 311.0f, -56.0f}, {-506.0f, 223.0f, -62.0f}};
    for (auto& w : wet) {
      bool in = building_liquid(data, 48, w.x, w.y, w.z + 0.5f, &level, &floor);
      printf("  bfd water at %.0f %.0f %.0f: %s level %.1f floor %.1f\n", w.x, w.y, w.z, in ? "yes" : "no", level, floor);
    }
    CHECK(building_liquid(data, 48, -416.4f, 284.9f, -67.5f, &level, &floor) && level > -68.0f);
    CHECK(!building_liquid(data, 48, -151.9f, 107.0f, -39.4f, &level, &floor));   // The dry entrance.
    uint64_t t0 = Loop::clock_ms();
    for (int i = 0; i < 20000; ++i) building_liquid(data, 48, -416.4f + float(i % 50), 284.9f, -67.5f, &level, &floor);
    printf("  20000 building water lookups: %llu ms\n", (unsigned long long)(Loop::clock_ms() - t0));
  }
  // High above a roof is still that building's room below; far above everything is open sky.
  CHECK(outdoors(data, dbc, 0, -9449, 64, 5000, &known) && known);
  // A map the realm has no data for at all, and data that is not there: not known, never a guess.
  CHECK(outdoors(data, dbc, 99999, 0, 0, 0, &known) && known);   // No tree, no terrain: nothing to be inside of.
  CHECK(outdoors("/nonexistent", dbc, 0, -9449, 64, 56, &known) && !known);
  CHECK(outdoors(data, "/nonexistent", 0, -9449, 64, 56, &known) && !known);
  CHECK(outdoors(data, dbc, 0, std::nanf(""), 64, 56, &known) && !known);

  // Through a policy: our own spot, a given one, and nil when the data is missing.
  std::string dir = "/tmp/wb-selftest-outdoors-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) assert(wb.outdoors() == false) assert(wb.outdoors(-9449, 64, 56.1) == true) "
             "assert(wb.outdoors(1, 2) == false) assert(wb.outdoors(0, 0, -7777) == nil) wb.cast(116, 'f130000123000001', 1) end");
  BookView book;
  book.outdoors = [&](const Vec3* at) {
    Vec3 p = at ? *at : Vec3{-8816, 660, 98.5f};   // We stand in the auction house.
    if (p.z == -7777) return -1;
    bool sure = false;
    bool out = outdoors(data, dbc, 0, p.x, p.y, p.z, &sure);
    return sure ? (out ? 1 : 0) : -1;
  };
  struct Sink : ActionSink {
    int said = 0;
    uint64_t act(const Action&, std::string*) override { return ++said, 1; }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  Observation o{};   // Zeroed: a policy reads its counts.
  if (lua) lua->decide(o, sink);
  CHECK(sink.said == 1);
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// wb.channeling answers the spell a unit channels and the seconds it has left;
// code taking only the first value goes on working.
static void test_channeling_word() {
  using namespace brain;
  std::string dir = "/tmp/wb-selftest-channel-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) local spell, left = wb.channeling() "
             "assert(spell == 740 and left == 3) "
             "local first = wb.channeling() assert(first == 740) "
             "assert(wb.channeling('f130000123000001') == nil) "
             "wb.cast(1, 'f130000123000001', 1) end");
  BookView book;
  book.channel = [](uint64_t guid, double* left) {
    if (guid) return 0u;  // Another unit: nothing heard of it channeling.
    if (left) *left = 3;
    return 740u;
  };
  struct Sink : ActionSink {
    int said = 0;
    uint64_t act(const Action&, std::string*) override { return ++said, 1; }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  Observation o{};   // Zeroed: a policy reads its counts.
  if (lua) lua->decide(o, sink);
  CHECK(sink.said == 1);
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

static void test_totems_word() {
  using namespace brain;
  std::string dir = "/tmp/wb-selftest-totems-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) local phase = totems_phase or 0 totems_phase = phase + 1 "
             "if phase == 0 then "
             "  local totems = wb.totems() "
             "  assert(#totems == 2) "
             "  assert(totems[1].slot == 0 and totems[1].spell == 283 and totems[1].left == 120) "
             "  assert(totems[1].placed == false and totems[1].x == nil) "
             "  assert(totems[2].slot == 1 and totems[2].placed == true) "
             "  assert(totems[2].x == 10 and totems[2].y == 20 and totems[2].z == 30) "
             "else "
             "  assert(#wb.totems() == 0) "
             "end "
             "wb.cast(1, 'f130000123000001', 1) end");
  int calls = 0;
  BookView book;
  book.totems = [&calls]() {
    ++calls;
    if (calls > 1) return std::vector<StandingTotem>{};
    return std::vector<StandingTotem>{
        {0, 0xF130000000000777ull, 283, 0, 120.0, false, 0, 0, 0},
        {1, 0xF130000000000888ull, 5675, 0, 60.0, true, 10, 20, 30},
    };
  };
  struct Sink : ActionSink {
    int said = 0;
    uint64_t act(const Action&, std::string*) override { return ++said, 1; }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  Observation o{};   // Zeroed: the policy asks the book, not obs.
  if (lua) lua->decide(o, sink);
  if (lua) lua->decide(o, sink);
  CHECK(sink.said == 2);
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// A policy sees everything held, also past the record's 64 places.
static void test_all_items() {
  using namespace brain;
  std::string dir = "/tmp/wb-selftest-items-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) wb.cast(#obs.items, 'f130000123000001', 1) if #obs.items > 0 then wb.cast(obs.items[#obs.items].entry, 'f130000123000001', 1) end end");
  int asked = 0;
  size_t holding = 93;
  BookView book;
  book.all_items = [&]() {
    ++asked;
    std::vector<ObsItem> all(holding);
    for (size_t i = 0; i < all.size(); ++i) all[i].guid = 1000 + i, all[i].entry = static_cast<uint32_t>(5000 + i);
    return all;
  };
  struct Sink : ActionSink {
    std::vector<uint32_t> said;
    uint64_t act(const Action& a, std::string*) override { return said.push_back(a.spell), said.size(); }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  auto o = std::make_unique<Observation>();
  auto fill = [&](size_t n) {
    for (size_t i = 0; i < static_cast<size_t>(kItemSlots); ++i)
      o->items[i].guid = i < n ? 1000 + i : 0, o->items[i].entry = static_cast<uint32_t>(5000 + i);
  };
  fill(64);
  if (lua) lua->decide(*o, sink);
  CHECK(asked == 1 && sink.said == (std::vector<uint32_t>{93, 5092}));
  sink.said.clear(), fill(63);   // Not full: the record is all there is, and nobody is asked.
  if (lua) lua->decide(*o, sink);
  CHECK(asked == 1 && sink.said == (std::vector<uint32_t>{63, 5062}));
  sink.said.clear(), fill(64), holding = 64;
  if (lua) lua->decide(*o, sink);
  CHECK(sink.said == (std::vector<uint32_t>{64, 5063}));
  // The list is the caller's own; the items in it are made anew only when something held has changed.
  write_file(dir + "/policy.lua", R"(
    function decide(obs)
      local a = wb.items()
      local first, n, last = a[1], #a, a[#a].count
      table.remove(a, 1)
      local b = wb.items()
      wb.cast(n, 'f130000123000001', 1)
      wb.cast(#b, 'f130000123000001', 1)
      wb.cast(b[1] == first and 1 or 2, 'f130000123000001', 1)
      wb.cast(last + 1, 'f130000123000001', 1)
    end
  )");
  uint16_t count = 1;
  book.all_items = [&]() {
    std::vector<ObsItem> all(holding);
    for (size_t i = 0; i < all.size(); ++i) all[i].guid = 1000 + i, all[i].entry = static_cast<uint32_t>(5000 + i), all[i].count = count;
    return all;
  };
  lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  for (count = 1; lua && count <= 2; ++count) {
    sink.said.clear(), lua->decide(*o, sink);
    CHECK(sink.said == (std::vector<uint32_t>{64, 64, 1, static_cast<uint32_t>(count + 1)}));
  }
  // obs.items is one and the same list, look after look, until something held changes: a count kept for it stays good.
  write_file(dir + "/policy.lua", R"(
    local seen
    function decide(obs)
      wb.cast(#obs.items, 'f130000123000001', 1)
      wb.cast(seen == obs.items and 1 or 2, 'f130000123000001', 1)
      wb.cast(obs.items[1].count, 'f130000123000001', 1)
      seen = obs.items
    end
  )");
  lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  for (int look = 0; lua && look < 4; ++look) {
    if (look == 2) count = 7, o->items[0].count = 7;
    sink.said.clear(), lua->decide(*o, sink);
    CHECK(sink.said.size() == 3 && sink.said[1] == (look % 2 ? 1u : 2u) && (look < 2 || sink.said[2] == 7));
  }
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// The height a body stands at: no up and down from one step to the next where the mesh and the
// terrain are a yard apart (three steps of Duntok's, 26 Dec 2026: 185.6, 186.9, 185.7).
static void test_standing_height() {
  const char* nav = getenv("WB_NAV_DIR");
  struct stat st;
  if (!nav || !*nav || stat((std::string(nav) + "/../vmaps/001.vmtree").c_str(), &st) != 0) return;
  std::string data = std::string(nav) + "/..";
  NavMap mesh(nav, 1);
  Vec3 steps[3] = {{1280.89f, 748.21f, 185.63f}, {1280.57f, 748.58f, 186.88f}, {1279.87f, 748.63f, 185.72f}};
  float at[3];
  for (int i = 0; i < 3; ++i) {
    mesh.load(steps[i]);
    CHECK(mesh.ground(&steps[i], 3.0f));
    at[i] = standing_height(data, 1, steps[i].x, steps[i].y, steps[i].z, 3.0f);
  }
  CHECK(std::fabs(at[1] - at[0]) < 0.6f && std::fabs(at[2] - at[1]) < 0.6f);
  // Where nothing is near, the mesh's word stands.
  CHECK(standing_height(data, 1, 1280.89f, 748.21f, 500.0f, 3.0f) == 500.0f);
  float none;
  CHECK(!surface(data, 1, 1280.89f, 748.21f, 500.0f, 3.0f, true, &none));
}

// The server's line of sight over its own vmaps, between the heights it uses. Needs the
// realm's data: vmaps/ beside the mmaps WB_NAV_DIR names, and WB_DBC_DIR.
static void test_sight() {
  using namespace brain;
  const char* nav = getenv("WB_NAV_DIR");
  const char* dbc = getenv("WB_DBC_DIR");
  struct stat st {};
  if (!nav || !*nav || !dbc || stat((std::string(nav) + "/../vmaps/000.vmtree").c_str(), &st) != 0) {
    printf("sight: skipped (set WB_NAV_DIR and WB_DBC_DIR; vmaps/ sits beside the mmaps)\n");
    return;
  }
  std::string data = std::string(nav) + "/..";
  using Clock = std::chrono::steady_clock;
  auto micros = [](Clock::time_point since) {
    return static_cast<double>(std::chrono::duration_cast<std::chrono::nanoseconds>(Clock::now() - since).count()) / 1000.0;
  };

  // Unit::GetCollisionHeight over the client's tables.
  bool sure = false;
  float human = collision_height(dbc, 49, 0, 1.0f, &sure);
  CHECK(sure && std::fabs(human - 2.031f) < 1e-4f);                                  // A human man.
  CHECK(std::fabs(collision_height(dbc, 50, 0, 1.0f, &sure) - 1.913f) < 1e-4f);      // A human woman.
  CHECK(std::fabs(collision_height(dbc, 59, 0, 1.0f, &sure) - 2.23155f) < 1e-4f);    // A tauren bull: 1.653 at display scale 1.35.
  CHECK(std::fabs(collision_height(dbc, 1563, 0, 1.0f, &sure) - 1.2144f) < 1e-4f);   // A gnome.
  CHECK(std::fabs(collision_height(dbc, 49, 0, 1.1f, &sure) - 2.031f * 1.1f) < 1e-4f);
  // Mounted: the mount's back plus half the rider (a human on the horse of display 2404).
  CHECK(std::fabs(collision_height(dbc, 49, 2404, 1.0f, &sure) - (1.86572f + 2.031f * 0.5f)) < 1e-4f);
  CHECK(std::fabs(collision_height(dbc, 4000000, 0, 1.0f, &sure) - 2.03128f) < 1e-5f && sure);   // No such display: the default.
  CHECK(std::fabs(collision_height("/nonexistent", 49, 0, 1.0f, &sure) - 2.03128f) < 1e-5f && !sure);

  // The ends of the line. Player to player: each one's feet raised by its own height.
  SightBody us{true, 0, 0, 10, 2.031f, 1.5f}, player{true, 30, 0, 12, 1.913f, 1.5f}, wolf{false, 30, 0, 10, 1.0f, 2.0f};
  float from[3], to[3];
  sight_line(us, player, from, to);
  CHECK(from[0] == 0 && from[2] == 12.031f && to[0] == 30 && to[2] == 13.913f);
  // To a creature: from the top of its head, its combat reach towards our raised end.
  sight_line(us, wolf, from, to);
  float along = std::sqrt(30.0f * 30.0f + 1.031f * 1.031f);
  CHECK(std::fabs(to[0] - (30 - 2.0f * 30 / along)) < 1e-4f && to[1] == 0 && std::fabs(to[2] - (11 + 2.0f * 1.031f / along)) < 1e-4f);
  // A creature nearer than its reach: no further than the distance from our raised end to its feet.
  SightBody close = wolf;
  close.x = 1, close.reach = 5;
  sight_line(us, close, from, to);
  CHECK(std::fabs(to[0] - (1 - std::sqrt(1 + 2.031f * 2.031f) / std::sqrt(1 + 1.031f * 1.031f))) < 1e-4f);
  // To a spot on the ground: both ends raised by our height.
  sight_line(us, 30, 5, 9, from, to);
  CHECK(from[2] == 12.031f && to[0] == 30 && to[1] == 5 && to[2] == 11.031f);

  struct Pair {
    const char* what;
    uint32_t map;
    Vec3 a, b;      // Where two human men stand: their feet.
    bool clear;
  };
  const Pair pairs[] = {
      {"WSG midfield, open ground", 489, {1227, 1476, 307.46f}, {1250, 1500, 308.98f}, true},
      {"WSG Horde flag room to midfield", 489, {916, 1434, 345.5f}, {1227, 1476, 307.46f}, false},
      {"WSG Horde flag room, within", 489, {916, 1434, 345.5f}, {925, 1434, 345.5f}, true},
      {"Stormwind auction house to street", 0, {-8816, 660, 95.42f}, {-8833, 628, 93.99f}, false},
      {"Stormwind auction house, within", 0, {-8816, 660, 95.42f}, {-8809, 667, 95.42f}, true},
      {"Stormwind trade district street", 0, {-8833, 628, 93.99f}, {-8847, 614, 93.99f}, true},
      // An instance: one building and no tiles.
      {"Blackrock Depths, down a passage", 230, {592, 25, -72.33f}, {562, 25, -72.33f}, true},
      {"Blackrock Depths, through rock", 230, {592, 25, -72.33f}, {577, -1, -72.33f}, false},
  };
  for (const Pair& pair : pairs) {
    SightBody a{true, pair.a.x, pair.a.y, pair.a.z, human, 1.5f}, b{true, pair.b.x, pair.b.y, pair.b.z, human, 1.5f};
    sight_line(a, b, from, to);
    auto start = Clock::now();
    bool known = false;
    SightInfo info;
    bool clear = sight(data, pair.map, from, to, &known, &info);
    double first = micros(start);
    start = Clock::now();
    for (int i = 0; i < 1000; ++i) sight(data, pair.map, from, to, nullptr);
    double again = micros(start) / 1000.0;
    // The server's answer is the same either way round only when no wall is one-sided: these are.
    bool back = sight(data, pair.map, to, from, nullptr);
    CHECK(known && clear == pair.clear && back == pair.clear);
    CHECK(pair.clear || (!info.model.empty() && info.at > 0 && info.at < distance(pair.a, pair.b) + 3));
    // The outdoors test has opened these maps already: `wb sight` shows a cold first query.
    printf("sight: %-34s %s%s\n       first %.0f us, then %.2f us\n", pair.what, sight_text(info).c_str(),
           known && clear == pair.clear && back == pair.clear ? "" : "   <-- NOT AS EXPECTED", first, again);
  }
  bool known = true;
  float here[3] = {-8816, 660, 97.45f}, street[3] = {-8833, 628, 96.02f}, nowhere[3] = {std::nanf(""), 0, 0};
  CHECK(sight(data, 0, here, here, &known) && known);            // No line at all: clear, as on the server.
  CHECK(sight(data, 99999, here, street, &known) && known);      // A map with no buildings.
  CHECK(sight("/nonexistent", 0, here, street, &known) && !known);
  CHECK(sight(data, 0, here, nowhere, &known) && !known);
  float far[3] = {-8816, 5000, 97.45f};
  CHECK(sight(data, 0, here, far, &known) && !known);            // Not a distance a spell is cast over.
  // A line over several tiles opens each of them: across Elwynn, high above the trees.
  float sky_a[3] = {-9449, 64, 400}, sky_b[3] = {-9449, 900, 400};
  CHECK(sight(data, 0, sky_a, sky_b, &known) && known);

  // Through a policy: a unit, a spot, and nil for what is not in view.
  std::string dir = "/tmp/wb-selftest-sight-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) assert(wb.sight('a1') == false) assert(wb.sight('a2') == true) assert(wb.sight('a3') == nil) "
             "assert(wb.sight(-8833, 628, 93.99) == false) assert(wb.sight(-8809, 667, 95.42) == true) "
             "assert(wb.sight(-8809, 667, 95.42, -8833, 628, 93.99) == false) "
             "assert(wb.sight(-8833, 628, 93.99, -8832, 627, 93.99) == true) "
             "assert(not pcall(wb.sight)) wb.cast(116, 'f130000123000001', 1) end");
  BookView book;
  book.sight_between = [&](const Vec3& p, const Vec3& q) {
    float a[3], b[3];
    bool sure = false;
    sight_line(SightBody{true, p.x, p.y, p.z, 2.0f, 1.5f}, SightBody{true, q.x, q.y, q.z, 2.0f, 1.5f}, a, b);
    bool clear = sight(data, 0, a, b, &sure);
    return sure ? (clear ? 1 : 0) : -1;
  };
  book.sight = [&](uint64_t guid, const Vec3* at) {
    SightBody me{true, -8816, 660, 95.42f, human, 1.5f};   // We stand in the auction house.
    float a[3], b[3];
    if (at) {
      sight_line(me, at->x, at->y, at->z, a, b);
    } else if (guid == 0xa1) {
      sight_line(me, SightBody{false, -8833, 628, 93.99f, 1.0f, 1.5f}, a, b);   // A creature in the street.
    } else if (guid == 0xa2) {
      sight_line(me, SightBody{false, -8809, 667, 95.42f, 1.0f, 1.5f}, a, b);   // One in the room.
    } else {
      return -1;
    }
    bool sure_of = false;
    bool clear = sight(data, 0, a, b, &sure_of);
    return sure_of ? (clear ? 1 : 0) : -1;
  };
  struct Sink : ActionSink {
    int said = 0;
    uint64_t act(const Action&, std::string*) override { return ++said, 1; }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  Observation o{};   // Zeroed: a policy reads its counts.
  if (lua) lua->decide(o, sink);
  CHECK(sink.said == 1);
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// wb.path starts where we stand, wb.path_from where the policy says; both answer alike.
static void test_path_from() {
  using namespace brain;
  std::string dir = "/tmp/wb-selftest-path-" + std::to_string(getpid());
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "function decide(obs) local a = wb.path(5, 6, 7) assert(a.points[1][1] == 1 and a.length == 10 and not a.partial) "
             "local b = wb.path_from(2, 3, 4, 5, 6, 7) assert(b.points[1][1] == 2 and b.points[2][3] == 7 and b.partial) "
             "local no, why = wb.path_from(9, 9, 9, 5, 6, 7) assert(no == nil and why == 'planning') "
             "assert(not pcall(wb.path_from, 1, 2, 3)) wb.cast(116, 'f130000123000001', 1) end");
  BookView book;
  book.path = [&](const Vec3* from, const Vec3& goal, std::vector<Vec3>* points, float* length, bool* partial, std::string* why) {
    if (from && from->x == 9) { *why = "planning"; return false; }
    *points = {from ? *from : Vec3{1, 1, 1}, goal};
    *length = 10, *partial = from != nullptr;
    return true;
  };
  struct Sink : ActionSink {
    int said = 0;
    uint64_t act(const Action&, std::string*) override { return ++said, 1; }
  } sink;
  BrainContext context{nullptr, dir, "Tester", 7};
  context.book = &book;
  std::string error;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  Observation o{};
  if (lua) lua->decide(o, sink);
  CHECK(sink.said == 1);
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

static void test_recorder(const char* keep = nullptr) {
  using namespace brain;
  const uint64_t me = 7, wolf = 0xF130000123000001ull, pet = 0xF140000123000009ull;
  std::string path = keep ? keep : strf("/tmp/wb-selftest-%d.wbrec", getpid()), error;
  if (!keep) unlink(path.c_str());
  World world;
  put_object(world, me, 4, {{field::UNIT_HEALTH, 60}, {field::UNIT_MAX_HEALTH, 60}, {field::UNIT_CHANNEL_SPELL, 740},
                            {field::UNIT_SUMMON, static_cast<uint32_t>(pet)}, {field::UNIT_SUMMON + 1, static_cast<uint32_t>(pet >> 32)}});
  put_object(world, pet, 3, {{field::UNIT_HEALTH, 30}, {field::UNIT_MAX_HEALTH, 30}, {field::UNIT_SUMMONED_BY, me}});
  Caster caster(world, [](uint32_t, ByteView) { return true; });
  caster.set_self(me);
  WorldListener nobody;
  std::string header = strf("contract=%u\nobservation_bytes=%zu\nsenses_version=%u\nsenses_bytes=%zu\naction_bytes=%zu\n"
                            "character=Test\nguid=7\nclass=1\nlevel=3\n",
                            kVersion, sizeof(Observation), kSensesVersion, sizeof(Senses), sizeof(Action));
  auto start = [&](TrainingRecorder::Limits limits) { return TrainingRecorder::open(path, limits, me, world, header, &nobody, 1000, &error); };
  std::unique_ptr<TrainingRecorder> rec = start({60000, 1 << 20});
  CHECK(rec != nullptr);
  if (!rec) return;
  CHECK(!start({60000, 1 << 20}) && !error.empty());   // Never over a file that is there.
  world.set_listener(rec.get());

  std::unordered_map<uint32_t, int32_t> states = {{2338, 1}, {1581, 3}};
  SenseBuilder::Inputs in{me, &world, &caster, nullptr, &states, wolf, 4};
  SenseBuilder builder;
  Senses felt;
  Observation o{};
  o.magic = kObservationMagic, o.version = kVersion, o.size = sizeof(o), o.guid = me;
  o.unit_count = 1, o.units[0].guid = wolf, o.units[0].distance = 12.5f;
  rec->policy("brain=lua:test.lua", 1000);
  SpellTarget target;
  target.unit = wolf;
  for (uint32_t i = 0; i < 3; ++i) {
    uint64_t now = 1250 + 250 * i;
    o.tick = i + 1, o.time_ms = now, o.health = 60 - i;
    states[2338] = static_cast<int32_t>(i);
    BgScores scores;
    scores.known = true, scores.at_ms = now, scores.ended = i == 2, scores.winner = 1;
    scores.players.resize(2);
    scores.players[0].guid = me, scores.players[0].damage = 100, scores.players[0].objectives = {1, 2};
    scores.players[1].guid = 8;
    rec->outcomes(caster, scores, now);
    builder.build(in, o, now, &felt);
    rec->tick(o, felt, now);
    if (i == 0) {
      Action cast{};
      cast.kind = kCast, cast.spell = 78, cast.guid = wolf, cast.tag = 5;
      rec->action(cast, caster.press(78, target, now, 5), rec::kInTick, "", now);
      Action move{};
      move.kind = kMoveTo, move.x = 1.5f;
      rec->action(move, 0, rec::kBetweenTicks, "no path", now);
      Writer refused;   // SMSG_CAST_FAILED: out of range.
      refused.u8(1).u32(78).u8(97);
      caster.handle(op::SMSG_CAST_FAILED, refused, now + 40);
      CombatEvent hit;
      hit.kind = CombatEvent::spell_damage, hit.at_ms = now, hit.source = pet, hit.target = wolf, hit.amount = 17;
      rec->on_combat(hit);
      hit.source = wolf, hit.target = 99;   // None of our business.
      rec->on_combat(hit);
      put_object(world, me, 4, {{field::UNIT_HEALTH, 0}, {field::UNIT_MAX_HEALTH, 60}});
      Writer dies;
      dies.u32(1).u8(0);
      packed(dies, pet);
      put_values(dies, {{field::UNIT_HEALTH, 0}});
      CHECK(world.apply_update(dies, false, now, &error));
    }
  }
  CHECK(rec->status(2000).find("ticks=3\nactions=2\n") != std::string::npos);
  rec->stop("test over", 2000);
  rec->stop("again", 2000);
  CHECK(rec->status(2000).find("ended=test over") != std::string::npos);
  rec->action(Action{}, 1, rec::kInTick, "", 2000);   // After the end: nothing, quietly.
  world.set_listener(nullptr);
  if (keep) return;

  // Read it back by the format's own description.
  auto slurp = [&] {
    Disk::get().settle();
    Bytes data(static_cast<size_t>(std::filesystem::file_size(path)));
    FILE* f = fopen(path.c_str(), "rb");
    CHECK(f && fread(data.data(), 1, data.size(), f) == data.size());
    if (f) fclose(f);
    return data;
  };
  Bytes file = slurp();
  Reader r(file);
  CHECK(memcmp(r.take(8).data(), rec::kFileMagic, 8) == 0);
  uint32_t length = r.u32();
  CHECK(length == header.size() && memcmp(r.take(length).data(), header.data(), length) == 0);
  CHECK(r.u32() == rec::kChunkMagic);
  uLongf size = r.u32();
  uint32_t packed_size = r.u32();
  Bytes chunk(size);
  CHECK(uncompress(chunk.data(), &size, r.take(packed_size).data(), packed_size) == Z_OK && r.done());
  std::map<uint16_t, int> seen;
  std::vector<uint32_t> frame((sizeof(Observation) + sizeof(Senses)) / 4, 0);
  Reader records(chunk);
  while (records.remaining() && records.ok()) {
    uint16_t type = records.u16();
    records.u16();
    uint32_t n = records.u32();
    uint64_t at_ms = records.u64();
    ByteView payload = records.take(n);
    ++seen[type];
    if (type == rec::kTick) {
      size_t at = (frame.size() + 7) / 8;
      for (size_t i = 0; i < frame.size(); ++i)
        if (payload[i / 8] >> (i % 8) & 1) memcpy(&frame[i], payload.data() + at, 4), at += 4;
      CHECK(at == n);
      Observation got;
      Senses senses;
      memcpy(&got, frame.data(), sizeof(got));
      memcpy(&senses, frame.data() + sizeof(got) / 4, sizeof(senses));
      auto i = static_cast<uint32_t>(seen[type] - 1);
      CHECK(got.tick == i + 1 && got.time_ms == at_ms && got.health == 60 - i && got.units[0].distance == 12.5f);
      CHECK(senses.combo_points == 4 && senses.combo_target == wolf && senses.state_count == 2 &&
            senses.states[0].id == 1581 && senses.states[1].id == 2338 && senses.states[1].value == static_cast<int32_t>(i));
    } else if (type == rec::kPress) {
      rec::PressRecord p;
      memcpy(&p, payload.data(), sizeof(p));
      CHECK(p.spell == 78 && p.tag == 5 && p.stage == static_cast<uint8_t>(Press::Stage::failed) && p.fail_reason == 97);
    } else if (type == rec::kCombat) {
      rec::CombatRecord c;
      memcpy(&c, payload.data(), sizeof(c));
      CHECK(c.amount == 17 && c.who == 2);
    }
  }
  CHECK(records.ok() && seen[rec::kTick] == 3 && seen[rec::kAction] == 2 && seen[rec::kPress] == 1);
  // Our own score row once (it does not change) and everybody's at the end; the pet's death.
  CHECK(seen[rec::kCombat] == 1 && seen[rec::kDeath] == 1 && seen[rec::kScore] == 2 && seen[rec::kPolicy] == 1 &&
        seen[rec::kEnd] == 1);
  unlink(path.c_str());

  // Its limits end it: time, then size.
  rec = start({1000, 1 << 20});
  CHECK(rec && rec->check(1999) && !rec->check(2000) && rec->status(9000).find("ended=time limit") != std::string::npos);
  unlink(path.c_str());
  rec = start({60000, 1 << 20});
  uint32_t noise = 1;
  int ticks = 0;
  for (; rec && ticks < 2000 && rec->check(1500); ++ticks) {
    for (ObsItem& item : o.items) item.entry = noise = noise * 1664525u + 1013904223u, item.guid = uint64_t{noise} << 20;
    rec->tick(o, felt, 1500);
  }
  CHECK(rec && rec->status(1500).find("ended=size limit") != std::string::npos && ticks < 2000);
  CHECK(std::filesystem::file_size(path) <= 1 << 20);
  unlink(path.c_str());
}

// Advice to a Lua policy: asked of one service, read with wb.advice, and taken from nobody else.
static void test_advice() {
  using namespace brain;
  Loop loop;
  std::string dir = strf("/tmp/wb-selftest-advice-%d", getpid()), error;
  Bus character(loop), service(loop);
  size_t asked = 0;
  auto nothing = [](const bus::Message&, const sockaddr_un&, socklen_t) {};
  CHECK(character.open(dir, "body", nothing, &error));
  CHECK(service.open(dir, "service", [&](const bus::Message& m, const sockaddr_un&, socklen_t) {
    Observation o;
    memcpy(&o, m.body.data(), sizeof(o));
    asked += m.kind == bus::kObservation && m.body.size() == sizeof(Observation) + sizeof(Senses) && o.tick == 10;
    loop.stop();
  }, &error));
  Advisor advisor(character, service.path());
  Advice got{}, a{kAdviceMagic, kAdviceVersion, 0, 116, 0.75f, 0xF130000123000001ull, 10};
  uint64_t age = 0;
  auto hear = [&](const Advice& advice, const std::string& from) {
    bus::Message m;
    m.kind = bus::kAdvice, m.from = from, m.body = {reinterpret_cast<const uint8_t*>(&advice), sizeof(advice)};
    advisor.take(m);
  };
  Observation o{};
  Senses s{};
  hear(a, service.path());                       // About a tick it was never shown.
  CHECK(!advisor.newest(&got, &age));
  o.tick = 10;
  advisor.send(o, s);
  loop.after(1000, [&] { loop.stop(); });
  loop.run();
  CHECK(asked == 1);
  hear(a, dir + "/stranger.sock");
  CHECK(!advisor.newest(&got, &age));
  hear(a, service.path());
  o.tick = 12;
  advisor.send(o, s);
  CHECK(advisor.newest(&got, &age) && got.spell == 116 && age == 2);
  a.tick = 9;                                    // Overtaken on the way: the newer one stays.
  hear(a, service.path());
  CHECK(advisor.newest(&got, &age) && got.tick == 10 && !advisor.waits(&age));

  // Through a policy.
  BookView book;
  book.advice = [&](Advice* out, uint64_t* ticks) { return advisor.newest(out, ticks); };
  book.advised = [&](std::string_view what) { return advisor.note(what); };
  book.advice_waits = [&](uint64_t* ticks) { return advisor.waits(ticks); };
  write_file(dir + "/policy.lua",
             "function decide(obs) if wb.advice_waits() == 2 then wb.advised('waited') return end "
             "local a = wb.advice() if a and a.target == 'f130000123000001' and a.confidence == 0.75 and "
             "a.age_ticks == 2 then wb.cast(a.spell, a.target, 1) wb.advised('pressed') end end");
  struct Sink : ActionSink {
    std::vector<Action> got;
    uint64_t act(const Action& action, std::string*) override { return got.push_back(action), 1; }
  } sink;
  BrainContext context{&character, dir, "Tester", 7};
  context.book = &book;
  std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
  CHECK(lua != nullptr);
  if (lua) lua->decide(o, sink);
  CHECK(sink.got.size() == 1 && sink.got[0].spell == 116 && sink.got[0].guid == a.target && sink.got[0].tag == 1);
  CHECK(advisor.status().find("advice_received=1\nadvice_rejected=3\nadvice_pressed=1\n") != std::string::npos);
  a.tick = 12, a.spell = 0, a.confidence = 0;    // Press nothing: nothing to say.
  hear(a, service.path());
  CHECK(!advisor.newest(&got, &age) && !advisor.note("nonsense"));
  CHECK(!advisor.waits(&age));                   // Spell 0 and confidence 0: nothing to say, as ever.
  if (lua) lua->decide(o, sink);
  CHECK(sink.got.size() == 1);
  a.confidence = 0.9f;                           // Spell 0 and sure of it: wait now.
  hear(a, service.path());
  o.tick = 14;
  advisor.send(o, s);
  CHECK(!advisor.newest(&got, &age) && advisor.waits(&age) && age == 2);
  if (lua) lua->decide(o, sink);
  CHECK(sink.got.size() == 1 && advisor.status().find("advice_waited=1\n") != std::string::npos);
  a.tick = 14, a.spell = 116;                    // A spell again: no wait.
  hear(a, service.path());
  CHECK(advisor.newest(&got, &age) && !advisor.waits(&age));
  unlink((dir + "/policy.lua").c_str());
  character.close(), service.close();
  rmdir(dir.c_str());

  // The hook in class.lua that acts on it.
  std::string brains = std::string(WB_SOURCE_DIR) + "/examples/brains/";
  lua_State* L = luaL_newstate();
  const luaL_Reg libraries[] = {{"", luaopen_base}, {LUA_MATHLIBNAME, luaopen_math}, {LUA_STRLIBNAME, luaopen_string}};
  for (const luaL_Reg& lib : libraries) lua_pushcfunction(L, lib.func), lua_pushstring(L, lib.name), lua_call(L, 1, 0);
  lua_pushstring(L, brains.c_str());
  lua_setglobal(L, "BRAINS");
  bool ok = luaL_dostring(L, "local seen = {} function include(n) if seen[n] == nil then "
                             "seen[n] = assert(loadfile(BRAINS .. n .. '.lua'))() or false end return seen[n] end") == 0 &&
            luaL_dofile(L, (std::string(WB_SOURCE_DIR) + "/tests/advice.lua").c_str()) == 0;
  if (!ok) printf("%s\n", lua_tostring(L, -1));
  CHECK(ok);
  lua_close(L);
}

// What a client can press: one button a spell name, with its cost, and how long since each was used.
static void test_senses(const SpellData& spells) {
  using namespace brain;
  World world;
  Caster caster(world, [](uint32_t, ByteView) { return true; });
  Writer book;   // Holy Light ranks 1 and 2, and Seal of Righteousness.
  book.u8(0).u16(3).u32(635).u16(0).u32(639).u16(0).u32(21084).u16(0).u16(0);
  caster.handle(op::SMSG_INITIAL_SPELLS, book, 1000);
  caster.press(639, {}, 2000);
  Observation o{};
  o.base_mana = 100;
  static Senses s;
  SenseBuilder builder;
  builder.build({7, &world, &caster, &spells}, o, 5000, &s);
  CHECK(s.spell_count == 2 && s.spells[0].spell == 639 && s.spells[1].spell == 21084 && s.spells[2].spell == 0);
  CHECK(s.spells[0].cast_ms == 2500 && s.spells[0].cost > 0 && s.spells[0].since_press_s == 3.0f &&
        s.spells[0].since_launch_s == -1.0f && s.spells[1].since_press_s == -1.0f);
}

static void bench_brain() {
  using namespace brain;
  const uint64_t me = 7;
  World world;
  std::map<uint16_t, uint32_t> mine = {{field::UNIT_HEALTH, 60}, {field::UNIT_MAX_HEALTH, 60}, {field::PLAYER_QUEST_LOG, 33}};
  for (int i = 0; i < 16; ++i) {
    uint64_t item = 0x4000000000001000ull + static_cast<uint64_t>(i);
    mine[static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * (23 + i))] = static_cast<uint32_t>(item);
    mine[static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * (23 + i) + 1)] = static_cast<uint32_t>(item >> 32);
    put_object(world, item, 1, {{3, 4865}, {field::ITEM_STACK_COUNT, 2}});
  }
  put_object(world, me, 4, mine);
  for (int i = 0; i < 120; ++i) {
    Writer w;
    w.u32(1).u8(2);
    uint64_t guid = 0xF130000123000000ull + static_cast<uint64_t>(i + 1);
    packed(w, guid);
    w.u8(3).u16(0x40).f32(static_cast<float>(i % 12) * 4).f32(static_cast<float>(i / 12) * 4).f32(0).f32(0);
    put_values(w, {{0, static_cast<uint32_t>(guid)}, {1, static_cast<uint32_t>(guid >> 32)}, {3, 299},
                   {field::UNIT_HEALTH, 42}, {field::UNIT_MAX_HEALTH, 42}, {field::UNIT_LEVEL, 2}});
    std::string error;
    world.apply_update(w, false, 1000, &error);
  }
  Loop loop;
  Caster caster(world, [](uint32_t, ByteView) { return true; });
  caster.set_self(me);
  Mover mover(loop, Mover::Hooks{[](uint32_t, ByteView) { return true; }, [] { return 1u; }, nullptr, nullptr, nullptr});
  mover.place(me, {0, 0, 0}, 0);
  Party party;
  uint64_t self = me;
  Errands errands(world, &self, [](uint32_t, ByteView) { return true; });
  Looter looter([](uint32_t, ByteView) { return true; });
  static Observation o;
  auto now = [] { return std::chrono::steady_clock::now(); };
  auto micros = [](auto from, auto to) {
    return static_cast<double>(std::chrono::duration_cast<std::chrono::nanoseconds>(to - from).count()) / 1000.0;
  };
  const int rounds = 2000;
  auto begin = now();
  for (int i = 0; i < rounds; ++i)
    build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {78}, static_cast<uint64_t>(i + 1),
                      2000, &o, &looter, nullptr, &errands);
  fprintf(stderr, "bench: build_observation %.1f us (%u units in view)\n", micros(begin, now()) / rounds, o.unit_count);

  // What recording adds to a tick, with everybody in view a few steps further on each time.
  std::string file = strf("/tmp/wb-selftest-bench-%d.wbrec", getpid()), why;
  WorldListener nobody;
  if (auto rec = TrainingRecorder::open(file, {3600000, 256 << 20}, me, world, "", &nobody, 1000, &why)) {
    SenseBuilder::Inputs in{me, &world, &caster, nullptr, &errands.world_states(), 0, 0};
    SenseBuilder builder;
    Senses felt;
    for (int i = 0; i < rounds; ++i) {
      o.tick = static_cast<uint64_t>(i), o.time_ms = 2000 + static_cast<uint64_t>(i) * 250;
      for (ObsUnit& u : o.units) u.x += 0.37f, u.distance += 0.21f, u.bearing += 0.01f, u.health -= 1;
      builder.build(in, o, o.time_ms, &felt);
      rec->tick(o, felt, o.time_ms);
    }
    rec->stop("bench over", 2000);
    fprintf(stderr, "bench: recording, %d ticks\n%s", rounds, rec->status(2000).c_str());
  }
  unlink(file.c_str());

  std::string dir = strf("/tmp/wb-selftest-bench-%d", getpid());
  mkdir(dir.c_str(), 0700);
  struct Sink : ActionSink {
    uint64_t act(const Action&, std::string*) override { return 1; }
  } sink;
  Bus bus(loop);
  std::string error;
  BrainContext context{&bus, dir, "Bench", me, nullptr, &errands};
  const char* policies[][2] = {
      {"reads nothing", "function decide(obs) end"},
      {"reads units", "function decide(obs) local n = 0 for _, u in ipairs(obs.units) do if not u.dead then n = n + u.distance end end end"},
      {"reads everything", "function decide(obs) local n = 0 for _, u in ipairs(obs.units) do n = n + #u.auras end "
                           "for _, i in ipairs(obs.items) do n = n + i.count end n = n + #obs.quests + #obs.errands + #obs.party + #obs.bar + #obs.presses + #obs.auras end"}};
  for (auto& policy : policies) {
    write_file(dir + "/policy.lua", policy[1]);
    std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
    if (!lua) continue;
    begin = now();
    for (int i = 0; i < rounds; ++i) lua->decide(o, sink);
    fprintf(stderr, "bench: lua tick, policy %s: %.1f us\n", policy[0], micros(begin, now()) / rounds);
    // The same tick as a character really runs it: after a sleep, with the
    // caches full of other programs' data.
    static std::vector<uint8_t> other(48u << 20);
    double cold = 0, cold_build = 0;
    for (int i = 0; i < 40; ++i) {
      for (size_t at = 0; at < other.size(); at += 64) other[at] = static_cast<uint8_t>(other[at] + 1);
      auto t0 = now();
      build_observation(SelfView{me, 0, 1, 1, 1, false, 0}, world, caster, mover, party, {78},
                        static_cast<uint64_t>(i + 1), 2000, &o, &looter, nullptr, &errands);
      auto t1 = now();
      lua->decide(o, sink);
      cold_build += micros(t0, t1);
      cold += micros(t0, now());
    }
    fprintf(stderr, "bench:   with cold caches: %.0f us a tick, of which build_observation %.0f us\n", cold / 40, cold_build / 40);
    if (lua->status().find("lua_errors=0") == std::string::npos) fprintf(stderr, "%s\n", lua->status().c_str());
  }
  unlink((dir + "/policy.lua").c_str());
  rmdir(dir.c_str());
}

// What the collector's settings cost and save (WB_BENCH=collector): a policy that holds as much as a newcomer of forty
// hours (25 MB, in tables as small as the rules' own) and throws away 120 KB a tick, as they do (0.5 MB a second).
static void bench_collector() {
  using namespace brain;
  static Observation o;
  struct Sink : ActionSink {
    uint64_t act(const Action&, std::string*) override { return 1; }
  } sink;
  std::string dir = strf("/tmp/wb-selftest-collector-%d", getpid()), error;
  mkdir(dir.c_str(), 0700);
  write_file(dir + "/policy.lua",
             "held = {} for i = 1, 110000 do held[i] = {id = i, x = i * 0.5, name = 'n' .. i % 5000} end\n"
             "local at = 0\n"
             "function decide(obs) for i = 1, 500 do at = at % 110000 + 1 local t = {id = at, x = i, name = 'n' .. i} if i % 50 == 0 then held[at] = t end end end");
  Loop loop;
  Bus bus(loop);
  for (int pause : {200, 175, 150, 125, 110}) {
    for (int step : {200, 400, 800}) {
      setenv("WB_LUA_GC_PAUSE", std::to_string(pause).c_str(), 1), setenv("WB_LUA_GC_STEPMUL", std::to_string(step).c_str(), 1);
      BrainContext context{&bus, dir, "Bench", 7, nullptr, nullptr};
      std::unique_ptr<Brain> lua = make_brain("lua:" + dir + "/policy.lua", context, &error);
      if (!lua) { fprintf(stderr, "%s\n", error.c_str()); continue; }
      auto number = [&](const char* key) {
        std::string s = lua->status();
        size_t i = s.find(key);
        return i == std::string::npos ? 0.0 : atof(s.c_str() + i + strlen(key)) / 1024;
      };
      for (int i = 0; i < 1000; ++i) lua->decide(o, sink);   // Past the building of the table.
      double top = 0, held = 0, mean = 0, worst = 0, all = 0;
      const int ticks = 4000;
      for (int i = 0; i < ticks; ++i) {
        auto from = std::chrono::steady_clock::now();
        lua->decide(o, sink);
        double us = static_cast<double>(std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now() - from).count()) / 1000;
        all += us, worst = std::max(worst, us);
        double now_kb = number("lua_memory_kb=");
        mean += now_kb, top = std::max(top, now_kb), held = std::max(held, number("lua_held_kb="));
      }
      fprintf(stderr, "collector: pause %d step %d: Lua %.1f MB in the mean, %.1f at most, pool %.1f at most; a tick %.0f us, the longest %.0f\n",
              pause, step, mean / ticks, top, held, all / ticks, worst);
    }
  }
  unsetenv("WB_LUA_GC_PAUSE"), unsetenv("WB_LUA_GC_STEPMUL");
  unlink((dir + "/policy.lua").c_str()), rmdir(dir.c_str());
}

static void test_example_policies_compile();
// A policy handed over before the first login has the client's spell data all the same (31 Dec 2026).
static void test_brain_before_login() {
  std::string dir = strf("/tmp/wb-selftest-early-%d", getpid());
  std::filesystem::create_directories(dir);
  {
    // One spell, by the layout of data/spells.cpp: the id first, the name in field 136.
    const uint32_t fields = 234;
    const std::string names("\0Fishing\0", 9);
    std::vector<uint32_t> row(fields, 0);
    row[0] = 7620, row[136] = 1;
    const uint32_t head[4] = {1, fields, fields * 4, static_cast<uint32_t>(names.size())};
    std::ofstream f(dir + "/Spell.dbc", std::ios::binary);
    f << "WDBC";
    f.write(reinterpret_cast<const char*>(head), sizeof head);
    f.write(reinterpret_cast<const char*>(row.data()), fields * 4);
    f << names;
    std::ofstream(dir + "/early.lua") << "local s = wb.spell(7620) error('it reads ' .. (s and s.name or 'nothing'))";
  }
  const char* before = getenv("WB_DBC_DIR");
  const std::string kept = before ? before : "";
  {
    Loop loop;
    Config config;
    config.character = "Early", config.runtime_dir = dir, config.dbc_dir = dir;
    Character early(loop, config);
    std::string error;
    // What the policy finds goes to the log, which is read here.
    Disk::get().settle();                       // the log may be written by the disk's thread
    const int real = dup(STDERR_FILENO), log = open((dir + "/log").c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    dup2(log, STDERR_FILENO);
    const bool taken = early.set_brain("lua:" + dir + "/early.lua", &error);
    Disk::get().settle();
    fflush(stderr);
    dup2(real, STDERR_FILENO);
    close(real), close(log);
    CHECK(taken);
    std::ifstream f(dir + "/log");
    const std::string text((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
    CHECK(text.find("it reads Fishing") != std::string::npos);
  }
  if (before) setenv("WB_DBC_DIR", kept.c_str(), 1);
  else unsetenv("WB_DBC_DIR");
  std::filesystem::remove_all(dir);
}

int main() {
  // As after a restart of the machine: the clock written down began 50,000 seconds before this one.
  std::string clock_file = "/tmp/wb_selftest_clock_" + std::to_string(getpid());
  {
    timespec wall{}, up{};
    clock_gettime(CLOCK_REALTIME, &wall), clock_gettime(CLOCK_MONOTONIC, &up);
    if (FILE* f = fopen(clock_file.c_str(), "w")) fprintf(f, "%ld.0\n", static_cast<long>(wall.tv_sec - up.tv_sec) - 50000), fclose(f);
    setenv("WB_CLOCK_FILE", clock_file.c_str(), 1);
  }

  if (const char* which = getenv("WB_BENCH")) return strcmp(which, "collector") ? bench_brain() : bench_collector(), 0;
  if (const char* sample = getenv("WB_RECORD_SAMPLE")) return test_recorder(sample), failures ? 1 : 0;
  test_ride_along();
  test_throw_stops_at_a_wall();
  test_primitives();
  test_srp6_roundtrip();
  test_brain_before_login();
  test_realm_list();
  test_warden_handshake();
  test_bus();
  test_world();
  test_loop_and_resolver();
  test_repeating_timers_stay_apart();
  test_carry_while_walking();
  test_mover();
  test_deck_walk();
  test_step_check();
  test_lua_pool();
  test_lua_memory();
  test_relay();
  test_way();
  test_caster();
  test_trade_cast();
  test_auras_and_combat();
  test_brain();
  test_lua_brain();
  test_disk();
  test_policy_revision();
  test_party();
  test_names_and_loot();
  test_items_and_quests();
  test_battlefield();
  test_post();
  test_bank();
  test_lit_up_logic();
  test_spell_data();
  test_lit_up_word();
  test_taxi();
  test_transports();
  test_joining_a_flight();
  test_flight_curve();
  test_spectator();
  test_path_from();
  test_recorder();
  test_advice();
  test_nav();
  test_outdoors();
  test_channeling_word();
  test_totems_word();
  test_all_items();
  test_sight();
  test_standing_height();
  test_example_policies_compile();
  printf(failures ? "%d check(s) failed\n" : "all checks passed\n", failures);
  unlink(clock_file.c_str());
  return failures ? 1 : 0;
}

#include <openssl/bn.h>
#include <unistd.h>

// Every example policy and class file must at least compile: a reload of a
// file that does not is refused, and a class file is only loaded in a fight.
static void test_example_policies_compile() {
  namespace fs = std::filesystem;
  int files = 0;
  for (const auto& entry : fs::recursive_directory_iterator(WB_SOURCE_DIR "/examples/brains")) {
    if (entry.path().extension() != ".lua") continue;
    lua_State* L = luaL_newstate();
    int rc = luaL_loadfile(L, entry.path().c_str());
    if (rc != 0) printf("  %s\n", lua_tostring(L, -1));
    CHECK(rc == 0);
    lua_close(L);
    ++files;
  }
  CHECK(files >= 15);
  printf("example policies: %d Lua files compile\n", files);
}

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
