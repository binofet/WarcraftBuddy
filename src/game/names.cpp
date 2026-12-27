#include "game/items.h"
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

std::vector<uint32_t> Names::take_wanted_pois(size_t max) { return take(poi_state_, max); }

const std::vector<QuestPoi>* Names::quest_poi(uint32_t quest) {
  if (!quest) return nullptr;
  if (auto it = pois_.find(quest); it != pois_.end()) return &it->second;
  poi_state_.emplace(quest, kWanted);
  return nullptr;
}

bool Names::apply_quest_poi(ByteView body) {
  Reader r(body);
  uint32_t quests = r.u32();
  for (uint32_t q = 0; q < quests && r.ok(); ++q) {
    uint32_t id = r.u32(), count = r.u32();
    std::vector<QuestPoi> out;
    for (uint32_t i = 0; i < count && r.ok(); ++i) {
      QuestPoi poi;
      r.u32();  // The server's own id for the area.
      poi.objective = static_cast<int32_t>(r.u32());
      poi.map = r.u32();
      poi.area = r.u32();
      r.u32(), r.u32(), r.u32();  // Floor and two unknowns.
      uint32_t points = r.u32();
      if (points > 64) return false;
      for (uint32_t p = 0; p < points && r.ok(); ++p) {
        int32_t x = static_cast<int32_t>(r.u32()), y = static_cast<int32_t>(r.u32());
        poi.points.emplace_back(x, y);
      }
      out.push_back(std::move(poi));
    }
    if (!r.ok()) return false;
    pois_[id] = std::move(out);
    poi_state_.erase(id);
  }
  return r.ok();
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
  q.min_level = static_cast<int32_t>(r.u32());
  q.sort = static_cast<int32_t>(r.u32());
  q.type = r.u32();
  q.players = r.u32();
  r.skip(4 * 4);                     // Two reputation pairs.
  q.next_in_chain = r.u32();
  r.skip(3 * 4);                     // Experience row, money, money at the level cap.
  q.reward_spell = r.u32();
  q.reward_spell_cast = r.u32();
  r.skip(9 * 4);                     // The rest of the 26-word header.
  for (auto& reward : q.reward_items) reward[0] = r.u32(), reward[1] = r.u32();
  for (auto& choice : q.reward_choices) choice[0] = r.u32(), choice[1] = r.u32();
  r.skip(5 * 4 * 3);                 // Reputation.
  q.point_map = r.u32();
  q.point_x = r.f32(), q.point_y = r.f32();
  r.u32();                           // Map point option.
  q.title = std::string(r.cstr());
  q.objectives = std::string(r.cstr());
  r.cstr(), r.cstr(), r.cstr();      // Details, end text, completed text.
  for (uint8_t i = 0; i < 4; ++i) {
    uint32_t target = r.u32(), count = r.u32();
    uint32_t drop = r.u32();
    r.u32();                         // How many of it.
    if (!target) continue;
    QuestObjective o;
    o.drop_item = drop;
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
  c.type_flags = r.u32();
  c.type = r.u32();
  c.family = r.u32();
  c.rank = r.u32();
  if (!r.ok()) return false;
  r.skip(2 * 4 + 4 * 4 + 2 * 4 + 1);  // Kill credits, models, health and mana modifiers, racial leader.
  if (r.remaining() >= 24)
    for (uint32_t& item : c.quest_items) item = r.u32();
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
  item.classes = r.u32();
  r.u32();           // Allowed races.
  item.item_level = r.u32();
  item.required_level = r.u32();
  r.skip(7 * 4);     // Skill, spell, honor, city and reputation requirements.
  r.u32();           // Most that can be carried.
  item.stackable = r.u32();
  item.bag_slots = r.u32();
  uint32_t stats = r.u32();
  if (stats <= 10) {
    for (uint32_t i = 0; i < stats; ++i) {
      uint32_t type = r.u32();
      item.stats.emplace_back(type, static_cast<int32_t>(r.u32()));
    }
    r.u32(), r.u32();  // Scaling.
    item.damage_min = r.f32();
    item.damage_max = r.f32();
    r.u32();
    r.skip(12);        // Second damage.
    item.armor = r.u32();
    for (uint32_t& resist : item.resist) resist = r.u32();
    item.delay_ms = r.u32();
    r.u32();           // Ammunition type.
    r.f32();           // Ranged range.
    for (int i = 0; i < 5; ++i) {
      uint32_t spell = r.u32(), trigger = r.u32();
      r.skip(16);
      if (spell && trigger == 0 && !item.use_spell) item.use_spell = spell;  // Trigger 0: on use.
      if (spell && trigger == 1) item.worn_spells.push_back(spell);                    // 1: while worn.
      // 6: what is learned from it. Using such an item casts one general spell for all of them (483 or 55884).
      if (static_cast<int32_t>(spell) > 0 && trigger == 6 && !item.teaches) item.teaches = spell;
    }
    item.complete = r.ok();
    r.u32();           // Binding.
    r.cstr();          // Description.
    r.skip(15 * 4);    // Page, language, material, quest, lock, material, sheath, two random properties, block, set,
                       // durability, area, map and the kind of bag it goes into.
    uint32_t tool = r.u32();
    if (r.ok()) item.tool = tool;
  }
  if (!item.complete) {
    ItemName plain;
    plain.name = item.name, plain.item_class = item.item_class, plain.subclass = item.subclass;
    plain.quality = item.quality;
    item = std::move(plain);
  }
  if (item.item_class == 11 || (item.item_class == 1 && item.subclass != 0)) note_special_bag(entry);
  items_[entry] = std::move(item);
  item_state_.erase(entry);
  return true;
}

}  // namespace wb
