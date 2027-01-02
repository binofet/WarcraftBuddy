#include "game/character.h"
#include "brain/emotes.h"

#include <sys/time.h>
#include "data/spawns.h"
#include "data/taxi.h"
#include "data/transports.h"

#include <strings.h>
#include <fcntl.h>
#include <unistd.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>

#include "base/log.h"
#include "nav/nav.h"
#include "nav/terrain.h"
#include "nav/vmap.h"
#include "net/opcodes.h"

namespace wb {
namespace {

constexpr uint32_t kBuild = 12340;
constexpr uint64_t kPetGuid = 0xf14;  // The top 12 bits of a pet's guid.
constexpr uint8_t kAuthOk = 0x0c, kAuthWaitQueue = 0x1b, kCharCreateSuccess = 0x2f;
constexpr uint64_t kPingIntervalMs = 30000;
constexpr uint64_t kPongTimeoutMs = 90000;
constexpr uint64_t kLoginTimeoutMs = 60000;
constexpr uint64_t kLogoutTimeoutMs = 22000;  // The server's own logout timer is 20 s.

constexpr uint32_t kChatSay = 1, kChatParty = 2, kChatRaid = 3, kChatYell = 6, kChatWhisper = 7, kChatBattleground = 44;

const char* chat_kind(uint8_t type) {
  switch (type) {
    case 1: return "say";
    case 2: case 51: return "party";
    case 3: case 39: case 40: return "raid";
    case 4: return "guild";
    case 6: return "yell";
    case 7: return "whisper";
    case 11: return "emote";   // A text emote: the line is its token and, when aimed, at whom.
    case 44: case 45: return "battleground";
    default: return nullptr;
  }
}
constexpr uint32_t kLangOrcish = 1, kLangCommon = 7, kLangAddon = 0xffffffff;
constexpr std::string_view kAddonPrefix = "WB";

size_t rss_kb() {
  FILE* f = fopen("/proc/self/statm", "r");
  if (!f) return 0;
  unsigned long size = 0, resident = 0;
  int n = fscanf(f, "%lu %lu", &size, &resident);
  fclose(f);
  return n == 2 ? resident * 4 : 0;
}

// Other units' movement arrives as the same opcodes a client sends.
bool is_relayed_move(uint16_t opcode) {
  switch (opcode) {
    case op::MSG_MOVE_START_FORWARD: case op::MSG_MOVE_START_BACKWARD: case op::MSG_MOVE_STOP:
    case op::MSG_MOVE_START_STRAFE_LEFT: case op::MSG_MOVE_START_STRAFE_RIGHT:
    case op::MSG_MOVE_STOP_STRAFE: case op::MSG_MOVE_JUMP: case op::MSG_MOVE_START_TURN_LEFT:
    case op::MSG_MOVE_START_TURN_RIGHT: case op::MSG_MOVE_STOP_TURN:
    case op::MSG_MOVE_START_PITCH_UP: case op::MSG_MOVE_START_PITCH_DOWN:
    case op::MSG_MOVE_STOP_PITCH: case op::MSG_MOVE_SET_RUN_MODE: case op::MSG_MOVE_SET_WALK_MODE:
    case op::MSG_MOVE_FALL_LAND: case op::MSG_MOVE_START_SWIM: case op::MSG_MOVE_STOP_SWIM:
    case op::MSG_MOVE_SET_FACING: case op::MSG_MOVE_SET_PITCH: case op::MSG_MOVE_HEARTBEAT:
    case op::MSG_MOVE_START_ASCEND: case op::MSG_MOVE_START_DESCEND: case op::MSG_MOVE_STOP_ASCEND:
    // These begin with the same guid and movement; what follows it (a speed, a push) is not read.
    case op::MSG_MOVE_TELEPORT: case op::MSG_MOVE_ROOT: case op::MSG_MOVE_UNROOT: case op::MSG_MOVE_KNOCK_BACK:
    case op::MSG_MOVE_HOVER: case op::MSG_MOVE_FEATHER_FALL: case op::MSG_MOVE_WATER_WALK:
    case op::MSG_MOVE_UPDATE_CAN_FLY: case op::MSG_MOVE_GRAVITY_CHNG: case op::MSG_MOVE_SET_COLLISION_HGT:
    case op::MSG_MOVE_SET_RUN_SPEED: case op::MSG_MOVE_SET_RUN_BACK_SPEED: case op::MSG_MOVE_SET_WALK_SPEED:
    case op::MSG_MOVE_SET_SWIM_SPEED: case op::MSG_MOVE_SET_SWIM_BACK_SPEED: case op::MSG_MOVE_SET_TURN_RATE:
    case op::MSG_MOVE_SET_FLIGHT_SPEED: case op::MSG_MOVE_SET_FLIGHT_BACK_SPEED: case op::MSG_MOVE_SET_PITCH_RATE:
      return true;
    default:
      return false;
  }
}

// Spreads reconnects so a realm restart does not bring every character back
// in the same instant.
uint64_t jitter(uint64_t base_ms) {
  static std::minstd_rand rng{std::random_device{}()};
  return base_ms + rng() % (base_ms / 2 + 1);
}

bool same_name(std::string_view a, std::string_view b) {
  return a.size() == b.size() && strncasecmp(a.data(), b.data(), a.size()) == 0;
}

void write_packed_guid(Writer& w, uint64_t guid) {
  uint8_t mask = 0, bytes[8];
  size_t n = 0;
  for (int i = 0; i < 8; ++i) {
    auto b = static_cast<uint8_t>(guid >> (8 * i));
    if (b) {
      mask = static_cast<uint8_t>(mask | (1u << i));
      bytes[n++] = b;
    }
  }
  w.u8(mask).bytes({bytes, n});
}

}  // namespace

const char* state_name(Character::State state) {
  static const char* const names[] = {"idle",      "authenticating", "connecting", "world_auth",
                                      "selecting", "entering",       "in_world",   "logging_out",
                                      "waiting_retry", "stopped"};
  return names[static_cast<int>(state)];
}

const char* class_name(uint8_t cls) {
  static const char* const names[] = {"?",      "Warrior",      "Paladin", "Hunter", "Rogue",   "Priest",
                                      "Death Knight", "Shaman", "Mage",    "Warlock", "?", "Druid"};
  return cls < 12 ? names[cls] : "?";
}

const char* race_name(uint8_t race) {
  static const char* const names[] = {"?",     "Human",  "Orc",   "Dwarf", "Night Elf", "Undead",
                                      "Tauren", "Gnome", "Troll", "?",     "Blood Elf", "Draenei"};
  return race < 12 ? names[race] : "?";
}

Character::Character(Loop& loop, Config config)
    : loop_(loop),
      config_(std::move(config)),
      started_ms_(Loop::clock_ms()),
      state_since_ms_(started_ms_),
      puppet_(loop, Mover::Hooks{[this](uint32_t opcode, ByteView body) { return conn_ && conn_->send(opcode, body); },
                                 [this] { return ticks(); }, nullptr, nullptr, nullptr, nullptr, nullptr}),
      mover_(loop,
             Mover::Hooks{
                 [this](uint32_t opcode, ByteView body) {
                   if (!conn_ || !conn_->send(opcode, body)) return false;
                   // The server never sends our own movement back: a watcher of packets gets it from us.
                   if (spectator_.wants_packets()) spectator_.packet(1, static_cast<uint16_t>(opcode), body, Loop::clock_ms());
                   return true;
                 },
                 [this] { return ticks(); },
                 [this](Vec3* p) {
                   NavMap* nav = nav_map(config_.nav_dir, self_.map);
                   if (!nav || !nav->ground(p, 3.0f)) return false;
                   // The mesh only approximates the ground: stand on what is really there.
                   p->z = standing_height(config_.nav_dir + "/..", self_.map, p->x, p->y, p->z, 3.0f);
                   // Open water: the mesh is its surface. A body wades on the bottom while it
                   // can stand, and swims just under the surface where it cannot.
                   float level, floor;
                   // A building's water too (24 Dec 2026): walked on the mesh, a body stood on the surface
                   // of an instance's lake, which no player can.
                   if (liquid_at(*p, &level, &floor) && p->z > floor - 1.0f)
                     p->z = level - floor < kWadeYards ? floor : level - kSwimDepthYards;
                   return true;
                 },
                 [this](const Vec3& p, float o, uint32_t flags) {
                   world_.apply_self_move(self_.guid, p, o, flags, Loop::clock_ms());
                   trail(p, "");
                 },
                 [this](bool arrived, const std::string& why) {
                   last_move_ = arrived ? "arrived" : why;
                   WB_DEBUG(name(), "move ended: %s", last_move_.c_str());
                 }}),
      caster_(world_, [this](uint32_t opcode, ByteView body) { return conn_ && conn_->send(opcode, body); }),
      looter_([this](uint32_t opcode, ByteView body) { return conn_ && conn_->send(opcode, body); }),
      errands_(world_, &self_.guid, [this](uint32_t opcode, ByteView body) { return conn_ && conn_->send(opcode, body); }),
      spectator_(loop, bus_, world_),
      bus_(loop) {
  world_.set_listener(&activity_);
  if (config_.runtime_dir.empty()) config_.runtime_dir = bus::default_runtime_dir();
  brain_spec_ = config_.brain;
  if (config_.dbc_dir.empty()) {
    if (const char* dir = getenv("WB_DBC_DIR")) config_.dbc_dir = dir;
  }
  if (config_.dbc_dir.empty() && !config_.nav_dir.empty()) {
    // AzerothCore keeps dbc/ beside mmaps/.
    size_t slash = config_.nav_dir.find_last_not_of('/');
    slash = config_.nav_dir.rfind('/', slash);
    if (slash != std::string::npos) config_.dbc_dir = config_.nav_dir.substr(0, slash) + "/dbc";
  }
  // The transport timetables are found through the environment; say where the data is.
  if (!config_.dbc_dir.empty()) setenv("WB_DBC_DIR", config_.dbc_dir.c_str(), 0);
  if (config_.brain_interval_ms < 20) config_.brain_interval_ms = 20;
  mover_.set_heartbeat_ms(config_.heartbeat_ms);
  mover_.set_swims([this](const Vec3& p) {
    uint64_t now = Loop::clock_ms();
    if (now - swims_ms_ < 300 && std::fabs(p.x - swims_at_.x) + std::fabs(p.y - swims_at_.y) + std::fabs(p.z - swims_at_.z) < 2.0f)
      return swims_;
    swims_at_ = p, swims_ms_ = now;
    return swims_ = in_water(p);
  });
  mover_.set_clear([this](const Vec3& a, const Vec3& b) {   // At eye height, as for a plain step.
    float from[3] = {a.x, a.y, a.z + 1.6f}, to[3] = {b.x, b.y, b.z + 1.6f};
    bool known = false;
    return config_.nav_dir.empty() || sight(config_.nav_dir + "/..", self_.map, from, to, &known) || !known;
  });
  mover_.set_crowd([this]() -> uint32_t {   // Players in view, counted once a second.
    uint64_t now = Loop::clock_ms();
    if (now - crowd_at_ms_ >= 1000) {
      crowd_at_ms_ = now;
      crowd_ = 0;
      for (const Entity& e : world_.entities())
        if (e.type == ObjectType::player && e.guid != self_.guid) ++crowd_;
    }
    return crowd_;
  });
  if (config_.nav_dir.empty())
    if (const char* dir = getenv("WB_NAV_DIR")) config_.nav_dir = dir;
}

Character::~Character() {
  cancel_route();
  for (Loop::TimerId id : {retry_timer_, ping_timer_, stop_timer_, watchdog_timer_})
    loop_.cancel(id);
}

uint32_t Character::ticks() const { return static_cast<uint32_t>(Loop::clock_ms() - started_ms_); }

void Character::set_state(State state) {
  if (state == state_) return;
  WB_DEBUG(name(), "%s -> %s", state_name(state_), state_name(state));
  state_ = state;
  state_since_ms_ = Loop::clock_ms();
}

bool Character::start(std::string* error) {
  // WB_PACKET_LOG_DIR: log every server packet from before the character enters the world, so what the
  // server sends once at login (the clock, spells, action buttons, talents, factions) is in it. One new
  // file a character and start; `spectate stop` ends it.
  if (const char* dir = getenv("WB_PACKET_LOG_DIR"); dir && *dir && !list_only_ && !config_.character.empty()) {
    std::string name = config_.character;
    for (char& ch : name) ch = static_cast<char>(tolower(static_cast<unsigned char>(ch)));
    std::string file = strf("%s/%s-%llu.pkt", dir, name.c_str(), static_cast<unsigned long long>(time(nullptr)));
    std::string why;
    packet_log_ = Disk::create(file, &why);
    if (packet_log_) Disk::get().write(packet_log_, view(std::string_view("WBPKT1\n\0", 8)));
    else WB_WARN(name, "no packet log: %s", why.c_str());
  }
  if (!list_only_ && config_.character.empty()) {
    *error = "config names no character";
    return false;
  }
  if (!one_shot()) {
    if (!bus_.open(
            config_.runtime_dir, config_.character,
            [this](const bus::Message& m, const sockaddr_un& from, socklen_t len) {
              on_bus(m, from, len);
            },
            error))
      return false;
  }
  begin_login();
  return true;
}

void Character::begin_login() {
  retry_timer_ = 0;
  if (stopping_) return;
  if (conn_) conn_->close();
  warden_.reset();
  roster_.clear();
  world_.clear(Loop::clock_ms());
  caster_.reset(Loop::clock_ms());
  book_peak_ = 0;
  spells_removed_ = 0;
  looter_.reset(Loop::clock_ms());
  errands_.reset(Loop::clock_ms());
  end_chase();
  party_.clear();
  party_.invite_from.clear();
  attacking_ = false;
  attack_target_ = 0;
  selected_ = 0;
  mover_placed_ = false;
  // Queries sent on the old connection will never be answered.
  name_waiters_.clear();
  pet_asked_.clear();
  set_state(State::authenticating);
  auth_ = std::make_unique<AuthClient>(loop_);
  auth_->start(config_.auth_host, config_.auth_port, config_.account, config_.password,
               [this](const AuthResult& result, const std::string& error) {
                 on_auth(result, error);
               });
  // One deadline covers the whole climb from here to the world.
  loop_.cancel(watchdog_timer_);
  watchdog_timer_ = loop_.after(kLoginTimeoutMs, [this] {
    watchdog_timer_ = 0;
    if (state_ != State::in_world) drop("login timed out");
  });
}

void Character::on_auth(const AuthResult& result, const std::string& error) {
  if (stopping_) return;
  if (!error.empty()) {
    // A wrong password will not fix itself; everything else may.
    bool fatal = error.find("incorrect") != std::string::npos ||
                 error.find("banned") != std::string::npos;
    return drop(error, fatal);
  }
  session_ = result;
  const Realm* chosen = nullptr;
  for (const Realm& realm : session_.realms) {
    if (!realm.online()) continue;
    if (config_.realm.empty() || same_name(realm.name, config_.realm)) {
      chosen = &realm;
      break;
    }
  }
  if (!chosen)
    return drop(config_.realm.empty() ? "no realm is online"
                                      : "realm '" + config_.realm + "' is not online");
  realm_ = *chosen;
  WB_DEBUG(name(), "realm %s at %s:%u", realm_.name.c_str(), realm_.host.c_str(), realm_.port);

  set_state(State::connecting);
  conn_ = std::make_unique<WorldSocket>(loop_);
  WorldSocket::Events events;
  events.packet = [this](uint16_t opcode, ByteView body) { on_packet(opcode, body); };
  events.closed = [this](const std::string& reason) { drop("world: " + reason); };
  std::string connect_error;
  // WB_WORLD_DIRECT: another address of the same world server, past a relay the realm list names
  // (Docker's port proxy spent four cores on 2,100 characters). When it does not answer, the next
  // try goes to the realm list's own address, and the one after that here again.
  const char* direct = getenv("WB_WORLD_DIRECT");
  direct_ = direct && *direct && !direct_failed_;
  direct_failed_ = false;
  if (!conn_->connect(direct_ ? std::string(direct) : realm_.host, realm_.port, std::move(events), &connect_error))
    drop(connect_error);
}

// Every failure funnels through here. The character keeps trying with a
// capped backoff unless the cause is permanent or a stop was requested.
void Character::drop(const std::string& reason, bool fatal) {
  if (state_ == State::stopped) return;
  last_error_ = reason;
  if (direct_ && state_ == State::connecting) direct_failed_ = true;
  cancel_route();
  mover_.reset();
  puppet_.reset();
  puppet_guid_ = 0;
  if (conn_) conn_->close();
  loop_.cancel(ping_timer_);
  loop_.cancel(watchdog_timer_);
  loop_.cancel(stop_timer_);
  ping_timer_ = watchdog_timer_ = stop_timer_ = 0;
  heard_.moved();
  afresh_ = with_transport_ = false;
  if (stopping_) return finish_stop();
  if (creating_ && create_phase_ == CreatePhase::sent && create_result_.empty())
    return finish_create(false, "UNKNOWN: the connection ended after the create request was sent (" +
                                    reason + "). Check `wb chars` before any retry.");
  if (fatal || one_shot()) {
    WB_ERROR(name(), "%s", reason.c_str());
    failed_ = true;
    stopping_ = true;
    return finish_stop();
  }
  ++retries_;
  uint64_t delay = jitter(2000ull << (retries_ < 5 ? retries_ : 5));  // 4 s .. 96 s
  WB_WARN(name(), "%s; retrying in %llu s", reason.c_str(),
          static_cast<unsigned long long>(delay / 1000));
  set_state(State::waiting_retry);
  loop_.cancel(retry_timer_);
  retry_timer_ = loop_.after(delay, [this] { begin_login(); });
}

void Character::finish_create(bool ok, std::string result) {
  create_result_ = std::move(result);
  failed_ = !ok;
  stopping_ = true;
  finish_stop();
}

void Character::stop() {
  if (stopping_ || state_ == State::stopped) return;
  stopping_ = true;
  loop_.cancel(retry_timer_);
  retry_timer_ = 0;
  if (afresh_) return;   // On our way out already; that ends in finish_stop() now.
  if (state_ == State::in_world) halt("logging out");  // The server refuses a moving logout.
  if (state_ == State::in_world && conn_ && conn_->send(op::CMSG_LOGOUT_REQUEST)) {
    WB_INFO(name(), "logging out");
    set_state(State::logging_out);
    stop_timer_ = loop_.after(kLogoutTimeoutMs, [this] {
      stop_timer_ = 0;
      finish_stop();
    });
    return;
  }
  finish_stop();
}

void Character::finish_stop() {
  if (state_ == State::stopped) return;
  for (Loop::TimerId* id : {&retry_timer_, &ping_timer_, &stop_timer_, &watchdog_timer_, &brain_timer_, &names_timer_}) {
    loop_.cancel(*id);
    *id = 0;
  }
  spectator_.stop_recording();
  spectator_.flush();
  end_recording("logged out");
  if (conn_) conn_->close();
  bus_.close();
  set_state(State::stopped);
  if (stopped_) loop_.after(0, [fn = std::move(stopped_)] { fn(); });
}

// ---------------------------------------------------------------------------
// Inbound packets

// We may have known an item's name for days, from our store on disk; whoever draws this feed has not,
// and leaves out the line about it (loot, 26 Dec 2026: "nothing pops up"). So we ask as a client that
// meets the item for the first time does, once for each viewer that joined; the answer goes by the feed.
void Character::name_items_for_viewers(uint16_t opcode, ByteView body) {
  if (viewers_named_ != spectator_.packet_joins()) viewers_named_ = spectator_.packet_joins(), items_named_.clear();
  for (uint32_t item : spectate::items_named(opcode, body)) {
    if (!conn_ || !items_named_.insert(item).second) continue;
    Writer w(4);
    w.u32(item);
    conn_->send(op::CMSG_ITEM_QUERY_SINGLE, w);
  }
}

void Character::end_packet_log() {
  if (packet_log_) Disk::get().close(std::move(packet_log_));
  packet_log_ = nullptr;
}

void Character::on_packet(uint16_t opcode, ByteView body) {
  // The answer to our own question is not part of what a player's client sees: no viewer is shown it.
  if (opcode == op::SMSG_PARTY_MEMBER_STATS_FULL && on_own_place(body)) return;
  if (spectator_.wants_packets()) {
    spectator_.packet(0, opcode, body, Loop::clock_ms());   // Before what our model makes of it.
    name_items_for_viewers(opcode, body);
  }
  // The packet log: every server packet as it arrived, beside a recording. The spectator stream is our
  // world model, which holds what a brain needs; a real client draws from far more (missiles, emotes,
  // chat, loot, sounds). This is the ground truth a renderer or an audit can be held against.
  if (packet_log_ && packet_log_->error) {
    WB_WARN(name(), "the packet log %s ended: %s", packet_log_->path.c_str(), strerror(packet_log_->error));
    end_packet_log();
  }
  if (packet_log_) {
    timespec mono{}, wall{};
    clock_gettime(CLOCK_MONOTONIC, &mono);
    clock_gettime(CLOCK_REALTIME, &wall);
    Writer w;
    w.u64(static_cast<uint64_t>(mono.tv_sec) * 1000 + mono.tv_nsec / 1000000);
    w.u64(static_cast<uint64_t>(wall.tv_sec) * 1000 + wall.tv_nsec / 1000000);
    w.u16(opcode);
    w.u16(0);
    w.u32(static_cast<uint32_t>(body.size()));
    w.bytes(body);
    Disk::get().write(packet_log_, w);
  }
  switch (opcode) {
    case op::SMSG_UPDATE_OBJECT:
    case op::SMSG_COMPRESSED_UPDATE_OBJECT: {
      std::string error;
      if (!world_.apply_update(body, opcode == op::SMSG_COMPRESSED_UPDATE_OBJECT,
                               Loop::clock_ms(), &error))
        WB_WARN(name(), "update object: %s", error.c_str());
      if (!mover_placed_) place_self_from_world();
      // Our speeds as the server describes us to everyone, whenever it does so
      // afresh. A bonus held from login (a talent, an enchant) arrives only
      // here, never as a forced change; moving at any other speed than the
      // one observers are told makes their clients correct us at every report.
      // Our level is whatever the server now says it is: a level gained in
      // play arrives only as a field change, never as a packet of its own.
      if (const Entity* me = world_.find(self_.guid); me && me->level() != 0 && me->level() != self_.level) {
        WB_INFO(name(), "level %u -> %u", self_.level, me->level());
        self_.level = static_cast<uint8_t>(me->level());
      }
      if (const Entity* me = world_.find(self_.guid); me && me->speeds != seen_speeds_) {
        seen_speeds_ = me->speeds;
        for (size_t k = 0; k < kSpeedCount; ++k) {
          if (!(me->speeds[k] > 0)) continue;
          if (k == kRun && me->speeds[k] != mover_.speed(kRun))
            WB_INFO(name(), "run speed %.2f from the server (was moving at %.2f)", me->speeds[k], mover_.speed(kRun));
          mover_.set_speed(static_cast<Speed>(k), me->speeds[k]);
        }
      }
      errands_.poll(Loop::clock_ms());
      return;
    }
    case op::SMSG_DESTROY_OBJECT: return world_.apply_destroy(body, Loop::clock_ms());
    case op::SMSG_START_MIRROR_TIMER: {   // type, value, max, scale, paused, spell.
      Reader r(body);
      uint32_t type = r.u32(); int32_t value = int32_t(r.u32()), max = int32_t(r.u32()), rate = int32_t(r.u32());
      uint8_t paused = r.u8();
      if (r.ok() && type < 3) mirror_[type] = {true, value, max, rate, paused != 0, Loop::clock_ms()};
      return;
    }
    case op::SMSG_PAUSE_MIRROR_TIMER: {
      Reader r(body);
      uint32_t type = r.u32(); uint8_t paused = r.u8();
      if (r.ok() && type < 3 && mirror_[type].on) {
        float left = 0, full = 0;
        mirror_now(int(type), &left, &full);
        mirror_[type].value = int32_t(left * 1000), mirror_[type].at_ms = Loop::clock_ms(), mirror_[type].paused = paused != 0;
      }
      return;
    }
    case op::SMSG_STOP_MIRROR_TIMER: {
      Reader r(body);
      uint32_t type = r.u32();
      if (r.ok() && type < 3) mirror_[type] = {};
      return;
    }
    case op::SMSG_AURA_UPDATE:
    case op::SMSG_AURA_UPDATE_ALL:
      world_.apply_auras(body, opcode == op::SMSG_AURA_UPDATE_ALL, Loop::clock_ms());
      return;
    case op::SMSG_ATTACKERSTATEUPDATE:
    case op::SMSG_SPELLNONMELEEDAMAGELOG:
    case op::SMSG_SPELLHEALLOG:
    case op::SMSG_PERIODICAURALOG:
      if (world_.apply_combat(opcode, body, Loop::clock_ms()) &&
          world_.combat_log().back().source == self_.guid &&
          world_.combat_log().back().kind == CombatEvent::melee)
        last_swing_error_.clear();  // A swing landed, so the earlier complaint is over.
      return;
    case op::SMSG_THREAT_UPDATE:
    case op::SMSG_HIGHEST_THREAT_UPDATE:
    case op::SMSG_THREAT_REMOVE:
    case op::SMSG_THREAT_CLEAR:
      world_.apply_threat(opcode, body, Loop::clock_ms());
      return;
    case op::SMSG_MONSTER_MOVE:
      if (!world_.apply_monster_move(body, Loop::clock_ms())) {
        WB_DEBUG(name(), "undecodable monster move (%zu bytes)", body.size());
      } else if (Reader(body).packed_guid() == self_.guid) {
        // The server is moving us (a fear, a charge): go where it puts us.
        if (mover_.placed()) trail(mover_.position(), "carried by the server");
        if (const Entity* me = world_.find(self_.guid)) {
          // A long carry is a flight: said, so that one that goes wrong can be read afterwards.
          if (me->spline.duration_ms >= 8000 || (me->spline.path.empty() && book_view_.flying && book_view_.flying()))
            WB_INFO(name(), "carried by the server: %zu points over %.1f s, flags 0x%x, from %.0f %.0f %.0f to %.0f %.0f %.0f%s",
                    me->spline.path.size(), me->spline.duration_ms / 1000.0, me->spline.flags, me->position.x, me->position.y,
                    me->position.z, me->spline.path.empty() ? me->position.x : me->spline.path.back().x,
                    me->spline.path.empty() ? me->position.y : me->spline.path.back().y,
                    me->spline.path.empty() ? me->position.z : me->spline.path.back().z,
                    me->spline.path.empty() ? " (a stop, while the flight flag is set)" : "");
          mover_.carry(*me);
        }
      }
      return;
    case op::SMSG_MONSTER_MOVE_TRANSPORT: {   // Whom, on what, i8 seat, then as above in the frame of what carries it.
      Reader r(body);
      const uint64_t whom = r.packed_guid(), on = r.packed_guid();
      const auto seat = static_cast<int8_t>(r.u8());
      World::MonsterMove move;
      const Entity* e = whom == self_.guid ? world_.find(on) : nullptr;
      if (!e || (e->type != ObjectType::unit && e->type != ObjectType::player)) return;   // Not us, or moved about on a ship.
      if (!World::read_monster_move(r, Loop::clock_ms(), &move) || move.spline.path.empty()) return;
      WB_INFO(name(), "seated on %016llx, seat %d", static_cast<unsigned long long>(on), seat);
      mover_.sit(on, seat, move.spline.path.back(), move.final_angle, move.spline.id, move.spline.duration_ms,
                 [this, on](Vec3* at, float* facing) {
                   const Entity* v = world_.find(on);
                   if (!v || !v->has_position) return false;
                   *at = v->position_at(Loop::clock_ms()), *facing = v->orientation;
                   return true;
                 });
      return;
    }
    case op::SMSG_PET_SPELLS: return on_pet_spells(body);
    case op::SMSG_AUTH_CHALLENGE: return on_auth_challenge(body);
    case op::SMSG_AUTH_RESPONSE: return on_auth_response(body);
    case op::SMSG_CHAR_ENUM: return on_char_enum(body);
    case op::SMSG_ACTION_BUTTONS: {   // u8 state, then (unless 2 = cleared) 144 buttons.
      Reader r(body);
      uint8_t state = r.u8();
      buttons_.fill(0);
      if (state != 2)
        for (uint32_t& b : buttons_) b = r.u32();
      if (!r.ok()) buttons_.fill(0);
      return;
    }
    case op::SMSG_LOGIN_VERIFY_WORLD: return on_login_verify(body);
    case op::SMSG_WARDEN_DATA: return on_warden(body);
    case op::SMSG_MESSAGECHAT: return on_chat(body);
    case op::MSG_TALENT_WIPE_CONFIRM: {   // The trainer, asked to unlearn our talents: who u64, price u32. Yes is ours to say.
      Reader r(body);
      uint64_t who = r.u64();
      uint32_t cost = r.u32();
      if (!r.ok()) return;
      wipe_guid_ = who; wipe_cost_ = cost; wipe_at_ = std::chrono::steady_clock::now();
      return;
    }
    case op::SMSG_AI_REACTION: {
      // Who u64, how u32: 0 alert (half noticed: it turns to us and looks), 2 hostile (it comes).
      Reader r(body);
      uint64_t who = r.u64();
      uint32_t how = r.u32();
      if (!r.ok()) return;
      auto now = std::chrono::steady_clock::now();
      for (auto it = reactions_.begin(); it != reactions_.end();)
        it = now - it->second.second > std::chrono::seconds(60) ? reactions_.erase(it) : std::next(it);
      reactions_[who] = {how, now};
      return;
    }
    case op::SMSG_TEXT_EMOTE: {
      // Who u64, emote u32, variant u32, length u32, the name it was aimed at. Into the chat feed as kind "emote".
      Reader r(body);
      uint64_t who = r.u64();
      uint32_t id = r.u32();
      r.skip(4);
      uint32_t length = r.u32();
      const char* token = brain::text_emote_token(id);
      if (!r.ok() || !token || who == self_.guid || length > 64 || r.remaining() < length) return;
      ByteView raw = r.take(length);
      std::string line(token);
      if (length > 1) line += " " + std::string(reinterpret_cast<const char*>(raw.data()), length - 1);
      with_name(who, [this, who, line](const std::string& name) {
        timeval tv{};
        gettimeofday(&tv, nullptr);
        chat_.push_back({++chat_seq_, static_cast<uint64_t>(tv.tv_sec) * 1000 + static_cast<uint64_t>(tv.tv_usec) / 1000,
                         who, 11, name, line});
        if (chat_.size() > 100) chat_.pop_front();
      });
      return;
    }
    case op::SMSG_NAME_QUERY_RESPONSE: return on_name_query(body);
    case op::SMSG_PET_NAME_QUERY_RESPONSE: return on_pet_name(body);
    case op::SMSG_WHO: return on_who(body);
    case op::MSG_MOVE_TELEPORT_ACK: return on_teleport_ack(body);
    case op::SMSG_NEW_WORLD: return on_new_world(body);
    // Why a portal did not take us: without these the brain walks into the door for ever (Zul'Gurub, 24 Dec).
    case op::SMSG_TRANSFER_ABORTED: {
      if (body.size() < 5) return;
      uint32_t map = body[0] | body[1] << 8 | body[2] << 16 | uint32_t(body[3]) << 24;
      static const char* const kWhy[] = {"none",           "error",          "instance full",      "not found",
                                         "too many instances this hour", "?", "a boss fight is under way inside",
                                         "expansion too low", "difficulty not available", "see the server's message",
                                         "too many realm instances", "needs a group"};
      WB_INFO(name(), "transfer to map %u refused: %s (%u)", map, body[4] < 12 ? kWhy[body[4]] : "other", body[4]);
      return;
    }
    case op::SMSG_INSTANCE_RESET:
      if (body.size() >= 4) WB_INFO(name(), "instance reset: map %u", body[0] | body[1] << 8 | body[2] << 16 | uint32_t(body[3]) << 24);
      return;
    case op::SMSG_INSTANCE_RESET_FAILED:
      if (body.size() >= 8) WB_INFO(name(), "instance not reset: map %u, reason %u", body[4] | body[5] << 8 | body[6] << 16 | uint32_t(body[7]) << 24, body[0]);
      return;
    case op::SMSG_RAID_GROUP_ONLY:
      if (body.size() >= 8) WB_INFO(name(), "raid instance: homebound in %u ms, code %u", body[0] | body[1] << 8 | body[2] << 16 | uint32_t(body[3]) << 24, body[4]);
      return;
    case op::SMSG_AREA_TRIGGER_MESSAGE:
      if (body.size() > 4) WB_INFO(name(), "door: %.*s", int(std::min<size_t>(body.size() - 4, 160)), reinterpret_cast<const char*>(body.data()) + 4);
      return;
    case op::SMSG_CHAR_CREATE: {
      if (!creating_ || create_phase_ != CreatePhase::sent || body.size() != 1) return;
      if (body[0] != kCharCreateSuccess)
        return finish_create(false, strf("rejected by the server (0x%02x%s)", body[0],
                                         body[0] == 0x32 ? ", name in use" : ""));
      create_phase_ = CreatePhase::readback;
      conn_->send(op::CMSG_CHAR_ENUM);
      return;
    }
    case op::SMSG_CHARACTER_LOGIN_FAILED:
      return drop(strf("character login refused (0x%02x)", body.empty() ? 0 : body[0]));
    case op::SMSG_RESURRECT_REQUEST: {   // guid, u32 name length, name, u8 sickness, u8 from a player
      if (body.size() < 12) return;
      Reader r(body);
      rez_from_ = r.u64();
      r.u32();
      rez_name_ = std::string(r.cstr());
      WB_INFO(name(), "resurrection offered by %s", rez_name_.empty() ? "someone" : rez_name_.c_str());
      return;
    }
    case op::SMSG_SUMMON_REQUEST: {      // guid, u32 zone, u32 milliseconds to answer
      if (body.size() < 16) return;
      Reader r(body);
      summon_from_ = r.u64();
      r.u32();
      summon_until_ms_ = Loop::clock_ms() + r.u32();
      WB_INFO(name(), "summons offered by %016llx", static_cast<unsigned long long>(summon_from_));
      return;
    }
    case op::SMSG_SUMMON_CANCEL:
      summon_from_ = 0;
      return;
    case op::SMSG_TRADE_STATUS_EXTENDED: {
      // u8 whose (1 theirs, 0 ours) | u32 id | u32 slots | u32 slots | u32 gold | u32 spell, then
      // per slot: u8 index, u32 entry, u32 display, u32 count, u32 wrapped, u64 gift giver,
      // u32 permanent enchantment and 44 bytes we do not use.
      if (body.size() < 21) return;
      Reader r(body);
      TradeSide& side = trade_side_[r.u8() ? 1 : 0];
      r.u32(); r.u32(); r.u32();
      side = TradeSide();
      side.gold = r.u32();
      side.spell = r.u32();   // Cast on the other side's not-traded item when both accept.
      for (size_t at = 21; at + 73 <= body.size(); at += 73) {
        Reader slot(body.subspan(at, 73));
        uint8_t index = slot.u8();
        uint32_t entry = slot.u32();
        slot.u32();
        uint32_t count = slot.u32();
        slot.skip(12);
        uint32_t enchant = slot.u32();
        if (index < 7) side.entry[index] = entry, side.count[index] = entry ? count : 0, side.enchant[index] = entry ? enchant : 0;
      }
      return;
    }
    case op::SMSG_TRADE_STATUS: {        // u32 status; with 1 (they ask to trade): their guid
      if (body.size() < 4) return;
      Reader r(body);
      uint32_t status = r.u32();
      if (status == 1 && body.size() >= 12) {
        trade_with_ = r.u64(), trade_stage_ = 1, trade_they_ = trade_we_ = false, trade_slots_ = 0;
      } else if (status == 2) {
        trade_stage_ = 3, trade_they_ = trade_we_ = false, trade_slots_ = 0;
        trade_side_[0] = trade_side_[1] = TradeSide();
      } else if (status == 4) {
        trade_they_ = true;
      } else if (status == 7) {
        trade_they_ = trade_we_ = false;
      } else {                           // complete (8), cancelled (3), busy, too far, wrong faction...
        // Status 12 (the server closed the window) carries why: an inventory result, whether
        // it is the other side's, and an item-limit category.
        if (trade_stage_ && status == 12 && body.size() >= 9) {
          uint32_t result = r.u32();
          uint8_t theirs = r.u8();
          WB_INFO(name(), "trade ended: status 12, inventory result %u on %s side", result, theirs ? "their" : "our");
        } else if (trade_stage_) {
          WB_INFO(name(), "trade ended: status %u", status);
        }
        trade_last_ = static_cast<int>(status);
        trade_with_ = 0, trade_stage_ = 0, trade_they_ = trade_we_ = false, trade_slots_ = 0;
      }
      return;
    }
    case op::SMSG_GAMEOBJECT_CUSTOM_ANIM: {   // The splash: the fish is on the hook for a moment.
      if (body.size() < 8) return;
      Reader r(body);
      const uint64_t guid = r.u64();
      if (const Entity* line = bobber(); line && line->guid == guid) bite_guid_ = guid, bite_at_ms_ = Loop::clock_ms();
      return;
    }
    case op::SMSG_PVP_CREDIT: {   // Honor credited, at the ceiling of the purse too, where the total no longer moves.
      if (body.size() < 4) return;
      Reader r(body);
      honor_earned_ += r.u32();
      return;
    }
    case op::SMSG_PLAYED_TIME: {
      if (body.size() < 8) return;
      Reader r(body);
      played_total_ = r.u32(), played_level_ = r.u32();
      played_at_ms_ = Loop::clock_ms();
      return;
    }
    case op::SMSG_TIME_SYNC_REQ: {
      if (body.size() != 4) return;
      Writer w(8);
      w.bytes(body).u32(ticks());
      conn_->send(op::CMSG_TIME_SYNC_RESP, w);
      return;
    }
    case op::SMSG_PONG: {
      Reader r(body);
      if (r.u32() == ping_seq_ && r.ok()) {
        last_pong_ms_ = Loop::clock_ms();
        latency_ms_ = static_cast<uint32_t>(last_pong_ms_ - ping_sent_ms_);
      }
      return;
    }
    case op::SMSG_LOGOUT_RESPONSE: {
      Reader r(body);
      uint32_t refusal = r.u32();
      if (afresh_ && !stopping_) {
        if (!refusal) return;
        std::string why = strf("%u", refusal);   // 1 in combat, 2 duelling or frozen, 3 falling.
        if (why != afresh_refused_) WB_INFO(name(), "no clean logout now (%s): asked again each minute", why.c_str());
        afresh_refused_ = why;
        afresh_ = false;
        loop_.cancel(stop_timer_);
        stop_timer_ = 0;
        set_state(State::in_world);
        return;
      }
      if (state_ == State::logging_out && refusal != 0) {
        WB_WARN(name(), "server refused a clean logout (%u); disconnecting", refusal);
        finish_stop();
      }
      return;
    }
    case op::SMSG_LOGOUT_COMPLETE:
      if (afresh_) {
        afresh_done_ = true;
        return drop("logged out so that the server takes our steps again");
      }
      if (state_ == State::logging_out) finish_stop();
      return;
    case op::SMSG_TRANSFER_PENDING:   // u32 map; aboard, the transport's entry and the old map as well.
      with_transport_ = body.size() >= 12;
      return;
    default:
      if (opcode == op::SMSG_CLIENT_CONTROL_UPDATE) {
        // Control of a body other than ours: a Possess (Razorgore's orb, Mind Control, an eye). The
        // game client answers by naming that body its mover and from then on reports ITS movement.
        Reader r(body);
        uint64_t guid = r.packed_guid();
        bool given = r.u8() != 0;
        if (r.ok() && guid && guid != self_.guid) {
          if (given) {
            const Entity* it = world_.find(guid);
            if (it && it->has_position && conn_) {
              puppet_guid_ = guid;
              puppet_.place(guid, it->position, it->orientation);
              for (size_t i = 0; i < kSpeedCount; ++i)
                if (it->speeds[i] > 0) puppet_.set_speed(static_cast<Speed>(i), it->speeds[i]);
              Writer w(8);
              w.u64(guid);
              conn_->send(op::CMSG_SET_ACTIVE_MOVER, w);
              WB_INFO(name(), "in control of %llx", static_cast<unsigned long long>(guid));
            }
          } else if (guid == puppet_guid_) {
            puppet_.reset();
            puppet_guid_ = 0;
            if (conn_) {
              Writer w(8);
              w.u64(self_.guid);
              conn_->send(op::CMSG_SET_ACTIVE_MOVER, w);
            }
            WB_INFO(name(), "control of %llx ended", static_cast<unsigned long long>(guid));
          }
          return;
        }
      }
      if (puppet_guid_) puppet_.handle(opcode, body);   // Its speed changes and roots are ours to answer too.
      if (opcode == op::SMSG_MOVE_KNOCK_BACK && mover_.placed()) trail(mover_.position(), "knocked back");
      if (mover_.handle(opcode, body)) return;
      if (opcode == op::SMSG_UPDATE_COMBO_POINTS) {
        Reader r(body);
        uint64_t target = r.packed_guid();
        uint8_t points = r.u8();
        if (r.ok()) combo_target_ = target, combo_points_ = points;
        return;
      }
      if (caster_.handle(opcode, body, Loop::clock_ms())) {
        // Three characters were found with an empty spellbook mid-session (21 Dec 2026), cause
        // unknown: the server only sends the whole book at login. A character that cannot press
        // anything is no use, so say what emptied it and log in again for a fresh book.
        size_t known = caster_.known().size();
        if (opcode == op::SMSG_REMOVED_SPELL) ++spells_removed_;
        if (known > book_peak_) book_peak_ = known;
        if (known == 0 && book_peak_ > 20) {
          std::string why = strf("spellbook emptied (had %zu) by opcode 0x%x of %zu bytes, %llu spells removed singly",
                                 book_peak_, opcode, body.size(), static_cast<unsigned long long>(spells_removed_));
          book_peak_ = 0;
          spells_removed_ = 0;
          return drop(why);
        }
        return;
      }
      if (on_melee_packet(opcode, body)) return;
      if (on_party_packet(opcode, body)) return;
      if (errands_.handle(opcode, body, Loop::clock_ms())) return;
      if (opcode == op::SMSG_INVENTORY_CHANGE_FAILURE && body.size() >= 9 && body[0]) {
        uint64_t item;
        memcpy(&item, body.data() + 1, 8);
        if (item && caster_.fail_item(item, body[0], Loop::clock_ms())) return;
      }
      if (opcode == op::SMSG_RAID_INSTANCE_INFO) {   // Which raid copies we are saved to.
        Reader r(body);
        uint32_t count = r.u32();
        lockouts_.clear();
        for (uint32_t i = 0; i < count && i < 64; ++i) {
          Lockout l;
          l.map = r.u32(), l.difficulty = r.u32(), l.instance = r.u64();
          l.live = r.u8() != 0, l.extended = r.u8() != 0, l.left_s = r.u32();
          lockouts_.push_back(l);
        }
        lockouts_at_ms_ = Loop::clock_ms();
        return;
      }
      if (opcode == op::SMSG_LOOT_START_ROLL) {
        Reader r(body);
        uint64_t source = r.u64();
        r.u32();   // map
        uint32_t slot = r.u32(), item = r.u32();
        r.u32(); r.u32(); r.u32();   // suffix, property, count
        r.u32();   // countdown
        uint8_t mask = r.u8();
        if (!r.ok()) return;
        Names::get().item(item);
        WB_INFO(name(), "roll offered: item %u, slot %u, mask %u", item, slot, mask);
        if (brain_ && !brain_paused_ && !stopping_) {
          FromBrain mark(&action_origin_, rec::kBetweenTicks);
          brain_->on_roll(source, slot, item, mask, *this);
        }
        return;
      }
      if (opcode == op::SMSG_LOOT_ROLL_WON) {
        // Source u64, slot u32, item u32, suffix u32, property u32, winner u64, the number u8, the kind u8.
        Reader r(body);
        r.u64(); r.u32();
        uint32_t item = r.u32();
        r.u32(); r.u32();
        uint64_t winner = r.u64();
        uint8_t number = r.u8(), kind = r.u8();
        if (!r.ok()) return;
        static const char* const kKind[] = {"pass", "need", "greed", "disenchant"};
        with_name(winner, [this, item, number, kind](const std::string& who) {
          const ItemName* it = Names::get().item(item);
          WB_INFO(name(), "roll won: %s %s %u on %s", who.c_str(), kind < 4 ? kKind[kind] : "roll", number,
                  it && !it->name.empty() ? it->name.c_str() : strf("item %u", item).c_str());
        });
        return;
      }
      if (looter_.handle(opcode, body, Loop::clock_ms())) return;
      if (opcode == op::SMSG_QUEST_QUERY_RESPONSE) return void(Names::get().apply_quest(body));
      if (opcode == op::SMSG_QUEST_POI_QUERY_RESPONSE) return void(Names::get().apply_quest_poi(body));
      if (opcode == op::SMSG_GAMEOBJECT_QUERY_RESPONSE) return void(Names::get().apply_object(body));
      if (opcode == op::SMSG_CREATURE_QUERY_RESPONSE) return void(Names::get().apply_creature(body));
      if (opcode == op::SMSG_ITEM_QUERY_SINGLE_RESPONSE) return void(Names::get().apply_item(body));
      if (is_relayed_move(opcode)) {
        world_.apply_player_move(body, Loop::clock_ms(), opcode == op::MSG_MOVE_TELEPORT);
        return;
      }
      ++unhandled_packets_;
      return;
  }
}

void Character::on_auth_challenge(ByteView body) {
  if (state_ != State::connecting || body.size() != 40)
    return drop("invalid world authentication challenge");
  ByteView server_seed = body.subspan(4, 4);
  uint8_t client_seed[4];
  random_bytes(client_seed, sizeof client_seed);
  const uint8_t zero[4] = {0, 0, 0, 0};
  Sha1Digest digest = sha1({view(session_.username), zero, client_seed, server_seed, session_.key});

  Writer w(64 + session_.username.size());
  w.u32(kBuild).u32(0);  // Build, login server id.
  w.cstr(session_.username);
  w.u32(0);  // Login server type.
  w.bytes(client_seed);
  w.u32(0).u32(0).u32(realm_.id);  // Region, battlegroup, realm.
  w.u64(0);                        // DoS response.
  w.bytes(digest);
  w.u32(0);  // Empty addon block.
  conn_->send(op::CMSG_AUTH_SESSION, w);
  conn_->enable_encryption(session_.key);
  warden_ = std::make_unique<Warden>(session_.key, Loop::clock_ms());
  set_state(State::world_auth);
}

void Character::on_auth_response(ByteView body) {
  if (body.empty()) return drop("empty world authentication response");
  if (body[0] == kAuthWaitQueue) {
    WB_INFO(name(), "waiting in the realm queue");
    return;
  }
  if (body[0] != kAuthOk) return drop(strf("world authentication rejected (0x%02x)", body[0]));
  if (state_ != State::world_auth) return;
  last_pong_ms_ = Loop::clock_ms();
  loop_.cancel(ping_timer_);
  ping_timer_ = loop_.after(kPingIntervalMs, [this] { send_ping(); }, kPingIntervalMs);
  conn_->send(op::CMSG_CHAR_ENUM);
  set_state(State::selecting);
}

void Character::on_char_enum(ByteView body) {
  if (state_ != State::selecting) return;
  Reader r(body);
  uint8_t count = r.u8();
  roster_.clear();
  for (uint8_t i = 0; i < count && r.ok(); ++i) {
    CharacterSummary c;
    c.guid = r.u64();
    c.name = r.cstr();
    c.race = r.u8();
    c.cls = r.u8();
    c.gender = r.u8();
    r.skip(5);  // Skin, face, hair style, hair colour, facial hair.
    c.level = r.u8();
    c.zone = r.u32();
    c.map = r.u32();
    c.x = r.f32();
    c.y = r.f32();
    c.z = r.f32();
    r.skip(4 + 4 + 4 + 1 + 12);  // Guild, flags, customisation, first login, pet.
    r.skip(23 * 9);              // Equipment and bag display records.
    if (r.ok()) roster_.push_back(std::move(c));
  }
  if (!r.done()) return drop("malformed character list");

  if (list_only_) {
    stopping_ = true;
    return finish_stop();
  }
  if (creating_) {
    const CharacterSummary* mine = nullptr;
    for (const CharacterSummary& c : roster_)
      if (same_name(c.name, config_.character)) mine = &c;
    if (create_phase_ == CreatePhase::readback) {
      if (!mine)
        return finish_create(false, "UNKNOWN: the server reported success but the roster does "
                                    "not show the character");
      return finish_create(true, strf("created %s, guid %llu", mine->name.c_str(),
                                      static_cast<unsigned long long>(mine->guid)));
    }
    if (mine)
      return finish_create(false, strf("%s already exists on this account (guid %llu); nothing "
                                       "was sent", mine->name.c_str(),
                                       static_cast<unsigned long long>(mine->guid)));
    Writer w(config_.character.size() + 10);
    w.cstr(config_.character).u8(create_race_).u8(create_class_).u8(create_gender_);
    w.zeros(5);  // Skin, face, hair style, hair colour, facial hair: the first of each.
    w.u8(0);     // Outfit.
    create_phase_ = CreatePhase::sent;
    if (!conn_->send(op::CMSG_CHAR_CREATE, w))
      return finish_create(false, "the create request could not be sent");
    return;
  }
  for (const CharacterSummary& c : roster_) {
    if (!same_name(c.name, config_.character)) continue;
    self_ = c;
    caster_.set_self(c.guid);
    spectator_.set_identity(c.guid, c.map);
    activity_.set_self(c.guid);
    config_.character = c.name;  // Adopt the server's spelling.
    names_[c.guid] = c.name;
    Writer w(8);
    w.u64(c.guid);
    conn_->send(op::CMSG_PLAYER_LOGIN, w);
    set_state(State::entering);
    return;
  }
  std::string have;
  for (const CharacterSummary& c : roster_) have += (have.empty() ? "" : ", ") + c.name;
  drop("account has no character named " + config_.character + " (it has: " +
           (have.empty() ? "none" : have) + ")",
       true);
}

void Character::on_login_verify(ByteView body) {
  Reader r(body);
  self_.map = r.u32();
  spectator_.set_identity(self_.guid, self_.map);   // The server may place us on another map than the character list said.
  self_.x = r.f32();
  self_.y = r.f32();
  self_.z = r.f32();
  orientation_ = r.f32();
  if (!r.done()) return drop("malformed login verification");
  if (state_ != State::entering) return;
  loop_.cancel(watchdog_timer_);
  watchdog_timer_ = 0;
  retries_ = 0;
  last_error_.clear();
  set_state(State::in_world);
  // An invitation from before this login that nobody answered can still be
  // held by the server, which then refuses every other one, and does not tell
  // us of it. It ignores this when there is none.
  if (conn_) conn_->send(op::CMSG_GROUP_DECLINE);
  ++logins_;
  conn_->send(op::CMSG_BATTLEFIELD_STATUS);  // The game client asks at every login: a battle may be waiting.
  conn_->send(op::CMSG_REQUEST_RAID_INFO);   // And which raids we are saved to.
  if (!spells_) spells_ = spell_data(config_.dbc_dir);
  if (!names_timer_) names_timer_ = loop_.after(1000, [this] { names_tick(); }, 1000);
  if (!brain_ && brain_spec_ != "none") {
    std::string error;
    if (!set_brain(brain_spec_, &error)) WB_ERROR(name(), "brain: %s", error.c_str());
  }
  WB_INFO(name(), "in world: level %u %s %s, map %u (%.1f, %.1f, %.1f)", self_.level,
          race_name(self_.race), class_name(self_.cls), self_.map, self_.x, self_.y, self_.z);
}

void Character::on_warden(ByteView body) {
  if (!warden_) return;
  std::string error;
  auto reply = warden_->handle(body, Loop::clock_ms(), &error);
  if (!reply) return drop("Warden: " + error);
  if (!reply->empty()) conn_->send(op::CMSG_WARDEN_DATA, *reply);
}

void Character::send_ping() {
  if (!conn_ || !conn_->is_open()) return;
  uint64_t now = Loop::clock_ms();
  if (now - last_pong_ms_ > kPongTimeoutMs) return drop("world server stopped answering pings");
  if (state_ == State::in_world && (played_asked_ms_ == 0 || now - played_asked_ms_ > 600000)) {
    Writer ask(1);   // Time played, total and this level: the clock a life is measured by.
    ask.u8(0);
    if (conn_->send(op::CMSG_PLAYED_TIME, ask)) played_asked_ms_ = now;
  }
  // Each minute (every other ping): where does the server have us? Not while we move another's body.
  if (state_ == State::in_world && mover_.placed() && !puppet_guid_ && ping_seq_ % 2) {
    Writer ask(8);
    ask.u64(self_.guid);
    if (conn_->send(op::CMSG_REQUEST_PARTY_MEMBER_STATS, ask)) heard_.ask(mover_.told());
  }
  Writer w(8);
  w.u32(++ping_seq_).u32(latency_ms_);
  ping_sent_ms_ = now;
  conn_->send(op::CMSG_PING, w);
}

// The server's answer about ourselves. False: it is about somebody else.
bool Character::on_own_place(ByteView body) {
  uint64_t guid = 0;
  PartyMember me;
  if (!Party::read_member_stats(body, true, &guid, &me) || guid != self_.guid) return false;
  if (state_ != State::in_world || !me.has_position) return true;
  const uint64_t since = heard_.since_ms(), now = Loop::clock_ms();
  switch (heard_.answer(static_cast<int>(me.x), static_cast<int>(me.y), now)) {
    case StepCheck::Is::fine: break;
    case StepCheck::Is::unheard: {
      Vec3 at = mover_.told();
      WB_WARN(name(), "the server does not take our steps: it has us at %d %d, we said %.0f %.0f; its last orders: %s",
              heard_.x(), heard_.y(), at.x, at.y, mover_.orders().c_str());
      afresh_done_ = false;
      afresh_refused_.clear();
      log_in_afresh();
      break;
    }
    case StepCheck::Is::still_unheard:
      if (afresh_done_ && afresh_refused_ != "no help") {
        WB_WARN(name(), "the new login did not help: the server still has us at %d %d", heard_.x(), heard_.y());
        afresh_refused_ = "no help";
      }
      if (!afresh_done_) log_in_afresh();
      break;
    case StepCheck::Is::heard_again:
      WB_INFO(name(), "the server takes our steps again, after %llu s", static_cast<unsigned long long>((now - since) / 1000));
      afresh_done_ = false;
      break;
  }
  return true;
}

// A clean logout and a new login: the server then makes our body anew, free of a root it kept, and tells us where
// it stands. Back within seconds without one (28 Dec 2026, a restart) we were given the same body, still rooted.
// Not mended on the spot, for our own place is false by then: told now, it would be a leap over half the world.
void Character::log_in_afresh() {
  if (one_shot() || stopping_ || afresh_ || state_ != State::in_world || !conn_) return;
  halt("logging out");
  if (!conn_->send(op::CMSG_LOGOUT_REQUEST)) return;
  afresh_ = true;
  set_state(State::logging_out);
  stop_timer_ = loop_.after(kLogoutTimeoutMs, [this] {
    stop_timer_ = 0;
    drop("no answer to our logout");
  });
}

// A near teleport: the server moved us and waits for the acknowledgement
// before it accepts anything else about our position.
void Character::on_teleport_ack(ByteView body) {
  Reader r(body);
  uint64_t guid = r.packed_guid();
  uint32_t counter = r.u32();
  Reader whole = r;
  r.skip(4 + 2 + 4);  // Movement flags, extra flags, time.
  float x = r.f32(), y = r.f32(), z = r.f32(), o = r.f32();
  if (!r.ok() || guid != self_.guid) return;
  MovementInfo info;
  if (!read_movement_info(whole, &info)) info = {};   // The place is enough to answer with.
  bool left_rooted = false;
  {
    // The server put us somewhere on the same map: say from where, so a walk that keeps being undone shows.
    Vec3 was = mover_.position();
    left_rooted = (info.flags & moveflag::kRoot) && !mover_.rooted();
    WB_INFO(name(), "server placed us at (%.1f, %.1f, %.1f) from (%.1f, %.1f, %.1f)%s", x, y, z, was.x, was.y, was.z,
            left_rooted ? ", rooted, which we did not know" : "");
    trail({x, y, z}, "server placed us");
  }
  self_.x = x;
  self_.y = y;
  self_.z = z;
  orientation_ = o;
  Writer w(16);
  write_packed_guid(w, guid);
  w.u32(counter).u32(ticks());
  conn_->send(op::MSG_MOVE_TELEPORT_ACK, w);
  cancel_route();
  // Moved together with our transport, the server says so and where we stand on it.
  const bool aboard = (info.flags & moveflag::kOnTransport) && info.transport && info.transport == mover_.riding();
  mover_.place(guid, {x, y, z}, o, false, aboard);
  if (aboard) mover_.on_deck(info.transport_offset, info.transport_orientation);
  heard_.moved();
  world_.apply_self_move(guid, {x, y, z}, o, 0, Loop::clock_ms());
  mover_.report();
  // A root it states and we do not have was left over: set while we were feared, and our answer to its end, on the way
  // when this teleport began, thrown away (28 Dec 2026: died feared, a ghost for nine hours). It will not end by itself.
  if (left_rooted) log_in_afresh();
}

// A far teleport to another map.
bool Character::mirror_now(int type, float* left_s, float* max_s) const {
  if (type < 0 || type > 2 || !mirror_[type].on) return false;
  const MirrorTimer& m = mirror_[type];
  double value = m.value;
  // The rate is per millisecond: -1 while it runs down (a millisecond of air each millisecond), +10 while it
  // fills again at the surface. Read as per second it stood at full for three minutes and four drowned.
  if (!m.paused) value += double(m.rate) * double(Loop::clock_ms() - m.at_ms);
  value = std::max(0.0, std::min(value, double(m.max)));
  *left_s = float(value / 1000.0), *max_s = float(m.max / 1000.0);
  return true;
}

void Character::on_new_world(ByteView body) {
  for (auto& m : mirror_) m = {};   // A new map starts no timer running.
  Reader r(body);
  uint32_t map = r.u32();
  float x = r.f32(), y = r.f32(), z = r.f32(), o = r.f32();
  if (!r.done()) return;
  conn_->capture(150);   // The wire around a map change, for `wire`.
  // Where we stood and the last door trigger we reported, so a move nobody asked for explains itself.
  Vec3 stood = mover_.position();
  WB_INFO(name(), "leaving map %u at (%.1f, %.1f, %.1f); last area trigger %u, %u s ago", self_.map,
          stood.x, stood.y, stood.z, last_trigger_id_,
          last_trigger_id_ ? static_cast<uint32_t>((Loop::clock_ms() - last_trigger_ms_) / 1000) : 0u);
  self_.map = map;
  spectator_.set_identity(self_.guid, map);
  self_.x = x;
  self_.y = y;
  self_.z = z;
  orientation_ = o;
  world_.clear(Loop::clock_ms());  // Nothing from the old map is still around us.
  cancel_route();
  mover_.place(self_.guid, {x, y, z}, o, true, with_transport_);
  with_transport_ = false;
  heard_.moved();
  mover_placed_ = true;
  conn_->send(op::MSG_MOVE_WORLDPORT_ACK);
  WB_INFO(name(), "moved to map %u (%.1f, %.1f, %.1f)", map, x, y, z);
}

// ---------------------------------------------------------------------------
// Chat

uint32_t Character::native_language() const {
  switch (self_.race) {
    case 2: case 5: case 6: case 8: case 10: return kLangOrcish;
    default: return kLangCommon;
  }
}

bool Character::send_chat(uint32_t type, uint32_t language, std::string_view target,
                          std::string_view text) {
  if (state_ != State::in_world || text.empty() || text.size() > 255) return false;
  Writer w(16 + target.size() + text.size());
  w.u32(type).u32(language);
  if (type == kChatWhisper) w.cstr(target);
  w.cstr(text);
  return conn_->send(op::CMSG_MESSAGECHAT, w);
}

void Character::with_name(uint64_t guid, std::function<void(const std::string&)> fn) {
  if (auto it = names_.find(guid); it != names_.end()) return fn(it->second);
  auto& waiters = name_waiters_[guid];
  waiters.push_back(std::move(fn));
  if (waiters.size() > 1) return;  // A query is already in flight.
  Writer w(8);
  w.u64(guid);
  conn_->send(op::CMSG_NAME_QUERY, w);
}

namespace {
std::string lowered(std::string s) {
  for (char& c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return s;
}
}  // namespace

// One of our own faction logged in: 1, not: 0, not known yet: -1. One question is in flight at a time, and the
// server answers one in five seconds (it drops the rest without a word), so a question six seconds old is lost.
int Character::online(const std::string& name, float max_age_s) {
  if (name.empty() || !conn_) return -1;
  const std::string key = lowered(name);
  const uint64_t now = Loop::clock_ms();
  Seen& seen = who_[key];
  constexpr uint64_t kLostMs = 6000;
  const bool stale = !seen.answered_ms || now - seen.answered_ms > static_cast<uint64_t>(std::max(0.0f, max_age_s) * 1000.0f);
  if (stale && (who_asked_.empty() || now - who_sent_ms_ > kLostMs) && now - who_sent_ms_ > kLostMs - 1000) {
    Writer w(32);
    w.u32(0).u32(100).cstr(name).cstr("").u32(0xffffffffu).u32(0xffffffffu).u32(0).u32(0);
    conn_->send(op::CMSG_WHO, w);
    who_asked_ = key, who_sent_ms_ = now, seen.asked_ms = now;
  }
  return seen.answered_ms ? (seen.online ? 1 : 0) : -1;
}

void Character::on_who(ByteView body) {
  if (who_asked_.empty()) return;
  Reader r(body);
  uint32_t shown = r.u32();
  r.u32();   // How many matched in all.
  bool found = false;
  for (uint32_t i = 0; i < shown && r.ok(); ++i) {
    std::string name(r.cstr());
    r.cstr();   // Guild.
    r.u32(), r.u32(), r.u32(), r.u8(), r.u32();   // Level, class, race, gender, zone.
    if (r.ok() && lowered(name) == who_asked_) found = true;   // The server matches parts of names too.
  }
  Seen& seen = who_[who_asked_];
  seen.online = found, seen.answered_ms = Loop::clock_ms();
  who_asked_.clear();
}

void Character::on_name_query(ByteView body) {
  Reader r(body);
  uint64_t guid = r.packed_guid();
  bool unknown = r.u8() != 0;
  std::string player_name = unknown ? std::string() : std::string(r.cstr());
  if (!r.ok()) return;
  auto node = name_waiters_.extract(guid);
  if (unknown || player_name.empty()) return;
  names_[guid] = player_name;
  r.cstr();   // The realm name, empty on one realm.
  NameFacts facts{r.u8(), r.u8(), r.u8()};
  if (r.ok()) name_facts_[guid] = facts;
  if (!node.empty())
    for (auto& fn : node.mapped()) fn(player_name);
}

// The number of the pet, its name (empty: it had gone before the server read our question) and the name's date.
void Character::on_pet_name(ByteView body) {
  Reader r(body);
  uint32_t number = r.u32();
  std::string pet_name(r.cstr());
  if (!r.ok() || pet_name.empty()) return;
  for (const Entity& e : world_.entities())
    if (e.guid >> 52 == kPetGuid && e.u32(field::UNIT_PETNUMBER) == number) pet_names_[e.guid] = pet_name;
}

// The pet bar, sent when a pet appears (and empty when it goes). A pet's attacks that can fire by themselves
// are switched on here: a freshly summoned imp otherwise stands beside its master and casts nothing.
void Character::on_pet_spells(ByteView body) {
  pet_spells_.clear();
  pet_guid_ = 0;
  Reader r(body);
  uint64_t pet = r.u64();
  if (!r.ok() || !pet) return;
  r.skip(2 + 4 + 1 + 1 + 2);   // Family, duration, reaction, command, flags.
  r.skip(10 * 4);              // The bar.
  uint8_t count = r.u8();
  if (!r.ok()) return;
  pet_guid_ = pet;
  for (uint8_t i = 0; i < count && r.remaining() >= 4; ++i) {
    uint32_t packed = r.u32();
    uint32_t spell = packed & 0xffffff;
    uint8_t state = static_cast<uint8_t>(packed >> 24);
    if (state == 0x81 && conn_) {
      Writer w(13);
      w.u64(pet).u32(spell).u8(1);
      conn_->send(op::CMSG_PET_SPELL_AUTOCAST, w);
      state = 0xc1;
    }
    pet_spells_.push_back({spell, state});
  }
}

void Character::on_chat(ByteView body) {
  // type u8, language u32, sender u64, u32, receiver u64, length u32, text, tag u8.
  // Only the player-to-player layouts share this shape; the rest are skipped.
  Reader r(body);
  uint8_t type = r.u8();
  uint32_t language = r.u32();
  uint64_t sender = r.u64();
  r.skip(4);
  r.skip(8);
  uint32_t length = r.u32();
  if (!r.ok() || length == 0 || r.remaining() != static_cast<size_t>(length) + 1) return;
  ByteView raw = r.take(length - 1);
  std::string_view text(reinterpret_cast<const char*>(raw.data()), raw.size());
  if (language == kLangAddon) {
    if (sender != self_.guid) on_addon_message(sender, text);
    return;
  }
  WB_DEBUG(name(), "chat type %u from %llx: %.*s", type, static_cast<unsigned long long>(sender),
           static_cast<int>(text.size()), text.data());
  if (sender == self_.guid || !chat_kind(type) || text.empty()) return;
  // Kept once the speaker's name is known, in the order the names arrive.
  std::string said(text.substr(0, 400));
  for (char& c : said)
    if (c == '\n' || c == '\t' || c == '\r') c = ' ';
  with_name(sender, [this, type, sender, said](const std::string& who) {
    timeval tv{};
    gettimeofday(&tv, nullptr);
    chat_.push_back({++chat_seq_, static_cast<uint64_t>(tv.tv_sec) * 1000 + static_cast<uint64_t>(tv.tv_usec) / 1000,
                     sender, type, who, said});
    if (chat_.size() > 100) chat_.pop_front();
  });
}

// The in-game addon speaks to characters over the hidden addon channel:
// "WB\t<command>". Replies go back the same way, as an addon whisper.
void Character::on_addon_message(uint64_t sender, std::string_view text) {
  if (text.size() <= kAddonPrefix.size() || !text.starts_with(kAddonPrefix) ||
      text[kAddonPrefix.size()] != '\t')
    return;
  std::string_view command = text.substr(kAddonPrefix.size() + 1);
  std::string reply;
  if (command == "ping") {
    reply = strf("pong\t%s\t%u\t%s\t%u", self_.name.c_str(), self_.level, class_name(self_.cls),
                 latency_ms_);
  } else {
    return;
  }
  with_name(sender, [this, reply](const std::string& to) {
    send_chat(kChatWhisper, kLangAddon, to, std::string(kAddonPrefix) + "\t" + reply);
  });
}

// ---------------------------------------------------------------------------
// Peer bus

bool Character::liquid_at(const Vec3& p, float* level, float* floor) const {
  if (config_.nav_dir.empty()) return false;
  if (terrain_liquid(config_.nav_dir + "/../maps", self_.map, p.x, p.y, level, floor) && p.z < *level + 1.0f &&
      p.z > *floor - 1.0f)
    return true;
  // A canal, a sunken temple, an instance's lake: water that belongs to a building. Until 24 Dec 2026 only the
  // terrain's water was known, so nobody in Blackfathom Deeps knew they were swimming.
  return building_liquid(config_.nav_dir + "/..", self_.map, p.x, p.y, p.z + 0.5f, level, floor) &&
         p.z < *level + 1.0f;
}

bool Character::in_water(const Vec3& p) const {
  float level, floor;
  return liquid_at(p, &level, &floor) && level - floor >= kWadeYards && p.z < level - 0.2f && p.z > floor - 1.0f;
}

// wb.swim_to: straight through the water to a point in it, rising and diving as the line does. The mesh ends
// at the shore or lies on the bed; a boss in a pool is reached this way or not at all.
std::string Character::swim_to(const Vec3& goal) {
  if (state_ != State::in_world || !mover_.placed()) return "not in world\n";
  Vec3 from = mover_.position();
  float level, floor, far = distance(from, goal);
  if (!(far < 200.0f)) return "not swimming: over 200 yd\n";
  if (far < 0.5f) return "not swimming: already there\n";
  if (!liquid_at(goal, &level, &floor)) return "not swimming: no water at that point\n";
  float a[3] = {from.x, from.y, from.z + 1.0f}, b[3] = {goal.x, goal.y, std::min(goal.z + 1.0f, level)};
  bool known = false;
  if (!sight(config_.nav_dir + "/..", self_.map, a, b, &known) && known) return "not swimming: a wall is in the way\n";
  std::vector<Vec3> points{from};
  int steps = std::max(1, static_cast<int>(far / 3.0f));
  for (int i = 1; i <= steps; ++i) {
    float t = static_cast<float>(i) / static_cast<float>(steps);
    Vec3 p{from.x + (goal.x - from.x) * t, from.y + (goal.y - from.y) * t, from.z + (goal.z - from.z) * t};
    if (liquid_at(p, &level, &floor)) {
      float top = level - (level - floor < kWadeYards ? 0.0f : kSwimDepthYards);
      p.z = std::max(floor + 0.3f, std::min(p.z, top));
      if (top < floor + 0.3f) p.z = floor;
    } else if (distance(from, p) > 10.0f) {
      return strf("not swimming: the line leaves the water %.0f yd along\n", distance(from, p));
    }
    points.push_back(p);
  }
  end_chase();
  last_move_ = "moving";
  if (!mover_.follow_free(std::move(points))) return mover_.held() ? "not swimming: the server is moving us\n" : "not swimming: unusable line\n";
  return strf("swimming %.1f yd\n", far);
}

void Character::on_bus(const bus::Message& message, const sockaddr_un& from, socklen_t from_len) {
  ++bus_messages_;
  switch (message.kind) {
    case bus::kCtlRequest: {
      std::string_view command(reinterpret_cast<const char*>(message.body.data()),
                               message.body.size());
      std::string reply = ctl(command);
      bus_.reply(from, from_len, bus::kCtlReply, 0, message.seq, self_.guid, view(reply));
      if (command == "quit") stop();
      return;
    }
    case bus::kActions:
    case bus::kObservation:
      // A human stop or pause outranks the brain: its actions are dropped, and counted.
      if (brain_ && (brain_paused_ || stopping_ || state_ != State::in_world)) {
        ++brain_refused_;
        brain_last_refusal_ = brain_paused_ ? "paused" : "not in world";
        return;
      }
      if (brain_) {
        FromBrain mark(&action_origin_, rec::kBetweenTicks);
        brain_->on_message(message, *this);
      }
      return;
    case bus::kAdvice:
      if (advisor_) advisor_->take(message);
      return;
    case bus::kPolicy: {
      FromBrain mark(&action_origin_, rec::kBetweenTicks);
      if (brain_ && !brain_paused_ && !stopping_ && state_ == State::in_world &&
          brain_->on_message(message, *this))
        return;
      WB_DEBUG(name(), "peer message from %s: %.*s", message.from.c_str(),
               static_cast<int>(message.body.size()), message.body.data());
      return;
    }
    default:
      return;
  }
}

// One cheap, read-only answer for a spectator director: who this is, which
// match or group it belongs to, whether it can be watched, and counters that
// only grow. Nothing here depends on a brain.
// The owner's own characters, played from a real game client: "guid name" per
// line in $WB_OWNERS or ~/.config/wb/owners. Read again at most every 10 s.
static const std::vector<std::pair<uint64_t, std::string>>& owners() {
  static std::vector<std::pair<uint64_t, std::string>> list;
  static uint64_t read_ms = 0;
  uint64_t now = Loop::clock_ms();
  if (read_ms && now - read_ms < 10000) return list;
  read_ms = now ? now : 1;
  list.clear();
  const char* env = getenv("WB_OWNERS");
  const char* home = getenv("HOME");
  std::string path = env ? env : std::string(home ? home : "") + "/.config/wb/owners";
  if (FILE* f = fopen(path.c_str(), "r")) {
    char line[128];
    while (fgets(line, sizeof line, f)) {
      unsigned long long guid = 0;
      char name[64] = {0};
      if (sscanf(line, "%llu %63s", &guid, name) == 2 && guid) list.emplace_back(guid, name);
    }
    fclose(f);
  }
  return list;
}

std::string Character::discover_text() {
  uint64_t now = Loop::clock_ms();
  auto ago = [now](uint64_t at) { return at ? static_cast<long long>(now - at) : -1LL; };
  bool in = state_ == State::in_world || state_ == State::logging_out;
  std::string out = strf("character=%s\nstate=%s\nsession=%d-%llu-%u\nlogins=%u\nspectate_socket=%s\n"
                         "spectate_available=%s\nspectate_subscribers=%zu\n",
                         config_.character.c_str(), state_name(state_), static_cast<int>(getpid()),
                         static_cast<unsigned long long>(started_ms_), logins_, logins_,
                         bus_.path().c_str(), in ? "yes" : "no", spectator_.subscriber_count());
  if (!in) return out;
  const Entity* me = world_.find(self_.guid);
  Vec3 at = self_position();
  out += strf("guid=%llu\nlevel=%u\nrace=%s\nclass=%s\nmap=%u\nposition=%.1f %.1f %.1f\n",
              static_cast<unsigned long long>(self_.guid), self_.level, race_name(self_.race),
              class_name(self_.cls), self_.map, at.x, at.y, at.z);
  out += strf("about_turns_10s=%u\n", mover_.about_turns(10000));
  // A stable id for whatever this character is part of: the server's own
  // battleground instance (shared by both teams), else its group, else itself.
  const BgSlot* bg = errands_.bg_active();
  uint64_t leader = party_.in_group ? party_.leader : 0;
  std::string group = leader ? strf("group-%llx", static_cast<unsigned long long>(leader)) : "";
  if (bg)
    out += strf("scene=bg-%u-%u-%u\nscene_kind=battleground\nbg_type=%u\nbg_bracket=%u\nbg_instance=%u\n"
                "bg_team=%s\nbg_elapsed_ms=%llu\n", bg->type, bg->min_level, bg->instance, bg->type,
                bg->min_level, bg->instance,
                bg->team ? "alliance" : "horde",
                static_cast<unsigned long long>(bg->time_ms + (now - bg->since_ms)));
  else if (leader)
    out += "scene=" + group + "\nscene_kind=group\n";
  else
    out += strf("scene=solo-%llx\nscene_kind=solo\n", static_cast<unsigned long long>(self_.guid));
  if (leader) {
    out += "group=" + group + strf("\ngroup_leader=%llu\ngroup_members=", static_cast<unsigned long long>(leader));
    for (size_t i = 0; i < party_.members.size(); ++i)
      out += strf(i ? " %llu" : "%llu", static_cast<unsigned long long>(party_.members[i].guid));
    out += "\n";
  }
  if (me)
    out += strf("health=%u\nmax_health=%u\ndead=%s\nin_combat=%s\ntarget=%llu\n", me->health(),
                me->max_health(), errands_.dead() ? "yes" : "no", me->in_combat() ? "yes" : "no",
                static_cast<unsigned long long>(attack_target_));
  // An owner's character in view: a director gives these cameras more time.
  for (const auto& [guid, name] : owners()) {
    const Entity* owner = world_.find(guid);
    if (!owner) continue;
    Vec3 where = owner->position_at(now);
    out += strf("owner=%s\nowner_guid=%llu\nowner_yards=%.1f\nowner_position=%.1f %.1f %.1f\nowner_health=%u\n"
                "owner_max_health=%u\nowner_in_combat=%s\n", name.c_str(), static_cast<unsigned long long>(guid),
                distance(at, where), where.x, where.y, where.z, owner->health(), owner->max_health(),
                owner->in_combat() ? "yes" : "no");
    break;
  }
  const Activity& a = activity_.activity();
  auto n = [](uint64_t v) { return static_cast<unsigned long long>(v); };
  out += strf("combat_events=%llu\ndamage_done=%llu\ndamage_taken=%llu\nhealing_done=%llu\n"
              "healing_taken=%llu\ndeaths=%llu\nseen_combat_events=%llu\nseen_damage=%llu\n"
              "seen_healing=%llu\nseen_deaths=%llu\nseen_player_deaths=%llu\ncasts_started=%llu\n"
              "objective_events=%llu\n",
              n(a.combat_events), n(a.damage_done), n(a.damage_taken), n(a.healing_done),
              n(a.healing_taken), n(a.deaths), n(a.seen_combat_events), n(a.seen_damage),
              n(a.seen_healing), n(a.seen_deaths), n(a.seen_player_deaths), n(a.casts_started),
              n(errands_.world_state_changes()));
  out += strf("combat_ago_ms=%lld\nseen_combat_ago_ms=%lld\ndeath_ago_ms=%lld\nseen_death_ago_ms=%lld\n"
              "objective_ago_ms=%lld\nplayers_in_view=%zu\nunits_in_view=%zu\n",
              ago(a.last_combat_ms), ago(a.last_seen_combat_ms), ago(a.last_death_ms),
              ago(a.last_seen_death_ms), ago(errands_.world_state_changed_ms()),
              world_.count(ObjectType::player), world_.count(ObjectType::unit));
  // What a director needs to tell a scene from a wait. A reader may leave out
  // whatever it does not know.
  const char* queue = "none";
  for (const BgSlot& slot : errands_.bg_slots()) {
    if (slot.status == BgSlot::Status::queued && *queue != 'i') queue = "queued";
    if (slot.status == BgSlot::Status::invited) queue = "invited";
  }
  uint32_t boss = 0;  // The entry of a living boss in view; 0: none known.
  for (const Entity& e : world_.entities()) {
    if (e.type != ObjectType::unit || e.dead()) continue;
    const CreatureName* kind = Names::get().creature(e.entry());
    if (kind && kind->rank == 3) { boss = e.entry(); break; }
  }
  // Warsong Flag, Silverwing Flag, Netherstorm Flag: worn by whoever carries it.
  bool flag = me && (me->aura(23333) || me->aura(23335) || me->aura(34976));
  out += strf("still_ms=%lld\nbg_queue=%s\nghost=%s\nboss=%u\nflag=%s\n", ago(still_since_ms_), queue,
              errands_.ghost() ? "yes" : "no", boss, flag ? "yes" : "no");
  out += strf("fishing=%s\n", bobber() ? "yes" : "no");
  const bool showing = !show_.empty() && now < show_until_ms_;
  out += strf("show=%s\nshow_left_ms=%llu\n", showing ? show_.c_str() : "", showing ? static_cast<unsigned long long>(show_until_ms_ - now) : 0ull);
  return out;
}

const Entity* Character::bobber() const {
  constexpr uint32_t kFishingNode = 17;
  for (const Entity& e : world_.entities())
    if (e.type == ObjectType::gameobject && ((e.u32(field::GAMEOBJECT_BYTES_1) >> 8) & 0xff) == kFishingNode &&
        e.u64(field::GAMEOBJECT_CREATED_BY) == self_.guid)
      return &e;
  return nullptr;
}

std::string Character::status_text() {
  uint64_t now = Loop::clock_ms();
  std::string out = strf("character=%s\nstate=%s\nstate_seconds=%llu\nuptime_seconds=%llu\n",
                         config_.character.c_str(), state_name(state_),
                         static_cast<unsigned long long>((now - state_since_ms_) / 1000),
                         static_cast<unsigned long long>((now - started_ms_) / 1000));
  if (state_ == State::in_world || state_ == State::logging_out) {
    Vec3 at = self_position();
    out += strf("guid=%llu\nlevel=%u\nrace=%s\nclass=%s\nmap=%u\nposition=%.2f %.2f %.2f\n"
                "latency_ms=%u\nentities=%zu\nmoving=%s\n",
                static_cast<unsigned long long>(self_.guid), self_.level, race_name(self_.race),
                class_name(self_.cls), self_.map, at.x, at.y, at.z, latency_ms_,
                world_.entities().size(), mover_.moving() || route_ticket_ ? "yes" : "no");
    if (mover_.moving()) out += strf("remaining_yards=%.1f\n", mover_.remaining_yards());
    if (const Entity* me = world_.find(self_.guid)) {
      // UNIT_FIELD_RESISTANCES (0x63, armour first) and the five stats (0x54): our own, sent only to us.
      out += strf("armor=%u\nstats=%u %u %u %u %u\n", me->u32(0x63), me->u32(0x54), me->u32(0x55), me->u32(0x56),
                  me->u32(0x57), me->u32(0x58));
    }
    if (played_at_ms_)
      out += strf("played_seconds=%u\nplayed_level_seconds=%u\n", played_total_ + static_cast<uint32_t>((now - played_at_ms_) / 1000),
                  played_level_ + static_cast<uint32_t>((now - played_at_ms_) / 1000));
    if (!last_move_.empty()) out += "last_move=" + last_move_ + "\n";
    if (mover_.rooted()) out += "rooted=1\n";         // A root order still stands.
    else if (mover_.held()) out += "held=1\n";         // Feared, charmed or carried: ends by itself.
    if (heard_.since_ms())   // Seconds since the server stopped taking our steps, and where it has us.
      out += strf("unheard=%llu at %d %d\n", static_cast<unsigned long long>((now - heard_.since_ms()) / 1000), heard_.x(), heard_.y());
    if (std::string orders = mover_.orders(); !orders.empty()) out += "server_moves=" + orders + "\n";
    out += strf("attacking=%s\n", attacking_ ? "yes" : "no");
    if (attack_target_) out += strf("attack_target=%llx\n", static_cast<unsigned long long>(attack_target_));
    if (!last_swing_error_.empty()) out += "last_swing_error=" + last_swing_error_ + "\n";
    if (const Entity* me = world_.find(self_.guid))
      out += strf("health=%u/%u\npower=%u/%u\n", me->health(), me->max_health(),
                  me->power(me->power_type()), me->max_power(me->power_type()));
  }
  if (conn_)
    out += strf("packets_in=%llu\npackets_out=%llu\nbytes_in=%llu\nunhandled_packets=%llu\n",
                static_cast<unsigned long long>(conn_->packets_in()),
                static_cast<unsigned long long>(conn_->packets_out()),
                static_cast<unsigned long long>(conn_->bytes_in()),
                static_cast<unsigned long long>(unhandled_packets_));
  out += strf("bus_messages=%llu\nretries=%u\nrss_kb=%zu\n",
              static_cast<unsigned long long>(bus_messages_), retries_, rss_kb());
  if (!last_error_.empty()) out += "last_error=" + last_error_ + "\n";
  out += Disk::get().status();   // The whole program's, not only this character's.
  return out;
}

bool Character::transport_now(uint64_t guid, TransportView* out) {
  const Entity* e = world_.find(guid);
  const Transports* all = Transports::get();
  if (!e || !all || !e->path_progress_ms) return false;
  const TransportPath* path = all->path(e->entry());
  if (const LiftPath* lift = path ? nullptr : all->lift(e->entry())) {
    // A lift or tram: its timetable moves it about the place where it stands, on our own map.
    uint32_t t = static_cast<uint32_t>((static_cast<uint64_t>(e->path_progress) + (Loop::clock_ms() - e->path_progress_ms)) % lift->period_ms);
    bool moving = true;
    out->guid = guid, out->entry = e->entry(), out->period_ms = lift->period_ms, out->path_ms = t, out->map = self_.map, out->lift = true;
    out->at = to_world(e->position, 0, lift->at(t, &moving));
    out->waiting = !moving;
    out->stops.clear();
    for (const TransportStop& s : lift->stops) {
      auto until = [&](uint32_t at) { return (at + lift->period_ms - t) % lift->period_ms; };
      out->stops.push_back({self_.map, to_world(e->position, 0, s.pos), until(s.arrive_ms), until(s.depart_ms)});
    }
    return true;
  }
  if (!path || !path->period_ms) return false;
  uint64_t now = (static_cast<uint64_t>(e->path_progress) + (Loop::clock_ms() - e->path_progress_ms)) % path->period_ms;
  out->guid = guid, out->entry = e->entry(), out->period_ms = path->period_ms, out->path_ms = static_cast<uint32_t>(now);
  bool moving = true;
  float facing = 0;
  out->at = path->at(out->path_ms, &out->map, &facing, &moving);
  out->waiting = !moving;
  out->stops.clear();
  for (const TransportStop& s : path->stops) {
    auto until = [&](uint32_t t) { return (t + path->period_ms - out->path_ms) % path->period_ms; };
    out->stops.push_back({s.map, s.pos, until(s.arrive_ms), until(s.depart_ms)});
  }
  return true;
}

bool Character::transport_place(uint64_t guid, Vec3* at, float* facing) {
  const Entity* e = world_.find(guid);
  const Transports* all = Transports::get();
  const TransportPath* path = e && all ? all->path(e->entry()) : nullptr;
  if (const LiftPath* lift = e && all && !path ? all->lift(e->entry()) : nullptr) {
    *at = to_world(e->position, 0, lift->at(static_cast<uint32_t>((static_cast<uint64_t>(e->path_progress) + (Loop::clock_ms() - e->path_progress_ms)) % lift->period_ms)));
    *facing = e->orientation;
    return true;
  }
  if (!path || !path->period_ms) return false;
  uint64_t now = (static_cast<uint64_t>(e->path_progress) + (Loop::clock_ms() - e->path_progress_ms)) % path->period_ms;
  *at = path->at(static_cast<uint32_t>(now), nullptr, facing, nullptr);
  return true;
}

std::string Character::board(uint64_t guid, const std::vector<Vec3>& spots) {
  const Vec3* offset = spots.empty() ? nullptr : &spots.front();
  if (state_ != State::in_world || !mover_.placed()) return "not in world";
  if (mover_.riding()) return "already aboard";
  TransportView t;
  if (!transport_now(guid, &t)) return "no timetable for that transport";
  Vec3 here = self_position();
  if (t.map != self_.map || distance(here, t.at) > 80) return strf("too far: it is %.0f yd away", distance(here, t.at));
  // Where to stand: as asked, else beside a crew member, else amidships a little above the origin.
  Vec3 stand{0, 0, 6};
  if (t.lift) {
    // On foot, as a player does it: from a landing level with the deck, while it waits there.
    float across = std::hypot(here.x - t.at.x, here.y - t.at.y);
    if (!t.waiting) return "the lift is moving";
    if (std::fabs(here.z - t.at.z) > 4) return strf("the lift waits at another level: %.0f yd from ours", std::fabs(here.z - t.at.z));
    if (across > 20) return strf("too far: the lift is %.0f yd away", across);
    stand = offset ? *offset : Vec3{0, 0, here.z - t.at.z};
  } else if (offset) {
    stand = *offset;
  } else {
    for (const Entity& e : world_.entities())
      if (e.transport == guid && e.guid != self_.guid) { stand = e.transport_offset; stand.x += 1.5f; break; }
  }
  bool ok = mover_.board(guid, stand, [this, guid](Vec3* at, float* facing) { return transport_place(guid, at, facing); });
  if (!ok) return "the server holds our body";
  WB_INFO("char", "%s: aboard transport %u at offset %.1f %.1f %.1f", name().c_str(), t.entry, stand.x, stand.y, stand.z);
  // Aboard either way: a walk that cannot begin leaves us standing at the first spot.
  if (spots.size() > 1)
    if (std::string why = deck_walk({spots.begin() + 1, spots.end()}); !why.empty())
      WB_WARN("char", "%s: no walk on deck: %s", name().c_str(), why.c_str());
  return "";
}

// Sent as asked: whether that player has a seat for us, is near enough and of our party is for the server to say, and
// its refusal is silent. Its yes is the seat itself.
std::string Character::board_player(uint64_t guid) {
  if (state_ != State::in_world || !conn_) return "not in world";
  Writer w(8);
  w.u64(guid);
  return conn_->send(op::CMSG_PLAYER_VEHICLE_ENTER, w) ? "" : "not sent";
}

std::string Character::leave_vehicle() {
  if (state_ != State::in_world || !conn_) return "not in world";
  return conn_->send(op::CMSG_REQUEST_VEHICLE_EXIT, ByteView{}) ? "" : "not sent";
}

std::string Character::deck_walk(const std::vector<Vec3>& spots) {
  if (!mover_.riding()) return "not aboard";
  if (spots.empty()) return "nowhere to walk to";
  if (!mover_.deck_walk(spots)) return "the server holds our body, or no such way";
  return "";
}

std::string Character::alight(const Vec3* at, const std::vector<Vec3>& by) {
  if (!mover_.riding()) return "not aboard";
  if (at && !by.empty()) {
    TransportView t;
    if (!transport_now(mover_.riding(), &t)) return "no timetable for that transport";
    if (!t.waiting) return "it is under way";
    if (Vec3 now = mover_.position(); distance(now, *at) > 80) return strf("too far: that is %.0f yd away", distance(now, *at));
    if (!mover_.deck_walk(by, at)) return "the server holds our body, or no such way";
    WB_INFO("char", "%s: walking off the transport to %.1f %.1f %.1f", name().c_str(), at->x, at->y, at->z);
    return "";
  }
  Vec3 here = mover_.position(), to = here;
  if (at) {
    if (distance(here, *at) > 80) return strf("too far: that is %.0f yd away", distance(here, *at));
    to = *at;
  } else {
    // The nearest ground about us, at about our own height: rings of points, nearest first.
    NavMap* nav = nav_map(config_.nav_dir, self_.map);
    bool found = false;
    // Off a lift only onto a landing level with us, a few steps away.
    const Entity* ride = world_.find(mover_.riding());
    const Transports* all = Transports::get();
    bool lift = ride && all && !all->path(ride->entry()) && all->lift(ride->entry());
    const float level = lift ? 2.5f : 14.0f, reach = lift ? 24.0f : 72.0f;
    for (float r = lift ? 3.0f : 6.0f; nav && !found && r <= reach; r += lift ? 3.0f : 6.0f)
      for (int i = 0; i < 16 && !found; ++i) {
        Vec3 p{here.x + r * std::cos(i * 0.3927f), here.y + r * std::sin(i * 0.3927f), here.z};
        nav->load(p);
        if (nav->ground(&p, level) && p.z > here.z - level && p.z < here.z + level) to = p, found = true;
      }
    if (!found) return lift ? "no landing level with the lift here" : "no ground within 72 yd";
  }
  mover_.alight(to);
  WB_INFO("char", "%s: off the transport at %.1f %.1f %.1f", name().c_str(), to.x, to.y, to.z);
  return "";
}

Vec3 Character::self_position() {
  if (mover_.placed()) return mover_.position();
  return {self_.x, self_.y, self_.z};
}

// Our own create block carries the position and speeds the server holds for
// us; the mover starts from exactly that.
void Character::place_self_from_world() {
  const Entity* me = world_.find(self_.guid);
  if (!me || !me->has_position) return;
  mover_.place(self_.guid, me->position, me->orientation);
  for (size_t i = 0; i < kSpeedCount; ++i)
    if (me->speeds[i] > 0) mover_.set_speed(static_cast<Speed>(i), me->speeds[i]);
  mover_placed_ = true;
}

std::string Character::go_to(const Vec3& goal, bool dry_run) {
  if (state_ != State::in_world || !mover_.placed()) return "not in world\n";
  Vec3 from = mover_.position();
  NavMap* nav = nav_map(config_.nav_dir, self_.map);
  if (dry_run || !nav) {
    // A dry run is a person asking: it plans here and now, and may block.
    NavMap::Path path;
    std::string error;
    bool ok = true;
    if (nav) ok = find_path_timed(nav, from, goal, &path, &error);
    else path.points = {from, goal}, path.length = distance(from, goal);
    if (!ok) return "no path: " + error + "\n";
    if (!dry_run) {
      cancel_route();
      float seconds = path.length / mover_.speed(kRun);
      std::string summary = strf("%zu waypoints, %.1f yd, about %.0f s (no navigation data: straight line)\n",
                                 path.points.size(), path.length, seconds);
      last_move_ = "moving";
      if (!mover_.follow(std::move(path.points))) return mover_.held() ? "not moving: the server is moving us\n" : "not moving: unusable path\n";
      return "moving: " + summary;
    }
    return strf("path: %zu waypoints, %.1f yd, about %.0f s%s\n", path.points.size(), path.length,
                path.length / mover_.speed(kRun),
                !nav ? " (no navigation data: straight line)"
                     : path.partial ? " (partial: ends at the closest reachable point)" : "");
  }
  if (route_ticket_ && route_kind_ == kRouteGoto && distance(route_goal_, goal) < 0.5f)
    return "planning: this route is already being worked out\n";
  route_reply_.clear();
  plan_route(from, goal, kRouteGoto, [this](bool ok, NavMap::Path& path, const std::string& error) {
    route_reply_ = finish_goto(ok, path, error);
  });
  if (route_ticket_) return "planning: the route is being worked out off the loop; moving when it is ready\n";
  return std::move(route_reply_);
}

std::string Character::finish_goto(bool ok, NavMap::Path& path, const std::string& error) {
  if (state_ != State::in_world || !mover_.placed()) return "not in world\n";
  if (!ok) {
    last_move_ = "no path: " + error;
    return "no path: " + error + "\n";
  }
  std::string note = path.partial ? " (partial: ends at the closest reachable point)" : "";
  if (mover_.rooted()) note += " (rooted: will start when released)";
  std::string summary = strf("%zu waypoints, %.1f yd, about %.0f s%s\n", path.points.size(), path.length,
                             path.length / mover_.speed(kRun), note.c_str());
  last_move_ = "moving";
  if (!mover_.follow(std::move(path.points))) return mover_.held() ? "not moving: the server is moving us\n" : "not moving: unusable path\n";
  return "moving: " + summary;
}

// A plan this long is worth knowing by its place: the totals alone do not say where it was.
constexpr uint64_t kSlowPlanUs = 200'000;

static void log_slow_plan(const std::string& who, uint32_t map, const Vec3& a, const Vec3& b, uint64_t us, bool ok,
                          const NavMap::Path& path, const std::string& error, const char* how) {
  if (us < kSlowPlanUs) return;
  WB_INFO(who, "slow plan: %llu ms, map %u, (%.1f %.1f %.1f) to (%.1f %.1f %.1f), %s, %zu points, %.0f yd, %s",
          static_cast<unsigned long long>(us / 1000), map, a.x, a.y, a.z, b.x, b.y, b.z,
          !ok ? error.c_str() : path.partial ? "partial" : "whole", path.points.size(), path.length, how);
}

void Character::plan_route(const Vec3& from, const Vec3& goal, uint8_t kind, RouteThen then) {
  cancel_route();
  route_goal_ = goal;
  route_kind_ = kind;
  auto late = std::make_shared<bool>(false);
  uint64_t ticket = Router::get().plan(
      loop_, config_.nav_dir, self_.map, from, goal,
      [this, late, from, goal, map = self_.map, then = std::move(then)](bool ok, NavMap::Path& path, const std::string& error,
                                                                        uint64_t us) {
        route_ticket_ = 0;
        ++path_queries_;
        path_last_us_ = us;
        path_total_us_ += us;
        if (us > path_max_us_) path_max_us_ = us;
        log_slow_plan(name(), map, from, goal, us, ok, path, error, *late ? "off the loop" : "answered at once");
        if (Loop::clock_ms() < trace_moves_until_ms_) {
          Vec3 at = mover_.placed() ? mover_.position() : Vec3{};
          std::string way;
          for (size_t i = 0; i < path.points.size() && i < 6; ++i)
            way += strf(" (%.1f %.1f %.1f)", path.points[i].x, path.points[i].y, path.points[i].z);
          WB_INFO(name(), "trace: %s route to (%.1f %.1f %.1f), we are at (%.1f %.1f %.1f): %s, %zu points, %.1f yd%s%s:%s",
                  route_kind_ == kRouteApproach ? "approach" : "goto", route_goal_.x, route_goal_.y, route_goal_.z, at.x, at.y,
                  at.z, ok ? "ok" : error.c_str(), path.points.size(), path.length, path.partial ? ", partial" : "",
                  *late ? ", planned off the loop" : "", way.c_str());
        }
        if (*late) {
          ++routes_late_;
          // We may have walked on along the old route meanwhile: start from here.
          if (ok && !path.points.empty() && mover_.placed()) {
            Vec3 now_at = mover_.position();
            float moved = distance(path.points[0], now_at);
            if (moved > 3.0f) trail(now_at, strf("late route, %.0f yd from its start", moved));
            path.points[0] = now_at;
          }
        }
        if (ok) route_shut_in(path);
        if (ok) route_way_off(&path);
        then(ok, path, error);
      },
      1000,
      // A lane of its own, 0.4 to 2.5 yards to one side or the other, so a crowd does not run one line.
      (0.4f + static_cast<float>((self_.guid * 2654435761ull >> 7) % 22) * 0.1f) *
          ((self_.guid * 2654435761ull >> 13) & 1 ? 1.0f : -1.0f),
      avoid_);
  route_ticket_ = ticket;
  if (ticket) *late = true;
}

void Character::trail(const Vec3& at, const std::string& what) {
  uint64_t now = Loop::clock_ms();
  if (what.empty() && !trail_.empty() && now - trail_.back().ms < 1000) return;
  trail_.push_back({now, at, what});
  if (trail_.size() > 60) trail_.pop_front();
}

// A route of no length to a far goal: the ground we stand on joins nothing (Vensyn, Ruins of Ahn'Qiraj, 24 Dec 2026:
// in a gap under a building, with no way in or out on foot). Says once in ten minutes how we came to be here.
void Character::route_shut_in(const NavMap::Path& path) {
  if (!path.partial || path.length > 1.0f || path.points.empty() || !mover_.placed()) return;
  Vec3 at = mover_.position();
  if (distance(at, route_goal_) < 15.0f) return;
  uint64_t now = Loop::clock_ms();
  if (trail_said_ms_ && now - trail_said_ms_ < 600000) return;
  trail_said_ms_ = now;
  std::string way;
  // Newest first: a log line is cut at its end, and what matters is the last steps before this.
  for (auto t = trail_.rbegin(); t != trail_.rend(); ++t)
    way += strf(" %.0fs(%.1f %.1f %.1f)%s%s", static_cast<double>(now - t->ms) / 1000.0, t->at.x, t->at.y, t->at.z,
                t->what.empty() ? "" : " ", t->what.c_str());
  WB_INFO(name(), "shut in on map %u at (%.1f %.1f %.1f): no way to (%.1f %.1f %.1f); trail, newest first, seconds ago:%s", self_.map,
          at.x, at.y, at.z, route_goal_.x, route_goal_.y, route_goal_.z, way.c_str());
}

bool Character::route_way_off(NavMap::Path* path) {
  if (!path->partial || path->points.empty() || !mover_.placed() || config_.nav_dir.empty()) return false;
  Vec3 at = mover_.position();
  if (distance(at, route_goal_) < 15.0f) return false;
  uint64_t now = Loop::clock_ms();
  // Thrown here by the server within the last minute and a half (a knockback, a pull, a set-down)? Then a wall in
  // the way is one it threw us through: General Rajaxx's Thundercrash put ten raiders inside the shell of his
  // building, walls a yard off on every side and no way out on the mesh (24 Dec 2026). Back out the same way.
  bool thrown = false;
  for (const Trail& t : trail_)
    if (now - t.ms < 90000 && (t.what.find("knocked") != std::string::npos || t.what.find("placed") != std::string::npos ||
                               t.what.find("carried") != std::string::npos))
      thrown = true;
  // Otherwise only one with no step to take; thrown, also one whose every step ends far from the goal.
  if (path->length > 1.0f && !(thrown && distance(path->points.back(), route_goal_) > 15.0f)) return false;
  // Up to 48 routes, and one that finds no way is the dearest there is: sought through in one go, for a goal nobody
  // can walk to (somebody on a platform overhead), it kept a program of fifty characters standing for one to five
  // seconds, every four seconds (25 Dec 2026). So a little at a time, on from where the last turn ended, and a place
  // tried through in vain is not tried again for that goal for five minutes.
  bool same = distance(at, way_off_at_) < 2.0f && distance(route_goal_, way_off_goal_) < 5.0f;
  if (same && way_off_none_ms_ && now - way_off_none_ms_ < 300000) return false;
  if (way_off_ms_ && now - way_off_ms_ < (same && way_off_next_ ? 500u : 4000u)) return false;
  way_off_ms_ = now;
  if (!same || way_off_none_ms_) way_off_at_ = at, way_off_goal_ = route_goal_, way_off_next_ = 0, way_off_none_ms_ = 0;
  NavMap* nav = nav_map(config_.nav_dir, self_.map);
  if (!nav) return false;
  // As a person would: look round for ground close by that can be seen from here, not above us, no deeper than a
  // drop one survives, from which the way goes on; the nearest first, and towards the goal before away from it.
  float towards = std::atan2(route_goal_.y - at.y, route_goal_.x - at.x);
  int place = -1;
  for (int blind = 0; blind <= (thrown ? 1 : 0); ++blind)
  for (float out : {3.0f, 5.0f, 8.0f, 11.0f, 14.0f, 18.0f}) {
    for (int i = 0; i < 8; ++i) {
      if (++place < way_off_next_) continue;
      if (Loop::clock_ms() - now > 40) {
        way_off_next_ = place;
        return false;
      }
      float angle = towards + static_cast<float>((i + 1) / 2) * (i % 2 ? 0.785f : -0.785f);
      for (float down : {0.0f, 6.0f, 12.0f}) {
        Vec3 q{at.x + out * std::cos(angle), at.y + out * std::sin(angle), at.z - down};
        if (!nav->ground(&q, 4.0f) || q.z > at.z + 1.5f || q.z < at.z - 16.0f) continue;
        if (std::hypot(q.x - at.x, q.y - at.y) < 2.0f) continue;
        float from[3] = {at.x, at.y, at.z + 1.6f}, to[3] = {q.x, q.y, q.z + 1.6f};
        bool known = false;
        if (!blind && (!sight(config_.nav_dir + "/..", self_.map, from, to, &known) || !known)) continue;
        NavMap::Path on;
        std::string why;
        if (!nav->find_path(q, route_goal_, &on, &why, 0, nullptr, false) || on.partial || on.points.empty()) continue;
        WB_INFO(name(), "shut in at (%.1f %.1f %.1f): a way off%s, %.1f yd to (%.1f %.1f %.1f), %.1f down, and on from there",
                at.x, at.y, at.z, blind ? ", back through what we were thrown through" : "", out, q.x, q.y, q.z, at.z - q.z);
        trail(at, "way off");
        on.points.insert(on.points.begin(), at);
        on.length += distance(at, q);
        *path = std::move(on);
        way_off_next_ = 0;
        return true;
      }
    }
  }
  way_off_none_ms_ = now;
  return false;
}

std::string Character::step_to(const Vec3& goal) {
  if (!mover_.placed()) return "not moving: not placed yet\n";
  Vec3 at = mover_.position();
  float far = distance(at, goal);
  if (far > 25.0f) return strf("not moving: a step is 25 yd at most, that is %.0f\n", far);
  if (far < 0.5f) return "not moving: already there\n";
  if (goal.z > at.z + 10.0f) return "not moving: that is more than 10 yd up\n";
  float from[3] = {at.x, at.y, at.z + 1.6f}, to[3] = {goal.x, goal.y, goal.z + 1.6f};
  bool known = false;
  SightInfo info;
  if (!config_.nav_dir.empty() && !sight(config_.nav_dir + "/..", self_.map, from, to, &known, &info) && known)
    return strf("not moving: %s is in the way, %.1f yd along\n", info.model.c_str(), info.at);
  cancel_route();
  end_chase();
  trail(at, "plain step");
  last_move_ = "moving";
  WB_INFO(name(), "plain step from (%.1f %.1f %.1f) to (%.1f %.1f %.1f), %.1f yd", at.x, at.y, at.z, goal.x, goal.y, goal.z, far);
  if (!mover_.follow_free({at, goal})) return mover_.held() ? "not moving: the server is moving us\n" : "not moving: unusable line\n";
  return strf("moving: a plain step, %.1f yd\n", far);
}

// wb.jump: over a gap or onto a ledge a player jumps and the walking map has no link for.
std::string Character::jump_to(const Vec3& goal) {
  if (!mover_.placed()) return "not jumping: not placed yet\n";
  Vec3 at = mover_.position();
  float from[3] = {at.x, at.y, at.z + 1.6f}, to[3] = {goal.x, goal.y, goal.z + 1.6f};
  bool known = false;
  SightInfo info;
  if (!config_.nav_dir.empty() && !sight(config_.nav_dir + "/..", self_.map, from, to, &known, &info) && known)
    return strf("not jumping: %s is in the way, %.1f yd along\n", info.model.c_str(), info.at);
  cancel_route();
  end_chase();
  std::string why = mover_.jump(goal);
  if (!why.empty()) return "not jumping: " + why + "\n";
  trail(at, "jump");
  last_move_ = "jumping";
  WB_INFO(name(), "jump from (%.1f %.1f %.1f) to (%.1f %.1f %.1f), %.1f yd", at.x, at.y, at.z, goal.x, goal.y, goal.z, distance(at, goal));
  return strf("jumping: %.1f yd\n", distance(at, goal));
}

void Character::cancel_route() {
  if (route_ticket_) Router::get().cancel(route_ticket_);
  route_ticket_ = 0;
}

void Character::halt(const std::string& why) {
  if (Loop::clock_ms() < trace_moves_until_ms_ && mover_.placed()) {
    Vec3 at = mover_.position();
    WB_INFO(name(), "trace: halt (%s) at (%.1f %.1f %.1f)", why.c_str(), at.x, at.y, at.z);
  }
  cancel_route();
  mover_.stop(why);
}

int Character::sight_to(uint64_t guid, const Vec3* at, SightInfo* info) {
  SightInfo local;
  SightInfo& out = info ? *info : local;
  out = SightInfo{};
  auto unknown = [&](const char* why) {
    out.why = why;
    return -1;
  };
  if (config_.nav_dir.empty()) return unknown("no navigation data (set nav_dir)");
  if (!mover_.placed()) return unknown("not in the world");
  bool known = false;
  // A body as the server measures it; false when the DBC files that say how tall are missing.
  auto body = [&](const Entity* e, Vec3 p, SightBody* b) {
    *b = SightBody{e && e->type == ObjectType::player, p.x, p.y, p.z, 0, 0};
    if (!e || !e->is_unit()) return true;
    bool sure = false;
    b->height = collision_height(config_.dbc_dir, e->u32(field::UNIT_NATIVE_DISPLAY_ID), e->u32(field::UNIT_MOUNT_DISPLAY_ID),
                                 e->f32(field::OBJECT_SCALE_X), &sure);
    b->reach = e->f32(field::UNIT_COMBAT_REACH);
    return sure;
  };
  SightBody us, them;
  const Entity* me = world_.find(self_.guid);
  if (!me) return unknown("not in the world");
  if (!body(me, mover_.position(), &us)) return unknown("no CreatureDisplayInfo.dbc and CreatureModelData.dbc (dbc_dir)");
  us.player = true;
  float from[3], to[3];
  if (at) {
    sight_line(us, at->x, at->y, at->z, from, to);
  } else {
    const Entity* e = world_.find(guid);
    if (!e || !e->has_position) return unknown("not in view");
    if (e == me) {
      out.known = true;   // The server never tests a unit against itself.
      return 1;
    }
    if (!body(e, e->position_at(Loop::clock_ms()), &them)) return unknown("no CreatureDisplayInfo.dbc and CreatureModelData.dbc (dbc_dir)");
    sight_line(us, them, from, to);
  }
  bool clear = sight(config_.nav_dir + "/..", self_.map, from, to, &known, &out);
  return known ? (clear ? 1 : 0) : -1;
}

namespace {
bool parse_guid(std::string_view text, uint64_t* guid) {
  if (text.empty()) return false;
  char* end = nullptr;
  std::string copy(text);
  *guid = strtoull(copy.c_str(), &end, 16);
  return end && *end == '\0' && *guid != 0;
}
}  // namespace

// ---------------------------------------------------------------------------
// Brain

bool Character::set_brain(const std::string& spec, std::string* error) {
  // A policy keeps the data it is given here for as long as it runs, a reload too. One handed over before the first login
  // had none, for good: after the restart of 31 Dec 2026 about a thousand read an empty spellbook.
  if (!spells_) spells_ = spell_data(config_.dbc_dir);
  talent_view_.free_points = [this] { return free_talent_points(); };
  talent_view_.wipe_cost = [this]() -> int64_t {
    if (!wipe_guid_ || std::chrono::steady_clock::now() - wipe_at_ > std::chrono::seconds(60)) return -1;
    return wipe_cost_;
  };
  talent_view_.rank = [this](const TalentInfo& t) { return talent_rank(t); };
  talent_view_.all = [this] { return spells_ ? spells_->talents(self_.cls) : std::vector<TalentInfo>{}; };
  book_view_.heard = [this](uint64_t since) {
    std::vector<Heard> out;
    for (const ChatLine& line : chat_)
      if (line.seq > since) out.push_back({line.seq, line.sender, chat_kind(line.type), line.name, line.text});
    return out;
  };
  book_view_.known = [this] {
    return std::vector<uint32_t>(caster_.known().begin(), caster_.known().end());
  };
  book_view_.known_mark = [this] {
    size_t n = caster_.known().size();
    return n ? static_cast<double>(n) + 1e6 * caster_.replaced() : 0.0;
  };
  book_view_.self_raise = [this] { return errands_.self_raise(); };
  book_view_.cooldown_ms = [this](uint32_t spell) { return caster_.cooldown_left(spell, Loop::clock_ms()); };
  book_view_.uses = [this] {
    return std::vector<std::pair<uint32_t, uint32_t>>(caster_.launches().begin(), caster_.launches().end());
  };
  book_view_.button = [this](uint32_t slot) { return slot < buttons_.size() ? buttons_[slot] : 0u; };
  book_view_.xp = [this]() -> std::pair<uint32_t, uint32_t> {
    const Entity* me = world_.find(self_.guid);
    return me ? std::make_pair(me->u32(field::PLAYER_XP), me->u32(field::PLAYER_NEXT_LEVEL_XP)) : std::make_pair(0u, 0u);
  };
  book_view_.avoid = [this](const std::vector<std::array<float, 3>>& circles) {
    avoid_.clear();
    for (size_t i = 0; i < circles.size() && i < 32; ++i)
      if (circles[i][2] > 0 && std::isfinite(circles[i][0]) && std::isfinite(circles[i][1]))
        avoid_.push_back({circles[i][0], circles[i][1], std::min(circles[i][2], 300.0f)});
  };
  // 1 with the route, 0 with *why ("planning" while the planner works), for a goal on this map.
  // Routes from a given point have a slot of their own, so asking for one does not end the other.
  book_view_.path = [this](const Vec3* from, const Vec3& goal, std::vector<Vec3>* points, float* length, bool* partial, std::string* why) {
    if (!mover_.placed() || config_.nav_dir.empty()) { *why = "no navigation data"; return false; }
    Probe& probe = from ? probe_from_ : probe_;
    bool same = distance(goal, probe.goal) < 1.0f && (!from || distance(*from, probe.from) < 1.0f) && (probe.ready || probe.ticket);
    if (!same) {
      if (probe.ticket) Router::get().cancel(probe.ticket);
      probe = Probe{};
      probe.goal = goal;
      if (from) probe.from = *from;
      probe.ticket = Router::get().plan(
          loop_, config_.nav_dir, self_.map, from ? *from : mover_.position(), goal,
          [&probe](bool ok, NavMap::Path& path, const std::string& failure, uint64_t) {
            probe.ticket = 0;
            probe.ready = true;
            probe.ok = ok;
            probe.path = std::move(path);
            probe.error = failure;
          },
          1000, 0, avoid_);
    }
    if (!probe.ready) { *why = "planning"; return false; }
    bool ok = probe.ok;
    if (ok) { *points = probe.path.points; *length = probe.path.length; *partial = probe.path.partial; }
    else *why = probe.error;
    probe.ready = false;   // Asked again, it is planned again from where we stand then.
    return ok;
  };
  caster_.data_cooldown_ms = [this](uint32_t spell) -> uint32_t {
    SpellInfo info;
    return spells_ && spells_->find(spell, &info) ? info.cooldown_ms : 0;
  };
  caster_.stance = [this](uint64_t unit, float* facing, float* angle, float* yards) {
    const Entity* it = world_.find(unit);
    if (!it || !it->has_position || !mover_.placed() || unit == self_.guid) return;
    Vec3 me = mover_.position(), at = it->position_at(Loop::clock_ms());
    *facing = mover_.orientation();
    *angle = std::atan2(at.y - me.y, at.x - me.x);
    *yards = distance(me, at);
  };
  book_view_.unfriendly = [this](uint32_t theirs) {
    const Entity* me = world_.find(self_.guid);
    // Before our own unit is known nothing can be judged: say unfriendly, so no enemy's trainer is handed out.
    if (!me || !me->u32(field::UNIT_FACTION_TEMPLATE)) return true;
    return spells_ && spells_->hostile(me->u32(field::UNIT_FACTION_TEMPLATE), theirs);
  };
  book_view_.friendly = [this](uint32_t theirs) {
    const Entity* me = world_.find(self_.guid);
    return me && spells_ && spells_->friendly(me->u32(field::UNIT_FACTION_TEMPLATE), theirs);
  };
  book_view_.pet_spells = [this] {
    const Entity* me = world_.find(self_.guid);
    return me && me->u64(field::UNIT_SUMMON) == pet_guid_ && pet_guid_ ? pet_spells_ : std::vector<std::pair<uint32_t, uint8_t>>{};
  };
  book_view_.beyond = &beyond_;
  book_view_.online = [this](const std::string& name, float max_age_s) { return online(name, max_age_s); };
  book_view_.player_name = [this](uint64_t guid) -> std::string {
    if (auto it = names_.find(guid); it != names_.end()) return it->second;
    if (conn_ && guid && !name_waiters_.count(guid)) with_name(guid, [](const std::string&) {});
    return {};
  };
  book_view_.pet = [this](int which) -> uint64_t {
    const Entity* me = world_.find(self_.guid);
    return me ? me->u64(which == 1 ? field::UNIT_CRITTER : field::UNIT_SUMMON) : 0;
  };
  book_view_.transports = [this]() {
    std::vector<TransportView> out;
    for (const Entity& e : world_.entities()) {
      TransportView t;
      if (e.path_progress_ms && transport_now(e.guid, &t)) out.push_back(std::move(t));
    }
    return out;
  };
  book_view_.board = [this](uint64_t guid, const std::vector<Vec3>& spots) { return board(guid, spots); };
  book_view_.alight = [this](const Vec3* at, const std::vector<Vec3>& by) { return alight(at, by); };
  book_view_.deck_walk = [this](const std::vector<Vec3>& spots) { return deck_walk(spots); };
  book_view_.deck = [this](Vec3* at, bool* walking) {
    if (!mover_.riding()) return false;
    *at = mover_.ride_offset(), *walking = mover_.moving();
    return true;
  };
  book_view_.deck_offset = [this](uint64_t guid, const Vec3& world, Vec3* out) {
    Vec3 at;
    float facing = 0;
    if (!transport_place(guid, &at, &facing)) return false;
    *out = to_offset(at, facing, world);
    return true;
  };
  book_view_.riding = [this]() { return mover_.riding(); };
  book_view_.vehicle = [this](int* seat) { return mover_.vehicle(seat); };
  book_view_.board_player = [this](uint64_t guid) { return board_player(guid); };
  book_view_.leave_vehicle = [this]() { return leave_vehicle(); };
  book_view_.self_field = [this](uint32_t index) {
    const Entity* me = world_.find(self_.guid);
    return me ? me->u32(static_cast<uint16_t>(index)) : 0u;
  };
  book_view_.offer = [this](int kind, uint64_t* from, std::string* who, uint32_t* seconds) {
    uint64_t now = Loop::clock_ms();
    if (kind == 0) {
      if (!rez_from_) return false;
      *from = rez_from_, *who = rez_name_, *seconds = 0;
      return true;
    }
    if (!summon_from_ || now >= summon_until_ms_) return false;
    *from = summon_from_, who->clear(), *seconds = static_cast<uint32_t>((summon_until_ms_ - now) / 1000);
    return true;
  };
  book_view_.enchant_of = [this](uint64_t guid) -> uint32_t {
    const Entity* e = world_.find(guid);
    return e ? e->u32(field::ITEM_ENCHANTMENT) : 0;
  };
  book_view_.all_items = [this]() {
    Holdings held = holdings(world_, self_.guid);
    std::vector<brain::ObsItem> out;
    out.reserve(held.items.size());
    for (int pass = 0; pass < 2; ++pass)
      for (const HeldItem& h : held.items) {
        if (h.worn() != (pass == 0)) continue;
        out.emplace_back();
        fill_item(out.back(), h);
      }
    return out;
  };
  book_view_.bank_items = [this](BookView::BankRoom* room) {
    Banked stored = banked(world_, self_.guid);
    std::vector<brain::ObsItem> out(stored.items.size());
    for (size_t i = 0; i < out.size(); ++i) fill_item(out[i], stored.items[i]);
    *room = {stored.free_slots, stored.bag_places, next_bank_place_price(stored.bag_places)};
    return out;
  };
  book_view_.trade_state = [this](uint64_t* with, int* stage, bool* they, bool* we, int* last) {
    *with = trade_with_, *stage = trade_stage_, *they = trade_they_, *we = trade_we_, *last = trade_last_;
    return trade_stage_ != 0;
  };
  book_view_.trade_side = [this](int side, TradeSide* out) {
    if (trade_stage_ != 3 || side < 0 || side > 1) return false;
    *out = trade_side_[side];
    return true;
  };
  book_view_.trade_do = [this](int verb, uint64_t arg) {
    if (!conn_ || state_ != State::in_world) return false;
    if (verb == 0) {                     // Ask a player to trade.
      if (trade_stage_ || !arg) return false;
      Writer w(8);
      w.u64(arg);
      if (!conn_->send(op::CMSG_INITIATE_TRADE, w)) return false;
      trade_with_ = arg, trade_stage_ = 2, trade_they_ = trade_we_ = false, trade_slots_ = 0;
      return true;
    }
    if (verb == 1) return trade_stage_ == 1 && conn_->send(op::CMSG_BEGIN_TRADE, Writer(0));
    if (verb == 6) {                     // The not-traded slot shows one item of ours, worn or not.
      if (trade_stage_ != 3) return false;
      Holdings held = holdings(world_, self_.guid);
      for (const HeldItem& h : held.items) {
        if (h.guid != arg && h.entry != arg) continue;
        Writer w(3);
        w.u8(6).u8(h.bag).u8(h.slot);
        if (!conn_->send(op::CMSG_SET_TRADE_ITEM, w)) return false;
        trade_we_ = false;
        return true;
      }
      return false;
    }
    if (verb == 2) {                     // The next slot of six takes one stack we hold.
      if (trade_stage_ != 3 || trade_slots_ >= 6) return false;
      Holdings held = holdings(world_, self_.guid);
      for (const HeldItem& h : held.items) {
        if (h.guid != arg && h.entry != arg) continue;
        bool placed = false;
        for (int i = 0; i < trade_slots_; ++i) placed = placed || trade_put_[i] == h.guid;
        if (placed) continue;
        Writer w(3);
        w.u8(static_cast<uint8_t>(trade_slots_)).u8(h.bag).u8(h.slot);
        if (!conn_->send(op::CMSG_SET_TRADE_ITEM, w)) return false;
        trade_put_[trade_slots_++] = h.guid;
        trade_we_ = false;
        return true;
      }
      return false;
    }
    if (verb == 5) {                     // Copper we add to our side: a price paid or a tip.
      if (trade_stage_ != 3 || arg > 0xffffffffull) return false;
      Writer w(4);
      w.u32(static_cast<uint32_t>(arg));
      if (!conn_->send(op::CMSG_SET_TRADE_GOLD, w)) return false;
      trade_we_ = false;
      return true;
    }
    if (verb == 3) {
      if (trade_stage_ != 3) return false;
      Writer w(4);
      w.u32(0);
      if (!conn_->send(op::CMSG_ACCEPT_TRADE, w)) return false;
      trade_we_ = true;
      return true;
    }
    if (verb == 4) {
      if (!trade_stage_) return false;
      conn_->send(op::CMSG_CANCEL_TRADE, Writer(0));
      trade_with_ = 0, trade_stage_ = 0, trade_they_ = trade_we_ = false, trade_slots_ = 0;
      return true;
    }
    return false;
  };
  book_view_.answer_offer = [this](int kind, bool accept) {
    uint64_t& from = kind == 0 ? rez_from_ : summon_from_;
    if (!from || state_ != State::in_world || (kind == 1 && Loop::clock_ms() >= summon_until_ms_)) return false;
    Writer w(9);
    w.u64(from).u8(accept ? 1 : 0);
    bool sent = conn_->send(kind == 0 ? op::CMSG_RESURRECT_RESPONSE : op::CMSG_SUMMON_RESPONSE, w);
    if (sent) {
      WB_INFO(name(), "%s the %s", accept ? "accepted" : "declined", kind == 0 ? "resurrection" : "summons");
      from = 0;
    }
    return sent;
  };
  book_view_.show = [this](const std::string& what, double seconds) {
    show_ = what, show_until_ms_ = Loop::clock_ms() + static_cast<uint64_t>(seconds * 1000);
  };
  book_view_.watchers = [this]() -> size_t { return spectator_.subscriber_count(); };
  book_view_.bobber = [this](Vec3* at, int64_t* bite_ago_ms) -> uint64_t {
    const Entity* line = bobber();
    if (!line) return 0;
    *at = line->position_at(Loop::clock_ms());
    *bite_ago_ms = bite_guid_ == line->guid ? static_cast<int64_t>(Loop::clock_ms() - bite_at_ms_) : -1;
    return line->guid;
  };
  book_view_.played = [this](uint32_t* total, uint32_t* level) {
    if (!played_at_ms_) return false;
    uint32_t since = state_ == State::in_world ? static_cast<uint32_t>((Loop::clock_ms() - played_at_ms_) / 1000) : 0;
    *total = played_total_ + since, *level = played_level_ + since;
    return true;
  };
  book_view_.pet_mood = [this]() -> int {
    const Entity* me = world_.find(self_.guid);
    const Entity* pet = me ? world_.find(me->u64(field::UNIT_SUMMON)) : nullptr;
    if (!pet || pet->max_power(4) == 0) return 0;       // A demon has no happiness.
    uint32_t h = pet->power(4);                         // Of 1,050,000: thirds.
    return h < 350000 ? 1 : h < 700000 ? 2 : 3;
  };
  book_view_.flying = [this] {   // UNIT_FLAG_TAXI_FLIGHT, set by the server from take-off to landing.
    const Entity* me = world_.find(self_.guid);
    return me && (me->u32(field::UNIT_FLAGS) & 0x100000u) != 0;
  };
  book_view_.mounted = [this] {
    const Entity* me = world_.find(self_.guid);
    return me && me->u32(field::UNIT_MOUNT_DISPLAY_ID) != 0;
  };
  book_view_.walking = [this] { return mover_.walking(); };
  book_view_.blows = [this](double seconds) {
    const auto& log = world_.combat_log();
    const uint64_t now = Loop::clock_ms(), back = seconds > 0 ? static_cast<uint64_t>(seconds * 1000) : 0;
    size_t from = log.size();
    while (from > 0 && log[from - 1].at_ms + back >= now) --from;
    return std::vector<CombatEvent>(log.begin() + static_cast<std::ptrdiff_t>(from), log.end());
  };
  book_view_.honor = [this](uint32_t* honor, uint32_t* arena, uint32_t* kills, uint64_t* earned) {
    const Entity* me = world_.find(self_.guid);
    if (!me) return false;
    *earned = honor_earned_;
    *honor = me->u32(field::PLAYER_HONOR), *arena = me->u32(field::PLAYER_ARENA_POINTS), *kills = me->u32(field::PLAYER_LIFETIME_KILLS);
    return true;
  };
  book_view_.swimming = [this] { return mover_.placed() && in_water(mover_.position()); };
  book_view_.water = [this](const Vec3& p, float* level, float* floor) { return liquid_at(p, level, floor); };
  book_view_.mirror = [this](int type, float* left, float* full) { return mirror_now(type, left, full); };
  book_view_.puppet = [this](Vec3* at, bool* moving) -> uint64_t {
    if (!puppet_guid_ || !puppet_.placed()) return 0;
    *at = puppet_.position();
    *moving = puppet_.moving();
    return puppet_guid_;
  };
  book_view_.outdoors = [this](const Vec3* at) {
    if (config_.nav_dir.empty() || (!at && !mover_.placed())) return -1;
    Vec3 p = at ? *at : mover_.position();
    bool known = false;
    bool out = outdoors(config_.nav_dir + "/..", config_.dbc_dir, self_.map, p.x, p.y, p.z, &known);
    return known ? (out ? 1 : 0) : -1;
  };
  book_view_.walkable = [this](Vec3* at, float radius) {
    NavMap* nav = config_.nav_dir.empty() ? nullptr : nav_map(config_.nav_dir, self_.map);
    return nav && nav->nearest(at, radius);
  };
  book_view_.sight = [this](uint64_t guid, const Vec3* at) { return sight_to(guid, at, nullptr); };
  book_view_.reaction = [this](uint64_t guid, uint32_t* what) {
    auto it = reactions_.find(guid);
    if (it == reactions_.end()) return -1.0;
    double ago = std::chrono::duration<double>(std::chrono::steady_clock::now() - it->second.second).count();
    if (ago > 60) return -1.0;
    if (what) *what = it->second.first;
    return ago;
  };
  book_view_.sight_between = [this](const Vec3& a, const Vec3& b) {
    const Entity* me = world_.find(self_.guid);
    if (config_.nav_dir.empty() || !me || !me->is_unit()) return -1;
    bool known = false;
    SightBody one{true, a.x, a.y, a.z, 0, me->f32(field::UNIT_COMBAT_REACH)}, two{true, b.x, b.y, b.z, 0, one.reach};
    one.height = two.height = collision_height(config_.dbc_dir, me->u32(field::UNIT_NATIVE_DISPLAY_ID), 0,
                                               me->f32(field::OBJECT_SCALE_X), &known);
    if (!known) return -1;
    float from[3], to[3];
    sight_line(one, two, from, to);
    bool clear = wb::sight(config_.nav_dir + "/..", self_.map, from, to, &known);
    return known ? (clear ? 1 : 0) : -1;
  };
  book_view_.channel = [this](uint64_t guid, double* left) {
    uint32_t spell = 0;
    world_.channeling(guid ? guid : self_.guid, Loop::clock_ms(), &spell, left);
    return spell;
  };
  book_view_.aura_state = [this](uint64_t guid, uint32_t* out) {
    const Entity* e = world_.find(guid ? guid : self_.guid);
    if (!e) return false;
    *out = e->u32(field::UNIT_AURA_STATE);
    return true;
  };
  book_view_.totems = [this] { return world_.totems(Loop::clock_ms()); };
  book_view_.threat = [this](uint64_t guid, BookView::Threat* out) {
    const World::Threat* t = world_.threat(guid);
    if (!t) return false;
    out->holder = t->holder;
    out->age_s = static_cast<float>(Loop::clock_ms() - t->at_ms) / 1000.0f;
    out->list = t->list;
    return true;
  };
  book_view_.objects = [this](float range) {
    std::vector<brain::ObsObject> out;
    uint64_t now = Loop::clock_ms();
    Vec3 me = mover_.position();
    float reach = std::clamp(range, 1.0f, 500.0f);
    for (const Entity& e : world_.entities()) {
      if (e.type != ObjectType::gameobject || !e.has_position) continue;
      Vec3 p = e.position_at(now);
      float d = std::hypot(p.x - me.x, p.y - me.y);
      if (d > reach) continue;
      brain::ObsObject g{};
      g.guid = e.guid;
      g.entry = e.entry();
      g.x = p.x, g.y = p.y, g.z = p.z;
      g.distance = d;
      uint32_t bytes = e.u32(field::GAMEOBJECT_BYTES_1);
      g.ready = (bytes & 0xff) == 1;
      g.type = static_cast<uint8_t>(bytes >> 8);
      g.marked = (e.u32(field::GAMEOBJECT_DYNAMIC) & 0x9) != 0;
      g.flags = static_cast<uint8_t>(e.u32(field::GAMEOBJECT_FLAGS));
      out.push_back(g);
    }
    std::sort(out.begin(), out.end(), [](const brain::ObsObject& a, const brain::ObsObject& b) { return a.distance < b.distance; });
    return out;
  };
  book_view_.foes = [this](float range) {
    std::vector<BookView::Foe> out;
    const Entity* me_entity = world_.find(self_.guid);
    uint32_t mine = me_entity ? me_entity->u32(field::UNIT_FACTION_TEMPLATE) : 0;
    uint64_t now = Loop::clock_ms();
    Vec3 me = mover_.position();
    for (const Entity* e : world_.units_near(me, std::clamp(range, 1.0f, 200.0f), now)) {
      if (e->guid == self_.guid || party_.find(e->guid)) continue;
      uint64_t target = e->target();
      bool on_group = target && (target == self_.guid || party_.find(target));
      uint32_t flags = e->u32(field::UNIT_FLAGS);
      bool player = e->type == ObjectType::player;
      bool hostile = spells_ && spells_->hostile(mine, e->u32(field::UNIT_FACTION_TEMPLATE)) &&
                     (player || (flags & (0x2u | 0x80u | 0x100u | 0x2000000u)) == 0);
      if (!hostile && !on_group) continue;
      BookView::Foe f;
      Vec3 at = e->position_at(now);
      f.guid = e->guid;
      f.target = target;
      f.entry = player ? 0 : e->entry();
      f.health = e->health();
      f.max_health = e->max_health();
      f.level = e->level();
      if (e->casting_spell && e->casting_until_ms > now) {
        f.casting_spell = e->casting_spell;
        f.cast_remaining_s = static_cast<float>(e->casting_until_ms - now) / 1000.0f;
      }
      f.x = at.x; f.y = at.y; f.z = at.z;
      f.distance = distance(me, at);
      f.is_player = player;
      f.dead = e->dead();
      f.in_combat = e->in_combat();
      f.on_group = on_group;
      f.hostile = hostile;
      out.push_back(f);
    }
    return out;
  };
  book_view_.roster = [this] {
    BookView::Roster out;
    out.in_group = party_.in_group;
    out.raid = party_.raid;
    out.subgroup = party_.subgroup;
    out.loot_method = party_.loot_method;
    out.leader = party_.leader;
    out.master_looter = party_.master_looter;
    Vec3 me = mover_.position();
    for (const PartyMember& m : party_.members) {
      BookView::Member o;
      o.guid = m.guid;
      o.name = m.name;
      o.online = m.online;
      o.subgroup = m.subgroup;
      o.flags = m.flags;
      o.zone = m.zone;
      if (const Entity* e = world_.find(m.guid)) {
        Vec3 at = e->position_at(Loop::clock_ms());
        o.in_view = o.known = o.has_position = true;
        o.unit_class = static_cast<uint8_t>(e->unit_class());
        o.power_type = e->power_type();
        o.health = e->health();
        o.max_health = e->max_health();
        o.power = e->power(o.power_type);
        o.max_power = e->max_power(o.power_type);
        o.level = e->level();
        o.dead = e->dead();
        o.x = at.x; o.y = at.y; o.z = at.z;
        o.distance = distance(me, at);
      } else if (m.has_stats) {
        o.known = true;
        o.power_type = m.power_type;
        o.health = m.health;
        o.max_health = m.max_health;
        o.power = m.power;
        o.max_power = m.max_power;
        o.level = m.level;
        o.dead = m.online && m.health == 0;
        o.has_position = m.has_position;
        o.x = m.x; o.y = m.y;
      }
      out.members.push_back(std::move(o));
    }
    return out;
  };
  book_view_.group = [this] {
    std::vector<std::pair<uint64_t, std::string>> out;
    for (const PartyMember& m : party_.members) out.emplace_back(m.guid, m.name);
    return out;
  };
  book_view_.advice = [this](brain::Advice* out, uint64_t* age) { return advisor_ && advisor_->newest(out, age); };
  book_view_.advice_waits = [this](uint64_t* age) { return advisor_ && advisor_->waits(age); };
  book_view_.advised = [this](std::string_view what) { return advisor_ && advisor_->note(what); };
  book_view_.combo = [this](uint64_t target) { return target == combo_target_ ? combo_points_ : uint8_t{0}; };
  book_view_.casts = [this](uint64_t guid, uint64_t since_ms) {
    std::vector<SeenCast> out;
    for (const CastEvent& c : world_.cast_log())
      if (c.caster == guid && c.at_ms >= since_ms && c.kind != CastEvent::failed)
        out.push_back({c.spell, c.kind == CastEvent::launched, c.cast_time_ms, c.at_ms});
    return out;
  };
  book_view_.auras = [this](uint64_t guid) {
    const Entity* e = world_.find(guid);
    return e ? e->auras : std::vector<Aura>{};
  };
  BrainContext context{&bus_, config_.runtime_dir, name(), self_.guid, spells_, &errands_, &talent_view_,
                       &book_view_};
  std::unique_ptr<Brain> next = make_brain(spec, context, error);
  if (!next && !error->empty()) return false;
  brain_ = std::move(next);
  brain_spec_ = brain_ ? spec : "none";
  loop_.cancel(brain_timer_);
  brain_timer_ = 0;
  if (brain_)
    brain_timer_ = loop_.after(config_.brain_interval_ms, [this] { brain_tick(); },
                               config_.brain_interval_ms);
  record_policy();
  WB_INFO(name(), "brain: %s", brain_spec_.c_str());
  return true;
}

// A trigger's volume with a few yards added all round.
static AreaTrigger grown(AreaTrigger t) {
  const float more = 4.0f;
  if (t.radius > 0) t.radius += more;
  else t.box_x += 2 * more, t.box_y += 2 * more, t.box_z += 2 * more;
  return t;
}

// The game client tells the server when it walks into one of the map's
// trigger volumes; captures and doorways depend on it. Told once per entry.
void Character::check_area_triggers() {
  if (!spells_ || !conn_ || state_ != State::in_world) return;
  if (triggers_map_ != self_.map) {
    triggers_ = spells_->area_triggers(self_.map);
    triggers_map_ = self_.map;
    inside_triggers_.clear();
    // A door lands us a step from the trigger that leads back out. Like a person who has just
    // come through, we do not report a trigger we arrived beside until we have walked clear of it.
    arrival_triggers_.clear();
    Vec3 landed = mover_.position();
    for (const AreaTrigger& t : triggers_)
      if (grown(t).contains(landed.x, landed.y, landed.z)) arrival_triggers_.push_back(t.id);
    arrival_ms_ = Loop::clock_ms();
  }
  if (triggers_.empty()) return;
  Vec3 at = mover_.position();
  for (const AreaTrigger& t : triggers_) {
    auto held = std::find(arrival_triggers_.begin(), arrival_triggers_.end(), t.id);
    if (held != arrival_triggers_.end()) {
      // Fifteen seconds is long enough for a stray step, and short enough that a walk straight
      // back through the door still works without first walking away.
      if (grown(t).contains(at.x, at.y, at.z) && Loop::clock_ms() - arrival_ms_ < 15000) continue;
      arrival_triggers_.erase(held);
    }
    auto it = std::find(inside_triggers_.begin(), inside_triggers_.end(), t.id);
    // A big box's faces lie along walls that hold a person back; the nav mesh lets us stand half a yard
    // into them. Shadowfang Keep's catch-the-fallen boxes threw two of a party outside that way, so
    // a big box counts only once we are two yards inside it.
    AreaTrigger test = t;
    // Big means two of its three sides over 20 yd: a catch box can be a thin slab (19 x 162 x 187 threw
    // a tank out from 0.2 yd inside its narrow face). Every side then gives two yards at each end, or
    // a fifth of itself where it is thin; the top and bottom too, since the mesh puts our feet a
    // little under the real floor (the courtyard is the lid of one, by 0.08 yd).
    int big = (test.box_x > 20) + (test.box_y > 20) + (test.box_z > 20);
    if (test.radius <= 0 && big >= 2) {
      for (float* side : {&test.box_x, &test.box_y}) *side -= std::min(4.0f, *side * 0.2f);
      // A low box (a doorway) keeps its height: our feet must still be in it. A tall one gives its
      // four yards at the top only: the lid is what the mesh puts our feet under; its floor is a real
      // floor we stand on (Ragefire Chasm's doorway, 21 yd high, has its floor 0.2 yd under ours).
      if (test.box_z > 20) test.box_z -= 4, test.z -= 2;
    }
    bool in = test.contains(at.x, at.y, at.z);
    if (in && it == inside_triggers_.end()) {
      inside_triggers_.push_back(t.id);
      Writer w(4);
      w.u32(t.id);
      conn_->send(op::CMSG_AREATRIGGER, w);
      last_trigger_id_ = t.id;
      last_trigger_ms_ = Loop::clock_ms();
      trigger_resends_ = 0;
      WB_INFO(name(), "entered area trigger %u at (%.1f, %.1f, %.1f)", t.id, at.x, at.y, at.z);
    } else if (in && t.id == last_trigger_id_ && trigger_resends_ < 4 &&
               Loop::clock_ms() - last_trigger_ms_ >= 2000) {
      // The server tests the box against the place it last heard from us, with no slack: a report sent
      // on the tick we crossed the edge can find us still outside (a ghost at 12 yd a second was left
      // standing in a door five times). A person standing in a doorway is taken through; while we
      // still stand in it and have not been moved, say so again, a few times.
      Writer w(4);
      w.u32(t.id);
      conn_->send(op::CMSG_AREATRIGGER, w);
      last_trigger_ms_ = Loop::clock_ms();
      ++trigger_resends_;
      WB_INFO(name(), "still in area trigger %u at (%.1f, %.1f, %.1f): told again (%u)", t.id, at.x, at.y, at.z,
              trigger_resends_);
    } else if (!in && it != inside_triggers_.end()) {
      inside_triggers_.erase(it);
    }
  }
}

void Character::brain_tick() {
  check_area_triggers();
  if (!brain_ || brain_paused_ || stopping_ || state_ != State::in_world || !mover_.placed()) return;
  SelfView self{self_.guid, self_.map, self_.level, self_.cls, self_.race, attacking_, attack_target_};
  auto begin = std::chrono::steady_clock::now();
  build_observation(self, world_, caster_, mover_, party_, config_.bar, ++brain_ticks_, Loop::clock_ms(),
                    &observation_, &looter_, spells_, &errands_, &beyond_);
  if (route_ticket_) observation_.moving = 1;  // A route is on its way.
  if (recorder_ || advisor_ || brain_->wants_senses()) {
    if (!senses_) senses_ = std::make_unique<brain::Senses>();
    sense_builder_.build({self_.guid, &world_, &caster_, spells_, &errands_.world_states(), combo_target_, combo_points_},
                         observation_, observation_.time_ms, senses_.get());
    brain_->sense(*senses_);
  }
  if (recorder_ || advisor_) {   // A test of the realm's walls for each unit: only for those that read it.
    for (uint32_t i = 0; i < observation_.unit_count; ++i) {
      brain::ObsUnit& u = observation_.units[i];
      int clear = u.distance <= 45 ? sight_to(u.guid, nullptr, nullptr) : -1;
      u.in_sight = clear < 0 ? 0 : clear ? 1 : 2;
    }
  }
  auto built = std::chrono::steady_clock::now();
  if (recorder_) {
    // What came of earlier ticks, then what the brain is shown now; its actions follow.
    uint64_t now = observation_.time_ms;
    recorder_->outcomes(caster_, errands_.scores(), now);
    recorder_->tick(observation_, *senses_, now);
    check_recording();
  }
  if (advisor_) advisor_->send(observation_, *senses_);   // The answer comes later; the policy never waits for it.
  {
    FromBrain mark(&action_origin_, rec::kInTick);
    brain_->decide(observation_, *this);
  }
  if (recorder_ && brain_->sources() != recorded_sources_) record_policy();   // It loaded another file.
  auto micros = [](auto from, auto to) {
    return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(to - from).count());
  };
  observe_total_us_ += micros(begin, built);
  tick_total_us_ += micros(begin, std::chrono::steady_clock::now());
}

bool Character::find_path_timed(NavMap* nav, const Vec3& from, const Vec3& to, NavMap::Path* path,
                                std::string* error) {
  auto begin = std::chrono::steady_clock::now();
  bool ok = nav->find_path(from, to, path, error);
  auto us = static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(
                                      std::chrono::steady_clock::now() - begin).count());
  ++path_queries_;
  path_last_us_ = us;
  path_total_us_ += us;
  if (us > path_max_us_) path_max_us_ = us;
  log_slow_plan(name(), self_.map, from, to, us, ok, *path, *error, "on the loop");
  return ok;
}

