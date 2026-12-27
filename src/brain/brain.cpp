#include "brain/brain.h"

#include <algorithm>
#include "game/items.h"
#include "game/names.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>

#include "base/log.h"
#include "brain/lua_brain.h"
#include "game/update_fields.h"

namespace wb {
namespace {

using namespace brain;

float seconds_left(uint64_t until_ms, uint64_t now_ms) {
  return until_ms > now_ms ? static_cast<float>(until_ms - now_ms) / 1000.0f : 0.0f;
}

void fill_auras(const Entity& e, uint64_t self, uint64_t now_ms, ObsAura* out, int slots) {
  int n = 0;
  for (const Aura& a : e.auras) {
    if (n == slots) break;
    ObsAura& o = out[n++];
    o.spell = a.spell;
    o.remaining_s = a.expires_ms ? seconds_left(a.expires_ms, now_ms) : -1.0f;
    o.stacks = a.stacks;
    o.harmful = a.harmful();
    o.mine = a.caster == self;
  }
}

float wrap_angle(float a) {
  const float pi = 3.14159265f;
  while (a > pi) a -= 2 * pi;
  while (a <= -pi) a += 2 * pi;
  return a;
}

// Sends each observation to an inference service and applies whatever
// actions it sends back, whenever they arrive. One service can serve any
// number of characters from one socket and batch them as it likes. The
// character never waits: a slow or absent service costs it nothing but
// decisions.
class ExternalBrain final : public Brain {
 public:
  ExternalBrain(Bus& bus, std::string path) : bus_(bus), path_(std::move(path)) {}
  const char* kind() const override { return "external"; }

  bool wants_senses() const override { return true; }
  void sense(const Senses& senses) override { memcpy(frame_.data() + sizeof(Observation), &senses, sizeof(senses)); }

  // The Observation, whose own `size` says where it ends, then the Senses.
  void decide(const Observation& observation, ActionSink&) override {
    memcpy(frame_.data(), &observation, sizeof(observation));
    ByteView body = frame_;
    if (bus_.send_to_path(path_, bus::kObservation, 0, static_cast<uint32_t>(observation.tick),
                          observation.guid, body)) {
      ++sent_;
      sent_tick_ = observation.tick;
      sent_ms_ = observation.time_ms;
    } else {
      ++undelivered_;
    }
  }

  bool on_message(const bus::Message& message, ActionSink& sink) override {
    if (message.kind != bus::kActions) return false;
    // Only the configured service may drive this body.
    if (message.from != path_) {
      ++rejected_;
      return true;
    }
    ActionsHeader header;
    if (message.body.size() < sizeof(header)) return ++malformed_, true;
    memcpy(&header, message.body.data(), sizeof(header));
    if (header.magic != kActionsMagic || header.version != kVersion ||
        message.body.size() != sizeof(header) + size_t{header.count} * sizeof(Action))
      return ++malformed_, true;
    ++replies_;
    if (header.tick == sent_tick_) last_round_trip_ms_ = Loop::clock_ms() - sent_ms_;
    for (uint16_t i = 0; i < header.count; ++i) {
      Action action;
      memcpy(&action, message.body.data() + sizeof(header) + i * sizeof(Action), sizeof(action));
      sink.act(action);
      ++actions_;
    }
    return true;
  }

  std::string status() const override {
    return strf("service=%s\nobservations_sent=%llu\nundelivered=%llu\nreplies=%llu\nactions=%llu\n"
                "malformed=%llu\nrejected_senders=%llu\nlast_round_trip_ms=%llu\n",
                path_.c_str(), static_cast<unsigned long long>(sent_),
                static_cast<unsigned long long>(undelivered_),
                static_cast<unsigned long long>(replies_), static_cast<unsigned long long>(actions_),
                static_cast<unsigned long long>(malformed_),
                static_cast<unsigned long long>(rejected_),
                static_cast<unsigned long long>(last_round_trip_ms_));
  }

