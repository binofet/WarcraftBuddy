// The brain contract: what a character perceives and what it can ask for.
//
// One contract serves every kind of brain. The structs are fixed-size,
// packed, little-endian and free of pointers, so the same bytes are a C++
// struct in-process, a datagram to an inference service, a row in a training
// log and a tensor after a reshape. Variable-length things are fixed slot
// arrays with a count; empty slots are zero.
//
// Observations state facts as the server gave them (raw flags, faction ids,
// entry ids). They do not say who is an enemy or what is worth doing: that
// is the brain's judgement.
//
// Changing a layout means bumping kVersion. Readers must check magic,
// version and size.
#pragma once
#include <cstdint>

namespace wb::brain {

constexpr uint32_t kObservationMagic = 0x3153424f;  // "OBS1"
constexpr uint32_t kActionsMagic = 0x31544341;      // "ACT1"
constexpr uint16_t kVersion = 8;

constexpr int kUnitSlots = 24;      // Nearest units, nearest first.
constexpr int kSelfAuraSlots = 16;
constexpr int kUnitAuraSlots = 4;
constexpr int kBarSlots = 12;       // The spells this character watches cooldowns for.
constexpr int kPartySlots = 4;      // Party members other than this character.
constexpr int kErrandSlots = 4;     // Most recent errands, newest first.
constexpr int kQuestSlots = 12;     // Quest log entries, in log order.
constexpr int kObjectiveSlots = 6;
constexpr int kItemSlots = 64;      // Worn items first, then bag contents.
constexpr int kObjectSlots = 16;     // Game objects: the ones the server marks for a quest first, then nearest.
constexpr int kBattlefieldSlots = 3;
constexpr int kPressSlots = 4;      // Most recent presses, newest first.
constexpr float kViewYards = 60.0f; // Units beyond this are not observed, party members excepted.

#pragma pack(push, 1)

struct ObsAura {            // 12 bytes
  uint32_t spell;
  float remaining_s;        // -1 when the aura has no timer.
  uint8_t stacks;
  uint8_t harmful;
  uint8_t mine;             // Cast by this character.
  uint8_t pad;
};

struct ObsBar {             // 28 bytes
  uint32_t spell;
  float cooldown_s;         // Server-stated cooldown left; 0 when none is known.
  uint32_t cost;            // In power units, for this character; 0 without spell data.
  float cast_time_s;        // Base cast time from the spell data.
  float range;              // Maximum range against an enemy; 0 for self or melee-reach spells.
  float range_friend;
  uint8_t known;            // In the spellbook.
  uint8_t power_type;
  uint8_t has_data;         // The four fields above come from the client data files.
  uint8_t pad;
};

struct ObsLoot {            // 24 bytes: the most recent loot attempt.
  uint64_t guid;
  uint32_t id;              // 0 when there has been none.
  uint32_t gold;            // Copper offered.
  float age_s;
  uint8_t stage;            // 0 not_sent 1 opening 2 taking 3 done 4 failed 5 unknown
  uint8_t items_taken;
  uint8_t items_left;
  uint8_t error;            // Server loot error when failed.
};

struct ObsPress {           // 24 bytes
  uint64_t id;
  uint32_t spell;
  uint32_t tag;             // The tag the brain put on the action.
  float age_s;
  uint8_t stage;            // 0 not_sent 1 sent 2 started 3 launched 4 failed 5 unknown
  uint8_t fail_reason;      // Server SpellCastResult when failed.
  uint8_t interrupted;
  uint8_t miss;             // Launched but not landed on a target: server SpellMissInfo (2 resist, 7 immune, 11 reflect ...); 0 landed. Was padding.
};

struct ObsCorpse {          // 24 bytes: where the body lies, once released.
  float x, y, z;
  float distance;           // Flat yards; the body can be taken back within about 39.
  float wait_s;             // The server's stated wait before it can be taken back.
  uint8_t known;
  uint8_t same_map;
  uint8_t ffa;              // Of this character, not of its body: it is marked free-for-all. Was padding.
  uint8_t pad;
};

struct ObsErrand {          // 32 bytes
  uint64_t guid;            // The item, or the creature spoken to.
  uint32_t id;              // 0 when the slot is empty.
  uint32_t arg;             // Quest id, or item entry.
  uint32_t count;
  uint32_t code;            // The server's error code when failed.
  float age_s;
  uint8_t kind;             // 1 equip 2 vendor_list 3 sell 4 buy 5 repair 6 quest_hello 7 quest_accept 8 quest_turn_in
                            // 9 trainer_list 10 learn 11 release 12 reclaim 13 spirit_healer (18 bind)
                            // 19 mail_list 20 mail_send 21 mail_take 22 mail_delete 23 mail_return 24 auction_hello
                            // 25 auction_list 26 auction_mine 27 auction_bids 28 auction_sell 29 auction_bid 30 auction_cancel
                            // 31 gossip_select 32 taxi_ask 33 taxi_go 34 unequip 35 self_raise
  uint8_t stage;            // 0 not_sent 1 sent 2 done 3 failed 4 unknown
  uint8_t pad[2];
};

struct ObsObjective {       // 12 bytes
  uint32_t target;          // Creature or object entry, or item id.
  uint16_t have, need;
  uint8_t kind;             // 0 none 1 creature 2 gameobject 3 item
  uint8_t pad[3];
};

struct ObsQuest {           // 80 bytes
  uint32_t id;
  uint8_t complete;         // Every objective met: ready to turn in.
  uint8_t failed;
  uint8_t known;            // The objectives below are filled in (the server has described the quest).
  uint8_t pad;
  ObsObjective objectives[kObjectiveSlots];
};

struct ObsItem {            // 32 bytes
  uint64_t guid;
  uint32_t entry;
  uint32_t sell_price;      // Copper each; 0 until the server has described the item.
  uint32_t use_spell;       // What using it casts; 0 for none or not yet known.
  uint16_t count;
  uint8_t bag, slot;        // Bag 255: on the character (slot 0-18 worn, 19-22 bags, 23-38 backpack, 86-117 key ring).
  uint8_t worn;
  uint8_t inventory_type;   // 0: cannot be worn.
  uint8_t quality;
  uint8_t damaged;          // Durability below its maximum.
  uint8_t required_level;
  uint8_t known;            // The server has described the item.
  uint8_t durability, max_durability;   // Points left and when whole (capped at 255); both 0 for what cannot wear out.
};

struct ObsBattlefield {     // 16 bytes: one battleground queue slot
  uint32_t type;            // 1 Alterac Valley, 2 Warsong Gulch, 3 Arathi Basin, 32 random... 0: slot unused
  uint32_t map;
  uint32_t time_ms;         // Queued: waited. Invited: left to enter. In progress: elapsed.
  uint8_t status;           // 0 none, 1 queued, 2 invited, 3 in progress
  uint8_t team;             // In progress: 1 alliance, 0 horde
  uint16_t pad;
};

struct ObsObject {          // 32 bytes
  uint64_t guid;
  uint32_t entry;
  float x, y, z;
  float distance;
  uint8_t type;             // 3 chest, 10 a thing to click, 2 quest giver...
  uint8_t ready;            // In its resting state: not already opened or in use.
  uint8_t marked;           // The server marks it as usable by this character now (a quest wants it).
  uint8_t flags;            // The low byte of its own flags: 1 in use, 2 locked, 4 only under a condition, 16 not selectable.
};

struct ObsUnit {            // 152 bytes
  uint64_t guid;
  uint64_t target;          // Who it is targeting.
  uint32_t entry;           // Creature template; 0 for players.
  uint32_t health, max_health;
  uint32_t power, max_power;
  uint32_t unit_flags, npc_flags, dynamic_flags, faction;
  uint32_t casting_spell;
  float cast_remaining_s;
  float x, y, z;            // World position now.
  float distance;           // Yards from this character.
  float bearing;            // Radians off this character's facing; 0 is dead ahead, + is left.
  float orientation;
  float combat_reach;
  uint8_t level;
  uint8_t is_player;
  uint8_t power_type;
  uint8_t moving;
  uint8_t unit_class;
  uint8_t race;
  uint8_t targeting_me;
  uint8_t in_party;
  uint8_t quest_status;     // 0 none 2 low-level quest on offer 5 unfinished quest of ours 8 quest on offer 10 will pay out
  uint8_t hostile;          // Its faction is an enemy of ours. In a crowd, hostile units are listed first.
  uint8_t in_sight;         // The server's line of sight to it: 1 clear, 2 blocked, 0 unknown. Filled within 45 yards, for a recorder or an advisor.
  uint8_t ffa;              // Marked free-for-all: marked too, we and it are enemies whatever the faction. Was padding.
  uint8_t pad[4];
  ObsAura auras[kUnitAuraSlots];
};

struct ObsMember {          // 64 bytes
  uint64_t guid;
  uint32_t health, max_health;  // From the unit when in view, else from party stats (may be 0).
  uint32_t power, max_power;
  float x, y, z;            // z is 0 when the member is out of view.
  float distance;           // Flat distance when out of view.
  uint8_t online;
  uint8_t in_view;
  uint8_t dead;
  uint8_t power_type;
  uint8_t level;
  uint8_t unit_slot;        // Index into units[] when in view, else 255.
  uint8_t is_leader;
  uint8_t has_position;
  char name[16];            // NUL-padded.
};

struct Observation {
  uint32_t magic;
  uint16_t version;
  uint16_t unit_count;
  uint32_t size;            // sizeof(Observation)
  uint32_t map;
  uint64_t tick;            // Counts this character's brain ticks.
  uint64_t time_ms;         // Monotonic, this machine.
  uint64_t guid;
  uint64_t attack_target;   // Auto-attack target the server last confirmed, or 0.
  uint64_t party_leader;    // 0 when not in a group.
  float x, y, z, orientation;
  uint32_t health, max_health;
  uint32_t power, max_power;
  uint32_t casting_spell;
  float cast_remaining_s;
  float move_remaining_yd;  // Left on the current path; 0 when standing.
  float run_speed;
  uint8_t level, unit_class, race, power_type;
  uint8_t moving, attacking, rooted, in_combat;   // rooted: cannot walk now (rooted, feared, charmed, moved by the server).
  uint8_t dead;
  uint8_t party_count;      // Members in party[], this character not counted.
  uint8_t is_leader;
  uint8_t pending_invite;   // Someone has invited this character to a group.
  uint32_t money;           // Copper.
  uint32_t base_mana;
  uint8_t quest_count;      // Quests in the log, which may exceed the slots below.
  uint8_t item_count;       // Items held, likewise.
  uint8_t free_slots;       // Empty bag slots.
  uint8_t ghost;            // Released from the body; `dead` is the body lying where it fell.
  ObsBar bar[kBarSlots];
  ObsPress presses[kPressSlots];
  ObsLoot loot;
  ObsCorpse corpse;
  ObsBattlefield battlefields[kBattlefieldSlots];
  ObsErrand errands[kErrandSlots];
  ObsQuest quests[kQuestSlots];
  ObsItem items[kItemSlots];
  ObsObject objects[kObjectSlots];
  ObsAura auras[kSelfAuraSlots];
  ObsMember party[kPartySlots];
  ObsUnit units[kUnitSlots];
};

enum ActionKind : uint8_t {
  kNone = 0,
  kMoveTo = 1,       // x, y, z
  kApproach = 2,     // guid; param = stop distance in yards
  kStop = 3,
  kFace = 4,         // param = radians
  kFaceUnit = 5,     // guid
  kCast = 6,         // spell; guid (0 = self/untargeted); flags bit 0: ground target at x, y, z
  kCancelCast = 7,   // spell
  kAttack = 8,       // guid
  kStopAttack = 9,
  kAcceptInvite = 10,
  kDeclineInvite = 11,
  kLeaveParty = 12,
  kLoot = 13,        // guid: open it, take everything, close it
  kUseItem = 14,     // guid: an item held; target: a unit or object to use it on, or 0
  kEquip = 15,       // guid: an item held; spell: worn slot + 1, or 0 for the server's choice
  kVendorList = 16,  // guid: the vendor; its list arrives as an errand
  kSell = 17,        // guid: an item held; param: how many (0 all); to the vendor last listed
  kBuy = 18,         // spell: item entry; param: how many; from the vendor last listed
  kRepair = 19,      // guid: the vendor; target: one item to mend, or 0 for everything
  kQuestHello = 20,  // guid: the quest giver
  kQuestAccept = 21, // guid: the quest giver; spell: quest id
  kQuestTurnIn = 22, // guid: the quest giver; spell: quest id; param: which reward (from 0)
  kRelease = 23,     // leave the body for the graveyard
  kReclaim = 24,     // take the body back
  kSpiritHealer = 25,// guid: the spirit healer
  kTrainerList = 26, // guid: the trainer
  kLearn = 27,       // spell: from the trainer last listed
  kBgJoin = 29,      // spell: battleground type; flags bit 0: with the whole party
  kBgEnter = 30,     // spell: type, or 0 for whichever invitation stands
  kBgLeave = 31,     // spell: type or 0; declines, leaves the queue, or leaves the battle
  kSpiritQueue = 32, // guid: a battleground spirit guide
  kBind = 44,        // guid: an innkeeper; makes that inn our home
  kWatchSpell = 34,  // spell: put it on the bar if there is room; flags bit 0: take it off
  kCancelAura = 37,  // spell: drop one of our own auras (a form, Ice Block)
  kTaxiAsk = 98,     // guid: a flight master; shows the nodes we know (and learns his)
  kUnequip = 100,    // guid: a piece we wear: into any free bag place
  kRaiseSelf = 101,  // dead, not released: up by the soulstone or ankh the server holds for us
  kWalkMode = 102,   // spell: 1 walking pace, 0 running; holds for later moves
  kTaxiGo = 99,      // guid: the flight master last asked; spell: the node to fly to
  kEmote = 97,       // spell: a text emote id (EmotesText.dbc: cheer 21, dance 34, wave 101); guid: at whom, or 0
  kDestroyItem = 40, // guid: an item we hold; param: how many of the stack (0: all). Gone for good.
  kPetCommand = 41,  // spell: 0 stay, 1 follow, 2 attack (guid: the target), 3 abandon; 16 passive, 17 defensive,
                     // 18 aggressive; 100 and up: the pet casts that spell of its own (guid: its target, 0 for
                     // none); param 1 or -1 with it: switch that spell's autocast on or off instead.
                     // To the pet or demon we have out; refused when there is none.
  kPuppetMove = 56,  // x, y, z: walk the creature we control (a Possess, an orb) there. Refused when we control none.
  kPuppetStop = 57,  // The creature we control stands still.
  kDropQuest = 38,   // spell: a quest id in our log; abandons it
  kSetButton = 39,   // param: action-bar slot 0-143; spell: what to put there (0 clears); flags: 0 spell, 0x80 item
  kDismount = 36,    // get off the mount
  kRoll = 43,        // guid: the loot source of a roll offer; spell: its slot; param: 0 pass, 1 need, 2 greed, 3 disenchant
  kSetPvp = 42,      // param: 1 flags us for player-versus-player combat, 0 asks to drop the flag
  kSetAmmo = 35,     // spell: the item id of the ammunition to shoot
  kLearnTalent = 33, // spell: talent id (Talent.dbc); takes its next rank
  kUseObject = 28,   // guid: a game object; opened the way the game client would
  // The post. guid: the mailbox (a game object). Sending a mail carries text and does not fit here: ActionSink::mail_send.
  kMailList = 45,    // its list arrives as an errand
  kMailTake = 46,    // spell: mail id from the last list; takes its money and every item
  kMailDelete = 47,  // spell: mail id; whatever is still attached goes with it
  kMailReturn = 48,  // spell: mail id; back to whoever sent it
  kMailCheck = 54,   // asks the server whether unread mail waits (no mailbox needed); the answer is not an errand
  // The auction house. guid: the auctioneer. Searching and selling do not fit here: ActionSink::auction_search, auction_sell.
  kAuctionHello = 49,
  kAuctionMine = 50, // what we have up for sale, as an errand
  kAuctionBids = 51, // what we are the high bidder on
  kAuctionBid = 52,  // spell: auction id; target: copper offered (the buyout price or more buys it)
  kAuctionCancel = 53, // spell: auction id, one of ours
  kStandState = 70,    // spell: 0 stand, 1 sit. The server stands us again when we move.
  kSwimTo = 90,        // x, y, z: straight through water to a point in it
  kSplitItem = 91, // guid: a stack we hold; param: how many to move into an empty bag slot as a new stack.
  kResetInstances = 92, // the portrait menu's "reset all instances": the leader's, outside, for dungeons not saved
  kTalentWipe = 93,    // says yes to the trainer's offer to unlearn all talents for its price (wb.talent_wipe_cost)
  kUnlearnSkill = 94,  // spell: a skill's id; gives up that profession and all its recipes, for good
  kGossipSelect = 55,  // guid: the creature; spell: the option's index from its last menu
  kActionKinds = 58
};
constexpr uint8_t kActionGroundTarget = 0x01;
constexpr uint8_t kActionTradeTarget = 0x02;   // kCast: on the item in the other side's not-traded slot

struct Action {             // 48 bytes
  uint8_t kind;
  uint8_t flags;
  uint16_t pad;
  uint32_t tag;             // Brain's own label; comes back on the press.
  uint32_t spell;
  float param;
  uint64_t guid;
  float x, y, z;
  uint32_t pad2;
  uint64_t target;          // A second guid, for actions that need one.
};

// What a policy can also ask for and the Observation has no room for. A
// separate block, so nothing that reads an Observation changes: it is built
// only for a reader that wants it (the recorder, an inference service, which
// gets it behind the Observation in the same datagram), never for a Lua tick.
constexpr uint32_t kSensesMagic = 0x31534e53;       // "SNS1"
constexpr uint16_t kSensesVersion = 1;
constexpr int kSpellSlots = 64;     // The spellbook's buttons, by spell id.
constexpr int kFullAuraSlots = 12;  // Per unit: our own first, then harmful, then the rest.
constexpr int kStateSlots = 96;     // World states, by id.

struct ObsSpell {           // 32 bytes
  uint32_t spell;           // The highest rank known of each spell that can be pressed.
  float cooldown_s;         // Server-stated cooldown left; 0 when none is known.
  float since_press_s;      // How long ago we last pressed it, it last launched, and it was
  float since_launch_s;     //   last refused; -1 when that has not been seen.
  float since_fail_s;
  uint32_t cost;            // In power units, for this character.
  uint16_t cast_ms;
  uint8_t range;            // Yards.
  uint8_t fail_reason;      // Of the last refusal.
  uint8_t power_type;
  uint8_t pad[3];
};

struct ObsWorldState {      // 8 bytes
  uint32_t id;              // 0: slot unused.
  int32_t value;
};

struct Senses {
  uint32_t magic;
  uint16_t version;
  uint8_t spell_count;      // Buttons known, which may exceed the slots.
  uint8_t state_count;      // World states held, likewise.
  uint32_t size;            // sizeof(Senses)
  uint32_t channel_spell;   // What we are channelling.
  uint64_t combo_target;
  uint64_t pet;             // Our summoned pet, or 0.
  uint8_t combo_points;
  uint8_t mounted;
  uint8_t pad[6];
  ObsSpell spells[kSpellSlots];
  ObsAura unit_auras[kUnitSlots][kFullAuraSlots];   // Of Observation::units, slot for slot.
  ObsWorldState states[kStateSlots];
};

// Body of a bus::kActions datagram: this header, then `count` Actions.
struct ActionsHeader {      // 16 bytes
  uint32_t magic;
  uint16_t version;
  uint16_t count;
  uint64_t tick;            // The observation tick being answered.
};

// Body of a bus::kAdvice datagram: what an inference service would press.
constexpr uint32_t kAdviceMagic = 0x31564441;       // "ADV1"
constexpr uint16_t kAdviceVersion = 1;
struct Advice {             // 32 bytes
  uint32_t magic;
  uint16_t version;
  uint16_t pad;
  uint32_t spell;           // 0: press nothing.
  float confidence;         // 0 to 1, the service's own estimate. With spell 0: above 0 the service says "wait now"
                            // (it leads this life), 0 it has nothing to say and the policy plays as it would alone.
  uint64_t target;          // 0: at nobody (a spell that needs no target).
  uint64_t tick;            // The observation tick it was computed for.
};

#pragma pack(pop)

static_assert(sizeof(Advice) == 32);
static_assert(sizeof(ObsAura) == 12);
static_assert(sizeof(ObsBar) == 28);
static_assert(sizeof(ObsLoot) == 24);
static_assert(sizeof(ObsPress) == 24);
static_assert(sizeof(ObsUnit) == 152);
static_assert(sizeof(ObsErrand) == 32);
static_assert(sizeof(ObsQuest) == 80);
static_assert(sizeof(ObsItem) == 32);
static_assert(sizeof(ObsMember) == 64);
static_assert(sizeof(ObsCorpse) == 24);
static_assert(sizeof(Observation) == 128 + 28 * kBarSlots + 24 * kPressSlots + 24 + 24 + 32 * kErrandSlots +
                                         16 * kBattlefieldSlots + 80 * kQuestSlots + 32 * kItemSlots + 32 * kObjectSlots + 12 * kSelfAuraSlots +
                                          64 * kPartySlots + 152 * kUnitSlots);
static_assert(sizeof(Action) == 48);
static_assert(sizeof(ObsObject) == 32);
static_assert(sizeof(ObsBattlefield) == 16);
static_assert(sizeof(ActionsHeader) == 16);
static_assert(sizeof(ObsSpell) == 32);
static_assert(sizeof(Senses) == 40 + 32 * kSpellSlots + 12 * kUnitSlots * kFullAuraSlots + 8 * kStateSlots);

}  // namespace wb::brain