bool Character::attack(uint64_t guid) {
  if (state_ != State::in_world || !conn_) return false;
  Writer w(8);
  w.u64(guid);
  attack_target_ = guid;
  selected_ = guid;
  last_swing_error_.clear();
  bool selected = conn_->send(op::CMSG_SET_SELECTION, w);
  return conn_->send(op::CMSG_ATTACKSWING, w) && selected;
}

// ---------------------------------------------------------------------------
// Recording for training

// The first word, and what follows the space after it.
static std::pair<std::string_view, std::string_view> split(std::string_view s) {
  size_t space = s.find(' ');
  if (space == std::string_view::npos) return {s, {}};
  return {s.substr(0, space), s.substr(space + 1)};
}

std::string Character::policy_text() const {
  return "brain=" + brain_spec_ + "\n" + (brain_ ? brain_->status() : "") + (advisor_ ? advisor_->status() : "");
}

// brain input advice <service socket> | advice off | advice
std::string Character::advise(std::string_view service) {
  if (!service.empty()) {
    if (service != "off" && service[0] != '/') return "usage: brain input advice [<absolute socket path> | off]\n";
    std::string last = advisor_ ? advisor_->status() : "";
    advisor_ = service == "off" ? nullptr : std::make_unique<Advisor>(bus_, std::string(service));
    record_policy();
    WB_INFO(name(), "advice: %s", std::string(service).c_str());
    if (!advisor_) return "advice off\n" + last;   // The counts it ended with.
  }
  return advisor_ ? advisor_->status() : "advice=off\n";
}

