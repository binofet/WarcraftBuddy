// Errands: the things a character asks of the world outside combat. Wearing
// an item, a vendor's list, selling, buying, repairs, and the quest dialogue.
//
// Like a spell press, an errand is sent as asked and then keeps its own
// identity and an outcome built only from what the server said or from what
// the character's own fields then show. Silence becomes unknown.
#pragma once
#include <deque>
#include <functional>
#include <string>
#include <unordered_map>
#include <vector>

#include "base/bytes.h"
#include "game/world.h"

namespace wb {

struct Errand {
  enum class Kind : uint8_t { none, equip, vendor_list, sell, buy, repair, quest_hello, quest_accept, quest_turn_in,
                             trainer_list, learn, release, reclaim, spirit_healer };
  enum class Stage : uint8_t { not_sent, sent, done, failed, unknown };
  uint64_t id = 0;
  Kind kind = Kind::none;
  Stage stage = Stage::not_sent;
  uint64_t guid = 0;     // The item (equip, sell) or the creature spoken to.
  uint32_t arg = 0;      // Quest id, or item entry when buying.
  uint32_t count = 0;    // How many; for a turn-in, which reward was asked for.
  uint32_t code = 0;     // The server's error code when failed.
  uint32_t held_before = 0;    // Selling: the stack's size when asked; 0 if the item was not seen.
  uint32_t xp = 0, money = 0;  // What a turn-in paid.
  uint64_t started_ms = 0, resolved_ms = 0;
  std::string note;
  bool pending() const { return stage == Stage::sent; }
};
const char* errand_kind_name(Errand::Kind kind);
const char* errand_stage_name(Errand::Stage stage);

struct VendorItem {
  uint32_t slot = 0, entry = 0;
  int32_t available = -1;   // -1: unlimited.
  uint32_t price = 0, buy_count = 1, extended_cost = 0;
};
struct Vendor {
  uint64_t npc = 0, at_ms = 0;
  std::vector<VendorItem> items;
};

struct TrainerSpell {
  uint32_t spell = 0, cost = 0;
  uint8_t state = 0;        // 0 can be learned now, 1 not yet, 2 already known.
  uint8_t required_level = 0;
};
struct Trainer {
  uint64_t npc = 0, at_ms = 0;
  std::vector<TrainerSpell> spells;
};

// Where the body lies, once the character has released its spirit.
struct Corpse {
  bool known = false;
  uint32_t map = 0;
  Vec3 position;
  uint64_t reclaim_after_ms = 0;  // The server's stated wait; 0 when it stated none.
};

struct DialogQuest {
  uint32_t id = 0, icon = 0;  // Icon 2: on offer. 4: one of ours.
  int32_t level = 0;
  std::string title;
};
// The last thing a quest giver showed.
struct Dialog {
  uint64_t npc = 0, at_ms = 0;
  std::vector<DialogQuest> quests;
  uint32_t detail_quest = 0;         // A quest it described in full.
  std::string detail_title, detail_objectives;
  uint32_t reward_quest = 0;         // A quest it is ready to pay out.
  std::vector<uint32_t> reward_choices;  // Item entries to pick one from.
};

class Errands {
 public:
  using Send = std::function<bool(uint32_t opcode, ByteView body)>;
  // `self` points at the character's own guid, which is known only after login.
  Errands(const World& world, const uint64_t* self, Send send)
      : world_(world), self_(self), send_(std::move(send)) {}

  uint64_t equip(uint64_t item, uint64_t now_ms);
  uint64_t vendor_list(uint64_t npc, uint64_t now_ms);
  // Selling and buying go to the vendor whose list was last received.
  uint64_t sell(uint64_t item, uint32_t count, uint64_t now_ms);
  uint64_t buy(uint32_t entry, uint32_t count, uint64_t now_ms);
  uint64_t repair(uint64_t npc, uint64_t now_ms);
  uint64_t quest_hello(uint64_t npc, uint64_t now_ms);
  uint64_t quest_accept(uint64_t npc, uint32_t quest, uint64_t now_ms);
  uint64_t quest_turn_in(uint64_t npc, uint32_t quest, uint32_t choice, uint64_t now_ms);
  uint64_t trainer_list(uint64_t npc, uint64_t now_ms);
  // From the trainer whose list was last received.
  uint64_t learn(uint32_t spell, uint64_t now_ms);
  // Death: leave the body for the graveyard, take the body back when near
  // it, or have a spirit healer raise the character where it stands.
  uint64_t release(uint64_t now_ms);
  uint64_t reclaim(uint64_t now_ms);
  uint64_t spirit_healer(uint64_t npc, uint64_t now_ms);
  bool ghost() const;
  void ask_corpse();
  // Asks which creatures in view have quest business with this character.
  void ask_giver_status();

  // False when the packet is not ours (or is also someone else's business).
  bool handle(uint16_t opcode, ByteView body, uint64_t now_ms);
  // Settles errands whose outcome shows in the character's own fields, and
  // gives up on the ones the server stopped answering.
  void poll(uint64_t now_ms);
  void reset(uint64_t now_ms);
  bool any_pending() const;

  const std::deque<Errand>& errands() const { return errands_; }  // Oldest first.
  const Vendor& vendor() const { return vendor_; }
  const Dialog& dialog() const { return dialog_; }
  const Trainer& trainer() const { return trainer_; }
  const Corpse& corpse() const { return corpse_; }
  // 0 none, 5 has an unfinished quest of ours, 8 has a quest on offer,
  // 10 will pay out a finished quest; other values are greyed variants.
  uint8_t giver_status(uint64_t guid) const;

 private:
  Errand& begin(Errand::Kind kind, uint64_t guid, uint32_t arg, uint32_t count, uint64_t now_ms);
  uint64_t post(Errand& errand, uint32_t opcode, ByteView body);
  Errand* pending(Errand::Kind kind, uint64_t guid = 0, uint32_t arg = 0);
  void settle(Errand& errand, Errand::Stage stage, uint64_t now_ms);

  const World& world_;
  const uint64_t* self_;
  Send send_;
  uint64_t next_id_ = 1;
  std::deque<Errand> errands_;
  Vendor vendor_;
  Dialog dialog_;
  Trainer trainer_;
  Corpse corpse_;
  std::unordered_map<uint64_t, uint8_t> giver_status_;
};

}  // namespace wb
