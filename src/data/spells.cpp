#include "data/spells.h"

#include <cmath>

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstring>
#include <map>
#include <memory>

#include "base/log.h"

namespace wb {
namespace {

uint32_t u32_at(const uint8_t* record, uint32_t field) {
  uint32_t v;
  memcpy(&v, record + size_t{field} * 4, 4);
  return v;
}
float f32_at(const uint8_t* record, uint32_t field) {
  float v;
  memcpy(&v, record + size_t{field} * 4, 4);
  return v;
}

// Spell.dbc, 3.3.5a (build 12340).
constexpr uint32_t kCastTimeIndex = 28, kRecovery = 29, kCategoryRecovery = 30, kPowerType = 41,
                   kCost = 42, kRangeIndex = 46, kName = 136, kRank = 153, kCostPercent = 204,
                   kSpellFields = 234, kEffect = 71, kEffectMisc = 110;

}  // namespace

bool SpellData::map(const std::string& path, uint32_t min_fields, Table* out) {
  int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return false;
  struct stat st {};
  bool ok = fstat(fd, &st) == 0 && st.st_size >= 20;
  void* base = ok ? mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_SHARED, fd, 0) : MAP_FAILED;
  close(fd);
  if (base == MAP_FAILED) return false;
  // Lookups are scattered single records: do not read around them.
  madvise(base, static_cast<size_t>(st.st_size), MADV_RANDOM);
  Table t;
  t.base = static_cast<const uint8_t*>(base);
  t.size = static_cast<size_t>(st.st_size);
  memcpy(&t.records, t.base + 4, 4);
  memcpy(&t.fields, t.base + 8, 4);
  memcpy(&t.record_size, t.base + 12, 4);
  memcpy(&t.string_size, t.base + 16, 4);
  if (memcmp(t.base, "WDBC", 4) != 0 || t.fields < min_fields || t.record_size != t.fields * 4 ||
      20 + uint64_t{t.records} * t.record_size + t.string_size != t.size) {
    munmap(base, t.size);
    return false;
  }
  // Records are sorted by id in every client file seen. Check a sample
  // rather than all of them, so opening the file does not fault in all of it.
  t.sorted = true;
  uint32_t step = t.records > 4096 ? t.records / 512 : 1;
  for (uint32_t i = step; i < t.records && t.sorted; i += step)
    t.sorted = u32_at(t.record(i - step), 0) < u32_at(t.record(i), 0);
  *out = t;
  return true;
}

const uint8_t* SpellData::Table::find(uint32_t id) const {
  if (!sorted) {
    for (uint32_t i = 0; i < records; ++i)
      if (u32_at(record(i), 0) == id) return record(i);
    return nullptr;
  }
  uint32_t lo = 0, hi = records;
  while (lo < hi) {
    uint32_t mid = lo + (hi - lo) / 2;
    uint32_t at = u32_at(record(mid), 0);
    if (at == id) return record(mid);
    if (at < id) lo = mid + 1;
    else hi = mid;
  }
  return nullptr;
}

std::string_view SpellData::Table::string(uint32_t offset) const {
  if (offset >= string_size) return {};
  const char* start = reinterpret_cast<const char*>(base + 20 + size_t{records} * record_size + offset);
  return {start, strnlen(start, string_size - offset)};
}

SpellData::SpellData(const std::string& dir) {
  if (!map(dir + "/Spell.dbc", kSpellFields, &spell_)) return;
  map(dir + "/SpellCastTimes.dbc", 2, &cast_times_);
  map(dir + "/SpellRange.dbc", 5, &ranges_);
  map(dir + "/SpellRadius.dbc", 2, &radii_);
  map(dir + "/SpellDuration.dbc", 2, &durations_);
  map(dir + "/Map.dbc", 3, &maps_);
  map(dir + "/Lock.dbc", 33, &locks_);
  map(dir + "/ItemExtendedCost.dbc", 16, &special_costs_);
  map(dir + "/BankBagSlotPrices.dbc", 2, &bank_places_);
  map(dir + "/AreaTrigger.dbc", 10, &areas_);
  map(dir + "/FactionTemplate.dbc", 14, &factions_);
  map(dir + "/Talent.dbc", 19, &talents_);
  map(dir + "/TalentTab.dbc", 23, &talent_tabs_);
  map(dir + "/SkillLine.dbc", 4, &skill_lines_);
  map(dir + "/SpellFocusObject.dbc", 2, &places_);
  map(dir + "/TotemCategory.dbc", 20, &tools_);
  if (map(dir + "/SkillLineAbility.dbc", 12, &skill_abilities_))
    for (uint32_t i = 0; i < skill_abilities_.records; ++i) ability_of_.emplace(u32_at(skill_abilities_.record(i), 2), i);
}

