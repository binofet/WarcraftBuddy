// Synthetic v7 observations, real Lua binding, no client or transport.
#include <cstdio>
#include <cstdlib>
#include "brain/lua_brain.h"

using namespace wb;
using namespace wb::brain;

static void check(bool ok, int line) {
  if (!ok) {
    std::fprintf(stderr, "Instance assertion failed at line %d\n", line);
    std::exit(1);
  }
}
#define CHECK(expr) check((expr), __LINE__)

struct Recorder final : ActionSink {
  std::vector<Action> actions;
  uint64_t press = 41;
  uint64_t act(const Action& a, std::string*) override {
    actions.push_back(a);
    return a.kind == kCast ? press : 1;
  }
};

static void pull(const char* path, uint8_t stage, bool refused = false) {
  std::string error;
  auto policy = make_lua_brain(path, {}, &error);
  CHECK(policy && error.empty());
  Recorder sink;
  Observation o{};
  o.guid = 1;
  o.unit_class = 2;
  o.health = o.max_health = o.power = 100;
  auto& heal = o.bar[0];
  heal.spell = 635;
  heal.known = heal.has_data = 1;
  heal.cost = 20;
  heal.range_friend = 40;
  o.party_count = 4;
  for (unsigned i = 0; i < 4; ++i) {
    auto& m = o.party[i];
    m.guid = i + 2;
    m.online = m.in_view = m.has_position = 1;
    m.health = m.max_health = 100;
    m.distance = 10;
  }
  auto& far = o.party[0];
  auto& near = o.party[1];
  far.distance = 50;
  far.health = 40;
  auto step = [&](std::initializer_list<int> expected) {
    ++o.tick;
    sink.actions.clear();
    policy->decide(o, sink);
    CHECK(policy->status().find("lua_errors=0\n") != std::string::npos);
    CHECK(sink.actions.size() == expected.size());
    size_t i = 0;
    for (auto kind : expected) CHECK(sink.actions[i++].kind == kind);
  };
  step({kApproach});
  CHECK(sink.actions[0].guid == 2 && sink.actions[0].param == 20);
  o.moving = 1;
  near.health = 25;
  step({kStop});
  o.moving = 0;
  if (refused) sink.press = 0;
  step({kFaceUnit, kCast});
  auto cast = sink.actions.back();
  CHECK(sink.actions.front().guid == 3 && cast.guid == 3 && cast.spell == 635 && cast.tag == 3);
  far.health = 100;
  if (refused) {
    step({});
    return;
  }
  near.health = 75;  // Later measured recovery, no claim about its cause.
  far.health = 35;
  step({});  // Missing press.
  auto& p = o.presses[1];
  p.id = 41;
  p.tag = 3;
  p.spell = 635;
  p.stage = stage;
  o.presses[0] = p;
  o.presses[0].id = 42;
  o.presses[0].stage = 3;
  p.tag = 4;
  step({});  // Wrong tag, unrelated newest launch.
  p.tag = 3;
  if (stage == 0 || stage == 3 || stage == 4) {
    step({kApproach});
    o.moving = 1;
    far.has_position = 0;
    step({kStop});
    o.moving = 0;
    step({});
    far.has_position = 1;
    far.in_view = 0;
    step({});
    far.in_view = 1;
    far.max_health = 0;
    step({});
    far.max_health = 100;
    heal.has_data = 0;
    step({});
    heal.has_data = 1;
    o.power = 19;
    step({});
    o.power = 100;
    o.dead = 1;
    step({});
  } else {
    step({});
    p.id = 0;
    step({});
  }
}

int main(int argc, char** argv) {
  CHECK(argc == 2);
  for (uint8_t stage = 0; stage <= 5; ++stage) pull(argv[1], stage);
  pull(argv[1], 0, true);
}
