// Synthetic v8 episodes. No sockets, character state or game traffic.
#include "brain/brain.h"
#include <cassert>
#include <cstdio>

using namespace wb;
using namespace wb::brain;

struct Capture : ActionSink {
  std::vector<Action> actions;
  uint64_t act(const Action& a, std::string*) override {
    actions.push_back(a);
    return 1;
  }
};

static Observation gathered() {
  Observation o{};
  o.magic = kObservationMagic;
  o.version = kVersion;
  o.size = sizeof o;
  o.tick = 10;
  o.guid = o.party_leader = 1;
  o.health = o.max_health = 100;
  o.is_leader = 1;
  o.party_count = 4;
  o.unit_count = 5;
  auto& npc = o.units[0];
  npc.guid = 90;
  npc.distance = npc.x = 3;
  npc.health = npc.max_health = 100;
  npc.quest_status = 8;
  for (int i = 0; i < 4; ++i) {
    auto& m = o.party[i];
    auto& u = o.units[i + 1];
    m.guid = u.guid = i + 2;
    m.unit_slot = i + 1;
    m.health = m.max_health = u.health = u.max_health = 100;
    m.online = m.in_view = m.has_position = u.in_party = 1;
    m.distance = m.x = u.distance = u.x = 5 + i;
  }
  return o;
}

// Model the ordered slots after crowd selection. Party members stay visible.
// A negative giver slot means all non-party slots went to hostiles.
static Observation crowd(uint64_t tick, int giver_slot) {
  auto o = gathered();
  o.tick = tick;
  const auto giver = o.units[0];
  assert(giver_slot >= -1 && giver_slot <= 1);
  // Move party slots 1..4 to 2..5 before replacing the nearest two.
  for (int i = 3; i >= 0; --i) {
    o.units[i + 2] = o.units[i + 1];
    o.party[i].unit_slot = i + 2;
  }
  for (int i = 0; i < kUnitSlots; ++i) {
    if (i >= 2 && i < 6) continue;
    auto& u = o.units[i];
    u = {};
    u.guid = 100 + i;
    u.hostile = 1;
    u.health = u.max_health = 100;
    u.x = u.distance = i < 2 ? 2 + 2 * i : i + 3;
  }
  if (giver_slot >= 0) o.units[giver_slot] = giver;
  o.unit_count = kUnitSlots;
  return o;
}

static bool compatible(const Observation& o, const ActionsHeader& h) {
  return o.magic == kObservationMagic && o.version == kVersion && o.size == sizeof o &&
         h.magic == kActionsMagic && h.version == kVersion && h.tick == o.tick;
}

int main() {
  static_assert(kVersion == 8);
  std::string error;
  auto fresh = [&] {
    BrainContext ctx{};
    ctx.guid = 1;
    return make_brain("lua:examples/brains/world/quester.lua", ctx, &error);
  };
  Capture sink;
  auto brain = fresh();
  assert(brain);
  auto o = gathered();
  auto quiet = [&](Observation frame) {
    brain->decide(frame, sink);
    assert(sink.actions.empty() && brain->status().find("lua_errors=0") != std::string::npos);
  };
  quiet(o);
  assert(brain->input("scout", sink, &error));
  auto miss = o;
  miss.party[3].dead = 1;
  quiet(miss);
  miss = o;
  miss.party[2].distance = 11;
  quiet(miss);
  miss = o;
  miss.in_combat = 1;
  quiet(miss);
  miss = o;
  miss.is_leader = 0;
  quiet(miss);
  miss = o;
  miss.units[0].quest_status = 5;
  quiet(miss);

  assert(brain->input("stop", sink, &error) && brain->reload(&error));
  assert(brain->input("scout", sink, &error));
  quiet(o);

  // Eviction or silence without even a sent receipt must not re-arm.
  brain = fresh();
  assert(brain && brain->input("scout", sink, &error));
  brain->decide(gathered(), sink);
  assert(sink.actions.size() == 1 && sink.actions.front().guid == 90);
  sink.actions.clear();
  assert(brain->reload(&error) && brain->input("scout", sink, &error));
  quiet(crowd(11, 1));

  for (int stage : {2, 4}) {
    brain = fresh();
    assert(brain && brain->input("scout", sink, &error));
    quiet(crowd(9, -1));
    o = crowd(10, 1);
    brain->decide(o, sink);
    ActionsHeader header{kActionsMagic, kVersion, static_cast<uint16_t>(sink.actions.size()), o.tick};
    assert(compatible(o, header) && header.count == 1 && header.tick == 10);
    auto old_obs = o;
    old_obs.version = 7;
    auto old_header = header;
    old_header.version = 7;
    assert(!compatible(old_obs, header) && !compatible(o, old_header));
    assert(!compatible(old_obs, old_header));
    auto a = sink.actions.front();
    assert(a.kind == kQuestHello && a.guid == 90 && !a.tag && !a.spell);
    sink.actions.clear();
    assert(a.guid == o.units[1].guid && !o.units[1].hostile);
    o = crowd(11, -1);
    assert(o.units[1].guid != a.guid && o.units[1].hostile);
    quiet(o); // Slot reused before any receipt.
    o = crowd(12, 0);
    assert(o.units[0].guid == a.guid);
    o.errands[0] = {.guid = 90, .id = 7, .kind = 6, .stage = 1};
    quiet(o);
    auto sent = o.errands[0];
    o = crowd(13, -1);
    o.errands[0] = sent;
    assert(o.errands[0].guid == a.guid && o.units[1].guid != a.guid);
    o.errands[0].stage = stage;
    quiet(o);
    assert(brain->reload(&error) && brain->input("scout", sink, &error));
    o = crowd(14, 1);
    quiet(o);
    printf("World v%u tick 10 slot 1 hello 90 -> tick 12 sent -> tick 13 %s, no replay\n",
           unsigned(header.version), stage == 2 ? "done" : "unknown");
  }
  for (int kind : {6, 7, 8}) {
    brain = fresh();
    o = gathered();
    o.errands[3] = {.guid = 91, .id = 3, .kind = static_cast<uint8_t>(kind), .stage = 4};
    assert(brain && brain->input("scout", sink, &error));
    quiet(o);
    o.errands[3] = {};
    ++o.tick;
    quiet(o);
  }
}