void Character::record_policy() {
  if (!recorder_) return;
  recorded_sources_ = brain_ ? brain_->sources() : 0;
  recorder_->policy(policy_text(), Loop::clock_ms());
}

// record <file> [minutes] [megabytes] | record stop | record
std::string Character::record(std::string_view args) {
  uint64_t now = Loop::clock_ms();
  if (args.empty()) return recorder_ ? recorder_->status(now) : last_recording_.empty() ? "recording=no\n" : last_recording_;
  if (args == "stop") {
    if (!recorder_) return "not recording\n";
    end_recording("stopped by hand");
    return last_recording_;
  }
  auto [file, rest] = split(args);
  auto [minutes_text, megabytes_text] = split(rest);
  long minutes = minutes_text.empty() ? 30 : atol(std::string(minutes_text).c_str());
  long megabytes = megabytes_text.empty() ? 256 : atol(std::string(megabytes_text).c_str());
  if (file[0] != '/' || minutes < 1 || minutes > 360 || megabytes < 1 || megabytes > 4096)
    return "usage: record [<absolute path of a new file> [minutes 1-360, 30] [megabytes 1-4096, 256] | stop]\n";
  if (recorder_) return "already recording; `record stop` ends it\n";
  if (state_ != State::in_world) return "not in world\n";
  std::string header = strf(
      "contract=%u\nobservation_bytes=%zu\nsenses_version=%u\nsenses_bytes=%zu\naction_bytes=%zu\ncharacter=%s\n"
      "guid=%llu\nclass=%u\nrace=%u\nlevel=%u\nmap=%u\nmono_ms=%llu\nwall_ms=%llu\ninterval_ms=%u\n",
      brain::kVersion, sizeof(brain::Observation), brain::kSensesVersion, sizeof(brain::Senses), sizeof(brain::Action),
      name().c_str(), static_cast<unsigned long long>(self_.guid), self_.cls, self_.race, self_.level, self_.map,
      static_cast<unsigned long long>(now),
      static_cast<unsigned long long>(std::chrono::duration_cast<std::chrono::milliseconds>(
                                          std::chrono::system_clock::now().time_since_epoch()).count()),
      static_cast<unsigned>(config_.brain_interval_ms));
  std::string error;
  TrainingRecorder::Limits limits{static_cast<uint64_t>(minutes) * 60000, static_cast<uint64_t>(megabytes) << 20};
  recorder_ = TrainingRecorder::open(std::string(file), limits, self_.guid, world_, header, &spectator_, now, &error);
  if (!recorder_) return "failed: " + error + "\n";
  activity_.set_next(recorder_.get());
  record_policy();
  WB_INFO(name(), "recording to %s", std::string(file).c_str());
  return recorder_->status(now);
}