 private:
  Bus& bus_;
  std::string path_;
  Bytes frame_ = Bytes(sizeof(Observation) + sizeof(Senses), 0);
  uint64_t sent_ = 0, undelivered_ = 0, replies_ = 0, actions_ = 0, malformed_ = 0, rejected_ = 0;
  uint64_t sent_tick_ = 0, sent_ms_ = 0, last_round_trip_ms_ = 0;
};

}  // namespace

void fill_item(brain::ObsItem& it, const HeldItem& h) {
  it = {};
  it.guid = h.guid;
  it.entry = h.entry;
  it.count = static_cast<uint16_t>(h.count > 0xffff ? 0xffff : h.count);
  it.bag = h.bag;
  it.slot = h.slot;
  it.worn = h.worn();
  it.damaged = h.durability < h.max_durability;
  it.durability = static_cast<uint8_t>(h.durability > 255 ? 255 : h.durability);
  it.max_durability = static_cast<uint8_t>(h.max_durability > 255 ? 255 : h.max_durability);
  if (const ItemName* info = Names::get().item(h.entry)) {
    it.quality = static_cast<uint8_t>(info->quality);
    if (info->complete) {
      it.known = 1;
      it.sell_price = info->sell_price;
      it.use_spell = info->use_spell;
      it.inventory_type = static_cast<uint8_t>(info->inventory_type);
      it.required_level = static_cast<uint8_t>(info->required_level);
    }
  }
}


std::unique_ptr<Brain> make_brain(const std::string& spec, const BrainContext& context,
                                  std::string* error) {
  error->clear();
  if (spec.empty() || spec == "none") return nullptr;
  const std::string external = "external:";
  if (spec.compare(0, external.size(), external) == 0 && spec.size() > external.size())
    return std::make_unique<ExternalBrain>(*context.bus, spec.substr(external.size()));
  if (spec.compare(0, 4, "lua:") == 0 && spec.size() > 4)
    return make_lua_brain(spec.substr(4), context, error);
  *error = "unknown brain '" + spec + "' (use none, lua:<script path> or external:<socket path>)";
  return nullptr;
}

void build_observation(const SelfView& self, const World& world, Caster& caster, Mover& mover,
                       const Party& party, const std::vector<uint32_t>& bar, uint64_t tick, uint64_t now_ms,
                       Observation* out, Looter* looter, const SpellData* spells, Errands* errands,
                       std::vector<brain::ObsUnit>* beyond) {
  memset(out, 0, sizeof(*out));
  Observation& o = *out;
  o.magic = kObservationMagic;
  o.version = kVersion;
  o.size = sizeof(Observation);
  o.map = self.map;
  o.tick = tick;
  o.time_ms = now_ms;
  o.guid = self.guid;
  o.attack_target = self.attack_target;
  Vec3 at = mover.position();
  o.x = at.x, o.y = at.y, o.z = at.z;
  o.orientation = mover.orientation();
  o.level = self.level, o.unit_class = self.unit_class, o.race = self.race;
  o.moving = mover.moving();
  o.attacking = self.attacking;
  o.rooted = mover.rooted() || mover.held();   // Held (feared, charmed, being moved) counts: we cannot walk.
  o.move_remaining_yd = mover.moving() ? mover.remaining_yards() : 0;
  o.run_speed = mover.speed(kRun);
  if (const Entity* me = world.find(self.guid)) {
    o.health = me->health(), o.max_health = me->max_health();
    o.power_type = me->power_type();
    o.power = me->power(o.power_type), o.max_power = me->max_power(o.power_type);
    o.in_combat = me->in_combat();
    o.money = me->u32(field::PLAYER_COINAGE);
    o.base_mana = me->u32(field::UNIT_BASE_MANA);
    o.level = static_cast<uint8_t>(me->level());
    o.dead = me->dead();
    if (me->casting_spell && me->casting_until_ms > now_ms) {
      o.casting_spell = me->casting_spell;
      o.cast_remaining_s = seconds_left(me->casting_until_ms, now_ms);
    }
    fill_auras(*me, self.guid, now_ms, o.auras, kSelfAuraSlots);
  }

  for (size_t i = 0; i < bar.size() && i < static_cast<size_t>(kBarSlots); ++i) {
    o.bar[i].spell = bar[i];
    o.bar[i].known = caster.knows(bar[i]);
    o.bar[i].cooldown_s = static_cast<float>(caster.cooldown_left(bar[i], now_ms)) / 1000.0f;
    SpellInfo info;
    if (spells && spells->find(bar[i], &info)) {
      o.bar[i].has_data = 1;
      o.bar[i].power_type = info.power_type;
      o.bar[i].cost = info.cost_for(o.base_mana);
      o.bar[i].cast_time_s = static_cast<float>(info.cast_time_ms) / 1000.0f;
      o.bar[i].range = info.range_max;
      o.bar[i].range_friend = info.range_max_friend;
    }
  }

  if (looter) {
    looter->expire(now_ms);
    if (const LootAttempt* a = looter->last()) {
      o.loot.guid = a->guid;
      o.loot.id = static_cast<uint32_t>(a->id);
      o.loot.gold = a->gold;
      o.loot.age_s = static_cast<float>(now_ms - a->started_ms) / 1000.0f;
      o.loot.stage = static_cast<uint8_t>(a->stage);
      o.loot.items_taken = static_cast<uint8_t>(a->taken());
      o.loot.items_left = static_cast<uint8_t>(a->items.size() - a->taken());
      o.loot.error = a->error;
    }
  }

  // What is held, worn items first.
  Holdings held = holdings(world, self.guid);
  o.item_count = static_cast<uint8_t>(held.items.size() > 255 ? 255 : held.items.size());
  o.free_slots = static_cast<uint8_t>(held.free_slots > 255 ? 255 : held.free_slots);
  int item_slot = 0;
  for (int pass = 0; pass < 2; ++pass)
    for (const HeldItem& h : held.items) {
      if (h.worn() != (pass == 0) || item_slot == kItemSlots) continue;
      fill_item(o.items[item_slot++], h);
    }

  // Game objects in reach of a walk: the ones the server marks first.
  struct Thing { const Entity* e; float d; bool marked; };
  std::vector<Thing> things;
  for (const Entity& e : world.entities()) {
    if (e.type != ObjectType::gameobject || !e.has_position) continue;
    Vec3 p = e.position_at(now_ms);
    float d = std::hypot(p.x - o.x, p.y - o.y);
    if (d > 80) continue;
    things.push_back({&e, d, (e.u32(field::GAMEOBJECT_DYNAMIC) & 0x9) != 0});
  }
  std::sort(things.begin(), things.end(), [](const Thing& a, const Thing& b) {
    return a.marked != b.marked ? a.marked : a.d < b.d;
  });
  for (size_t i = 0; i < things.size() && i < kObjectSlots; ++i) {
    const Entity& e = *things[i].e;
    ObsObject& g = o.objects[i];
    Vec3 p = e.position_at(now_ms);
    g.guid = e.guid;
    g.entry = e.entry();
    g.x = p.x, g.y = p.y, g.z = p.z;
    g.distance = things[i].d;
    uint32_t bytes = e.u32(field::GAMEOBJECT_BYTES_1);
    g.ready = (bytes & 0xff) == 1;
    g.type = static_cast<uint8_t>(bytes >> 8);
    g.marked = things[i].marked;
    g.flags = static_cast<uint8_t>(e.u32(field::GAMEOBJECT_FLAGS));
  }

  // The quest log, with each objective's progress.
  std::vector<LoggedQuest> log = quest_log(world, self.guid);
  o.quest_count = static_cast<uint8_t>(log.size());
  for (size_t i = 0; i < log.size() && i < kQuestSlots; ++i) {
    ObsQuest& q = o.quests[i];
    q.id = log[i].id;
    q.complete = log[i].complete;
    q.failed = log[i].failed;
    const QuestInfo* info = Names::get().quest(log[i].id);
    if (!info) continue;
    q.known = 1;
    for (size_t n = 0; n < info->needs.size() && n < kObjectiveSlots; ++n) {
      const QuestObjective& need = info->needs[n];
      ObsObjective& obj = q.objectives[n];
      obj.kind = need.kind;
      obj.target = need.target;
      obj.need = static_cast<uint16_t>(need.count);
      uint32_t have = need.kind == QuestObjective::item ? held.count_of(need.target) : log[i].counts[need.log_index];
      obj.have = static_cast<uint16_t>(have > 0xffff ? 0xffff : have);
    }
  }

  if (errands) {
    int slot = 0;
    for (const BgSlot& b : errands->bg_slots()) {
      ObsBattlefield& f = o.battlefields[slot++];
      if (b.status == BgSlot::Status::none) continue;
      f.type = b.type, f.map = b.map, f.status = static_cast<uint8_t>(b.status), f.team = b.team;
      // The server's figure, moved on by how long ago it gave it.
      uint32_t passed = static_cast<uint32_t>(now_ms - b.since_ms);
      f.time_ms = b.status == BgSlot::Status::invited ? (b.time_ms > passed ? b.time_ms - passed : 0) : b.time_ms + passed;
    }
  }

  if (errands) {
    o.ghost = errands->ghost();
    o.dead = errands->dead();
    if (const Corpse& c = errands->corpse(); c.known) {
      o.corpse.known = 1;
      o.corpse.same_map = c.map == self.map;
      o.corpse.x = c.position.x, o.corpse.y = c.position.y, o.corpse.z = c.position.z;
      o.corpse.distance = std::hypot(c.position.x - o.x, c.position.y - o.y);
      o.corpse.wait_s = c.reclaim_after_ms > now_ms ? static_cast<float>(c.reclaim_after_ms - now_ms) / 1000.0f : 0;
    }
    errands->poll(now_ms);
    int slot = 0;
    for (auto it = errands->errands().rbegin(); it != errands->errands().rend() && slot < kErrandSlots; ++it) {
      ObsErrand& e = o.errands[slot++];
      e.id = static_cast<uint32_t>(it->id);
      e.guid = it->guid;
      e.arg = it->arg;
      e.count = it->count;
      e.code = it->code;
      e.age_s = static_cast<float>(now_ms - it->started_ms) / 1000.0f;
      e.kind = static_cast<uint8_t>(it->kind);
      e.stage = static_cast<uint8_t>(it->stage);
    }
  }

  caster.expire(now_ms);
  int p = 0;
  for (auto it = caster.presses().rbegin(); it != caster.presses().rend() && p < kPressSlots; ++it) {
    ObsPress& op = o.presses[p++];
    op.id = it->id;
    op.spell = it->spell;
    op.tag = it->tag;
    op.age_s = static_cast<float>(now_ms - it->pressed_ms) / 1000.0f;
    op.stage = static_cast<uint8_t>(it->stage);
    op.fail_reason = it->fail_reason;
    op.interrupted = it->interrupted;
    op.miss = it->stage == Press::Stage::launched ? it->miss_kind : 0;
  }

  // Nearest first. Party members always get a slot, at the expense of the
  // farthest strangers.
  const Entity* me_entity = world.find(self.guid);
  uint32_t my_faction = me_entity ? me_entity->u32(field::UNIT_FACTION_TEMPLATE) : 0;
  std::vector<const Entity*> near = world.units_near(at, kViewYards, now_ms);
  near.erase(std::remove_if(near.begin(), near.end(), [&](const Entity* e) { return e->guid == self.guid; }),
             near.end());
  // A party member the world model knows about is observed at any distance.
  for (const PartyMember& member : party.members) {
    const Entity* e = world.find(member.guid);
    if (e && e->has_position && std::find(near.begin(), near.end(), e) == near.end()) near.push_back(e);
  }
  // Free-for-all (an arena in the open world): whoever carries the mark as we do
  // is an enemy, whatever the faction, unless it is of our own group. The living
  // ones come before everybody else: those on us, other players, then pets.
  std::vector<const Entity*> all;   // Everybody near, before the slots are shared out.
  if (beyond) all = near;
  auto marked = [](const Entity* e) { return e && (e->u32(field::UNIT_BYTES_2) & 0x400u) != 0; };
  const bool ffa = marked(me_entity);
  o.corpse.ffa = ffa;
  auto rival = [&](const Entity* e) {
    if (!ffa || !marked(e) || party.find(e->guid)) return false;
    if (e->type == ObjectType::player) return true;
    uint64_t owner = e->u64(field::UNIT_CHARMED_BY);
    if (!owner) owner = e->u64(field::UNIT_SUMMONED_BY);
    if (!owner) owner = e->u64(field::UNIT_CREATED_BY);
    return owner != 0 && owner != self.guid && !party.find(owner);
  };
  std::vector<const Entity*> rivals;
  if (ffa) {
    auto rest = std::stable_partition(near.begin(), near.end(), [&](const Entity* e) { return rival(e) && e->health() > 0; });
    rivals.assign(near.begin(), rest);
    near.erase(near.begin(), rest);
    auto turn = [&](const Entity* e) { return e->type != ObjectType::player ? 2 : e->u64(field::UNIT_TARGET) == self.guid ? 0 : 1; };
    std::stable_sort(rivals.begin(), rivals.end(), [&](const Entity* a, const Entity* b) { return turn(a) < turn(b); });
  }
  const size_t slots = static_cast<size_t>(kUnitSlots) - std::min(rivals.size(), static_cast<size_t>(kUnitSlots));
  if (near.size() > slots ||
      (!near.empty() && distance(at, near.back()->position_at(now_ms)) > kViewYards)) {
    // In a crowd the slots go first to whoever is on us and to enemies (up to
    // two thirds of them), then to our own group (a battleground team is one
    // raid of up to forty, and must not crowd the enemy out), then to creatures
    // that can be dealt with (vendors, spirit guides, quest givers), then to
    // any enemies left over, then to the dead with something to take, to
    // bystanders and to the other dead; each group nearest first.
    // Creatures in a fight with one of us come before nearer ones that are not.
    // Players and their pets keep the old order: a battleground looks as it did.
    auto on_us = [&](const Entity* e) {
      constexpr uint32_t kPlayerControlled = 0x8;
      if (e->type != ObjectType::unit || e->health() == 0 || !e->in_combat() ||
          (e->u32(field::UNIT_FLAGS) & kPlayerControlled))
        return false;
      const uint64_t target = e->u64(field::UNIT_TARGET);
      return target != 0 && (target == self.guid || party.find(target));
    };
    // What nobody can select (a designer's marker: twenty of them stood about a
    // tank in Shadowfang Keep, and the worg on the hunter was not shown) comes
    // with the bystanders.
    auto rank = [&](const Entity* e) {
      if (e->type == ObjectType::unit && e->health() == 0) {
        // The dead come behind the living: fourteen dead orcs about a tank hid
        // the poison cloud it stood in. Those with something to take come first.
        constexpr uint32_t kLootable = 0x1, kSkinnable = 0x04000000;
        return (e->u32(field::UNIT_DYNAMIC_FLAGS) & kLootable) || (e->u32(field::UNIT_FLAGS) & kSkinnable) ? 4 : 6;
      }
      // One nobody can select but with an aura on it is what a boss lays on the
      // ground; one without is a marker.
      if (e->type == ObjectType::unit && (e->u32(field::UNIT_FLAGS) & 0x02000000)) return e->auras.empty() ? 5 : 3;
      if (on_us(e) || e->u64(field::UNIT_TARGET) == self.guid ||
          (spells && spells->hostile(my_faction, e->u32(field::UNIT_FACTION_TEMPLATE))))
        return 0;
      if (party.find(e->guid)) return 1;
      return e->type == ObjectType::unit && e->u32(field::UNIT_NPC_FLAGS) != 0 ? 2 : 5;
    };
    std::vector<const Entity*> kept, later;
    const size_t enemy_share = slots * 2 / 3;
    // Two slots are held for creatures that offer a service, spirit healers and
    // guides first: a ghost in a forty-strong raid beside a fight must still
    // see the guide that can raise it. `near` is nearest first.
    constexpr uint32_t kSpiritFlags = 0x4000 | 0x8000;
    constexpr size_t kServiceSlots = 2;
    for (int pass = 0; pass < 2; ++pass)
      for (const Entity* e : near) {
        if (kept.size() >= kServiceSlots) break;
        if (rank(e) != 2 || std::find(kept.begin(), kept.end(), e) != kept.end()) continue;
        if (pass == 0 && !(e->u32(field::UNIT_NPC_FLAGS) & kSpiritFlags)) continue;
        kept.push_back(e);
      }
    const size_t held = kept.size();
    for (const Entity* e : near)
      if (rank(e) == 0 && on_us(e)) (kept.size() < enemy_share + held ? kept : later).push_back(e);
    for (const Entity* e : near) {
      if (rank(e) != 0 || on_us(e)) continue;
      (kept.size() < enemy_share + held ? kept : later).push_back(e);
    }
    constexpr int kGroundSlots = 4;   // The nearest four of what lies on the ground.
    for (int wanted = 1; wanted <= 6; ++wanted) {
      int taken = 0;
      for (const Entity* e : near)
        if (rank(e) == wanted && kept.size() < slots && (wanted != 3 || taken < kGroundSlots) &&
            std::find(kept.begin(), kept.end(), e) == kept.end())
          kept.push_back(e), ++taken;
      if (wanted == 3) {
        // Out of a fight what there is to take comes before the enemies left
        // over: Archaedas lay dead among some forty stone figures, and nobody
        // was shown his body. In a fight the living come first, as before.
        if (!o.in_combat)
          for (const Entity* e : near)
            if (rank(e) == 4 && kept.size() < slots && std::find(kept.begin(), kept.end(), e) == kept.end())
              kept.push_back(e);
        for (const Entity* e : later)
          if (kept.size() < slots) kept.push_back(e);
      }
    }
    std::sort(kept.begin(), kept.end(), [&](const Entity* a, const Entity* b) {
      return distance(at, a->position_at(now_ms)) < distance(at, b->position_at(now_ms));
    });
    near = std::move(kept);
  }
  near.insert(near.begin(), rivals.begin(), rivals.end());
  auto fill_unit = [&](ObsUnit& u, const Entity* e) {
    Vec3 pos = e->position_at(now_ms);
    u.guid = e->guid;
    u.target = e->target();
    u.entry = e->type == ObjectType::player ? 0 : e->entry();
    u.health = e->health(), u.max_health = e->max_health();
    u.power_type = e->power_type();
    u.power = e->power(u.power_type), u.max_power = e->max_power(u.power_type);
    u.unit_flags = e->u32(field::UNIT_FLAGS);
    u.npc_flags = e->u32(field::UNIT_NPC_FLAGS);
    u.dynamic_flags = e->u32(field::UNIT_DYNAMIC_FLAGS);
    u.faction = e->u32(field::UNIT_FACTION_TEMPLATE);
    if (e->casting_spell && e->casting_until_ms > now_ms) {
      u.casting_spell = e->casting_spell;
      u.cast_remaining_s = seconds_left(e->casting_until_ms, now_ms);
    }
    u.x = pos.x, u.y = pos.y, u.z = pos.z;
    u.distance = distance(at, pos);
    u.bearing = wrap_angle(std::atan2(pos.y - at.y, pos.x - at.x) - o.orientation);
    u.orientation = e->orientation;
    u.combat_reach = e->f32(field::UNIT_COMBAT_REACH);
    u.level = static_cast<uint8_t>(e->level());
    u.is_player = e->type == ObjectType::player;
    u.moving = e->spline.active(now_ms) || (e->move_flags & 0xff) != 0;
    u.unit_class = e->unit_class();
    u.race = e->race();
    u.targeting_me = u.target == self.guid;
    u.in_party = party.find(e->guid) != nullptr;
    // Hostile by faction, and attackable at all: not flagged non-attackable (0x2, 0x80),
    // immune to players (0x100) or not selectable (0x2000000). A mount on show at a
    // vendor is an enemy faction's creature that nothing can hit (21 Dec 2026, hw).
    u.ffa = marked(e);
    u.hostile = rival(e) || spells && spells->hostile(my_faction, u.faction) &&
                (u.is_player || (u.unit_flags & (0x2u | 0x80u | 0x100u | 0x2000000u)) == 0);
    if (errands) u.quest_status = errands->giver_status(e->guid);
    fill_auras(*e, self.guid, now_ms, u.auras, kUnitAuraSlots);
  };
  int n = 0;
  for (const Entity* e : near) {
    if (n == kUnitSlots) break;
    fill_unit(o.units[n++], e);
  }
  o.unit_count = static_cast<uint16_t>(n);
  // Beyond the slots, for whoever keeps the list (Lua): what can matter, without a limit. (Stratholme, 27 Dec 2026:
  // thirty maggots filled the slots and the packs behind them were not shown; Broodlord's body in a crowd likewise.)
  // Players and peaceful creatures stay out: in a city or a battleground they would be the bulk of it.
  if (beyond) {
    beyond->clear();
    if (all.size() > static_cast<size_t>(n)) {
      auto ours = [&](uint64_t guid) {   // One of us, or a pet of one of us.
        if (!guid) return false;
        if (guid == self.guid || party.find(guid)) return true;
        const Entity* t = world.find(guid);
        if (!t || t->type != ObjectType::unit) return false;
        uint64_t owner = t->u64(field::UNIT_CHARMED_BY);
        if (!owner) owner = t->u64(field::UNIT_SUMMONED_BY);
        if (!owner) owner = t->u64(field::UNIT_CREATED_BY);
        return owner && (owner == self.guid || party.find(owner));
      };
      for (const Entity* e : all) {
        if (e->type != ObjectType::unit) continue;
        bool shown = false;
        for (int i = 0; i < n && !shown; ++i) shown = o.units[i].guid == e->guid;
        if (shown) continue;
        constexpr uint32_t kLootable = 0x1, kTappedByUs = 0x8;
        const uint32_t flags = e->u32(field::UNIT_FLAGS);
        const bool wanted = e->health() == 0
            ? (e->u32(field::UNIT_DYNAMIC_FLAGS) & (kLootable | kTappedByUs)) != 0
            : (e->in_combat() && ours(e->u64(field::UNIT_TARGET))) ||
              (spells && spells->hostile(my_faction, e->u32(field::UNIT_FACTION_TEMPLATE)) &&
               (flags & (0x2u | 0x80u | 0x100u | 0x2000000u)) == 0);
        if (!wanted) continue;
        ObsUnit u{};
        fill_unit(u, e);
        beyond->push_back(u);
      }
    }
  }

  o.party_leader = party.in_group ? party.leader : 0;
  o.is_leader = party.in_group && party.leader == self.guid;
  o.pending_invite = !party.invite_from.empty();
  int members = 0;
  for (const PartyMember& member : party.members) {
    if (members == kPartySlots) break;
    ObsMember& m = o.party[members++];
    m.guid = member.guid;
    m.online = member.online;
    m.is_leader = member.guid == party.leader;
    m.unit_slot = 255;
    snprintf(m.name, sizeof(m.name), "%s", member.name.c_str());
    for (int i = 0; i < n; ++i) {
      if (o.units[i].guid != member.guid) continue;
      const ObsUnit& u = o.units[i];
      m.in_view = 1, m.has_position = 1, m.unit_slot = static_cast<uint8_t>(i);
      m.health = u.health, m.max_health = u.max_health, m.power = u.power, m.max_power = u.max_power;
      m.power_type = u.power_type, m.level = u.level;
      m.x = u.x, m.y = u.y, m.z = u.z, m.distance = u.distance;
      m.dead = u.health == 0;
    }
    if (!m.in_view && member.has_stats) {
      m.health = member.health, m.max_health = member.max_health;
      m.power = member.power, m.max_power = member.max_power;
      m.power_type = member.power_type, m.level = static_cast<uint8_t>(member.level);
      m.dead = member.online && member.max_health && member.health == 0;
      if (member.has_position) {
        m.has_position = 1, m.x = member.x, m.y = member.y;
        m.distance = std::hypot(member.x - at.x, member.y - at.y);
      }
    }
  }
  o.party_count = static_cast<uint8_t>(members);
}

std::string observation_text(const Observation& o) {
  std::string out = strf(
      "tick=%llu map=%u at=%.1f %.1f %.1f facing=%.2f\nhealth=%u/%u power=%u/%u (type %u)\n"
      "moving=%u (%.1f yd left) attacking=%u target=%llx in_combat=%u rooted=%u dead=%u casting=%u\n"
      "money=%u base_mana=%u level=%u items=%u free_slots=%u quests=%u\n",
      static_cast<unsigned long long>(o.tick), o.map, o.x, o.y, o.z, o.orientation, o.health,
      o.max_health, o.power, o.max_power, o.power_type, o.moving, o.move_remaining_yd, o.attacking,
      static_cast<unsigned long long>(o.attack_target), o.in_combat, o.rooted, o.dead,
      o.casting_spell, o.money, o.base_mana, o.level, o.item_count, o.free_slots, o.quest_count);
  for (const ObsErrand& e : o.errands)
    if (e.id)
      out += strf("errand %u %s %s guid %llx arg %u code %u %.1fs ago\n", e.id,
                  errand_kind_name(static_cast<Errand::Kind>(e.kind)),
                  errand_stage_name(static_cast<Errand::Stage>(e.stage)),
                  static_cast<unsigned long long>(e.guid), e.arg, e.code, e.age_s);
  for (const ObsQuest& q : o.quests) {
    if (!q.id) continue;
    out += strf("quest %u%s%s", q.id, q.complete ? " complete" : "", q.failed ? " failed" : "");
    for (const ObsObjective& obj : q.objectives)
      if (obj.kind) out += strf("  [%u] %u %u/%u", obj.kind, obj.target, obj.have, obj.need);
    out += "\n";
  }
  if (o.loot.id)
    out += strf("loot %u of %llx stage %u gold %u taken %u left %u %.1fs ago\n", o.loot.id,
                static_cast<unsigned long long>(o.loot.guid), o.loot.stage, o.loot.gold,
                o.loot.items_taken, o.loot.items_left, o.loot.age_s);
  if (o.party_leader || o.pending_invite)
    out += strf("party leader=%llx is_leader=%u pending_invite=%u\n",
                static_cast<unsigned long long>(o.party_leader), o.is_leader, o.pending_invite);
  for (int i = 0; i < o.party_count; ++i) {
    const ObsMember& m = o.party[i];
    out += strf("member %s %llx hp %u/%u %.1f yd%s%s%s\n", m.name, static_cast<unsigned long long>(m.guid),
                m.health, m.max_health, m.distance, m.online ? "" : " offline",
                m.in_view ? "" : " out-of-view", m.is_leader ? " leader" : "");
  }
  for (const ObsBar& b : o.bar)
    if (b.spell)
      out += strf("bar %u known=%u cooldown=%.1fs cost=%u cast=%.1fs range=%.0f\n", b.spell, b.known,
                  b.cooldown_s, b.cost, b.cast_time_s, b.range);
  for (const ObsPress& p : o.presses)
    if (p.id)
      out += strf("press %llu spell %u tag %u stage %u reason %u %.1fs ago\n",
                  static_cast<unsigned long long>(p.id), p.spell, p.tag, p.stage, p.fail_reason,
                  p.age_s);
  for (const ObsAura& a : o.auras)
    if (a.spell) out += strf("aura %u %s %.1fs\n", a.spell, a.harmful ? "harmful" : "helpful", a.remaining_s);
  for (int i = 0; i < o.unit_count; ++i) {
    const ObsUnit& u = o.units[i];
    out += strf("unit %016llx entry %-6u lvl %-2u hp %u/%u %.1f yd bearing %+.2f faction %u%s%s%s\n",
                static_cast<unsigned long long>(u.guid), u.entry, u.level, u.health, u.max_health,
                u.distance, u.bearing, u.faction, u.is_player ? " player" : "",
                u.moving ? " moving" : "", u.targeting_me ? " targeting-me" : "");
  }
  return out;
}

}  // namespace wb
