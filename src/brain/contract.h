// The brain contract: what a character perceives and what it can ask for.
//
// One contract serves every kind of brain. The structs are fixed-size,
// packed, little-endian and free of pointers, so the same bytes are a C++
// struct in-process, a datagram to an inference service, a row in a training
// log and a tensor after a reshape. Variable-length things are fixed slot
// arrays with a count; empty slots are zero.
//
// Observations state facts as the server gave them (raw flags, faction ids,
// entry ids). They do not say who is an enemy or what is worth doing: that
// is the brain's judgement.
//
// Changing a layout means bumping kVersion. Readers must check magic,
// version and size.
#pragma once
#include <cstdint>

namespace wb::brain {

constexpr uint32_t kObservationMagic = 0x3153424f;  // "OBS1"
constexpr uint32_t kActionsMagic = 0x31544341;      // "ACT1"
constexpr uint16_t kVersion = 3;

constexpr int kUnitSlots = 24;      // Nearest units, nearest first.
constexpr int kSelfAuraSlots = 16;
constexpr int kUnitAuraSlots = 4;
constexpr int kBarSlots = 12;       // The spells this character watches cooldowns for.
constexpr int kPartySlots = 4;      // Party members other than this character.
constexpr int kPressSlots = 4;      // Most recent presses, newest first.
constexpr float kViewYards = 60.0f; // Units beyond this are not observed, party members excepted.

#pragma pack(push, 1)

struct ObsAura {            // 12 bytes
  uint32_t spell;
  float remaining_s;        // -1 when the aura has no timer.
  uint8_t stacks;
  uint8_t harmful;
  uint8_t mine;             // Cast by this character.
  uint8_t pad;
};

struct ObsBar {             // 28 bytes
  uint32_t spell;
  float cooldown_s;         // Server-stated cooldown left; 0 when none is known.
  uint32_t cost;            // In power units, for this character; 0 without spell data.
  float cast_time_s;        // Base cast time from the spell data.
  float range;              // Maximum range against an enemy; 0 for self or melee-reach spells.
  float range_friend;
  uint8_t known;            // In the spellbook.
  uint8_t power_type;
  uint8_t has_data;         // The four fields above come from the client data files.
  uint8_t pad;
};

struct ObsLoot {            // 24 bytes: the most recent loot attempt.
  uint64_t guid;
  uint32_t id;              // 0 when there has been none.
  uint32_t gold;            // Copper offered.
  float age_s;
  uint8_t stage;            // 0 not_sent 1 opening 2 taking 3 done 4 failed 5 unknown
  uint8_t items_taken;
  uint8_t items_left;
  uint8_t error;            // Server loot error when failed.
};

struct ObsPress {           // 24 bytes
  uint64_t id;
  uint32_t spell;
  uint32_t tag;             // The tag the brain put on the action.
  float age_s;
  uint8_t stage;            // 0 not_sent 1 sent 2 started 3 launched 4 failed 5 unknown
  uint8_t fail_reason;      // Server SpellCastResult when failed.
  uint8_t interrupted;
  uint8_t pad;
};

struct ObsUnit {            // 144 bytes
  uint64_t guid;
  uint64_t target;          // Who it is targeting.
  uint32_t entry;           // Creature template; 0 for players.
  uint32_t health, max_health;
  uint32_t power, max_power;
  uint32_t unit_flags, npc_flags, dynamic_flags, faction;
  uint32_t casting_spell;
  float cast_remaining_s;
  float x, y, z;            // World position now.
  float distance;           // Yards from this character.
  float bearing;            // Radians off this character's facing; 0 is dead ahead, + is left.
  float orientation;
  float combat_reach;
  uint8_t level;
  uint8_t is_player;
  uint8_t power_type;
  uint8_t moving;
  uint8_t unit_class;
  uint8_t race;
  uint8_t targeting_me;
  uint8_t in_party;
  ObsAura auras[kUnitAuraSlots];
};

struct ObsMember {          // 64 bytes
  uint64_t guid;
  uint32_t health, max_health;  // From the unit when in view, else from party stats (may be 0).
  uint32_t power, max_power;
  float x, y, z;            // z is 0 when the member is out of view.
  float distance;           // Flat distance when out of view.
  uint8_t online;
  uint8_t in_view;
  uint8_t dead;
  uint8_t power_type;
  uint8_t level;
  uint8_t unit_slot;        // Index into units[] when in view, else 255.
  uint8_t is_leader;
  uint8_t has_position;
  char name[16];            // NUL-padded.
};

struct Observation {
  uint32_t magic;
  uint16_t version;
  uint16_t unit_count;
  uint32_t size;            // sizeof(Observation)
  uint32_t map;
  uint64_t tick;            // Counts this character's brain ticks.
  uint64_t time_ms;         // Monotonic, this machine.
  uint64_t guid;
  uint64_t attack_target;   // Auto-attack target the server last confirmed, or 0.
  uint64_t party_leader;    // 0 when not in a group.
  float x, y, z, orientation;
  uint32_t health, max_health;
  uint32_t power, max_power;
  uint32_t casting_spell;
  float cast_remaining_s;
  float move_remaining_yd;  // Left on the current path; 0 when standing.
  float run_speed;
  uint8_t level, unit_class, race, power_type;
  uint8_t moving, attacking, rooted, in_combat;
  uint8_t dead;
  uint8_t party_count;      // Members in party[], this character not counted.
  uint8_t is_leader;
  uint8_t pending_invite;   // Someone has invited this character to a group.
  uint32_t money;           // Copper.
  uint32_t base_mana;
  uint32_t pad;
  ObsBar bar[kBarSlots];
  ObsPress presses[kPressSlots];
  ObsLoot loot;
  ObsAura auras[kSelfAuraSlots];
  ObsMember party[kPartySlots];
  ObsUnit units[kUnitSlots];
};

enum ActionKind : uint8_t {
  kNone = 0,
  kMoveTo = 1,       // x, y, z
  kApproach = 2,     // guid; param = stop distance in yards
  kStop = 3,
  kFace = 4,         // param = radians
  kFaceUnit = 5,     // guid
  kCast = 6,         // spell; guid (0 = self/untargeted); flags bit 0: ground target at x, y, z
  kCancelCast = 7,   // spell
  kAttack = 8,       // guid
  kStopAttack = 9,
  kAcceptInvite = 10,
  kDeclineInvite = 11,
  kLeaveParty = 12,
  kLoot = 13,        // guid: open it, take everything, close it
  kActionKinds
};
constexpr uint8_t kActionGroundTarget = 0x01;

struct Action {             // 40 bytes
  uint8_t kind;
  uint8_t flags;
  uint16_t pad;
  uint32_t tag;             // Brain's own label; comes back on the press.
  uint32_t spell;
  float param;
  uint64_t guid;
  float x, y, z;
  uint32_t pad2;
};

// Body of a bus::kActions datagram: this header, then `count` Actions.
struct ActionsHeader {      // 16 bytes
  uint32_t magic;
  uint16_t version;
  uint16_t count;
  uint64_t tick;            // The observation tick being answered.
};

#pragma pack(pop)

static_assert(sizeof(ObsAura) == 12);
static_assert(sizeof(ObsBar) == 28);
static_assert(sizeof(ObsLoot) == 24);
static_assert(sizeof(ObsPress) == 24);
static_assert(sizeof(ObsUnit) == 144);
static_assert(sizeof(ObsMember) == 64);
static_assert(sizeof(Observation) == 128 + 28 * kBarSlots + 24 * kPressSlots + 24 + 12 * kSelfAuraSlots +
                                          64 * kPartySlots + 144 * kUnitSlots);
static_assert(sizeof(Action) == 40);
static_assert(sizeof(ActionsHeader) == 16);

}  // namespace wb::brain