// Lets go of a recording that is over: by its limits, or because writing failed.
void Character::check_recording() {
  if (recorder_ && !recorder_->check(Loop::clock_ms())) end_recording("");
}

void Character::end_recording(const std::string& why) {
  if (!recorder_) return;
  recorder_->stop(why, Loop::clock_ms());   // Keeps its own reason when it has already ended.
  last_recording_ = recorder_->status(Loop::clock_ms());
  activity_.set_next(&spectator_);
  recorder_.reset();
}

uint64_t Character::act(const brain::Action& a, std::string* why) {
  if (!recorder_) return carry_out(a, why);
  std::string scratch;
  std::string& reason = why ? *why : scratch;
  uint64_t result = carry_out(a, &reason);
  recorder_->action(a, result, action_origin_, reason, Loop::clock_ms());
  return result;
}

uint64_t Character::carry_out(const brain::Action& a, std::string* why) {
  std::string scratch;
  std::string& reason = why ? *why : scratch;
  ++brain_actions_;
  auto refused = [&](const std::string& text) -> uint64_t {
    reason = text;
    while (!reason.empty() && reason.back() == '\n') reason.pop_back();
    ++brain_refused_;
    brain_last_refusal_ = reason;
    return 0;
  };
  if (state_ != State::in_world || !mover_.placed()) return refused("not in world");
  switch (a.kind) {
    case brain::kNone: return 1;
    case brain::kSwimTo: {
      std::string out = swim_to({a.x, a.y, a.z});
      return out.compare(0, 8, "swimming") == 0 ? 1 : refused(out);
    }
    case brain::kMoveTo: {
      if (a.flags & 2) {   // wb.jump: a player's jump.
        std::string out = jump_to({a.x, a.y, a.z});
        return out.compare(0, 7, "jumping") == 0 ? 1 : refused(out);
      }
      if (a.flags & 1) {   // wb.step: a plain step, without the mesh.
        std::string out = step_to({a.x, a.y, a.z});
        return out.compare(0, 6, "moving") == 0 ? 1 : refused(out);
      }
      end_chase();
      std::string out = go_to({a.x, a.y, a.z}, false);
      // A route being worked out off the loop is a yes, not a refusal: the walk begins when it is ready (result 2,
      // against 1 for a walk begun at once). Residents fleeing, 23 Dec 2026: half their runs were logged "no way
      // to run" because the policy read this answer as a no and stood to fight.
      if (out.compare(0, 8, "planning") == 0) return 2;
      return out.compare(0, 6, "moving") == 0 ? 1 : refused(out);
    }
    case brain::kApproach: {
      std::string out = approach(a.guid, a.param);
      return out[0] == 'a' ? 1 : refused(out);  // "approaching" or "already within range".
    }
    case brain::kPuppetMove: {
      if (!puppet_guid_ || !puppet_.placed()) return refused("no creature is under our control");
      NavMap* nav = nav_map(config_.nav_dir, self_.map);
      if (!nav) return refused("no navigation data");
      NavMap::Path path;
      std::string error;
      if (!nav->find_path(puppet_.position(), {a.x, a.y, a.z}, &path, &error)) return refused("no path: " + error);
      if (!path.points.empty()) path.points[0] = puppet_.position();
      return puppet_.follow(std::move(path.points)) ? 1 : refused("the creature cannot move now");
    }
    case brain::kPuppetStop:
      if (!puppet_guid_) return refused("no creature is under our control");
      puppet_.stop();
      return 1;
    case brain::kStop:
      end_chase();
      if (mover_.moving() || route_ticket_) halt();
      return 1;
    case brain::kFace: mover_.face(a.param); return 1;
    case brain::kFaceUnit: {
      const Entity* e = world_.find(a.guid);
      if (!e || !e->has_position) return refused("no such unit in view");
      Vec3 me = mover_.position(), it = e->position_at(Loop::clock_ms());
      mover_.face(std::atan2(it.y - me.y, it.x - me.x));
      return 1;
    }
    case brain::kCast: {
      // A press is a command: it is sent whatever the cooldown, range or power.
      SpellTarget target;
      if (a.flags & brain::kActionTradeTarget) {   // The server holds it until both accept, and takes our acceptance back.
        target.trade_slot = true;
        trade_we_ = false;
        return caster_.press(a.spell, target, Loop::clock_ms(), a.tag);
      }
      target.unit = a.guid;
      // Like the game client, target what we cast at: teammates see whom we are on.
      if (a.guid && a.guid != self_.guid && a.guid != selected_ && (a.guid >> 48) != 0x4000 &&
          !(a.flags & brain::kActionGroundTarget)) {
        Writer w(8);
        w.u64(a.guid);
        if (conn_->send(op::CMSG_SET_SELECTION, w)) selected_ = a.guid;
      }
      if (a.flags & brain::kActionGroundTarget) {
        target.has_destination = true;
        target.destination = {a.x, a.y, a.z};
      }
      return caster_.press(a.spell, target, Loop::clock_ms(), a.tag);
    }
    case brain::kCancelCast: return caster_.cancel(a.spell) ? 1 : refused("no connection");
    case brain::kAttack: return attack(a.guid) ? 1 : refused("no connection");
    case brain::kStopAttack: return conn_->send(op::CMSG_ATTACKSTOP) ? 1 : refused("no connection");
    case brain::kAcceptInvite: {
      if (party_.invite_from.empty()) return refused("no pending invitation");
      Writer w(4);
      w.u32(0);
      party_.invite_from.clear();
      return conn_->send(op::CMSG_GROUP_ACCEPT, w) ? 1 : refused("no connection");
    }
    case brain::kDeclineInvite:
      // Sent also when we know of none: the server may hold one we do not know.
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      party_.invite_from.clear();
      return conn_->send(op::CMSG_GROUP_DECLINE) ? 1 : refused("no connection");
    case brain::kLoot: return open_loot(a.guid);
    case brain::kUseItem: {
      Vec3 ground{a.x, a.y, a.z};
      uint64_t press = use_item(a.guid, a.target, &reason, a.flags & brain::kActionGroundTarget ? &ground : nullptr);
      return press ? press : refused(reason);
    }
    case brain::kUseObject: {
      if (!world_.find(a.guid)) return refused("no such object in view");
      return use_object(a.guid, nullptr);
    }
    case brain::kEquip: return errands_.equip(a.guid, Loop::clock_ms(), static_cast<int>(a.spell) - 1);
    case brain::kVendorList: return errands_.vendor_list(a.guid, Loop::clock_ms());
    case brain::kSell: return errands_.sell(a.guid, static_cast<uint32_t>(a.param > 0 ? a.param : 0), Loop::clock_ms());
    case brain::kBuy: return errands_.buy(a.spell, static_cast<uint32_t>(a.param > 1 ? a.param : 1), Loop::clock_ms());
    case brain::kRepair: return errands_.repair(a.guid, Loop::clock_ms(), a.target);
    case brain::kRelease: return errands_.release(Loop::clock_ms());
    case brain::kRaiseSelf: return errands_.raise_self(Loop::clock_ms());
    case brain::kReclaim: return errands_.reclaim(Loop::clock_ms());
    case brain::kSpiritHealer: return errands_.spirit_healer(a.guid, Loop::clock_ms());
    case brain::kSpiritQueue: return errands_.spirit_queue(a.guid, Loop::clock_ms());
    case brain::kBind: return errands_.bind(a.guid, Loop::clock_ms());
    case brain::kUnequip: return errands_.unequip(a.guid, Loop::clock_ms());
    case brain::kTaxiAsk: return errands_.taxi_ask(a.guid, Loop::clock_ms());
    case brain::kTaxiGo: return errands_.taxi_go(a.guid, a.spell, Loop::clock_ms());
    case brain::kMailList: return errands_.mail_list(a.guid, Loop::clock_ms());
    case brain::kMailTake: return errands_.mail_take(a.guid, a.spell, Loop::clock_ms());
    case brain::kMailDelete: return errands_.mail_delete(a.guid, a.spell, Loop::clock_ms());
    case brain::kMailReturn: return errands_.mail_return(a.guid, a.spell, Loop::clock_ms());
    case brain::kMailCheck: return errands_.ask_mail_time(), 1;
    case brain::kAuctionHello: return errands_.auction_hello(a.guid, Loop::clock_ms());
    case brain::kAuctionMine: return errands_.auction_mine(a.guid, Loop::clock_ms());
    case brain::kAuctionBids: return errands_.auction_bids(a.guid, Loop::clock_ms());
    case brain::kAuctionBid: return errands_.auction_bid(a.guid, a.spell, static_cast<uint32_t>(a.target), Loop::clock_ms());
    case brain::kAuctionCancel: return errands_.auction_cancel(a.guid, a.spell, Loop::clock_ms());
    case brain::kBgJoin: return errands_.bg_join(a.spell, (a.flags & 1) != 0, Loop::clock_ms());
    case brain::kBgEnter: return errands_.bg_enter(a.spell, Loop::clock_ms());
    case brain::kBgLeave: return errands_.bg_leave(a.spell, Loop::clock_ms());
    case brain::kTrainerList: return errands_.trainer_list(a.guid, Loop::clock_ms());
    case brain::kLearn: return errands_.learn(a.spell, Loop::clock_ms());
    case brain::kLearnTalent: return learn_talent(a.spell, why) ? 1 : 0;
    case brain::kSetButton: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      int slot = static_cast<int>(a.param);
      if (slot < 0 || slot >= 144) return refused("no such action-bar slot");
      uint32_t packed = a.spell ? (a.spell & 0x00ffffffu) | static_cast<uint32_t>(a.flags) << 24 : 0;
      if (buttons_[static_cast<size_t>(slot)] == packed) return 1;
      Writer w(5);
      w.u8(static_cast<uint8_t>(slot)).u32(packed);
      conn_->send(op::CMSG_SET_ACTION_BUTTON, w);
      buttons_[static_cast<size_t>(slot)] = packed;
      return 1;
    }
    case brain::kPetCommand: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      const Entity* me = world_.find(self_.guid);
      uint64_t pet = puppet_guid_ ? puppet_guid_ : me ? me->u64(field::UNIT_SUMMON) : 0;   // A creature we control has the bar.
      if (!pet) return refused("no pet is out");
      // The pet bar's own button: an action id with its kind in the top byte (7 a command, 6 a reaction).
      if (a.spell >= 100 && a.param != 0) {
        Writer w(13);
        w.u64(pet).u32(a.spell).u8(a.param > 0 ? 1 : 0);
        conn_->send(op::CMSG_PET_SPELL_AUTOCAST, w);
        for (auto& [id, state] : pet_spells_)
          if (id == a.spell && state != 0x01) state = a.param > 0 ? 0xc1 : 0x81;
        return 1;
      }
      if (a.spell >= 100) {
        Writer w(20);
        w.u64(pet).u32(a.spell | 0xc1u << 24).u64(a.guid);
        conn_->send(op::CMSG_PET_ACTION, w);
        return 1;
      }
      uint32_t button = a.spell >= 16 ? ((a.spell - 16) & 3u) | 6u << 24 : (a.spell & 3u) | 7u << 24;
      Writer w(20);
      w.u64(pet).u32(button).u64(a.spell == 2 ? a.guid : 0);
      conn_->send(op::CMSG_PET_ACTION, w);
      return 1;
    }
    case brain::kWalkMode: return mover_.walk(a.spell != 0) ? 1 : refused("the server is moving us");
    case brain::kStandState: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Writer w(4);
      w.u32(a.spell ? 1 : 0);
      conn_->send(op::CMSG_STANDSTATECHANGE, w);
      return 1;
    }
    case brain::kEmote: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      if (!brain::text_emote_token(a.spell)) return refused("no such emote");
      Writer w(16);
      w.u32(a.spell).u32(0xffffffff).u64(a.guid);
      conn_->send(op::CMSG_TEXT_EMOTE, w);
      return 1;
    }
    case brain::kDestroyItem: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Holdings held = holdings(world_, self_.guid);
      for (const HeldItem& h : held.items) {
        if (h.guid != a.guid) continue;
        uint32_t count = a.param >= 1 && a.param < static_cast<float>(h.count) ? static_cast<uint32_t>(a.param) : h.count;
        Writer w(6);
        w.u8(h.bag).u8(h.slot).u8(static_cast<uint8_t>(count > 255 ? 255 : count)).u8(0).u8(0).u8(0);
        conn_->send(op::CMSG_DESTROYITEM, w);
        return 1;
      }
      return refused("no such item held");
    }
    case brain::kSplitItem: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Holdings held = holdings(world_, self_.guid);
      const HeldItem* h = held.find(a.guid);
      if (!h) return refused("no such item held");
      if (a.param < 1 || a.param >= static_cast<float>(h->count)) return refused("count must be less than the stack");
      if (!held.has_free) return refused("no empty bag slot");
      Writer w(8);
      w.u8(h->bag).u8(h->slot).u8(held.free_bag).u8(held.free_slot).u32(static_cast<uint32_t>(a.param));
      conn_->send(op::CMSG_SPLIT_ITEM, w);
      return 1;
    }
    case brain::kDropQuest: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      const Entity* me = world_.find(self_.guid);
      for (uint8_t slot = 0; me && slot < 25; ++slot) {
        if (me->u32(field::PLAYER_QUEST_LOG + slot * 5u) != a.spell || a.spell == 0) continue;
        Writer w(1);
        w.u8(slot);
        conn_->send(op::CMSG_QUESTLOG_REMOVE_QUEST, w);
        return 1;
      }
      return refused("that quest is not in the log");
    }
    case brain::kCancelAura: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Writer w(4);
      w.u32(a.spell);
      conn_->send(op::CMSG_CANCEL_AURA, w);
      return 1;
    }
    case brain::kRoll: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Writer w;
      w.u64(a.guid).u32(a.spell).u8(static_cast<uint8_t>(a.param));
      conn_->send(op::CMSG_LOOT_ROLL, w);
      return 1;
    }
    case brain::kTalentWipe: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      if (!wipe_guid_ || std::chrono::steady_clock::now() - wipe_at_ > std::chrono::seconds(60)) return refused("no trainer has named a price");
      Writer w;
      w.u64(wipe_guid_);
      conn_->send(op::MSG_TALENT_WIPE_CONFIRM, w);
      wipe_guid_ = 0;
      return 1;
    }
    case brain::kUnlearnSkill: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Writer w;
      w.u32(a.spell);
      conn_->send(op::CMSG_UNLEARN_SKILL, w);
      return 1;
    }
    case brain::kSetPvp: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Writer w;
      w.u8(a.param != 0 ? 1 : 0);
      conn_->send(op::CMSG_TOGGLE_PVP, w);
      return 1;
    }
    case brain::kDismount: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      conn_->send(op::CMSG_CANCEL_MOUNT_AURA, Writer());
      return 1;
    }
    case brain::kSetAmmo: {
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      Writer w;
      w.u32(a.spell);
      conn_->send(op::CMSG_SET_AMMO, w);
      return 1;
    }
    case brain::kWatchSpell: {
      auto at = std::find(config_.bar.begin(), config_.bar.end(), a.spell);
      if (a.flags & 1) {
        if (at != config_.bar.end()) config_.bar.erase(at);
        return 1;
      }
      if (at != config_.bar.end()) return 1;
      if (config_.bar.size() >= static_cast<size_t>(brain::kBarSlots)) return refused("the bar is full");
      config_.bar.push_back(a.spell);
      return 1;
    }
    case brain::kQuestHello: return errands_.quest_hello(a.guid, Loop::clock_ms());
    case brain::kGossipSelect: return errands_.gossip_select(a.guid, a.spell, Loop::clock_ms());
    case brain::kQuestAccept: return errands_.quest_accept(a.guid, a.spell, Loop::clock_ms());
    case brain::kQuestTurnIn:
      return errands_.quest_turn_in(a.guid, a.spell, static_cast<uint32_t>(a.param > 0 ? a.param : 0), Loop::clock_ms());
    case brain::kResetInstances:
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      return conn_->send(op::CMSG_RESET_INSTANCES) ? 1 : refused("no connection");
    case brain::kLeaveParty:
      // Sent also when we see no group: the server may hold one we do not see,
      // with nobody else in it. It ignores this when there is none.
      if (!conn_ || state_ != State::in_world) return refused("not in the world");
      return conn_->send(op::CMSG_GROUP_DISBAND) ? 1 : refused("no connection");
    default: return refused(strf("unknown action kind %u", a.kind));
  }
}

