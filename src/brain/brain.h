// The seam between a character's body and whatever decides for it.
//
// Each tick the harness builds one Observation and hands it to the brain.
// The brain answers with Actions, at once or later. The harness carries out
// every action as asked and reports what happened through the next
// observations; it does not second-guess them.
#pragma once
#include <array>
#include <functional>
#include <memory>
#include <string>
#include <string_view>
#include <vector>

#include "brain/contract.h"
#include "bus/bus.h"
#include "data/spells.h"
#include "game/caster.h"
#include "game/errands.h"
#include "game/loot.h"
#include "game/mover.h"
#include "game/party.h"
#include "game/world.h"

namespace wb {
struct HeldItem;
void fill_item(brain::ObsItem& it, const HeldItem& h);   // One held item as the observation describes it.


// Where actions go. Returns the press id for a cast, 1 for any other action
// that was carried out, 0 for one that could not be (and why, in *why).
class ActionSink {
 public:
  virtual ~ActionSink() = default;
  virtual uint64_t act(const brain::Action& action, std::string* why = nullptr) = 0;
  // Invites a player to the group by name. Names do not fit the fixed Action.
  virtual bool invite(std::string_view /*name*/) { return false; }
  // Group management by its leader: 1 make the party a raid; 2 move the named member to subgroup a (0-7);
  // 3 set the loot rule a (0 free for all, 1 round robin, 2 master, 3 group, 4 need before greed) with the
  // named master looter (or empty) and quality threshold b. True when the request went out.
  virtual bool group_op(int /*op*/, std::string_view /*name*/, uint32_t /*a*/, uint32_t /*b*/) { return false; }
  // The post and the auction house, where a request carries text or more
  // numbers than an Action holds. Each returns the errand's id, or 0 and why.
  struct Letter {
    uint64_t mailbox = 0;
    std::string to, subject, body;
    uint32_t money = 0, cod = 0;       // Copper.
    std::vector<uint64_t> items;       // Item guids, at most 12.
  };
  virtual uint64_t mail_send(const Letter& /*letter*/, std::string* why = nullptr) { return unsupported(why); }
  virtual uint64_t auction_search(uint64_t /*npc*/, const AuctionQuery& /*query*/, std::string* why = nullptr) {
    return unsupported(why);
  }
  // count 0: the whole stack. minutes: 720, 1440 or 2880.
  virtual uint64_t auction_sell(uint64_t /*npc*/, uint64_t /*item*/, uint32_t /*count*/, uint32_t /*bid*/,
                                uint32_t /*buyout*/, uint32_t /*minutes*/, std::string* why = nullptr) {
    return unsupported(why);
  }
  // The bank: open it at this banker; put in a stack we hold; take out a stack that lies there. The errand's id, or 0 and why.
  // Or buy one more place for a bag there (no guid); hang a bag we have into such a place (slot 67-73, -1 the first without one).
  enum class Bank : uint8_t { open, deposit, withdraw, buy_place, hang_bag };
  virtual uint64_t bank(Bank /*what*/, uint64_t /*guid*/, int /*slot*/, std::string* why = nullptr) { return unsupported(why); }

