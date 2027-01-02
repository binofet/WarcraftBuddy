// The Lua brain.
//
// A policy is one Lua 5.1 file. It defines
//
//   function decide(obs) ... end          -- required; called every tick
//   function on_message(peer, text) end   -- optional; another character's `wb.tell`
//   function on_input(text) end           -- optional; `wb ctl <name> brain input <text>`
//   function on_invite(name) end          -- optional; someone invited this character to a group
//   function on_roll(source, slot, item, mask) end  -- optional; the group rolls for an item (mask: 1 pass, 2 need, 4 greed, 8 disenchant)
//
// and acts by calling wb.* functions, which carry out the action at once and
// return its result (a press id for a cast, true otherwise; nil plus a
// reason when it could not be carried out).
//
// `obs` mirrors brain::Observation field for field. GUIDs are 16-digit hex
// strings, since a Lua 5.1 number cannot hold 64 bits.
//
// The sandbox has the base, math, string and table libraries and nothing
// that touches files, processes or bytecode. `include("name")` loads
// name.lua from beside the policy, once, like require. Its text is the one the
// file had when the policy was loaded or last reloaded (brain/policy_files.h).
//
// Reloading re-runs the file in the same Lua state, so globals survive: a
// policy that writes `memory = memory or {}` keeps its memory across edits.
// A tick is bounded in instructions and the state in memory; exceeding
// either is an error for that tick, and the next tick runs normally.
#include "data/taxi.h"
#include "brain/lua_brain.h"
#include "brain/lua_memory.h"
#include "brain/lua_pool.h"
#include "brain/emotes.h"
#include "base/disk.h"
#include "brain/policy_files.h"

#include <dirent.h>
#include <fcntl.h>
#include <time.h>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <type_traits>
#include <vector>

#include "base/log.h"
#include "crypto/crypto.h"
#include "data/spawns.h"
#include "game/names.h"
#include "game/update_fields.h"

extern "C" {
#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"
}

namespace wb {
namespace {

using namespace brain;

// A guard against a policy that hoards without end, not a ration: on 28 December 2026 the fullest of 2,131 characters held
// 52 MB, the middle one 18, against a limit of 64 then.
constexpr size_t kMemoryLimit = 256u << 20;
// When the next collection begins, in % of what the last one left, and how much faster than the policy asks for memory
// it then works; WB_LUA_GC_PAUSE and WB_LUA_GC_STEPMUL set others. Lua's own are 200 and 200. Measured on 2 Jan 2027
// (WB_BENCH=collector; 27 MB in use, 120 KB thrown away a tick, as a newcomer of forty hours has it), Lua's memory in
// the mean and at most, and a tick's time: 200/200 46 and 64 MB, 219 us; 150/200 39 and 51, 241; 125/400 32 and 38,
// 307; 110/400 30 and 34, 337. 88 us a tick more are 2% of a processor for fifty characters, for 0.7 GB less.
constexpr int kGcPause = 125, kGcStepMul = 400;
constexpr int kHookEvery = 10000;
constexpr int kInstructionBudget = 5'000'000;  // Per call into the policy.
const char* const kStageNames[] = {"not_sent", "sent", "started", "launched", "failed", "unknown"};

void set(lua_State* L, const char* key, double v) { lua_pushnumber(L, v), lua_setfield(L, -2, key); }
void set(lua_State* L, const char* key, bool v) { lua_pushboolean(L, v), lua_setfield(L, -2, key); }
void set(lua_State* L, const char* key, const char* v) { lua_pushstring(L, v), lua_setfield(L, -2, key); }
void set_guid(lua_State* L, const char* key, uint64_t guid) {
  if (!guid) return;  // Absent means none.
  char text[17];
  snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(guid));
  set(L, key, text);
}

void push_auras(lua_State* L, const ObsAura* auras, int slots) {
  lua_newtable(L);
  int n = 0;
  for (int i = 0; i < slots; ++i) {
    const ObsAura& a = auras[i];
    if (!a.spell) continue;
    lua_createtable(L, 0, 5);
    set(L, "spell", double{static_cast<double>(a.spell)});
    if (a.remaining_s >= 0) set(L, "remaining", static_cast<double>(a.remaining_s));
    set(L, "stacks", static_cast<double>(a.stacks));
    set(L, "harmful", a.harmful != 0);
    set(L, "mine", a.mine != 0);
    lua_rawseti(L, -2, ++n);
  }
}

static void push_item(lua_State* L, const ObsItem& it, const BookView* book) {   // One held item as a Lua table, left on the stack.
    lua_createtable(L, 0, 12);
    set_guid(L, "guid", it.guid);
    set(L, "entry", static_cast<double>(it.entry));
    set(L, "count", static_cast<double>(it.count));
    set(L, "bag", static_cast<double>(it.bag));
    set(L, "slot", static_cast<double>(it.slot));
    set(L, "worn", it.worn != 0);
    if (it.bag == 255 && it.slot >= 86) set(L, "key_ring", true);   // A key held on the ring, not in a bag.
    set(L, "damaged", it.damaged != 0);
    set(L, "durability", static_cast<double>(it.durability));
    set(L, "max_durability", static_cast<double>(it.max_durability));
    set(L, "quality", static_cast<double>(it.quality));
    // The permanent enchantment's id, 0 for none (not in the observation's own record, whose layout is fixed).
    set(L, "enchant", static_cast<double>(book && book->enchant_of ? book->enchant_of(it.guid) : 0));
    if (const ItemName* info = Names::get().item(it.entry)) set(L, "name", info->name.c_str());
    if (it.known) {
      set(L, "sell_price", static_cast<double>(it.sell_price));
      set(L, "inventory_type", static_cast<double>(it.inventory_type));
      set(L, "required_level", static_cast<double>(it.required_level));
      if (it.use_spell) set(L, "use_spell", static_cast<double>(it.use_spell));
    }
}

// The monotonic clock starts over when the machine does, but tables kept with wb.keep hold its times.
// So policies see it carried on: the moment it first read zero is written down once, and after a restart
// the time since then is added. Zero until the first restart. Wall time is read once per process.
double policy_clock_offset() {
  static const double offset = [] {
    timespec wall{}, up{};
    clock_gettime(CLOCK_REALTIME, &wall);
    clock_gettime(CLOCK_MONOTONIC, &up);
    double began = static_cast<double>(wall.tv_sec - up.tv_sec) + static_cast<double>(wall.tv_nsec - up.tv_nsec) / 1e9;
    const char* file = getenv("WB_CLOCK_FILE");
    const char* home = getenv("HOME");
    std::string path = file && *file ? file : std::string(home ? home : "") + "/.local/state/wb/clock";
    double epoch = 0;
    if (FILE* f = fopen(path.c_str(), "r")) {
      if (fscanf(f, "%lf", &epoch) != 1) epoch = 0;
      fclose(f);
    } else if (FILE* made = fopen(path.c_str(), "wx")) {
      fprintf(made, "%.3f\n", began);
      fclose(made);
      return 0.0;
    }
    // The same boot differs only by corrections of the wall clock.
    return epoch > 0 && began - epoch > 30 ? began - epoch : 0.0;
  }();
  return offset;
}

// What obs.items last showed; the list itself is in the registry ("obs.items").
struct HeldList {
  std::vector<ObsItem> items;
  std::vector<uint32_t> also;   // What push_item adds from elsewhere: the enchantment, and whether the name is known.
};

// Leaves the list of held items on the stack: the same table, look after look, until something held has changed. A
// policy may so remember what it counted for a list; and eighty tables need not be made anew four times a second.
static void push_held(lua_State* L, const ObsItem* held, size_t count, const BookView* book, HeldList* last) {
  std::vector<ObsItem> now;
  std::vector<uint32_t> also;
  now.reserve(count);
  for (size_t i = 0; i < count; ++i) {
    if (!held[i].guid) continue;
    now.push_back(held[i]);
    also.push_back(book && book->enchant_of ? book->enchant_of(held[i].guid) : 0);
    also.push_back(Names::get().item(held[i].entry) != nullptr);
  }
  if (last && also == last->also && now.size() == last->items.size() &&
      (now.empty() || memcmp(now.data(), last->items.data(), now.size() * sizeof(ObsItem)) == 0)) {
    lua_getfield(L, LUA_REGISTRYINDEX, "obs.items");
    if (lua_istable(L, -1)) return;
    lua_pop(L, 1);
  }
  lua_createtable(L, static_cast<int>(now.size()), 0);
  int n = 0;
  for (const ObsItem& it : now) push_item(L, it, book), lua_rawseti(L, -2, ++n);
  if (!last) return;
  lua_pushvalue(L, -1), lua_setfield(L, LUA_REGISTRYINDEX, "obs.items");
  last->items = std::move(now), last->also = std::move(also);
}

void push_observation(lua_State* L, const Observation& o, const BookView* book, HeldList* last_held) {
  lua_createtable(L, 0, 32);
  set(L, "tick", static_cast<double>(o.tick));
  set(L, "time", static_cast<double>(o.time_ms) / 1000.0 + policy_clock_offset());
  set(L, "map", static_cast<double>(o.map));
  set_guid(L, "guid", o.guid);
  set_guid(L, "attack_target", o.attack_target);
  set(L, "x", static_cast<double>(o.x)), set(L, "y", static_cast<double>(o.y)), set(L, "z", static_cast<double>(o.z));
  set(L, "facing", static_cast<double>(o.orientation));
  set(L, "health", static_cast<double>(o.health)), set(L, "max_health", static_cast<double>(o.max_health));
  set(L, "power", static_cast<double>(o.power)), set(L, "max_power", static_cast<double>(o.max_power));
  set(L, "power_type", static_cast<double>(o.power_type));
  if (o.casting_spell) {
    set(L, "casting_spell", static_cast<double>(o.casting_spell));
    set(L, "cast_remaining", static_cast<double>(o.cast_remaining_s));
  }
  set(L, "move_remaining", static_cast<double>(o.move_remaining_yd));
  set(L, "run_speed", static_cast<double>(o.run_speed));
  set(L, "level", static_cast<double>(o.level));
  set(L, "class", static_cast<double>(o.unit_class));
  set(L, "race", static_cast<double>(o.race));
  set(L, "moving", o.moving != 0), set(L, "attacking", o.attacking != 0);
  set(L, "rooted", o.rooted != 0), set(L, "in_combat", o.in_combat != 0), set(L, "dead", o.dead != 0);

  lua_newtable(L);
  int n = 0;
  for (const ObsBar& b : o.bar) {
    if (!b.spell) continue;
    lua_createtable(L, 0, 3);
    set(L, "spell", static_cast<double>(b.spell));
    set(L, "known", b.known != 0);
    set(L, "cooldown", static_cast<double>(b.cooldown_s));
    if (b.has_data) {
      set(L, "cost", static_cast<double>(b.cost));
      set(L, "power_type", static_cast<double>(b.power_type));
      set(L, "cast_time", static_cast<double>(b.cast_time_s));
      set(L, "range", static_cast<double>(b.range));
      set(L, "range_friend", static_cast<double>(b.range_friend));
    }
    lua_rawseti(L, -2, ++n);
  }
  lua_setfield(L, -2, "bar");

  lua_newtable(L);
  n = 0;
  for (const ObsPress& p : o.presses) {
    if (!p.id) continue;
    lua_createtable(L, 0, 8);
    set(L, "id", static_cast<double>(p.id));
    set(L, "spell", static_cast<double>(p.spell));
    set(L, "tag", static_cast<double>(p.tag));
    set(L, "age", static_cast<double>(p.age_s));
    set(L, "stage", kStageNames[p.stage < 6 ? p.stage : 5]);
    if (p.stage == 4) {
      set(L, "reason", static_cast<double>(p.fail_reason));
      set(L, "reason_name", fail_reason_name(p.fail_reason));
      set(L, "interrupted", p.interrupted != 0);
    }
    if (p.stage == 3 && p.miss) {   // Launched, and a target escaped it: how.
      static const char* const kMiss[] = {"", "miss", "resist", "dodge", "parry", "block", "evade", "immune", "immune", "deflect", "absorb", "reflect"};
      set(L, "miss", p.miss < 12 ? kMiss[p.miss] : "miss");
    }
    lua_rawseti(L, -2, ++n);
  }
  lua_setfield(L, -2, "presses");

  push_auras(L, o.auras, kSelfAuraSlots);
  lua_setfield(L, -2, "auras");

  set(L, "money", static_cast<double>(o.money));
  set(L, "base_mana", static_cast<double>(o.base_mana));
  if (o.loot.id) {
    static const char* const stages[] = {"not_sent", "opening", "taking", "done", "failed", "unknown"};
    lua_createtable(L, 0, 8);
    set(L, "id", static_cast<double>(o.loot.id));
    set_guid(L, "guid", o.loot.guid);
    set(L, "stage", stages[o.loot.stage < 6 ? o.loot.stage : 5]);
    set(L, "gold", static_cast<double>(o.loot.gold));
    set(L, "taken", static_cast<double>(o.loot.items_taken));
    set(L, "left", static_cast<double>(o.loot.items_left));
    set(L, "age", static_cast<double>(o.loot.age_s));
    if (o.loot.stage == 4) set(L, "error", static_cast<double>(o.loot.error));
    lua_setfield(L, -2, "loot");
  }
  set(L, "free_slots", static_cast<double>(o.free_slots));
  set(L, "ghost", o.ghost != 0);
  set(L, "ffa", o.corpse.ffa != 0);   // Free-for-all: units marked so are enemies whatever the faction, and listed first.
  if (o.corpse.known) {
    lua_createtable(L, 0, 6);
    set(L, "x", static_cast<double>(o.corpse.x)), set(L, "y", static_cast<double>(o.corpse.y));
    set(L, "z", static_cast<double>(o.corpse.z));
    set(L, "distance", static_cast<double>(o.corpse.distance));
    set(L, "wait", static_cast<double>(o.corpse.wait_s));
    set(L, "same_map", o.corpse.same_map != 0);
    lua_setfield(L, -2, "corpse");
  }

  // The record ends at kItemSlots things. A policy gets the rest too: many of
  // ours hold ninety, and one that looked only at the first 64 missed its
  // hearthstone, its arrows and its spare gear.
  std::vector<ObsItem> all;
  if (o.items[kItemSlots - 1].guid && book && book->all_items) all = book->all_items();
  const bool whole = all.size() > static_cast<size_t>(kItemSlots);
  const ObsItem* held = whole ? all.data() : o.items;
  const size_t count = whole ? all.size() : static_cast<size_t>(kItemSlots);
  push_held(L, held, count, book, last_held);
  lua_setfield(L, -2, "items");

  static const char* const bg_status[] = {"none", "queued", "invited", "in_progress"};
  lua_createtable(L, kBattlefieldSlots, 0);
  int fields = 0;
  for (const ObsBattlefield& f : o.battlefields) {
    if (!f.status) continue;
    lua_createtable(L, 0, 5);
    set(L, "type", static_cast<double>(f.type));
    set(L, "map", static_cast<double>(f.map));
    set(L, "status", bg_status[f.status & 3]);
    set(L, "time", static_cast<double>(f.time_ms) / 1000.0);
    set(L, "alliance", f.team != 0);
    lua_rawseti(L, -2, ++fields);
  }
  lua_setfield(L, -2, "battlefields");

  lua_createtable(L, kObjectSlots, 0);
  int objects = 0;
  for (const ObsObject& g : o.objects) {
    if (!g.guid) continue;
    lua_createtable(L, 0, 10);
    set_guid(L, "guid", g.guid);
    set(L, "entry", static_cast<double>(g.entry));
    set(L, "x", static_cast<double>(g.x)), set(L, "y", static_cast<double>(g.y)), set(L, "z", static_cast<double>(g.z));
    set(L, "distance", static_cast<double>(g.distance));
    set(L, "type", static_cast<double>(g.type));
    set(L, "ready", g.ready != 0);
    set(L, "marked", g.marked != 0);
    set(L, "flags", static_cast<double>(g.flags));
    if (const ObjectName* info = Names::get().object(g.entry)) set(L, "name", info->name.c_str());
    lua_rawseti(L, -2, ++objects);
  }
  lua_setfield(L, -2, "objects");

  static const char* const objective_kinds[] = {"none", "creature", "gameobject", "item"};
  lua_createtable(L, kQuestSlots, 0);
  int quests = 0;
  for (const ObsQuest& q : o.quests) {
    if (!q.id) continue;
    lua_createtable(L, 0, 6);
    set(L, "id", static_cast<double>(q.id));
    set(L, "complete", q.complete != 0);
    set(L, "failed", q.failed != 0);
    const QuestInfo* info = Names::get().quest(q.id);
    if (info) set(L, "title", info->title.c_str());
    lua_createtable(L, kObjectiveSlots, 0);
    int shown = 0;
    for (const ObsObjective& obj : q.objectives) {
      if (!obj.kind) continue;
      lua_createtable(L, 0, 5);
      set(L, "kind", objective_kinds[obj.kind < 4 ? obj.kind : 0]);
      set(L, "id", static_cast<double>(obj.target));
      set(L, "have", static_cast<double>(obj.have));
      set(L, "need", static_cast<double>(obj.need));
      set(L, "done", obj.have >= obj.need);
      lua_rawseti(L, -2, ++shown);
    }
    lua_setfield(L, -2, "objectives");
    lua_rawseti(L, -2, ++quests);
  }
  lua_setfield(L, -2, "quests");

  lua_createtable(L, kErrandSlots, 0);
  int errands = 0;
  for (const ObsErrand& e : o.errands) {
    if (!e.id) continue;
    lua_createtable(L, 0, 8);
    set(L, "id", static_cast<double>(e.id));
    set(L, "kind", errand_kind_name(static_cast<Errand::Kind>(e.kind < kErrandKinds ? e.kind : 0)));
    set(L, "stage", errand_stage_name(static_cast<Errand::Stage>(e.stage < 5 ? e.stage : 4)));
    set_guid(L, "guid", e.guid);
    set(L, "arg", static_cast<double>(e.arg));
    set(L, "count", static_cast<double>(e.count));
    set(L, "code", static_cast<double>(e.code));
    set(L, "age", static_cast<double>(e.age_s));
    lua_rawseti(L, -2, ++errands);
  }
  lua_setfield(L, -2, "errands");

  set_guid(L, "party_leader", o.party_leader);
  set(L, "is_leader", o.is_leader != 0);
  set(L, "pending_invite", o.pending_invite != 0);
  lua_createtable(L, o.party_count, 0);
  for (int i = 0; i < o.party_count; ++i) {
    const ObsMember& m = o.party[i];
    lua_createtable(L, 0, 16);
    set_guid(L, "guid", m.guid);
    char name[17] = {};
    memcpy(name, m.name, 16);
    set(L, "name", name);
    set(L, "health", static_cast<double>(m.health)), set(L, "max_health", static_cast<double>(m.max_health));
    set(L, "power", static_cast<double>(m.power)), set(L, "max_power", static_cast<double>(m.max_power));
    set(L, "power_type", static_cast<double>(m.power_type));
    set(L, "level", static_cast<double>(m.level));
    set(L, "online", m.online != 0), set(L, "in_view", m.in_view != 0), set(L, "dead", m.dead != 0);
    set(L, "is_leader", m.is_leader != 0);
    if (m.has_position) {
      set(L, "x", static_cast<double>(m.x)), set(L, "y", static_cast<double>(m.y));
      if (m.in_view) set(L, "z", static_cast<double>(m.z));
      set(L, "distance", static_cast<double>(m.distance));
    }
    if (m.unit_slot != 255) set(L, "unit", static_cast<double>(m.unit_slot + 1));  // Index into obs.units.
    lua_rawseti(L, -2, i + 1);
  }
  lua_setfield(L, -2, "party");

  // The slots, and after them what matters beyond them (BookView::beyond), marked `beyond`.
  const std::vector<ObsUnit>* more = book ? book->beyond : nullptr;
  const int total = o.unit_count + (more ? static_cast<int>(more->size()) : 0);
  lua_createtable(L, total, 0);
  for (int i = 0; i < total; ++i) {
    const ObsUnit& u = i < o.unit_count ? o.units[i] : (*more)[static_cast<size_t>(i - o.unit_count)];
    lua_createtable(L, 0, 29);
    set_guid(L, "guid", u.guid);
    set_guid(L, "target", u.target);
    set(L, "entry", static_cast<double>(u.entry));
    set(L, "health", static_cast<double>(u.health)), set(L, "max_health", static_cast<double>(u.max_health));
    set(L, "power", static_cast<double>(u.power)), set(L, "max_power", static_cast<double>(u.max_power));
    set(L, "power_type", static_cast<double>(u.power_type));
    set(L, "unit_flags", static_cast<double>(u.unit_flags));
    set(L, "npc_flags", static_cast<double>(u.npc_flags));
    set(L, "dynamic_flags", static_cast<double>(u.dynamic_flags));
    set(L, "faction", static_cast<double>(u.faction));
    set(L, "hostile", u.hostile != 0);
    set(L, "ffa", u.ffa != 0);
    if (u.casting_spell) {
      set(L, "casting_spell", static_cast<double>(u.casting_spell));
      set(L, "cast_remaining", static_cast<double>(u.cast_remaining_s));
    }
    set(L, "x", static_cast<double>(u.x)), set(L, "y", static_cast<double>(u.y)), set(L, "z", static_cast<double>(u.z));
    set(L, "distance", static_cast<double>(u.distance));
    set(L, "bearing", static_cast<double>(u.bearing));
    set(L, "facing", static_cast<double>(u.orientation));
    set(L, "reach", static_cast<double>(u.combat_reach));
    set(L, "level", static_cast<double>(u.level));
    set(L, "class", static_cast<double>(u.unit_class));
    set(L, "race", static_cast<double>(u.race));
    set(L, "is_player", u.is_player != 0), set(L, "moving", u.moving != 0);
    set(L, "targeting_me", u.targeting_me != 0);
    set(L, "in_party", u.in_party != 0);
    set(L, "dead", u.health == 0);
    set(L, "lootable", (u.dynamic_flags & field::kDynLootable) != 0);
    set(L, "vendor", (u.npc_flags & 0x80) != 0);
    set(L, "trainer", (u.npc_flags & 0x10) != 0);
    set(L, "spirit_healer", (u.npc_flags & 0x4000) != 0);
    set(L, "repairs", (u.npc_flags & 0x1000) != 0);
    set(L, "quest_giver", (u.npc_flags & 0x2) != 0);
    if (u.quest_status == 8) set(L, "quest", "offer");
    else if (u.quest_status == 10 || u.quest_status == 9) set(L, "quest", "reward");
    else if (u.quest_status == 5) set(L, "quest", "unfinished");
    else if (u.quest_status == 2) set(L, "quest", "low");   // A quest on offer that is far below our level (class quests).
    set(L, "quest_status", static_cast<double>(u.quest_status));
    if (u.entry)
      if (const CreatureName* name = Names::get().creature(u.entry)) set(L, "name", name->name.c_str());
    push_auras(L, u.auras, kUnitAuraSlots);
    lua_setfield(L, -2, "auras");
    if (i >= o.unit_count) set(L, "beyond", true);
    lua_rawseti(L, -2, i + 1);
  }
  lua_setfield(L, -2, "units");
}

class LuaBrain final : public Brain {
 public:
  LuaBrain(std::string path, BrainContext context) : path_(std::move(path)), context_(std::move(context)) {
    size_t slash = path_.rfind('/');
    dir_ = slash == std::string::npos ? "." : path_.substr(0, slash);
    open();
    std::string error;
    reload(&error);
  }
  ~LuaBrain() override {
    flush_kept(true);
    if (L_) lua_close(L_);
  }

  const char* kind() const override { return "lua"; }

  void decide(const Observation& observation, ActionSink& sink) override {
    flush_kept(false);
    if (!L_) return;
    ++ticks_;
    at_map_ = observation.map, at_x_ = observation.x, at_y_ = observation.y;
    guarded([&] { decide_inside(observation, sink); });
  }

  void decide_inside(const Observation& observation, ActionSink& sink) {
    lua_getglobal(L_, "decide");
    if (!lua_isfunction(L_, -1)) {
      lua_pop(L_, 1);
      if (last_error_.empty()) last_error_ = "the policy defines no decide(obs) function";
      return;
    }
    party_names_.clear();
    for (int i = 0; i < observation.party_count; ++i) {
      char name[17] = {};
      memcpy(name, observation.party[i].name, 16);
      party_names_.emplace_back(name);
    }
    push_observation(L_, observation, context_.book, &held_);
    beyond_last_ = context_.book && context_.book->beyond ? context_.book->beyond->size() : 0;
    beyond_max_ = std::max(beyond_max_, beyond_last_), beyond_total_ += beyond_last_;
    auto begin = std::chrono::steady_clock::now();
    call(1, sink);
    auto us = static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(
                                        std::chrono::steady_clock::now() - begin).count());
    last_us_ = us;
    total_us_ += us;
    if (us > max_us_) max_us_ = us;
  }