// Asks the server for names somebody wanted, a few at a time. The cache is
// shared by every character in the process, so each name is asked for once.
void Character::names_tick() {
  if (Vec3 at = self_position(); !still_since_ms_ || distance(at, still_at_) > 0.5f)
    still_at_ = at, still_since_ms_ = Loop::clock_ms();
  check_recording();   // Also with no brain ticking or no connection.
  if (state_ != State::in_world || !conn_) return;
  auto upkeep_begin = std::chrono::steady_clock::now();
  if (errands_.bg_active() && ++score_ticks_ % 5 == 0) errands_.ask_scores();
  check_area_triggers();
  // Every player in view gets asked for by name, once: a renderer must never have to show an alias or
  // "Unknown" for somebody this character can see (Joel, 23 Dec 2026).
  int asked = 0;
  for (const Entity& e : world_.entities()) {
    if (e.type == ObjectType::unit) Names::get().creature(e.entry());
    if (e.type == ObjectType::item || e.type == ObjectType::container) Names::get().item(e.entry());
    else if (e.type == ObjectType::player && e.guid != self_.guid && asked < 8 && !names_.count(e.guid) &&
             !name_waiters_.count(e.guid)) {
      with_name(e.guid, [](const std::string&) {});
      ++asked;
    }
    // A pet's own name as well, once for each date its name has: called again or renamed, it has a new one.
    // Without a number it has no name of its own (a water elemental), and a game client does not ask either.
    else if (e.type == ObjectType::unit && e.guid >> 52 == kPetGuid && e.u32(field::UNIT_PETNUMBER)) {
      auto [it, first] = pet_asked_.emplace(e.guid, 0);
      uint32_t named = e.u32(field::UNIT_PET_NAME_TIMESTAMP);
      if (!first && it->second == named) continue;
      it->second = named;
      Writer w(12);
      w.u32(e.u32(field::UNIT_PETNUMBER)).u64(e.guid);
      conn_->send(op::CMSG_PET_NAME_QUERY, w);
    }
  }
  for (const LootAttempt& a : looter_.attempts())
    for (const LootItem& item : a.items) Names::get().item(item.item);
  for (uint32_t entry : Names::get().take_wanted_creatures(8)) {
    Writer w(12);
    w.u32(entry).u64(0);
    conn_->send(op::CMSG_CREATURE_QUERY, w);
  }
  for (uint32_t entry : Names::get().take_wanted_items(8)) {
    Writer w(4);
    w.u32(entry);
    conn_->send(op::CMSG_ITEM_QUERY_SINGLE, w);
  }
  std::vector<LoggedQuest> log = quest_log(world_, self_.guid);
  uint32_t log_mark = 0;
  for (const LoggedQuest& q : log) {
    Names::get().quest(q.id);
    log_mark = log_mark * 31 + q.id * 7 + q.complete + q.counts[0] + q.counts[1] + q.counts[2] + q.counts[3];
  }
  for (const Entity& e : world_.entities())
    if (e.type == ObjectType::gameobject) Names::get().object(e.entry());
  for (uint32_t entry : Names::get().take_wanted_objects(8)) {
    Writer w(12);
    w.u32(entry).u64(0);
    conn_->send(op::CMSG_GAMEOBJECT_QUERY, w);
  }
  if (std::vector<uint32_t> pois = Names::get().take_wanted_pois(8); !pois.empty()) {
    Writer w(4 + 4 * pois.size());
    w.u32(static_cast<uint32_t>(pois.size()));
    for (uint32_t quest : pois) w.u32(quest);
    conn_->send(op::CMSG_QUEST_POI_QUERY, w);
  }
  for (uint32_t quest : Names::get().take_wanted_quests(4)) {
    Writer w(4);
    w.u32(quest);
    conn_->send(op::CMSG_QUEST_QUERY, w);
  }
  // A ghost needs to know where its body lies.
  // Raised by a healer, the body's place from that death stayed with us, and the
  // next death, somewhere else, was shown the old one. Alive, there is no body.
  if (errands_.corpse_outlived()) errands_.forget_corpse();
  if (errands_.wants_corpse() && Loop::clock_ms() - corpse_asked_ms_ >= 5000) {
    corpse_asked_ms_ = Loop::clock_ms();
    errands_.ask_corpse();
  }
  for (const VendorItem& item : errands_.vendor().items) Names::get().item(item.entry);
  for (uint32_t entry : errands_.dialog().reward_choices) Names::get().item(entry);
  for (const Mail& m : errands_.inbox().mails)
    for (const MailItem& item : m.items) Names::get().item(item.entry);
  for (const AuctionPage* page : {&errands_.auctions(), &errands_.auctions_mine(), &errands_.auctions_bid()})
    for (const Auction& a : page->items) Names::get().item(a.entry);
  errands_.poll(Loop::clock_ms());
  // Which creatures have quest business with us changes when new ones come
  // into view or the quest log moves; ask again then, and no more often.
  uint64_t now = Loop::clock_ms(), creates = world_.stats().creates;
  if ((creates != giver_seen_creates_ || log_mark != giver_seen_log_ || !giver_asked_ms_) &&
      now - giver_asked_ms_ >= 2000) {
    giver_seen_creates_ = creates;
    giver_seen_log_ = log_mark;
    giver_asked_ms_ = now;
    errands_.ask_giver_status();
  }
  ++upkeep_runs_;
  upkeep_total_us_ += static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(
      std::chrono::steady_clock::now() - upkeep_begin).count());
}

std::string Character::spell_label(uint32_t id) const {
  std::string label = spells_ ? spells_->label(id) : "";
  return label.empty() ? strf("%u", id) : strf("%u %s", id, label.c_str());
}

std::string Character::unit_label(const Entity& e) {
  if (e.type == ObjectType::player) return "player";
  if (const CreatureName* name = Names::get().creature(e.entry())) return name->name;
  return strf("entry %u", e.entry());
}

uint64_t Character::open_loot(uint64_t guid) {
  if ((guid >> 48) == 0x4000) {   // An item's guid: the server wants its place in the bags.
    const Holdings held = holdings(world_, self_.guid);
    for (const HeldItem& h : held.items)
      if (h.guid == guid) return looter_.open_item(guid, h.bag, h.slot, Loop::clock_ms());
  }
  return looter_.open(guid, Loop::clock_ms());
}

std::string Character::loots_text() {
  looter_.expire(Loop::clock_ms());
  std::string out;
  for (const LootAttempt& a : looter_.attempts()) {
    out += strf("loot %llu of %llx: %s", static_cast<unsigned long long>(a.id),
                static_cast<unsigned long long>(a.guid), loot_stage_name(a.stage));
    if (a.stage == LootAttempt::Stage::failed) out += strf(" (server error %u)", a.error);
    if (a.gold) out += strf(", %u copper%s", a.gold, a.gold_taken ? "" : " not taken");
    for (const LootItem& item : a.items) {
      const ItemName* name = Names::get().item(item.item);
      out += strf(", %ux %s%s", item.count, name ? name->name.c_str() : strf("item %u", item.item).c_str(),
                  item.taken ? "" : strf(" (not taken, slot type %u)", item.slot_type).c_str());
    }
    if (a.inventory_errors) out += strf(", %u refused by the bags", a.inventory_errors);
    if (!a.note.empty()) out += " (" + a.note + ")";
    out += "\n";
  }
  return out.empty() ? "no loot attempts yet\n" : out;
}

