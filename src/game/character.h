// One character: its login, its world connection, its place on the peer bus.
//
// A Character owns no thread and no global state; it is driven entirely by
// the Loop it is given. `wb run` normally hosts one per process, but any
// number can share a loop, which is how a whole population of background
// characters fits in a handful of processes.
#pragma once
#include <deque>
#include <array>
#include <functional>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

#include "base/disk.h"
#include "base/loop.h"
#include "bus/bus.h"
#include "brain/advisor.h"
#include "brain/brain.h"
#include "brain/recorder.h"
#include "brain/senses.h"
#include "game/caster.h"
#include "game/config.h"
#include "game/errands.h"
#include "game/items.h"
#include "game/loot.h"
#include "game/mover.h"
#include "game/names.h"
#include "game/party.h"
#include "nav/nav.h"
#include "spectator/activity.h"
#include "spectator/spectator.h"
#include "game/step_check.h"
#include "game/world.h"
#include "net/auth.h"
#include "net/warden.h"
#include "net/world_socket.h"

namespace wb {

struct CharacterSummary {
  uint64_t guid = 0;
  std::string name;
  uint8_t race = 0, cls = 0, gender = 0, level = 0;
  uint32_t zone = 0, map = 0;
  float x = 0, y = 0, z = 0;
};

struct SightInfo;
class Character : public ActionSink {
 public:
  enum class State {
    idle,
    authenticating,   // authserver SRP6 + realm list
    connecting,       // TCP to the world server, awaiting its challenge
    world_auth,       // CMSG_AUTH_SESSION sent
    selecting,        // CMSG_CHAR_ENUM sent
    entering,         // CMSG_PLAYER_LOGIN sent
    in_world,
    logging_out,
    waiting_retry,
    stopped,
  };

  Character(Loop& loop, Config config);
  ~Character();

  // List-only mode stops after printing the account's characters.
  void set_list_only(bool on) { list_only_ = on; }

  // Create mode makes the configured character instead of playing it: read
  // the roster, send exactly one create request, then read the roster back.
  // The request is never replayed; an unanswered one is reported as UNKNOWN.
  void set_create(uint8_t race, uint8_t cls, uint8_t gender) {
    creating_ = true;
    create_race_ = race;
    create_class_ = cls;
    create_gender_ = gender;
  }
  const std::string& create_result() const { return create_result_; }

  bool start(std::string* error);
  // Logs out cleanly when in the world. Idempotent.
  void stop();
  // Runs once, from the loop, when the character has fully stopped, whether
  // by stop(), a `quit` command or a permanent failure.
  void on_stopped(std::function<void()> fn) { stopped_ = std::move(fn); }

  State state() const { return state_; }
  const std::string& name() const { return config_.character; }
  const std::vector<CharacterSummary>& roster() const { return roster_; }
  const World& world() const { return world_; }
  World& world() { return world_; }
  bool failed() const { return failed_; }
  // What plays it. Before the login too: the restart script hands the policy over first.
  bool set_brain(const std::string& spec, std::string* error);

 private:
  // Session lifecycle.
  void begin_login();
  void on_auth(const AuthResult& result, const std::string& error);
  void drop(const std::string& reason, bool fatal = false);
  void finish_stop();
  void set_state(State state);
  uint32_t ticks() const;

