// The world model: everything the server has told this character about the
// objects around it, decoded once and kept in one flat store.
//
// Three consumers read it and none of them parse packets:
//   - the brain's observation builder (Lua today, neural nets later),
//   - the action layer, to resolve targets and judge outcomes,
//   - a spectator stream, fed by WorldListener, that a renderer can replay.
#pragma once
#include <array>
#include <string>
#include <unordered_map>
#include <vector>

#include "base/bytes.h"
#include "game/update_fields.h"

namespace wb {

enum class ObjectType : uint8_t {
  object = 0, item = 1, container = 2, unit = 3, player = 4,
  gameobject = 5, dynamic_object = 6, corpse = 7,
};
constexpr size_t kObjectTypeCount = 8;
const char* object_type_name(ObjectType type);

struct Vec3 {
  float x = 0, y = 0, z = 0;
};
float distance(const Vec3& a, const Vec3& b);

enum Speed : size_t { kWalk, kRun, kRunBack, kSwim, kSwimBack, kFlight, kFlightBack, kTurn, kPitch, kSpeedCount };

// Movement the server computes and the client replays: a path walked at
// constant speed between two timestamps.
struct Spline {
  uint32_t id = 0;
  uint32_t flags = 0;
  uint64_t start_ms = 0;   // Local monotonic time the first point applied.
  uint32_t duration_ms = 0;
  std::vector<Vec3> path;  // Start, waypoints, destination. Empty: not moving.
  bool active(uint64_t now_ms) const { return !path.empty() && now_ms < start_ms + duration_ms; }
  // The points are joined by a curve (a flight), not by straight lines.
  bool curved() const { return flags & 0x42000; }   // Flying or Catmull-Rom.
};

struct Aura {
  uint8_t slot = 0;
  uint32_t spell = 0;
  uint8_t flags = 0;  // 0x10 beneficial, 0x80 harmful, 0x20 timed.
  uint8_t caster_level = 0;
  uint8_t stacks = 0;
  uint64_t caster = 0;
  uint32_t max_ms = 0;
  uint64_t expires_ms = 0;  // Local monotonic time; 0 when untimed.
  bool harmful() const { return flags & 0x80; }
};

// What the server said happened, as it said it. A cast "go" is a launch,
// not proof of effect; the damage and heal lines are the effects.
struct CombatEvent {
  enum Kind : uint8_t { melee, spell_damage, heal } kind = melee;
  uint64_t at_ms = 0;
  uint64_t source = 0, target = 0;
  uint32_t spell = 0;
  uint32_t amount = 0;
  uint32_t over = 0;  // Overkill or overheal.
  bool critical = false;  // Only set by an explicit server combat flag.
  // As the server told it, for a viewer's floating text.
  enum Flag : uint8_t { crit = 1, periodic = 2, glancing = 4, crushing = 8, off_hand = 16 };
  enum Outcome : uint8_t { landed, miss, dodge, parry, block, evade, immune, resist, deflect, absorb, reflect };
  uint8_t flags = 0;
  uint8_t outcome = landed;
  uint8_t school = 0;     // School mask: 1 physical, 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane.
};

// A cast beginning or ending, as the server announced it.
struct CastEvent {
  enum Kind : uint8_t { started, launched, failed } kind = started;
  uint64_t at_ms = 0;
  uint64_t caster = 0;
  uint32_t spell = 0;
  uint8_t wire_id = 0;
  uint32_t cast_time_ms = 0;  // started only.
};

// A totem that stands: the slot the server gave it, the spell that placed it, and when its
// duration runs out (0: the server named no end). World::totems fills left_s, and says whether
// the server has shown us the totem's object (placed) and where it stands (x, y, z).
struct StandingTotem {
  uint8_t slot = 0;
  uint64_t guid = 0;
  uint32_t spell = 0;
  uint64_t until_ms = 0;
  double left_s = -1;
  bool placed = false;
  float x = 0, y = 0, z = 0;
};

struct Entity {
  uint64_t guid = 0;
  ObjectType type = ObjectType::object;

  // Last position the server stated, and when. Units on a spline are
  // somewhere along it; use position_at() for where they are now.
  bool has_position = false;
  Vec3 position;
  float orientation = 0;
  uint64_t position_ms = 0;
  uint32_t move_flags = 0;
  uint64_t transport = 0;
  Vec3 transport_offset;          // Where it stands on that transport.
  float transport_orientation = 0;
  // A scheduled transport's clock: milliseconds into its run when the server
  // described it to us, and when (our clock) that was.
  uint32_t path_progress = 0;
  uint64_t path_progress_ms = 0;
  uint32_t vehicle = 0;           // The kind of vehicle it is; 0: none.
  uint64_t rotation = 0;          // A game object's, packed as on the wire.
  std::array<float, kSpeedCount> speeds{};
  Spline spline;

  std::vector<Aura> auras;
  // A cast the server announced and has not yet resolved.
  uint32_t casting_spell = 0;
  uint8_t casting_wire_id = 0;
  uint64_t casting_until_ms = 0;
  // A channel the server announced (MSG_CHANNEL_START) and has not ended.
  // channeling_until_ms 0 with a channeling_spell: no end was given, the
  // channel runs on. No channeling_spell: nothing heard of.
  uint32_t channeling_spell = 0;
  uint64_t channeling_until_ms = 0;

