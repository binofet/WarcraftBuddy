// Errands: the things a character asks of the world outside combat. Wearing
// an item, a vendor's list, selling, buying, repairs, and the quest dialogue.
//
// Like a spell press, an errand is sent as asked and then keeps its own
// identity and an outcome built only from what the server said or from what
// the character's own fields then show. Silence becomes unknown.
#pragma once
#include <array>
#include <deque>
#include <functional>
#include <string>
#include <unordered_map>
#include <vector>

#include "base/bytes.h"
#include "game/post.h"
#include "game/world.h"

namespace wb {

struct Errand {
  enum class Kind : uint8_t { none, equip, vendor_list, sell, buy, repair, quest_hello, quest_accept, quest_turn_in,
                             trainer_list, learn, release, reclaim, spirit_healer, bg_join, bg_enter, bg_leave,
                             spirit_queue, bind,
                             mail_list, mail_send, mail_take, mail_delete, mail_return,
                             auction_hello, auction_list, auction_mine, auction_bids,
                             auction_sell, auction_bid, auction_cancel, gossip_select, taxi_ask, taxi_go, unequip, self_raise,
                             bank, deposit, withdraw, buy_bank_slot, bank_bag, count_ };
  enum class Stage : uint8_t { not_sent, sent, done, failed, unknown };
  uint64_t id = 0;
  Kind kind = Kind::none;
  Stage stage = Stage::not_sent;
  uint64_t guid = 0;     // The item (equip, sell) or the creature spoken to.
  uint32_t arg = 0;      // Quest id, or item entry when buying.
  uint32_t count = 0;    // How many; for a turn-in, which reward was asked for.
  uint32_t code = 0;     // The server's error code when failed.
  uint32_t held_before = 0;    // Selling: the stack's size when asked; 0 if the item was not seen.
                               // Bank: how many of that kind lay on the other side when asked.
  uint32_t xp = 0, money = 0;  // What a turn-in paid.
  uint64_t started_ms = 0, resolved_ms = 0;
  std::string note;
  bool pending() const { return stage == Stage::sent; }
};
constexpr uint8_t kErrandKinds = static_cast<uint8_t>(Errand::Kind::count_);
const char* errand_kind_name(Errand::Kind kind);
const char* errand_stage_name(Errand::Stage stage);

struct VendorItem {
  uint32_t slot = 0, entry = 0;
  int32_t available = -1;   // -1: unlimited.
  uint32_t price = 0, buy_count = 1, extended_cost = 0;
};
// What a flight master last showed: the node we stand at and the server's mask of nodes we know.
struct TaxiBoard {
  uint64_t npc = 0, at_ms = 0;
  uint32_t here = 0;
  std::vector<uint32_t> known;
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
struct GossipOption {
  uint32_t index = 0;   // What gossip_select takes.
  uint8_t icon = 0;
  bool coded = false;   // Wants typed text; not supported.
  std::string text;
};
// The last thing a quest giver showed.
struct Dialog {
  uint64_t npc = 0, at_ms = 0;
  uint32_t menu = 0;                 // The gossip menu's id, echoed back when choosing.
  std::vector<GossipOption> options; // What it offers to talk about, besides quests.
  bool closed = false;               // The server closed the menu after it was shown.
  std::vector<DialogQuest> quests;
  uint32_t detail_quest = 0;         // A quest it described in full.
  std::string detail_title, detail_objectives;
  uint32_t reward_quest = 0;         // A quest it is ready to pay out.
  std::vector<uint32_t> reward_choices;  // Item entries to pick one from.
};

// One of the character's battleground queue slots, as the server last described it.
struct BgSlot {
  enum class Status : uint8_t { none, queued, invited, in_progress };
  Status status = Status::none;
  uint8_t arena_type = 0;
  uint8_t team = 0;             // In progress: 1 alliance, 0 horde.
  uint32_t type = 0;            // 1 Alterac Valley, 2 Warsong Gulch, 3 Arathi Basin, 32 random...
  uint32_t instance = 0, map = 0;  // The instance number restarts in every level bracket.
  uint8_t min_level = 0;          // The bracket's lowest level.
  uint32_t time_ms = 0;         // Queued: time waited. Invited: time left to enter. In progress: elapsed.
  uint32_t average_wait_ms = 0;
  uint64_t since_ms = 0;        // When the server said so.
};

struct BgScore {
  uint64_t guid = 0;
  uint32_t killing_blows = 0, honorable_kills = 0, deaths = 0, bonus_honor = 0, damage = 0, healing = 0;
  std::vector<uint32_t> objectives;  // Flag captures and returns, bases assaulted, and so on.
};

struct BgScores {
  bool known = false, ended = false;
  uint8_t winner = 0;  // 1 alliance, 0 horde, as the server sends it.
  uint64_t at_ms = 0;
  std::vector<BgScore> players;
};

class Errands {
 public:
  using Send = std::function<bool(uint32_t opcode, ByteView body)>;
  // `self` points at the character's own guid, which is known only after login.
  Errands(const World& world, const uint64_t* self, Send send)
      : world_(world), self_(self), send_(std::move(send)) {}

