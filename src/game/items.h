// What the character holds and what it has been asked to do, read straight
// from its own update fields. Nothing here is kept: each call looks again.
#pragma once
#include <cstdint>
#include <vector>

#include "game/world.h"

namespace wb {

struct HeldItem {
  uint64_t guid = 0;
  uint32_t entry = 0, count = 1, durability = 0, max_durability = 0;
  uint8_t bag = 255;   // 255: the character itself (equipment and backpack); 19-22: a bag.
  uint8_t slot = 0;    // On the character: 0-18 worn, 19-22 bags, 23-38 backpack, 86-117 key ring.
  bool worn() const { return bag == 255 && slot < 19; }
  bool is_bag() const { return bag == 255 && slot >= 19 && slot < 23; }
};

struct Holdings {
  std::vector<HeldItem> items;
  uint32_t free_slots = 0;   // Empty backpack and bag slots.
  bool has_free = false;     // The first of them, for a split: bag and slot as in HeldItem.
  uint8_t free_bag = 255, free_slot = 0;
  const HeldItem* find(uint64_t guid) const;
  const HeldItem* first_of(uint32_t entry) const;  // Unworn first.
  uint32_t count_of(uint32_t entry) const;
  uint32_t damaged() const;
};
Holdings holdings(const World& world, uint64_t self);

// AzerothCore, Player.h: BANK_SLOT_BAG_START and BANK_SLOT_BAG_END.
constexpr uint8_t kBankBagStart = 67, kBankBagPlaces = 7;

// What lies in the bank. The server tells it at login with the rest of what is ours, so it is known
// wherever we stand; only moving things needs a banker. A type of its own: nothing here is carried,
// and none of its free places is a free slot of ours.
struct Banked {
  std::vector<HeldItem> items;   // bag 255: slot 39-66 the bank's own places, 67-73 its bags; else bag is 67-73.
  uint32_t free_slots = 0;       // Empty places, those of the bank's bags too (not of special ones).
  uint32_t bag_places = 0;       // Places for a bag that are bought, of kBankBagPlaces; the first one is slot 67.
  uint8_t next_bag_slot = 0;     // The first of slots 67-73 without a bag, bought or not; 0 when each has one.
  const HeldItem* find(uint64_t guid) const;
  const HeldItem* first_of(uint32_t entry) const;
  uint32_t count_of(uint32_t entry) const;
};
Banked banked(const World& world, uint64_t self);
// A quiver, ammo pouch, soul bag or profession bag takes only its own kind of item, so its
// empty slots are not room for a trade, loot or a purchase. Told once the item's data is known.
void note_special_bag(uint32_t entry);

struct LoggedQuest {
  uint8_t slot = 0;
  uint32_t id = 0;
  bool complete = false, failed = false;
  uint16_t counts[4] = {};
};
std::vector<LoggedQuest> quest_log(const World& world, uint64_t self);

}  // namespace wb