  const Aura* aura(uint32_t spell) const {
    for (const Aura& a : auras)
      if (a.spell == spell) return &a;
    return nullptr;
  }

  // Raw update fields, indexed as on the wire. Unsent fields read as zero.
  std::vector<uint32_t> fields;
  uint64_t created_ms = 0, updated_ms = 0;

  uint32_t u32(uint16_t index) const { return index < fields.size() ? fields[index] : 0; }
  float f32(uint16_t index) const;
  uint64_t u64(uint16_t index) const {
    return static_cast<uint64_t>(u32(index)) | static_cast<uint64_t>(u32(static_cast<uint16_t>(index + 1))) << 32;
  }

  bool is_unit() const { return type == ObjectType::unit || type == ObjectType::player; }
  uint32_t entry() const { return u32(field::OBJECT_ENTRY); }
  uint32_t health() const { return u32(field::UNIT_HEALTH); }
  uint32_t max_health() const { return u32(field::UNIT_MAX_HEALTH); }
  uint32_t level() const { return u32(field::UNIT_LEVEL); }
  uint32_t power(size_t type_index) const { return u32(static_cast<uint16_t>(field::UNIT_POWER1 + type_index)); }
  uint32_t max_power(size_t type_index) const { return u32(static_cast<uint16_t>(field::UNIT_MAX_POWER1 + type_index)); }
  uint8_t race() const { return static_cast<uint8_t>(u32(field::UNIT_BYTES_0)); }
  uint8_t unit_class() const { return static_cast<uint8_t>(u32(field::UNIT_BYTES_0) >> 8); }
  uint8_t power_type() const { return static_cast<uint8_t>(u32(field::UNIT_BYTES_0) >> 24); }
  uint64_t target() const { return u64(field::UNIT_TARGET); }
  bool in_combat() const { return u32(field::UNIT_FLAGS) & field::kUnitFlagInCombat; }
  bool dead() const { return is_unit() && health() == 0; }

  Vec3 position_at(uint64_t now_ms) const;
};

// Change notifications, in the order the server caused them. Each call
// carries the entity after the change. This is the seam for the spectator
// stream and for incremental observation building.
class WorldListener {
 public:
  virtual ~WorldListener() = default;
  virtual void on_create(const Entity&, uint64_t /*now_ms*/) {}
  // `changed` lists the field indices written by this update.
  virtual void on_values(const Entity&, const std::vector<uint16_t>& /*changed*/, uint64_t /*now_ms*/) {}
  virtual void on_move(const Entity&, uint64_t /*now_ms*/) {}
  virtual void on_destroy(uint64_t /*guid*/, uint64_t /*now_ms*/) {}
  virtual void on_auras(const Entity&, uint64_t /*now_ms*/) {}
  virtual void on_combat(const CombatEvent&) {}
  virtual void on_cast(const CastEvent&) {}
  virtual void on_clear(uint64_t /*now_ms*/) {}
};

class World {
 public:
  struct Stats {
    uint64_t update_packets = 0, blocks = 0, creates = 0, value_updates = 0, moves = 0,
             destroys = 0, decode_errors = 0, aura_updates = 0, combat_events = 0;
  };

  void set_listener(WorldListener* listener) { listener_ = listener; }

