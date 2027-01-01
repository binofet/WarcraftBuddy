// Update-field indices for 3.3.5a (12340). Only the ones wb reads are named;
// every field the server sends is stored regardless.
#pragma once
#include <cstdint>

namespace wb::field {
enum : uint16_t {
  OBJECT_GUID = 0x00,  // 2 words
  OBJECT_TYPE = 0x02,
  OBJECT_ENTRY = 0x03,
  OBJECT_SCALE_X = 0x04,
  OBJECT_END = 0x06,

  UNIT_CHARM = 0x06,          // 2
  UNIT_SUMMON = 0x08,         // 2
  UNIT_CRITTER = 0x0a,        // 2: the companion (vanity pet) following us
  UNIT_CHARMED_BY = 0x0c,     // 2
  UNIT_SUMMONED_BY = 0x0e,    // 2
  UNIT_CREATED_BY = 0x10,     // 2
  UNIT_TARGET = 0x12,         // 2
  UNIT_CHANNEL_OBJECT = 0x14, // 2
  UNIT_CHANNEL_SPELL = 0x16,
  UNIT_BYTES_0 = 0x17,        // race, class, gender, power type
  UNIT_HEALTH = 0x18,
  UNIT_POWER1 = 0x19,         // mana, rage, focus, energy, happiness, runes, runic power
  UNIT_MAX_HEALTH = 0x20,
  UNIT_MAX_POWER1 = 0x21,
  UNIT_LEVEL = 0x36,
  UNIT_FACTION_TEMPLATE = 0x37,
  UNIT_FLAGS = 0x3b,
  UNIT_FLAGS_2 = 0x3c,
  UNIT_AURA_STATE = 0x3d,       // The aura states the server reports: state n is bit n-1.
  UNIT_BOUNDING_RADIUS = 0x41,
  UNIT_COMBAT_REACH = 0x42,
  UNIT_DISPLAY_ID = 0x43,
  UNIT_NATIVE_DISPLAY_ID = 0x44,
  UNIT_MOUNT_DISPLAY_ID = 0x45,
  UNIT_BYTES_1 = 0x4a,        // stand state, ...
  UNIT_PETNUMBER = 0x4b,             // 0: no name of its own
  UNIT_PET_NAME_TIMESTAMP = 0x4c,
  UNIT_DYNAMIC_FLAGS = 0x4f,
  UNIT_CREATED_BY_SPELL = 0x51,
  UNIT_NPC_FLAGS = 0x52,
  UNIT_BASE_MANA = 0x78,
  UNIT_BYTES_2 = 0x7a,         // sheath, PvP flags (0x400: free-for-all), ...
  ITEM_OWNER = 0x06,           // 2
  ITEM_STACK_COUNT = 0x0e,
  ITEM_ENCHANTMENT = 0x16,     // the permanent enchantment's id; then its duration and charges, then the temporary one's three...
  ITEM_DURABILITY = 0x3c,
  ITEM_MAX_DURABILITY = 0x3d,
  CONTAINER_NUM_SLOTS = 0x40,
  CONTAINER_SLOTS = 0x42,      // 36 x 2: item guids
  CORPSE_OWNER = 0x06,
  PLAYER_QUEST_LOG = 0x9e,     // 25 x 5: id, state, four 16-bit counts, time
  PLAYER_INV_SLOTS = 0x144,    // 118 x 2: equipment 0-18, bags 19-22, backpack 23-38, bank 39-66, its bags 67-73, buy-back 74-85, keys 86-117
  UNIT_END = 0x94,

  PLAYER_FLAGS = 0x96,
  PLAYER_XP = 0x27a,
  PLAYER_NEXT_LEVEL_XP = 0x27b,
  PLAYER_SKILL_INFO = 0x27c,   // 128 x 3: id | step << 16, value | max << 16, bonuses
  PLAYER_CHARACTER_POINTS1 = 0x3fc,  // Talent points not yet spent.
  PLAYER_BYTES_2 = 0x9a,       // facial hair, unused, bank bag places bought, rest state
  PLAYER_COINAGE = 0x492,
  PLAYER_SELF_RES_SPELL = 0x4af,     // What would raise us from the dead by ourselves (a soulstone, an ankh); 0: nothing.
  PLAYER_LIFETIME_KILLS = 0x4cc,     // Honorable kills in all.
  PLAYER_HONOR = 0x4fd,              // Honor points to spend.
  PLAYER_ARENA_POINTS = 0x4fe,
  PLAYER_END = 0x52e,

  GAMEOBJECT_CREATED_BY = 0x06, // 2
  GAMEOBJECT_DISPLAY_ID = 0x08,
  GAMEOBJECT_FLAGS = 0x09,
  GAMEOBJECT_DYNAMIC = 0x0e,
  GAMEOBJECT_FACTION = 0x0f,
  GAMEOBJECT_LEVEL = 0x10,
  GAMEOBJECT_BYTES_1 = 0x11,    // state, type, art kit, animation progress
  GAMEOBJECT_END = 0x12,
};

// UNIT_FLAGS bits wb cares about.
constexpr uint32_t kUnitFlagInCombat = 0x00080000;
constexpr uint32_t kUnitFlagNotSelectable = 0x02000000;
// UNIT_DYNAMIC_FLAGS
constexpr uint32_t kDynLootable = 0x1, kDynTappedByOther = 0x4, kDynDead = 0x20;
}  // namespace wb::field

namespace wb::moveflag {
constexpr uint32_t kForward = 0x1, kBackward = 0x2, kStrafeLeft = 0x4, kStrafeRight = 0x8,
                   kTurnLeft = 0x10, kTurnRight = 0x20, kWalking = 0x100, kOnTransport = 0x200,
                   kRoot = 0x800, kFalling = 0x1000, kSwimming = 0x200000, kFlying = 0x2000000,
                   kSplineElevation = 0x4000000, kSplineEnabled = 0x8000000;
constexpr uint32_t kPitchMask = 0x02200000;
constexpr uint16_t kExtraAlwaysAllowPitching = 0x20, kExtraInterpolatedMovement = 0x400;
}  // namespace wb::moveflag