  // `slot` is a worn slot (0 head ... 15 main hand, 16 off hand, 17 ranged), or
  // -1 to let the server choose.
  uint64_t equip(uint64_t item, uint64_t now_ms, int slot = -1);
  uint64_t unequip(uint64_t item, uint64_t now_ms);   // A worn piece into any free bag place.
  uint64_t vendor_list(uint64_t npc, uint64_t now_ms);
  // Selling and buying go to the vendor whose list was last received.
  uint64_t sell(uint64_t item, uint32_t count, uint64_t now_ms);
  uint64_t buy(uint32_t entry, uint32_t count, uint64_t now_ms);
  uint64_t repair(uint64_t npc, uint64_t now_ms, uint64_t item = 0);   // item 0: everything damaged.
  uint64_t quest_hello(uint64_t npc, uint64_t now_ms);
  // Chooses one option of the menu the creature last showed. Done when the server closes the menu
  // or shows the next one (the note says which); what the choice then does is seen in the world.
  uint64_t gossip_select(uint64_t npc, uint32_t index, uint64_t now_ms);
  uint64_t quest_accept(uint64_t npc, uint32_t quest, uint64_t now_ms);
  uint64_t quest_turn_in(uint64_t npc, uint32_t quest, uint32_t choice, uint64_t now_ms);
  uint64_t trainer_list(uint64_t npc, uint64_t now_ms);
  // From the trainer whose list was last received.
  uint64_t learn(uint32_t spell, uint64_t now_ms);
  // Death: leave the body for the graveyard, take the body back when near
  // it, or have a spirit healer raise the character where it stands.
  uint64_t release(uint64_t now_ms);
  uint64_t raise_self(uint64_t now_ms);   // By the soulstone or ankh the server holds for us; only before the release.
  uint32_t self_raise() const;            // The spell that would do it; 0 when there is none.
  uint64_t reclaim(uint64_t now_ms);
  uint64_t spirit_healer(uint64_t npc, uint64_t now_ms);
  // Battlegrounds. Queueing names a battleground type; entering and leaving
  // take a type or 0 for whichever slot is in use. `bg_leave` declines an
  // invitation, drops a queue, or leaves a battle in progress.
  uint64_t bg_join(uint32_t type, bool as_group, uint64_t now_ms);
  uint64_t bg_enter(uint32_t type, uint64_t now_ms);
  uint64_t bg_leave(uint32_t type, uint64_t now_ms);
  // In a battleground, dead: wait by a spirit guide for its next raising.
  uint64_t spirit_queue(uint64_t npc, uint64_t now_ms);
  // Makes the innkeeper's inn our home (where the hearthstone goes). Done on SMSG_PLAYERBOUND.
  uint64_t bind(uint64_t npc, uint64_t now_ms);
  // The bank. `bank` opens it: done when the banker shows it. The server says nothing at all to a character
  // out of his reach, neither here nor below, which leaves the errand unknown.
  // `deposit` puts one stack we hold into the bank, `withdraw` takes one stack of it out; the server finds the
  // place and joins stacks. Not sent, with a note, before a bank was opened or when the stack is not on that
  // side. Done when it is seen to have changed sides; failed with the server's code otherwise (51 the bank is
  // full, 50 our bags are, 17 we may not have more of it, 31 or 5 a bag that is not empty).
  // `arg` is the item's entry, `count` how many.
  uint64_t bank(uint64_t npc, uint64_t now_ms);
  uint64_t deposit(uint64_t item, uint64_t now_ms);
  uint64_t withdraw(uint64_t item, uint64_t now_ms);
  // One more place for a bag, bought from the banker who last showed us our bank. `arg` is which place it is
  // (1-7). Done or failed by his own answer: 0 there are no more, 1 not enough money, 2 not standing at him.
  // Our count of bought places follows a moment after his answer.
  uint64_t buy_bank_slot(uint64_t now_ms);
  // Hangs a bag, carried or lying in the bank, into one of the bank's bag places: slot 67-73, or -1 for the
  // first that has no bag. `count` is the slot. An exact place, for `deposit` would lay it among the goods.
  // Done when it is seen there; failed with the server's code (34 that place is not bought, 31 or 5 the bag
  // is not empty, 3 not a bag).
  uint64_t bank_bag(uint64_t item, int slot, uint64_t now_ms);
  uint64_t banker() const { return banker_; }   // Who last showed us our bank on this connection; 0 nobody.
  // Flight paths. Asking a flight master shows which nodes we know (and learns his, if new: the
  // errand's note says so). Done: arg is the node we stand at, count how many we know.
  uint64_t taxi_ask(uint64_t npc, uint64_t now_ms);
  // Flies from the flight master last asked to `node`, over known nodes, by the cheapest way.
  // Failed at once, with a note, when he was not asked, the node is not known or no way leads there;
  // failed with the server's code otherwise (3 not enough money, 4 too far from him, 8 mounted,
  // 9 shapeshifted, 10 moving, 12 not standing). Done when the server says we are off.
  uint64_t taxi_go(uint64_t npc, uint32_t node, uint64_t now_ms);
  const TaxiBoard& taxi() const { return taxi_; }
  struct Home { bool known = false; uint32_t map = 0, area = 0; float x = 0, y = 0, z = 0; };
  const Home& home() const { return home_; }

