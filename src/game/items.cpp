#include "game/items.h"

#include <unordered_set>

#include "game/update_fields.h"

namespace wb {

const HeldItem* Holdings::find(uint64_t guid) const {
  for (const HeldItem& item : items)
    if (item.guid == guid) return &item;
  return nullptr;
}

const HeldItem* Holdings::first_of(uint32_t entry) const {
  const HeldItem* worn = nullptr;
  for (const HeldItem& item : items) {
    if (item.entry != entry) continue;
    if (!item.worn()) return &item;
    if (!worn) worn = &item;
  }
  return worn;
}

uint32_t Holdings::count_of(uint32_t entry) const {
  uint32_t n = 0;
  for (const HeldItem& item : items)
    if (item.entry == entry) n += item.count;
  return n;
}

uint32_t Holdings::damaged() const {
  uint32_t n = 0;
  for (const HeldItem& item : items) n += item.durability < item.max_durability;
  return n;
}

namespace {
std::unordered_set<uint32_t>& special_bags() {
  static std::unordered_set<uint32_t> set;
  return set;
}
}  // namespace

void note_special_bag(uint32_t entry) { special_bags().insert(entry); }

namespace {
HeldItem item_at(const Entity* e, uint64_t guid, uint8_t bag, uint8_t slot) {
  HeldItem item;
  item.guid = guid;
  item.bag = bag;
  item.slot = slot;
  if (e) {
    item.entry = e->entry();
    item.count = e->u32(field::ITEM_STACK_COUNT) ? e->u32(field::ITEM_STACK_COUNT) : 1;
    item.durability = e->u32(field::ITEM_DURABILITY);
    item.max_durability = e->u32(field::ITEM_MAX_DURABILITY);
  }
  return item;
}
}  // namespace

const HeldItem* Banked::find(uint64_t guid) const {
  for (const HeldItem& item : items)
    if (item.guid == guid) return &item;
  return nullptr;
}

const HeldItem* Banked::first_of(uint32_t entry) const {
  for (const HeldItem& item : items)
    if (item.entry == entry) return &item;
  return nullptr;
}

uint32_t Banked::count_of(uint32_t entry) const {
  uint32_t n = 0;
  for (const HeldItem& item : items)
    if (item.entry == entry) n += item.count;
  return n;
}

Banked banked(const World& world, uint64_t self) {
  constexpr uint8_t kFirst = 39, kFirstBag = kBankBagStart, kEnd = kBankBagStart + kBankBagPlaces;   // 39: BANK_SLOT_ITEM_START.
  Banked out;
  const Entity* me = world.find(self);
  if (!me) return out;
  out.bag_places = (me->u32(field::PLAYER_BYTES_2) >> 16) & 0xff;
  for (uint8_t slot = kFirst; slot < kEnd; ++slot) {
    uint64_t guid = me->u64(static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * slot));
    if (!guid) {
      out.free_slots += slot < kFirstBag;
      if (slot >= kFirstBag && !out.next_bag_slot) out.next_bag_slot = slot;
      continue;
    }
    const Entity* e = world.find(guid);
    out.items.push_back(item_at(e, guid, 255, slot));
    if (slot < kFirstBag || !e) continue;
    uint32_t slots = e->u32(field::CONTAINER_NUM_SLOTS);
    bool general = !special_bags().count(e->entry());
    for (uint8_t i = 0; i < slots && i < 36; ++i) {   // 36: the places a bag has fields for.
      uint64_t inside = e->u64(static_cast<uint16_t>(field::CONTAINER_SLOTS + 2 * i));
      if (inside) out.items.push_back(item_at(world.find(inside), inside, slot, i));
      else out.free_slots += general;
    }
  }
  return out;
}

Holdings holdings(const World& world, uint64_t self) {
  Holdings out;
  const Entity* me = world.find(self);
  if (!me) return out;
  auto add = [&](uint64_t guid, uint8_t bag, uint8_t slot) -> const Entity* {
    const Entity* e = world.find(guid);
    out.items.push_back(item_at(e, guid, bag, slot));
    return e;
  };
  for (uint8_t slot = 0; slot < 39; ++slot) {
    uint64_t guid = me->u64(static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * slot));
    if (!guid) {
      out.free_slots += slot >= 23;
      if (slot >= 23 && !out.has_free) out.has_free = true, out.free_bag = 255, out.free_slot = slot;
      continue;
    }
    const Entity* e = add(guid, 255, slot);
    if (slot < 19 || slot >= 23 || !e) continue;
    uint32_t slots = e->u32(field::CONTAINER_NUM_SLOTS);
    bool general = !special_bags().count(e->entry());   // Ragsyn, 23 Dec 2026: 6 free slots, all in a quiver.
    for (uint8_t i = 0; i < slots && i < 36; ++i) {
      uint64_t inside = e->u64(static_cast<uint16_t>(field::CONTAINER_SLOTS + 2 * i));
      if (inside) add(inside, slot, i);
      else {
        out.free_slots += general;
        if (general && !out.has_free) out.has_free = true, out.free_bag = slot, out.free_slot = i;
      }
    }
  }
  // The key ring: slots 86 to 117 on the character (after the backpack come the bank's 28 slots, its
  // 7 bags and 12 buy-back slots). A looted key goes there, not to a bag: the Scarlet Key was held
  // and nothing knew it (dga, 25 Dec 2026). Never free slots: nothing but keys can go in them.
  for (uint8_t slot = 86; slot < 118; ++slot) {
    uint64_t guid = me->u64(static_cast<uint16_t>(field::PLAYER_INV_SLOTS + 2 * slot));
    if (guid) add(guid, 255, slot);
  }
  return out;
}

std::vector<LoggedQuest> quest_log(const World& world, uint64_t self) {
  std::vector<LoggedQuest> out;
  const Entity* me = world.find(self);
  if (!me) return out;
  for (uint8_t slot = 0; slot < 25; ++slot) {
    auto base = static_cast<uint16_t>(field::PLAYER_QUEST_LOG + 5 * slot);
    LoggedQuest q;
    q.id = me->u32(base);
    if (!q.id) continue;
    q.slot = slot;
    uint32_t state = me->u32(static_cast<uint16_t>(base + 1));
    q.complete = state & 1;
    q.failed = state & 2;
    uint32_t low = me->u32(static_cast<uint16_t>(base + 2)), high = me->u32(static_cast<uint16_t>(base + 3));
    q.counts[0] = static_cast<uint16_t>(low);
    q.counts[1] = static_cast<uint16_t>(low >> 16);
    q.counts[2] = static_cast<uint16_t>(high);
    q.counts[3] = static_cast<uint16_t>(high >> 16);
    out.push_back(q);
  }
  return out;
}

}  // namespace wb