std::string Character::inventory_text() {
  std::string out;
  if (const Entity* me = world_.find(self_.guid)) {
    uint32_t copper = me->u32(field::PLAYER_COINAGE);
    out += strf("money: %ug %us %uc\n", copper / 10000, copper / 100 % 100, copper % 100);
    out += strf("honor: %u points, %u arena points, %u kills\n", me->u32(field::PLAYER_HONOR),
                me->u32(field::PLAYER_ARENA_POINTS), me->u32(field::PLAYER_LIFETIME_KILLS));
  }
  Holdings held = holdings(world_, self_.guid);
  out += strf("%zu items, %u free slots\n", held.items.size(), held.free_slots);
  for (const HeldItem& h : held.items) {
    const ItemName* info = Names::get().item(h.entry);
    std::string where = h.worn() ? strf("worn %u", h.slot) : h.is_bag() ? strf("bag %u", h.slot)
                        : h.bag == 255 ? strf("pack %u", h.slot - 23) : strf("bag %u/%u", h.bag, h.slot);
    out += strf("%-10s %016llx  %ux %s (item %u)", where.c_str(), static_cast<unsigned long long>(h.guid),
                h.count, info ? info->name.c_str() : "?", h.entry);
    if (info && info->complete) {
      if (info->sell_price) out += strf(", sells %uc", info->sell_price);
      if (info->inventory_type) out += strf(", wearable (type %u, level %u)", info->inventory_type, info->required_level);
      if (info->delay_ms) out += strf(", %.1f dps", static_cast<double>(info->dps()));
      if (info->armor) out += strf(", %u armor", info->armor);
      if (info->use_spell) out += ", use: " + spell_label(info->use_spell);
    }
    if (h.max_durability) out += strf(", durability %u/%u", h.durability, h.max_durability);
    out += "\n";
  }
  return out;
}

std::string Character::bank_text() {
  if (!world_.find(self_.guid)) return "not in world\n";
  Banked stored = banked(world_, self_.guid);
  std::string out = strf("%zu items in the bank, %u free places there%s\n", stored.items.size(), stored.free_slots,
                         errands_.banker() ? "" : ", not opened yet (bank <banker guid>)");
  out += strf("%u of %u places for a bag bought", stored.bag_places, static_cast<unsigned>(kBankBagPlaces));
  if (uint32_t price = next_bank_place_price(stored.bag_places)) out += strf(", the next costs %u copper", price);
  out += "\n";
  for (const HeldItem& h : stored.items) {
    const ItemName* info = Names::get().item(h.entry);
    std::string where = h.bag != 255 ? strf("bag %u/%u", h.bag - 67, h.slot) : h.slot >= 67 ? strf("bag %u", h.slot - 67) : strf("place %u", h.slot - 39);
    out += strf("%-10s %016llx  %ux %s (item %u)\n", where.c_str(), static_cast<unsigned long long>(h.guid), h.count,
                info ? info->name.c_str() : "?", h.entry);
  }
  return out;
}

uint64_t Character::use_item(uint64_t item, uint64_t target, std::string* why, const Vec3* ground) {
  // The packet names a bag position, so the item has to be found first.
  Holdings held = holdings(world_, self_.guid);
  const HeldItem* at = held.find(item);
  if (!at) {
    *why = "not holding that item";
    return 0;
  }
  SpellTarget on;
  // An item of our own (a weapon to poison or imbue) is aimed at as an item: the caster sends an item-range
  // guid in the unit place under the item mask, so it must not be taken for a world object here.
  if ((target >> 48) == 0x4000) on.unit = target;
  else if (const Entity* e = target ? world_.find(target) : nullptr) (e->is_unit() ? on.unit : on.object) = target;
  else on.unit = target;
  if (ground) on.has_destination = true, on.destination = *ground;   // A feast, a banner, a flare: put down there.
  const ItemName* info = Names::get().item(at->entry);
  return caster_.press_item(at->bag, at->slot, item, info ? info->use_spell : 0, Loop::clock_ms(), 0, on);
}

// Uses a game object the way the game client does: a thing with a lock is
// opened by casting whichever known spell opens that kind of lock on it;
// anything else is simply clicked. Whatever it holds is taken when the
// server shows it.
uint64_t Character::use_object(uint64_t guid, std::string* how) {
  const Entity* e = world_.find(guid);
  const ObjectName* info = e ? Names::get().object(e->entry()) : nullptr;
  uint64_t now = Loop::clock_ms();
  uint32_t lock = info ? info->lock() : 0;
  if (lock && spells_) {
    for (uint32_t spell : caster_.known()) {
      SpellInfo s;
      if (!spells_->find(spell, &s) || !spells_->lock_accepts(lock, s.opens())) continue;
      SpellTarget on;
      on.object = guid;
      uint64_t press = caster_.press(spell, on, now);
      looter_.expect(guid, now, s.cast_time_ms + 5000);
      if (how) *how = strf("press %llu: %s on it", static_cast<unsigned long long>(press), spell_label(spell).c_str());
      return press;
    }
  }
  Writer w(8);
  w.u64(guid);
  if (!conn_ || !conn_->send(op::CMSG_GAMEOBJ_USE, w)) {
    if (how) *how = "no connection";
    return 0;
  }
  conn_->send(op::CMSG_GAMEOBJ_REPORT_USE, w);
  if (info && (info->type == 3 || info->type == 17)) looter_.expect(guid, now, 5000);   // A chest, or our bobber with the fish on it.
  if (how) *how = !info ? "clicked (the server has not described it yet)" : lock ? "clicked (no known spell opens its lock)" : "clicked";
  return 1;
}

std::string Character::objects_text(float yards) {
  uint64_t now = Loop::clock_ms();
  Vec3 origin = mover_.position();
  std::vector<std::pair<float, const Entity*>> found;
  for (const Entity& e : world_.entities())
    if (e.type == ObjectType::gameobject && e.has_position) {
      float d = distance(origin, e.position_at(now));
      if (d <= yards) found.push_back({d, &e});
    }
  std::sort(found.begin(), found.end());
  std::string out;
  for (auto& [d, e] : found) {
    const ObjectName* info = Names::get().object(e->entry());
    uint32_t bytes = e->u32(field::GAMEOBJECT_BYTES_1);
    out += strf("%5.1f yd  %016llx  %-28s type %-2u%s%s\n", d, static_cast<unsigned long long>(e->guid),
                info ? info->name.c_str() : strf("entry %u", e->entry()).c_str(), (bytes >> 8) & 0xff,
                (bytes & 0xff) == 1 ? "" : " in-use", (e->u32(field::GAMEOBJECT_DYNAMIC) & 0x9) ? " marked" : "");
  }
  return out.empty() ? "no objects nearby\n" : out;
}

// An item named by guid, or by entry number for whichever one is held.
bool Character::item_arg(std::string_view text, uint64_t* guid) {
  while (!text.empty() && text.front() == ' ') text.remove_prefix(1);
  size_t end = text.find(' ');
  std::string word(text.substr(0, end));
  if (word.empty()) return false;
  if (word.size() > 8) return parse_guid(word, guid);
  Holdings held = holdings(world_, self_.guid);
  const HeldItem* at = held.first_of(static_cast<uint32_t>(strtoul(word.c_str(), nullptr, 10)));
  if (!at) return false;
  *guid = at->guid;
  return true;
}

std::string Character::errands_text() {
  uint64_t now = Loop::clock_ms();
  errands_.poll(now);
  std::string out;
  for (const Errand& e : errands_.errands()) {
    out += strf("errand %llu %s", static_cast<unsigned long long>(e.id), errand_kind_name(e.kind));
    switch (e.kind) {
      case Errand::Kind::equip:
      case Errand::Kind::unequip:
      case Errand::Kind::deposit:
      case Errand::Kind::withdraw:
      case Errand::Kind::sell: {
        const ItemName* info = Names::get().item(e.arg);
        out += strf(" %s", info ? info->name.c_str() : strf("item %llx", static_cast<unsigned long long>(e.guid)).c_str());
        if (e.kind != Errand::Kind::equip && e.kind != Errand::Kind::unequip && e.count) out += strf(" x%u", e.count);
        break;
      }
      case Errand::Kind::buy: {
        const ItemName* info = Names::get().item(e.arg);
        out += strf(" %ux %s", e.count, info ? info->name.c_str() : strf("item %u", e.arg).c_str());
        break;
      }
      case Errand::Kind::quest_accept:
      case Errand::Kind::quest_turn_in: {
        const QuestInfo* info = Names::get().quest(e.arg);
        out += strf(" %u %s", e.arg, info ? info->title.c_str() : "");
        break;
      }
      case Errand::Kind::vendor_list:
        if (e.stage == Errand::Stage::done) out += strf(" (%u items)", e.count);
        break;
      case Errand::Kind::trainer_list:
        if (e.stage == Errand::Stage::done) out += strf(" (%u spells)", e.count);
        break;
      case Errand::Kind::learn:
        out += " " + spell_label(e.arg);
        break;
      case Errand::Kind::quest_hello:
        if (e.stage == Errand::Stage::done && e.note.empty()) out += strf(" (%u quests)", e.count);
        break;
      case Errand::Kind::mail_list:
        if (e.stage == Errand::Stage::done) out += strf(" (%u mails shown of %u)", e.count, e.arg);
        break;
      case Errand::Kind::mail_send:
        out += strf(" %u copper, %u items", e.arg, e.count);
        break;
      case Errand::Kind::mail_take:
        out += strf(" mail %u", e.arg);
        if (e.pending()) out += strf(" (%u answers awaited)", e.count);
        else if (e.money) out += strf(" (%u copper)", e.money);
        break;
      case Errand::Kind::mail_delete:
      case Errand::Kind::mail_return:
        out += strf(" mail %u", e.arg);
        break;
      case Errand::Kind::auction_list:
      case Errand::Kind::auction_mine:
      case Errand::Kind::auction_bids:
        if (e.stage == Errand::Stage::done) out += strf(" (%u shown of %u)", e.count, e.arg);
        break;
      case Errand::Kind::auction_sell:
        out += strf(" item %llx x%u", static_cast<unsigned long long>(e.guid), e.count);
        if (e.stage == Errand::Stage::done) out += strf(" as auction %u", e.arg);
        break;
      case Errand::Kind::auction_bid:
        out += strf(" auction %u, %u copper", e.arg, e.count);
        break;
      case Errand::Kind::auction_cancel:
        out += strf(" auction %u", e.arg);
        break;
      default:
        break;
    }
    out += strf(": %s", errand_stage_name(e.stage));
    if (e.stage == Errand::Stage::failed && e.code) out += strf(" (server code %u)", e.code);
    if (e.kind == Errand::Kind::quest_turn_in && e.stage == Errand::Stage::done)
      out += strf(", paid %u xp and %u copper", e.xp, e.money);
    if (!e.note.empty()) out += " (" + e.note + ")";
    if (e.resolved_ms) out += strf(" after %llu ms", static_cast<unsigned long long>(e.resolved_ms - e.started_ms));
    out += "\n";
  }
  return out.empty() ? "no errands yet\n" : out;
}

std::string Character::quests_text() {
  std::vector<LoggedQuest> log = quest_log(world_, self_.guid);
  if (log.empty()) return "no quests\n";
  Holdings held = holdings(world_, self_.guid);
  std::string out;
  for (const LoggedQuest& q : log) {
    const QuestInfo* info = Names::get().quest(q.id);
    out += strf("quest %u %s%s%s\n", q.id, info ? info->title.c_str() : "(not described yet)",
                q.complete ? "  [complete]" : "", q.failed ? "  [failed]" : "");
    if (!info) continue;
    for (const QuestObjective& need : info->needs) {
      if (need.kind == QuestObjective::item) {
        const ItemName* item = Names::get().item(need.target);
        out += strf("  item %s: %u/%u\n", item ? item->name.c_str() : strf("%u", need.target).c_str(),
                    held.count_of(need.target), need.count);
      } else {
        const CreatureName* c = need.kind == QuestObjective::creature ? Names::get().creature(need.target) : nullptr;
        out += strf("  %s %s: %u/%u\n", need.kind == QuestObjective::creature ? "kill" : "object",
                    !need.text.empty() ? need.text.c_str() : c ? c->name.c_str() : strf("%u", need.target).c_str(),
                    q.counts[need.log_index], need.count);
      }
    }
    if (info->needs.empty()) out += "  " + info->objectives + "\n";
  }
  return out;
}

uint64_t Character::mail_send(const Letter& letter, std::string* why) {
  if (state_ != State::in_world) return why ? (*why = "not in world", 0) : 0;
  ++brain_actions_;
  return errands_.mail_send(letter.mailbox, letter.to, letter.subject, letter.body, letter.money, letter.cod,
                            letter.items, Loop::clock_ms());
}

uint64_t Character::auction_search(uint64_t npc, const AuctionQuery& query, std::string* why) {
  if (state_ != State::in_world) return why ? (*why = "not in world", 0) : 0;
  ++brain_actions_;
  return errands_.auction_list(npc, query, Loop::clock_ms());
}

uint64_t Character::auction_sell(uint64_t npc, uint64_t item, uint32_t count, uint32_t bid, uint32_t buyout,
                                 uint32_t minutes, std::string* why) {
  if (state_ != State::in_world) return why ? (*why = "not in world", 0) : 0;
  ++brain_actions_;
  return errands_.auction_sell(npc, {{item, count}}, bid, buyout, minutes, Loop::clock_ms());
}

uint32_t Character::next_bank_place_price(uint32_t bought) const {
  uint32_t copper = 0;
  return bought < kBankBagPlaces && spells_ && spells_->bank_place_price(bought + 1, &copper) ? copper : 0;
}

uint64_t Character::bank(Bank what, uint64_t guid, int slot, std::string* why) {
  if (state_ != State::in_world) return why ? (*why = "not in world", 0) : 0;
  ++brain_actions_;
  uint64_t now = Loop::clock_ms();
  switch (what) {
    case Bank::open: return errands_.bank(guid, now);
    case Bank::deposit: return errands_.deposit(guid, now);
    case Bank::withdraw: return errands_.withdraw(guid, now);
    case Bank::buy_place: return errands_.buy_bank_slot(now);
    case Bank::hang_bag: return errands_.bank_bag(guid, slot, now);
  }
  return 0;
}

std::string Character::mail_text() {
  const Inbox& in = errands_.inbox();
  const MailNotice& notice = errands_.mail_notice();
  uint64_t now = Loop::clock_ms();
  std::string out;
  if (notice.received_ms) out += strf("the server announced new mail %llu s ago\n", static_cast<unsigned long long>((now - notice.received_ms) / 1000));
  if (notice.asked_ms) out += strf("asked %llu s ago: %u unread sender(s)\n", static_cast<unsigned long long>((now - notice.asked_ms) / 1000), notice.senders);
  if (!in.at_ms) return out + "no mail list received yet (mail <mailbox guid>)\n";
  out += strf("mailbox %llx, %zu mails shown of %u, %llu s ago\n", static_cast<unsigned long long>(in.mailbox), in.mails.size(),
              in.total, static_cast<unsigned long long>((now - in.at_ms) / 1000));
  for (const Mail& m : in.mails) {
    out += strf("  mail %u type %u from %llx \"%s\": %u copper, cod %u, %.1f days left, flags 0x%x\n", m.id, m.type,
                static_cast<unsigned long long>(m.sender), m.subject.c_str(), m.money, m.cod, static_cast<double>(m.days_left), m.flags);
    if (!m.body.empty()) out += "    " + m.body.substr(0, 200) + "\n";
    for (const MailItem& item : m.items) {
      const ItemName* info = Names::get().item(item.entry);
      out += strf("    slot %u: %ux %s (item %u, guid low %u)\n", item.slot, item.count, info ? info->name.c_str() : "?",
                  item.entry, item.guid_low);
    }
  }
  return out;
}

std::string Character::auctions_text(const AuctionPage& page) {
  if (!page.at_ms) return "no such auction list received yet\n";
  std::string out = strf("auctioneer %llx, %zu shown of %u, %llu s ago\n", static_cast<unsigned long long>(page.npc), page.items.size(),
                         page.total, static_cast<unsigned long long>((Loop::clock_ms() - page.at_ms) / 1000));
  for (const Auction& a : page.items) {
    const ItemName* info = Names::get().item(a.entry);
    out += strf("  auction %u: %ux %s (item %u) owner %llx, start %u, bid %u by %llx (+%u), buyout %u, %u s left\n", a.id, a.count,
                info ? info->name.c_str() : "?", a.entry, static_cast<unsigned long long>(a.owner), a.start_bid, a.bid,
                static_cast<unsigned long long>(a.bidder), a.min_increment, a.buyout, a.time_left_ms / 1000);
  }
  return out;
}

// `mail ...`, `auctions ...` and `auction ...`.
std::string Character::post_command(std::string_view verb, std::string_view rest) {
  uint64_t now = Loop::clock_ms();
  auto asked = [&](uint64_t id) {
    const Errand& e = errands_.errands().back();
    return strf("errand %llu: %s%s\n", static_cast<unsigned long long>(id), errand_stage_name(e.stage),
                e.note.empty() ? "" : (" (" + e.note + ")").c_str());
  };
  std::vector<std::string> words;
  for (std::string_view left = rest; !left.empty();) {
    auto [word, more] = split(left);
    if (!word.empty()) words.emplace_back(word);
    left = more;
  }
  auto guid_at = [&](size_t i, uint64_t* guid) { return i < words.size() && parse_guid(words[i], guid); };
  auto number_at = [&](size_t i, uint32_t* out) {
    if (i >= words.size()) return false;
    char* end = nullptr;
    unsigned long v = strtoul(words[i].c_str(), &end, 10);
    return *out = static_cast<uint32_t>(v), end && !*end && !words[i].empty();
  };
  bool in_world = state_ == State::in_world;
  uint64_t guid = 0;
  uint32_t a = 0, b = 0, c = 0, d = 0;
  if (verb == "mail") {
    static const char* const usage =
        "usage: mail | mail <mailbox guid> | mail take|delete|return|read <mailbox guid> <mail id> | "
        "mail send <mailbox guid> <name> <copper> [item guid ...] | mail check\n";
    if (words.empty()) return mail_text();
    if (!in_world) return "not in world\n";
    if (words[0] == "check") return errands_.ask_mail_time(), "asked\n";
    if (words.size() == 1) return guid_at(0, &guid) ? asked(errands_.mail_list(guid, now)) : usage;
    if (!guid_at(1, &guid)) return usage;
    if (words[0] == "send") {
      if (words.size() < 4 || !number_at(3, &a)) return usage;
      std::vector<uint64_t> items;
      for (size_t i = 4; i < words.size(); ++i) {
        uint64_t item = 0;
        if (!item_arg(words[i], &item)) return "no such item: " + words[i] + "\n";
        items.push_back(item);
      }
      return asked(errands_.mail_send(guid, words[2], "Delivery", "", a, 0, items, now));
    }
    if (!number_at(2, &a)) return usage;
    if (words[0] == "take") return asked(errands_.mail_take(guid, a, now));
    if (words[0] == "delete") return asked(errands_.mail_delete(guid, a, now));
    if (words[0] == "return") return asked(errands_.mail_return(guid, a, now));
    if (words[0] == "read") return errands_.mail_read(guid, a) ? "sent\n" : "no connection\n";
    return usage;
  }
  if (verb == "auctions") {
    if (words.empty()) return auctions_text(errands_.auctions());
    if (!guid_at(0, &guid)) return "usage: auctions | auctions <auctioneer guid> [name text]\n";
    if (!in_world) return "not in world\n";
    AuctionQuery query;
    size_t gap = rest.find(' ', rest.find_first_not_of(' '));
    if (gap != std::string_view::npos && rest.find_first_not_of(' ', gap) != std::string_view::npos)
      query.name = std::string(rest.substr(rest.find_first_not_of(' ', gap)));
    return asked(errands_.auction_list(guid, query, now));
  }
  static const char* const usage =
      "usage: auction mine|bids [auctioneer guid] | auction hello <auctioneer guid> | "
      "auction sell <auctioneer guid> <item> <count> <bid> <buyout> <hours 12|24|48> | "
      "auction bid <auctioneer guid> <auction id> <copper> | auction cancel <auctioneer guid> <auction id>\n";
  if (words.empty()) return usage;
  if (words.size() == 1 && words[0] == "mine") return auctions_text(errands_.auctions_mine());
  if (words.size() == 1 && words[0] == "bids") return auctions_text(errands_.auctions_bid());
  if (!guid_at(1, &guid)) return usage;
  if (!in_world) return "not in world\n";
  if (words[0] == "mine") return asked(errands_.auction_mine(guid, now));
  if (words[0] == "bids") return asked(errands_.auction_bids(guid, now));
  if (words[0] == "hello") return asked(errands_.auction_hello(guid, now));
  if (words[0] == "sell") {
    uint64_t item = 0;
    if (words.size() < 7 || !item_arg(words[2], &item) || !number_at(3, &a) || !number_at(4, &b) || !number_at(5, &c) ||
        !number_at(6, &d))
      return usage;
    return asked(errands_.auction_sell(guid, {{item, a}}, b, c, d * 60, now));
  }
  if (words[0] == "bid" && number_at(2, &a) && number_at(3, &b)) return asked(errands_.auction_bid(guid, a, b, now));
  if (words[0] == "cancel" && number_at(2, &a)) return asked(errands_.auction_cancel(guid, a, now));
  return usage;
}

std::string Character::vendor_text() {
  const Vendor& v = errands_.vendor();
  if (!v.npc) return "no vendor list received yet (vendor <guid>)\n";
  std::string out = strf("vendor %llx, %zu items\n", static_cast<unsigned long long>(v.npc), v.items.size());
  for (const VendorItem& item : v.items) {
    const ItemName* info = Names::get().item(item.entry);
    out += strf("  %-28s item %-6u %uc", info ? info->name.c_str() : "?", item.entry, item.price);
    if (item.buy_count > 1) out += strf(" per %u", item.buy_count);
    if (item.available >= 0) out += strf(", %d left", item.available);
    if (item.extended_cost) out += ", special cost";
    out += "\n";
  }
  return out;
}

uint32_t Character::free_talent_points() const {
  const Entity* me = world_.find(self_.guid);
  return me ? me->u32(field::PLAYER_CHARACTER_POINTS1) : 0;
}

uint8_t Character::talent_rank(const TalentInfo& t) const {
  for (int k = t.max_rank; k > 0; --k)
    if (caster_.knows(t.rank_spell[k - 1])) return static_cast<uint8_t>(k);
  return 0;
}

bool Character::learn_talent(uint32_t id, std::string* why) {
  if (!conn_ || state_ != State::in_world) {
    if (why) *why = "not in the world";
    return false;
  }
  if (!spells_) {
    if (why) *why = "no game data (dbc_dir) to know the talents from";
    return false;
  }
  for (const TalentInfo& t : spells_->talents(self_.cls)) {
    if (t.id != id) continue;
    uint8_t have = talent_rank(t);
    if (have >= t.max_rank) {
      if (why) *why = "already at its top rank";
      return false;
    }
    Writer w;
    w.u32(id);
    w.u32(have);  // The rank asked for, counted from 0.
    conn_->send(op::CMSG_LEARN_TALENT, w);
    return true;
  }
  if (why) *why = "not a talent of this class";
  return false;
}

std::string Character::talents_text() {
  if (!spells_) return "no game data (set dbc_dir)\n";
  std::vector<TalentInfo> all = spells_->talents(self_.cls);
  uint32_t spent[4] = {};
  std::string_view names[4];
  for (const TalentInfo& t : all) {
    spent[t.tab & 3] += talent_rank(t);
    names[t.tab & 3] = t.tab_name;
  }
  std::string out = strf("free points %u\n", free_talent_points());
  for (int tab = 1; tab <= 3; ++tab) {
    out += strf("%.*s: %u points\n", static_cast<int>(names[tab].size()), names[tab].data(), spent[tab]);
    for (const TalentInfo& t : all) {
      if (t.tab != tab) continue;
      uint8_t have = talent_rank(t);
      SpellInfo info;
      std::string_view name = spells_->find(t.rank_spell[0], &info) ? info.name : std::string_view("?");
      out += strf("  %c %5u  row %u col %u  %u/%u  %.*s\n", have ? '*' : ' ', t.id, t.row, t.col, have, t.max_rank,
                  static_cast<int>(name.size()), name.data());
    }
  }
  return out;
}

std::string Character::trainer_text() {
  const Trainer& t = errands_.trainer();
  if (!t.npc) return "no trainer list received yet (trainer <guid>)\n";
  std::string out = strf("trainer %llx, %zu spells\n", static_cast<unsigned long long>(t.npc), t.spells.size());
  static const char* const states[] = {"available", "not yet", "known"};
  for (const TrainerSpell& s : t.spells)
    out += strf("  %-9s level %-2u %6uc  %s\n", states[s.state < 3 ? s.state : 1], s.required_level, s.cost,
                spell_label(s.spell).c_str());
  return out;
}

std::string Character::dialog_text() {
  const Dialog& d = errands_.dialog();
  if (!d.npc) return "no quest giver has answered yet (quest hello <guid>)\n";
  std::string out = strf("quest giver %llx\n", static_cast<unsigned long long>(d.npc));
  for (const GossipOption& o : d.options)
    out += strf("  option %u: %s%s\n", o.index, o.text.c_str(), o.coded ? " (wants typed text)" : "");
  if (d.closed) out += "  menu closed\n";
  for (const DialogQuest& q : d.quests)
    out += strf("  quest %u %s (level %d)%s\n", q.id, q.title.c_str(), q.level, q.icon == 2 ? " on offer" : "");
  if (d.detail_quest) out += strf("  offers quest %u %s: %s\n", d.detail_quest, d.detail_title.c_str(), d.detail_objectives.c_str());
  if (d.reward_quest) {
    out += strf("  ready to pay out quest %u", d.reward_quest);
    for (size_t i = 0; i < d.reward_choices.size(); ++i) {
      const ItemName* info = Names::get().item(d.reward_choices[i]);
      out += strf("%s choice %zu: %s", i ? "," : "; ", i, info ? info->name.c_str() : strf("item %u", d.reward_choices[i]).c_str());
    }
    out += "\n";
  }
  return out;
}

bool Character::invite(std::string_view name) {
  if (state_ != State::in_world || !conn_ || name.empty() || name.size() > 48) return false;
  Writer w(name.size() + 5);
  w.cstr(name).u32(0);
  return conn_->send(op::CMSG_GROUP_INVITE, w);
}

bool Character::group_op(int op, std::string_view name, uint32_t a, uint32_t b) {
  if (state_ != State::in_world || !conn_ || !party_.in_group || name.size() > 48) return false;
  if (op == 1) {
    Writer w(1);
    return conn_->send(op::CMSG_GROUP_RAID_CONVERT, w);
  }
  if (op == 2) {
    if (name.empty() || a > 7) return false;
    Writer w(name.size() + 2);
    w.cstr(name).u8(static_cast<uint8_t>(a));
    return conn_->send(op::CMSG_GROUP_CHANGE_SUB_GROUP, w);
  }
  if (op == 3) {
    if (a > 4 || b > 6) return false;
    uint64_t master = 0;
    if (!name.empty()) {
      if (name == self_.name) master = self_.guid;
      for (const PartyMember& m : party_.members)
        if (m.name == name) master = m.guid;
      if (!master) return false;
    }
    Writer w(16);
    w.u32(a).u64(master).u32(b);
    return conn_->send(op::CMSG_LOOT_METHOD, w);
  }
  if (op == 4) {
    for (const PartyMember& m : party_.members) {
      if (m.name != name) continue;
      Writer w(8);
      w.u64(m.guid);
      return conn_->send(op::CMSG_GROUP_SET_LEADER, w);
    }
  }
  return false;
}

bool Character::on_party_packet(uint16_t opcode, ByteView body) {
  switch (opcode) {
    case op::SMSG_GROUP_INVITE:
      if (party_.apply_invite(body)) {
        WB_INFO(name(), "invited to a group by %s", party_.invite_from.c_str());
        if (brain_ && !brain_paused_ && !stopping_) {
          FromBrain mark(&action_origin_, rec::kBetweenTicks);
          brain_->on_invite(party_.invite_from, *this);
        }
      }
      return true;
    case op::SMSG_GROUP_LIST: {
      bool was = party_.in_group;
      size_t before = party_.members.size();
      if (!party_.apply_group_list(body)) {
        WB_WARN(name(), "malformed group list");
      } else if (was != party_.in_group || before != party_.members.size()) {
        WB_INFO(name(), "group: %zu other member(s)", party_.members.size());
      }
      return true;
    }
    case op::SMSG_GROUP_DESTROYED:
    case op::SMSG_GROUP_UNINVITE:
      party_.clear();
      WB_INFO(name(), "no longer in a group");
      return true;
    case op::SMSG_GROUP_SET_LEADER: {
      Reader r(body);
      std::string leader(r.cstr());
      for (const PartyMember& m : party_.members)
        if (m.name == leader) party_.leader = m.guid;
      if (leader == name()) party_.leader = self_.guid;
      return true;
    }
    case op::SMSG_PARTY_MEMBER_STATS:
    case op::SMSG_PARTY_MEMBER_STATS_FULL:
      party_.apply_member_stats(body, opcode == op::SMSG_PARTY_MEMBER_STATS_FULL);
      return true;
    case op::SMSG_PARTY_COMMAND_RESULT: {
      Reader r(body);
      uint32_t operation = r.u32();
      std::string member(r.cstr());
      uint32_t result = r.u32();
      if (r.ok() && result != 0)
        WB_INFO(name(), "group command %u on '%s' refused by the server: result %u", operation,
                member.c_str(), result);
      // "Not the leader", to one who sees no group: the server holds an
      // invitation nobody answered, or a group nobody else is in. Every other
      // invitation from us and to us is refused until it is gone. The decline
      // clears the first, the leave the second; each is ignored where it does
      // not apply. (A group we just joined is listed to us before the server
      // answers a later invitation, so this is not one.)
      constexpr uint32_t kInvite = 0, kNotLeader = 7;
      if (r.ok() && operation == kInvite && result == kNotLeader && !party_.in_group && conn_ && state_ == State::in_world) {
        WB_INFO(name(), "clearing an invitation or group the server holds for us and we do not see");
        conn_->send(op::CMSG_GROUP_DECLINE);
        conn_->send(op::CMSG_GROUP_DISBAND);
      }
      return true;
    }
    case op::SMSG_GROUP_DECLINE: return true;
    default: return false;
  }
}

std::string Character::group_text() {
  std::string out;
  if (!party_.invite_from.empty()) out += "invited_by=" + party_.invite_from + "\n";
  if (!party_.in_group) return out + "not in a group\n";
  out += strf("leader=%llx%s\n", static_cast<unsigned long long>(party_.leader),
              party_.leader == self_.guid ? " (me)" : "");
  out += strf("kind=%s subgroup=%u loot_method=%u\n", party_.raid ? "raid" : "party", static_cast<unsigned>(party_.subgroup) + 1,
              static_cast<unsigned>(party_.loot_method));
  for (const PartyMember& m : party_.members) {
    out += strf("member %s %llx %s", m.name.c_str(), static_cast<unsigned long long>(m.guid),
                m.online ? "online" : "offline");
    if (const Entity* e = world_.find(m.guid)) {
      out += strf(" hp %u/%u %.1f yd", e->health(), e->max_health(),
                  distance(mover_.position(), e->position_at(Loop::clock_ms())));
    } else if (m.has_stats) {
      out += strf(" hp %u/%u out of view", m.health, m.max_health);
    }
    out += "\n";
  }
  return out;
}

std::string Character::brain_text() {
  std::string out = strf("brain=%s\npaused=%s\ninterval_ms=%u\nticks=%llu\nactions=%llu\nnot_carried_out=%llu\n",
                         brain_spec_.c_str(), brain_paused_ ? "yes" : "no", config_.brain_interval_ms,
                         static_cast<unsigned long long>(brain_ticks_),
                         static_cast<unsigned long long>(brain_actions_),
                         static_cast<unsigned long long>(brain_refused_));
  if (!brain_last_refusal_.empty()) out += "last_not_carried_out=" + brain_last_refusal_ + "\n";
  out += strf("tick_mean_us=%llu\nobserve_mean_us=%llu\nupkeep_mean_us=%llu\n",
              static_cast<unsigned long long>(brain_ticks_ ? tick_total_us_ / brain_ticks_ : 0),
              static_cast<unsigned long long>(brain_ticks_ ? observe_total_us_ / brain_ticks_ : 0),
              static_cast<unsigned long long>(upkeep_runs_ ? upkeep_total_us_ / upkeep_runs_ : 0));
  out += strf("path_answered_late=%llu\n", static_cast<unsigned long long>(routes_late_));
  out += strf("path_queries=%llu\npath_last_us=%llu\npath_max_us=%llu\npath_mean_us=%llu\n",
              static_cast<unsigned long long>(path_queries_), static_cast<unsigned long long>(path_last_us_),
              static_cast<unsigned long long>(path_max_us_),
              static_cast<unsigned long long>(path_queries_ ? path_total_us_ / path_queries_ : 0));
  out += "bar=";
  for (uint32_t id : config_.bar) out += strf("%u ", id);
  out += "\n";
  if (brain_) out += brain_->status();
  if (advisor_) out += advisor_->status();
  return out;
}

// Auto-attack is a toggle the server confirms; these packets are its truth.
bool Character::on_melee_packet(uint16_t opcode, ByteView body) {
  Reader r(body);
  switch (opcode) {
    case op::SMSG_ATTACKSTART: {
      uint64_t attacker = r.u64(), victim = r.u64();
      if (r.ok() && attacker == self_.guid) {
        attacking_ = true;
        attack_target_ = victim;
        last_swing_error_.clear();
      }
      return true;
    }
    case op::SMSG_ATTACKSTOP: {
      uint64_t attacker = r.packed_guid();
      if (r.ok() && attacker == self_.guid) attacking_ = false;
      return true;
    }
    case op::SMSG_ATTACKSWING_NOTINRANGE: last_swing_error_ = "not in range"; return true;
    case op::SMSG_ATTACKSWING_BADFACING: last_swing_error_ = "not facing the target"; return true;
    case op::SMSG_ATTACKSWING_DEADTARGET: last_swing_error_ = "target is dead"; return true;
    case op::SMSG_ATTACKSWING_CANT_ATTACK: last_swing_error_ = "cannot attack that"; return true;
    default: return false;
  }
}