  // The post (post.cpp). Every call names the mailbox, a game object of type 19.
  // `mail_list` is done when the list arrives. The others are settled by the
  // server's SMSG_SEND_MAIL_RESULT: failed carries its error in `code` and by
  // name in `note`.
  uint64_t mail_list(uint64_t mailbox, uint64_t now_ms);
  // Up to 12 items by guid; `money` and `cod` in copper. Postage is the server's to charge.
  uint64_t mail_send(uint64_t mailbox, std::string_view to, std::string_view subject, std::string_view body,
                     uint32_t money, uint32_t cod, const std::vector<uint64_t>& items, uint64_t now_ms);
  // The money and every item of a mail in the last list, one request each; done
  // when the server has confirmed them all. `count` is how many answers are
  // still awaited. Taking an item from a cash-on-delivery mail pays for it.
  uint64_t mail_take(uint64_t mailbox, uint32_t mail, uint64_t now_ms);
  // Deleting destroys whatever is still attached.
  uint64_t mail_delete(uint64_t mailbox, uint32_t mail, uint64_t now_ms);
  uint64_t mail_return(uint64_t mailbox, uint32_t mail, uint64_t now_ms);
  // Nothing answers these two: marking a mail read, and asking whether mail waits.
  bool mail_read(uint64_t mailbox, uint32_t mail);
  void ask_mail_time();
  const Inbox& inbox() const { return inbox_; }
  const MailNotice& mail_notice() const { return mail_notice_; }

