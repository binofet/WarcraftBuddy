// Spell facts from the client's own data files (Spell.dbc and friends).
//
// The files are mapped read-only and searched in place, so every wb process
// on the machine shares one copy in the page cache and none of them builds
// an index.
#pragma once
#include <unordered_map>
#include <cstdint>
#include <string>
#include <vector>
#include <string_view>

namespace wb {

struct SpellInfo {
  uint32_t id = 0;
  std::string_view name, rank;   // Point into the mapped file.
  uint8_t power_type = 0;        // 0 mana, 1 rage, 3 energy, ...
  uint32_t cost = 0;             // Flat cost in power units (rage in tenths).
  uint32_t cost_percent = 0;     // Plus this share of base mana.
  uint32_t cast_time_ms = 0;
  uint32_t cooldown_ms = 0;      // The larger of the spell's own and its category's.
  float range_min = 0, range_max = 0, range_max_friend = 0;
  uint32_t effect[3] = {}, effect_misc[3] = {};
  uint32_t aura[3] = {};          // What an apply-aura effect applies (3 periodic damage, 36 shapeshift...).
  uint32_t target[3] = {};        // Whom each effect lands on (1 the caster, 6 the enemy targeted...).
  uint32_t dispel = 0;            // 1 magic, 2 curse, 3 disease, 4 poison.
  uint32_t school = 0;            // SchoolMask: 1 physical, 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane.
  uint32_t gcd_ms = 0;            // The global cooldown its press starts (StartRecoveryTime); 0: none.
  uint32_t prevention = 0;        // What stops its cast: 1 a silence or an interrupt, 2 a pacify, 0 nothing (PreventionType).
  uint32_t mechanic = 0;          // 5 fear, 7 root, 11 snare, 12 stun, 17 polymorph... (SpellMechanic.dbc)
  // The aura states this spell asks for: one the caster must carry, one the target must
  // carry, and the *Not columns, states the one they name must NOT be carried. State n is
  // bit n-1 of a unit's aura state mask (UNIT_FIELD_AURASTATE); 1 is the defense state a
  // parry or block lights for Riposte and Revenge, 7 the hunter's parry state. 0: none.
  uint32_t caster_aura_state = 0;
  uint32_t target_aura_state = 0;
  uint32_t caster_aura_state_not = 0;
  uint32_t target_aura_state_not = 0;
  int32_t points[3] = {};         // Each effect's amount (a mount's speed bonus in percent, a heal's base...).
  int32_t spread[3] = {};         // And how much the dice may add to it.
  float radius[3] = {};           // Yards round its target or caster an effect reaches; 0 for one that has none.
  uint32_t period_ms[3] = {};     // A periodic aura's beat.
  uint32_t triggers[3] = {};      // The spell an effect sets off (a bomb's burst).
  uint32_t duration_ms = 0;       // How long its auras stay; 0 for none or no end.
  bool passive = false;           // Never pressed: always on once learned.
  bool companion = false;         // Brings out a vanity pet (a summon into the companion slot).
  // What must be worn for it to do anything (EquippedItemClass, EquippedItemSubClassMask): 2 a weapon,
  // 4 armor, -1 nothing; and bit n for each kind of it, the item's own subclass.
  int32_t item_class = -1;
  uint32_t item_kinds = 0;
  uint32_t level = 0;             // The level it is trained at; orders the ranks of one spell.
  // The lock type this spell opens (Opening, Herb Gathering...); 0 if it opens none.
  uint32_t opens() const {
    for (int i = 0; i < 3; ++i)
      if (effect[i] == 33) return effect_misc[i];
    return 0;
  }
  // What a caster with this much base mana pays.
  uint32_t cost_for(uint32_t base_mana) const { return cost + cost_percent * base_mana / 100; }
};

// Is the state a spell asks for lit on a unit: the state it names among the unit's, and
// no forbidden state of it among them. A spell that names no state is never lit: nothing
// makes it light. States above 32 cannot be carried in the mask, so they are not lit.
inline bool aura_state_lit(uint32_t states, uint32_t need, uint32_t not_need) {
  if (need == 0 || need > 32) return false;
  if (!((states >> (need - 1)) & 1)) return false;
  if (not_need != 0 && not_need <= 32 && ((states >> (not_need - 1)) & 1)) return false;
  return true;
}

// A place the game client reports walking into (AreaTrigger.dbc): flag
// captures, instance doors, and the like.
struct AreaTrigger {
  uint32_t id = 0;
  float x = 0, y = 0, z = 0, radius = 0;       // A sphere when radius > 0,
  float box_x = 0, box_y = 0, box_z = 0, box_o = 0;  // else a turned box (full lengths).
  bool contains(float px, float py, float pz) const;
};

// One talent of a class's three trees (Talent.dbc, TalentTab.dbc).
struct TalentInfo {
  uint32_t id = 0;
  uint32_t rank_spell[9] = {};   // The spell each rank teaches.
  uint32_t needs = 0;         // Another talent that must be taken first, or 0,
  uint8_t requires_ranks = 0;    // to this many ranks.
  uint8_t max_rank = 0;
  uint8_t tab = 0;               // 1-3, in the order the game shows the trees.
  uint8_t row = 0, col = 0;      // From 0. Row n needs 5n points already in the tree.
  std::string_view tab_name;
};

class SpellData {
 public:
  explicit SpellData(const std::string& dbc_dir);
  ~SpellData();
  SpellData(const SpellData&) = delete;
  SpellData& operator=(const SpellData&) = delete;