  // Inbound packets.
  void on_packet(uint16_t opcode, ByteView body);
  void on_auth_challenge(ByteView body);
  void on_auth_response(ByteView body);
  void on_char_enum(ByteView body);
  void on_login_verify(ByteView body);
  void on_warden(ByteView body);
  void on_chat(ByteView body);
  void on_name_query(ByteView body);
  void on_pet_name(ByteView body);
  void on_who(ByteView body);
  int online(const std::string& name, float max_age_s);
  void on_teleport_ack(ByteView body);
  void on_new_world(ByteView body);
  Vec3 self_position();
  std::string world_text();
  std::string near_text(float radius);
  std::string go_to(const Vec3& goal, bool dry_run);
  // Scheduled transports: where one is by its timetable, stepping aboard, stepping off.
  bool transport_now(uint64_t guid, TransportView* out);
  // Where a transport is this moment and which way it faces, by its timetable.
  bool transport_place(uint64_t guid, Vec3* at, float* facing);
  // `spots`, in the transport's frame: where to stand, and further ones to walk to from there.
  std::string board(uint64_t guid, const std::vector<Vec3>& spots);
  std::string deck_walk(const std::vector<Vec3>& spots);
  std::string board_player(uint64_t guid);   // Into a seat of that player's vehicle, and out of it.
  std::string leave_vehicle();
  // `by`: points on deck to walk along first, the last being where one steps off.
  std::string alight(const Vec3* at, const std::vector<Vec3>& by);
  void place_self_from_world();
  std::string approach(uint64_t guid, float stop_yards);
  std::string presses_text(size_t count);
  std::string auras_text(uint64_t guid);
  std::string combat_text(size_t count, size_t skip = 0);
  bool on_melee_packet(uint16_t opcode, ByteView body);
  bool attack(uint64_t guid);
  void brain_tick();
  std::string brain_text();

 public:
  // ActionSink: carries out one action exactly as asked.
  uint64_t act(const brain::Action& action, std::string* why = nullptr) override;
  bool invite(std::string_view name) override;
  bool group_op(int op, std::string_view name, uint32_t a, uint32_t b) override;
  uint64_t mail_send(const Letter& letter, std::string* why = nullptr) override;
  uint64_t auction_search(uint64_t npc, const AuctionQuery& query, std::string* why = nullptr) override;
  uint64_t auction_sell(uint64_t npc, uint64_t item, uint32_t count, uint32_t bid, uint32_t buyout, uint32_t minutes,
                        std::string* why = nullptr) override;
  uint64_t bank(Bank what, uint64_t guid, int slot, std::string* why = nullptr) override;
  uint32_t next_bank_place_price(uint32_t bought) const;   // In copper; 0 when none is left or the price is not known.

 private:
  void send_ping();
  // Whether the server takes our steps (step_check.h), and the way out when it does not.
  bool on_own_place(ByteView body);
  void log_in_afresh();

  // Chat.
  bool send_chat(uint32_t type, uint32_t language, std::string_view target, std::string_view text);
  uint32_t native_language() const;
  void with_name(uint64_t guid, std::function<void(const std::string&)> fn);
  void on_addon_message(uint64_t sender, std::string_view text);

  // Peer bus.
  void on_bus(const bus::Message& message, const sockaddr_un& from, socklen_t from_len);
  std::string ctl(std::string_view command);
  std::string status_text();

  Loop& loop_;
  Config config_;
  bool list_only_ = false;
  bool failed_ = false;
  bool one_shot() const { return list_only_ || creating_; }
  void finish_create(bool ok, std::string result);

  enum class CreatePhase { before, sent, readback };
  bool creating_ = false;
  CreatePhase create_phase_ = CreatePhase::before;
  uint8_t create_race_ = 0, create_class_ = 0, create_gender_ = 0;
  std::string create_result_;

  State state_ = State::idle;
  bool stopping_ = false;
  std::function<void()> stopped_;
  uint64_t started_ms_;
  uint64_t state_since_ms_;
  uint32_t retries_ = 0;
  std::string last_error_;
  Loop::TimerId retry_timer_ = 0, ping_timer_ = 0, stop_timer_ = 0, watchdog_timer_ = 0;

  std::unique_ptr<AuthClient> auth_;
  std::unique_ptr<WorldSocket> conn_;
  std::unique_ptr<Warden> warden_;
  AuthResult session_;
  Realm realm_;
  bool direct_ = false, direct_failed_ = false;  // Connecting to WB_WORLD_DIRECT; it did not answer last time.