SpellData::~SpellData() {
  for (Table* t : {&maps_, &special_costs_, &bank_places_, &spell_, &cast_times_, &ranges_, &radii_, &durations_, &locks_, &areas_, &factions_})
    if (t->base) munmap(const_cast<uint8_t*>(t->base), t->size);
}

bool SpellData::special_cost(uint32_t id, SpecialCost* out) const {
  const uint8_t* r = special_costs_.records ? special_costs_.find(id) : nullptr;
  if (!r) return false;
  SpecialCost c;
  c.honor = u32_at(r, 1), c.arena = u32_at(r, 2);
  for (int i = 0; i < 5; ++i) c.item[i] = u32_at(r, 4 + i), c.count[i] = u32_at(r, 9 + i);
  c.rating = u32_at(r, 14);
  *out = c;
  return true;
}

bool SpellData::bank_place_price(uint32_t nth, uint32_t* copper) const {
  const uint8_t* r = bank_places_.records ? bank_places_.find(nth) : nullptr;
  if (r) *copper = u32_at(r, 1);
  return r != nullptr;
}

bool SpellData::find(uint32_t id, SpellInfo* out) const {
  const uint8_t* r = spell_.records ? spell_.find(id) : nullptr;
  if (!r) return false;
  SpellInfo s;
  s.id = id;
  s.name = spell_.string(u32_at(r, kName));
  s.rank = spell_.string(u32_at(r, kRank));
  s.power_type = static_cast<uint8_t>(u32_at(r, kPowerType));
  s.cost = u32_at(r, kCost);
  s.cost_percent = u32_at(r, kCostPercent);
  uint32_t own = u32_at(r, kRecovery), category = u32_at(r, kCategoryRecovery);
  s.cooldown_ms = own > category ? own : category;
  if (const uint8_t* t = cast_times_.records ? cast_times_.find(u32_at(r, kCastTimeIndex)) : nullptr) {
    auto base = static_cast<int32_t>(u32_at(t, 1));
    s.cast_time_ms = base > 0 ? static_cast<uint32_t>(base) : 0;
  }
  if (const uint8_t* t = ranges_.records ? ranges_.find(u32_at(r, kRangeIndex)) : nullptr) {
    s.range_min = f32_at(t, 1);
    s.range_max = f32_at(t, 3);
    s.range_max_friend = f32_at(t, 4);
  }
  for (uint32_t i = 0; i < 3; ++i) {
    s.effect[i] = u32_at(r, kEffect + i);
    s.effect_misc[i] = u32_at(r, kEffectMisc + i);
    if (s.effect[i] == 28 && u32_at(r, 113 + i) == 41) s.companion = true;
    s.aura[i] = u32_at(r, 95 + i);
    s.target[i] = u32_at(r, 86 + i);
  }
  s.passive = (u32_at(r, 4) & 0x40) != 0;
  s.level = u32_at(r, 39);
  s.dispel = u32_at(r, 2);
  s.mechanic = u32_at(r, 3);
  // The aura states the spell asks for, from Spell.dbc columns 20-23 (0: none).
  s.caster_aura_state = u32_at(r, 20);
  s.target_aura_state = u32_at(r, 21);
  s.caster_aura_state_not = u32_at(r, 22);
  s.target_aura_state_not = u32_at(r, 23);
  s.school = u32_at(r, 225);
  s.prevention = u32_at(r, 214);
  s.gcd_ms = u32_at(r, 206);
  s.item_class = static_cast<int32_t>(u32_at(r, 68));
  s.item_kinds = u32_at(r, 69);
  if (const uint8_t* t = durations_.records ? durations_.find(u32_at(r, 40)) : nullptr) {
    auto ms = static_cast<int32_t>(u32_at(t, 1));
    s.duration_ms = ms > 0 ? static_cast<uint32_t>(ms) : 0;
  }
  for (uint32_t i = 0; i < 3; ++i) {
    s.points[i] = static_cast<int32_t>(u32_at(r, 80 + i)) + 1;
    auto sides = static_cast<int32_t>(u32_at(r, 74 + i));
    s.spread[i] = sides > 1 ? sides - 1 : 0;
    if (const uint8_t* t = radii_.records ? radii_.find(u32_at(r, 92 + i)) : nullptr) s.radius[i] = f32_at(t, 1);
    s.period_ms[i] = u32_at(r, 98 + i);
    s.triggers[i] = u32_at(r, 116 + i);
  }
  *out = s;
  return true;
}