  bool ok() const { return spell_.records != 0; }
  size_t count() const { return spell_.records; }
  // Map.dbc: 0 open world, 1 dungeon, 2 raid, 3 battleground, 4 arena; -1 when the map is unknown.
  int map_kind(uint32_t map) const;
  bool find(uint32_t id, SpellInfo* out) const;
  std::vector<AreaTrigger> area_triggers(uint32_t map) const;
  // Whether a unit of faction template `mine` treats one of `theirs` as an enemy (FactionTemplate.dbc).
  bool hostile(uint32_t mine, uint32_t theirs) const;
  // Friendly, as the server's IsFriendlyTo: an explicit enemy says no, an explicit
  // friend says yes, else the friend masks decide. Not the same as "not hostile".
  bool friendly(uint32_t mine, uint32_t theirs) const;
  // Whether a lock (from an object's template) yields to this kind of opening.
  bool lock_accepts(uint32_t lock_id, uint32_t lock_type) const;
  // The ways a lock opens, from Lock.dbc. kind 1: holding the item `index`; kind 2: the lock type
  // `index` (1 lockpicking, 2 herbalism, 3 mining...) at skill `skill`. False when there is no such lock.
  struct LockWay {
    uint32_t kind = 0, index = 0, skill = 0;
  };
  bool lock_ways(uint32_t lock_id, LockWay out[8], uint32_t* count) const;
  // Every talent a class can take (class ids as the server numbers them, warrior 1).
  std::vector<TalentInfo> talents(uint32_t class_id) const;
  // A skill line's name and category (SkillLine.dbc): 11 a profession, 9 a secondary skill
  // (cooking, first aid, fishing, riding), 6 a weapon, 7 a class skill. False when unknown.
  bool skill(uint32_t id, std::string* name, uint32_t* category) const;
  // What a spell is as a recipe (SkillLineAbility.dbc and the spell's reagents): its skill line, the
  // skill values where it turns yellow and grey, the item it makes and what it uses up. False for a
  // spell that belongs to no skill line or neither makes nor uses anything.
  struct Recipe {
    uint32_t skill = 0, yellow = 0, grey = 0, makes = 0;
    uint32_t reagent[8] = {}, count[8] = {};
    uint32_t place = 0;                      // The workplace it needs near by (SpellFocusObject.dbc: anvil, forge...).
    uint32_t tool[2] = {}, tool_item[2] = {};  // What has to be in the bags: kinds of tool, and items by number.
  };
  bool recipe(uint32_t spell, Recipe* out) const;
  // "Anvil", "Blacksmith Hammer"; empty when unknown.
  std::string place_name(uint32_t place) const;
  std::string tool_name(uint32_t kind) const;
  // Every kind of tool that one of this kind serves as, its own included: a better rod also does a lesser one's work.
  std::vector<uint32_t> serves_as(uint32_t kind) const;
  // What a vendor asks besides copper (a vendor list's special cost): honor and arena points, the arena
  // rating it takes, and items handed over. False when the table is missing or does not know it.
  struct SpecialCost { uint32_t honor = 0, arena = 0, rating = 0, item[5] = {}, count[5] = {}; };
  bool special_cost(uint32_t id, SpecialCost* out) const;
  // What the nth place for a bag in the bank costs, from 1 (BankBagSlotPrices.dbc). False when the table is missing or has no such place.
  bool bank_place_price(uint32_t nth, uint32_t* copper) const;
  // "Holy Light (Rank 1)", or "" when unknown.
  std::string label(uint32_t id) const;

 private:
  struct Table {
    const uint8_t* base = nullptr;
    size_t size = 0;
    uint32_t records = 0, fields = 0, record_size = 0, string_size = 0;
    bool sorted = false;
    const uint8_t* record(uint32_t i) const { return base + 20 + size_t{i} * record_size; }
    const uint8_t* find(uint32_t id) const;
    std::string_view string(uint32_t offset) const;
  };
  static bool map(const std::string& path, uint32_t min_fields, Table* out);
  Table maps_, special_costs_, bank_places_;
  Table spell_, cast_times_, ranges_, radii_, durations_, locks_, areas_, factions_, talents_, talent_tabs_, skill_lines_, skill_abilities_, places_, tools_;
  std::unordered_map<uint32_t, uint32_t> ability_of_;   // spell -> its SkillLineAbility record
};

// The process-wide instance for a directory; null when the directory has no
// usable Spell.dbc. An empty directory name yields null.
const SpellData* spell_data(const std::string& dbc_dir);

}  // namespace wb