  std::vector<CharacterSummary> roster_;
  CharacterSummary self_;
  World world_;
  Mover puppet_;            // A creature the server gave us control of (Possess); placed only while it lasts.
  Mover mover_;
  uint64_t puppet_guid_ = 0;
  bool mover_placed_ = false;
  Vec3 still_at_{};           // Where we were when we last moved a step, and when that was.
  uint64_t still_since_ms_ = 0;
  std::string last_move_;
  // Where we were, once a second for the last minute, and what moved us other than our own legs. Written to the log
  // when a route finds us shut in (route_shut_in), so that a fall through the ground can be traced to its cause.
  struct Trail { uint64_t ms; Vec3 at; std::string what; };
  std::deque<Trail> trail_;
  uint64_t trail_said_ms_ = 0;
  void trail(const Vec3& at, const std::string& what);
  void route_shut_in(const NavMap::Path& path);
  // Shut in (thrown onto a rim, dropped into a gap): a way off without the mesh. True when *path now leads
  // straight to ground nearby from which the goal is reached, and on from there.
  bool route_way_off(NavMap::Path* path);
  // A plain step: straight to a point within 25 yards, without the mesh, when nothing stands between. For one
  // whom the mesh has left no way (a gap in it, a spot under an edge). "moving: ..." or why not.
  std::string step_to(const Vec3& goal);
  std::string jump_to(const Vec3& goal);
  uint64_t way_off_ms_ = 0;
  Vec3 way_off_at_, way_off_goal_;    // The search under way there, or the one that found nothing.
  int way_off_next_ = 0;              // Which of its places is tried next.
  uint64_t way_off_none_ms_ = 0;      // When it had tried them all in vain.
  Caster caster_;
  Party party_;
  Looter looter_;
  Errands errands_;
  uint32_t score_ticks_ = 0;
  // Area triggers on the current map, and the ones the character is standing in.
  void check_area_triggers();
  std::vector<AreaTrigger> triggers_;
  uint32_t triggers_map_ = ~0u;
  uint32_t last_trigger_id_ = 0;   // The last area trigger reported to the server, and when.
  uint64_t last_trigger_ms_ = 0;
  std::vector<uint32_t> inside_triggers_;
  std::vector<uint32_t> arrival_triggers_;   // Triggers we landed beside; silent until we walk clear.
  uint64_t arrival_ms_ = 0;
  uint32_t trigger_resends_ = 0;   // Times the trigger we stand in was told again.
  // An approach keeps following its unit while that unit moves.
  uint64_t chase_guid_ = 0, chase_replans_ = 0, corpse_asked_ms_ = 0;
  float chase_range_ = 0;
  Vec3 chase_goal_;
  Loop::TimerId chase_timer_ = 0;
  std::string approach_once(uint64_t guid, float stop_yards);
  void chase_tick();
  void end_chase();
  std::string trainer_text();
  std::string talents_text();
  uint32_t free_talent_points() const;
  uint64_t wipe_guid_ = 0;      // The trainer that offered to unlearn our talents, its price, and when.
  uint32_t wipe_cost_ = 0;
  std::chrono::steady_clock::time_point wipe_at_{};
  uint8_t talent_rank(const TalentInfo& t) const;
  // Asks the server for the next rank of a talent. The server says nothing when it
  // refuses; the rank and the free points are where the outcome shows.
  bool learn_talent(uint32_t id, std::string* why);
  TalentView talent_view_;
  // The server's line of sight from us to a unit in view (`at` null) or to a spot on the ground:
  // 1 clear, 0 blocked, -1 not known; `info` says what was tested and what blocks.
  int sight_to(uint64_t guid, const Vec3* at, SightInfo* info);
  // Water a player cannot stand in is swum, a little under the surface; shallower is waded.
  static constexpr float kWadeYards = 1.4f, kSwimDepthYards = 1.2f;
  bool in_water(const Vec3& p) const;
  // The liquid over a point, from the terrain grid or from the building it is in: its surface and bed.
  bool liquid_at(const Vec3& p, float* level, float* floor) const;
  std::string swim_to(const Vec3& goal);
  mutable Vec3 swims_at_{};          // The mover asks ten times a second while we move: one answer serves
  mutable uint64_t swims_ms_ = 0;    // 300 ms within two yards.
  mutable bool swims_ = false;
  BookView book_view_;
  std::vector<brain::ObsUnit> beyond_;   // What matters beyond the observation's unit slots; see BookView::beyond.
  // The server's who list, asked for one name at a time (wb.online).
  struct Seen { uint64_t asked_ms = 0, answered_ms = 0; bool online = false; };
  std::unordered_map<std::string, Seen> who_;
  std::string who_asked_;      // The name in flight, lower case; empty: none.
  uint64_t who_sent_ms_ = 0;
  uint64_t observe_total_us_ = 0, tick_total_us_ = 0, upkeep_total_us_ = 0, upkeep_runs_ = 0;
  uint64_t giver_asked_ms_ = 0, giver_seen_creates_ = 0;
  uint32_t giver_seen_log_ = 0;
  uint64_t use_item(uint64_t item, uint64_t target, std::string* why, const Vec3* ground = nullptr);
  uint64_t use_object(uint64_t guid, std::string* how);
  std::string objects_text(float yards);
  bool item_arg(std::string_view text, uint64_t* guid);
  std::string errands_text();
  std::string quests_text();
  std::string vendor_text();
  std::string mail_text();
  std::string auctions_text(const AuctionPage& page);
  std::string post_command(std::string_view verb, std::string_view rest);
  std::string dialog_text();
  const SpellData* spells_ = nullptr;
  std::array<uint32_t, 144> buttons_{};   // The server's action bars for this character.
  Loop::TimerId names_timer_ = 0;
  void names_tick();
  std::string spell_label(uint32_t id) const;
  std::string unit_label(const Entity& e);
  uint64_t open_loot(uint64_t guid);   // A body, a chest, or a box in our own bags.
  std::string loots_text();
  std::string inventory_text();
  std::string bank_text();
  bool on_party_packet(uint16_t opcode, ByteView body);
  std::string group_text();
  // Auto-attack, as the server last confirmed it.
  uint64_t attack_target_ = 0;
  std::array<float, kSpeedCount> seen_speeds_{};   // The self entity's speeds when last copied to the mover.
  uint64_t combo_target_ = 0;   // Combo points and whom they are on, as the server last said.
  uint8_t combo_points_ = 0;
  uint64_t selected_ = 0;   // Whom the server shows us as targeting.
  bool attacking_ = false;
  std::string last_swing_error_;
  // Route planning runs on the loop; these say what that costs.
  uint64_t path_queries_ = 0, path_last_us_ = 0, path_max_us_ = 0, path_total_us_ = 0;
  bool find_path_timed(NavMap* nav, const Vec3& from, const Vec3& to, NavMap::Path* path, std::string* error);
  // Routes are planned off the loop. `then` runs at once when the answer
  // comes within a millisecond (any route over tiles already mapped), and
  // later otherwise; until then the character counts as moving. A new plan,
  // a stop, a teleport or a disconnect drops the one in flight.
  using RouteThen = std::function<void(bool ok, NavMap::Path& path, const std::string& error)>;
  enum : uint8_t { kRouteGoto = 1, kRouteApproach = 2 };
  void plan_route(const Vec3& from, const Vec3& goal, uint8_t kind, RouteThen then);
  void cancel_route();
  void halt(const std::string& why = "stopped");
  std::string finish_goto(bool ok, NavMap::Path& path, const std::string& error);
  std::string finish_approach(uint64_t guid, float stop_yards, const Vec3& goal, bool ok,
                              NavMap::Path& path, const std::string& error);
  // What others said where this character could hear it, newest last: the feed an agent reads.
  struct ChatLine {
    uint64_t seq, unix_ms, sender;
    uint8_t type;
    std::string name, text;
  };
  std::deque<ChatLine> chat_;
  uint64_t chat_seq_ = 0;
  uint64_t crowd_at_ms_ = 0;   // Players in view, for spacing position reports in a crowd.
  uint32_t crowd_ = 0;
  // Our pet's own spells as the server last listed them: id and state (0x01 passive, 0x81 autocast off, 0xc1 on).
  uint64_t pet_guid_ = 0;
  std::vector<std::pair<uint32_t, uint8_t>> pet_spells_;
  void on_pet_spells(ByteView body);
  uint64_t route_ticket_ = 0, routes_late_ = 0;
  // The server's mirror timers (0 fatigue, 1 breath, 2 fire): the value in ms when it was last told to us,
  // its maximum, its rate per millisecond (-1 while it runs down), and whether it is held.
  struct MirrorTimer { bool on = false; int32_t value = 0, max = 0, rate = 0; bool paused = false; uint64_t at_ms = 0; };
  MirrorTimer mirror_[3];
  bool mirror_now(int type, float* left_s, float* max_s) const;
  uint64_t trace_moves_until_ms_ = 0;   // 'trace' ctl: every route and halt is logged until then.
  std::vector<NavMap::Avoid> avoid_;   // Circles the brain wants its routes to go round.
  // The one route a brain last asked to see (wb.path): planned off the loop, read back when ready.
  struct Probe {
    Vec3 goal{}, from{};   // from: only for wb.path_from.
    uint64_t ticket = 0;
    bool ready = false, ok = false;
    NavMap::Path path;
    std::string error;
  } probe_, probe_from_;
  uint8_t route_kind_ = 0;
  Vec3 route_goal_{};
  uint64_t route_guid_ = 0;
  std::string route_reply_;
  // The last approach that could get no closer: answered at once while neither of us has moved, since the
  // answer worked out off the loop comes back with nobody reading it (a vendor on a hill, 25 Dec 2026).
  struct { uint64_t guid = 0, ms = 0; Vec3 from, goal; std::string reply; } no_closer_;
  Spectator spectator_;
  void end_packet_log();
  void name_items_for_viewers(uint16_t opcode, ByteView body);
  uint32_t viewers_named_ = 0;                 // Spectator::packet_joins() when items_named_ was begun.
  std::unordered_set<uint32_t> items_named_;   // Asked for since: the viewers have these names.
  Disk::FilePtr packet_log_;   // `spectate packets <file>`: every server packet, raw.
  ActivityTee activity_{&spectator_};
  // The training recorder, only while one is running; it listens between the activity counters and the
  // spectator. What the last one said of itself is kept after it ends.
  std::unique_ptr<TrainingRecorder> recorder_;
  std::string last_recording_;
  // Built for the recorder and for a brain that wants them, so both are given the same bytes.
  SenseBuilder sense_builder_;
  std::unique_ptr<brain::Senses> senses_;
  std::unique_ptr<Advisor> advisor_;   // Only while a service advises the policy.
  std::string advise(std::string_view service);
  rec::Origin action_origin_ = rec::kByHand;
  uint64_t recorded_sources_ = 0;
  void record_policy();
  std::string record(std::string_view args);
  void check_recording();
  void end_recording(const std::string& why);
  std::string policy_text() const;
  uint64_t carry_out(const brain::Action& action, std::string* why);
  // Marks the actions made while it lives as the brain's.
  struct FromBrain {
    FromBrain(rec::Origin* at, rec::Origin origin) : at_(at), before_(*at) { *at = origin; }
    ~FromBrain() { *at_ = before_; }
    FromBrain(const FromBrain&) = delete;
    FromBrain& operator=(const FromBrain&) = delete;
    rec::Origin* at_;
    rec::Origin before_;
  };
  uint32_t logins_ = 0;          // Times this process has entered the world as this character.
  std::string discover_text();
  std::unique_ptr<Brain> brain_;
  std::string brain_spec_ = "none";
  bool brain_paused_ = false;
  Loop::TimerId brain_timer_ = 0;
  uint64_t brain_ticks_ = 0, brain_actions_ = 0, brain_refused_ = 0;
  std::string brain_last_refusal_;
  brain::Observation observation_{};
  float orientation_ = 0;

