// Synthetic v7 episodes. No sockets, character state or game traffic.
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

int main() {
  static_assert(kVersion == 7);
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

  for (int stage : {2, 4}) {
    brain = fresh();
    o = gathered();
    assert(brain && brain->input("scout", sink, &error));
    brain->decide(o, sink);
    ActionsHeader header{kActionsMagic, kVersion, static_cast<uint16_t>(sink.actions.size()), o.tick};
    assert(header.count == 1 && header.tick == 10);
    auto a = sink.actions.front();
    assert(a.kind == kQuestHello && a.guid == 90 && !a.tag && !a.spell);
    sink.actions.clear();
    ++o.tick;
    quiet(o); // No receipt yet.
    ++o.tick;
    o.errands[0] = {.guid = 90, .id = 7, .kind = 6, .stage = 1};
    quiet(o);
    ++o.tick;
    o.errands[0].stage = stage;
    quiet(o);
    assert(brain->reload(&error) && brain->input("scout", sink, &error));
    ++o.tick;
    o.errands[0] = {};
    quiet(o);
    printf("World v7 tick 10 hello 90 -> tick 12 sent -> tick 13 %s, no replay\n",
           stage == 2 ? "done" : "unknown");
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