bool SpellData::hostile(uint32_t mine, uint32_t theirs) const {
  if (!factions_.records || !mine || !theirs) return false;
  const uint8_t* a = factions_.find(mine);
  const uint8_t* b = factions_.find(theirs);
  if (!a || !b) return false;
  // Fields: id, faction, flags, our mask, friend mask, enemy mask, 4 enemies, 4 friends.
  uint32_t their_faction = u32_at(b, 1);
  if (their_faction) {
    for (uint32_t i = 0; i < 4; ++i)
      if (u32_at(a, 6 + i) == their_faction) return true;
    for (uint32_t i = 0; i < 4; ++i)
      if (u32_at(a, 10 + i) == their_faction) return false;
  }
  return (u32_at(a, 5) & u32_at(b, 3)) != 0;
}

bool SpellData::friendly(uint32_t mine, uint32_t theirs) const {
  if (!factions_.records || !mine || !theirs) return false;
  const uint8_t* a = factions_.find(mine);
  const uint8_t* b = factions_.find(theirs);
  if (!a || !b) return false;
  uint32_t their_faction = u32_at(b, 1);
  if (their_faction) {
    for (uint32_t i = 0; i < 4; ++i)
      if (u32_at(a, 6 + i) == their_faction) return false;
    for (uint32_t i = 0; i < 4; ++i)
      if (u32_at(a, 10 + i) == their_faction) return true;
  }
  return (u32_at(a, 4) & u32_at(b, 3)) != 0 || (u32_at(a, 3) & u32_at(b, 4)) != 0;
}

bool AreaTrigger::contains(float px, float py, float pz) const {
  float dx = px - x, dy = py - y, dz = pz - z;
  if (radius > 0) return dx * dx + dy * dy + dz * dz <= radius * radius;
  float c = std::cos(-box_o), s = std::sin(-box_o);
  float lx = dx * c - dy * s, ly = dx * s + dy * c;
  return std::fabs(lx) <= box_x / 2 && std::fabs(ly) <= box_y / 2 && std::fabs(dz) <= box_z / 2;
}

std::vector<AreaTrigger> SpellData::area_triggers(uint32_t map) const {
  std::vector<AreaTrigger> out;
  for (uint32_t i = 0; i < areas_.records; ++i) {
    const uint8_t* r = areas_.record(i);
    if (u32_at(r, 1) != map) continue;
    AreaTrigger t;
    t.id = u32_at(r, 0);
    float f[8];
    std::memcpy(f, r + 8, sizeof(f));
    t.x = f[0], t.y = f[1], t.z = f[2], t.radius = f[3], t.box_x = f[4], t.box_y = f[5], t.box_z = f[6], t.box_o = f[7];
    out.push_back(t);
  }
  return out;
}

bool SpellData::skill(uint32_t id, std::string* name, uint32_t* category) const {
  const uint8_t* r = skill_lines_.records ? skill_lines_.find(id) : nullptr;
  if (!r) return false;
  *category = u32_at(r, 1);
  *name = skill_lines_.string(u32_at(r, 3));
  return true;
}

bool SpellData::recipe(uint32_t spell, Recipe* out) const {
  auto it = ability_of_.find(spell);
  const uint8_t* s = spell_.records ? spell_.find(spell) : nullptr;
  if (it == ability_of_.end() || !s) return false;
  const uint8_t* a = skill_abilities_.record(it->second);
  Recipe r;
  r.skill = u32_at(a, 1), r.grey = u32_at(a, 10), r.yellow = u32_at(a, 11);
  bool uses = false;
  for (uint32_t i = 0; i < 8; ++i) {
    r.reagent[i] = u32_at(s, 52 + i), r.count[i] = u32_at(s, 60 + i);
    if (r.reagent[i] && static_cast<int32_t>(r.reagent[i]) > 0) uses = true; else r.reagent[i] = r.count[i] = 0;
  }
  r.place = u32_at(s, 18);
  for (uint32_t i = 0; i < 2; ++i) r.tool_item[i] = u32_at(s, 50 + i), r.tool[i] = u32_at(s, 222 + i);
  for (uint32_t i = 0; i < 3 && !r.makes; ++i) r.makes = u32_at(s, 107 + i);
  if (!uses && !r.makes) return false;
  *out = r;
  return true;
}

std::string SpellData::place_name(uint32_t place) const {
  const uint8_t* r = places_.records ? places_.find(place) : nullptr;
  return r ? std::string(places_.string(u32_at(r, 1))) : "";
}

std::string SpellData::tool_name(uint32_t kind) const {
  const uint8_t* r = tools_.records ? tools_.find(kind) : nullptr;
  return r ? std::string(tools_.string(u32_at(r, 1))) : "";
}