  // SMSG_UPDATE_OBJECT / SMSG_COMPRESSED_UPDATE_OBJECT. Blocks decoded before
  // a malformed one stay applied; the rest of that packet is dropped.
  bool apply_update(ByteView body, bool compressed, uint64_t now_ms, std::string* error);
  // SMSG_DESTROY_OBJECT.
  void apply_destroy(ByteView body, uint64_t now_ms);
  // Any MSG_MOVE_* relayed for another unit: packed guid + movement info.
  // `landed`: a jump from one place to another (a boss that blinks about its room): it stands there.
  bool apply_player_move(ByteView body, uint64_t now_ms, bool landed = false);
  // SMSG_MONSTER_MOVE.
  bool apply_monster_move(ByteView body, uint64_t now_ms);
  // What follows the names in it and in SMSG_MONSTER_MOVE_TRANSPORT. No path: a stop.
  struct MonsterMove {
    Vec3 from;
    uint8_t kind = 0;
    float final_angle = 0;
    bool has_final_angle = false;
    Spline spline;
  };
  static bool read_monster_move(Reader& r, uint64_t now_ms, MonsterMove* move);
  // SMSG_AURA_UPDATE (one slot) and SMSG_AURA_UPDATE_ALL (every slot).
  bool apply_auras(ByteView body, bool all, uint64_t now_ms);
  // SMSG_ATTACKERSTATEUPDATE, SMSG_SPELLNONMELEEDAMAGELOG, SMSG_SPELLHEALLOG.
  bool apply_combat(uint16_t opcode, ByteView body, uint64_t now_ms);
  // SMSG_THREAT_UPDATE, SMSG_HIGHEST_THREAT_UPDATE, SMSG_THREAT_REMOVE, SMSG_THREAT_CLEAR: a creature's own list of whom
  // it is angry with, most first. `holder` is whom the last change of its mind named (0 until one is seen).
  struct Threat {
    uint64_t holder = 0, at_ms = 0;
    std::vector<std::pair<uint64_t, uint32_t>> list;
  };
  bool apply_threat(uint16_t opcode, ByteView body, uint64_t now_ms);
  const Threat* threat(uint64_t creature) const {
    auto it = threat_.find(creature);
    return it == threat_.end() ? nullptr : &it->second;
  }
  // A unit began a timed cast.
  void note_cast(const CastEvent& e);
  void begin_cast(uint64_t guid, uint32_t spell, uint8_t wire_id, uint32_t cast_time_ms, uint64_t now_ms);
  // A cast launched or failed. The unit's active cast is cleared only when
  // it is this very cast; an instant spell or a rejected second press leaves
  // the cast already underway alone.
  void end_cast(uint64_t guid, uint32_t spell, uint8_t wire_id, bool launched, uint64_t now_ms);
  // A unit began channeling: the spell, and the milliseconds it runs for
  // (0xffffffff: the server gave no end, the channel runs on).
  void begin_channel(uint64_t guid, uint32_t spell, uint32_t duration_ms, uint64_t now_ms);
  // MSG_CHANNEL_UPDATE: time 0 ends the channel; a larger number is the
  // milliseconds it has left and moves the end.
  void channel_update(uint64_t guid, uint32_t time_ms, uint64_t now_ms);
  // What wb.channeling answers for a unit: the spell it channels and the
  // seconds it has left (-1 when no end is known). Spell 0: channeling nothing.
  void channeling(uint64_t guid, uint64_t now_ms, uint32_t* spell, double* left_s) const;
  // SMSG_TOTEM_CREATED: a totem stands in `slot` for the duration the server named
  // (0xffffffff: it named no end). A new totem in the same slot replaces the one that was.
  // The server sends this only for our own totems, so every one of them is ours.
  void begin_totem(uint8_t slot, uint64_t guid, uint32_t spell, uint32_t duration_ms, uint64_t now_ms);
  // The totems still standing, with the seconds each has left. A totem whose guid receives a
  // destroy packet leaves the list; the server uses the one packet for a death and for an object
  // leaving our sight, so one that walked out of sight leaves too, until the server says it stands.
  std::vector<StandingTotem> totems(uint64_t now_ms) const;
  // The most recent combat lines, oldest first.
  const std::vector<CombatEvent>& combat_log() const { return combat_; }
  const std::vector<CastEvent>& cast_log() const { return casts_; }   // Started and launched, the last few hundred.

  // Our own body moved: the server does not echo that back to us.
  void apply_self_move(uint64_t guid, const Vec3& position, float orientation, uint32_t flags,
                       uint64_t now_ms);
  // Leaving the map or the session: everything known is stale.
  void clear(uint64_t now_ms);

  const Entity* find(uint64_t guid) const;
  const std::vector<Entity>& entities() const { return entities_; }
  std::unordered_map<uint64_t, Threat> threat_;
  size_t count(ObjectType type) const { return counts_[static_cast<size_t>(type)]; }
  const Stats& stats() const { return stats_; }

  // Units and players within `radius` of `origin`, nearest first.
  std::vector<const Entity*> units_near(const Vec3& origin, float radius, uint64_t now_ms) const;

 private:
  Entity* find_mutable(uint64_t guid);
  Entity& create(uint64_t guid, ObjectType type, uint64_t now_ms);
  void remove(uint64_t guid, uint64_t now_ms);
  bool read_movement(Reader& r, Entity* entity, uint64_t now_ms);
  bool read_values(Reader& r, Entity* entity);

  std::vector<Entity> entities_;
  std::unordered_map<uint64_t, uint32_t> index_;
  std::array<size_t, kObjectTypeCount> counts_{};
  std::vector<uint16_t> changed_;  // Scratch, reused across updates.
  std::vector<CombatEvent> combat_;
  std::vector<CastEvent> casts_;
  std::vector<StandingTotem> totems_;   // Our standing totems, one entry per slot.
  Bytes inflated_;                 // Scratch, reused across packets.
  WorldListener* listener_ = nullptr;
  Stats stats_;
};

// Shared with the movement layer: reads one MovementInfo, the structure that
// leads every movement packet. Returns false on truncation.
struct MovementInfo {
  uint32_t flags = 0;
  uint16_t extra_flags = 0;
  uint32_t time = 0;
  Vec3 position;
  float orientation = 0;
  uint64_t transport = 0;
  Vec3 transport_offset;
  float transport_orientation = 0;
  uint32_t transport_time = 0;
  uint8_t transport_seat = 0;
  float pitch = 0;
  uint32_t fall_time = 0;
  float jump_velocity = 0, jump_sin = 0, jump_cos = 0, jump_xy_speed = 0;
  float spline_elevation = 0;
};
bool read_movement_info(Reader& r, MovementInfo* info);

}  // namespace wb