// Walks to within `stop_yards` of a unit's current position. A one-shot
// convenience: it does not chase a target that keeps moving.
std::string Character::approach(uint64_t guid, float stop_yards) {
  std::string out = approach_once(guid, stop_yards);
  if (out.compare(0, 11, "approaching") != 0 && out.compare(0, 8, "planning") != 0) {
    end_chase();
    return out;
  }
  chase_guid_ = guid;
  chase_range_ = stop_yards;
  if (!chase_timer_) chase_timer_ = loop_.after(400, [this] { chase_tick(); }, 400);
  return out;
}

void Character::end_chase() {
  chase_guid_ = 0;
  if (chase_timer_) loop_.cancel(chase_timer_);
  chase_timer_ = 0;
}

// While an approach is under way, plan again when the unit has moved away
// from where the route was heading. The timer exists only during a chase.
void Character::chase_tick() {
  const Entity* e = chase_guid_ ? world_.find(chase_guid_) : nullptr;
  if (route_ticket_ && route_kind_ == kRouteApproach) return;  // Still planning the last one.
  if (!e || !mover_.moving() || state_ != State::in_world) return end_chase();
  if (distance(e->position_at(Loop::clock_ms()), chase_goal_) < 2.0f) return;
  ++chase_replans_;
  std::string out = approach_once(chase_guid_, chase_range_);
  if (out.compare(0, 11, "approaching") != 0 && out.compare(0, 8, "planning") != 0) end_chase();
}

std::string Character::approach_once(uint64_t guid, float stop_yards) {
  const Entity* e = world_.find(guid);
  if (!e || !e->has_position) return "no such unit in view\n";
  if (state_ != State::in_world || !mover_.placed()) return "not in world\n";
  Vec3 from = mover_.position(), goal = e->position_at(Loop::clock_ms());
  // Range is judged on the real distance to the unit, never on the route.
  if (distance(from, goal) <= stop_yards + 0.5f) {
    chase_goal_ = goal;
    cancel_route();
    mover_.face(std::atan2(goal.y - from.y, goal.x - from.x));
    return "already within range; facing it\n";
  }
  if (!nav_map(config_.nav_dir, self_.map)) {
    chase_goal_ = goal;
    cancel_route();
    NavMap::Path straight;
    straight.points = {from, goal};
    return finish_approach(guid, stop_yards, goal, true, straight, "");
  }
  if (route_ticket_ && route_kind_ == kRouteApproach && route_guid_ == guid && distance(route_goal_, goal) < 2.0f)
    return "planning: this approach is already being worked out\n";
  if (no_closer_.guid == guid && Loop::clock_ms() - no_closer_.ms < 60000 && distance(no_closer_.from, from) < 1.5f &&
      distance(no_closer_.goal, goal) < 2.0f)
    return no_closer_.reply;
  chase_goal_ = goal;
  route_reply_.clear();
  plan_route(from, goal, kRouteApproach,
             [this, guid, stop_yards, goal](bool ok, NavMap::Path& path, const std::string& error) {
               route_reply_ = finish_approach(guid, stop_yards, goal, ok, path, error);
               if (route_reply_.compare(0, 18, "cannot get closer:") == 0 && mover_.placed())
                 no_closer_ = {guid, Loop::clock_ms(), mover_.position(), goal, route_reply_};
               // An answer that came later has nobody to read it: a chase that cannot go on ends here.
               if (route_reply_.compare(0, 11, "approaching") != 0 && chase_guid_ == guid) end_chase();
             });
  route_guid_ = guid;
  if (route_ticket_) return "planning: the approach is being worked out off the loop; moving when it is ready\n";
  return std::move(route_reply_);
}

std::string Character::finish_approach(uint64_t guid, float stop_yards, const Vec3& goal, bool ok,
                                       NavMap::Path& path, const std::string& error) {
  (void)guid;
  if (state_ != State::in_world || !mover_.placed()) return "not in world\n";
  if (!ok) {
    last_move_ = "no path: " + error;
    return "no path: " + error + "\n";
  }
  std::vector<Vec3> points = std::move(path.points);
  bool partial = path.partial;
  // Stop short of the unit instead of inside it. A partial route already
  // ends away from the unit, so only the remaining difference is trimmed.
  float gap = distance(points.back(), goal);
  float trim = stop_yards > gap ? stop_yards - gap : 0;
  while (points.size() >= 2 && trim > 0) {
    Vec3& last = points.back();
    const Vec3& before = points[points.size() - 2];
    float leg = distance(before, last);
    if (leg > trim) {
      float t = (leg - trim) / leg;
      last = {before.x + (last.x - before.x) * t, before.y + (last.y - before.y) * t,
              before.z + (last.z - before.z) * t};
      trim = 0;
    } else {
      trim -= leg;
      points.pop_back();
    }
  }
  float end_gap = distance(points.back(), goal);
  bool reaches = end_gap <= stop_yards + 0.5f;
  if (points.size() < 2 || distance(points.front(), points.back()) < 0.2f)
    return strf("cannot get closer: the closest reachable point is %.1f yd from it\n", end_gap);
  last_move_ = "moving";
  if (!mover_.follow(std::move(points))) return mover_.held() ? "not moving: the server is moving us\n" : "not moving: unusable path\n";
  if (!reaches || partial)
    return strf("approaching the closest reachable point: %.1f yd to go, ending %.1f yd from it\n",
                mover_.remaining_yards(), end_gap);
  return strf("approaching: %.1f yd to go\n", mover_.remaining_yards());
}

std::string Character::presses_text(size_t count) {
  uint64_t now = Loop::clock_ms();
  caster_.expire(now);
  const auto& all = caster_.presses();
  std::string out;
  for (size_t i = all.size() > count ? all.size() - count : 0; i < all.size(); ++i) {
    const Press& p = all[i];
    out += strf("press %llu %s on %llx: %s", static_cast<unsigned long long>(p.id),
                spell_label(p.spell).c_str(), static_cast<unsigned long long>(p.target.unit ? p.target.unit : p.target.object),
                stage_name(p.stage));
    if (p.stage == Press::Stage::started) out += strf(" (%u ms cast)", p.cast_time_ms);
    if (p.stage == Press::Stage::launched) out += strf(" (hit %u, missed %u%s)", p.hits, p.misses, p.miss_kind ? strf(", kind %u", p.miss_kind).c_str() : "");
    if (p.stage == Press::Stage::failed)
      out += strf(" (server reason %u %s%s)", p.fail_reason, fail_reason_name(p.fail_reason),
                  p.interrupted ? ", after it started" : "");
    if (!p.note.empty()) out += " (" + p.note + ")";
    if (!std::isnan(p.facing)) out += strf(" [pressed facing %.2f, target at %.2f, %.1f yd]", p.facing, p.angle, p.yards);
    if (!std::isnan(p.fail_facing))
      out += strf(" [refused facing %.2f, target at %.2f, %.1f yd]", p.fail_facing, p.fail_angle, p.fail_yards);
    if (p.resolved_ms) out += strf(" after %llu ms", static_cast<unsigned long long>(p.resolved_ms - p.pressed_ms));
    out += "\n";
  }
  return out.empty() ? "no presses yet\n" : out;
}

std::string Character::auras_text(uint64_t guid) {
  const Entity* e = world_.find(guid);
  if (!e) return "no such unit in view\n";
  uint64_t now = Loop::clock_ms();
  std::string out;
  for (const Aura& a : e->auras) {
    out += strf("slot %-3u %s, %s, stacks %u, caster %llx", a.slot, spell_label(a.spell).c_str(),
                a.harmful() ? "harmful" : "helpful", a.stacks, static_cast<unsigned long long>(a.caster));
    if (a.expires_ms) out += strf(" %.1f s left", a.expires_ms > now ? static_cast<double>(a.expires_ms - now) / 1000.0 : 0.0);
    out += "\n";
  }
  return out.empty() ? "no auras\n" : out;
}

std::string Character::combat_text(size_t count, size_t skip) {
  static const char* const kinds[] = {"melee", "spell", "heal"};
  const auto& log = world_.combat_log();
  uint64_t now = Loop::clock_ms();
  std::string out;
  // `skip` leaves out that many of the newest, so a long record can be read in pages that fit a reply.
  size_t end = log.size() > skip ? log.size() - skip : 0;
  for (size_t i = end > count ? end - count : 0; i < end; ++i) {
    const CombatEvent& e = log[i];
    out += strf("%5.1f s ago  %-5s %llx -> %llx  %s%samount %u%s%s\n",
                static_cast<double>(now - e.at_ms) / 1000.0, kinds[e.kind],
                static_cast<unsigned long long>(e.source), static_cast<unsigned long long>(e.target),
                e.spell ? spell_label(e.spell).c_str() : "", e.spell ? "  " : "", e.amount,
                e.over ? strf(" (over %u)", e.over).c_str() : "", e.critical ? " critical" : "");
  }
  return out.empty() ? "no combat yet\n" : out;
}

std::string Character::world_text() {
  std::string out = strf("entities=%zu\n", world_.entities().size());
  for (size_t t = 0; t < kObjectTypeCount; ++t)
    if (size_t n = world_.count(static_cast<ObjectType>(t)))
      out += strf("%s=%zu\n", object_type_name(static_cast<ObjectType>(t)), n);
  const World::Stats& s = world_.stats();
  out += strf("update_packets=%llu\nblocks=%llu\ncreates=%llu\nvalue_updates=%llu\nmoves=%llu\n"
              "destroys=%llu\ndecode_errors=%llu\n",
              static_cast<unsigned long long>(s.update_packets),
              static_cast<unsigned long long>(s.blocks), static_cast<unsigned long long>(s.creates),
              static_cast<unsigned long long>(s.value_updates),
              static_cast<unsigned long long>(s.moves), static_cast<unsigned long long>(s.destroys),
              static_cast<unsigned long long>(s.decode_errors));
  if (const Entity* me = world_.find(self_.guid))
    out += strf("self: level %u, health %u/%u, power %u/%u, fields %zu\n", me->level(),
                me->health(), me->max_health(), me->power(me->power_type()),
                me->max_power(me->power_type()), me->fields.size());
  return out;
}

std::string Character::near_text(float radius) {
  uint64_t now = Loop::clock_ms();
  Vec3 origin = self_position();
  std::string out;
  size_t shown = 0;
  for (const Entity* e : world_.units_near(origin, radius, now)) {
    if (e->guid == self_.guid) continue;
    if (++shown > 40) {
      out += "...\n";
      break;
    }
    Vec3 p = e->position_at(now);
    out += strf("%5.1f yd  %016llx  %-24s level %-2u hp %u/%u%s%s%s%s\n", distance(origin, p),
                static_cast<unsigned long long>(e->guid), unit_label(*e).c_str(), e->level(),
                e->health(), e->max_health(), e->spline.active(now) ? " moving" : "",
                e->in_combat() ? " combat" : "", e->dead() ? " dead" : "",
                (e->u32(field::UNIT_DYNAMIC_FLAGS) & field::kDynLootable) ? " lootable" : "");
    if (e->type == ObjectType::unit) {
      uint32_t npc = e->u32(field::UNIT_NPC_FLAGS);
      uint8_t quest = errands_.giver_status(e->guid);
      std::string marks = std::string(npc & 0x80 ? " vendor" : "") + (npc & 0x1000 ? " repairs" : "") +
                          (npc & 0x10 ? " trainer" : "") + (npc & 0x4000 ? " spirit-healer" : "") +
                          (quest == 8 ? " quest-offer" : quest == 10 || quest == 9 ? " quest-reward"
                           : quest == 5 ? " quest-unfinished" : quest > 1 ? strf(" quest-status-%u", quest) : "");
      if (!marks.empty()) out.insert(out.size() - 1, marks);
    }
  }
  return out.empty() ? "nothing nearby\n" : out;
}