// As the server compares them: the same family (field 18), and every bit asked for (field 19).
std::vector<uint32_t> SpellData::serves_as(uint32_t kind) const {
  std::vector<uint32_t> out;
  const uint8_t* own = kind && tools_.records ? tools_.find(kind) : nullptr;
  if (!own) return out;
  for (uint32_t i = 0; i < tools_.records; ++i) {
    const uint8_t* r = tools_.record(i);
    uint32_t asked = u32_at(r, 19);
    if (u32_at(r, 18) == u32_at(own, 18) && (u32_at(own, 19) & asked) == asked) out.push_back(u32_at(r, 0));
  }
  return out;
}

bool SpellData::lock_accepts(uint32_t lock_id, uint32_t lock_type) const {
  const uint8_t* r = locks_.records ? locks_.find(lock_id) : nullptr;
  if (!r || !lock_type) return false;
  for (uint32_t i = 0; i < 8; ++i)  // Row kind 2: opened by a lock-type skill.
    if (u32_at(r, 1 + i) == 2 && u32_at(r, 9 + i) == lock_type) return true;
  return false;
}

bool SpellData::lock_ways(uint32_t lock_id, LockWay out[8], uint32_t* count) const {
  const uint8_t* r = locks_.records ? locks_.find(lock_id) : nullptr;
  *count = 0;
  if (!r) return false;
  for (uint32_t i = 0; i < 8; ++i) {
    uint32_t kind = u32_at(r, 1 + i);
    if (kind != 1 && kind != 2) continue;
    out[(*count)++] = LockWay{kind, u32_at(r, 9 + i), u32_at(r, 17 + i)};
  }
  return true;
}

std::string SpellData::label(uint32_t id) const {
  SpellInfo s;
  if (!find(id, &s)) return "";
  std::string out(s.name);
  if (!s.rank.empty()) out += " (" + std::string(s.rank) + ")";
  return out;
}

const SpellData* spell_data(const std::string& dir) {
  if (dir.empty()) return nullptr;
  static std::map<std::string, std::unique_ptr<SpellData>> loaded;
  auto it = loaded.find(dir);
  if (it == loaded.end()) {
    it = loaded.emplace(dir, std::make_unique<SpellData>(dir)).first;
    if (it->second->ok()) WB_INFO("data", "%zu spells from %s", it->second->count(), dir.c_str());
    else WB_WARN("data", "no usable Spell.dbc in %s", dir.c_str());
  }
  return it->second->ok() ? it->second.get() : nullptr;
}

std::vector<TalentInfo> SpellData::talents(uint32_t class_id) const {
  std::vector<TalentInfo> out;
  if (class_id == 0 || class_id > 31) return out;
  for (uint32_t t = 0; t < talent_tabs_.records; ++t) {
    const uint8_t* tab = talent_tabs_.record(t);
    if (!(u32_at(tab, 20) & (1u << (class_id - 1))) || u32_at(tab, 21) != 0) continue;  // Other classes; pets.
    for (uint32_t i = 0; i < talents_.records; ++i) {
      const uint8_t* r = talents_.record(i);
      if (u32_at(r, 1) != u32_at(tab, 0)) continue;
      TalentInfo info;
      info.id = u32_at(r, 0);
      info.tab = static_cast<uint8_t>(u32_at(tab, 22) + 1);
      info.tab_name = talent_tabs_.string(u32_at(tab, 1));
      info.row = static_cast<uint8_t>(u32_at(r, 2));
      info.col = static_cast<uint8_t>(u32_at(r, 3));
      for (uint32_t k = 0; k < 9; ++k) {
        info.rank_spell[k] = u32_at(r, 4 + k);
        if (info.rank_spell[k]) info.max_rank = static_cast<uint8_t>(k + 1);
      }
      info.needs = u32_at(r, 13);
      if (info.needs) info.requires_ranks = static_cast<uint8_t>(u32_at(r, 16) + 1);
      if (info.max_rank) out.push_back(info);
    }
  }
  // Two talents in the client data name a prerequisite that does not exist;
  // the server ignores those, and so do we.
  for (TalentInfo& t : out) {
    if (!t.needs) continue;
    bool found = false;
    for (const TalentInfo& o : out) found = found || o.id == t.needs;
    if (!found) t.needs = 0, t.requires_ranks = 0;
  }
  return out;
}

int SpellData::map_kind(uint32_t map) const {
  const uint8_t* r = maps_.records ? maps_.find(map) : nullptr;
  return r ? static_cast<int>(u32_at(r, 2)) : -1;
}

}  // namespace wb
