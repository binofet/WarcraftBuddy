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
std::vector<uint32_t> Names::take_wanted_quests(size_t max) { return take(quest_state_, max); }

std::vector<uint32_t> Names::take_wanted_objects(size_t max) { return take(object_state_, max); }

const ObjectName* Names::object(uint32_t entry) {
  if (!entry) return nullptr;
  if (auto it = objects_.find(entry); it != objects_.end()) return &it->second;
  object_state_.emplace(entry, kWanted);
  return nullptr;
}

bool Names::apply_object(ByteView body) {
  Reader r(body);
  uint32_t entry = r.u32();
  if (!r.ok()) return false;
  if (entry & 0x80000000u) {
    object_state_[entry & 0x7fffffffu] = kAbsent;
    return true;
  }
  ObjectName o;
  o.type = r.u32();
  r.u32();  // Display.
  o.name = std::string(r.cstr());
  r.cstr(), r.cstr(), r.cstr();  // Alternate names.
  r.cstr(), r.cstr(), r.cstr();  // Icon, cast bar caption, unused.
  for (uint32_t& d : o.data) d = r.u32();
  r.f32();  // Scale.
  if (!r.ok()) return false;
  for (uint32_t& item : o.quest_items) item = r.u32();  // Absent on older servers: stays zero.
  objects_[entry] = std::move(o);
  object_state_.erase(entry);
  return true;
}

const QuestInfo* Names::quest(uint32_t id) {
  if (!id) return nullptr;
  if (auto it = quests_.find(id); it != quests_.end()) return &it->second;
  quest_state_.emplace(id, kWanted);
  return nullptr;
}

bool Names::apply_quest(ByteView body) {
  Reader r(body);
  uint32_t id = r.u32();
  if (!r.ok()) return false;
  if (id & 0x80000000u) {
    quest_state_[id & 0x7fffffffu] = kAbsent;
    return true;
  }
  QuestInfo q;
  r.u32();  // Method.
  q.level = static_cast<int32_t>(r.u32());
  r.skip(23 * 4);                    // The rest of the 26-word header.
  r.skip(4 * 8 + 6 * 8 + 5 * 4 * 3); // Rewards, reward choices, reputation.
  r.skip(16);                        // Map point.
  q.title = std::string(r.cstr());
  q.objectives = std::string(r.cstr());
  r.cstr(), r.cstr(), r.cstr();      // Details, end text, completed text.
  for (uint8_t i = 0; i < 4; ++i) {
    uint32_t target = r.u32(), count = r.u32();
    r.u32(), r.u32();                // Item the target drops, and how many.
    if (!target) continue;
    QuestObjective o;
    o.kind = target & 0x80000000u ? QuestObjective::gameobject : QuestObjective::creature;
    o.target = target & 0x7fffffffu;
    o.count = count;
    o.log_index = i;
    q.needs.push_back(std::move(o));
  }
  for (uint8_t i = 0; i < 6; ++i) {
    uint32_t item = r.u32(), count = r.u32();
    if (!item) continue;
    QuestObjective o;
    o.kind = QuestObjective::item;
    o.target = item;
    o.count = count;
    q.needs.push_back(std::move(o));
  }
  for (uint8_t i = 0; i < 4; ++i) {
    std::string text(r.cstr());
    for (QuestObjective& o : q.needs)
      if (o.kind != QuestObjective::item && o.log_index == i) o.text = text;
  }
  if (!r.ok() || q.title.empty()) return false;
  quests_[id] = std::move(q);
  quest_state_.erase(id);
  return true;
}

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
  // Everything below is optional: a short packet keeps the name.
  r.u32(), r.u32();  // Flags.
  item.buy_price = r.u32();
  item.sell_price = r.u32();
  item.inventory_type = r.u32();
  r.u32(), r.u32();  // Allowed classes and races.
  item.item_level = r.u32();
  item.required_level = r.u32();
  r.skip(7 * 4);     // Skill, spell, honor, city and reputation requirements.
  r.u32();           // Most that can be carried.
  item.stackable = r.u32();
  item.bag_slots = r.u32();
  uint32_t stats = r.u32();
  if (stats <= 10) {
    r.skip(size_t{stats} * 8);
    r.u32(), r.u32();  // Scaling.
    item.damage_min = r.f32();
    item.damage_max = r.f32();
    r.u32();
    r.skip(12);        // Second damage.
    item.armor = r.u32();
    r.skip(6 * 4);     // Resistances.
    item.delay_ms = r.u32();
    r.u32();           // Ammunition type.
    r.f32();           // Ranged range.
    for (int i = 0; i < 5; ++i) {
      uint32_t spell = r.u32(), trigger = r.u32();
      r.skip(16);
      if (spell && trigger == 0 && !item.use_spell) item.use_spell = spell;  // Trigger 0: on use.
    }
    item.complete = r.ok();
  }
  if (!item.complete) {
    ItemName plain;
    plain.name = item.name, plain.item_class = item.item_class, plain.subclass = item.subclass;
    plain.quality = item.quality;
    item = std::move(plain);
  }
  items_[entry] = std::move(item);
  item_state_.erase(entry);
  return true;
}

}  // namespace wb
