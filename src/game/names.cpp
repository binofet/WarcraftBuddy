#include "game/names.h"

namespace wb {
namespace {
constexpr uint8_t kWanted = 1, kRequested = 2, kAbsent = 3;

std::vector<uint32_t> take(std::unordered_map<uint32_t, uint8_t>& state, size_t max) {
  std::vector<uint32_t> out;
  for (auto& [entry, s] : state) {
    if (out.size() == max) break;
    if (s == kWanted) {
      s = kRequested;
      out.push_back(entry);
    }
  }
  return out;
}
}  // namespace

Names& Names::get() {
  static Names names;
  return names;
}

const CreatureName* Names::creature(uint32_t entry) {
  if (!entry) return nullptr;
  if (auto it = creatures_.find(entry); it != creatures_.end()) return &it->second;
  creature_state_.emplace(entry, kWanted);
  return nullptr;
}

const ItemName* Names::item(uint32_t entry) {
  if (!entry) return nullptr;
  if (auto it = items_.find(entry); it != items_.end()) return &it->second;
  item_state_.emplace(entry, kWanted);
  return nullptr;
}

std::vector<uint32_t> Names::take_wanted_creatures(size_t max) { return take(creature_state_, max); }
std::vector<uint32_t> Names::take_wanted_items(size_t max) { return take(item_state_, max); }

bool Names::apply_creature(ByteView body) {
  Reader r(body);
  uint32_t entry = r.u32();
  if (!r.ok()) return false;
  if (entry & 0x80000000u) {
    creature_state_[entry & 0x7fffffffu] = kAbsent;
    return true;
  }
  CreatureName c;
  c.name = std::string(r.cstr());
  r.cstr(), r.cstr(), r.cstr();  // Alternate names.
  c.subname = std::string(r.cstr());
  r.cstr();  // Cursor icon.
  r.u32();   // Type flags.
  c.type = r.u32();
  c.family = r.u32();
  c.rank = r.u32();
  if (!r.ok()) return false;
  creatures_[entry] = std::move(c);
  creature_state_.erase(entry);
  return true;
}

bool Names::apply_item(ByteView body) {
  Reader r(body);
  uint32_t entry = r.u32();
  if (!r.ok()) return false;
  if (entry & 0x80000000u) {
    item_state_[entry & 0x7fffffffu] = kAbsent;
    return true;
  }
  ItemName item;
  item.item_class = r.u32();
  item.subclass = r.u32();
  r.u32();  // Sound override.
  item.name = std::string(r.cstr());
  r.cstr(), r.cstr(), r.cstr();
  r.u32();  // Display.
  item.quality = r.u32();
  if (!r.ok()) return false;
  items_[entry] = std::move(item);
  item_state_.erase(entry);
  return true;
}

}  // namespace wb
