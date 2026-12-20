// The seam between a character's body and whatever decides for it.
//
// Each tick the harness builds one Observation and hands it to the brain.
// The brain answers with Actions, at once or later. The harness carries out
// every action as asked and reports what happened through the next
// observations; it does not second-guess them.
#pragma once
#include <memory>
#include <string>
#include <vector>

#include "brain/contract.h"
#include "bus/bus.h"
#include "game/caster.h"
#include "game/mover.h"
#include "game/world.h"

namespace wb {

// Where actions go. Returns the press id for a cast, 1 for any other action
// that was carried out, 0 for one that could not be (and why, in *why).
class ActionSink {
 public:
  virtual ~ActionSink() = default;
  virtual uint64_t act(const brain::Action& action, std::string* why = nullptr) = 0;
};

class Brain {
 public:
  virtual ~Brain() = default;
  virtual const char* kind() const = 0;
  virtual void decide(const brain::Observation& observation, ActionSink& sink) = 0;
  // A bus datagram that is not a control command. Returns true if consumed.
  virtual bool on_message(const bus::Message& /*message*/, ActionSink& /*sink*/) { return false; }
  virtual std::string status() const { return ""; }
};

// "none", or "external:<socket path>". Returns null with *error set for an
// unusable spec; "none" returns null with *error empty.
std::unique_ptr<Brain> make_brain(const std::string& spec, Bus& bus, std::string* error);

// What the character knows about itself that is not in the world model.
struct SelfView {
  uint64_t guid = 0;
  uint32_t map = 0;
  uint8_t level = 0, unit_class = 0, race = 0;
  bool attacking = false;
  uint64_t attack_target = 0;
};

// Fills *out from the current state. Cheap: no allocation beyond a scratch
// sort of the units in view.
void build_observation(const SelfView& self, const World& world, Caster& caster, Mover& mover,
                       const std::vector<uint32_t>& bar, uint64_t tick, uint64_t now_ms,
                       brain::Observation* out);

// A short human-readable rendering, for `wb ctl <name> obs`.
std::string observation_text(const brain::Observation& observation);

}  // namespace wb