 private:
  static uint64_t unsupported(std::string* why) {
    if (why) *why = "this body has no post, auction house or bank";
    return 0;
  }
};

class Brain {
 public:
  virtual ~Brain() = default;
  virtual const char* kind() const = 0;
  virtual void decide(const brain::Observation& observation, ActionSink& sink) = 0;
  // A brain that wants the Senses as well is handed them just before each decide.
  virtual bool wants_senses() const { return false; }
  // Goes up whenever a source file is loaded, so a recording can note what now decides.
  virtual uint64_t sources() const { return 0; }
  virtual void sense(const brain::Senses& /*senses*/) {}
  // A bus datagram that is not a control command. Returns true if consumed.
  virtual bool on_message(const bus::Message& /*message*/, ActionSink& /*sink*/) { return false; }
  // Someone invited this character to a group.
  virtual void on_invite(const std::string& /*from*/, ActionSink& /*sink*/) {}
  // The group is rolling for an item: mask has 1 pass, 2 need, 4 greed, 8 disenchant allowed.
  virtual void on_roll(uint64_t /*source*/, uint32_t /*slot*/, uint32_t /*item*/, uint8_t /*mask*/, ActionSink& /*sink*/) {}
  // Reloads the policy source, for brains that have one.
  virtual bool reload(std::string* error) { return *error = "this brain has nothing to reload", false; }
  // Structured input from the owner (`wb ctl <name> brain input <text>`).
  virtual bool input(std::string_view /*text*/, ActionSink& /*sink*/, std::string* error) {
    return *error = "this brain takes no input", false;
  }
  virtual std::string status() const { return ""; }
  // Where the policy's time went since the last call (or since load); the call starts a new window.
  virtual std::string profile() { return "this brain keeps no profile\n"; }
  // What its memory is spent on, the largest first; `lines` of them.
  virtual std::string memory(size_t /*lines*/) { return "this brain keeps no count of its memory\n"; }
};

// What a brain may reach besides the body it drives.
struct TalentView {   // What the character holds of its class's talents; not in the observation.
  std::function<uint32_t()> free_points;
  // The price in copper a trainer has just named for unlearning all talents (its gossip line, then
  // MSG_TALENT_WIPE_CONFIRM), -1 when none was named in the last minute.
  std::function<int64_t()> wipe_cost;
  std::function<uint8_t(const TalentInfo&)> rank;
  std::function<std::vector<TalentInfo>()> all;
};

struct TransportView {   // A scheduled transport in view, and where its timetable puts it now.
  uint64_t guid = 0;
  uint32_t entry = 0, map = 0, period_ms = 0, path_ms = 0;
  Vec3 at;
  bool waiting = false;
  bool lift = false;      // A lift or tram: on this map only, boarded on foot while it waits level with us.
  struct Stop { uint32_t map; Vec3 at; uint32_t arrive_in_ms, depart_in_ms; };   // depart < arrive: it is there now.
  std::vector<Stop> stops;
};

struct Heard {        // One line of what was said or done in earshot.
  uint64_t seq = 0, from = 0;
  const char* kind = "";   // say, party, raid, guild, yell, whisper, battleground, emote
  std::string name, text;
};

struct SeenCast {     // A cast some unit began or let go, as the server told us.
  uint32_t spell = 0;
  bool launched = false;   // false: it began (a cast time follows); true: it went off.
  uint32_t cast_time_ms = 0;
  uint64_t at_ms = 0;
};

struct BookView {     // The spellbook, cooldowns and any unit's auras; more than the observation's slots hold.
  std::function<std::vector<uint32_t>()> known;
  // How many spells are known, plus a million for each that took another's place, so that it
  // changes with the book: a new rank leaves the bare number as it was. 0 only when none is known.
  std::function<double()> known_mark;
  std::function<uint32_t()> self_raise;   // What would raise us by ourselves (a soulstone, an ankh); 0: nothing.
  std::function<std::vector<Heard>(uint64_t)> heard;    // Lines after that sequence number, oldest first.
  std::function<uint64_t(uint32_t)> cooldown_ms;         // Server-stated time left; 0 when none is known.
  std::function<bool()> mounted;                         // Riding a mount now.
  std::function<std::vector<CombatEvent>(double)> blows;   // Who struck or healed whom in the last so many seconds, oldest first, as the server told it.
  std::function<bool(uint32_t*, uint32_t*, uint32_t*, uint64_t*)> honor;   // Honor points, arena points, honorable kills in all, honor credited since login.
  std::function<bool()> flying;                          // On a flight path now: the server carries us.
  // Would the server call that spot on our map (null: where we stand) outdoors: 1 yes, 0 no,
  // -1 when the realm's vmaps are not at hand. Mounts and travel forms are refused indoors.
  std::function<int(const Vec3*)> outdoors;
  std::function<bool(Vec3*, float)> walkable;   // Moves the point to the nearest mesh point within the radius.
  std::function<bool()> walking;    // At walking pace (wb.walk), standing or moving.
  std::function<bool()> swimming;   // In water too deep to stand in: no mount stays on here.
  // A mirror timer while the server runs one (0 fatigue, 1 breath, 2 fire): seconds left and its full length.
  std::function<bool(int, float*, float*)> mirror;
  // The liquid over a point (terrain or building): its surface and its bed.
  std::function<bool(const Vec3&, float*, float*)> water;
  // The creature the server has given us control of (Possess and the like): its guid, 0 for none, and
  // where our own movement reports last put it; `moving` while it walks.
  std::function<uint64_t(Vec3* at, bool* moving)> puppet;
  // Would the server find the line from us clear, to that unit (`at` null) or to that spot on
  // the ground: 1 yes, 0 no, -1 when the realm's vmaps are not at hand or the unit is not in view.
  std::function<int(uint64_t, const Vec3*)> sight;
  // The server's last word on how a creature took us (SMSG_AI_REACTION: 0 alert, it half notices and
  // turns to look; 2 hostile, it attacks): seconds since, -1 for none in the last minute; `what` the word.
  std::function<double(uint64_t, uint32_t* what)> reaction;
  // The same between two places: somebody of our size at each.
  std::function<int(const Vec3&, const Vec3&)> sight_between;
  std::function<std::vector<std::pair<uint32_t, uint8_t>>()> pet_spells;   // Id and state: 0x01 passive, 0x81 autocast off, 0xc1 on.
  std::function<std::string(uint64_t)> player_name;      // A player's name; empty until the server has answered (asked on a miss).
  std::function<std::vector<TransportView>()> transports;
  // Each answers empty when done or begun, else why not. The spots are in the transport's own frame.
  std::function<std::string(uint64_t, const std::vector<Vec3>&)> board;        // Stand at the first, walk to the others.
  std::function<std::string(const Vec3*, const std::vector<Vec3>&)> alight;    // Walk by these, then step off to that place.
  std::function<std::string(const std::vector<Vec3>&)> deck_walk;
  std::function<bool(Vec3* at, bool* walking)> deck;                           // Where we stand on it; false when not aboard.
  std::function<bool(uint64_t, const Vec3& world, Vec3* out)> deck_offset;     // A place in the world as the transport's frame has it now.
  std::function<uint64_t()> riding;
  std::function<uint64_t(int* seat)> vehicle;             // Whose vehicle we sit on; 0: none.
  std::function<std::string(uint64_t)> board_player;      // Asked for; empty when sent, else why not.
  std::function<std::string()> leave_vehicle;
  // Our own bobber in the water: its guid (0: none), where it is, and how long ago the fish bit (-1: not yet).
  std::function<uint64_t(Vec3*, int64_t*)> bobber;
  // What matters beyond the unit slots of the observation, nearest first: living hostile creatures, creatures in a
  // fight with one of us or our pets, and the dead we may loot or have tapped. For Lua's obs.units, which goes on
  // after the slots; the contract's slots are untouched. Filled each tick; null where nobody keeps it.
  const std::vector<brain::ObsUnit>* beyond = nullptr;
  // Is a player of that name (our own faction) logged in: 1 yes, 0 no, -1 not known yet. Asked of the server's
  // who list when the answer is older than max_age_s; the answer comes a tick or more later.
  std::function<int(const std::string&, float max_age_s)> online;
  // Something worth seeing is about to happen here, or happens now: what (a short word), and for how many seconds.
  std::function<void(const std::string&, double)> show;
  // How many have our picture open now: a stream camera, a recorder.
  std::function<size_t()> watchers;
  std::function<bool(uint32_t*, uint32_t*)> played;        // Seconds played, in all and at this level; false until the server has said.
  // An offer standing before us: kind 0 a resurrection, 1 a summons. Who offers (guid, and the name
  // when the server gave one) and, for a summons, the seconds left to answer. False when none stands.
  std::function<bool(int, uint64_t*, std::string*, uint32_t*)> offer;
  // A trade with another player. trade_state: who with, the stage (1 they ask us, 2 we ask them,
  // 3 the window is open), whether each side has accepted, and how the last trade ended (the
  // server's status: 8 complete, 3 cancelled, 10 too far, 0 none yet). trade_do: verb 0 ask `arg`
  // (a player guid), 1 agree to open, 2 put the held item `arg` (guid or item id) in the next
  // slot, 3 accept, 4 cancel, 5 `arg` copper on our side, 6 show the held item `arg` in the slot
  // that is not traded; false when it does not apply or was not sent.
  std::function<std::vector<brain::ObsItem>()> all_items;   // Everything held, worn first: no 64-entry limit.
  // The bank's empty places, how many places for a bag are bought (7 at most), and what the next costs; next_price 0: none left, or unknown.
  struct BankRoom { uint32_t free_slots = 0, bag_places = 0, next_price = 0; };
  std::function<std::vector<brain::ObsItem>(BankRoom*)> bank_items;   // What lies in the bank, never part of the above.
  std::function<bool(uint64_t*, int*, bool*, bool*, int*)> trade_state;
  std::function<bool(int, uint64_t)> trade_do;
  // trade_side(side, out): what side 0 (ours) or 1 (theirs) shows in the open
  // trade window, as the server last sent it. False when no window is open.
  // `spell` is cast on the other side's slot 6, the one not traded, when both accept.
  struct TradeSide { uint32_t gold = 0, spell = 0; uint32_t entry[7] = {}, count[7] = {}, enchant[7] = {}; };
  std::function<bool(int, TradeSide*)> trade_side;
  // The permanent enchantment on an item we hold, by its guid; 0 for none.
  std::function<uint32_t(uint64_t)> enchant_of;
  std::function<bool(int, bool)> answer_offer;           // Accept or decline it; false when none stands or not sent.
  std::function<uint32_t(uint32_t)> self_field;          // One of our own update fields; 0 when not known.
  std::function<int()> pet_mood;                         // A hunter pet's happiness: 1 unhappy, 2 content, 3 happy; 0 when not known.
  std::function<uint64_t(int)> pet;                      // 0: our pet or demon; 1: our companion. 0 when none is out.
  std::function<bool(uint32_t)> unfriendly;
  std::function<bool(uint32_t)> friendly;   // Faction template friendly to ours.
  std::function<std::vector<std::pair<uint32_t, uint32_t>>()> uses;   // Spell, times it has gone off this run.
  std::function<uint32_t(uint32_t)> button;                // Action-bar slot 0-143: id | type << 24; 0 empty.              // That faction template is an enemy of ours.
  std::function<std::pair<uint32_t, uint32_t>()> xp;     // Experience now, and what the next level takes.
  std::function<void(const std::vector<std::array<float, 3>>&)> avoid;   // x, y, radius: routes go round these.
  // From a point (nullptr: from where we stand) to a goal on this map.
  std::function<bool(const Vec3* from, const Vec3&, std::vector<Vec3>*, float*, bool*, std::string*)> path;
  // The spell that unit is channelling and the seconds it has left (-1 when no
  // end is known), or 0 when it channels nothing.
  std::function<uint32_t(uint64_t, double*)> channel;
  // The aura states the server reports for a unit (state n is bit n-1 of the
  // mask); false when the unit is not known.
  std::function<bool(uint64_t, uint32_t*)> aura_state;
  // Our own standing totems: what the server said when each was placed — the slot, the
  // spell, the seconds left — and where it stands once the server has shown us its object.
  std::function<std::vector<StandingTotem>()> totems;
  // Every other member of the party or raid, however large.
  std::function<std::vector<std::pair<uint64_t, std::string>>()> group;
  // The same members with what is known of each: from sight when in view, else from the
  // server's member reports (no height, and nothing until the first report).
  struct Member {
    uint64_t guid = 0;
    std::string name;
    bool online = false, in_view = false, known = false, dead = false, has_position = false;
    uint8_t subgroup = 0, flags = 0, unit_class = 0, power_type = 0;
    uint32_t health = 0, max_health = 0, power = 0, max_power = 0, level = 0, zone = 0;
    float x = 0, y = 0, z = 0, distance = -1;
  };
  struct Roster {
    bool in_group = false, raid = false;
    uint8_t subgroup = 0, loot_method = 0;
    uint64_t leader = 0, master_looter = 0;
    std::vector<Member> members;
  };
  std::function<Roster()> roster;
  // Every unit in sight that is hostile and can be attacked, or is targeting this character or one
  // of its group: no slot limit, nearest first. For a raid, where the observation's slots are few.
  struct Foe {
    uint64_t guid = 0, target = 0;
    uint32_t entry = 0, health = 0, max_health = 0, casting_spell = 0, level = 0;
    float x = 0, y = 0, z = 0, distance = 0, cast_remaining_s = 0;
    bool is_player = false, dead = false, in_combat = false, on_group = false, hostile = false;
  };
  std::function<std::vector<Foe>(float)> foes;
  // Every game object the server has shown us within the range, nearest first: the
  // observation holds sixteen within 80 yards.
  std::function<std::vector<brain::ObsObject>(float)> objects;
  // A creature's threat list as the server sent it, most first; false when it has sent none.
  struct Threat {
    uint64_t holder = 0;
    float age_s = 0;
    std::vector<std::pair<uint64_t, uint32_t>> list;
  };
  std::function<bool(uint64_t, Threat*)> threat;
  std::function<bool(brain::Advice*, uint64_t*)> advice;   // The newest from an inference service, and its age in ticks.
  std::function<bool(uint64_t*)> advice_waits;           // The newest answer says "wait now", and its age in ticks.
  std::function<bool(std::string_view)> advised;         // Counts what became of advice (Advisor::kNotes).
  std::function<uint8_t(uint64_t)> combo;                // Combo points held on that unit.
  std::function<std::vector<SeenCast>(uint64_t, uint64_t)> casts;   // A unit's casts since a time (ms), oldest first.
  std::function<std::vector<Aura>(uint64_t)> auras;      // Every aura the world model holds for a unit.
};

struct BrainContext {
  Bus* bus = nullptr;
  std::string runtime_dir;
  std::string name;   // The character's name.
  uint64_t guid = 0;
  const SpellData* spells = nullptr;
  const Errands* errands = nullptr;  // For the vendor list and quest dialogue, which are not in the observation.
  const TalentView* talents = nullptr;
  const BookView* book = nullptr;
};

// "none", "lua:<script path>" or "external:<socket path>". Returns null with
// *error set for an unusable spec; "none" returns null with *error empty.
std::unique_ptr<Brain> make_brain(const std::string& spec, const BrainContext& context,
                                  std::string* error);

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
                       const Party& party, const std::vector<uint32_t>& bar, uint64_t tick, uint64_t now_ms,
                       brain::Observation* out, Looter* looter = nullptr,
                       const SpellData* spells = nullptr, Errands* errands = nullptr,
                       std::vector<brain::ObsUnit>* beyond = nullptr);

// A short human-readable rendering, for `wb ctl <name> obs`.
std::string observation_text(const brain::Observation& observation);

}  // namespace wb
