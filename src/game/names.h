// Names the server hands out on request: creatures and items.
//
// One cache per process, shared by every character in it. A name nobody has
// yet is requested once, by whichever character first needs it.
#pragma once
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "base/bytes.h"

namespace wb {

struct CreatureName {
  std::string name, subname;
  uint32_t type_flags = 0;                  // 1: a hunter can tame it.
  uint32_t type = 0, family = 0, rank = 0;  // Beast, humanoid...; pet family; elite, boss...
  uint32_t quest_items[6] = {};             // Quest items this kind of creature can drop.
};
struct ItemName {
  std::string name;
  uint32_t item_class = 0, subclass = 0, quality = 0;
  uint32_t buy_price = 0, sell_price = 0;  // Copper.
  uint32_t inventory_type = 0;             // 0: cannot be worn. 13 one-hand, 17 two-hand, 20 chest...
  uint32_t item_level = 0, required_level = 0, stackable = 1, bag_slots = 0;
  float damage_min = 0, damage_max = 0;
  uint32_t delay_ms = 0, armor = 0;
  uint32_t use_spell = 0;                  // Cast when the item is used; 0 if it has no use.
  uint32_t teaches = 0;                    // The spell a recipe, mount or companion item teaches; 0 for none.
  uint32_t classes = 0xffffffff;           // Who may wear or use it: bit (class - 1).
  uint32_t resist[6] = {};                 // Holy, fire, nature, frost, shadow, arcane.
  std::vector<std::pair<uint32_t, int32_t>> stats;  // Stat type (ITEM_MOD) and how much.
  std::vector<uint32_t> worn_spells;       // On us while it is worn: spell power, mana regeneration...
  uint32_t tool = 0;                       // The kind of tool it is (TotemCategory.dbc: hammer, rod...); 0 for none.
  // The rest of the packet was read as expected. When false only the name,
  // class and quality above are certain.
  bool complete = false;
  float dps() const { return delay_ms ? (damage_min + damage_max) * 500.0f / static_cast<float>(delay_ms) : 0; }
};

struct ObjectName {
  std::string name;
  uint32_t type = 0;          // 3 chest, 10 goober (a thing to click), 2 quest giver, 0 door...
  uint32_t data[24] = {};     // The template's type-specific numbers.
  uint32_t quest_items[6] = {};
  // The lock on things that are opened; 0 for none.
  // Chests, goobers and flag stands keep it in the first data field; doors
  // and buttons (battleground banners are buttons) in the second.
  uint32_t lock() const {
    if (type == 3 || type == 10 || type == 24 || type == 26) return data[0];
    return type == 0 || type == 1 ? data[1] : 0;
  }
};

struct QuestObjective {
  enum Kind : uint8_t { none, creature, gameobject, item };
  Kind kind = none;
  uint32_t target = 0, count = 0;
  uint8_t log_index = 0;   // For creatures and objects: which of the log's four counters.
  uint32_t drop_item = 0;  // For creatures and objects: the item the target yields, if any.
  std::string text;
};
struct QuestInfo {
  std::string title, objectives;
  int32_t level = 0;
  // From the same answer: the lowest level that may take it; the quest log's sort (a zone id, or
  // below zero a sort such as a class's: -81 warrior, -82 shaman, -263 druid ...); the next quest
  // of its chain; and the spell it teaches or casts on us when handed in.
  int32_t min_level = 0, sort = 0;
  // What the quest log prints beside it (1 group, 41 player against player, 62 raid, 81 dungeon,
  // 85 heroic; 0 none), and how many players it suggests (0: it does not say).
  uint32_t type = 0, players = 0;
  uint32_t next_in_chain = 0, reward_spell = 0, reward_spell_cast = 0;
  std::vector<QuestObjective> needs;
  uint32_t reward_items[4][2] = {};    // Item and count, always given.
  uint32_t reward_choices[6][2] = {};  // Item and count, pick one.
  uint32_t point_map = 0;              // The quest's own map point, when it has one.
  float point_x = 0, point_y = 0;
};

// One area the server marks for a quest: where an objective is done, or
// (objective -1) where the quest is handed in. Points are world x, y.
struct QuestPoi {
  int32_t objective = 0;
  uint32_t map = 0, area = 0;
  std::vector<std::pair<int32_t, int32_t>> points;
};

class Names {
 public:
  static Names& get();

  // Null when not known yet; the entry is then marked wanted.
  const CreatureName* creature(uint32_t entry);
  const ItemName* item(uint32_t entry);
  const QuestInfo* quest(uint32_t id);
  const ObjectName* object(uint32_t entry);
  const std::vector<QuestPoi>* quest_poi(uint32_t quest);   // Empty when the server marks nothing.
  std::vector<uint32_t> take_wanted_pois(size_t max);
  bool apply_quest_poi(ByteView body);                      // SMSG_QUEST_POI_QUERY_RESPONSE.
  // Entries wanted and not yet requested by anyone, up to `max`; they are
  // marked requested.
  std::vector<uint32_t> take_wanted_creatures(size_t max);
  std::vector<uint32_t> take_wanted_items(size_t max);
  std::vector<uint32_t> take_wanted_quests(size_t max);
  std::vector<uint32_t> take_wanted_objects(size_t max);

  // SMSG_CREATURE_QUERY_RESPONSE and SMSG_ITEM_QUERY_SINGLE_RESPONSE.
  bool apply_creature(ByteView body);
  bool apply_item(ByteView body);
  bool apply_quest(ByteView body);
  bool apply_object(ByteView body);  // SMSG_GAMEOBJECT_QUERY_RESPONSE.  // SMSG_QUEST_QUERY_RESPONSE.
  size_t creatures_known() const { return creatures_.size(); }
  size_t items_known() const { return items_.size(); }

 private:
  // An entry with no value yet: 1 wanted, 2 requested, 3 the server has none.
  std::unordered_map<uint32_t, CreatureName> creatures_;
  std::unordered_map<uint32_t, ItemName> items_;
  std::unordered_map<uint32_t, QuestInfo> quests_;
  std::unordered_map<uint32_t, ObjectName> objects_;
  std::unordered_map<uint32_t, uint8_t> object_state_;
  std::unordered_map<uint32_t, std::vector<QuestPoi>> pois_;
  std::unordered_map<uint32_t, uint8_t> poi_state_;
  std::unordered_map<uint32_t, uint8_t> creature_state_, item_state_, quest_state_;
};

}  // namespace wb