  bool on_message(const bus::Message& message, ActionSink& sink) override {
    if (message.kind != bus::kPolicy || !L_) return false;
    guarded([&] { message_inside(message, sink); });
    return true;
  }

  void message_inside(const bus::Message& message, ActionSink& sink) {
    lua_getglobal(L_, "on_message");
    if (!lua_isfunction(L_, -1)) return lua_pop(L_, 1);
    // A peer is named by its socket: <runtime_dir>/<name>.sock.
    std::string peer = message.from;
    if (size_t slash = peer.rfind('/'); slash != std::string::npos) peer.erase(0, slash + 1);
    if (peer.size() > 5 && peer.compare(peer.size() - 5, 5, ".sock") == 0) peer.resize(peer.size() - 5);
    lua_pushlstring(L_, peer.data(), peer.size());
    lua_pushlstring(L_, reinterpret_cast<const char*>(message.body.data()), message.body.size());
    call(2, sink);
  }

  void on_invite(const std::string& from, ActionSink& sink) override {
    if (!L_) return;
    guarded([&] {
      lua_getglobal(L_, "on_invite");
      if (!lua_isfunction(L_, -1)) return lua_pop(L_, 1);
      lua_pushlstring(L_, from.data(), from.size());
      call(1, sink);
    });
  }

