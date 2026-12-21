#include "brain/senses.h"

#include <algorithm>
#include <cstring>
#include <string_view>

#include "game/update_fields.h"

namespace wb {

using namespace brain;

// One button per spell name: the highest rank known and, between two of one
// rank, the one that costs something, else the lower id. The same choice
// class.lua makes, so a recording names the spells the policies press.
void SenseBuilder::refresh(const Caster& caster, const SpellData& spells) {
  uint64_t sum = 0;
  for (uint32_t id : caster.known()) sum += uint64_t{id} * 0x9e3779b97f4a7c15ull;
  if (sum == book_sum_ && caster.known().size() == book_size_) return;
  book_sum_ = sum, book_size_ = caster.known().size();
  std::unordered_map<std::string_view, SpellInfo> best;
  for (uint32_t id : caster.known()) {
    SpellInfo info;
    if (!spells.find(id, &info) || info.passive) continue;
    auto [it, fresh] = best.emplace(info.name, info);
    if (fresh) continue;
    const SpellInfo& have = it->second;
    bool pays = info.cost + info.cost_percent > 0, paid = have.cost + have.cost_percent > 0;
    if (info.level != have.level ? info.level > have.level : pays != paid ? pays : id < have.id) it->second = info;
  }
  buttons_.clear();
  for (const auto& [name, s] : best) {
    Button b;
    b.id = s.id, b.cost = s.cost, b.cost_percent = s.cost_percent, b.power_type = s.power_type;
    b.cast_ms = static_cast<uint16_t>(std::min(s.cast_time_ms, 65535u));
    b.range = static_cast<uint8_t>(std::clamp(std::max(s.range_max, s.range_max_friend), 0.0f, 255.0f));
    buttons_.push_back(b);
  }
  std::sort(buttons_.begin(), buttons_.end(), [](const Button& a, const Button& b) { return a.id < b.id; });
}

void SenseBuilder::build(const Inputs& in, const Observation& o, uint64_t now_ms, Senses* out) {
  memset(out, 0, sizeof(*out));
  Senses& s = *out;
  s.magic = kSensesMagic;
  s.version = kSensesVersion;
  s.size = sizeof(Senses);
  s.combo_target = in.combo_target;
  s.combo_points = in.combo_points;
  if (const Entity* me = in.world->find(in.self)) {
    s.channel_spell = me->u32(field::UNIT_CHANNEL_SPELL);
    s.mounted = me->u32(field::UNIT_MOUNT_DISPLAY_ID) != 0;
    s.pet = me->u64(field::UNIT_SUMMON);
  }

  for (const Press& p : in.caster->presses()) {
    if (!p.spell) continue;
    Past& past = past_[p.spell];
    past.press_ms = std::max(past.press_ms, p.pressed_ms);
    if (p.stage == Press::Stage::launched) past.launch_ms = std::max(past.launch_ms, p.resolved_ms);
    if (p.stage == Press::Stage::failed && p.resolved_ms >= past.fail_ms)
      past.fail_ms = p.resolved_ms, past.fail_reason = p.fail_reason;
  }
  if (in.spells) {
    refresh(*in.caster, *in.spells);
    auto since = [&](uint64_t at) { return at ? static_cast<float>(now_ms - at) / 1000.0f : -1.0f; };
    s.spell_count = static_cast<uint8_t>(std::min<size_t>(buttons_.size(), 255));
    for (size_t i = 0; i < buttons_.size() && i < kSpellSlots; ++i) {
      const Button& b = buttons_[i];
      ObsSpell& q = s.spells[i];
      q.spell = b.id;
      q.cooldown_s = static_cast<float>(in.caster->cooldown_left(b.id, now_ms)) / 1000.0f;
      auto it = past_.find(b.id);
      Past past = it == past_.end() ? Past{} : it->second;
      q.since_press_s = since(past.press_ms), q.since_launch_s = since(past.launch_ms);
      q.since_fail_s = since(past.fail_ms), q.fail_reason = past.fail_reason;
      q.cost = b.cost + b.cost_percent * o.base_mana / 100;
      q.cast_ms = b.cast_ms, q.range = b.range, q.power_type = b.power_type;
    }
  }

  for (int i = 0; i < o.unit_count && i < kUnitSlots; ++i) {
    const Entity* e = in.world->find(o.units[i].guid);
    if (!e) continue;
    int n = 0;
    for (int pass = 0; pass < 3 && n < kFullAuraSlots; ++pass)
      for (const Aura& a : e->auras) {
        int rank = a.caster == in.self ? 0 : a.harmful() ? 1 : 2;
        if (rank != pass || n == kFullAuraSlots) continue;
        ObsAura& q = s.unit_auras[i][n++];
        q.spell = a.spell;
        q.remaining_s = !a.expires_ms ? -1.0f
                        : a.expires_ms > now_ms ? static_cast<float>(a.expires_ms - now_ms) / 1000.0f : 0.0f;
        q.stacks = a.stacks, q.harmful = a.harmful(), q.mine = rank == 0;
      }
  }

  if (in.world_states) {
    // The lowest ids when there are more than fit, so a slot keeps its meaning.
    std::vector<std::pair<uint32_t, int32_t>> all(in.world_states->begin(), in.world_states->end());
    std::sort(all.begin(), all.end());
    s.state_count = static_cast<uint8_t>(std::min<size_t>(all.size(), 255));
    for (size_t i = 0; i < all.size() && i < kStateSlots; ++i) s.states[i] = {all[i].first, all[i].second};
  }
}

}  // namespace wb
