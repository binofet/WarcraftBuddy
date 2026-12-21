// Fills brain::Senses: the spellbook with its cooldowns and what came of the
// last presses, every unit's auras, combo points and world states.
#pragma once
#include <unordered_map>
#include <vector>

#include "brain/contract.h"
#include "data/spells.h"
#include "game/caster.h"
#include "game/world.h"

namespace wb {

class SenseBuilder {
 public:
  struct Inputs {
    uint64_t self = 0;
    const World* world = nullptr;
    const Caster* caster = nullptr;
    const SpellData* spells = nullptr;   // Null: no buttons are listed.
    const std::unordered_map<uint32_t, int32_t>* world_states = nullptr;
    uint64_t combo_target = 0;
    uint8_t combo_points = 0;
  };
  // `observation` must be the one just built from the same state: its unit
  // slots say whose auras go where.
  void build(const Inputs& in, const brain::Observation& observation, uint64_t now_ms, brain::Senses* out);

 private:
  struct Button {
    uint32_t id = 0, cost = 0, cost_percent = 0;
    uint16_t cast_ms = 0;
    uint8_t range = 0, power_type = 0;
  };
  // When each spell was last pressed, launched and refused. The caster keeps
  // only its latest presses; a long cooldown outlives them.
  struct Past {
    uint64_t press_ms = 0, launch_ms = 0, fail_ms = 0;
    uint8_t fail_reason = 0;
  };
  void refresh(const Caster& caster, const SpellData& spells);

  uint64_t book_sum_ = 0;
  size_t book_size_ = 0;
  std::vector<Button> buttons_;   // By id.
  std::unordered_map<uint32_t, Past> past_;
};

}  // namespace wb