  void on_roll(uint64_t source, uint32_t slot, uint32_t item, uint8_t mask, ActionSink& sink) override {
    if (!L_) return;
    guarded([&] {
      lua_getglobal(L_, "on_roll");
      if (!lua_isfunction(L_, -1)) return lua_pop(L_, 1);
      char text[20];
      snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(source));
      lua_pushstring(L_, text);
      lua_pushnumber(L_, slot);
      lua_pushnumber(L_, item);
      lua_pushnumber(L_, mask);
      call(4, sink);
    });
  }

  bool input(std::string_view text, ActionSink& sink, std::string* error) override {
    if (!L_) return *error = "no Lua state", false;
    const uint64_t before = errors_;
    bool heard = true;
    guarded([&] {
      lua_getglobal(L_, "on_input");
      if (!lua_isfunction(L_, -1)) return lua_pop(L_, 1), void(heard = false);
      lua_pushlstring(L_, text.data(), text.size());
      call(1, sink);
    });
    if (!heard) return *error = "the policy defines no on_input(text) function", false;
    if (errors_ != before) return *error = last_error_, false;
    return true;
  }

  // Re-runs the file in the same state. A file that does not compile changes
  // nothing: the policy that was running keeps running.
  bool reload(std::string* error) override {
    if (!L_) return *error = "no Lua state", false;
    PolicyFiles files = PolicyFiles::read(dir_);
    std::string source, name = path_.substr(path_.rfind('/') + 1);
    const std::string* text = name.ends_with(".lua") ? files.find(name.substr(0, name.size() - 4), 0) : nullptr;
    if (text) source = *text;
    else if (!read_file(path_, &source)) return fail(error, "cannot read " + path_);
    if (!source.empty() && source[0] == '\x1b') return fail(error, "precompiled Lua is not accepted");
    if (luaL_loadbuffer(L_, source.data(), source.size(), ("=" + path_).c_str()) != 0) {
      std::string message = lua_tostring(L_, -1);
      lua_pop(L_, 1);
      return fail(error, message);
    }
    files_ = std::move(files);
    included_.clear();
    guarded([&] {
      lua_newtable(L_);  // Forget earlier includes, so edited ones load again.
      lua_setfield(L_, LUA_REGISTRYINDEX, "wb.included");
    });
    budget_ = kInstructionBudget;
    if (lua_pcall(L_, 0, 0, 0) != 0) {
      std::string message = lua_tostring(L_, -1) ? lua_tostring(L_, -1) : "error";
      lua_pop(L_, 1);
      return fail(error, message);
    }
    ++revision_;
    ++sources_;
    source_sha1_ = short_sha1(source);
    last_error_.clear();
    WB_INFO(context_.name, "lua policy %s loaded: revision %u, sha1 %s, %zu files %s", path_.c_str(), revision_,
            source_sha1_.c_str(), files_.count(), files_.sha1().c_str());
    return true;
  }

  uint64_t sources() const override { return sources_; }
  std::string memory(size_t lines) override { return lua_memory_text(L_, used_, lines); }
  std::string profile() override {
    uint64_t ticks = ticks_ - prof_ticks0_;
    std::string out = strf("window: %llu ticks, %llu samples (one per %d instructions), %.1f samples a tick\n",
                           static_cast<unsigned long long>(ticks), static_cast<unsigned long long>(prof_samples_), kHookEvery,
                           ticks ? static_cast<double>(prof_samples_) / ticks : 0.0);
    std::vector<std::pair<uint64_t, std::string>> rows;
    for (const auto& [key, n] : prof_fn_) rows.emplace_back(n, key);
    std::sort(rows.rbegin(), rows.rend());
    out += "functions by samples (file:line where defined):\n";
    for (size_t i = 0; i < rows.size() && i < 25; ++i)
      out += strf("  %5.1f%%  %8llu  %s\n", prof_samples_ ? 100.0 * rows[i].first / prof_samples_ : 0.0,
                  static_cast<unsigned long long>(rows[i].first), rows[i].second.c_str());
    rows.clear();
    uint64_t all_us = 0;
    for (size_t i = 0; i < fn_us_.size(); ++i) {
      all_us += fn_us_[i];
      if (fn_calls_[i]) rows.emplace_back(fn_us_[i], strf("%-18s %9llu calls  %7.1f a tick  %6.1f us each", fn_names_[i],
                                                           static_cast<unsigned long long>(fn_calls_[i]),
                                                           ticks ? static_cast<double>(fn_calls_[i]) / ticks : 0.0,
                                                           static_cast<double>(fn_us_[i]) / fn_calls_[i]));
    }
    std::sort(rows.rbegin(), rows.rend());
    out += strf("wb.* calls by time, %llu us in all (%.0f us a tick):\n", static_cast<unsigned long long>(all_us),
                ticks ? static_cast<double>(all_us) / ticks : 0.0);
    for (size_t i = 0; i < rows.size() && i < 25; ++i)
      out += strf("  %9llu us  wb.%s\n", static_cast<unsigned long long>(rows[i].first), rows[i].second.c_str());
    prof_fn_.clear();
    prof_samples_ = 0;
    prof_ticks0_ = ticks_;
    std::fill(fn_calls_.begin(), fn_calls_.end(), 0);
    std::fill(fn_us_.begin(), fn_us_.end(), 0);
    return out;
  }
  // Every wb.* function is entered through here, so its calls and time are counted.
  static int timed(lua_State* L) {
    LuaBrain* brain = self(L);
    size_t i = static_cast<size_t>(lua_tointeger(L, lua_upvalueindex(2)));
    auto t0 = std::chrono::steady_clock::now();
    int results = brain->fns_[i](L);  // An error unwinds past the count; the call is then not counted.
    brain->fn_us_[i] += static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now() - t0).count());
    ++brain->fn_calls_[i];
    return results;
  }
  std::string status() const override {
    std::string included;                 // Class files load when they are first needed.
    for (const auto& [name, sha1] : included_) included += (included.empty() ? "" : " ") + name + ":" + sha1;
    return strf("script=%s\nrevision=%u\nsource_sha1=%s\nfiles_sha1=%s\nfiles=%zu\nfiles_changed_on_disk=%zu\n"
                "included=%s\nlua_ticks=%llu\nlua_errors=%llu\n"
                "last_error=%s\nlua_memory_kb=%zu\nlua_held_kb=%zu\ndecide_last_us=%llu\ndecide_max_us=%llu\n"
                "decide_mean_us=%llu\nunits_beyond_last=%zu\nunits_beyond_max=%zu\nunits_beyond_mean=%.2f\n",
                path_.c_str(), revision_, source_sha1_.c_str(), files_.sha1().c_str(), files_.count(),
                files_.changed_on_disk(), included.c_str(), static_cast<unsigned long long>(ticks_),
                static_cast<unsigned long long>(errors_), last_error_.c_str(), used_ / 1024, pool_.held() / 1024,
                static_cast<unsigned long long>(last_us_), static_cast<unsigned long long>(max_us_),
                static_cast<unsigned long long>(ticks_ ? total_us_ / ticks_ : 0), beyond_last_, beyond_max_,
                ticks_ ? static_cast<double>(beyond_total_) / static_cast<double>(ticks_) : 0.0);
  }

 private:
  static std::string short_sha1(const std::string& source) {
    Sha1Digest digest = sha1({ByteView{reinterpret_cast<const uint8_t*>(source.data()), source.size()}});
    return to_hex({digest.data(), 6});
  }
  static bool read_file(const std::string& path, std::string* out) {
    FILE* f = fopen(path.c_str(), "rb");
    if (!f) return false;
    char buffer[8192];
    size_t n;
    out->clear();
    while ((n = fread(buffer, 1, sizeof(buffer), f)) > 0 && out->size() < (4u << 20)) out->append(buffer, n);
    fclose(f);
    return true;
  }

  bool fail(std::string* error, const std::string& message) {
    ++errors_;
    last_error_ = message;
    *error = message;
    WB_WARN(context_.name, "lua: %s", message.c_str());
    return false;
  }

  static void* allocate(void* ud, void* ptr, size_t old_size, size_t new_size) {
    auto* self = static_cast<LuaBrain*>(ud);
    if (new_size == 0) {
      self->used_ -= ptr ? old_size : 0;
      return self->pool_.resize(ptr, old_size, 0);
    }
    size_t before = ptr ? old_size : 0;
    if (new_size > before && self->used_ + (new_size - before) > kMemoryLimit) return nullptr;
    void* out = self->pool_.resize(ptr, before, new_size);
    if (out) self->used_ = self->used_ - before + new_size;
    return out;
  }

  static LuaBrain* self(lua_State* L) { return static_cast<LuaBrain*>(lua_touserdata(L, lua_upvalueindex(1))); }

  // Fires every kHookEvery instructions: the budget, and one sample of which
  // function is running, by where it is defined. Samples by function are the
  // policy's cost shares; `brain profile` prints them.
  static void count_hook(lua_State* L, lua_Debug* ar) {
    lua_getfield(L, LUA_REGISTRYINDEX, "wb.brain");
    auto* brain = static_cast<LuaBrain*>(lua_touserdata(L, -1));
    lua_pop(L, 1);
    if (lua_getinfo(L, "S", ar)) {
      char key[LUA_IDSIZE + 16];
      // Reading the kept table runs a chunk of its own; what matters is who asked for it.
      lua_Debug by;
      if (!strcmp(ar->short_src, "kept") && lua_getstack(L, 2, &by) && lua_getinfo(L, "Sl", &by)) {
        snprintf(key, sizeof key, "kept<%s:%d", by.short_src, by.currentline);
      } else {
        snprintf(key, sizeof key, "%s:%d", ar->short_src, ar->linedefined);
      }
      ++brain->prof_fn_[key];
      ++brain->prof_samples_;
    }
    if ((brain->budget_ -= kHookEvery) < 0) luaL_error(L, "instruction budget exceeded");
  }

  // Runs `fn`, everything it asks of Lua included, as one protected call. Lua ends the whole program (exit(1), without
  // a word) at an error outside one: building the observation asks for memory too, and fifty characters went with
  // the one whose memory was full. Here it costs that character one thought.
  template <typename Fn>
  void guarded(Fn&& fn) {
    auto inside = [](lua_State* L) -> int {
      auto* f = static_cast<std::remove_reference_t<Fn>*>(lua_touserdata(L, 1));
      lua_settop(L, 0);
      (*f)();
      return 0;
    };
    if (lua_cpcall(L_, inside, &fn) != 0) {
      ++errors_;
      const char* message = lua_tostring(L_, -1);
      std::string text = strf("before or after the policy ran: %s (Lua holds %zu MB)", message ? message : "error", used_ >> 20);
      if (text != last_error_) WB_WARN(context_.name, "lua: %s", text.c_str());
      last_error_ = std::move(text);
      lua_settop(L_, 0);
      sink_ = nullptr;
      // Whatever was half built is rubbish now.
      if (used_ > kMemoryLimit / 2) lua_gc(L_, LUA_GCCOLLECT, 0);
    }
  }
  // Should an error still find no protected call, the program at least says whose it was before it ends.
  static int panic(lua_State* L) {
    void* ud = nullptr;
    lua_getallocf(L, &ud);
    auto* brain = static_cast<LuaBrain*>(ud);
    const char* message = lua_tostring(L, -1);
    fprintf(stderr, "wb: ending: %s: a Lua error outside every protected call: %s (Lua holds %zu MB)\n",
            brain->context_.name.c_str(), message ? message : "error", brain->used_ >> 20);
    return 0;
  }

  // Calls the function below `args` arguments. Errors are counted and kept;
  // they never propagate, and the next call starts clean.
  void call(int args, ActionSink& sink) {
    sink_ = &sink;
    budget_ = kInstructionBudget;
    if (lua_pcall(L_, args, 0, 0) != 0) {
      ++errors_;
      const char* message = lua_tostring(L_, -1);
      std::string text = message ? message : "error";
      if (text != last_error_) WB_WARN(context_.name, "lua: %s", text.c_str());
      last_error_ = std::move(text);
      lua_pop(L_, 1);
    }
    sink_ = nullptr;
    lua_settop(L_, 0);
  }

  static uint64_t check_guid(lua_State* L, int index) {
    const char* text = luaL_checkstring(L, index);
    char* end = nullptr;
    uint64_t guid = strtoull(text, &end, 16);
    if (!*text || *end || !guid) luaL_argerror(L, index, "expected a guid string");
    return guid;
  }

  // Carries out one action and returns its result to Lua.
  static int finish(lua_State* L, const Action& action) {
    LuaBrain* brain = self(L);
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside decide, on_message or on_input");
    std::string why;
    uint64_t result = brain->sink_->act(action, &why);
    if (!result) {
      lua_pushnil(L);
      lua_pushlstring(L, why.data(), why.size());
      return 2;
    }
    if (action.kind == kCast) {
      lua_pushnumber(L, static_cast<double>(result));
      return 1;
    }
    // Everything else: true, then the harness's number for it (an errand's id, to find
    // its receipt in obs.errands; 1 for an action that has none).
    lua_pushboolean(L, 1);
    lua_pushnumber(L, static_cast<double>(result));
    return 2;
  }

  // The same answer for a request that went to the sink by another door.
  static int answered(lua_State* L, uint64_t result, const std::string& why) {
    if (!result) {
      lua_pushnil(L);
      lua_pushlstring(L, why.data(), why.size());
      return 2;
    }
    lua_pushboolean(L, 1);
    lua_pushnumber(L, static_cast<double>(result));
    return 2;
  }

  static int l_move_to(lua_State* L) {
    Action a{};
    a.kind = kMoveTo;
    a.x = static_cast<float>(luaL_checknumber(L, 1));
    a.y = static_cast<float>(luaL_checknumber(L, 2));
    a.z = static_cast<float>(luaL_checknumber(L, 3));
    return finish(L, a);
  }
  static int l_step(lua_State* L) {   // wb.step(x, y, z): straight there without the mesh, 25 yd at most, nothing between.
    Action a{};
    a.kind = kMoveTo;
    a.flags = 1;
    a.x = static_cast<float>(luaL_checknumber(L, 1));
    a.y = static_cast<float>(luaL_checknumber(L, 2));
    a.z = static_cast<float>(luaL_checknumber(L, 3));
    return finish(L, a);
  }
  static int l_jump(lua_State* L) {   // wb.jump(x, y, z): a player's jump: 1.6 yd up at most, no faster over the ground than we run.
    Action a{};
    a.kind = kMoveTo;
    a.flags = 2;
    a.x = static_cast<float>(luaL_checknumber(L, 1));
    a.y = static_cast<float>(luaL_checknumber(L, 2));
    a.z = static_cast<float>(luaL_checknumber(L, 3));
    return finish(L, a);
  }
  static int l_approach(lua_State* L) {
    Action a{};
    a.kind = kApproach;
    a.guid = check_guid(L, 1);
    a.param = static_cast<float>(luaL_optnumber(L, 2, 3.0));
    return finish(L, a);
  }
  static int l_stop(lua_State* L) {
    Action a{};
    a.kind = kStop;
    return finish(L, a);
  }
  static int l_face(lua_State* L) {
    Action a{};
    a.kind = kFace;
    a.param = static_cast<float>(luaL_checknumber(L, 1));
    return finish(L, a);
  }
  static int l_face_unit(lua_State* L) {
    Action a{};
    a.kind = kFaceUnit;
    a.guid = check_guid(L, 1);
    return finish(L, a);
  }
  static int l_cast(lua_State* L) {  // wb.cast(spell [, guid [, tag]])
    Action a{};
    a.kind = kCast;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    if (!lua_isnoneornil(L, 2)) a.guid = check_guid(L, 2);
    a.tag = static_cast<uint32_t>(luaL_optnumber(L, 3, 0));
    return finish(L, a);
  }
  static int l_cast_at(lua_State* L) {  // wb.cast_at(spell, x, y, z [, tag])
    Action a{};
    a.kind = kCast;
    a.flags = kActionGroundTarget;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    a.x = static_cast<float>(luaL_checknumber(L, 2));
    a.y = static_cast<float>(luaL_checknumber(L, 3));
    a.z = static_cast<float>(luaL_checknumber(L, 4));
    a.tag = static_cast<uint32_t>(luaL_optnumber(L, 5, 0));
    return finish(L, a);
  }
  static int l_cancel(lua_State* L) {
    Action a{};
    a.kind = kCancelCast;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    return finish(L, a);
  }
  static int l_attack(lua_State* L) {
    Action a{};
    a.kind = kAttack;
    a.guid = check_guid(L, 1);
    return finish(L, a);
  }
  static int l_stop_attack(lua_State* L) {
    Action a{};
    a.kind = kStopAttack;
    return finish(L, a);
  }
  // What a character keeps across restarts (the Lua state and `memory` do not survive one): a plain
  // table of numbers, strings, booleans and tables, one file per character. wb.keep(table) replaces
  // it (written at most every ten seconds, and when the brain closes); wb.kept() reads this
  // character's, wb.kept(name) another's, for a newborn to read what its parents learned.
  static std::string kept_path(const std::string& name) {
    std::string lower;
    for (char c : name) {
      if (!isalnum(static_cast<unsigned char>(c))) return {};
      lower += static_cast<char>(tolower(static_cast<unsigned char>(c)));
    }
    if (lower.empty()) return {};
    if (const char* dir = getenv("WB_KEPT_DIR"); dir && *dir) return std::string(dir) + "/" + lower + ".lua";
    const char* home = getenv("HOME");
    return std::string(home ? home : "") + "/.local/state/wb/kept/" + lower + ".lua";
  }
  static bool kept_write(lua_State* L, int index, int depth, std::string* out) {
    if (depth > 12 || out->size() > kKeptBytes) return false;
    *out += '{';
    lua_pushnil(L);
    while (lua_next(L, index)) {
      int key = lua_type(L, -2), value = lua_type(L, -1);
      bool ok = (key == LUA_TNUMBER || key == LUA_TSTRING) &&
                (value == LUA_TNUMBER || value == LUA_TSTRING || value == LUA_TBOOLEAN || value == LUA_TTABLE);
      if (ok) {
        *out += '[';
        kept_scalar(L, lua_gettop(L) - 1, out);
        *out += "]=";
        if (value == LUA_TTABLE) {
          if (!kept_write(L, lua_gettop(L), depth + 1, out)) {
            lua_pop(L, 2);
            return false;
          }
        } else {
          kept_scalar(L, lua_gettop(L), out);
        }
        *out += ',';
      }
      lua_pop(L, 1);
    }
    *out += '}';
    return out->size() <= kKeptBytes;
  }
  static void kept_scalar(lua_State* L, int index, std::string* out) {
    switch (lua_type(L, index)) {
      case LUA_TBOOLEAN: *out += lua_toboolean(L, index) ? "true" : "false"; break;
      case LUA_TNUMBER: {
        double v = lua_tonumber(L, index);
        char text[40];
        if (v != v) v = 0;
        if (v > 1e300) v = 1e300;
        if (v < -1e300) v = -1e300;
        snprintf(text, sizeof text, "%.17g", v);
        *out += text;
        break;
      }
      default: {
        size_t n = 0;
        const char* text = lua_tolstring(L, index, &n);   // A string: lua_next is not disturbed.
        *out += '"';
        for (size_t i = 0; i < n; ++i) {
          char escaped[8];
          snprintf(escaped, sizeof escaped, "\\%03u", static_cast<unsigned>(static_cast<unsigned char>(text[i])));
          unsigned char c = static_cast<unsigned char>(text[i]);
          if (c < 32 || c > 126 || c == '"' || c == '\\') *out += escaped; else *out += text[i];
        }
        *out += '"';
      }
    }
  }
  // wb.keep_shared(table) / wb.kept_shared([name]): a second, small file per character (at most
  // 8 KB) for what OTHER characters read of us: a role, a place, a warning. A reader parses a few
  // hundred bytes, not the owner's whole memory. Same rules and timing as wb.keep.
  static std::string shared_path(const std::string& name) {
    std::string path = kept_path(name);
    if (!path.empty()) path.replace(path.size() - 4, 4, ".pub");
    return path;
  }
  static int keep_into(lua_State* L, bool shared) {
    LuaBrain* brain = self(L);
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_settop(L, 1);
    std::string text = "return ";
    if (!kept_write(L, 1, 0, &text)) return luaL_error(L, "wb.keep: the table is too deep or over %d bytes", kKeptBytes);
    if (shared && text.size() > kSharedBytes) return luaL_error(L, "wb.keep_shared: over %d bytes; it is for what others read", kSharedBytes);
    std::string& held = shared ? brain->shared_text_ : brain->kept_text_;
    if (text != held) {
      held = std::move(text);
      (shared ? brain->shared_dirty_ : brain->kept_dirty_) = true;
    }
    lua_pushboolean(L, 1);
    return 1;
  }
  // Boards: a named place where the few who have something to say post it, so a reader lists a
  // handful of names instead of trying every character.
  //   wb.post(board, table or nil)  our entry on the board (at most 8 KB), or nil to take it down.
  //                                 Handed to the disk at once, and only when it differs from our last post.
  //   wb.posters(board)             the names posted there, lower case.
  //   wb.posted(board, name)        that name's entry, or an empty table.
  static std::string board_path(const char* board, const std::string& name) {
    std::string who = kept_path(name), b;
    for (const char* c = board; *c; ++c) {
      if (!isalnum(static_cast<unsigned char>(*c)) || b.size() >= 24) return {};
      b += static_cast<char>(tolower(static_cast<unsigned char>(*c)));
    }
    if (who.empty() || b.empty()) return {};
    size_t slash = who.rfind('/');
    return who.substr(0, slash) + "/board-" + b + who.substr(slash, who.size() - slash - 4) + ".pub";
  }
  static int l_post(lua_State* L) {
    LuaBrain* brain = self(L);
    const char* board = luaL_checkstring(L, 1);
    std::string path = board_path(board, brain->context_.name);
    if (path.empty()) return luaL_error(L, "wb.post: a board's name is letters and digits, at most 24");
    std::string text;
    if (!lua_isnoneornil(L, 2)) {
      luaL_checktype(L, 2, LUA_TTABLE);
      lua_settop(L, 2);
      text = "return ";
      if (!kept_write(L, 2, 0, &text) || text.size() > kSharedBytes) return luaL_error(L, "wb.post: too deep or over %d bytes", kSharedBytes);
    }
    Post& last = brain->posted_[board];
    if (text != last.text || text.empty() || (last.failed && *last.failed)) {   // One the disk refused is tried again.
      last.text = text;
      if (text.empty()) {
        last.failed = nullptr;
        Disk::get().remove(path);
      } else {
        last.failed = std::make_shared<std::atomic<bool>>(false);
        Disk::get().replace(path, std::move(text), last.failed);
      }
    }
    lua_pushboolean(L, true);
    return 1;
  }
  static int l_posters(lua_State* L) {
    std::string dir = board_path(luaL_checkstring(L, 1), "x");
    lua_newtable(L);
    if (dir.empty()) return 1;
    dir.resize(dir.size() - 6);
    int n = 0;
    for (const std::string& name : Disk::get().list(dir)) {
      if (name.size() <= 4 || name.compare(name.size() - 4, 4, ".pub") != 0) continue;
      lua_pushlstring(L, name.data(), name.size() - 4);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  static int l_posted(lua_State* L) {
    std::string path = board_path(luaL_checkstring(L, 1), luaL_checkstring(L, 2)), text;
    if (!path.empty()) Disk::get().read(path, &text, kSharedBytes + 16);
    if (text.empty() || text[0] == 27 || text.size() > kSharedBytes + 16 || luaL_loadbuffer(L, text.data(), text.size(), "=posted")) {
      lua_newtable(L);
      return 1;
    }
    lua_newtable(L);
    lua_setfenv(L, -2);
    if (lua_pcall(L, 0, 1, 0) || !lua_istable(L, -1)) lua_newtable(L);
    return 1;
  }
  static int l_keep(lua_State* L) { return keep_into(L, false); }
  static int l_keep_shared(lua_State* L) { return keep_into(L, true); }
  static int l_kept(lua_State* L) { return kept_from(L, false); }
  static int l_kept_shared(lua_State* L) { return kept_from(L, true); }
  static int kept_from(lua_State* L, bool shared) {
    LuaBrain* brain = self(L);
    bool own = lua_isnoneornil(L, 1) || strcasecmp(luaL_checkstring(L, 1), brain->context_.name.c_str()) == 0;
    std::string text;
    const std::string& held = shared ? brain->shared_text_ : brain->kept_text_;
    if (own && !held.empty()) {
      text = held;
    } else {
      const std::string who = own ? brain->context_.name : std::string(luaL_checkstring(L, 1));
      std::string path = shared ? shared_path(who) : kept_path(who);
      if (!path.empty()) Disk::get().read(path, &text, kKeptBytes + 16);   // Also what waits to be written.
    }
    // Text only (never bytecode), run with no globals at all: a table literal needs none.
    // Our own is read far more often than it changes: what it was compiled to is held, and run
    // again for a table of the caller's own.
    const char* slot = shared ? "wb.compiled_shared" : "wb.compiled_kept";
    std::string& compiled = shared ? brain->shared_compiled_ : brain->kept_compiled_;
    bool ready = false;
    if (own && !text.empty() && text == compiled) {
      lua_getfield(L, LUA_REGISTRYINDEX, slot);
      if (!(ready = lua_isfunction(L, -1))) lua_pop(L, 1);
    }
    if (!ready) {
      if (text.empty() || text[0] == 27 || text.size() > kKeptBytes + 16 || luaL_loadbuffer(L, text.data(), text.size(), "=kept")) {
        lua_newtable(L);
        return 1;
      }
      if (own) {
        lua_pushvalue(L, -1), lua_setfield(L, LUA_REGISTRYINDEX, slot);
        compiled = text;
      }
    }
    lua_newtable(L);
    lua_setfenv(L, -2);
    if (lua_pcall(L, 0, 1, 0) || !lua_istable(L, -1)) lua_newtable(L);
    return 1;
  }
  void flush_kept(bool now) {
    flush_one(now, false);
    flush_one(now, true);
  }
  void flush_one(bool now, bool shared) {
    bool& kept_dirty_ = shared ? shared_dirty_ : this->kept_dirty_;
    std::chrono::steady_clock::time_point& kept_written_ = shared ? shared_written_ : this->kept_written_;
    const std::string& kept_text_ = shared ? shared_text_ : this->kept_text_;
    if (!kept_dirty_) return;
    auto at = std::chrono::steady_clock::now();
    if (!now && at - kept_written_ < std::chrono::seconds(10)) return;
    std::string path = shared ? shared_path(context_.name) : kept_path(context_.name);
    if (path.empty()) return;
    Disk::get().replace(path, kept_text_);   // Which says so when it cannot.
    kept_dirty_ = false;   // A failed write is not retried every tick; the next change tries again.
    kept_written_ = at;
  }

  static int l_log(lua_State* L) {
    size_t n = 0;
    const char* text = luaL_checklstring(L, 1, &n);
    WB_INFO(self(L)->context_.name, "lua: %.*s", static_cast<int>(n > 500 ? 500 : n), text);
    return 0;
  }
  static int l_tell(lua_State* L) {  // wb.tell(peer, text): to another character's on_message.
    LuaBrain* brain = self(L);
    const char* peer = luaL_checkstring(L, 1);
    size_t n = 0;
    const char* text = luaL_checklstring(L, 2, &n);
    bool ok = brain->context_.bus->send_to_path(
        bus::socket_path(brain->context_.runtime_dir, peer), bus::kPolicy, 0, ++brain->tell_seq_,
        brain->context_.guid, {reinterpret_cast<const uint8_t*>(text), n});
    lua_pushboolean(L, ok);
    return 1;
  }
  // wb.is_ours(name) -> whether a wb character of that name is running on this machine (its bus
  // socket is there). A party member who is not ours is a person at a keyboard.
  static int l_is_ours(lua_State* L) {
    LuaBrain* brain = self(L);
    std::string path = bus::socket_path(brain->context_.runtime_dir, luaL_checkstring(L, 1));
    lua_pushboolean(L, access(path.c_str(), F_OK) == 0);
    return 1;
  }
  static int l_tell_party(lua_State* L) {  // wb.tell_party(text): to every other member. Returns how many got it.
    LuaBrain* brain = self(L);
    size_t n = 0;
    const char* text = luaL_checklstring(L, 1, &n);
    int delivered = 0;
    // The whole group as the server lists it; a raid is more than the four party slots observed.
    std::vector<std::string> peers = brain->party_names_;
    if (brain->context_.book && brain->context_.book->group) {
      peers.clear();
      for (const auto& member : brain->context_.book->group())
        if (!member.second.empty()) peers.push_back(member.second);
    }
    for (const std::string& peer : peers)
      delivered += brain->context_.bus->send_to_path(
          bus::socket_path(brain->context_.runtime_dir, peer), bus::kPolicy, 0, ++brain->tell_seq_,
          brain->context_.guid, {reinterpret_cast<const uint8_t*>(text), n});
    lua_pushnumber(L, delivered);
    return 1;
  }
  static int l_invite(lua_State* L) {
    LuaBrain* brain = self(L);
    size_t n = 0;
    const char* name = luaL_checklstring(L, 1, &n);
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    lua_pushboolean(L, brain->sink_->invite({name, n}));
    return 1;
  }
  static int l_accept_invite(lua_State* L) {
    Action a{};
    a.kind = kAcceptInvite;
    return finish(L, a);
  }
  static int l_decline_invite(lua_State* L) {
    Action a{};
    a.kind = kDeclineInvite;
    return finish(L, a);
  }
  static int l_leave_party(lua_State* L) {
    Action a{};
    a.kind = kLeaveParty;
    return finish(L, a);
  }
  static int l_loot(lua_State* L) {  // wb.loot(guid): open, take everything, close. A box in our bags too, once it is unlocked.
    Action a{};
    a.kind = kLoot;
    a.guid = check_guid(L, 1);
    return finish(L, a);
  }
  // Errands. Each returns what happened to the request; its outcome shows up
  // in obs.errands on a later tick.
  static int errand(lua_State* L, uint8_t kind, bool with_guid, uint32_t number, float param) {
    Action a{};
    a.kind = kind;
    if (with_guid) a.guid = check_guid(L, 1);
    a.spell = number;
    a.param = param;
    return finish(L, a);
  }
  static int l_use_item(lua_State* L) {  // wb.use_item(item[, target unit or object])
    Action a{};
    a.kind = kUseItem;
    a.guid = check_guid(L, 1);
    if (!lua_isnoneornil(L, 2)) a.target = check_guid(L, 2);
    return finish(L, a);
  }
  static int l_use_item_at(lua_State* L) {  // wb.use_item_at(item, x, y, z): put down on the ground there
    Action a{};
    a.kind = kUseItem;
    a.flags = kActionGroundTarget;
    a.guid = check_guid(L, 1);
    a.x = static_cast<float>(luaL_checknumber(L, 2));
    a.y = static_cast<float>(luaL_checknumber(L, 3));
    a.z = static_cast<float>(luaL_checknumber(L, 4));
    return finish(L, a);
  }
  static int l_use_object(lua_State* L) { return errand(L, kUseObject, true, 0, 0); }
  static int l_equip(lua_State* L) {   // wb.equip(item[, worn slot 0-18, bag place 19-22])
    return errand(L, kEquip, true, lua_isnoneornil(L, 2) ? 0 : static_cast<uint32_t>(luaL_checknumber(L, 2)) + 1, 0);
  }
  static int l_unequip(lua_State* L) { return errand(L, kUnequip, true, 0, 0); }   // wb.unequip(item we wear): into a bag
  static int l_vendor(lua_State* L) { return errand(L, kVendorList, true, 0, 0); }
  static int l_sell(lua_State* L) {
    return errand(L, kSell, true, 0, static_cast<float>(luaL_optnumber(L, 2, 0)));
  }
  static int l_buy(lua_State* L) {
    return errand(L, kBuy, false, static_cast<uint32_t>(luaL_checknumber(L, 1)),
                  static_cast<float>(luaL_optnumber(L, 2, 1)));
  }
  // wb.repair(npc[, item guid]): mend everything, or the one item named (what a thin purse can afford).
  static int l_repair(lua_State* L) {
    Action a{};
    a.kind = kRepair;
    a.guid = check_guid(L, 1);
    if (!lua_isnoneornil(L, 2)) a.target = check_guid(L, 2);
    return finish(L, a);
  }
  static int l_quest_hello(lua_State* L) { return errand(L, kQuestHello, true, 0, 0); }
  // wb.gossip_select(npc, index): one of wb.dialog().options, by its index. An errand: done with
  // note "menu closed" or "next menu shown"; what the choice does is then seen in the world.
  static int l_gossip_select(lua_State* L) {
    return errand(L, kGossipSelect, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0);
  }
  static int l_quest_accept(lua_State* L) {
    return errand(L, kQuestAccept, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0);
  }
  static int l_quest_turn_in(lua_State* L) {
    return errand(L, kQuestTurnIn, true, static_cast<uint32_t>(luaL_checknumber(L, 2)),
                  static_cast<float>(luaL_optnumber(L, 3, 0)));
  }
  static int l_raise_self(lua_State* L) { return errand(L, kRaiseSelf, false, 0, 0); }   // wb.raise_self(): see wb.self_raise
  static int l_release(lua_State* L) { return errand(L, kRelease, false, 0, 0); }
  static int l_reclaim(lua_State* L) { return errand(L, kReclaim, false, 0, 0); }
  static int l_spirit_healer(lua_State* L) { return errand(L, kSpiritHealer, true, 0, 0); }
  static int l_spirit_queue(lua_State* L) { return errand(L, kSpiritQueue, true, 0, 0); }
  // wb.bind(innkeeper): make that inn our home, where the hearthstone takes us. An errand (kind 18).
  static int l_bind(lua_State* L) { return errand(L, kBind, true, 0, 0); }
  // Flight paths. A flight master is a unit with npc flag 0x2000; stand beside him.
  // wb.taxi_ask(flight_master): an errand ("taxi_ask"); done, wb.taxi_board() holds what he showed.
  //   A node new to us is learned by asking (the errand's note says "learned this node").
  // wb.taxi(flight_master, node): an errand ("taxi_go"): fly to a known node by the cheapest way over
  //   known nodes. Failed with a note when he was not asked first, the node is not known or no way
  //   leads there; failed with the server's code otherwise (3 not enough money, 8 mounted, 9
  //   shapeshifted, 10 moving, 12 not standing). Done: we are in the air; the server carries us
  //   (obs unit_flags bit 0x100000 on ourselves while flying) and sets us down at the node.
  // wb.taxi_board(): nil before any flight master was asked, else { npc, here, age (seconds),
  //   nodes = { { id, name, map, x, y, z, legs, cost (copper, before any discount) }, ... } }: every
  //   node we know; legs is 0 for the node we stand at, nil when no way leads there.
  // wb.taxi_nodes([map]): every node of the client's data { id, name, map, x, y, z, horde, alliance }
  //   (horde/alliance: that side flies from it), known to us or not; the policy picks one near a goal.
  static int l_taxi_ask(lua_State* L) { return errand(L, kTaxiAsk, true, 0, 0); }
  static int l_taxi(lua_State* L) { return errand(L, kTaxiGo, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0); }
  static void push_taxi_node(lua_State* L, const TaxiNode& n) {
    lua_newtable(L);
    lua_pushnumber(L, n.id); lua_setfield(L, -2, "id");
    lua_pushstring(L, n.name.c_str()); lua_setfield(L, -2, "name");
    lua_pushnumber(L, n.map); lua_setfield(L, -2, "map");
    lua_pushnumber(L, n.pos.x); lua_setfield(L, -2, "x");
    lua_pushnumber(L, n.pos.y); lua_setfield(L, -2, "y");
    lua_pushnumber(L, n.pos.z); lua_setfield(L, -2, "z");
  }
  static int l_taxi_board(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    const Taxi* taxi = Taxi::get();
    if (!errands || !taxi || !errands->taxi().here) return 0;
    const TaxiBoard& b = errands->taxi();
    lua_newtable(L);
    char text[17];
    snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(b.npc));
    lua_pushstring(L, text); lua_setfield(L, -2, "npc");
    lua_pushnumber(L, b.here); lua_setfield(L, -2, "here");
    lua_pushnumber(L, static_cast<double>(Loop::clock_ms() - b.at_ms) / 1000.0); lua_setfield(L, -2, "age");
    lua_newtable(L);
    int i = 0;
    for (const TaxiNode& n : taxi->nodes()) {
      if (!Taxi::in_mask(b.known, n.id)) continue;
      push_taxi_node(L, n);
      if (n.id == b.here) {
        lua_pushnumber(L, 0); lua_setfield(L, -2, "legs");
        lua_pushnumber(L, 0); lua_setfield(L, -2, "cost");
      } else {
        uint32_t cost = 0;
        size_t way = taxi->route(b.here, n.id, b.known, &cost).size();
        if (way >= 2) {
          lua_pushnumber(L, static_cast<double>(way - 1)); lua_setfield(L, -2, "legs");
          lua_pushnumber(L, cost); lua_setfield(L, -2, "cost");
        }
      }
      lua_rawseti(L, -2, ++i);
    }
    lua_setfield(L, -2, "nodes");
    return 1;
  }
  static int l_taxi_nodes(lua_State* L) {
    const Taxi* taxi = Taxi::get();
    if (!taxi) return 0;
    bool any = lua_isnoneornil(L, 1);
    uint32_t map = any ? 0 : static_cast<uint32_t>(luaL_checknumber(L, 1));
    lua_newtable(L);
    int i = 0;
    for (const TaxiNode& n : taxi->nodes()) {
      if (!any && n.map != map) continue;
      if (!n.horde_mount && !n.alliance_mount) continue;
      push_taxi_node(L, n);
      lua_pushboolean(L, n.horde_mount != 0); lua_setfield(L, -2, "horde");
      lua_pushboolean(L, n.alliance_mount != 0); lua_setfield(L, -2, "alliance");
      lua_rawseti(L, -2, ++i);
    }
    return 1;
  }

  // The post. A mailbox is a game object of type 19 in obs.objects; stand beside it. Every
  // request is an errand: true and its id come back, and its outcome shows in obs.errands
  // (kind "mail_list", "mail_send", "mail_take", "mail_delete", "mail_return") as done, failed
  // with the server's error in `code` (3 not enough money, 4 recipient not found, 1 no room
  // in the bags...) or unknown when the server said nothing (too far from the mailbox).
  //
  // wb.mail_list(mailbox): ask for the inbox. Done: count mails shown, arg how many the server holds.
  static int l_mail_list(lua_State* L) { return errand(L, kMailList, true, 0, 0); }
  // wb.mail_take(mailbox, mail_id): the money and every item of a mail in the last list.
  // Taking from a cash-on-delivery mail pays its `cod`.
  static int l_mail_take(lua_State* L) {
    return errand(L, kMailTake, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0);
  }
  // wb.mail_delete(mailbox, mail_id): gone for good, with anything still attached.
  static int l_mail_delete(lua_State* L) {
    return errand(L, kMailDelete, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0);
  }
  // wb.mail_return(mailbox, mail_id): back to the player who sent it.
  static int l_mail_return(lua_State* L) {
    return errand(L, kMailReturn, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0);
  }
  // wb.mail_check(): ask the server whether unread mail waits; wb.mail_waiting() has the answer later.
  static int l_mail_check(lua_State* L) { return errand(L, kMailCheck, false, 0, 0); }
  // wb.mail_waiting() -> true once the server has said there is mail we have not listed since.
  static int l_mail_waiting(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    if (!errands) return 0;
    const MailNotice& n = errands->mail_notice();
    uint64_t listed = errands->inbox().at_ms;
    lua_pushboolean(L, (n.received_ms && n.received_ms >= listed) || (n.asked_ms && n.asked_ms >= listed && n.senders > 0));
    return 1;
  }
  // wb.mail_send(mailbox, name, subject, body, copper[, {item guids}[, cod]]): up to 12 items;
  // the server takes postage on top (30 copper an item, or for a letter).
  static int l_mail_send(lua_State* L) {
    LuaBrain* brain = self(L);
    ActionSink::Letter letter;
    letter.mailbox = check_guid(L, 1);
    size_t n = 0;
    const char* text = luaL_checklstring(L, 2, &n);
    letter.to.assign(text, n);
    text = luaL_optlstring(L, 3, "", &n);
    letter.subject.assign(text, n);
    text = luaL_optlstring(L, 4, "", &n);
    letter.body.assign(text, n);
    letter.money = static_cast<uint32_t>(luaL_optnumber(L, 5, 0));
    if (lua_istable(L, 6)) {
      int count = static_cast<int>(lua_objlen(L, 6));
      for (int i = 1; i <= count; ++i) {
        lua_rawgeti(L, 6, i);
        letter.items.push_back(check_guid(L, -1));
        lua_pop(L, 1);
      }
    } else if (!lua_isnoneornil(L, 6)) {
      return luaL_argerror(L, 6, "expected an array of item guids");
    }
    letter.cod = static_cast<uint32_t>(luaL_optnumber(L, 7, 0));
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    std::string why;
    return answered(L, brain->sink_->mail_send(letter, &why), why);
  }
  // wb.mail() -> the last inbox received, or nil: an array of
  //   { id, type, sender, subject, body, money, cod, days_left, read, items = { { slot, entry, count, name } } }
  // type 0 is from a player (sender is a guid; otherwise an entry number as text), 2 the auction house.
  static int l_mail(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    if (!errands || !errands->inbox().at_ms) return 0;
    const Inbox& in = errands->inbox();
    lua_createtable(L, static_cast<int>(in.mails.size()), 0);
    int n = 0;
    for (const Mail& m : in.mails) {
      lua_createtable(L, 0, 10);
      set(L, "id", static_cast<double>(m.id));
      set(L, "type", static_cast<double>(m.type));
      set_guid(L, "sender", m.sender);
      lua_pushlstring(L, m.subject.data(), m.subject.size()), lua_setfield(L, -2, "subject");
      lua_pushlstring(L, m.body.data(), m.body.size()), lua_setfield(L, -2, "body");
      set(L, "money", static_cast<double>(m.money));
      set(L, "cod", static_cast<double>(m.cod));
      set(L, "days_left", static_cast<double>(m.days_left));
      set(L, "read", (m.flags & 1) != 0);
      lua_createtable(L, static_cast<int>(m.items.size()), 0);
      int k = 0;
      for (const MailItem& item : m.items) {
        lua_createtable(L, 0, 4);
        set(L, "slot", static_cast<double>(item.slot));
        set(L, "entry", static_cast<double>(item.entry));
        set(L, "count", static_cast<double>(item.count));
        if (const ItemName* info = Names::get().item(item.entry)) set(L, "name", info->name.c_str());
        lua_rawseti(L, -2, ++k);
      }
      lua_setfield(L, -2, "items");
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }

  // The auction house. Stand beside an auctioneer (a creature with npc_flags bit 0x200000).
  // Errands again: kinds "auction_list", "auction_mine", "auction_bids", "auction_sell",
  // "auction_bid", "auction_cancel", "auction_hello"; a failure's `code` is the server's
  // (3 not enough money, 4 not found, 5 a higher bid stands, 7 the bid adds too little,
  // 10 our own auction, 2 its catch-all refusal).
  //
  // wb.auction_search(npc, { name=, min_level=, max_level=, class=, subclass=, slot=, quality=,
  //                          usable=, start=, sort=, descending= }): every field optional.
  // class and subclass are the item's own (ItemClass.dbc: 0 consumable, 2 weapon, 4 armor,
  // 7 trade goods...), slot its inventory type, quality the least wanted (0 poor ... 4 epic),
  // start the offset of the first result (a page is 50), sort a column (0 level, 1 quality,
  // 2 buyout, 3 time left, 5 name, 6 lowest price, 7 owner, 8 bid, 9 stack size).
  // Done: count results in the page, arg the number of matches.
  static int l_auction_search(lua_State* L) {
    LuaBrain* brain = self(L);
    uint64_t npc = check_guid(L, 1);
    AuctionQuery q;
    if (lua_istable(L, 2)) {
      auto number = [&](const char* key, double otherwise) {
        lua_getfield(L, 2, key);
        double v = lua_isnumber(L, -1) ? lua_tonumber(L, -1) : otherwise;
        lua_pop(L, 1);
        return v;
      };
      auto filter = [&](const char* key) {
        double v = number(key, -1);
        return v < 0 ? 0xffffffffu : static_cast<uint32_t>(v);
      };
      lua_getfield(L, 2, "name");
      size_t n = 0;
      if (const char* text = lua_tolstring(L, -1, &n)) q.name.assign(text, n);
      lua_pop(L, 1);
      q.min_level = static_cast<uint8_t>(number("min_level", 0));
      q.max_level = static_cast<uint8_t>(number("max_level", 0));
      q.item_class = filter("class"), q.subclass = filter("subclass");
      q.inventory_type = filter("slot"), q.quality = filter("quality");
      q.start = static_cast<uint32_t>(number("start", 0));
      lua_getfield(L, 2, "usable");
      q.usable = lua_toboolean(L, -1) != 0;
      lua_getfield(L, 2, "descending");
      bool descending = lua_toboolean(L, -1) != 0;
      lua_pop(L, 2);
      if (double column = number("sort", -1); column >= 0) q.sort.push_back({static_cast<uint8_t>(column), descending});
    } else if (!lua_isnoneornil(L, 2)) {
      return luaL_argerror(L, 2, "expected a table of filters");
    }
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    std::string why;
    return answered(L, brain->sink_->auction_search(npc, q, &why), why);
  }
  // wb.auction_sell(npc, item_guid, count, bid, buyout, hours): count 0 for the whole stack,
  // prices in copper for the lot, buyout 0 for none, hours 12, 24 or 48 (the server ignores
  // any other). It keeps a deposit. Done: arg is the new auction's id.
  static int l_auction_sell(lua_State* L) {
    LuaBrain* brain = self(L);
    uint64_t npc = check_guid(L, 1), item = check_guid(L, 2);
    auto count = static_cast<uint32_t>(luaL_optnumber(L, 3, 0)), bid = static_cast<uint32_t>(luaL_checknumber(L, 4));
    auto buyout = static_cast<uint32_t>(luaL_optnumber(L, 5, 0));
    auto minutes = static_cast<uint32_t>(luaL_optnumber(L, 6, 24) * 60);
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    std::string why;
    return answered(L, brain->sink_->auction_sell(npc, item, count, bid, buyout, minutes, &why), why);
  }
  // wb.auction_bid(npc, auction_id, copper): offering the buyout price or more buys it at once.
  static int l_auction_bid(lua_State* L) {
    Action a{};
    a.kind = kAuctionBid;
    a.guid = check_guid(L, 1);
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 2));
    a.target = static_cast<uint64_t>(luaL_checknumber(L, 3));
    return finish(L, a);
  }
  // wb.auction_cancel(npc, auction_id): take one of ours down (the server keeps the deposit).
  static int l_auction_cancel(lua_State* L) {
    return errand(L, kAuctionCancel, true, static_cast<uint32_t>(luaL_checknumber(L, 2)), 0);
  }
  // wb.auction_mine(npc), wb.auction_bids(npc): ask for what we have up, and what we lead the bidding on.
  static int l_auction_mine(lua_State* L) { return errand(L, kAuctionMine, true, 0, 0); }
  static int l_auction_bids(lua_State* L) { return errand(L, kAuctionBids, true, 0, 0); }
  // wb.auction_hello(npc): which house this auctioneer serves. Done: arg is its id. Nothing else needs it first.
  static int l_auction_hello(lua_State* L) { return errand(L, kAuctionHello, true, 0, 0); }
  // wb.auctions([which]) -> the last page received, or nil: an array of
  //   { id, entry, name, count, owner, start_bid, bid, min_increment, buyout, seconds_left, bidder, total }
  // which: "search" (the default), "mine" or "bids". bid is the current bid (0 for none, then
  // start_bid is the least to offer; else bid + min_increment). total, the same in every row, is
  // the number of matches; an empty page is an empty array. seconds_left is as of when it arrived.
  static int l_auctions(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    if (!errands) return 0;
    static const char* const which[] = {"search", "mine", "bids", nullptr};
    int list = luaL_checkoption(L, 1, "search", which);
    const AuctionPage& page = list == 1 ? errands->auctions_mine() : list == 2 ? errands->auctions_bid() : errands->auctions();
    if (!page.at_ms) return 0;
    lua_createtable(L, static_cast<int>(page.items.size()), 0);
    int n = 0;
    for (const Auction& a : page.items) {
      lua_createtable(L, 0, 12);
      set(L, "id", static_cast<double>(a.id));
      set(L, "entry", static_cast<double>(a.entry));
      if (const ItemName* info = Names::get().item(a.entry)) set(L, "name", info->name.c_str());
      set(L, "count", static_cast<double>(a.count));
      set_guid(L, "owner", a.owner);
      set(L, "start_bid", static_cast<double>(a.start_bid));
      set(L, "bid", static_cast<double>(a.bid));
      set(L, "min_increment", static_cast<double>(a.min_increment));
      set(L, "buyout", static_cast<double>(a.buyout));
      set(L, "seconds_left", static_cast<double>(a.time_left_ms) / 1000.0);
      set_guid(L, "bidder", a.bidder);
      set(L, "total", static_cast<double>(page.total));
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.auction_notices() -> what the server said unasked, oldest first (the last 16):
  //   { auction, item, ours, bid, bidder }
  // ours: an auction we put up sold for `bid` (0: it expired). Otherwise one we bid on: `bidder`
  // outbid us with `bid`, or we won it when bid is 0. Goods and money come by mail either way.
  static int l_auction_notices(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    if (!errands) return 0;
    lua_createtable(L, static_cast<int>(errands->auction_notices().size()), 0);
    int n = 0;
    for (const AuctionNotice& note : errands->auction_notices()) {
      lua_createtable(L, 0, 6);
      set(L, "auction", static_cast<double>(note.auction));
      set(L, "item", static_cast<double>(note.item));
      set(L, "ours", note.ours);
      set(L, "bid", static_cast<double>(note.bid));
      set_guid(L, "bidder", note.bidder);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.transports(): scheduled transports in view (boats, zeppelins), each
  //   { guid, entry, map, x, y, z, waiting, stops = { { map, x, y, z, arrives_in, leaves_in } } }
  // with times in seconds by the server's timetable; a stop with leaves_in < arrives_in is where it is now.
  static int l_transports(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_newtable(L);
    if (!book || !book->transports) return 1;
    int n = 0;
    for (const TransportView& t : book->transports()) {
      lua_createtable(L, 0, 8);
      set_guid(L, "guid", t.guid);
      set(L, "entry", static_cast<double>(t.entry));
      set(L, "map", static_cast<double>(t.map));
      set(L, "x", static_cast<double>(t.at.x)), set(L, "y", static_cast<double>(t.at.y)), set(L, "z", static_cast<double>(t.at.z));
      lua_pushboolean(L, t.waiting), lua_setfield(L, -2, "waiting");
      if (t.lift) lua_pushboolean(L, 1), lua_setfield(L, -2, "lift");
      lua_createtable(L, static_cast<int>(t.stops.size()), 0);
      int k = 0;
      for (const auto& s : t.stops) {
        lua_createtable(L, 0, 6);
        set(L, "map", static_cast<double>(s.map));
        set(L, "x", static_cast<double>(s.at.x)), set(L, "y", static_cast<double>(s.at.y)), set(L, "z", static_cast<double>(s.at.z));
        set(L, "arrives_in", s.arrive_in_ms / 1000.0), set(L, "leaves_in", s.depart_in_ms / 1000.0);
        lua_rawseti(L, -2, ++k);
      }
      lua_setfield(L, -2, "stops");
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  static bool opt_vec(lua_State* L, int at, Vec3* v) {
    if (lua_isnoneornil(L, at)) return false;
    v->x = static_cast<float>(luaL_checknumber(L, at)), v->y = static_cast<float>(luaL_checknumber(L, at + 1));
    v->z = static_cast<float>(luaL_checknumber(L, at + 2));
    return true;
  }
  // Places as x, y, z, x, y, z, ... from argument `at` to the last.
  static std::vector<Vec3> rest_vecs(lua_State* L, int at) {
    // Whatever is no number is refused first: an error out of Lua would skip the vector's end.
    for (int i = at; !lua_isnoneornil(L, i); i += 3) luaL_checknumber(L, i), luaL_checknumber(L, i + 1), luaL_checknumber(L, i + 2);
    std::vector<Vec3> out;
    for (Vec3 v; opt_vec(L, at, &v); at += 3) out.push_back(v);
    return out;
  }
  static int say_why(lua_State* L, const std::string& why) {
    lua_pushboolean(L, why.empty());
    if (why.empty()) return 1;
    lua_pushstring(L, why.c_str());
    return 2;
  }
  // wb.board(guid[, x, y, z[, x, y, z, ...]]): step aboard a transport within 80 yd, to stand at that offset on it
  // (default: beside its crew). True, or false and why. The server then carries us. A lift (`lift` in
  // wb.transports()) is boarded only while it waits level with us and within 20 yd.
  // Further places are walked to from the first, at walking pace, and wb.deck() tells when we are there. To come aboard
  // as a player does, begin where we stand: wb.board(guid, x0, y0, z0, x, y, z) with x0, y0, z0 = wb.deck_offset(guid, obs.x, obs.y, obs.z).
  static int l_board(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    return say_why(L, book && book->board ? book->board(check_guid(L, 1), rest_vecs(L, 2)) : "not available");
  }
  // wb.deck_walk(x, y, z[, x, y, z, ...]): aboard, walk to these places on deck, one after the other, in a straight line
  // each: what stands in the way is for the policy to know. The places are in the transport's own frame. A new order takes
  // the place of the last, wb.stop() ends it, a change of map ends it too. True, or false and why.
  static int l_deck_walk(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    return say_why(L, book && book->deck_walk ? book->deck_walk(rest_vecs(L, 1)) : "not available");
  }
  // wb.deck() -> x, y, z, walking: where we stand on the transport in its own frame, and whether we are on the way; nil ashore.
  static int l_deck(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    Vec3 at;
    bool walking = false;
    if (!book || !book->deck || !book->deck(&at, &walking)) return 0;
    lua_pushnumber(L, at.x), lua_pushnumber(L, at.y), lua_pushnumber(L, at.z), lua_pushboolean(L, walking);
    return 4;
  }
  // wb.deck_offset(guid, x, y, z) -> x, y, z: a place in the world as that transport's frame has it at this moment.
  static int l_deck_offset(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    const uint64_t guid = check_guid(L, 1);
    Vec3 v, out;
    if (!opt_vec(L, 2, &v) || !book || !book->deck_offset || !book->deck_offset(guid, v, &out)) return 0;
    lua_pushnumber(L, out.x), lua_pushnumber(L, out.y), lua_pushnumber(L, out.z);
    return 3;
  }
  // wb.alight([x, y, z[, x, y, z, ...]]): step off, to that place within 80 yd or the nearest ground;
  // off a lift, the nearest landing level with it, none while it is between them. True, or false and why.
  // With places on deck after the first (the transport's own frame) we walk by them, and step off from the last: true then
  // means the walk has begun, and wb.riding() is nil once we are off. If the transport sails meanwhile we stay aboard.
  static int l_alight(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    Vec3 v;
    bool has = opt_vec(L, 1, &v);
    return say_why(L, book && book->alight ? book->alight(has ? &v : nullptr, has ? rest_vecs(L, 4) : std::vector<Vec3>{}) : "not available");
  }
  // wb.riding(): the transport we are aboard, or nil.
  // wb.bobber() -> { guid =, x =, y =, z =, bite = true | false, bite_ago = seconds | nil }; nil when no line of
  // ours is out. Fishing: cast it facing water with a pole in hand, wait for `bite`, then wb.use_object(guid).
  static int l_bobber(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    Vec3 at{};
    int64_t ago = -1;
    const uint64_t guid = book && book->bobber ? book->bobber(&at, &ago) : 0;
    if (!guid) return 0;
    lua_newtable(L);
    char text[24];
    snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(guid));
    lua_pushstring(L, text), lua_setfield(L, -2, "guid");
    lua_pushnumber(L, at.x), lua_setfield(L, -2, "x");
    lua_pushnumber(L, at.y), lua_setfield(L, -2, "y");
    lua_pushnumber(L, at.z), lua_setfield(L, -2, "z");
    lua_pushboolean(L, ago >= 0), lua_setfield(L, -2, "bite");
    if (ago >= 0) lua_pushnumber(L, static_cast<double>(ago) / 1000.0), lua_setfield(L, -2, "bite_ago");
    return 1;
  }
  // wb.show("fishing", 120): the stream's camera ranking is told that this is worth seeing here, now or within that
  // time. A new camera takes most of a minute, so say it ahead. wb.show() takes it back. Letters, digits, _ and -.
  static int l_show(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    std::string what;
    for (const char* c = luaL_optstring(L, 1, ""); *c && what.size() < 24; ++c)
      if (isalnum(static_cast<unsigned char>(*c)) || *c == '_' || *c == '-') what += *c;
    double seconds = luaL_optnumber(L, 2, 60);
    if (!(seconds > 0)) seconds = 0;
    if (book && book->show) book->show(what, std::min(seconds, 600.0));
    return 0;
  }
  // A Lua value as JSON: a table with items 1..n is a list, any other an object by its string keys.
  static bool to_json(lua_State* L, int index, int depth, std::string* out) {
    if (index < 0) index = lua_gettop(L) + 1 + index;
    if (depth > 6 || out->size() > 4000 || !lua_checkstack(L, 4)) return false;
    char number[40];
    switch (lua_type(L, index)) {
      case LUA_TBOOLEAN: *out += lua_toboolean(L, index) ? "true" : "false"; return true;
      case LUA_TNUMBER: {
        double v = lua_tonumber(L, index);
        if (!std::isfinite(v)) { *out += "null"; return true; }
        snprintf(number, sizeof number, "%.15g", v);
        *out += number;
        return true;
      }
      case LUA_TSTRING: {
        size_t n = 0;
        const char* s = lua_tolstring(L, index, &n);
        *out += '"';
        for (size_t i = 0; i < n; ++i) {
          unsigned char c = static_cast<unsigned char>(s[i]);
          if (c == '"' || c == '\\') *out += '\\', *out += static_cast<char>(c);
          else if (c < 0x20) snprintf(number, sizeof number, "\\u%04x", c), *out += number;
          else *out += static_cast<char>(c);
        }
        *out += '"';
        return true;
      }
      case LUA_TTABLE: break;
      default: return false;
    }
    if (size_t n = lua_objlen(L, index)) {
      *out += '[';
      for (size_t i = 1; i <= n; ++i) {
        if (i > 1) *out += ',';
        lua_rawgeti(L, index, static_cast<int>(i));
        bool ok = to_json(L, -1, depth + 1, out);
        lua_pop(L, 1);
        if (!ok) return false;
      }
      *out += ']';
      return true;
    }
    *out += '{';
    bool first = true;
    lua_pushnil(L);
    while (lua_next(L, index)) {
      if (lua_type(L, -2) == LUA_TSTRING) {
        if (!first) *out += ',';
        first = false;
        bool ok = to_json(L, -2, depth + 1, out);
        *out += ':';
        if (!ok || !to_json(L, -1, depth + 1, out)) { lua_pop(L, 2); return false; }
      }
      lua_pop(L, 1);
    }
    *out += '}';
    return true;
  }
  // wb.life_event({ event = "birth" | "death", stage = "notice" | "moment" | "cancel", ... }): one line more in
  // ~/.local/state/wb/lives.jsonl, for the stream and the statistics. v, at and, from `moment_in` seconds, moment_at
  // are added here. True when it is handed to the disk. It says what happened; it makes nothing happen.
  static int l_life_event(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    lua_newtable(L);                         // A copy: the caller's table stays as it was.
    lua_pushnil(L);
    while (lua_next(L, 1)) lua_pushvalue(L, -2), lua_insert(L, -2), lua_rawset(L, 2);
    lua_getfield(L, 2, "event");
    lua_getfield(L, 2, "stage");
    const std::string event = lua_type(L, -2) == LUA_TSTRING ? lua_tostring(L, -2) : "", stage = lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : "";
    lua_pop(L, 2);
    if ((event != "birth" && event != "death") || (stage != "notice" && stage != "moment" && stage != "cancel"))
      return luaL_error(L, "life_event: event is birth or death, stage is notice, moment or cancel");
    const double at = static_cast<double>(time(nullptr));
    lua_pushnumber(L, 1), lua_setfield(L, 2, "v");
    lua_pushnumber(L, at), lua_setfield(L, 2, "at");
    lua_getfield(L, 2, "moment_in");
    if (lua_isnumber(L, -1)) lua_pushnumber(L, at + std::floor(lua_tonumber(L, -1))), lua_setfield(L, 2, "moment_at");
    lua_pop(L, 1);
    lua_pushnil(L), lua_setfield(L, 2, "moment_in");
    std::string line, path;
    if (const char* file = getenv("WB_LIVES_FILE"); file && *file) path = file;
    else if (const char* home = getenv("HOME")) path = std::string(home) + "/.local/state/wb/lives.jsonl";
    bool ok = to_json(L, 2, 0, &line) && !path.empty();
    line += '\n';
    if (ok) Disk::get().append(path, std::move(line));   // Which says so when it cannot.
    lua_pushboolean(L, ok);
    return 1;
  }
  static int l_watched(lua_State* L) {   // wb.watched(): how many have our picture open (a camera, a recorder), or nil for none.
    const BookView* book = self(L)->context_.book;
    size_t n = book && book->watchers ? book->watchers() : 0;
    if (!n) return 0;
    lua_pushnumber(L, static_cast<double>(n));
    return 1;
  }
  static int l_played(lua_State* L) {   // wb.played(): seconds played in all, and at this level; nothing until known.
    const BookView* book = self(L)->context_.book;
    uint32_t total = 0, level = 0;
    if (!book || !book->played || !book->played(&total, &level)) return 0;
    lua_pushnumber(L, total);
    lua_pushnumber(L, level);
    return 2;
  }
  // wb.kept_list(): the names that have a kept file, lower case.
  // wb.shared_list(): the names that have a shared file (wb.keep_shared), lower case: the few
  // who publish something, so a reader need not try every character there is.
  static int l_kept_list(lua_State* L) { return list_kept(L, ".lua"); }
  static int l_shared_list(lua_State* L) { return list_kept(L, ".pub"); }
  static int list_kept(lua_State* L, const char* ending) {
    std::string dir = kept_path("x");
    dir.resize(dir.size() - 6);
    lua_newtable(L);
    int n = 0;
    for (const std::string& name : Disk::get().list(dir)) {
      if (name.size() <= 4 || name.compare(name.size() - 4, 4, ending) != 0) continue;
      lua_pushlstring(L, name.data(), name.size() - 4);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.resurrect_offer(): the guid and name of whoever offers to raise us, or nothing.
  // wb.summon_offer(): the guid of whoever summons us and the seconds left to answer, or nothing.
  // wb.accept_resurrect(), wb.decline_resurrect(), wb.accept_summon(), wb.decline_summon(): true
  // when the answer was sent. Accepting a summons moves us to the summoner, across maps too.
  static int offer(lua_State* L, int kind) {
    const BookView* book = self(L)->context_.book;
    uint64_t from = 0;
    std::string who;
    uint32_t seconds = 0;
    if (!book || !book->offer || !book->offer(kind, &from, &who, &seconds)) return 0;
    char text[17];
    snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(from));
    lua_pushstring(L, text);
    if (kind == 0) lua_pushstring(L, who.c_str()); else lua_pushnumber(L, seconds);
    return 2;
  }
  static int answer(lua_State* L, int kind, bool accept) {
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->answer_offer && book->answer_offer(kind, accept));
    return 1;
  }
  // Trading with another player, within about ten yards. wb.trade() -> nil, or { with = guid,
  // stage = "asked" (they ask us) | "asking" (we ask them) | "open", they_accepted =, we_accepted = }.
  // wb.trade_ask(guid) asks; wb.trade_agree() opens a trade we were asked for; wb.trade_put(item guid
  // or item id) puts one held stack in the next of six slots; wb.trade_accept() accepts what stands
  // (putting an item afterwards withdraws both acceptances); wb.trade_cancel(). Each returns true
  // when sent. wb.trade_last() -> how the last trade ended: "complete", "cancelled", "too far",
  // "busy", "wrong faction", or the server's status number; nil before any.
  // wb.items(): everything we hold, worn first, the same as obs.items (which stopped at 64
  // until 26 December 2026).
  // The list is new each time, the items in it are the same tables while nothing held has changed:
  // making eighty of them anew each tick was a tenth of a resident's thinking.
  static int l_items(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    if (!book || !book->all_items) return 0;
    std::vector<ObsItem> all = book->all_items();
    std::vector<uint32_t> also;   // What push_item adds from elsewhere: the enchantment, and whether the name is known.
    also.reserve(all.size() * 2);
    for (const ObsItem& it : all)
      also.push_back(book->enchant_of ? book->enchant_of(it.guid) : 0), also.push_back(Names::get().item(it.entry) != nullptr);
    const size_t bytes = all.size() * sizeof(ObsItem);
    const bool same = all.size() == brain->items_.size() && also == brain->items_also_ &&
                      (!bytes || memcmp(all.data(), brain->items_.data(), bytes) == 0);
    lua_getfield(L, LUA_REGISTRYINDEX, "wb.items");
    if (!same || !lua_istable(L, -1)) {
      lua_pop(L, 1);
      lua_createtable(L, static_cast<int>(all.size()), 0);
      int n = 0;
      for (const ObsItem& it : all) push_item(L, it, book), lua_rawseti(L, -2, ++n);
      lua_pushvalue(L, -1), lua_setfield(L, LUA_REGISTRYINDEX, "wb.items");
      brain->items_ = all, brain->items_also_ = std::move(also);
    }
    lua_createtable(L, static_cast<int>(all.size()), 0);
    for (int i = 1; i <= static_cast<int>(all.size()); ++i) lua_rawgeti(L, -2, i), lua_rawseti(L, -2, i);
    return 1;
  }
  // wb.bank_items(): what lies in the bank, and how many places are free there. The same fields as
  // wb.items(), but none of it is carried: it is in neither obs.items, wb.items() nor obs.free_slots.
  // bag 255 with slot 39-66 is one of the bank's own places, slot 67-73 one of its bags; bag 67-73 is
  // inside such a bag. Known from login on, wherever we stand. Nil outside a running character.
  // Third, how many of the seven places for a bag are bought; fourth, what the next one costs in copper:
  // nil when all are bought or the price is not known.
  static int l_bank_items(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    if (!book || !book->bank_items) return 0;
    BookView::BankRoom room;
    std::vector<ObsItem> all = book->bank_items(&room);
    lua_createtable(L, static_cast<int>(all.size()), 0);
    int n = 0;
    for (const ObsItem& it : all) push_item(L, it, book), lua_rawseti(L, -2, ++n);
    lua_pushnumber(L, room.free_slots);
    lua_pushnumber(L, room.bag_places);
    if (room.next_price) lua_pushnumber(L, room.next_price);
    else lua_pushnil(L);
    return 4;
  }
  // wb.bank(npc): open our bank at a banker (a creature with npc_flags bit 0x20000), standing beside him.
  // wb.deposit(item): one stack we hold, whole, into the bank. wb.withdraw(item): one stack of
  // wb.bank_items() into our bags. The server picks the place and joins stacks.
  // Errands, of kinds "bank", "deposit" and "withdraw" in obs.errands: done, or failed with the server's
  // code (51 the bank is full, 50 our bags are, 17 no more of it allowed, 31 or 5 a bag that is not empty).
  // Too far from the banker the server says nothing: unknown. "not_sent": no bank was opened yet on this
  // connection, or the stack is not on that side.
  static int bank_errand(lua_State* L, ActionSink::Bank what) {
    LuaBrain* brain = self(L);
    uint64_t guid = what == ActionSink::Bank::buy_place ? 0 : check_guid(L, 1);
    int slot = what == ActionSink::Bank::hang_bag ? static_cast<int>(luaL_optnumber(L, 2, -1)) : -1;
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    std::string why;
    return answered(L, brain->sink_->bank(what, guid, slot, &why), why);
  }
  static int l_bank(lua_State* L) { return bank_errand(L, ActionSink::Bank::open); }
  static int l_deposit(lua_State* L) { return bank_errand(L, ActionSink::Bank::deposit); }
  static int l_withdraw(lua_State* L) { return bank_errand(L, ActionSink::Bank::withdraw); }
  // wb.buy_bank_slot(): one more place for a bag, from the banker who last showed us our bank. Kind
  // "buy_bank_slot": done, or failed with his answer (0 no more to buy, 1 not enough money, 2 not at him).
  // wb.bank_items() counts the new place, and gives the next one's price, a moment after "done": wait for
  // that before buying again.
  // wb.bank_bag(item[, slot 67-73]): hang a bag, held or lying in the bank, into that place, or the first
  // without a bag. Kind "bank_bag": done when it hangs there, or failed with the server's code (34 the
  // place is not bought, 31 or 5 the bag is not empty, 3 not a bag). wb.deposit would lay it among the goods.
  static int l_buy_bank_slot(lua_State* L) { return bank_errand(L, ActionSink::Bank::buy_place); }
  static int l_bank_bag(lua_State* L) { return bank_errand(L, ActionSink::Bank::hang_bag); }
  static int l_trade(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint64_t with = 0;
    int stage = 0, last = 0;
    bool they = false, we = false;
    if (!book || !book->trade_state || !book->trade_state(&with, &stage, &they, &we, &last)) return 0;
    lua_newtable(L);
    char text[17];
    snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(with));
    lua_pushstring(L, text), lua_setfield(L, -2, "with");
    lua_pushstring(L, stage == 1 ? "asked" : stage == 2 ? "asking" : "open"), lua_setfield(L, -2, "stage");
    lua_pushboolean(L, they), lua_setfield(L, -2, "they_accepted");
    lua_pushboolean(L, we), lua_setfield(L, -2, "we_accepted");
    // While the window is open: what each side shows, as the server last sent it. their_gold and
    // our_gold are copper; their_spell and our_spell what each will cast on the other's not-traded
    // item (0 for none); their_items and our_items are { {entry=, count=, slot=, enchant=}, ... },
    // slot 6 the one not traded, enchant the permanent enchantment's id or 0.
    for (int side = 0; stage == 3 && book->trade_side && side < 2; ++side) {
      BookView::TradeSide t;
      if (!book->trade_side(side, &t)) break;
      lua_pushnumber(L, t.gold), lua_setfield(L, -2, side ? "their_gold" : "our_gold");
      lua_pushnumber(L, t.spell), lua_setfield(L, -2, side ? "their_spell" : "our_spell");
      lua_newtable(L);
      int n = 0;
      for (int i = 0; i < 7; ++i) {
        if (!t.entry[i]) continue;
        lua_newtable(L);
        lua_pushnumber(L, t.entry[i]), lua_setfield(L, -2, "entry");
        lua_pushnumber(L, t.count[i]), lua_setfield(L, -2, "count");
        lua_pushnumber(L, t.enchant[i]), lua_setfield(L, -2, "enchant");
        lua_pushnumber(L, i), lua_setfield(L, -2, "slot");
        lua_rawseti(L, -2, ++n);
      }
      lua_setfield(L, -2, side ? "their_items" : "our_items");
    }
    return 1;
  }
  static int l_trade_last(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint64_t with = 0;
    int stage = 0, last = 0;
    bool they = false, we = false;
    if (!book || !book->trade_state) return 0;
    book->trade_state(&with, &stage, &they, &we, &last);
    if (!last) return 0;
    const char* text = last == 8 ? "complete" : last == 3 ? "cancelled" : last == 10 ? "too far" : last == 11 ? "wrong faction"
                     : (last == 0 || last == 5) ? "busy" : nullptr;
    if (text) lua_pushstring(L, text); else lua_pushnumber(L, last);
    return 1;
  }
  static int trade_do(lua_State* L, int verb, uint64_t arg) {
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->trade_do && book->trade_do(verb, arg));
    return 1;
  }
  // wb.trade_show(item guid or id): one item of ours, worn or in a bag, into the slot that is not
  // traded, for the other side to enchant. It does not count towards the six.
  static int l_trade_show(lua_State* L) {
    return trade_do(L, 6, lua_type(L, 1) == LUA_TNUMBER ? static_cast<uint64_t>(lua_tonumber(L, 1)) : check_guid(L, 1));
  }
  // wb.cast_trade(spell [, tag]): cast on the item in the other side's not-traded slot; answers as
  // wb.cast does. The server only notes it (our_spell and their_spell of wb.trade()) and casts once
  // both have accepted, so the press itself may stay unanswered and end as "unknown".
  static int l_cast_trade(lua_State* L) {
    Action a{};
    a.kind = kCast;
    a.flags = kActionTradeTarget;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    a.tag = static_cast<uint32_t>(luaL_optnumber(L, 2, 0));
    return finish(L, a);
  }
  static int l_trade_ask(lua_State* L) { return trade_do(L, 0, check_guid(L, 1)); }
  static int l_trade_agree(lua_State* L) { return trade_do(L, 1, 0); }
  static int l_trade_put(lua_State* L) {
    return trade_do(L, 2, lua_type(L, 1) == LUA_TNUMBER ? static_cast<uint64_t>(lua_tonumber(L, 1)) : check_guid(L, 1));
  }
  // wb.trade_gold(copper): the copper on our side of the open trade (a price or a tip); setting it
  // again replaces it, and like an item it withdraws both acceptances. Ours leaves only on "complete".
  static int l_trade_gold(lua_State* L) {
    lua_Number copper = luaL_checknumber(L, 1);
    return trade_do(L, 5, copper < 0 ? 0 : static_cast<uint64_t>(copper));
  }
  static int l_trade_accept(lua_State* L) { return trade_do(L, 3, 0); }
  static int l_trade_cancel(lua_State* L) { return trade_do(L, 4, 0); }
  static int l_resurrect_offer(lua_State* L) { return offer(L, 0); }
  static int l_summon_offer(lua_State* L) { return offer(L, 1); }
  static int l_accept_resurrect(lua_State* L) { return answer(L, 0, true); }
  static int l_decline_resurrect(lua_State* L) { return answer(L, 0, false); }
  static int l_accept_summon(lua_State* L) { return answer(L, 1, true); }
  static int l_decline_summon(lua_State* L) { return answer(L, 1, false); }
  // wb.skills(): every skill we have: { {id=, name=, category=, value=, max=}, ... }. Category 11 is
  // a profession, 9 a secondary skill (cooking, first aid, fishing, riding), 6 a weapon skill.
  static int l_skills(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    if (!book || !book->self_field) return 0;
    lua_newtable(L);
    int n = 0;
    for (uint32_t slot = 0; slot < 128; ++slot) {
      uint32_t id = book->self_field(field::PLAYER_SKILL_INFO + slot * 3) & 0xffff;
      if (!id) continue;
      uint32_t values = book->self_field(field::PLAYER_SKILL_INFO + slot * 3 + 1);
      std::string name;
      uint32_t category = 0;
      if (brain->context_.spells) brain->context_.spells->skill(id, &name, &category);
      lua_createtable(L, 0, 5);
      set(L, "id", static_cast<double>(id));
      set(L, "name", name.c_str());
      set(L, "category", static_cast<double>(category));
      set(L, "value", static_cast<double>(values & 0xffff));
      set(L, "max", static_cast<double>(values >> 16));
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.recipes(): what we know how to make: { {spell=, name=, skill=, colour=, makes=, reagents={{item=,
  // count=}, ...}}, ... }. colour is "orange", "yellow", "green" or "grey" at our present skill: orange
  // always raises the skill, grey never. wb.recipe(spell) gives the same for one spell, known or not
  // (its colour then nil unless we have the skill). place = {id=, name=}: the workplace it needs near by (an anvil,
  // a forge, a cooking fire), nil for none; wb.object(entry).place is the same id. tools = { {kind=, name=} or {item=},
  // ... }: what has to be in the bags and is not used up; wb.item(entry).tool_for[kind] says which items will do.
  static bool push_recipe(lua_State* L, LuaBrain* brain, uint32_t spell) {
    const BookView* book = brain->context_.book;
    SpellData::Recipe r;
    SpellInfo info;
    if (!brain->context_.spells || !brain->context_.spells->recipe(spell, &r) || !brain->context_.spells->find(spell, &info)) return false;
    lua_createtable(L, 0, 6);
    set(L, "spell", static_cast<double>(spell));
    set(L, "name", std::string(info.name).c_str());
    set(L, "skill", static_cast<double>(r.skill));
    if (r.makes) set(L, "makes", static_cast<double>(r.makes));
    for (uint32_t slot = 0; book && book->self_field && slot < 128; ++slot) {
      if ((book->self_field(field::PLAYER_SKILL_INFO + slot * 3) & 0xffff) != r.skill) continue;
      uint32_t value = book->self_field(field::PLAYER_SKILL_INFO + slot * 3 + 1) & 0xffff;
      set(L, "colour", value >= r.grey ? "grey" : value >= (r.grey + r.yellow) / 2 ? "green" : value >= r.yellow ? "yellow" : "orange");
      break;
    }
    lua_newtable(L);
    int n = 0;
    for (int i = 0; i < 8; ++i) {
      if (!r.reagent[i]) continue;
      lua_createtable(L, 0, 2);
      set(L, "item", static_cast<double>(r.reagent[i]));
      set(L, "count", static_cast<double>(r.count[i]));
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "reagents");
    if (r.place) {
      lua_createtable(L, 0, 2);
      set(L, "id", static_cast<double>(r.place));
      set(L, "name", brain->context_.spells->place_name(r.place).c_str());
      lua_setfield(L, -2, "place");
    }
    lua_newtable(L);
    n = 0;
    for (int i = 0; i < 2; ++i) {
      if (r.tool[i]) {
        lua_createtable(L, 0, 2);
        set(L, "kind", static_cast<double>(r.tool[i]));
        set(L, "name", brain->context_.spells->tool_name(r.tool[i]).c_str());
        lua_rawseti(L, -2, ++n);
      }
      if (r.tool_item[i]) {
        lua_createtable(L, 0, 1);
        set(L, "item", static_cast<double>(r.tool_item[i]));
        lua_rawseti(L, -2, ++n);
      }
    }
    lua_setfield(L, -2, "tools");
    return true;
  }
  static int l_recipe(lua_State* L) { return push_recipe(L, self(L), static_cast<uint32_t>(luaL_checknumber(L, 1))) ? 1 : 0; }
  static int l_recipes(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    if (!book || !book->known) return 0;
    lua_newtable(L);
    int n = 0;
    for (uint32_t spell : book->known())
      if (push_recipe(L, brain, spell)) lua_rawseti(L, -2, ++n);
    return 1;
  }
  // wb.board_player(guid): into a free seat of that player's vehicle, such as the sidecar of a motorcycle they sit on.
  // The server seats us when they are in our party or raid and within 5 yd, and we are alive and out of combat; when it
  // does not, it says nothing. True: asked for. wb.vehicle() tells when we sit. Our own mount ends with it.
  static int l_board_player(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    return say_why(L, book && book->board_player ? book->board_player(check_guid(L, 1)) : "not available");
  }
  // wb.leave_vehicle(): out of the seat, to the ground beside it. We are out as well when the driver dismounts.
  static int l_leave_vehicle(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    return say_why(L, book && book->leave_vehicle ? book->leave_vehicle() : "not available");
  }
  // wb.vehicle() -> guid, seat: whose vehicle we sit on; nil when on none. No walk begins while we sit.
  static int l_vehicle(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    int seat = -1;
    const uint64_t guid = book && book->vehicle ? book->vehicle(&seat) : 0;
    if (!guid) return 0;
    char text[17];
    snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(guid));
    lua_pushstring(L, text), lua_pushinteger(L, seat);
    return 2;
  }
  static int l_riding(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint64_t guid = book && book->riding ? book->riding() : 0;
    if (!guid) return 0;
    char text[17];
    snprintf(text, sizeof(text), "%016llx", static_cast<unsigned long long>(guid));
    lua_pushstring(L, text);
    return 1;
  }
  // wb.home(): map, x, y, z, area of our home, or nothing before the server has said.
  static int l_home(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    if (!errands || !errands->home().known) return 0;
    const Errands::Home& h = errands->home();
    lua_pushnumber(L, h.map), lua_pushnumber(L, h.x), lua_pushnumber(L, h.y), lua_pushnumber(L, h.z);
    lua_pushnumber(L, h.area);
    return 5;
  }
  static int l_bg_join(lua_State* L) {  // wb.bg_join(type[, with_party])
    Action a{};
    a.kind = kBgJoin;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    a.flags = lua_toboolean(L, 2) ? 1 : 0;
    return finish(L, a);
  }
  static int l_bg_enter(lua_State* L) {
    return errand(L, kBgEnter, false, static_cast<uint32_t>(luaL_optnumber(L, 1, 0)), 0);
  }
  static int l_bg_leave(lua_State* L) {
    return errand(L, kBgLeave, false, static_cast<uint32_t>(luaL_optnumber(L, 1, 0)), 0);
  }
  // wb.world_state(id): a number the map publishes (scores, who holds what), or nil.
  static int l_world_state(lua_State* L) {
    LuaBrain* brain = self(L);
    bool known = false;
    int32_t v = brain->context_.errands
                    ? brain->context_.errands->world_state(static_cast<uint32_t>(luaL_checknumber(L, 1)), &known)
                    : 0;
    if (!known) return 0;
    lua_pushnumber(L, v);
    return 1;
  }
  // wb.match_ended(): "alliance" or "horde" once the battle is decided, else nil.
  static int l_match_ended(lua_State* L) {
    const Errands* errands = self(L)->context_.errands;
    if (!errands || !errands->scores().known || !errands->scores().ended) return 0;
    lua_pushstring(L, errands->scores().winner ? "alliance" : "horde");
    return 1;
  }
  // wb.scores(): the last scoreboard the server sent (asked for every few seconds in a battle), or nil.
  static int l_scores(lua_State* L) {
    LuaBrain* brain = self(L);
    if (!brain->context_.errands) return 0;
    const BgScores& b = brain->context_.errands->scores();
    if (!b.known) return 0;
    lua_createtable(L, 0, 3);
    set(L, "ended", b.ended);
    if (b.ended) set(L, "alliance_won", b.winner != 0);
    lua_createtable(L, static_cast<int>(b.players.size()), 0);
    int n = 0;
    for (const BgScore& p : b.players) {
      lua_createtable(L, 0, 7);
      set_guid(L, "guid", p.guid);
      set(L, "killing_blows", static_cast<double>(p.killing_blows));
      set(L, "honorable_kills", static_cast<double>(p.honorable_kills));
      set(L, "deaths", static_cast<double>(p.deaths));
      set(L, "damage", static_cast<double>(p.damage));
      set(L, "healing", static_cast<double>(p.healing));
      lua_createtable(L, static_cast<int>(p.objectives.size()), 0);
      for (size_t i = 0; i < p.objectives.size(); ++i) {
        lua_pushnumber(L, p.objectives[i]);
        lua_rawseti(L, -2, static_cast<int>(i + 1));
      }
      lua_setfield(L, -2, "objectives");
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "players");
    return 1;
  }
  static int l_trainer(lua_State* L) { return errand(L, kTrainerList, true, 0, 0); }
  static int l_learn(lua_State* L) {
    return errand(L, kLearn, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  // wb.talents(): every talent of this class with the rank held, or nil without game data.
  static int l_talents(lua_State* L) {
    LuaBrain* brain = self(L);
    const TalentView* view = brain->context_.talents;
    if (!view || !view->all) return 0;
    std::vector<TalentInfo> all = view->all();
    if (all.empty()) return 0;
    lua_createtable(L, static_cast<int>(all.size()), 0);
    int n = 0;
    for (const TalentInfo& t : all) {
      lua_createtable(L, 0, 9);
      set(L, "id", static_cast<double>(t.id));
      set(L, "tab", static_cast<double>(t.tab));
      set(L, "row", static_cast<double>(t.row));
      set(L, "col", static_cast<double>(t.col));
      set(L, "rank", static_cast<double>(view->rank(t)));
      set(L, "max_rank", static_cast<double>(t.max_rank));
      set(L, "requires", static_cast<double>(t.needs));
      set(L, "requires_ranks", static_cast<double>(t.requires_ranks));
      set(L, "spell", static_cast<double>(t.rank_spell[0]));
      if (uint8_t have = view->rank(t)) set(L, "current", static_cast<double>(t.rank_spell[have - 1]));
      SpellInfo info;
      if (brain->context_.spells && brain->context_.spells->find(t.rank_spell[0], &info)) {
        lua_pushlstring(L, info.name.data(), info.name.size());
        lua_setfield(L, -2, "name");
      }
      lua_pushlstring(L, t.tab_name.data(), t.tab_name.size());
      lua_setfield(L, -2, "tab_name");
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.talent_points(): points not yet spent.
  // wb.spellbook() -> every spell known: { id, name, rank, level, passive }.
  // Not cheap (hundreds of rows): call it when the count changes, not every tick.
  static int l_spellbook(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    if (!book || !book->known || !brain->context_.spells) return 0;
    std::vector<uint32_t> known = book->known();
    lua_createtable(L, static_cast<int>(known.size()), 0);
    int n = 0;
    for (uint32_t id : known) {
      SpellInfo info;
      if (!brain->context_.spells->find(id, &info)) continue;
      lua_createtable(L, 0, 5);
      set(L, "id", static_cast<double>(id));
      lua_pushlstring(L, info.name.data(), info.name.size()), lua_setfield(L, -2, "name");
      lua_pushlstring(L, info.rank.data(), info.rank.size()), lua_setfield(L, -2, "rank");
      set(L, "level", static_cast<double>(info.level));
      set(L, "passive", info.passive);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // Changes whenever the spellbook does (a new rank in place of an old one too); 0 when none is
  // known. For "is it still the book I read?"; how many there are is #wb.spellbook(). Cheap.
  static int l_spell_count(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_pushnumber(L, book && book->known_mark ? book->known_mark() : 0);
    return 1;
  }
  // The spell that would raise us by ourselves (a soulstone laid on us, a shaman's ankh), nil when
  // there is none. The server fills it in as we die; wb.raise_self() uses it, and only before wb.release().
  static int l_self_raise(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint32_t spell = book && book->self_raise ? book->self_raise() : 0;
    if (spell) lua_pushnumber(L, spell);
    else lua_pushnil(L);
    return 1;
  }
  static int l_cooldown(lua_State* L) {   // wb.cooldown(spell) -> seconds the server says are left; 0 if none known.
    const BookView* book = self(L)->context_.book;
    auto id = static_cast<uint32_t>(luaL_checknumber(L, 1));
    lua_pushnumber(L, book && book->cooldown_ms ? static_cast<double>(book->cooldown_ms(id)) / 1000.0 : 0);
    return 1;
  }
  // wb.auras(guid) -> every aura the world model holds for that unit:
  // { spell, remaining (-1 untimed), stacks, harmful, mine }.
  static int l_auras(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    if (!book || !book->auras) return 0;
    std::vector<Aura> auras = book->auras(check_guid(L, 1));
    uint64_t now = Loop::clock_ms();
    lua_createtable(L, static_cast<int>(auras.size()), 0);
    int n = 0;
    for (const Aura& a : auras) {
      lua_createtable(L, 0, 5);
      set(L, "spell", static_cast<double>(a.spell));
      set(L, "remaining", a.expires_ms ? (a.expires_ms > now ? static_cast<double>(a.expires_ms - now) / 1000.0 : 0.0) : -1.0);
      set(L, "stacks", static_cast<double>(a.stacks));
      set(L, "harmful", a.harmful());
      set(L, "mine", a.caster == brain->context_.guid);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.casts(guid [, seconds]) -> the casts that unit began or let go in the last seconds (default 10), oldest
  // first: { spell, name, went = true when it went off (false: it began), cast_time, ago }. An instant cast
  // shows only as went; one with a cast time shows as began and then, if it was not stopped, as went.
  static int l_casts(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    if (!book || !book->casts) return 0;
    double seconds = luaL_optnumber(L, 2, 10.0);
    uint64_t now = Loop::clock_ms(), back = static_cast<uint64_t>(std::max(0.0, seconds) * 1000.0);
    std::vector<SeenCast> casts = book->casts(check_guid(L, 1), now > back ? now - back : 0);
    lua_createtable(L, static_cast<int>(casts.size()), 0);
    int n = 0;
    for (const SeenCast& c : casts) {
      lua_createtable(L, 0, 5);
      set(L, "spell", static_cast<double>(c.spell));
      SpellInfo info;
      if (brain->context_.spells && brain->context_.spells->find(c.spell, &info)) set(L, "name", std::string(info.name).c_str());
      set(L, "went", c.launched);
      set(L, "cast_time", static_cast<double>(c.cast_time_ms) / 1000.0);
      set(L, "ago", static_cast<double>(now - c.at_ms) / 1000.0);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  static int l_combo_points(lua_State* L) {   // wb.combo_points(guid) -> points held on that unit.
    const BookView* book = self(L)->context_.book;
    lua_pushnumber(L, book && book->combo ? book->combo(check_guid(L, 1)) : 0);
    return 1;
  }
  // wb.advice(): what an inference service would press, { spell, target (nil: nobody), age_ticks,
  // confidence }, or nil. Nobody advises unless told to: `wb ctl <name> brain input advice <socket>`.
  static int l_advice(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    Advice a;
    uint64_t age = 0;
    if (!book || !book->advice || !book->advice(&a, &age)) return 0;
    lua_createtable(L, 0, 4);
    set(L, "spell", static_cast<double>(a.spell));
    if (a.target) set_guid(L, "target", a.target);
    set(L, "age_ticks", static_cast<double>(age));
    set(L, "confidence", static_cast<double>(a.confidence));
    return 1;
  }
  // wb.advice_waits(): the age in ticks of the service's newest answer when that answer is "wait now", else nil.
  // Only a service that leads says so (serve.py --lead); from one that advises, and with none, always nil.
  static int l_advice_waits(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint64_t age = 0;
    if (!book || !book->advice_waits || !book->advice_waits(&age)) return 0;
    lua_pushnumber(L, static_cast<double>(age));
    return 1;
  }
  // wb.advised(what): counts "pressed", "refused", "fell_back", "rotation", "rotation_refused", "masked" or "waited"
  // for `wb ctl <name> brain`. False when nobody advises.
  static int l_advised(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->advised && book->advised(luaL_checkstring(L, 1)));
    return 1;
  }
  static int l_channeling(lua_State* L) {   // wb.channeling([guid]) -> the spell being channelled and
    // the seconds it has left (-1: no end known — an endless channel, or one that began
    // before we were listening); nil when the unit channels nothing. Code taking only
    // the first value goes on working.
    const BookView* book = self(L)->context_.book;
    uint64_t guid = lua_isnoneornil(L, 1) ? 0 : check_guid(L, 1);
    double left = -1;
    uint32_t spell = book && book->channel ? book->channel(guid, &left) : 0;
    if (!spell) {
      lua_pushnil(L);
      return 1;
    }
    lua_pushnumber(L, spell);
    lua_pushnumber(L, left);
    return 2;
  }
  static int l_aura_state(lua_State* L) {   // wb.aura_state([guid]) -> the aura states the
    // server reports for a unit: a mask where state n is bit n-1 (1 the defense state a
    // parry or block lights for Riposte and Revenge, 7 the hunter's parry state); 0 when
    // it reports none, nil when the unit is not known.
    const BookView* book = self(L)->context_.book;
    if (!book || !book->aura_state) {
      lua_pushnil(L);
      return 1;
    }
    uint64_t guid = lua_isnoneornil(L, 1) ? 0 : check_guid(L, 1);
    uint32_t states = 0;
    if (!book->aura_state(guid, &states)) {
      lua_pushnil(L);
      return 1;
    }
    lua_pushnumber(L, states);
    return 1;
  }
  static int l_lit_up(lua_State* L) {   // wb.lit_up(spell) -> is the state this spell asks
    // for lit now? true when that state is among the ones the server reports for us and no
    // state it forbids is; false when the spell names no state, or the state is not there;
    // nil when the spell is unknown or the states cannot be read.
    LuaBrain* brain = self(L);
    SpellInfo info;
    auto id = static_cast<uint32_t>(luaL_checknumber(L, 1));
    if (!brain->context_.spells || !brain->context_.spells->find(id, &info)) {
      lua_pushnil(L);
      return 1;
    }
    uint32_t states = 0;
    const BookView* book = brain->context_.book;
    if (!book || !book->aura_state || !book->aura_state(0, &states)) {
      lua_pushnil(L);
      return 1;
    }
    lua_pushboolean(L, aura_state_lit(states, info.caster_aura_state, info.caster_aura_state_not));
    return 1;
  }
  static int l_totems(lua_State* L) {   // wb.totems() -> the totems that stand: { slot, spell,
    // left (the seconds it has; -1 when the server named no end), placed, x, y, z }. A totem is
    // placed once the server has shown us its object, and x, y, z are where it stands then. A
    // totem destroyed or replaced leaves the list. An empty table when none stands.
    const BookView* book = self(L)->context_.book;
    lua_newtable(L);
    if (!book || !book->totems) return 1;
    int n = 0;
    for (const StandingTotem& t : book->totems()) {
      lua_createtable(L, 0, 6);
      set(L, "slot", static_cast<double>(t.slot));
      set(L, "spell", static_cast<double>(t.spell));
      set(L, "left", t.left_s);
      set(L, "placed", t.placed);
      if (t.placed) {
        set(L, "x", static_cast<double>(t.x));
        set(L, "y", static_cast<double>(t.y));
        set(L, "z", static_cast<double>(t.z));
      }
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  static int l_group(lua_State* L) {   // wb.group() -> { {guid=, name=}, ... } every other member.
    const BookView* book = self(L)->context_.book;
    lua_newtable(L);
    if (!book || !book->group) return 1;
    int i = 0;
    for (const auto& [guid, name] : book->group()) {
      lua_createtable(L, 0, 2);
      set_guid(L, "guid", guid);
      lua_pushlstring(L, name.data(), name.size());
      lua_setfield(L, -2, "name");
      lua_rawseti(L, -2, ++i);
    }
    return 1;
  }
  // wb.roster() -> { in_group=, raid=, subgroup=, loot_method=, leader=, master_looter=, members={...} }.
  // Every other member, however large the group: name, guid, subgroup (1-8), online, in_view, known
  // (false until the server has reported on a member out of sight), class (0 out of sight), level,
  // health, max_health, power, max_power, power_type, dead, zone, x, y (z and distance in view only).
  static int l_roster(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_newtable(L);
    if (!book || !book->roster) return 1;
    BookView::Roster r = book->roster();
    auto flag = [L](const char* k, bool v) { lua_pushboolean(L, v); lua_setfield(L, -2, k); };
    auto num = [L](const char* k, double v) { lua_pushnumber(L, v); lua_setfield(L, -2, k); };
    flag("in_group", r.in_group);
    flag("raid", r.raid);
    num("subgroup", r.subgroup + 1);
    num("loot_method", r.loot_method);
    set_guid(L, "leader", r.leader);
    set_guid(L, "master_looter", r.master_looter);
    lua_createtable(L, static_cast<int>(r.members.size()), 0);
    int i = 0;
    for (const BookView::Member& m : r.members) {
      lua_createtable(L, 0, 20);
      set_guid(L, "guid", m.guid);
      lua_pushlstring(L, m.name.data(), m.name.size());
      lua_setfield(L, -2, "name");
      flag("online", m.online);
      flag("in_view", m.in_view);
      flag("known", m.known);
      flag("dead", m.dead);
      flag("assistant", m.flags & 1);
      flag("main_tank", m.flags & 2);
      flag("main_assist", m.flags & 4);
      num("subgroup", m.subgroup + 1);
      num("class", m.unit_class);
      num("level", m.level);
      num("health", m.health);
      num("max_health", m.max_health);
      num("power", m.power);
      num("max_power", m.max_power);
      num("power_type", m.power_type);
      num("zone", m.zone);
      if (m.has_position) {
        num("x", m.x);
        num("y", m.y);
      }
      if (m.in_view) {
        num("z", m.z);
        num("distance", m.distance);
      }
      lua_rawseti(L, -2, ++i);
    }
    lua_setfield(L, -2, "members");
    return 1;
  }
  // wb.foes([yards=60]) -> every unit in sight that is hostile and attackable, or is targeting us or one
  // of our group, nearest first, with no slot limit: { guid, target, entry, level, health, max_health,
  // casting_spell, cast_remaining, x, y, z, distance, is_player, dead, in_combat, on_group, hostile }.
  // wb.threat(guid) -> { holder = guid or nil, age = seconds, { guid=, threat= }, ... } most first, or nil when the server
  // has sent no list for it. The unit of threat is the server's own; compare, do not count.
  static int l_threat(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    BookView::Threat t;
    if (!book || !book->threat || !book->threat(check_guid(L, 1), &t)) return 0;
    lua_newtable(L);
    if (t.holder) set_guid(L, "holder", t.holder);
    lua_pushnumber(L, t.age_s);
    lua_setfield(L, -2, "age");
    int i = 0;
    for (const auto& [who, how] : t.list) {
      lua_createtable(L, 0, 2);
      set_guid(L, "guid", who);
      lua_pushnumber(L, how);
      lua_setfield(L, -2, "threat");
      lua_rawseti(L, -2, ++i);
    }
    return 1;
  }
  static int l_objects(lua_State* L) {   // wb.objects(range): game objects as far as the server shows them.
    const BookView* book = self(L)->context_.book;
    float range = static_cast<float>(luaL_optnumber(L, 1, 200));
    lua_newtable(L);
    if (!book || !book->objects) return 1;
    int i = 0;
    for (const ObsObject& g : book->objects(range)) {
      lua_createtable(L, 0, 10);
      set_guid(L, "guid", g.guid);
      set(L, "entry", static_cast<double>(g.entry));
      set(L, "x", static_cast<double>(g.x)), set(L, "y", static_cast<double>(g.y)), set(L, "z", static_cast<double>(g.z));
      set(L, "distance", static_cast<double>(g.distance));
      set(L, "type", static_cast<double>(g.type));
      set(L, "ready", g.ready != 0);
      set(L, "marked", g.marked != 0);
      set(L, "flags", static_cast<double>(g.flags));
      if (const ObjectName* info = Names::get().object(g.entry)) set(L, "name", info->name.c_str());
      lua_rawseti(L, -2, ++i);
    }
    return 1;
  }
  static int l_foes(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    float range = static_cast<float>(luaL_optnumber(L, 1, 60));
    lua_newtable(L);
    if (!book || !book->foes) return 1;
    auto flag = [L](const char* k, bool v) { lua_pushboolean(L, v); lua_setfield(L, -2, k); };
    auto num = [L](const char* k, double v) { lua_pushnumber(L, v); lua_setfield(L, -2, k); };
    int i = 0;
    for (const BookView::Foe& f : book->foes(range)) {
      lua_createtable(L, 0, 17);
      set_guid(L, "guid", f.guid);
      set_guid(L, "target", f.target);
      num("entry", f.entry);
      num("level", f.level);
      num("health", f.health);
      num("max_health", f.max_health);
      num("casting_spell", f.casting_spell);
      num("cast_remaining", f.cast_remaining_s);
      num("x", f.x);
      num("y", f.y);
      num("z", f.z);
      num("distance", f.distance);
      flag("is_player", f.is_player);
      flag("dead", f.dead);
      flag("in_combat", f.in_combat);
      flag("on_group", f.on_group);
      flag("hostile", f.hostile);
      lua_rawseti(L, -2, ++i);
    }
    return 1;
  }
  // The leader's group management. Each returns true when the request went out; the result shows in wb.roster().
  static int l_raid_convert(lua_State* L) {   // wb.raid_convert(): the party becomes a raid.
    LuaBrain* brain = self(L);
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    lua_pushboolean(L, brain->sink_->group_op(1, {}, 0, 0));
    return 1;
  }
  static int l_set_subgroup(lua_State* L) {   // wb.set_subgroup(name, 1-8)
    LuaBrain* brain = self(L);
    size_t n = 0;
    const char* name = luaL_checklstring(L, 1, &n);
    int group = static_cast<int>(luaL_checknumber(L, 2));
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    lua_pushboolean(L, group >= 1 && group <= 8 && brain->sink_->group_op(2, {name, n}, static_cast<uint32_t>(group - 1), 0));
    return 1;
  }
  // wb.set_loot(method [, master looter's name [, threshold]]): 0 free for all, 1 round robin, 2 master,
  // 3 group, 4 need before greed; threshold is the item quality that is rolled for (default 2, uncommon).
  static int l_set_loot(lua_State* L) {
    LuaBrain* brain = self(L);
    int method = static_cast<int>(luaL_checknumber(L, 1));
    size_t n = 0;
    const char* name = luaL_optlstring(L, 2, "", &n);
    int threshold = static_cast<int>(luaL_optnumber(L, 3, 2));
    if (!brain->sink_) return luaL_error(L, "actions are only possible inside a policy callback");
    lua_pushboolean(L, method >= 0 && method <= 4 && threshold >= 0 && threshold <= 6 &&
                           brain->sink_->group_op(3, {name, n}, static_cast<uint32_t>(method), static_cast<uint32_t>(threshold)));
    return 1;
  }
  static int l_cancel_aura(lua_State* L) {   // wb.cancel_aura(spell id)
    return errand(L, kCancelAura, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  // wb.uses() -> { [spell id] = times it has gone off since this process started }.
  static int l_uses(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_newtable(L);
    if (book && book->uses)
      for (const auto& [spell, count] : book->uses()) {
        lua_pushnumber(L, count);
        lua_rawseti(L, -2, static_cast<int>(spell));
      }
    return 1;
  }
  // wb.button(slot) -> id, kind ("spell", "item", "other") of what sits in action-bar slot 1-144, or nil.
  // wb.xp() -> experience now, experience the next level takes.
  static int l_xp(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    auto v = book && book->xp ? book->xp() : std::make_pair(0u, 0u);
    lua_pushnumber(L, v.first);
    lua_pushnumber(L, v.second);
    return 2;
  }
  // wb.avoid({{x, y, radius}, ...}): every route planned from now on (move_to, approach, wb.path) costs
  // eight times as much inside these circles, so it goes round them where a way round exists. At most 32;
  // an empty list or no argument clears them. They last until changed; set them again after a restart.
  static int l_avoid(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    std::vector<std::array<float, 3>> circles;
    if (lua_istable(L, 1)) {
      for (int i = 1; i <= 32; ++i) {
        lua_rawgeti(L, 1, i);
        if (!lua_istable(L, -1)) { lua_pop(L, 1); break; }
        std::array<float, 3> c{};
        for (int k = 0; k < 3; ++k) {
          lua_rawgeti(L, -1, k + 1);
          c[k] = static_cast<float>(lua_tonumber(L, -1));
          lua_pop(L, 1);
        }
        lua_pop(L, 1);
        circles.push_back(c);
      }
    }
    if (book && book->avoid) book->avoid(circles);
    lua_pushnumber(L, static_cast<double>(circles.size()));
    return 1;
  }
  // wb.path(x, y, z) -> {points = {{x, y, z}, ...}, length = yards, partial = bool}, or nil and why.
  // "planning" means ask again next tick with the same goal: routes are planned off the game loop.
  // The route starts where the character stands and honours wb.avoid. It moves nobody.
  static int l_path(lua_State* L) { return path_answer(L, nullptr, 1); }
  // wb.path_from(fx, fy, fz, x, y, z): the same, starting at a point of your choice on this map.
  static int l_path_from(lua_State* L) {
    Vec3 from{static_cast<float>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)),
              static_cast<float>(luaL_checknumber(L, 3))};
    return path_answer(L, &from, 4);
  }
  static int path_answer(lua_State* L, const Vec3* from, int at) {
    const BookView* book = self(L)->context_.book;
    Vec3 goal{static_cast<float>(luaL_checknumber(L, at)), static_cast<float>(luaL_checknumber(L, at + 1)),
              static_cast<float>(luaL_checknumber(L, at + 2))};
    std::vector<Vec3> points;
    float length = 0;
    bool partial = false;
    std::string why = "no navigation data";
    if (!book || !book->path || !book->path(from, goal, &points, &length, &partial, &why)) {
      lua_pushnil(L);
      lua_pushstring(L, why.c_str());
      return 2;
    }
    lua_newtable(L);
    lua_newtable(L);
    for (size_t i = 0; i < points.size(); ++i) {
      lua_newtable(L);
      lua_pushnumber(L, points[i].x); lua_rawseti(L, -2, 1);
      lua_pushnumber(L, points[i].y); lua_rawseti(L, -2, 2);
      lua_pushnumber(L, points[i].z); lua_rawseti(L, -2, 3);
      lua_rawseti(L, -2, static_cast<int>(i + 1));
    }
    lua_setfield(L, -2, "points");
    lua_pushnumber(L, length); lua_setfield(L, -2, "length");
    lua_pushboolean(L, partial); lua_setfield(L, -2, "partial");
    return 1;
  }
  static int l_button(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    auto slot = static_cast<uint32_t>(luaL_checknumber(L, 1)) - 1;
    uint32_t b = book && book->button ? book->button(slot) : 0;
    if (!b) return 0;
    lua_pushnumber(L, b & 0xffffff);
    lua_pushstring(L, (b >> 24) == 0 ? "spell" : (b >> 24) == 0x80 ? "item" : "other");
    return 2;
  }
  // wb.set_button(slot, id[, "item"]): put a spell (or item) in action-bar slot 1-144; id 0 clears it.
  // The server keeps the bars, so a game client logging into this character sees them.
  static int l_set_button(lua_State* L) {
    Action a{};
    a.kind = kSetButton;
    a.param = static_cast<float>(luaL_checknumber(L, 1) - 1);
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 2));
    const char* kind = luaL_optstring(L, 3, "spell");
    a.flags = kind[0] == 'i' ? 0x80 : 0;
    return finish(L, a);
  }
  // wb.sit() / wb.stand(): sit down on the ground, or get up. For a wait that should look like one.
  // The server stands us up again as soon as we move or are hit; nothing is said back.
  static int l_sit(lua_State* L) {
    Action a{};
    a.kind = kStandState;
    a.spell = 1;
    return finish(L, a);
  }
  // wb.walk(true | false): walking pace or running, now and for every later move, until changed.
  // Another map, another policy or the server moving us sets it back to running. wb.walking() tells.
  static int l_walk(lua_State* L) {
    Action a{};
    a.kind = kWalkMode;
    a.spell = lua_toboolean(L, 1) ? 1 : 0;
    return finish(L, a);
  }
  static int l_walking(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->walking && book->walking());
    return 1;
  }
  static int l_stand(lua_State* L) {
    Action a{};
    a.kind = kStandState;
    a.spell = 0;
    return finish(L, a);
  }
  // wb.destroy(item guid[, count]): throws the item away for good (the whole stack without a count).
  // The item leaving obs.items is the proof; the server says nothing on success.
  // wb.split(item_guid, count): move `count` of a stack into an empty bag slot as a stack of its
  // own, so part of it can be traded, mailed or sold. The new stack shows in wb.items() next tick.
  static int l_split(lua_State* L) {
    Action a{};
    a.kind = kSplitItem;
    a.guid = check_guid(L, 1);
    a.param = static_cast<float>(luaL_checknumber(L, 2));
    return finish(L, a);
  }
  // wb.emote(name or id [, guid]): a text emote the way /cheer or /dance does it, seen and heard by those
  // nearby; at the unit when one is given. Names are the client's tokens in lower case ("cheer", "dance",
  // "wave", "laugh", "fart", "joke", "congratulate"). An unknown name is refused, not guessed.
  static int l_emote(lua_State* L) {
    Action a{};
    a.kind = kEmote;
    if (lua_type(L, 1) == LUA_TNUMBER) a.spell = static_cast<uint32_t>(lua_tonumber(L, 1));
    else a.spell = text_emote_id(luaL_checkstring(L, 1));
    if (a.spell == 0) { lua_pushboolean(L, 0); lua_pushstring(L, "no such emote"); return 2; }
    if (!lua_isnoneornil(L, 2)) a.guid = check_guid(L, 2);
    return finish(L, a);
  }
  // wb.reset_instances(): the portrait menu's reset, sent. The server answers per instance in the log
  // ("instance reset" / "instance reset failed"); nothing is reset while anyone of the party is inside.
  static int l_reset_instances(lua_State* L) {
    Action a{};
    a.kind = kResetInstances;
    return finish(L, a);
  }
  static int l_destroy(lua_State* L) {
    Action a{};
    a.kind = kDestroyItem;
    a.guid = check_guid(L, 1);
    a.param = static_cast<float>(luaL_optnumber(L, 2, 0));
    return finish(L, a);
  }
  // wb.pet() -> guid of our pet or demon, or nil.  wb.companion() -> guid of our vanity pet, or nil.
  static int push_pet(lua_State* L, int which) {
    const BookView* book = self(L)->context_.book;
    uint64_t guid = book && book->pet ? book->pet(which) : 0;
    if (!guid) return 0;
    lua_createtable(L, 0, 1);
    set_guid(L, "guid", guid);
    lua_getfield(L, -1, "guid");
    lua_remove(L, -2);
    if (which == 0 && book->pet_mood) {
      // wb.pet() -> guid, mood: a hunter pet's happiness, 1 unhappy, 2 content, 3 happy; nil for a demon.
      int mood = book->pet_mood();
      if (mood) { lua_pushinteger(L, mood); return 2; }
    }
    return 1;
  }
  static int l_pet(lua_State* L) { return push_pet(L, 0); }
  static int l_companion(lua_State* L) { return push_pet(L, 1); }
  // wb.pet_attack(guid) | wb.pet_follow() | wb.pet_stay() | wb.pet_mode("passive" | "defensive" | "aggressive")
  static int pet_command(lua_State* L, uint32_t id, uint64_t guid) {
    Action a{};
    a.kind = kPetCommand;
    a.spell = id;
    a.guid = guid;
    return finish(L, a);
  }
  // wb.pet_cast(spell, [guid]): the pet casts one of its own spells.  wb.pet_autocast(spell, on).
  // wb.pet_spells() -> { {id=, name=, autocast=true|false|nil (nil: it is passive)}, ... }
  static int l_pet_cast(lua_State* L) {
    uint32_t spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    if (spell < 100) return luaL_error(L, "pet_cast: not a spell id");
    return pet_command(L, spell, lua_isnoneornil(L, 2) ? 0 : check_guid(L, 2));
  }
  static int l_pet_autocast(lua_State* L) {
    Action a{};
    a.kind = kPetCommand;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    if (a.spell < 100) return luaL_error(L, "pet_autocast: not a spell id");
    a.param = lua_toboolean(L, 2) ? 1.0f : -1.0f;
    return finish(L, a);
  }
  static int l_pet_spells(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    lua_newtable(L);
    if (!book || !book->pet_spells) return 1;
    int k = 0;
    for (const auto& [id, state] : book->pet_spells()) {
      lua_createtable(L, 0, 3);
      set(L, "id", static_cast<double>(id));
      SpellInfo info;
      if (brain->context_.spells && brain->context_.spells->find(id, &info)) lua_pushlstring(L, info.name.data(), info.name.size()), lua_setfield(L, -2, "name");
      if (state != 0x01) lua_pushboolean(L, state == 0xc1), lua_setfield(L, -2, "autocast");
      lua_rawseti(L, -2, ++k);
    }
    return 1;
  }
  // wb.player_name(guid) -> that player's name, or nil until the server has told us (it is asked on
  // the first call; try again a tick or two later).
  static int l_player_name(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    std::string name = book && book->player_name ? book->player_name(check_guid(L, 1)) : std::string();
    if (name.empty()) return 0;
    lua_pushlstring(L, name.data(), name.size());
    return 1;
  }
  // wb.online(name [, max_age_s]) -> true or false: a player of that name, of our own faction, is logged in or not;
  // nil while it is not known. The server's who list is asked when the answer is older than max_age_s (30 if not
  // given; the server answers one question in five seconds), so the first call says nil: ask again later.
  static int l_online(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    size_t len = 0;
    const char* name = luaL_checklstring(L, 1, &len);
    int known = book && book->online ? book->online(std::string(name, len), static_cast<float>(luaL_optnumber(L, 2, 30))) : -1;
    if (known < 0) return 0;
    lua_pushboolean(L, known);
    return 1;
  }
  static int l_pet_attack(lua_State* L) { return pet_command(L, 2, check_guid(L, 1)); }
  static int l_pet_follow(lua_State* L) { return pet_command(L, 1, 0); }
  static int l_pet_stay(lua_State* L) { return pet_command(L, 0, 0); }
  static int l_pet_mode(lua_State* L) {
    const char* mode = luaL_checkstring(L, 1);
    return pet_command(L, mode[0] == 'a' ? 18 : mode[0] == 'd' ? 17 : 16, 0);
  }
  static int l_quest_drop(lua_State* L) {   // wb.quest_drop(quest id): abandon a quest in our log.
    return errand(L, kDropQuest, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  static int l_flying(lua_State* L) {   // wb.flying() -> on a flight path now (the server's own flag on us).
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->flying && book->flying());
    return 1;
  }
  static int l_mounted(lua_State* L) {   // wb.mounted() -> riding a mount now.
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->mounted && book->mounted());
    return 1;
  }
  // wb.outdoors([x, y, z]) -> true when the server would call that spot on our map outdoors
  // (no point given: where we stand), false when indoors, nil when the realm's vmaps are not at
  // hand. It is the server's own rule over its own files, so it says before the press whether a
  // mount or a travel form would be refused with "can only use outside" (reason 93).
  // wb.swimming() -> true while we are in water too deep to stand in. The server takes a
  // swimmer off its mount and refuses a mount asked for there.
  // wb.puppet() -> guid, x, y, z, moving: the creature the server has put under our control (Possess, an orb of
  // domination), or nil. While it lasts our own body is held; wb.puppet_move(x, y, z) walks the creature,
  // wb.puppet_stop() halts it, and wb.pet_cast(spell[, guid]) presses a button on its bar.
  static int l_puppet(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    Vec3 at{};
    bool moving = false;
    uint64_t guid = book && book->puppet ? book->puppet(&at, &moving) : 0;
    if (!guid) return 0;
    char text[24];
    snprintf(text, sizeof text, "%llx", static_cast<unsigned long long>(guid));
    lua_pushstring(L, text);
    lua_pushnumber(L, at.x), lua_pushnumber(L, at.y), lua_pushnumber(L, at.z);
    lua_pushboolean(L, moving);
    return 5;
  }
  static int l_puppet_move(lua_State* L) {
    Action a{};
    a.kind = kPuppetMove;
    a.x = static_cast<float>(luaL_checknumber(L, 1));
    a.y = static_cast<float>(luaL_checknumber(L, 2));
    a.z = static_cast<float>(luaL_checknumber(L, 3));
    return finish(L, a);
  }
  static int l_puppet_stop(lua_State* L) {
    Action a{};
    a.kind = kPuppetStop;
    return finish(L, a);
  }
  static int l_swimming(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    lua_pushboolean(L, book && book->swimming && book->swimming());
    return 1;
  }
  // wb.breath() / wb.fatigue(): seconds left and the full length while the server runs that timer; nil otherwise.
  static int mirror(lua_State* L, int type) {
    const BookView* book = self(L)->context_.book;
    float left = 0, full = 0;
    if (!book || !book->mirror || !book->mirror(type, &left, &full)) { lua_pushnil(L); return 1; }
    lua_pushnumber(L, left); lua_pushnumber(L, full);
    return 2;
  }
  static int l_breath(lua_State* L) { return mirror(L, 1); }
  // wb.water(x, y, z) -> depth, surface z, bed z where the point has liquid over it (terrain or building); nil otherwise.
  static int l_water(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    Vec3 at{static_cast<float>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)),
            static_cast<float>(luaL_checknumber(L, 3))};
    float level = 0, floor = 0;
    if (!book || !book->water || !book->water(at, &level, &floor)) { lua_pushnil(L); return 1; }
    lua_pushnumber(L, level - floor), lua_pushnumber(L, level), lua_pushnumber(L, floor);
    return 3;
  }
  // wb.swim_to(x, y, z): straight through the water to a point in it; wb.stop() ends it.
  static int l_swim_to(lua_State* L) {
    Action a{};
    a.kind = kSwimTo;
    a.x = static_cast<float>(luaL_checknumber(L, 1));
    a.y = static_cast<float>(luaL_checknumber(L, 2));
    a.z = static_cast<float>(luaL_checknumber(L, 3));
    return finish(L, a);
  }
  static int l_fatigue(lua_State* L) { return mirror(L, 0); }
  static int l_outdoors(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    if (!book || !book->outdoors) return 0;
    Vec3 at;
    bool given = lua_gettop(L) >= 3;
    if (given) at = Vec3{static_cast<float>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)), static_cast<float>(luaL_checknumber(L, 3))};
    int answer = book->outdoors(given ? &at : nullptr);
    if (answer < 0) return 0;
    lua_pushboolean(L, answer);
    return 1;
  }
  // wb.walkable(x, y, z [, radius]) -> x, y, z of the nearest point of the walkable mesh on our map
  // within radius yards (default 8, at most 40) sideways and up or down, or nil when there is none.
  // For a kept spot that a route refuses as "not on walkable ground": a guard on a wall or in a
  // building. Only ground the client has already mapped is searched (routes map what they cross),
  // so nil far from anywhere we have walked is not proof that nothing is there.
  static int l_walkable(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    if (!book || !book->walkable) return 0;
    Vec3 at{static_cast<float>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)),
            static_cast<float>(luaL_checknumber(L, 3))};
    float radius = static_cast<float>(luaL_optnumber(L, 4, 8.0));
    if (radius < 1) radius = 1;
    if (radius > 40) radius = 40;
    if (!book->walkable(&at, radius)) return 0;
    lua_pushnumber(L, at.x), lua_pushnumber(L, at.y), lua_pushnumber(L, at.z);
    return 3;
  }
  // wb.sight(guid) or wb.sight(x, y, z) -> true when the server would find the line from us to
  // that unit, or to that spot, clear; false when a building is in the way, so that a spell would
  // be refused with "target not in line of sight" (reason 47); nil when the realm's vmaps are not
  // at hand or the unit is not in view. It is the server's own ray over its own files, between the
  // heights the server uses: our feet raised by our collision height (about 2 yd for most races;
  // lower on a mount's back) to, for a player, its feet raised by its own; for a creature, the
  // near side of a sphere of its combat reach about the top of its head. For a spot, z is the
  // ground there and both ends are raised by our height, as the server does for a spell aimed at
  // the ground. Only buildings block: not terrain, not trees or other doodads, and not doors or
  // gates (game objects are not in the files), so a closed gate reads as clear.
  // wb.heard() -> the lines said or done in earshot since the last call, oldest first; an empty table when
  // none. Each: { kind = "say"|"party"|"raid"|"guild"|"yell"|"whisper"|"battleground"|"emote", from = guid,
  // name = the speaker, text = what was said }. An emote also has emote = its token ("cheer") and, when it
  // was aimed at somebody, at_name = that name. The first call returns only what is new from then on.
  static int l_heard(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    lua_newtable(L);
    if (!book || !book->heard) return 1;
    std::vector<Heard> lines = book->heard(brain->heard_seq_);
    int n = 0;
    for (const Heard& h : lines) {
      brain->heard_seq_ = h.seq;
      if (!brain->heard_once_) continue;
      lua_newtable(L);
      lua_pushstring(L, h.kind ? h.kind : "");
      lua_setfield(L, -2, "kind");
      set_guid(L, "from", h.from);
      lua_pushstring(L, h.name.c_str());
      lua_setfield(L, -2, "name");
      lua_pushstring(L, h.text.c_str());
      lua_setfield(L, -2, "text");
      if (h.kind && strcmp(h.kind, "emote") == 0) {
        size_t space = h.text.find(' ');
        lua_pushstring(L, h.text.substr(0, space).c_str());
        lua_setfield(L, -2, "emote");
        if (space != std::string::npos) {
          lua_pushstring(L, h.text.substr(space + 1).c_str());
          lua_setfield(L, -2, "at_name");
        }
      }
      lua_rawseti(L, -2, ++n);
    }
    brain->heard_once_ = true;
    return 1;
  }
  // wb.reaction(guid): what that creature last made of us, by the server's word, and how many seconds ago:
  // "alert" (it half notices us and turns to look), "hostile" (it attacks), or a number for another; nil
  // when it sent none in the last minute.
  static int l_reaction(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint32_t what = 0;
    double ago = book && book->reaction ? book->reaction(check_guid(L, 1), &what) : -1.0;
    if (ago < 0) return 0;
    if (what == 0) lua_pushliteral(L, "alert"); else if (what == 2) lua_pushliteral(L, "hostile"); else lua_pushinteger(L, what);
    lua_pushnumber(L, ago);
    return 2;
  }
  static int l_sight(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    int answer = -1;
    if (lua_gettop(L) >= 6) {   // wb.sight(x, y, z, x2, y2, z2): from one place to another.
      Vec3 a{static_cast<float>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)), static_cast<float>(luaL_checknumber(L, 3))};
      Vec3 b{static_cast<float>(luaL_checknumber(L, 4)), static_cast<float>(luaL_checknumber(L, 5)), static_cast<float>(luaL_checknumber(L, 6))};
      if (book && book->sight_between) answer = book->sight_between(a, b);
    } else if (lua_gettop(L) >= 3) {
      Vec3 at{static_cast<float>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)), static_cast<float>(luaL_checknumber(L, 3))};
      if (book && book->sight) answer = book->sight(0, &at);
    } else {
      uint64_t guid = check_guid(L, 1);
      if (book && book->sight) answer = book->sight(guid, nullptr);
    }
    if (answer < 0) return 0;
    lua_pushboolean(L, answer);
    return 1;
  }
  static int l_dismount(lua_State* L) { return errand(L, kDismount, false, 0, 0); }
  static int l_roll(lua_State* L) {   // wb.roll(source, slot, "need" | "greed" | "disenchant" | "pass"): our vote in a group roll.
    Action a{};
    a.kind = kRoll;
    a.guid = check_guid(L, 1);
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 2));
    std::string_view how = luaL_checkstring(L, 3);
    a.param = how == "need" ? 1 : how == "greed" ? 2 : how == "disenchant" ? 3 : 0;
    return finish(L, a);
  }
  static int l_set_pvp(lua_State* L) {   // wb.set_pvp(on): flag ourselves for player-versus-player combat, or ask to drop it.
    return errand(L, kSetPvp, false, 0, lua_toboolean(L, 1) ? 1 : 0);
  }
  static int l_set_ammo(lua_State* L) {   // wb.set_ammo(item id): what a bow or gun shoots.
    return errand(L, kSetAmmo, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  // wb.talent_wipe_cost(): the copper a trainer has just asked for unlearning all our talents (after its gossip
  // line was chosen), nil when none asked in the last minute. wb.talent_wipe(): yes, at that price.
  static int l_talent_wipe_cost(lua_State* L) {
    const TalentView* view = self(L)->context_.talents;
    int64_t cost = view && view->wipe_cost ? view->wipe_cost() : -1;
    if (cost < 0) return 0;
    lua_pushnumber(L, static_cast<lua_Number>(cost));
    return 1;
  }
  // wb.unlearn(skill id): gives up a profession, as the skill window's button does: its skill and all its recipes are
  // gone for good. No question comes back, and the server is silent; wb.skills() shows it. It ignores any skill that
  // is not a primary profession.
  static int l_unlearn(lua_State* L) {
    return errand(L, kUnlearnSkill, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  static int l_talent_wipe(lua_State* L) { return errand(L, kTalentWipe, false, 0, 0); }
  static int l_talent_points(lua_State* L) {
    const TalentView* view = self(L)->context_.talents;
    lua_pushnumber(L, view && view->free_points ? view->free_points() : 0);
    return 1;
  }
  // wb.learn_talent(id): asks for the talent's next rank. The server is silent
  // either way; wb.talents() and wb.talent_points() show what came of it.
  static int l_learn_talent(lua_State* L) {
    return errand(L, kLearnTalent, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  // wb.watch(spell) puts a spell on the bar (obs.bar) if there is room; wb.unwatch(spell) takes it off.
  static int l_watch(lua_State* L) {
    return errand(L, kWatchSpell, false, static_cast<uint32_t>(luaL_checknumber(L, 1)), 0);
  }
  static int l_unwatch(lua_State* L) {
    Action a{};
    a.kind = kWatchSpell;
    a.spell = static_cast<uint32_t>(luaL_checknumber(L, 1));
    a.flags = 1;
    return finish(L, a);
  }
  static int l_trainer_spells(lua_State* L) {  // The last trainer list received, or nil.
    LuaBrain* brain = self(L);
    const Errands* errands = brain->context_.errands;
    if (!errands || !errands->trainer().npc) return 0;
    const Trainer& t = errands->trainer();
    lua_createtable(L, 0, 2);
    set_guid(L, "npc", t.npc);
    lua_createtable(L, static_cast<int>(t.spells.size()), 0);
    int n = 0;
    static const char* const states[] = {"available", "unavailable", "known"};
    for (const TrainerSpell& s : t.spells) {
      lua_createtable(L, 0, 5);
      set(L, "spell", static_cast<double>(s.spell));
      set(L, "cost", static_cast<double>(s.cost));
      set(L, "level", static_cast<double>(s.required_level));
      set(L, "state", states[s.state < 3 ? s.state : 1]);
      SpellInfo info;
      if (brain->context_.spells && brain->context_.spells->find(s.spell, &info)) {
        lua_pushlstring(L, info.name.data(), info.name.size());
        lua_setfield(L, -2, "name");
      }
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "spells");
    return 1;
  }
  static int l_vendor_items(lua_State* L) {  // The last vendor list received, or nil.
    const Errands* errands = self(L)->context_.errands;
    if (!errands || !errands->vendor().npc) return 0;
    const Vendor& v = errands->vendor();
    lua_createtable(L, 0, 2);
    set_guid(L, "npc", v.npc);
    lua_createtable(L, static_cast<int>(v.items.size()), 0);
    int n = 0;
    for (const VendorItem& item : v.items) {
      lua_createtable(L, 0, 5);
      set(L, "entry", static_cast<double>(item.entry));
      set(L, "price", static_cast<double>(item.price));
      set(L, "stack", static_cast<double>(item.buy_count));
      set(L, "available", static_cast<double>(item.available));
      if (const ItemName* info = Names::get().item(item.entry)) set(L, "name", info->name.c_str());
      if (item.extended_cost) {   // Besides copper: honor, arena points, a rating, items. `special` alone: we cannot tell what.
        set(L, "special", static_cast<double>(item.extended_cost));
        SpellData::SpecialCost c;
        if (self(L)->context_.spells && self(L)->context_.spells->special_cost(item.extended_cost, &c)) {
          set(L, "honor", static_cast<double>(c.honor));
          set(L, "arena", static_cast<double>(c.arena));
          set(L, "rating", static_cast<double>(c.rating));
          lua_createtable(L, 0, 0);
          int k = 0;
          for (int i = 0; i < 5; ++i) {
            if (!c.item[i]) continue;
            lua_createtable(L, 0, 2);
            set(L, "item", static_cast<double>(c.item[i]));
            set(L, "count", static_cast<double>(c.count[i]));
            lua_rawseti(L, -2, ++k);
          }
          lua_setfield(L, -2, "tokens");
        }
      }
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "items");
    return 1;
  }
  // wb.blows(seconds) -> { { by =, to =, kind = "melee" | "spell" | "heal", spell =, amount =, landed =, age = }, ... }:
  // who struck or healed whom near us in the last so many seconds, oldest first, as the server told it. A blow
  // dodged or missed is there too, landed false: it was struck all the same. Nothing is guessed.
  static int l_blows(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    if (!book || !book->blows) return 0;
    const auto list = book->blows(luaL_optnumber(L, 1, 1));
    const uint64_t now = Loop::clock_ms();
    lua_createtable(L, static_cast<int>(list.size()), 0);
    int n = 0;
    for (const CombatEvent& e : list) {
      lua_createtable(L, 0, 7);
      set_guid(L, "by", e.source);
      set_guid(L, "to", e.target);
      set(L, "kind", e.kind == CombatEvent::melee ? "melee" : e.kind == CombatEvent::heal ? "heal" : "spell");
      if (e.spell) set(L, "spell", static_cast<double>(e.spell));
      set(L, "amount", static_cast<double>(e.amount));
      set(L, "landed", e.outcome == CombatEvent::landed);
      set(L, "age", static_cast<double>(now - e.at_ms) / 1000.0);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.honor() -> { honor = points to spend, arena = arena points, kills = honorable kills in all,
  // earned = honor credited since this login, whether or not the purse was full }, or nil
  // before we are in the world. A vendor list's items (wb.vendor_items) say what they cost in these.
  static int l_honor(lua_State* L) {
    const BookView* book = self(L)->context_.book;
    uint32_t honor = 0, arena = 0, kills = 0;
    uint64_t earned = 0;
    if (!book || !book->honor || !book->honor(&honor, &arena, &kills, &earned)) return 0;
    lua_createtable(L, 0, 4);
    set(L, "earned", static_cast<double>(earned));
    set(L, "honor", static_cast<double>(honor));
    set(L, "arena", static_cast<double>(arena));
    set(L, "kills", static_cast<double>(kills));
    return 1;
  }
  static int l_dialog(lua_State* L) {  // What the last quest giver showed, or nil.
    const Errands* errands = self(L)->context_.errands;
    if (!errands || !errands->dialog().npc) return 0;
    const Dialog& d = errands->dialog();
    lua_createtable(L, 0, 5);
    set_guid(L, "npc", d.npc);
    if (d.detail_quest) set(L, "offered", static_cast<double>(d.detail_quest));
    if (d.reward_quest) set(L, "reward", static_cast<double>(d.reward_quest));
    lua_createtable(L, static_cast<int>(d.reward_choices.size()), 0);
    for (size_t i = 0; i < d.reward_choices.size(); ++i) {
      lua_pushnumber(L, d.reward_choices[i]);
      lua_rawseti(L, -2, static_cast<int>(i + 1));
    }
    lua_setfield(L, -2, "choices");
    lua_createtable(L, static_cast<int>(d.quests.size()), 0);
    int n = 0;
    for (const DialogQuest& q : d.quests) {
      lua_createtable(L, 0, 4);
      set(L, "id", static_cast<double>(q.id));
      set(L, "title", q.title.c_str());
      set(L, "level", static_cast<double>(q.level));
      set(L, "on_offer", q.icon == 2);
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "quests");
    lua_createtable(L, static_cast<int>(d.options.size()), 0);
    n = 0;
    for (const GossipOption& o : d.options) {
      lua_createtable(L, 0, 3);
      set(L, "index", static_cast<double>(o.index));
      set(L, "text", o.text.c_str());
      set(L, "coded", o.coded);
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "options");
    set(L, "closed", d.closed);
    return 1;
  }
  static int l_item(lua_State* L) {  // wb.item(entry) -> facts once the server has described it.
    const ItemName* info = Names::get().item(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!info) return 0;
    lua_createtable(L, 0, 12);
    set(L, "name", info->name.c_str());
    set(L, "quality", static_cast<double>(info->quality));
    set(L, "class", static_cast<double>(info->item_class));
    set(L, "subclass", static_cast<double>(info->subclass));
    if (info->complete) {
      set(L, "sell_price", static_cast<double>(info->sell_price));
      set(L, "buy_price", static_cast<double>(info->buy_price));
      set(L, "inventory_type", static_cast<double>(info->inventory_type));
      set(L, "item_level", static_cast<double>(info->item_level));
      set(L, "required_level", static_cast<double>(info->required_level));
      set(L, "armor", static_cast<double>(info->armor));
      set(L, "dps", static_cast<double>(info->dps()));
      if (info->use_spell) set(L, "use_spell", static_cast<double>(info->use_spell));
      if (info->teaches) set(L, "teaches", static_cast<double>(info->teaches));  // Learned from a recipe, a mount...
      if (info->bag_slots) set(L, "slots", static_cast<double>(info->bag_slots));  // How many a bag has.
      set(L, "classes", static_cast<double>(info->classes));   // Bit (class - 1): who may use it.
      lua_newtable(L);   // stats[type] = how much (4 strength, 5 intellect, 45 spell power...).
      for (const auto& [type, value] : info->stats) lua_pushnumber(L, value), lua_rawseti(L, -2, static_cast<int>(type));
      lua_setfield(L, -2, "stats");
      lua_createtable(L, 6, 0);   // resist: holy, fire, nature, frost, shadow, arcane.
      for (int i = 0; i < 6; ++i) lua_pushnumber(L, info->resist[i]), lua_rawseti(L, -2, i + 1);
      lua_setfield(L, -2, "resist");
      lua_newtable(L);   // worn_spells: in effect while it is worn (wb.spell says what they do).
      for (size_t i = 0; i < info->worn_spells.size(); ++i)
        lua_pushnumber(L, info->worn_spells[i]), lua_rawseti(L, -2, static_cast<int>(i + 1));
      lua_setfield(L, -2, "worn_spells");
      const SpellData* data = self(L)->context_.spells;
      std::vector<uint32_t> kinds = data ? data->serves_as(info->tool) : std::vector<uint32_t>();
      if (!kinds.empty()) {   // tool_for[kind] = true: the kinds of tool it serves as (wb.recipe's tools).
        lua_newtable(L);
        for (uint32_t kind : kinds) lua_pushboolean(L, 1), lua_rawseti(L, -2, static_cast<int>(kind));
        lua_setfield(L, -2, "tool_for");
      }
    }
    return 1;
  }
  static const char* quest_sort_class(int32_t sort) {
    switch (sort) {
      case -61: return "warlock";
      case -81: return "warrior";
      case -82: return "shaman";
      case -141: return "paladin";
      case -161: return "mage";
      case -162: return "rogue";
      case -261: return "hunter";
      case -262: return "priest";
      case -263: return "druid";
      case -372: return "death knight";
    }
    return nullptr;
  }
  static int l_quest(lua_State* L) {  // wb.quest(id) -> title and objective text, once known.
    const QuestInfo* info = Names::get().quest(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!info) return 0;
    lua_createtable(L, 0, 3);
    set(L, "title", info->title.c_str());
    set(L, "objectives", info->objectives.c_str());
    set(L, "level", static_cast<double>(info->level));
    // min_level; sort (a zone id, or below zero a quest-log sort); class, when the sort is a class's;
    // next (the next quest of the chain); reward_spell (taught) and reward_cast (cast on us, which is
    // how most class quests teach). All 0 or absent when the quest has none.
    set(L, "min_level", static_cast<double>(info->min_level));
    set(L, "sort", static_cast<double>(info->sort));
    // type: the number the quest log's word stands for (1 group, 81 dungeon ...), kind: "group",
    // "dungeon", "raid", "pvp" or "heroic", absent for any other; players: how many it suggests, 0 if it does not say.
    set(L, "type", static_cast<double>(info->type));
    set(L, "players", static_cast<double>(info->players));
    const char* kind = info->type == 1 ? "group" : info->type == 81 ? "dungeon" : info->type == 62 ? "raid"
                     : info->type == 41 ? "pvp" : info->type == 85 ? "heroic" : nullptr;
    if (kind) set(L, "kind", kind);
    if (const char* cls = quest_sort_class(info->sort)) set(L, "class", cls);
    set(L, "next", static_cast<double>(info->next_in_chain));
    set(L, "reward_spell", static_cast<double>(info->reward_spell));
    set(L, "reward_cast", static_cast<double>(info->reward_spell_cast));
    lua_newtable(L);   // needs: what the quest asks for.
    int n = 0;
    for (const QuestObjective& o : info->needs) {
      lua_createtable(L, 0, 5);
      set(L, "kind", o.kind == QuestObjective::creature ? "creature" : o.kind == QuestObjective::gameobject ? "object" : "item");
      set(L, "target", static_cast<double>(o.target));
      set(L, "count", static_cast<double>(o.count));
      set(L, "index", static_cast<double>(o.log_index));
      set(L, "drop_item", static_cast<double>(o.drop_item));
      set(L, "text", o.text.c_str());
      lua_rawseti(L, -2, ++n);
    }
    lua_setfield(L, -2, "needs");
    for (int which = 0; which < 2; ++which) {
      lua_newtable(L);
      int k = 0;
      for (int i = 0; i < (which ? 6 : 4); ++i) {
        const uint32_t* pair = which ? info->reward_choices[i] : info->reward_items[i];
        if (!pair[0]) continue;
        lua_createtable(L, 0, 2);
        set(L, "item", static_cast<double>(pair[0]));
        set(L, "count", static_cast<double>(pair[1]));
        lua_rawseti(L, -2, ++k);
      }
      lua_setfield(L, -2, which ? "choices" : "rewards");
    }
    if (info->point_x != 0 || info->point_y != 0) {
      set(L, "point_map", static_cast<double>(info->point_map));
      set(L, "point_x", static_cast<double>(info->point_x));
      set(L, "point_y", static_cast<double>(info->point_y));
    }
    return 1;
  }
  // wb.quest_poi(id) -> the areas the server marks for the quest, nil until it
  // has answered: { {objective=, map=, area=, x=, y=, points={{x=,y=},...}}, ... }.
  // objective is the index into the log's counters, or -1 for the hand-in.
  static int l_quest_poi(lua_State* L) {
    const std::vector<QuestPoi>* pois = Names::get().quest_poi(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!pois) return 0;
    lua_createtable(L, static_cast<int>(pois->size()), 0);
    int n = 0;
    for (const QuestPoi& poi : *pois) {
      lua_createtable(L, 0, 6);
      set(L, "objective", static_cast<double>(poi.objective));
      set(L, "map", static_cast<double>(poi.map));
      set(L, "area", static_cast<double>(poi.area));
      double sx = 0, sy = 0;
      lua_createtable(L, static_cast<int>(poi.points.size()), 0);
      int k = 0;
      for (const auto& [x, y] : poi.points) {
        sx += x, sy += y;
        lua_createtable(L, 0, 2);
        set(L, "x", static_cast<double>(x));
        set(L, "y", static_cast<double>(y));
        lua_rawseti(L, -2, ++k);
      }
      lua_setfield(L, -2, "points");
      if (k) set(L, "x", sx / k), set(L, "y", sy / k);
      lua_rawseti(L, -2, ++n);
    }
    return 1;
  }
  // wb.creature(entry) / wb.object(entry) -> what the server says about that kind, nil until known.
  static void push_ids(lua_State* L, const uint32_t* ids, int count, const char* key) {
    lua_newtable(L);
    int k = 0;
    for (int i = 0; i < count; ++i)
      if (ids[i]) lua_pushnumber(L, ids[i]), lua_rawseti(L, -2, ++k);
    lua_setfield(L, -2, key);
  }
  // wb.spawns(entry[, max]) -> where that kind of creature stands on our map, nearest first:
  // { {x=, y=, z=, distance=}, ... }. From reference world data, so a point may be empty or
  // moved on this realm; nil when the index is not installed.
  // wb.ground_levels(map, x, y, "horde" | "alliance"): the typical and the highest level of the
  // creatures that would attack that side within about 75 yd of the point, from reference spawn
  // data; nothing where none stand (or the index is not installed). For judging a route or a
  // place before walking into it: wb.path says where one can walk, not what is there.
  static int l_ground_levels(lua_State* L) {
    const Levels* levels = Levels::get();
    const char* side = luaL_checkstring(L, 4);
    int typical = 0, highest = 0;
    if (!levels || !levels->about(static_cast<uint32_t>(luaL_checknumber(L, 1)), static_cast<float>(luaL_checknumber(L, 2)),
                                  static_cast<float>(luaL_checknumber(L, 3)), side[0] == 'h' || side[0] == 'H', &typical, &highest))
      return 0;
    lua_pushnumber(L, typical);
    lua_pushnumber(L, highest);
    return 2;
  }
  static int l_spawns(lua_State* L) { return spawn_list(L, Spawns::get()); }
  static int l_object_spawns(lua_State* L) { return spawn_list(L, Spawns::objects()); }
  static int spawn_list(lua_State* L, const Spawns* spawns) {
    LuaBrain* brain = self(L);
    if (!spawns) return 0;
    size_t count = 0;
    const SpawnPoint* points = spawns->find(static_cast<uint32_t>(luaL_checknumber(L, 1)), &count);
    size_t want = static_cast<size_t>(luaL_optnumber(L, 2, 16));
    if (want > 64) want = 64;
    std::vector<std::pair<float, const SpawnPoint*>> near;
    for (size_t i = 0; i < count; ++i) {
      if (points[i].map != brain->at_map_) continue;
      float dx = points[i].x - brain->at_x_, dy = points[i].y - brain->at_y_;
      near.emplace_back(dx * dx + dy * dy, &points[i]);
    }
    if (near.size() > want) std::partial_sort(near.begin(), near.begin() + static_cast<long>(want), near.end());
    else std::sort(near.begin(), near.end());
    if (near.size() > want) near.resize(want);
    lua_createtable(L, static_cast<int>(near.size()), 0);
    int k = 0;
    for (const auto& [d2, p] : near) {
      lua_createtable(L, 0, 4);
      set(L, "x", static_cast<double>(p->x));
      set(L, "y", static_cast<double>(p->y));
      set(L, "z", static_cast<double>(p->z));
      set(L, "distance", std::sqrt(static_cast<double>(d2)));
      lua_rawseti(L, -2, ++k);
    }
    return 1;
  }
  // wb.tameable(yards[, max]) -> places on our map within `yards` in a straight line where a beast a
  // hunter can tame stands (an ordinary, non-exotic beast with the tameable flag), nearest first:
  // { {entry=, x=, y=, z=, distance=, level=, min_level=}, ... }; level is the kind's highest level.
  // From reference world data: a place may be empty on this realm. nil when the index is not installed.
  static int l_tameable(lua_State* L) {
    LuaBrain* brain = self(L);
    const ListIndex* index = ListIndex::tameable();
    const Spawns* spawns = Spawns::get();
    if (!index || !spawns) return 0;
    size_t n = 0;
    const uint32_t* kinds = index->find(0, &n);
    if (!kinds) return 0;
    double yards = luaL_checknumber(L, 1);
    size_t want = static_cast<size_t>(luaL_optnumber(L, 2, 16));
    if (want > 64) want = 64;
    struct Hit { float d2; const SpawnPoint* p; uint32_t entry, levels; };
    std::vector<Hit> near;
    float reach2 = static_cast<float>(yards * yards);
    for (size_t i = 0; i + 1 < n; i += 2) {
      size_t count = 0;
      const SpawnPoint* points = spawns->find(kinds[i], &count);
      for (size_t k = 0; k < count; ++k) {
        if (points[k].map != brain->at_map_) continue;
        float dx = points[k].x - brain->at_x_, dy = points[k].y - brain->at_y_;
        float d2 = dx * dx + dy * dy;
        if (d2 <= reach2) near.push_back({d2, &points[k], kinds[i], kinds[i + 1]});
      }
    }
    std::sort(near.begin(), near.end(), [](const Hit& a, const Hit& b) { return a.d2 < b.d2; });
    if (near.size() > want) near.resize(want);
    lua_createtable(L, static_cast<int>(near.size()), 0);
    int k = 0;
    for (const Hit& h : near) {
      lua_createtable(L, 0, 7);
      set(L, "entry", static_cast<double>(h.entry));
      set(L, "x", static_cast<double>(h.p->x));
      set(L, "y", static_cast<double>(h.p->y));
      set(L, "z", static_cast<double>(h.p->z));
      set(L, "distance", std::sqrt(static_cast<double>(h.d2)));
      set(L, "level", static_cast<double>(h.levels & 0xff));
      set(L, "min_level", static_cast<double>(h.levels >> 8));
      lua_rawseti(L, -2, ++k);
    }
    return 1;
  }
  // wb.quest_givers(quest) -> { {kind="creature"|"object", entry=, ender=true|false}, ... } or nil.
  static int l_quest_givers(lua_State* L) {
    const ListIndex* index = ListIndex::quest_people();
    if (!index) return 0;
    size_t count = 0;
    const uint32_t* values = index->find(static_cast<uint32_t>(luaL_checknumber(L, 1)), &count);
    lua_createtable(L, static_cast<int>(count), 0);
    for (size_t i = 0; i < count; ++i) {
      lua_createtable(L, 0, 3);
      set(L, "kind", values[i] & 0x80000000u ? "object" : "creature");
      set(L, "entry", static_cast<double>(values[i] & 0x3fffffffu));
      set(L, "ender", (values[i] & 0x40000000u) != 0);
      lua_rawseti(L, -2, static_cast<int>(i) + 1);
    }
    return 1;
  }
  // wb.quests_of(entry[, "object"]) -> { {quest=, ender=true|false}, ... }: what that giver starts and ends.
  static int l_quests_of(lua_State* L) {
    const ListIndex* index = ListIndex::giver_quests();
    if (!index) return 0;
    uint32_t key = static_cast<uint32_t>(luaL_checknumber(L, 1));
    const char* kind = luaL_optstring(L, 2, "creature");
    if (kind[0] == 'o') key |= 0x80000000u;
    size_t count = 0;
    const uint32_t* values = index->find(key, &count);
    lua_createtable(L, static_cast<int>(count), 0);
    for (size_t i = 0; i < count; ++i) {
      lua_createtable(L, 0, 2);
      set(L, "quest", static_cast<double>(values[i] & 0x3fffffffu));
      set(L, "ender", (values[i] & 0x40000000u) != 0);
      lua_rawseti(L, -2, static_cast<int>(i) + 1);
    }
    return 1;
  }
  // wb.services(flags[, class[, max]]) -> NPCs on our map that offer any of `flags` (npc flag bits:
  // 0x20 class trainer, 0x40 profession trainer, 0x80 vendor, 0x1000 repair, 0x2000 flight master,
  // 0x10000 innkeeper, 0x20000 banker, 0x200000 auctioneer, 0x400000 stable master) and are not
  // our enemies, nearest first: { {entry=, x=, y=, z=, distance=, npc_flags=, faction=, class=}, ... }.
  // `class` (a class id, 0 for any) keeps only class trainers of that class. Reference data; nil
  // when the index is not installed.
  // wb.vendor_stock(entry) -> { item id, ... }: what that vendor sells for money. Reference data.
  static int l_vendor_stock(lua_State* L) {
    const ListIndex* index = ListIndex::vendor_items();
    if (!index) return 0;
    size_t count = 0;
    const uint32_t* values = index->find(static_cast<uint32_t>(luaL_checknumber(L, 1)), &count);
    lua_createtable(L, static_cast<int>(count), 0);
    for (size_t i = 0; i < count; ++i) {
      lua_pushnumber(L, values[i]);
      lua_rawseti(L, -2, static_cast<int>(i) + 1);
    }
    return 1;
  }
  // wb.sellers(item[, max]) -> like wb.services, but only vendors that sell that item.
  // wb.item_sources(item) -> { {kind="creature"|"object", entry=, chance=percent}, ... }, likeliest
  // first: what drops or holds that item. chance 0 means "shares what its group leaves". Reference data.
  static int l_item_sources(lua_State* L) {
    const ListIndex* index = ListIndex::item_sources();
    if (!index) return 0;
    size_t count = 0;
    const uint32_t* values = index->find(static_cast<uint32_t>(luaL_checknumber(L, 1)), &count);
    lua_createtable(L, static_cast<int>(count / 2), 0);
    for (size_t i = 0; i + 1 < count; i += 2) {
      lua_createtable(L, 0, 3);
      set(L, "kind", values[i] & 0x80000000u ? "object" : "creature");
      set(L, "entry", static_cast<double>(values[i] & 0x7fffffffu));
      set(L, "chance", values[i + 1] / 100.0);
      lua_rawseti(L, -2, static_cast<int>(i / 2) + 1);
    }
    return 1;
  }
  static int l_sellers(lua_State* L) {
    const ListIndex* index = ListIndex::item_vendors();
    if (!index) return 0;
    size_t count = 0;
    const uint32_t* who = index->find(static_cast<uint32_t>(luaL_checknumber(L, 1)), &count);
    return service_list(L, 0x80, 0, static_cast<size_t>(luaL_optnumber(L, 2, 8)), who, count, true);
  }
  static int l_services(lua_State* L) {
    return service_list(L, static_cast<uint32_t>(luaL_checknumber(L, 1)), static_cast<uint32_t>(luaL_optnumber(L, 2, 0)),
                        static_cast<size_t>(luaL_optnumber(L, 3, 8)), nullptr, 0, false);
  }
  static int service_list(lua_State* L, uint32_t flags, uint32_t cls, size_t want, const uint32_t* who, size_t who_count,
                          bool only_who) {
    LuaBrain* brain = self(L);
    const Services* services = Services::get();
    if (!services) return 0;
    if (want > 64) want = 64;
    const BookView* book = brain->context_.book;
    size_t count = 0;
    const ServiceNpc* rows = services->on_map(brain->at_map_, &count);
    std::vector<std::pair<float, const ServiceNpc*>> near;
    for (size_t i = 0; i < count; ++i) {
      if (!(rows[i].npc_flags & flags) || (cls && rows[i].trainer_class != cls)) continue;
      if (only_who && !std::binary_search(who, who + who_count, rows[i].entry)) continue;
      float dx = rows[i].x - brain->at_x_, dy = rows[i].y - brain->at_y_;
      near.emplace_back(dx * dx + dy * dy, &rows[i]);
    }
    std::sort(near.begin(), near.end());
    lua_newtable(L);
    int k = 0;
    for (const auto& [d2, p] : near) {
      if (static_cast<size_t>(k) >= want) break;
      if (book && book->unfriendly && book->unfriendly(p->faction)) continue;
      lua_createtable(L, 0, 8);
      set(L, "entry", static_cast<double>(p->entry));
      set(L, "x", static_cast<double>(p->x));
      set(L, "y", static_cast<double>(p->y));
      set(L, "z", static_cast<double>(p->z));
      set(L, "distance", std::sqrt(static_cast<double>(d2)));
      set(L, "npc_flags", static_cast<double>(p->npc_flags));
      set(L, "faction", static_cast<double>(p->faction));
      set(L, "class", static_cast<double>(p->trainer_class));
      lua_rawseti(L, -2, ++k);
    }
    return 1;
  }
  static int l_creature(lua_State* L) {
    const CreatureName* c = Names::get().creature(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!c) return 0;
    lua_createtable(L, 0, 6);
    set(L, "name", c->name.c_str());
    set(L, "subname", c->subname.c_str());
    set(L, "type", static_cast<double>(c->type));      // 1 beast, 7 humanoid, 8 critter...
    set(L, "family", static_cast<double>(c->family));
    lua_pushboolean(L, (c->type_flags & 1) != 0), lua_setfield(L, -2, "tameable");
    set(L, "rank", static_cast<double>(c->rank));      // 0 normal, 1 elite, 2 rare elite, 3 boss, 4 rare
    push_ids(L, c->quest_items, 6, "quest_items");
    return 1;
  }
  static int l_object(lua_State* L) {
    const ObjectName* o = Names::get().object(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!o) return 0;
    lua_createtable(L, 0, 3);
    set(L, "name", o->name.c_str());
    set(L, "type", static_cast<double>(o->type));
    push_ids(L, o->quest_items, 6, "quest_items");
    // A workplace: which (wb.recipe's place.id), and from how many yards the server lets it count. Some things that
    // are called a forge or an anvil are none.
    if (o->type == 8 && o->data[0]) {
      set(L, "place", static_cast<double>(o->data[0]));
      set(L, "reach", static_cast<double>(o->data[1]));
    }
    return 1;
  }
  // wb.lock(object entry) -> how that object opens, from the server's own description of it and the
  // client's Lock.dbc; nil while the object is unknown (never seen) or the data is missing.
  // {id = lock id (0: no lock), ways = {{item = id} | {lock_type = n, skill = needed}, ...}}.
  // An empty `ways` with id > 0 opens for nobody by hand (a script opens it). The server opens
  // doors and buttons on a bare click; the real client refuses without a way. So must a policy.
  // wb.friendly(faction template) -> true when that template is friendly to ours
  // (the server's IsFriendlyTo), which "not hostile" does not mean: an enemy
  // town's innkeeper is not hostile, and not friendly either.
  static int l_friendly(lua_State* L) {
    LuaBrain* brain = self(L);
    const BookView* book = brain->context_.book;
    uint32_t theirs = static_cast<uint32_t>(luaL_checknumber(L, 1));
    lua_pushboolean(L, book && book->friendly && book->friendly(theirs));
    return 1;
  }

  static int l_lock(lua_State* L) {
    LuaBrain* brain = self(L);
    const ObjectName* o = Names::get().object(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!o) return 0;
    uint32_t id = o->lock(), count = 0;
    SpellData::LockWay ways[8];
    if (id && (!brain->context_.spells || !brain->context_.spells->lock_ways(id, ways, &count))) return 0;
    lua_createtable(L, 0, 2);
    set(L, "id", static_cast<double>(id));
    lua_createtable(L, static_cast<int>(count), 0);
    for (uint32_t i = 0; i < count; ++i) {
      lua_createtable(L, 0, 2);
      if (ways[i].kind == 1) {
        set(L, "item", static_cast<double>(ways[i].index));
      } else {
        set(L, "lock_type", static_cast<double>(ways[i].index));
        set(L, "skill", static_cast<double>(ways[i].skill));
      }
      lua_rawseti(L, -2, static_cast<int>(i + 1));
    }
    lua_setfield(L, -2, "ways");
    return 1;
  }
  static int l_map_kind(lua_State* L) {  // wb.map_kind(map) -> "world", "dungeon", "raid", "battleground", "arena", or nil.
    LuaBrain* brain = self(L);
    static const char* const kNames[] = {"world", "dungeon", "raid", "battleground", "arena"};
    int kind = brain->context_.spells ? brain->context_.spells->map_kind(static_cast<uint32_t>(luaL_checknumber(L, 1))) : -1;
    if (kind < 0 || kind > 4) return 0;
    lua_pushstring(L, kNames[kind]);
    return 1;
  }
  static int l_spell(lua_State* L) {  // wb.spell(id) -> facts from the client data, or nil.
    LuaBrain* brain = self(L);
    SpellInfo info;
    auto id = static_cast<uint32_t>(luaL_checknumber(L, 1));
    if (!brain->context_.spells || !brain->context_.spells->find(id, &info)) return 0;
    lua_createtable(L, 0, 10);
    lua_pushlstring(L, info.name.data(), info.name.size()), lua_setfield(L, -2, "name");
    lua_pushlstring(L, info.rank.data(), info.rank.size()), lua_setfield(L, -2, "rank");
    set(L, "power_type", static_cast<double>(info.power_type));
    set(L, "cost", static_cast<double>(info.cost));
    set(L, "cost_percent", static_cast<double>(info.cost_percent));
    set(L, "cast_time", static_cast<double>(info.cast_time_ms) / 1000.0);
    set(L, "cooldown", static_cast<double>(info.cooldown_ms) / 1000.0);
    set(L, "range_min", static_cast<double>(info.range_min));
    set(L, "range", static_cast<double>(info.range_max));
    set(L, "range_friend", static_cast<double>(info.range_max_friend));
    set(L, "dispel", static_cast<double>(info.dispel));
    set(L, "mechanic", static_cast<double>(info.mechanic));
    set(L, "caster_aura_state", static_cast<double>(info.caster_aura_state));   // States the spell asks of caster and target; the *Not columns are states it forbids. 0: none.
    set(L, "target_aura_state", static_cast<double>(info.target_aura_state));
    set(L, "caster_aura_state_not", static_cast<double>(info.caster_aura_state_not));
    set(L, "target_aura_state_not", static_cast<double>(info.target_aura_state_not));
    set(L, "gcd", static_cast<double>(info.gcd_ms) / 1000.0);   // The global cooldown its press starts, seconds; 0: none.
    set(L, "prevention", static_cast<double>(info.prevention));   // 1: a silence or an interrupt stops the cast; 2: a pacify; 0: nothing.
    set(L, "school", static_cast<double>(info.school));   // Mask: 1 physical, 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane.
    set(L, "item_class", static_cast<double>(info.item_class));   // What must be worn: 2 a weapon, 4 armor, -1 nothing;
    set(L, "item_kinds", static_cast<double>(info.item_kinds));   // bit n: subclass n of it will do.
    set(L, "passive", info.passive);
    set(L, "companion", info.companion);
    set(L, "level", static_cast<double>(info.level));
    set(L, "duration", static_cast<double>(info.duration_ms) / 1000.0);
    set(L, "radius", static_cast<double>(std::max({info.radius[0], info.radius[1], info.radius[2]})));   // The widest.
    lua_createtable(L, 3, 0);
    for (int i = 0; i < 3; ++i) lua_pushnumber(L, info.points[i]), lua_rawseti(L, -2, i + 1);
    lua_setfield(L, -2, "points");
    for (const auto& [key, values] : {std::pair<const char*, const uint32_t*>{"effects", info.effect},
                                      {"auras", info.aura}, {"targets", info.target}, {"triggers", info.triggers}}) {
      lua_createtable(L, 3, 0);
      for (int i = 0; i < 3; ++i) lua_pushnumber(L, values[i]), lua_rawseti(L, -2, i + 1);
      lua_setfield(L, -2, key);
    }
    lua_createtable(L, 3, 0);   // Seconds between two beats of a periodic aura, 0: none. Curse of the Firebrand strikes once a minute.
    for (int i = 0; i < 3; ++i) lua_pushnumber(L, info.period_ms[i] / 1000.0), lua_rawseti(L, -2, i + 1);
    lua_setfield(L, -2, "periods");
    return 1;
  }
  static int l_creature_name(lua_State* L) {  // nil until the server has answered.
    const CreatureName* name = Names::get().creature(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!name) return 0;
    lua_pushstring(L, name->name.c_str());
    return 1;
  }
  static int l_item_name(lua_State* L) {
    const ItemName* name = Names::get().item(static_cast<uint32_t>(luaL_checknumber(L, 1)));
    if (!name) return 0;
    lua_pushstring(L, name->name.c_str());
    return 1;
  }
  static int l_include(lua_State* L) {
    LuaBrain* brain = self(L);
    size_t n = 0;
    const char* name = luaL_checklstring(L, 1, &n);
    for (size_t i = 0; i < n; ++i) {
      char c = name[i];
      bool fine = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') ||
                  c == '_' || c == '-' || (c == '/' && i > 0 && name[i - 1] != '/');
      if (!fine) return luaL_error(L, "include: '%s' is not a plain module name", name);
    }
    lua_getfield(L, LUA_REGISTRYINDEX, "wb.included");
    lua_getfield(L, -1, name);
    if (!lua_isnil(L, -1)) return 1;
    lua_pop(L, 1);
    {
      // Beside the policy first, then one folder up: a policy in world/ or
      // dungeon/ shares class.lua and classes/ with the rest. Then two up: a
      // character's own edited copy lives in _agent/ under its policy's folder.
      static const char* const kUp[] = {"/", "/../", "/../../"};
      const std::string* source = nullptr;
      std::string file = brain->dir_ + "/" + name + ".lua";
      for (int up = 0; up < 3 && !source; ++up)
        if ((source = brain->files_.find(name, up))) file = brain->dir_ + kUp[up] + name + ".lua";
      bool ok = source && (source->empty() || (*source)[0] != '\x1b') &&
                luaL_loadbuffer(L, source->data(), source->size(), ("=" + file).c_str()) == 0;
      if (!ok && lua_gettop(L) < 3) lua_pushfstring(L, "include: cannot read %s", file.c_str());
      if (!ok) goto failed;
      brain->included_[name] = short_sha1(*source);
      ++brain->sources_;
    }
    lua_call(L, 0, 1);
    if (lua_isnil(L, -1)) {
      lua_pop(L, 1);
      lua_pushboolean(L, 1);
    }
    lua_pushvalue(L, -1);
    lua_setfield(L, -3, name);
    return 1;
  failed:
    return lua_error(L);
  }

  static int collector_setting(const char* name, int otherwise) {
    const char* text = getenv(name);
    return text && atoi(text) > 0 ? atoi(text) : otherwise;
  }

  void open() {
    L_ = lua_newstate(allocate, this);
    if (!L_) return;
    lua_gc(L_, LUA_GCSETPAUSE, collector_setting("WB_LUA_GC_PAUSE", kGcPause));
    lua_gc(L_, LUA_GCSETSTEPMUL, collector_setting("WB_LUA_GC_STEPMUL", kGcStepMul));
    lua_atpanic(L_, panic);
    const luaL_Reg libraries[] = {{"", luaopen_base}, {LUA_MATHLIBNAME, luaopen_math},
                                  {LUA_STRLIBNAME, luaopen_string}, {LUA_TABLIBNAME, luaopen_table}};
    for (const luaL_Reg& lib : libraries) {
      lua_pushcfunction(L_, lib.func);
      lua_pushstring(L_, lib.name);
      lua_call(L_, 1, 0);
    }
    // Nothing that reads files or accepts bytecode.
    for (const char* name : {"dofile", "loadfile", "load", "loadstring", "newproxy", "print"}) {
      lua_pushnil(L_);
      lua_setglobal(L_, name);
    }
    lua_getglobal(L_, LUA_STRLIBNAME);
    lua_pushnil(L_);
    lua_setfield(L_, -2, "dump");
    lua_pop(L_, 1);

    lua_pushlightuserdata(L_, this);
    lua_setfield(L_, LUA_REGISTRYINDEX, "wb.brain");
    lua_newtable(L_);
    lua_setfield(L_, LUA_REGISTRYINDEX, "wb.included");

    const luaL_Reg functions[] = {
        {"move_to", l_move_to}, {"step", l_step}, {"jump", l_jump}, {"approach", l_approach}, {"stop", l_stop}, {"face", l_face},
        {"face_unit", l_face_unit}, {"cast", l_cast}, {"cast_at", l_cast_at}, {"cancel", l_cancel},
        {"attack", l_attack}, {"stop_attack", l_stop_attack}, {"log", l_log}, {"tell", l_tell}, {"keep", l_keep}, {"kept", l_kept}, {"shared_list", l_shared_list}, {"post", l_post}, {"posters", l_posters}, {"posted", l_posted},
        {"roster", l_roster}, {"foes", l_foes}, {"objects", l_objects}, {"threat", l_threat}, {"raid_convert", l_raid_convert}, {"set_subgroup", l_set_subgroup}, {"set_loot", l_set_loot},
        {"tell_party", l_tell_party}, {"invite", l_invite}, {"accept_invite", l_accept_invite},
        {"decline_invite", l_decline_invite}, {"leave_party", l_leave_party}, {"loot", l_loot},
        {"spell", l_spell}, {"aura_state", l_aura_state}, {"lit_up", l_lit_up}, {"map_kind", l_map_kind}, {"creature_name", l_creature_name}, {"item_name", l_item_name},
        {"use_item", l_use_item}, {"use_item_at", l_use_item_at}, {"use_object", l_use_object}, {"equip", l_equip}, {"unequip", l_unequip}, {"bank", l_bank}, {"bank_items", l_bank_items}, {"deposit", l_deposit}, {"withdraw", l_withdraw}, {"buy_bank_slot", l_buy_bank_slot}, {"bank_bag", l_bank_bag}, {"vendor", l_vendor}, {"sell", l_sell},
        {"buy", l_buy}, {"repair", l_repair}, {"quest_hello", l_quest_hello}, {"gossip_select", l_gossip_select}, {"reset_instances", l_reset_instances},
        {"quest_accept", l_quest_accept}, {"quest_turn_in", l_quest_turn_in},
        {"vendor_items", l_vendor_items}, {"honor", l_honor}, {"blows", l_blows}, {"release", l_release}, {"self_raise", l_self_raise}, {"raise_self", l_raise_self}, {"reclaim", l_reclaim},
        {"spirit_healer", l_spirit_healer}, {"spirit_queue", l_spirit_queue}, {"bg_join", l_bg_join},
        {"bg_enter", l_bg_enter}, {"bg_leave", l_bg_leave}, {"world_state", l_world_state}, {"scores", l_scores}, {"match_ended", l_match_ended}, {"trainer", l_trainer}, {"learn", l_learn},
        {"trainer_spells", l_trainer_spells}, {"bind", l_bind}, {"taxi_ask", l_taxi_ask}, {"taxi", l_taxi},
        {"taxi_board", l_taxi_board}, {"taxi_nodes", l_taxi_nodes},
        {"mail_list", l_mail_list}, {"mail", l_mail}, {"mail_take", l_mail_take}, {"mail_send", l_mail_send},
        {"mail_delete", l_mail_delete}, {"mail_return", l_mail_return}, {"mail_check", l_mail_check},
        {"mail_waiting", l_mail_waiting}, {"auction_search", l_auction_search}, {"auctions", l_auctions},
        {"auction_sell", l_auction_sell}, {"auction_bid", l_auction_bid}, {"auction_mine", l_auction_mine},
        {"auction_bids", l_auction_bids}, {"auction_cancel", l_auction_cancel}, {"auction_hello", l_auction_hello},
        {"auction_notices", l_auction_notices}, {"home", l_home}, {"transports", l_transports}, {"board", l_board},
        {"alight", l_alight}, {"deck_walk", l_deck_walk}, {"deck", l_deck}, {"deck_offset", l_deck_offset}, {"riding", l_riding}, {"board_player", l_board_player}, {"leave_vehicle", l_leave_vehicle}, {"vehicle", l_vehicle}, {"played", l_played}, {"bobber", l_bobber}, {"show", l_show}, {"watched", l_watched}, {"life_event", l_life_event}, {"skills", l_skills}, {"trade", l_trade}, {"items", l_items}, {"trade_last", l_trade_last}, {"trade_ask", l_trade_ask}, {"trade_agree", l_trade_agree}, {"trade_put", l_trade_put}, {"trade_accept", l_trade_accept}, {"trade_cancel", l_trade_cancel}, {"recipes", l_recipes}, {"recipe", l_recipe}, {"resurrect_offer", l_resurrect_offer}, {"summon_offer", l_summon_offer}, {"accept_resurrect", l_accept_resurrect}, {"decline_resurrect", l_decline_resurrect}, {"accept_summon", l_accept_summon}, {"decline_summon", l_decline_summon}, {"kept_list", l_kept_list}, {"lock", l_lock}, {"friendly", l_friendly}, {"keep_shared", l_keep_shared}, {"kept_shared", l_kept_shared}, {"talents", l_talents}, {"talent_points", l_talent_points}, {"talent_wipe_cost", l_talent_wipe_cost}, {"talent_wipe", l_talent_wipe}, {"unlearn", l_unlearn},
        {"spellbook", l_spellbook}, {"spell_count", l_spell_count}, {"cooldown", l_cooldown},
        {"auras", l_auras}, {"casts", l_casts}, {"quest_drop", l_quest_drop}, {"pet", l_pet}, {"companion", l_companion}, {"pet_attack", l_pet_attack},
        {"pet_follow", l_pet_follow}, {"is_ours", l_is_ours}, {"sit", l_sit}, {"stand", l_stand}, {"walk", l_walk}, {"walking", l_walking}, {"online", l_online}, {"trade_gold", l_trade_gold}, {"trade_show", l_trade_show}, {"cast_trade", l_cast_trade}, {"walkable", l_walkable}, {"player_name", l_player_name}, {"pet_cast", l_pet_cast}, {"puppet", l_puppet}, {"puppet_move", l_puppet_move}, {"puppet_stop", l_puppet_stop}, {"pet_autocast", l_pet_autocast}, {"pet_spells", l_pet_spells}, {"pet_stay", l_pet_stay}, {"pet_mode", l_pet_mode}, {"xp", l_xp}, {"avoid", l_avoid}, {"path", l_path}, {"path_from", l_path_from}, {"destroy", l_destroy}, {"emote", l_emote}, {"heard", l_heard}, {"split", l_split}, {"uses", l_uses}, {"button", l_button}, {"set_button", l_set_button}, {"mounted", l_mounted}, {"flying", l_flying}, {"outdoors", l_outdoors}, {"swimming", l_swimming}, {"breath", l_breath}, {"water", l_water}, {"swim_to", l_swim_to}, {"fatigue", l_fatigue}, {"sight", l_sight}, {"reaction", l_reaction}, {"channeling", l_channeling}, {"totems", l_totems}, {"group", l_group}, {"cancel_aura", l_cancel_aura}, {"dismount", l_dismount}, {"set_pvp", l_set_pvp}, {"roll", l_roll}, {"combo_points", l_combo_points}, {"advice", l_advice}, {"advice_waits", l_advice_waits}, {"advised", l_advised}, {"set_ammo", l_set_ammo},
        {"learn_talent", l_learn_talent}, {"ground_levels", l_ground_levels}, {"tameable", l_tameable}, {"watch", l_watch}, {"unwatch", l_unwatch}, {"dialog", l_dialog}, {"item", l_item}, {"quest", l_quest}, {"quest_poi", l_quest_poi}, {"creature", l_creature}, {"spawns", l_spawns}, {"services", l_services}, {"vendor_stock", l_vendor_stock}, {"sellers", l_sellers}, {"item_sources", l_item_sources}, {"object_spawns", l_object_spawns}, {"quest_givers", l_quest_givers}, {"quests_of", l_quests_of}, {"object", l_object}};
    lua_newtable(L_);
    fns_.clear(), fn_names_.clear();
    for (const luaL_Reg& f : functions) {
      lua_pushlightuserdata(L_, this);
      lua_pushinteger(L_, static_cast<lua_Integer>(fns_.size()));
      lua_pushcclosure(L_, timed, 2);
      lua_setfield(L_, -2, f.name);
      fns_.push_back(f.func), fn_names_.push_back(f.name);
    }
    fn_calls_.assign(fns_.size(), 0), fn_us_.assign(fns_.size(), 0);
    lua_pushstring(L_, context_.name.c_str());
    lua_setfield(L_, -2, "name");
    lua_setglobal(L_, "wb");
    for (const luaL_Reg& f : {luaL_Reg{"include", l_include}, luaL_Reg{"print", l_log}}) {
      lua_pushlightuserdata(L_, this);
      lua_pushcclosure(L_, f.func, 1);
      lua_setglobal(L_, f.name);
    }
    lua_sethook(L_, count_hook, LUA_MASKCOUNT, kHookEvery);
  }

  lua_State* L_ = nullptr;
  std::string path_, dir_;
  BrainContext context_;
  ActionSink* sink_ = nullptr;
  int budget_ = 0;
  std::map<std::string, uint64_t> prof_fn_;
  uint64_t prof_samples_ = 0, prof_ticks0_ = 0;
  uint64_t heard_seq_ = 0;   // The last line wb.heard() gave out.
  bool heard_once_ = false;
  std::vector<lua_CFunction> fns_;
  std::vector<const char*> fn_names_;
  std::vector<uint64_t> fn_calls_, fn_us_;
  size_t used_ = 0;
  LuaPool pool_;
  uint32_t revision_ = 0, tell_seq_ = 0;
  static constexpr int kKeptBytes = 256 * 1024;
  std::string kept_compiled_, shared_compiled_;   // The texts the compiled copies in the registry stand for.
  std::vector<ObsItem> items_;             // What wb.items last showed; its tables are in the registry.
  std::vector<uint32_t> items_also_;
  HeldList held_;
  std::string kept_text_;
  bool kept_dirty_ = false;
  std::chrono::steady_clock::time_point kept_written_{};
  static constexpr int kSharedBytes = 8 * 1024;
  std::string shared_text_;
  struct Post {
    std::string text;
    Disk::Failed failed;               // Set when the disk did not take it.
  };
  std::map<std::string, Post> posted_;   // Our last post on each board.
  bool shared_dirty_ = false;
  std::chrono::steady_clock::time_point shared_written_{};
  std::string source_sha1_ = "none", last_error_;
  PolicyFiles files_;                             // Every file's text as of the last load.
  std::map<std::string, std::string> included_;   // Module name to the hash of the file it came from.
  uint64_t sources_ = 0;
  uint32_t at_map_ = 0;                   // Where we were at the latest observation.
  float at_x_ = 0, at_y_ = 0;
  std::vector<std::string> party_names_;  // As of the latest observation.
  uint64_t ticks_ = 0, errors_ = 0, last_us_ = 0, max_us_ = 0, total_us_ = 0;
  size_t beyond_last_ = 0, beyond_max_ = 0;   // Units given to Lua after the slots.
  uint64_t beyond_total_ = 0;
};

}  // namespace

std::unique_ptr<Brain> make_lua_brain(const std::string& path, const BrainContext& context,
                                      std::string* error) {
  if (FILE* f = fopen(path.c_str(), "rb")) {
    fclose(f);
  } else {
    *error = "cannot read " + path;
    return nullptr;
  }
  return std::make_unique<LuaBrain>(path, context);
}

}  // namespace wb
