// The character's own body: where it is, how it is moving, and the movement
// packets that tell the server so.
//
// The client is authoritative for its own position in this protocol. Mover
// walks a path at the current speed, wakes only when there is something to
// say (a heartbeat every 100 ms, a turn at a waypoint, the stop on arrival),
// and answers the server's forced changes: speed, root, knockback.
#pragma once
#include <array>
#include <functional>
#include <string>
#include <vector>

#include "base/bytes.h"
#include "base/loop.h"
#include "game/world.h"

namespace wb {

class Mover {
 public:
  struct Hooks {
    std::function<bool(uint32_t opcode, ByteView body)> send;
    std::function<uint32_t()> ticks;  // The session clock the server syncs to.
    // Optional: put `p.z` on the ground near its current value.
    std::function<bool(Vec3* p)> ground;
    // Optional: called after every packet that states our position.
    std::function<void(const Vec3& position, float orientation, uint32_t flags)> moved;
    // Optional: a move ended. `arrived` is false when it was stopped,
    // replaced or interrupted; `why` says which.
    std::function<void(bool arrived, const std::string& why)> finished;
    // Optional: how many players we can see. The server repeats every position report to each of
    // them, so in a crowd reports are spaced out (see Mover::schedule).
    std::function<uint32_t()> crowd;
    // Optional: is a body at `p` swimming (in water too deep to stand in)? A player there
    // swims, at swimming speed, and the server takes it off its mount.
    std::function<bool(const Vec3& p)> swims;
    // Optional: nothing solid stands between two places a yard or so apart. A throw ends where this says no.
    std::function<bool(const Vec3& from, const Vec3& to)> clear;
  };

  Mover(Loop& loop, Hooks hooks) : loop_(loop), hooks_(std::move(hooks)) {}
  ~Mover() { loop_.cancel(timer_), loop_.cancel(done_timer_); }

  // The server placed us: login, teleport, map change. Ends any move quietly.
  // new_map: we arrived on another map. A root from the old one does not follow us there, and
  // the server sends no unroot for it (Alterac, 21 Dec 2026: a priest stood rooted in the
  // starting cave for a whole match).
  // aboard: the transport we ride was moved with us. Anywhere else the ride is over.
  void place(uint64_t guid, const Vec3& position, float orientation, bool new_map = false, bool aboard = false);
  // The connection is gone: forget the body without sending anything.
  void reset();
  void set_speed(Speed which, float yards_per_second) { speeds_[which] = yards_per_second; }
  // How often a position report goes out while moving. At 500 ms a game client
  // watching us corrects our position visibly on each one; at 100 ms it is smooth.
  void set_heartbeat_ms(uint32_t ms) { heartbeat_ms_ = ms < 50 ? 50 : ms > 2000 ? 2000 : ms; }
  uint32_t heartbeat_ms() const { return heartbeat_ms_; }
  void set_crowd(std::function<uint32_t()> crowd) { hooks_.crowd = std::move(crowd); }
  void set_clear(std::function<bool(const Vec3&, const Vec3&)> clear) { hooks_.clear = std::move(clear); }
  void set_swims(std::function<bool(const Vec3&)> swims) { hooks_.swims = std::move(swims); }
  // Added to the timestamp of every movement packet; for diagnosing how observers' clients time us.
  void set_stamp_offset_ms(int32_t ms) { stamp_offset_ms_ = ms; }
  int32_t stamp_offset_ms() const { return stamp_offset_ms_; }
  float speed(Speed which) const { return speeds_[which]; }

  // Walks `path` (first point is where we are told to start, normally our
  // position). Replaces any move in progress. Returns false with nothing
  // sent when the path is unusable or we have not been placed yet.
  bool follow(std::vector<Vec3> path);
  bool follow_free(std::vector<Vec3> path);
  // A jump as a player makes one: the launch a body has (7.96 yd/s up), no faster over the ground than we run,
  // an arc, a landing. Empty when it began; otherwise why a body could not make it.
  std::string jump(const Vec3& to);
  bool jumping() const { return jump_ms_ != 0; }   // The same, in three dimensions and off the ground: a swim.
  void stop(const std::string& why = "stopped");
  void face(float orientation);
  // Walking pace or running, as a player's key toggles it: standing or on the way, and for every
  // later move. A new map, a blow that throws us or the server moving us sets it back to running.
  bool walk(bool on);
  bool walking() const { return (flags_ & 0x100u) != 0; }
  // Tells the server where we stand, unprompted. After a long teleport it
  // sends what is around the new spot only once it has heard this.
  void report();

  // The server is moving our body itself (a fear, a charge, a scripted walk):
  // `self` is our entity after its monster move. We follow that path and send
  // nothing until it ends; any walk of our own ends quietly.
  void carry(const Entity& self);
  // The server holds our body: it is moving us, or has taken control away
  // (feared, charmed). It ignores our movement packets, so no walk starts.
  bool held();

  // Server-forced movement changes. Returns true when the opcode was one of
  // them, whether or not it concerned us.
  bool handle(uint16_t opcode, ByteView body);