  uint32_t ping_seq_ = 0;
  StepCheck heard_;
  bool afresh_ = false;         // Logging out only to log in again.
  bool afresh_done_ = false;    // Tried since the server last took a step of ours.
  std::string afresh_refused_;  // Why the server would not let us out, once in the log.
  bool with_transport_ = false; // The change of map under way is our transport's.
  uint64_t ping_sent_ms_ = 0;
  uint64_t last_pong_ms_ = 0;
  uint32_t latency_ms_ = 0;
  uint32_t played_total_ = 0, played_level_ = 0;   // Seconds, as the server last said, at played_at_ms_.
  uint64_t honor_earned_ = 0;   // Credited since this login.
  uint64_t played_at_ms_ = 0, played_asked_ms_ = 0;
  uint64_t bite_guid_ = 0, bite_at_ms_ = 0;         // The bobber a fish last bit at, and when.
  std::string show_;                                // What our policy said is worth seeing here, until when.
  uint64_t show_until_ms_ = 0;
  const Entity* bobber() const;                     // Our own, in the water now; null when we do not fish.
  // Offers from other players that wait for our answer; the brain decides.
  uint64_t rez_from_ = 0, summon_from_ = 0, summon_until_ms_ = 0;
  uint64_t trade_with_ = 0;
  int trade_stage_ = 0, trade_last_ = 0, trade_slots_ = 0;
  bool trade_they_ = false, trade_we_ = false;
  uint64_t trade_put_[6] = {};
  // What each side has put in the open trade window, as the server last showed it
  // (SMSG_TRADE_STATUS_EXTENDED): [0] ours, [1] theirs.
  using TradeSide = BookView::TradeSide;
  TradeSide trade_side_[2];
  std::string rez_name_;
  uint64_t unhandled_packets_ = 0;
  size_t book_peak_ = 0;          // Most spells known this login; see the empty-book check.
  uint64_t spells_removed_ = 0;