std::string Character::ctl(std::string_view command) {
  auto [verb, rest] = split(command);
  auto sent = [](bool ok) { return std::string(ok ? "sent\n" : "not sent: not in world or bad text\n"); };

  if (verb == "status") return status_text();
  if (verb == "discover") return discover_text();
  if (verb == "trade") {     // trade [ask <player guid> | agree | put <item guid or id> | show <item guid or id> | gold <copper> | accept | cancel]: the trade window.
    std::string text(rest);
    size_t space = text.find(' ');
    std::string what = text.substr(0, space), arg = space == std::string::npos ? "" : text.substr(space + 1);
    if (what.empty()) {
      std::string out = strf("with %016llx stage %d they_accepted %d we_accepted %d slots %d last %d\n",
                  static_cast<unsigned long long>(trade_with_), trade_stage_, trade_they_, trade_we_, trade_slots_, trade_last_);
      for (int side = 0; trade_stage_ == 3 && side < 2; ++side) {
        out += strf("%s gold %u items", side ? "theirs" : "ours", trade_side_[side].gold);
        for (int i = 0; i < 7; ++i)
          if (trade_side_[side].entry[i])
            out += strf(" %ux%u%s%s", trade_side_[side].entry[i], trade_side_[side].count[i], i == 6 ? " (not traded)" : "",
                        trade_side_[side].enchant[i] ? strf(" enchant %u", trade_side_[side].enchant[i]).c_str() : "");
        if (trade_side_[side].spell) out += strf(" spell %u", trade_side_[side].spell);
        out += "\n";
      }
      return out;
    }
    int v = what == "ask" ? 0 : what == "agree" ? 1 : what == "put" ? 2 : what == "accept" ? 3 : what == "cancel" ? 4
          : what == "gold" ? 5 : what == "show" ? 6 : -1;
    if (v < 0) return "usage: trade [ask <player guid> | agree | put <item guid or id> | show <item guid or id> | gold <copper> | accept | cancel]\n";
    uint64_t n = arg.size() > 10 || v == 0 ? strtoull(arg.c_str(), nullptr, 16) : strtoull(arg.c_str(), nullptr, 10);
    if (!book_view_.trade_do) return "no brain has been attached yet: brain use none first\n";
    return book_view_.trade_do && book_view_.trade_do(v, n) ? "sent\n" : "not sent\n";
  }
  if (verb == "split") {     // split <item guid> <count>: move part of a stack into an empty bag slot.
    brain::Action act{};
    act.kind = brain::kSplitItem;
    std::string text(rest);
    act.guid = strtoull(text.c_str(), nullptr, 16);
    size_t space = text.find(' ');
    act.param = space == std::string::npos ? 0 : static_cast<float>(atof(text.c_str() + space));
    std::string why;
    return this->act(act, &why) ? "sent\n" : "not sent: " + why + "\n";
  }
  // The portrait menu's "Reset all instances": the server answers per map, or not at all when there is nothing to reset.
  if (verb == "reset_instances") {
    if (!conn_) return "not sent: no connection\n";
    conn_->send(op::CMSG_RESET_INSTANCES);
    return "sent\n";
  }
  if (verb == "emote") {   // emote <token or id> [target guid]: /cheer, /dance, /wave and the rest.
    std::string word(rest.substr(0, rest.find(' ')));
    brain::Action act{};
    act.kind = brain::kEmote;
    act.spell = brain::text_emote_id(word.c_str());
    if (!act.spell) act.spell = static_cast<uint32_t>(strtoul(word.c_str(), nullptr, 10));
    if (rest.size() > word.size()) act.guid = strtoull(std::string(rest.substr(word.size() + 1)).c_str(), nullptr, 16);
    std::string why;
    return this->act(act, &why) ? "sent\n" : "not sent: " + why + "\n";
  }
  if (verb == "destroy") {   // destroy <item guid> [count]: throw an item away for good.
    brain::Action act{};
    act.kind = brain::kDestroyItem;
    std::string text(rest);
    act.guid = strtoull(text.c_str(), nullptr, 16);
    size_t space = text.find(' ');
    act.param = space == std::string::npos ? 0 : static_cast<float>(atof(text.c_str() + space));
    std::string why;
    return this->act(act, &why) ? "sent\n" : "not sent: " + why + "\n";
  }
  if (verb == "pet") {   // pet: our pet and its own spells.
    const Entity* me = world_.find(self_.guid);
    uint64_t pet = me ? me->u64(field::UNIT_SUMMON) : 0;
    if (!pet) return "no pet\n";
    std::string out = strf("pet %llx\n", static_cast<unsigned long long>(pet));
    if (const Entity* p = world_.find(pet); p && p->max_power(4))
      out += strf("  happiness %u of %u (mood %d)\n", p->power(4), p->max_power(4),
                  book_view_.pet_mood ? book_view_.pet_mood() : 0);
    if (pet == pet_guid_)
      for (const auto& [id, state] : pet_spells_) {
        SpellInfo info;
        bool found = spells_ && spells_->find(id, &info);
        out += strf("  %u %s: %s\n", id, found ? std::string(info.name).c_str() : "?",
                    state == 0xc1 ? "autocast on" : state == 0x81 ? "autocast off" : "passive");
      }
    return out;
  }
  if (verb == "trace") {   // trace [seconds]: log every route we take and every halt, for that long (60 s).
    int seconds = rest.empty() ? 60 : atoi(std::string(rest).c_str());
    if (seconds < 0) seconds = 0;
    if (seconds > 600) seconds = 600;
    trace_moves_until_ms_ = Loop::clock_ms() + static_cast<uint64_t>(seconds) * 1000;
    return strf("tracing routes and halts for %d s\n", seconds);
  }
  if (verb == "avoid" && rest.empty()) {   // avoid: show the circles.
    std::string out = strf("avoiding %zu area(s)\n", avoid_.size());
    for (const auto& c : avoid_) out += strf("  %.1f %.1f radius %.1f\n", c.x, c.y, c.radius);
    return out;
  }
  if (verb == "avoid") {   // avoid <x y radius>... | avoid clear: circles routes go round.
    std::vector<std::array<float, 3>> circles;
    std::string text(rest);
    const char* at = text.c_str();
    float x, y, r;
    int used = 0;
    while (sscanf(at, "%f %f %f%n", &x, &y, &r, &used) == 3) {
      circles.push_back({x, y, r});
      at += used;
    }
    if (!book_view_.avoid) return "no policy is attached yet\n";
    book_view_.avoid(circles);
    return strf("avoiding %zu area(s)\n", avoid_.size());
  }
  if (verb == "self") {   // self [field index]: what the server says about our own body.
    const Entity* me = world_.find(self_.guid);
    if (!me) return "no self entity\n";
    if (!rest.empty()) {
      uint32_t i = static_cast<uint32_t>(atoi(std::string(rest).c_str()));
      return strf("field %u = 0x%08x\n", i, me->u32(i));
    }
    // 3.3.5a unit fields: 0x3b flags, 0x3c flags 2, 0x4a bytes 1 (stand state), 0x7a bytes 2; player 0x96 flags.
    Vec3 at = me->position_at(Loop::clock_ms());
    return strf("server position %.1f %.1f %.1f facing %.2f move_flags 0x%x\nunit_flags 0x%08x unit_flags2 0x%08x "
                "bytes1 0x%08x bytes2 0x%08x player_flags 0x%08x mount %u\nmover: placed %d held %d rooted %d at %.1f %.1f %.1f\n",
                at.x, at.y, at.z, me->orientation, me->move_flags, me->u32(0x3b), me->u32(0x3c), me->u32(0x4a),
                me->u32(0x7a), me->u32(field::PLAYER_FLAGS), me->u32(0x45), mover_.placed(), mover_.held(), mover_.rooted(),
                self_position().x, self_position().y, self_position().z);
  }
  if (verb == "poi") {   // poi <quest id>: the areas the server marks for a quest.
    uint32_t quest = static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10));
    const std::vector<QuestPoi>* pois = Names::get().quest_poi(quest);
    if (!pois) return "asked the server; try again\n";
    std::string out = strf("%zu areas\n", pois->size());
    for (const QuestPoi& poi : *pois) {
      out += strf("objective %d map %u area %u:", poi.objective, poi.map, poi.area);
      for (const auto& [x, y] : poi.points) out += strf(" (%d %d)", x, y);
      out += "\n";
    }
    return out;
  }
  if (verb == "sources") {   // sources <item>: what drops or holds it, from the reference index.
    const ListIndex* index = ListIndex::item_sources();
    if (!index) return "no item-source index installed (tools/loot.py)\n";
    size_t count = 0;
    const uint32_t* values = index->find(static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10)), &count);
    std::string out = strf("%zu\n", count / 2);
    for (size_t i = 0; i + 1 < count; i += 2)
      out += strf("%s %u  %.2f%%\n", values[i] & 0x80000000u ? "object" : "creature", values[i] & 0x7fffffffu,
                  values[i + 1] / 100.0);
    return out;
  }
  if (verb == "bars" && rest == "json") {   // bars json: every filled slot as [slot 0-143, type, id], for a viewer.
    std::string out = "{\"buttons\":[";   // Type is the button's high byte: 0 spell, 0x40 macro, 0x80 item.
    bool first = true;
    for (size_t slot = 0; slot < buttons_.size(); ++slot) {
      uint32_t button = buttons_[slot];
      if (!button) continue;
      out += strf("%s[%zu,%u,%u]", first ? "" : ",", slot, button >> 24, button & 0xffffff);
      first = false;
    }
    return out + "]}\n";
  }
  if (verb == "bars") {   // bars: the server-side action bars, twelve slots a row.
    std::string out;
    for (size_t slot = 0; slot < buttons_.size(); ++slot) {
      uint32_t b = buttons_[slot];
      if (!b) continue;
      SpellInfo info;
      std::string what = (b >> 24) == 0 && spells_ && spells_->find(b & 0xffffff, &info) ? std::string(info.name)
                         : strf("type %#x id %u", b >> 24, b & 0xffffff);
      auto used = caster_.launches().find(b & 0xffffff);
      out += strf("bar %zu slot %2zu  %s%s\n", slot / 12 + 1, slot % 12 + 1, what.c_str(),
                  (b >> 24) == 0 && used != caster_.launches().end() ? strf("  (%u uses)", used->second).c_str() : "");
    }
    return out.empty() ? "the bars are empty\n" : out;
  }
  if (verb == "wire") {   // wire: the packets recorded around the latest map changes.
    if (!conn_) return "not connected\n";
    std::string out;
    uint64_t t0 = conn_->wire().empty() ? 0 : conn_->wire().front().ms;
    for (const WorldSocket::Wire& w : conn_->wire()) {
      out += strf("%8.3f %s %#05x %3u ", (w.ms - t0) / 1000.0, w.out ? "->" : "<-", w.opcode, w.size);
      for (size_t i = 0; i < std::min<size_t>(w.size, sizeof w.head); ++i) out += strf("%02x", w.head[i]);
      out += "\n";
    }
    return out.empty() ? "nothing recorded yet\n" : out;
  }
  if (verb == "givers") {   // givers <quest>: who starts and ends it, from the reference index.
    const ListIndex* index = ListIndex::quest_people();
    if (!index) return "no quest index installed (tools/quests.py)\n";
    size_t count = 0;
    const uint32_t* values = index->find(static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10)), &count);
    std::string out = strf("%zu\n", count);
    for (size_t i = 0; i < count; ++i)
      out += strf("%s %s %u\n", values[i] & 0x40000000u ? "ends at" : "starts at",
                  values[i] & 0x80000000u ? "object" : "creature", values[i] & 0x3fffffffu);
    return out;
  }
  if (verb == "spawns" || verb == "ospawns") {   // spawns <entry> (creatures), ospawns <entry> (objects): nearest first.
    const Spawns* spawns = verb == "spawns" ? Spawns::get() : Spawns::objects();
    if (!spawns) return "no spawn index installed (tools/spawns.py)\n";
    size_t count = 0;
    const SpawnPoint* points = spawns->find(static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10)), &count);
    Vec3 at = self_position();
    std::vector<std::pair<float, const SpawnPoint*>> near;
    for (size_t i = 0; i < count; ++i)
      if (points[i].map == self_.map)
        near.emplace_back(std::hypot(points[i].x - at.x, points[i].y - at.y), &points[i]);
    std::sort(near.begin(), near.end());
    std::string out = strf("%zu known, %zu on this map\n", count, near.size());
    for (size_t i = 0; i < near.size() && i < 8; ++i)
      out += strf("%7.1f yd  %.1f %.1f %.1f\n", near[i].first, near[i].second->x, near[i].second->y, near[i].second->z);
    return out;
  }
  if (verb == "creature") {   // creature <entry>: name, type, rank and quest drops.
    const CreatureName* c = Names::get().creature(static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10)));
    if (!c) return "asked the server; try again\n";
    std::string out = strf("%s type %u family %u rank %u quest items:", c->name.c_str(), c->type, c->family, c->rank);
    for (uint32_t item : c->quest_items)
      if (item) out += strf(" %u", item);
    return out + "\n";
  }
  if (verb == "world") return world_text();
  if (verb == "names") {   // names: "<guid> <name>" for ourselves and every player and pet in view the server has named.
    std::string out = strf("%llu %s\n", static_cast<unsigned long long>(self_.guid), self_.name.c_str());
    for (const Entity& e : world_.entities()) {
      if (e.type != ObjectType::player || e.guid == self_.guid) continue;
      auto it = names_.find(e.guid);
      out += strf("%llu %s\n", static_cast<unsigned long long>(e.guid), it == names_.end() ? "?" : it->second.c_str());
    }
    for (const Entity& e : world_.entities())   // And every pet whose own name we were told.
      if (auto it = pet_names_.find(e.guid); it != pet_names_.end())
        out += strf("%llu %s\n", static_cast<unsigned long long>(e.guid), it->second.c_str());
    return out;
  }
  if (verb == "near") return near_text(rest.empty() ? 40.0f : static_cast<float>(atof(std::string(rest).c_str())));
  if (verb == "quit") return "stopping\n";
  if (verb == "peers") {
    std::string out;
    for (const std::string& path : bus_.list_peer_paths()) {
      size_t slash = path.rfind('/');
      out += path.substr(slash + 1, path.size() - slash - 6) + "\n";
    }
    return out.empty() ? "no peers\n" : out;
  }
  if (verb == "swim") {   // swim <x> <y> <z>: straight through the water to that point.
    Vec3 goal;
    if (sscanf(std::string(rest).c_str(), "%f %f %f", &goal.x, &goal.y, &goal.z) != 3) return "usage: swim <x> <y> <z>\n";
    return swim_to(goal);
  }
  if (verb == "water") {   // water [x y [z]]: water there (here, with no point), from the terrain or a building.
    Vec3 p = mover_.position();
    int given = sscanf(std::string(rest).c_str(), "%f %f %f", &p.x, &p.y, &p.z);
    if (given < 2 && !rest.empty()) return "usage: water [<x> <y> [<z>]]\n";
    float level, floor;
    if (!liquid_at(p, &level, &floor)) return "no water there\n";
    return strf("water level %.2f floor %.2f depth %.2f: a body %s; we are at z %.2f, swimming flag %s\n", level, floor, level - floor,
                level - floor < kWadeYards ? "wades" : "swims", mover_.position().z, in_water(mover_.position()) ? "yes" : "no");
  }
  if (verb == "walkable") {   // walkable <x> <y> <z> [radius]: the nearest point of the walkable mesh.
    Vec3 p{};
    float radius = 8;
    if (std::sscanf(std::string(rest).c_str(), "%f %f %f %f", &p.x, &p.y, &p.z, &radius) < 3) return "usage: walkable <x> <y> <z> [radius]\n";
    Vec3 was = p;
    if (!book_view_.walkable || !book_view_.walkable(&p, radius)) return strf("none within %.0f yd (only mapped ground is searched)\n", radius);
    return strf("%.2f %.2f %.2f, %.1f yd from the point\n", p.x, p.y, p.z, std::sqrt((p.x - was.x) * (p.x - was.x) + (p.y - was.y) * (p.y - was.y) + (p.z - was.z) * (p.z - was.z)));
  }
  if (verb == "breath") {
    std::string out;
    const char* names[3] = {"fatigue", "breath", "fire"};
    for (int i = 0; i < 3; ++i) {
      float left = 0, full = 0;
      if (mirror_now(i, &left, &full)) out += strf("%s %.1f of %.1f s%s\n", names[i], left, full, mirror_[i].paused ? " (held)" : "");
    }
    return out.empty() ? "no timer running\n" : out;
  }
  if (verb == "outdoors") {   // outdoors [x y z]: would the server let us mount there (here, with no point)?
    Vec3 p = mover_.position();
    int given = sscanf(std::string(rest).c_str(), "%f %f %f", &p.x, &p.y, &p.z);
    if (given != 3 && !rest.empty()) return "usage: outdoors [<x> <y> <z>]\n";
    if (given != 3 && !mover_.placed()) return "not in the world\n";
    if (config_.nav_dir.empty()) return "no navigation data (set nav_dir)\n";
    OutdoorsInfo info;
    outdoors(config_.nav_dir + "/..", config_.dbc_dir, self_.map, p.x, p.y, p.z, nullptr, &info);
    return strf("map %u (%.2f, %.2f, %.2f): ", self_.map, p.x, p.y, p.z) + outdoors_text(info) + "\n";
  }
  if (verb == "sight") {   // sight <guid | x y z>: would the server refuse a spell there for line of sight?
    Vec3 p;
    uint64_t guid = 0;
    bool spot = sscanf(std::string(rest).c_str(), "%f %f %f", &p.x, &p.y, &p.z) == 3;
    if (!spot && !parse_guid(rest, &guid)) return "usage: sight <guid> | sight <x> <y> <z>\n";
    SightInfo info;
    sight_to(guid, spot ? &p : nullptr, &info);
    return strf("map %u ", self_.map) + sight_text(info) + "\n";
  }
  if (verb == "jump") {   // jump <x> <y> <z>: a player's jump to there.
    float x = 0, y = 0, z = 0;
    if (sscanf(std::string(rest).c_str(), "%f %f %f", &x, &y, &z) != 3) return "usage: jump <x> <y> <z>\n";
    return jump_to({x, y, z});
  }
  if (verb == "step") {   // step <x> <y> <z>: a plain step without the mesh.
    float x = 0, y = 0, z = 0;
    if (sscanf(std::string(rest).c_str(), "%f %f %f", &x, &y, &z) != 3) return "usage: step <x> <y> <z>\n";
    return step_to({x, y, z});
  }
  if (verb == "goto" || verb == "path") {
    Vec3 goal;
    if (sscanf(std::string(rest).c_str(), "%f %f %f", &goal.x, &goal.y, &goal.z) != 3)
      return "usage: " + std::string(verb) + " <x> <y> <z>\n";
    if (verb != "path") end_chase();
    return go_to(goal, verb == "path");
  }
  if (verb == "stop") {
    end_chase();
    if (!mover_.moving() && !route_ticket_) return "not moving\n";
    halt();
    return "stopped\n";
  }
  if (verb == "face") {
    if (!mover_.placed() || rest.empty()) return "usage: face <radians | guid>\n";
    uint64_t guid = 0;
    if (rest.size() > 8 && parse_guid(rest, &guid)) {
      const Entity* e = world_.find(guid);
      if (!e || !e->has_position) return "no such unit in view\n";
      Vec3 me = mover_.position(), it = e->position_at(Loop::clock_ms());
      mover_.face(std::atan2(it.y - me.y, it.x - me.x));
    } else {
      mover_.face(static_cast<float>(atof(std::string(rest).c_str())));
    }
    return "facing\n";
  }
  if (verb == "loot") {
    uint64_t guid = 0;
    if (!parse_guid(rest, &guid)) return "usage: loot <guid>\n";
    if (state_ != State::in_world) return "not in world\n";
    return strf("loot %llu: opening\n", static_cast<unsigned long long>(open_loot(guid)));
  }
  if (verb == "loots") return loots_text();
  if (verb == "inventory") return inventory_text();
  if (verb == "errands") return errands_text();
  if (verb == "objects") return objects_text(rest.empty() ? 60.0f : static_cast<float>(atof(std::string(rest).c_str())));
  if (verb == "open") {
    uint64_t guid = 0;
    if (!parse_guid(rest, &guid) || !world_.find(guid)) return "usage: open <object guid in view>\n";
    if (state_ != State::in_world) return "not in world\n";
    std::string how;
    use_object(guid, &how);
    return how + "\n";
  }
  if (verb == "quests") return quests_text();
  if (verb == "dialog") return dialog_text();
  if (verb == "gearset") {
    // gearset <index 0-9> <name> [icon]: saves what is worn now as one of the game client's
    // equipment sets (the Equipment Manager on the character pane), replacing that index.
    auto [index_text, tail] = split(rest);
    auto [set_name, icon] = split(tail);
    if (index_text.empty() || set_name.empty() || set_name.size() > 16) return "usage: gearset <index 0-9> <name> [icon]\n";
    uint32_t index = static_cast<uint32_t>(strtoul(std::string(index_text).c_str(), nullptr, 10));
    if (index > 9) return "usage: gearset <index 0-9> <name> [icon]\n";
    if (state_ != State::in_world || !conn_) return "not in world\n";
    uint64_t worn[19] = {};
    for (const HeldItem& item : holdings(world_, self_.guid).items)
      if (item.worn()) worn[item.slot] = item.guid;
    Writer w(256);
    write_packed_guid(w, 0);   // A new set; the server replaces whatever held this index.
    w.u32(index).cstr(set_name).cstr(icon.empty() ? std::string_view("INV_Chest_Plate04") : icon);
    for (uint64_t guid : worn) write_packed_guid(w, guid);
    return sent(conn_->send(op::CMSG_EQUIPMENT_SET_SAVE, w));
  }
  if (verb == "use" || verb == "equip" || verb == "unequip" || verb == "sell") {
    uint64_t guid = 0;
    if (!item_arg(rest, &guid)) return "usage: " + std::string(verb) + " <item guid | item id held>" + (verb == "equip" ? " [worn slot 0-18]" : "") + "\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t now = Loop::clock_ms();
    if (verb == "use") {
      std::string why;
      uint64_t on = 0;
      if (size_t at = rest.find(" at "); at != std::string_view::npos) {
        Vec3 spot;
        if (sscanf(std::string(rest.substr(at + 4)).c_str(), "%f %f %f", &spot.x, &spot.y, &spot.z) != 3) return "usage: use <item> at <x> <y> <z>\n";
        uint64_t press = use_item(guid, 0, &why, &spot);
        return press ? strf("press %llu: sent\n", static_cast<unsigned long long>(press)) : why + "\n";
      }
      size_t gap = rest.find_first_not_of(' ');
      gap = gap == std::string_view::npos ? gap : rest.find(' ', gap);
      if (gap != std::string_view::npos && !parse_guid(rest.substr(rest.find_first_not_of(' ', gap)), &on))
        return "usage: use <item> [target guid | at <x> <y> <z>]\n";
      uint64_t press = use_item(guid, on, &why);
      return press ? strf("press %llu: sent\n", static_cast<unsigned long long>(press)) : why + "\n";
    }
    size_t space = rest.find_first_not_of(' ');
    space = space == std::string_view::npos ? space : rest.find(' ', space);
    uint32_t count = space == std::string_view::npos ? 0 : static_cast<uint32_t>(strtoul(std::string(rest.substr(space)).c_str(), nullptr, 10));
    uint64_t id = verb == "equip" ? errands_.equip(guid, now, space == std::string_view::npos ? -1 : static_cast<int>(count))
                  : verb == "unequip" ? errands_.unequip(guid, now)
                                      : errands_.sell(guid, count, now);
    return strf("errand %llu: %s\n", static_cast<unsigned long long>(id), errand_stage_name(errands_.errands().back().stage));
  }
  if (verb == "buy_bank_slot" || verb == "bank_bag") {
    uint64_t guid = 0;
    std::string_view name = rest.substr(0, rest.find(' '));
    int slot = name.size() < rest.size() ? atoi(std::string(rest.substr(name.size() + 1)).c_str()) : -1;
    if (verb == "bank_bag" && !item_arg(name, &guid) && !(name.size() > 8 && parse_guid(name, &guid)))
      return "usage: bank_bag <item guid | item id held> [slot 67-73]\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t now = Loop::clock_ms();
    uint64_t id = verb == "bank_bag" ? errands_.bank_bag(guid, slot, now) : errands_.buy_bank_slot(now);
    const Errand& e = errands_.errands().back();
    return strf("errand %llu: %s%s%s\n", static_cast<unsigned long long>(id), errand_stage_name(e.stage), e.note.empty() ? "" : ", ", e.note.c_str());
  }
  if (verb == "bank" || verb == "deposit" || verb == "withdraw") {
    uint64_t guid = 0;
    if (verb == "bank" && rest.empty()) return bank_text();
    bool ok = verb == "deposit" ? item_arg(rest, &guid) : false;
    if (verb == "bank") ok = parse_guid(rest, &guid);
    if (verb == "withdraw") {   // By guid, or by entry number for whichever stack lies in the bank.
      if (rest.size() > 8) ok = parse_guid(rest, &guid);
      else if (const Banked stored = banked(world_, self_.guid);
               const HeldItem* at = stored.first_of(static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10))))
        ok = true, guid = at->guid;
    }
    if (!ok) return verb == "bank" ? "usage: bank [banker guid]\n" : verb == "deposit" ? "usage: deposit <item guid | item id held>\n"
                                                                      : "usage: withdraw <item guid | item id in the bank>\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t now = Loop::clock_ms();
    uint64_t id = verb == "bank" ? errands_.bank(guid, now) : verb == "deposit" ? errands_.deposit(guid, now) : errands_.withdraw(guid, now);
    const Errand& e = errands_.errands().back();
    return strf("errand %llu: %s%s%s\n", static_cast<unsigned long long>(id), errand_stage_name(e.stage), e.note.empty() ? "" : ", ", e.note.c_str());
  }
  if (verb == "vendor" || verb == "repair") {
    uint64_t guid = 0;
    if (verb == "vendor" && rest.empty()) return vendor_text();
    if (!parse_guid(rest, &guid)) return "usage: " + std::string(verb) + " <guid>\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t id = verb == "vendor" ? errands_.vendor_list(guid, Loop::clock_ms()) : errands_.repair(guid, Loop::clock_ms());
    return strf("errand %llu: %s\n", static_cast<unsigned long long>(id), errand_stage_name(errands_.errands().back().stage));
  }
  if (verb == "transports") {
    std::string out;
    for (const Entity& e : world_.entities()) {
      TransportView t;
      if (!e.path_progress_ms || !transport_now(e.guid, &t)) continue;
      out += strf("%016llx entry %u: %s on map %u at %.1f %.1f %.1f, %u of %u ms\n", static_cast<unsigned long long>(t.guid),
                  t.entry, t.waiting ? "waiting" : t.lift ? "moving" : "sailing", t.map, t.at.x, t.at.y, t.at.z, t.path_ms, t.period_ms);
      for (const auto& s : t.stops)
        out += strf("  stop map %u at %.1f %.1f %.1f: arrives in %u s, leaves in %u s\n", s.map, s.at.x, s.at.y, s.at.z,
                    s.arrive_in_ms / 1000, s.depart_in_ms / 1000);
    }
    if (Vec3 at = mover_.ride_offset(); mover_.riding())
      out += strf("aboard %016llx at %.1f %.1f %.1f%s\n", static_cast<unsigned long long>(mover_.riding()), at.x, at.y, at.z,
                  mover_.moving() ? ", walking" : "");
    return out.empty() ? "no scheduled transport in view\n" : out;
  }
  auto spots = [](std::string_view text) {
    std::vector<Vec3> out;
    std::string line(text);
    int used = 0;
    Vec3 p;
    for (const char* at = line.c_str(); sscanf(at, "%f %f %f%n", &p.x, &p.y, &p.z, &used) == 3; at += used) out.push_back(p);
    return out;
  };
  if (verb == "board") {
    uint64_t guid = 0;
    size_t cut = std::min(rest.find(' '), rest.size());
    if (!parse_guid(rest.substr(0, cut), &guid)) return "usage: board <transport guid> [<x y z> on it ...]\n";
    std::string why = board(guid, spots(rest.substr(cut)));
    return why.empty() ? "aboard\n" : why + "\n";
  }
  if (verb == "deck") {
    std::string why = deck_walk(spots(rest));
    return why.empty() ? "walking\n" : why + "\n";
  }
  if (verb == "vehicle") {   // vehicle | vehicle <guid of the player to ride with> | vehicle out
    uint64_t guid = 0;
    int seat = -1;
    if (rest.empty()) {
      guid = mover_.vehicle(&seat);
      return guid ? strf("on %016llx, seat %d\n", static_cast<unsigned long long>(guid), seat) : "in no vehicle\n";
    }
    if (rest != "out" && !parse_guid(rest, &guid)) return "usage: vehicle [<guid>|out]\n";
    std::string why = guid ? board_player(guid) : leave_vehicle();
    return why.empty() ? "asked\n" : why + "\n";
  }
  if (verb == "alight") {   // Alone, or the place ashore and then the points on deck to walk by.
    std::vector<Vec3> by = spots(rest);
    Vec3 at = by.empty() ? Vec3{} : by.front();
    std::string why = by.empty() ? alight(nullptr, {}) : alight(&at, {by.begin() + 1, by.end()});
    return why.empty() ? "off\n" : why + "\n";
  }
  if (verb == "mail" || verb == "auctions" || verb == "auction") return post_command(verb, rest);
  if (verb == "home") {
    const Errands::Home& h = errands_.home();
    return h.known ? strf("home: map %u area %u at %.1f %.1f %.1f\n", h.map, h.area, h.x, h.y, h.z) : "home: not told yet\n";
  }
  if (verb == "taxi") {   // taxi | taxi <flight master guid> | taxi <flight master guid> <node>
    const Taxi* taxi = Taxi::get();
    const TaxiBoard& b = errands_.taxi();
    if (rest.empty()) {
      if (!b.here) return "taxi: no flight master asked yet\n";
      std::string out = strf("taxi: at node %u (%s), asked %llu s ago\n", b.here,
                             taxi && taxi->node(b.here) ? taxi->node(b.here)->name.c_str() : "?",
                             static_cast<unsigned long long>((Loop::clock_ms() - b.at_ms) / 1000));
      if (taxi)
        for (const TaxiNode& n : taxi->nodes())
          if (Taxi::in_mask(b.known, n.id)) {
            uint32_t cost = 0;
            size_t legs = taxi->route(b.here, n.id, b.known, &cost).size();
            out += strf("  %3u %-40s map %u %.0f %.0f %.0f  %s\n", n.id, n.name.c_str(), n.map, n.pos.x, n.pos.y, n.pos.z,
                        n.id == b.here ? "here" : legs ? strf("%zu legs, %u c", legs - 1, cost).c_str() : "no way");
          }
      return out;
    }
    std::string all(rest);
    std::string first = all.substr(0, all.find(' ')), second = all.find(' ') == std::string::npos ? std::string() : all.substr(all.find(' ') + 1);
    uint64_t guid = 0;
    if (!parse_guid(first, &guid)) return "usage: taxi [<flight master guid> [<node>]]\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t id = second.empty() ? errands_.taxi_ask(guid, Loop::clock_ms())
                                 : errands_.taxi_go(guid, static_cast<uint32_t>(strtoul(second.c_str(), nullptr, 10)), Loop::clock_ms());
    const Errand& e = errands_.errands().back();
    return strf("errand %llu: %s%s%s\n", static_cast<unsigned long long>(id), errand_stage_name(e.stage), e.note.empty() ? "" : ": ", e.note.c_str());
  }
  if (verb == "bind") {
    uint64_t guid = 0;
    if (!parse_guid(rest, &guid)) return "usage: bind <innkeeper guid>\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t id = errands_.bind(guid, Loop::clock_ms());
    return strf("errand %llu: %s\n", static_cast<unsigned long long>(id), errand_stage_name(errands_.errands().back().stage));
  }
  if (verb == "trainer" && rest.empty()) return trainer_text();
  if (verb == "trainer" || verb == "spirit" || verb == "learn" || verb == "release" || verb == "reclaim") {
    uint64_t guid = 0, now = Loop::clock_ms();
    if (state_ != State::in_world) return "not in world\n";
    uint64_t id = 0;
    if (verb == "release") id = errands_.release(now);
    else if (verb == "reclaim") id = errands_.reclaim(now);
    else if (verb == "learn") id = errands_.learn(static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10)), now);
    else if (!parse_guid(rest, &guid)) return "usage: " + std::string(verb) + " <guid>\n";
    else id = verb == "trainer" ? errands_.trainer_list(guid, now) : errands_.spirit_healer(guid, now);
    const Errand& e = errands_.errands().back();
    return strf("errand %llu: %s%s\n", static_cast<unsigned long long>(id), errand_stage_name(e.stage),
                e.note.empty() ? "" : (" (" + e.note + ")").c_str());
  }
  if (verb == "bg") {
    auto [what, arg] = split(rest);
    uint32_t type = static_cast<uint32_t>(atoi(std::string(arg).c_str()));
    uint64_t now = Loop::clock_ms();
    auto asked = [&](uint64_t id) { return strf("errand %llu: sent\n", static_cast<unsigned long long>(id)); };
    if (what == "join" || what == "joinparty") {
      if (!type) return "usage: bg join|joinparty <type: 1 AV, 2 WSG, 3 AB, 32 random>\n";
      return state_ != State::in_world ? "not in world\n" : asked(errands_.bg_join(type, what == "joinparty", now));
    }
    if (what == "enter") return asked(errands_.bg_enter(type, now));
    if (what == "leave") return asked(errands_.bg_leave(type, now));
    if (what == "score") {
      errands_.ask_scores();
      const BgScores& b = errands_.scores();
      if (!b.known) return "no scoreboard received yet (asked; try again)\n";
      std::string out = strf("%zu players, %.0f s old%s\n", b.players.size(), static_cast<double>(now - b.at_ms) / 1000,
                             !b.ended ? "" : b.winner ? ", ended: alliance won" : ", ended: horde won");
      for (const BgScore& p : b.players) {
        out += strf("  %016llx  kills %u (blows %u)  deaths %u  damage %u  healing %u  objectives",
                    static_cast<unsigned long long>(p.guid), p.honorable_kills, p.killing_blows, p.deaths, p.damage,
                    p.healing);
        for (uint32_t v : p.objectives) out += strf(" %u", v);
        out += "\n";
      }
      return out;
    }
    if (what == "states") {
      std::vector<std::pair<uint32_t, int32_t>> all(errands_.world_states().begin(), errands_.world_states().end());
      std::sort(all.begin(), all.end());
      std::string out = strf("%zu world states\n", all.size());
      for (auto& [id, value] : all)
        if (value) out += strf("  %u = %d\n", id, value);
      return out;
    }
    if (!what.empty()) return "usage: bg [join|joinparty <type> | enter [type] | leave [type] | score | states]\n";
    static const char* const status[] = {"none", "queued", "invited", "in progress"};
    std::string out;
    for (const BgSlot& s : errands_.bg_slots()) {
      if (s.status == BgSlot::Status::none) continue;
      out += strf("battleground type %u: %s", s.type, status[static_cast<int>(s.status)]);
      double ago = static_cast<double>(now - s.since_ms) / 1000;
      if (s.status == BgSlot::Status::queued)
        out += strf(", waited %.0f s, average wait %.0f s", s.time_ms / 1000.0 + ago, s.average_wait_ms / 1000.0);
      if (s.status == BgSlot::Status::invited) out += strf(", map %u, %.0f s left to enter", s.map, s.time_ms / 1000.0 - ago);
      if (s.status == BgSlot::Status::in_progress)
        out += strf(", map %u, %s, %.0f s elapsed", s.map, s.team ? "alliance" : "horde", s.time_ms / 1000.0 + ago);
      out += "\n";
    }
    return out.empty() ? "not queued for any battleground\n" : out;
  }
  if (verb == "corpse") {
    const Corpse& c = errands_.corpse();
    std::string out = strf("dead=%u ghost=%u\n", errands_.dead() ? 1 : 0, errands_.ghost() ? 1 : 0);
    if (!c.known) return out + "corpse: none known\n";
    uint64_t now = Loop::clock_ms();
    return out + strf("corpse: map %u at %.1f %.1f %.1f, %.1f yd away, wait %.0f s\n", c.map, c.position.x,
                      c.position.y, c.position.z, distance(mover_.position(), c.position),
                      c.reclaim_after_ms > now ? static_cast<double>(c.reclaim_after_ms - now) / 1000.0 : 0.0);
  }
  if (verb == "buy") {
    unsigned entry = 0, count = 1;
    if (sscanf(std::string(rest).c_str(), "%u %u", &entry, &count) < 1) return "usage: buy <item id> [count]\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t id = errands_.buy(entry, count, Loop::clock_ms());
    const Errand& e = errands_.errands().back();
    return strf("errand %llu: %s%s\n", static_cast<unsigned long long>(id), errand_stage_name(e.stage),
                e.note.empty() ? "" : (" (" + e.note + ")").c_str());
  }
  if (verb == "questfacts") {   // questfacts <from> <to>: asks the server for each, prints those known so far.
    unsigned from = 0, to = 0;
    if (sscanf(std::string(rest).c_str(), "%u %u", &from, &to) != 2 || to < from || to - from > 2000)
      return "usage: questfacts <from id> <to id> (at most 2000 at a time); ask again for the answers\n";
    std::string out;
    for (unsigned id = from; id <= to; ++id)
      if (const QuestInfo* q = Names::get().quest(id))
        out += strf("%u\t%d\t%d\t%d\t%u\t%u\t%u\t%s\n", id, q->level, q->min_level, q->sort, q->next_in_chain, q->reward_spell,
                    q->reward_spell_cast, q->title.c_str());
    return out.empty() ? "none known yet\n" : out;
  }
  if (verb == "quest") {
    char what[16] = {}, guid_text[32] = {};
    unsigned quest = 0, choice = 0;
    int n = sscanf(std::string(rest).c_str(), "%15s %31s %u %u", what, guid_text, &quest, &choice);
    uint64_t guid = 0;
    std::string_view w(what);
    bool ok = n >= 2 && parse_guid(guid_text, &guid) &&
              (w == "hello" || ((w == "accept" || w == "turnin" || w == "option") && n >= 3));
    if (!ok) return "usage: quest hello <guid> | quest accept <guid> <quest id> | quest turnin <guid> <quest id> [reward] | quest option <guid> <index>\n";
    if (state_ != State::in_world) return "not in world\n";
    uint64_t now = Loop::clock_ms();
    uint64_t id = w == "hello" ? errands_.quest_hello(guid, now)
                  : w == "option" ? errands_.gossip_select(guid, quest, now)
                  : w == "accept" ? errands_.quest_accept(guid, quest, now)
                                  : errands_.quest_turn_in(guid, quest, choice, now);
    return strf("errand %llu: %s\n", static_cast<unsigned long long>(id), errand_stage_name(errands_.errands().back().stage));
  }
  if (verb == "lockouts") {   // lockouts: the raid copies we are saved to, as last told; asks again for next time.
    if (conn_) conn_->send(op::CMSG_REQUEST_RAID_INFO);
    if (!lockouts_at_ms_) return "not told yet; asked, ask again\n";
    std::string out = strf("%zu lockouts, told %llu s ago\n", lockouts_.size(),
                           static_cast<unsigned long long>((Loop::clock_ms() - lockouts_at_ms_) / 1000));
    for (const Lockout& l : lockouts_)
      out += strf("  map %u difficulty %u instance %llu %s%s resets in %u s (%.1f h)\n", l.map, l.difficulty,
                  static_cast<unsigned long long>(l.instance), l.live ? "saved" : "expired", l.extended ? " extended" : "",
                  l.left_s, l.left_s / 3600.0);
    return out;
  }
  if (verb == "talents") return talents_text();
  if (verb == "talent") {
    std::string why;
    uint32_t id = static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10));
    if (!learn_talent(id, &why)) return "not sent: " + why + "\n";
    return "sent: the server does not answer; see talents for the outcome\n";
  }
  if (verb == "spell") {
    SpellInfo info;
    auto id = static_cast<uint32_t>(strtoul(std::string(rest).c_str(), nullptr, 10));
    if (!spells_) return "no spell data (set dbc_dir)\n";
    if (!spells_->find(id, &info)) return "no such spell\n";
    const Entity* me = world_.find(self_.guid);
    std::string does;   // One line an effect: what it is, how much, how far, how often, and what it sets off.
    for (int i = 0; i < 3; ++i) {
      if (!info.effect[i]) continue;
      does += strf("effect %u", info.effect[i]);
      if (info.aura[i]) does += strf(" aura %u", info.aura[i]);
      does += strf(": %d to %d", info.points[i], info.points[i] + info.spread[i]);
      if (info.radius[i] > 0) does += strf(", within %.0f yd", info.radius[i]);
      if (info.period_ms[i]) does += strf(", every %.1f s", info.period_ms[i] / 1000.0);
      if (info.triggers[i]) does += strf(", sets off %u %s", info.triggers[i], spells_->label(info.triggers[i]).c_str());
      does += "\n";
    }
    if (info.duration_ms) does += strf("lasts %.1f s\n", info.duration_ms / 1000.0);
    return strf("%s\npower_type=%u cost=%u (+%u%% of base mana = %u for me)\ncast_time_ms=%u cooldown_ms=%u\n"
                "range=%.0f-%.0f (friend %.0f)\nknown=%s\n",
                spells_->label(id).c_str(), info.power_type, info.cost, info.cost_percent,
                info.cost_for(me ? me->u32(field::UNIT_BASE_MANA) : 0), info.cast_time_ms,
                info.cooldown_ms, info.range_min, info.range_max, info.range_max_friend,
                caster_.knows(id) ? "yes" : "no") + does;
  }
  if (verb == "group") return group_text();
  if (verb == "frames") {
    // What a game client's party frames show, one line a member in the group's order, for a
    // viewer that draws this character's screen. Read-only; nothing here reaches the server.
    if (!party_.in_group) return "group=none\n";
    std::string out = strf("group=%zu leader=%llx raid=%d subgroup=%u loot=%u\n", party_.members.size(),
                           static_cast<unsigned long long>(party_.leader), party_.raid ? 1 : 0,
                           static_cast<unsigned>(party_.subgroup), static_cast<unsigned>(party_.loot_method));
    for (const PartyMember& m : party_.members) {
      const Entity* e = world_.find(m.guid);
      uint8_t type = e ? e->power_type() : m.power_type;
      auto known = name_facts_.find(m.guid);
      NameFacts facts = known != name_facts_.end() ? known->second : NameFacts{};
      if (known == name_facts_.end() && state_ == State::in_world) {   // Asked once; the next read has it.
        names_.erase(m.guid);
        with_name(m.guid, [](const std::string&) {});
      }
      out += strf("member guid=%llx name=%s online=%d in_view=%d leader=%d class=%u level=%u health=%u max_health=%u "
                  "power_type=%u power=%u max_power=%u dead=%d subgroup=%u flags=%u race=%u gender=%u\n",
                  static_cast<unsigned long long>(m.guid), m.name.c_str(), m.online ? 1 : 0, e ? 1 : 0,
                  m.guid == party_.leader ? 1 : 0, e ? e->unit_class() : static_cast<uint32_t>(facts.cls),
                  e ? e->level() : static_cast<uint32_t>(m.level),
                  e ? e->health() : m.health, e ? e->max_health() : m.max_health, static_cast<unsigned>(type),
                  e ? e->power(type) : m.power, e ? e->max_power(type) : m.max_power,
                  m.online && (e ? e->dead() : (m.has_stats && m.health == 0)) ? 1 : 0,
                  static_cast<unsigned>(m.subgroup), static_cast<unsigned>(m.flags), static_cast<unsigned>(facts.race),
                  static_cast<unsigned>(facts.gender));
    }
    return out;
  }
  if (verb == "invite") return rest.empty() ? "usage: invite <name>\n" : sent(invite(rest));
  if (verb == "raid") return sent(group_op(1, {}, 0, 0));
  if (verb == "promote") return rest.empty() ? "usage: promote <name>\n" : sent(group_op(4, rest, 0, 0));
  if (verb == "accept" || verb == "decline" || verb == "leave") {
    brain::Action action{};
    action.kind = verb == "accept" ? brain::kAcceptInvite : verb == "decline" ? brain::kDeclineInvite : brain::kLeaveParty;
    std::string why;
    return act(action, &why) ? "sent\n" : "not sent: " + why + "\n";
  }
  if (verb == "spectate") {
    auto [what, where] = split(rest);
    if (what.empty()) return spectator_.status();
    if (what == "full") return spectator_.status(true);
    if (what == "on" && !where.empty()) {
      auto [path, option] = split(where);
      spectator_.subscribe(std::string(path), option == "packets");
      return option == "packets" ? "subscribed, with packets\n" : "subscribed\n";
    }
    if (what == "off" && !where.empty())
      return spectator_.unsubscribe(std::string(where)) ? "unsubscribed\n" : "not subscribed\n";
    if (what == "record" && !where.empty()) {
      std::string error;
      auto [file, option] = split(where);
      if (option == "packets") pet_asked_.clear();   // Asked again, so that the answers are in the recording.
      return spectator_.record(std::string(file), &error, option == "packets") ? "recording\n" : "failed: " + error + "\n";
    }
    if (what == "stop") {
      spectator_.stop_recording();
      end_packet_log();
      return "recording stopped\n";
    }
    if (what == "packets" && !where.empty()) {   // Every server packet, raw, to a new file; ends with `spectate stop`.
      end_packet_log();
      std::string why;
      packet_log_ = Disk::create(std::string(where), &why);
      if (!packet_log_) return "failed: " + why + "\n";
      Disk::get().write(packet_log_, view(std::string_view("WBPKT1\n\0", 8)));
      return "logging packets\n";
    }
    return "usage: spectate [on <socket path> | off <socket path> | record <file> | packets <file> | stop]\n";
  }
  if (verb == "record") return record(rest);
  if (verb == "brain") {
    auto [what, spec] = split(rest);
    if (what == "off" || what == "on") {
      brain_paused_ = what == "off";
      // Pausing also halts what the brain set in motion.
      if (brain_paused_ && (mover_.moving() || route_ticket_)) halt("brain paused");
      if (brain_paused_ && attacking_ && conn_) conn_->send(op::CMSG_ATTACKSTOP);
      return brain_paused_ ? "brain paused\n" : "brain resumed\n";
    }
    if (what == "use") {
      std::string error;
      if (!set_brain(std::string(spec), &error)) return error + "\n";
      mover_.walk(false);   // The last policy's pace is not the next one's.
      return "brain: " + brain_spec_ + "\n";
    }
    if (what == "reload" || what == "input") {
      if (!brain_) return "no brain\n";
      // Taken here, so every policy has the switch without an on_input of its own for it.
      if (auto [word, service] = split(spec); what == "input" && word == "advice") return advise(service);
      std::string error;
      FromBrain mark(&action_origin_, rec::kBetweenTicks);
      bool ok = what == "reload" ? brain_->reload(&error) : brain_->input(spec, *this, &error);
      if (ok && what == "reload") record_policy();
      if (!ok) return "failed: " + error + "\n";
      return what == "reload" ? "reloaded\n" + brain_->status() : "delivered\n";
    }
    if (what == "profile") return brain_ ? brain_->profile() : "no brain\n";
    if (what == "memory") {   // memory [lines]
      int lines = atoi(std::string(spec).c_str());
      return brain_ ? brain_->memory(lines > 0 ? static_cast<size_t>(lines) : 30) : "no brain\n";
    }
    if (!what.empty())
      return "usage: brain [off | on | reload | profile | memory [<lines>] | input <text> | input advice [<socket> | off] | use <none | lua:<script> | external:<socket>>]\n";
    return brain_text();
  }
  if (verb == "heartbeat" || verb == "stamp") {   // heartbeat [ms] | stamp [ms]: movement report timing
    if (!rest.empty()) {
      int value = atoi(std::string(rest).c_str());
      if (verb == "heartbeat") mover_.set_heartbeat_ms(static_cast<uint32_t>(value < 0 ? 0 : value));
      else mover_.set_stamp_offset_ms(value);
    }
    return strf("heartbeat_ms=%u\nstamp_offset_ms=%d\nplayers_in_view=%u\n", mover_.heartbeat_ms(), mover_.stamp_offset_ms(), crowd_);
  }
  if (verb == "bar") {
    if (!rest.empty()) {
      config_.bar.clear();
      std::string copy(rest);
      const char* p = copy.c_str();
      char* end = nullptr;
      for (unsigned long id = strtoul(p, &end, 10); end != p; p = end, id = strtoul(p, &end, 10))
        config_.bar.push_back(static_cast<uint32_t>(id));
    }
    std::string out = "bar:";
    for (uint32_t id : config_.bar) out += strf(" %u", id);
    return out + "\n";
  }
  if (verb == "obs") {
    if (state_ != State::in_world || !mover_.placed()) return "not in world\n";
    SelfView self{self_.guid, self_.map, self_.level, self_.cls, self_.race, attacking_, attack_target_};
    brain::Observation o;
    build_observation(self, world_, caster_, mover_, party_, config_.bar, brain_ticks_, Loop::clock_ms(), &o,
                      &looter_, spells_, &errands_);
    return observation_text(o);
  }
  if (verb == "cast") {
    auto [spell_text, target_text] = split(rest);
    auto spell = static_cast<uint32_t>(strtoul(std::string(spell_text).c_str(), nullptr, 10));
    SpellTarget target;
    if (!spell || (!target_text.empty() && target_text != "self" && !parse_guid(target_text, &target.unit)))
      return "usage: cast <spell id> [self | guid]\n";
    uint64_t id = caster_.press(spell, target, Loop::clock_ms());
    const Press* p = caster_.find(id);
    return strf("press %llu: %s%s\n", static_cast<unsigned long long>(id), stage_name(p->stage),
                caster_.knows(spell) ? "" : " (not in the spellbook; sent anyway)");
  }
  if (verb == "cancel") {
    const auto& all = caster_.presses();
    return sent(!all.empty() && caster_.cancel(all.back().spell));
  }
  if (verb == "presses") return presses_text(rest.empty() ? 10 : static_cast<size_t>(atoi(std::string(rest).c_str())));
  if (verb == "spells") {
    std::string out = strf("%zu known:", caster_.known().size());
    std::vector<uint32_t> ids(caster_.known().begin(), caster_.known().end());
    std::sort(ids.begin(), ids.end());
    for (uint32_t id : ids) out += spells_ ? "\n  " + spell_label(id) : strf(" %u", id);
    return out + "\n";
  }
  if (verb == "auras") {
    uint64_t guid = self_.guid;
    if (!rest.empty() && !parse_guid(rest, &guid)) return "usage: auras [guid]\n";
    return auras_text(guid);
  }
  if (verb == "threat") {   // threat <guid>: whom a creature is angry with, most first.
    const World::Threat* t = world_.threat(strtoull(std::string(rest).c_str(), nullptr, 16));
    if (!t) return "no threat list seen\n";
    std::string out = strf("holder %llx, %.1f s ago\n", static_cast<unsigned long long>(t->holder),
                           static_cast<double>(Loop::clock_ms() - t->at_ms) / 1000.0);
    for (const auto& [who, how] : t->list) out += strf("  %llx %u\n", static_cast<unsigned long long>(who), how);
    return out;
  }
  if (verb == "combat") {   // combat [count [skip]]: the last `count` lines, leaving out the newest `skip`.
    int count = 15, skip = 0;
    sscanf(std::string(rest).c_str(), "%d %d", &count, &skip);
    return combat_text(static_cast<size_t>(std::max(count, 0)), static_cast<size_t>(std::max(skip, 0)));
  }
  if (verb == "target" || verb == "attack") {
    uint64_t guid = 0;
    if (!parse_guid(rest, &guid)) return "usage: " + std::string(verb) + " <guid>\n";
    if (state_ != State::in_world) return "not in world\n";
    if (verb == "attack") return sent(attack(guid));
    Writer w(8);
    w.u64(guid);
    return sent(conn_->send(op::CMSG_SET_SELECTION, w));
  }
  if (verb == "stopattack") return sent(state_ == State::in_world && conn_->send(op::CMSG_ATTACKSTOP));
  if (verb == "approach") {
    auto [guid_text, yards_text] = split(rest);
    uint64_t guid = 0;
    if (!parse_guid(guid_text, &guid)) return "usage: approach <guid> [yards]\n";
    return approach(guid, yards_text.empty() ? 3.0f : static_cast<float>(atof(std::string(yards_text).c_str())));
  }
  if (verb == "say") return sent(send_chat(kChatSay, native_language(), {}, rest));
  if (verb == "party") return sent(send_chat(kChatParty, native_language(), {}, rest));
  if (verb == "raid") return sent(send_chat(kChatRaid, native_language(), {}, rest));
  if (verb == "yell") return sent(send_chat(kChatYell, native_language(), {}, rest));
  if (verb == "bgsay") return sent(send_chat(kChatBattleground, native_language(), {}, rest));
  if (verb == "chat") {   // chat [since seq]: what others said in earshot, one line each: seq, unix ms, kind, speaker, text.
    uint64_t since = rest.empty() ? 0 : strtoull(std::string(rest).c_str(), nullptr, 10);
    std::string out = strf("seq=%llu\n", static_cast<unsigned long long>(chat_seq_));
    for (const ChatLine& line : chat_)
      if (line.seq > since)
        out += strf("%llu\t%llu\t%s\t%s\t%s\n", static_cast<unsigned long long>(line.seq),
                    static_cast<unsigned long long>(line.unix_ms), chat_kind(line.type), line.name.c_str(), line.text.c_str());
    return out;
  }
  if (verb == "whisper") {
    auto [to, text] = split(rest);
    return sent(send_chat(kChatWhisper, native_language(), to, text));
  }
  if (verb == "tell") {  // Peer-to-peer over the bus, never through the game server.
    auto [to, text] = split(rest);
    bool ok = bus_.send_to_path(bus::socket_path(config_.runtime_dir, std::string(to)),
                                bus::kPolicy, 0, ++bus_seq_, self_.guid, view(text));
    return ok ? "delivered\n" : "not delivered: no such peer\n";
  }
  return "commands: status | world | near [yards] | goto <x y z> | path <x y z> | stop | "
         "approach <guid> [yards] | face <radians | guid> | cast <spell> [self | guid] | cancel | "
         "presses [n] | spells | auras [guid] | combat [n] | target <guid> | attack <guid> | "
         "stopattack | brain [off | on | reload | input <text> | use <spec>] | bar [spell ids] | obs | spell <id> | loot <guid> | loots | inventory | objects [yards] | open <object guid> | use <item> [target guid] | equip <item> | vendor [guid] | "
         "sell <item> [count] | buy <item id> [count] | repair <guid> | bind <guid> | home | mail [<mailbox guid> | take|delete|return <mailbox guid> <mail id> | send <mailbox guid> <name> <copper> [item ...] | check] | auctions [<npc guid> [name text]] | auction mine|bids [npc guid] | auction sell <npc guid> <item> <count> <bid> <buyout> <hours> | auction bid <npc guid> <auction id> <copper> | auction cancel <npc guid> <auction id> | transports | board <guid> | alight | quests | dialog | errands | trainer [guid] | learn <spell id> | "
         "release | reclaim | spirit <guid> | corpse | bg [join|joinparty <type> | enter | leave | score | states] | "
         "quest hello|accept|turnin <guid> [quest id] [reward] | group | invite <name> | accept | decline | leave | spectate [on <socket> | off <socket> | record <file> | stop] | record [<file> [minutes] [megabytes] | stop] | peers | say <text> | party <text> | whisper <name> <text> | "
         "tell <peer> <text> | quit\n";
}

}  // namespace wb