  // Riding a scheduled transport (a boat, a zeppelin). `where` gives the transport's
  // place and facing now; we stand at `offset` on it and say so once a second, which
  // is what makes the server carry us. False if not placed or held.
  bool board(uint64_t transport, const Vec3& offset, std::function<bool(Vec3*, float*)> where);
  // The server moved us and names our transport: we stand here on it now.
  void on_deck(const Vec3& offset, float facing) { ride_offset_ = offset, ride_facing_ = facing; }
  // Steps off to `at`, a place on the ground beside the transport.
  void alight(const Vec3& at);
  uint64_t riding() const { return seat_ < 0 ? ride_guid_ : 0; }   // A boat, a zeppelin, a lift; never a seat.
  // The server sat us in a seat of somebody's vehicle (a sidecar): we go where `where` says the vehicle is, at `offset`
  // on it, and the server knows it without our word. It holds until the server moves us out again, see carry().
  // spline, ms: the way into the seat, whose end the server wants to hear of.
  void sit(uint64_t vehicle, int8_t seat, const Vec3& offset, float facing, uint32_t spline, uint64_t ms,
           std::function<bool(Vec3*, float*)> where);
  uint64_t vehicle(int* seat = nullptr) const { return seat && (*seat = seat_), seat_ < 0 ? 0 : ride_guid_; }
  // Walks about on the transport we ride: `path` in its own frame, from where we stand on it, at walking pace, with
  // the messages a player's client sends there. Ends like any move: arrived, stopped, held, or carried to another map.
  // `ashore`, when given, is the place on the ground to step off to from the last point, provided the transport still
  // lies where it lay when the walk began; if it has moved we stay aboard. False: not aboard, held, or no usable path.
  bool deck_walk(std::vector<Vec3> path, const Vec3* ashore = nullptr);
  Vec3 ride_offset() const { return ride_offset_; }   // Where we stood on the transport at our last word.

  bool placed() const { return guid_ != 0; }
  bool moving() const { return !path_.empty() || !deck_.empty(); }
  bool rooted() const { return flags_ & moveflag::kRoot; }
  // The last orders the server gave our body (root, unroot, control, carry, knock back),
  // oldest first, each with how long ago: for a root that never ends.
  std::string orders() const;
  Vec3 position();  // Advances to now first.
  float orientation() const { return orientation_; }
  float remaining_yards() const;
  Vec3 told() const { return told_; }   // The place in our last movement message, or where the server put us since.
  uint64_t packets_sent() const { return packets_sent_; }
  // How often in the last `ms` our own movement, as sent, faced the other way than the message before it
  // (more than 2 radians apart). A body that does this by turns is unwatchable, whatever made it do so.
  unsigned about_turns(uint64_t ms) const;

 private:
  void advance();
  void schedule();
  void on_timer();
  void send_move(uint16_t opcode);
  float pace() const;   // Yards a second right now: walking, running or swimming.
  void write_info(Writer& w) const;
  void end(bool arrived, const std::string& why);
  void on_knockback(Reader& r, uint32_t counter);

  void ride_tick();
  uint64_t report_every() const;   // Milliseconds between two position reports on the way.
  bool deck_advance(float seconds);   // Along deck_; true when a point of it was passed.
  void leave_transport();
  void spline_done(uint32_t id, uint64_t after_ms);
  void order(const char* what);

  Loop& loop_;
  Hooks hooks_;
  uint64_t ride_guid_ = 0, ride_timer_ = 0;
  Vec3 ride_offset_, told_;
  float ride_facing_ = 0;          // Which way we face on the transport, in its own frame.
  std::vector<Vec3> deck_;         // A walk on deck, in the transport's frame; empty when standing.
  size_t deck_next_ = 0;
  bool deck_paced_ = false;        // The walk set walking pace itself, and its end sets running again.
  bool ashore_wanted_ = false;
  Vec3 ashore_, ashore_from_;      // Where to step off to, and where the transport lay when that was asked.
  std::function<bool(Vec3*, float*)> ride_where_;
  int8_t seat_ = -1;               // On a vehicle: which seat of it. -1: none.
  Loop::TimerId done_timer_ = 0;
  struct Order { const char* what; uint64_t ms; uint32_t flags; };
  std::vector<Order> orders_;  // At most ten.
  uint64_t guid_ = 0;
  Vec3 position_;
  float orientation_ = 0;
  uint32_t flags_ = 0;
  uint32_t heartbeat_ms_ = 100;
  int32_t stamp_offset_ms_ = 0;
  std::array<float, kSpeedCount> speeds_{2.5f, 7.0f, 4.5f, 4.722222f, 2.5f, 7.0f, 4.5f, 3.141593f, 3.141593f};

  std::vector<Vec3> path_;  // Empty when standing.
  size_t next_ = 0;         // Index of the waypoint we are heading to.
  uint64_t last_ms_ = 0;    // When position_ was last advanced.
  bool free_ = false;       // A swim: the path is flown in three dimensions and no ground is sought.
  bool turned_ = false;     // Passed a waypoint since the last packet.
  Loop::TimerId timer_ = 0;
  Loop::TimerId land_timer_ = 0;
  uint64_t packets_sent_ = 0;
  float sent_facing_ = 0;
  bool sent_any_ = false;
  std::array<uint64_t, 64> turned_ms_{};   // when, the newest at turned_at_ - 1
  size_t turned_at_ = 0;
  void jump_tick();
  Vec3 jump_from_, jump_to_;
  uint64_t jump_ms_ = 0;       // When the jump left the ground; 0 when none is under way.
  float jump_seconds_ = 0;
  uint32_t fall_ms_ = 0;       // Time in the air, as the packets state it.
  std::array<float, 4> fall_{};  // While falling: vertical speed, sine, cosine, horizontal speed.
  Entity carry_;                 // Its spline is the path the server is moving us along; empty when it is not.
  uint64_t carry_end_ms_ = 0;    // When the last server-driven leg ended.
  uint64_t control_lost_ms_ = 0;  // When the server took control away; 0 while it is ours.
};

}  // namespace wb