  std::unordered_map<uint64_t, std::string> names_;
  // From the same name answers: race, gender and class of each player named, for a viewer's party frames.
  struct NameFacts { uint8_t race = 0, gender = 0, cls = 0; };
  std::unordered_map<uint64_t, NameFacts> name_facts_;
  std::unordered_map<uint64_t, std::vector<std::function<void(const std::string&)>>> name_waiters_;
  // The own name of each pet seen, by guid, and the date of its name it was asked for at.
  std::unordered_map<uint64_t, std::string> pet_names_;
  // What a creature last made of us and when (SMSG_AI_REACTION); those older than a minute go when the next comes.
  std::unordered_map<uint64_t, std::pair<uint32_t, std::chrono::steady_clock::time_point>> reactions_;
  std::unordered_map<uint64_t, uint32_t> pet_asked_;

  Bus bus_;
  uint64_t bus_messages_ = 0;
  uint32_t bus_seq_ = 0;
  struct Lockout { uint32_t map = 0, difficulty = 0; uint64_t instance = 0; bool live = false, extended = false; uint32_t left_s = 0; };
  std::vector<Lockout> lockouts_;
  uint64_t lockouts_at_ms_ = 0;
};

const char* state_name(Character::State state);
const char* class_name(uint8_t cls);
const char* race_name(uint8_t race);

}  // namespace wb