  // The auction house (post.cpp). Every call names the auctioneer. The lists
  // are done when their page arrives; selling, bidding and cancelling are
  // settled by SMSG_AUCTION_COMMAND_RESULT, with the server's error in `code`
  // and by name in `note`. The server says nothing at all to a character that
  // is not beside the auctioneer, which leaves the errand unknown.
  uint64_t auction_hello(uint64_t npc, uint64_t now_ms);
  uint64_t auction_list(uint64_t npc, const AuctionQuery& query, uint64_t now_ms);
  uint64_t auction_mine(uint64_t npc, uint64_t now_ms);   // What we have up for sale.
  uint64_t auction_bids(uint64_t npc, uint64_t now_ms);   // What we are the high bidder on.
  // One auction made of the stacks named; a count of 0 means the whole stack
  // as held. `minutes` is 720, 1440 or 2880; the server ignores any other.
  // Done: `arg` is the new auction's id.
  uint64_t auction_sell(uint64_t npc, const std::vector<AuctionLot>& lots, uint32_t bid, uint32_t buyout,
                        uint32_t minutes, uint64_t now_ms);
  // Offering the buyout price or more buys it outright.
  uint64_t auction_bid(uint64_t npc, uint32_t auction, uint32_t copper, uint64_t now_ms);
  uint64_t auction_cancel(uint64_t npc, uint32_t auction, uint64_t now_ms);
  struct AuctionHouse { uint64_t npc = 0, at_ms = 0; uint32_t house = 0; bool enabled = false; };
  const AuctionHouse& auction_house() const { return auction_house_; }
  const AuctionPage& auctions() const { return auctions_; }
  const AuctionPage& auctions_mine() const { return auctions_mine_; }
  const AuctionPage& auctions_bid() const { return auctions_bid_; }
  const AuctionReply& auction_reply() const { return auction_reply_; }
  const std::deque<AuctionNotice>& auction_notices() const { return auction_notices_; }   // Oldest first; the last 16.

  void ask_scores();
  const std::array<BgSlot, 3>& bg_slots() const { return bg_slots_; }
  const BgSlot* bg_slot(uint32_t type) const;   // First slot in use for the type; any, for 0.
  const BgSlot* bg_active() const;              // The battle the character is in.
  const BgScores& scores() const { return scores_; }
  const std::unordered_map<uint32_t, int32_t>& world_states() const { return world_states_; }
  // Changes to a state already known: score, flag and node events in a battleground.
  uint64_t world_state_changes() const { return world_state_changes_; }
  uint64_t world_state_changed_ms() const { return world_state_changed_ms_; }
  int32_t world_state(uint32_t id, bool* known = nullptr) const;
  uint64_t spirit_raise_at_ms() const { return spirit_raise_at_ms_; }
  bool ghost() const;
  // Health 0, or released without the mark of a ghost. A release sets health to 1 and lays aura 8326, which sets the
  // mark. Once the aura did not come (26 Dec 2026): 1 health, no mark, dead for three and a half hours and through two
  // logins. The server still tells such a character where its body lies, and tells the living of none.
  bool dead() const;
  void ask_corpse();
  // A ghost without its body's place, or one at 1 health that may be dead.
  bool wants_corpse() const;
  // We live: what we know of a body is from an earlier death.
  bool corpse_outlived() const;
  // Forgets the body's place: we live, so whatever we were told belongs to an earlier death.
  void forget_corpse() { corpse_ = {}; }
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
  Home home_;
  void settle(Errand& errand, Errand::Stage stage, uint64_t now_ms);
  bool handle_battlefield(uint16_t opcode, ByteView body, uint64_t now_ms);
  bool handle_post(uint16_t opcode, ByteView body, uint64_t now_ms);
  bool auction_page(Reader& r, uint64_t now_ms, Errand::Kind kind, AuctionPage* page);

  const World& world_;
  const uint64_t* self_;
  Send send_;
  uint64_t next_id_ = 1;
  std::deque<Errand> errands_;
  Vendor vendor_;
  TaxiBoard taxi_;
  uint64_t banker_ = 0;
  Dialog dialog_;
  Trainer trainer_;
  Corpse corpse_;
  std::unordered_map<uint64_t, uint8_t> giver_status_;
  std::array<BgSlot, 3> bg_slots_;
  BgScores scores_;
  std::unordered_map<uint32_t, int32_t> world_states_;
  uint64_t world_state_changes_ = 0, world_state_changed_ms_ = 0;
  uint64_t spirit_raise_at_ms_ = 0;
  Inbox inbox_;
  MailNotice mail_notice_;
  AuctionHouse auction_house_;
  AuctionPage auctions_, auctions_mine_, auctions_bid_;
  AuctionReply auction_reply_;
  std::deque<AuctionNotice> auction_notices_;
};

}  // namespace wb
