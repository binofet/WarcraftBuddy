// Spell presses and what became of them.
//
// A press is a command. Caster encodes and sends every one, exactly as asked,
// and never refuses, delays or merges a press for cooldown, range, resources,
// movement or a cast already in flight: those are the server's to judge and
// the brain's to react to. Each press keeps its own identity and its own
// outcome, built only from what was actually observed:
//
//   not_sent   the bytes never left (no connection)
//   sent       on the wire, nothing heard back yet
//   started    the server began a timed cast
//   launched   the server fired it (hit and miss counts are the server's)
//   failed     the server rejected or interrupted it (reason is its code)
//   unknown    no answer arrived in time, or its wire identity was reused
//
// "launched" is not proof of effect; effects show up in the combat log and
// in auras.
#pragma once
#include <cmath>
#include <deque>
#include <functional>
#include <string>
#include <unordered_map>
#include <unordered_set>

#include "base/bytes.h"
#include "game/world.h"

namespace wb {

struct SpellTarget {
  uint64_t unit = 0;        // 0: no explicit unit (self or untargeted).
  uint64_t object = 0;      // A game object, for opening and gathering.
  bool trade_slot = false;  // The item in the not-traded slot of the open trade window, the other side's.
  bool has_destination = false;
  Vec3 destination;         // Ground-targeted spells.
};

struct Press {
  enum class Stage { not_sent, sent, started, launched, failed, unknown };
  uint64_t id = 0;
  uint32_t spell = 0;
  uint32_t tag = 0;         // The brain's own label for this press.
  uint64_t item = 0;        // The item used, when the press was an item use.
  uint8_t item_error = 0;   // The server's inventory error when it refused the item.
  SpellTarget target;
  uint8_t wire_id = 0;      // The one-byte cast counter the server echoes.
  Stage stage = Stage::not_sent;
  uint64_t pressed_ms = 0, resolved_ms = 0;
  uint32_t cast_time_ms = 0;
  uint8_t fail_reason = 0;  // Server SpellCastResult.
  bool interrupted = false; // Failed after it had started.
  // Its wire identity was reused from an unanswered press of the same spell,
  // so a reply carrying it cannot be pinned on either.
  bool ambiguous_wire = false;
  uint8_t hits = 0, misses = 0;
  // How the first target it did not land on escaped it (server SpellMissInfo: 1 miss, 2 resist, 3 dodge,
  // 4 parry, 5 block, 6 evade, 7 and 8 immune, 9 deflect, 10 absorb, 11 reflect); 0 when it landed on all.
  uint8_t miss_kind = 0;
  // Where we stood to the target unit when pressing, and again when the server refused: our facing,
  // the direction to the target (radians) and the distance. NaN when there was no unit or no position.
  float facing = NAN, angle = NAN, yards = NAN, fail_facing = NAN, fail_angle = NAN, fail_yards = NAN;
  std::string note;
  bool pending() const { return stage == Stage::sent || stage == Stage::started; }
};
const char* stage_name(Press::Stage stage);
// A name for the common server cast-failure codes; "" for the rest.
const char* fail_reason_name(uint8_t reason);

class Caster {
 public:
  using Send = std::function<bool(uint32_t opcode, ByteView body)>;
  // Fills facing, angle and yards for a target unit; set by the owner.
  std::function<void(uint64_t unit, float* facing, float* angle, float* yards)> stance;
  // The spell's cooldown from the client's own data. The server announces only some cooldowns;
  // the rest a client starts itself when the spell goes off, as we do with this.
  std::function<uint32_t(uint32_t spell)> data_cooldown_ms;
  Caster(World& world, Send send) : world_(world), send_(std::move(send)) {}

  void set_self(uint64_t guid) { self_ = guid; }
  // The session ended: answers for anything still pending will never come.
  void reset(uint64_t now_ms);

  // Sends the press and returns its id. Always records it, sent or not.
  uint64_t press(uint32_t spell, const SpellTarget& target, uint64_t now_ms, uint32_t tag = 0);
  // Uses an item from a bag position. `spell` is what the item casts when it
  // is known (0 otherwise); the server decides either way.
  uint64_t press_item(uint8_t bag, uint8_t slot, uint64_t item, uint32_t spell, uint64_t now_ms,
                      uint32_t tag = 0, const SpellTarget& target = {});
  // SMSG_INVENTORY_CHANGE_FAILURE naming an item whose use is unanswered.
  bool fail_item(uint64_t item, uint8_t code, uint64_t now_ms);
  // Asks the server to cancel the cast in progress.
  bool cancel(uint32_t spell);

  // Spell-related server packets. Returns true when the opcode was one.
  bool handle(uint16_t opcode, ByteView body, uint64_t now_ms);

  const Press* find(uint64_t id) const;
  // Oldest first. Holds every unanswered press plus the most recent answered ones.
  const std::deque<Press>& presses() const { return presses_; }
  // How often each spell has gone off since this process started.
  const std::unordered_map<uint32_t, uint32_t>& launches() const { return launches_; }
  bool knows(uint32_t spell) const { return known_.count(spell) != 0; }
  const std::unordered_set<uint32_t>& known() const { return known_; }
  // How often a spell took the place of another: the number known stays the same then.
  uint32_t replaced() const { return replaced_; }
  // Milliseconds until the server-stated cooldown ends; 0 when none is known.
  uint64_t cooldown_left(uint32_t spell, uint64_t now_ms) const;
  // Marks presses the server never answered. Called before reads.
  void expire(uint64_t now_ms);

 private:
  Press* by_wire(uint8_t wire_id, uint32_t spell);
  uint64_t press_any(uint32_t spell, const SpellTarget& target, uint64_t now_ms, uint32_t tag,
                     uint64_t item, uint8_t bag, uint8_t slot);
  void resolve(Press& press, Press::Stage stage, uint64_t now_ms);
  // Settles a pending press from a server reply, or marks it unknown when
  // the reply cannot be told apart from an earlier press's.
  void settle(Press& press, Press::Stage stage, uint64_t now_ms);
  void trim();
  // A channel message cut short: what is there is read, the cut is logged once.
  bool channel_cut(uint32_t opcode, ByteView body);
  // A totem message cut short: what is there is read, the cut is logged once.
  bool totem_cut(uint32_t opcode, ByteView body);

  World& world_;
  Send send_;
  uint64_t self_ = 0;
  uint64_t next_id_ = 1;
  uint8_t next_wire_ = 0;
  std::deque<Press> presses_;
  std::unordered_map<uint32_t, uint32_t> launches_;
  std::unordered_set<uint32_t> known_;
  uint32_t replaced_ = 0;
  bool channel_cut_warned_ = false;  // A cut-off channel message is logged once, not every time.
  bool totem_cut_warned_ = false;    // A cut-off totem message is logged once, not every time.
  std::unordered_map<uint32_t, uint64_t> cooldown_until_;
};

}  // namespace wb
