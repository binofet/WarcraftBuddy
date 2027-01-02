#include "game/mover.h"

#include "data/transports.h"

#include <algorithm>
#include <cmath>
#include <utility>

#include "base/log.h"
#include "net/opcodes.h"

namespace wb {
namespace {

constexpr float kArriveEpsilon = 0.02f;
constexpr float kGravity = 19.29110527038574f;

struct SpeedOrder {
  uint16_t order;
  uint16_t ack;
  Speed which;
};
constexpr SpeedOrder kSpeedOrders[] = {
    {op::SMSG_FORCE_WALK_SPEED_CHANGE, op::CMSG_FORCE_WALK_SPEED_CHANGE_ACK, kWalk},
    {op::SMSG_FORCE_RUN_SPEED_CHANGE, op::CMSG_FORCE_RUN_SPEED_CHANGE_ACK, kRun},
    {op::SMSG_FORCE_RUN_BACK_SPEED_CHANGE, op::CMSG_FORCE_RUN_BACK_SPEED_CHANGE_ACK, kRunBack},
    {op::SMSG_FORCE_SWIM_SPEED_CHANGE, op::CMSG_FORCE_SWIM_SPEED_CHANGE_ACK, kSwim},
    {op::SMSG_FORCE_SWIM_BACK_SPEED_CHANGE, op::CMSG_FORCE_SWIM_BACK_SPEED_CHANGE_ACK, kSwimBack},
    {op::SMSG_FORCE_TURN_RATE_CHANGE, op::CMSG_FORCE_TURN_RATE_CHANGE_ACK, kTurn},
    {op::SMSG_FORCE_FLIGHT_SPEED_CHANGE, op::CMSG_FORCE_FLIGHT_SPEED_CHANGE_ACK, kFlight},
    {op::SMSG_FORCE_FLIGHT_BACK_SPEED_CHANGE, op::CMSG_FORCE_FLIGHT_BACK_SPEED_CHANGE_ACK, kFlightBack},
    {op::SMSG_FORCE_PITCH_RATE_CHANGE, op::CMSG_FORCE_PITCH_RATE_CHANGE_ACK, kPitch},
};

constexpr std::pair<uint16_t, Speed> kSplineSpeeds[] = {
    {op::SMSG_SPLINE_SET_WALK_SPEED, kWalk},     {op::SMSG_SPLINE_SET_RUN_SPEED, kRun},
    {op::SMSG_SPLINE_SET_RUN_BACK_SPEED, kRunBack}, {op::SMSG_SPLINE_SET_SWIM_SPEED, kSwim},
    {op::SMSG_SPLINE_SET_SWIM_BACK_SPEED, kSwimBack}, {op::SMSG_SPLINE_SET_FLIGHT_SPEED, kFlight},
    {op::SMSG_SPLINE_SET_FLIGHT_BACK_SPEED, kFlightBack},
};

void write_packed(Writer& w, uint64_t guid) {
  uint8_t mask = 0, bytes[8];
  size_t n = 0;
  for (int i = 0; i < 8; ++i)
    if (auto b = static_cast<uint8_t>(guid >> (8 * i))) {
      mask = static_cast<uint8_t>(mask | (1u << i));
      bytes[n++] = b;
    }
  w.u8(mask).bytes({bytes, n});
}

float heading(const Vec3& from, const Vec3& to) {
  float o = std::atan2(to.y - from.y, to.x - from.x);
  return o < 0 ? o + 6.2831853f : o;
}

float flat_distance(const Vec3& a, const Vec3& b) {
  return std::hypot(a.x - b.x, a.y - b.y);
}

}  // namespace

void Mover::place(uint64_t guid, const Vec3& position, float orientation, bool new_map, bool aboard) {
  // Put somewhere without the ship: the ride is over, or a second later we say again that we are at sea.
  if (ride_guid_ && !aboard) leave_transport();
  if (!deck_.empty()) {
    // Carried to another map in the middle of a walk on deck: nothing is said, for our place on the old map is no more.
    deck_.clear();
    deck_paced_ = ashore_wanted_ = false;
    if (hooks_.finished) hooks_.finished(false, "moved by the server");
  }
  if (moving()) end(false, "moved by the server");
  loop_.cancel(land_timer_);
  land_timer_ = 0;
  guid_ = guid;
  position_ = told_ = position;
  orientation_ = orientation;
  flags_ = new_map ? 0 : flags_ & moveflag::kRoot;
  if (ride_guid_) flags_ |= moveflag::kOnTransport;   // Moved together with it.
  last_ms_ = Loop::clock_ms();
  carry_.spline = {};
  carry_end_ms_ = 0;
  control_lost_ms_ = 0;
}

void Mover::carry(const Entity& self) {
  order("carried");
  if (!placed()) return;
  // Taken before our own walk is ended: ending it sends a stop, and our own
  // stop is written to the world's copy of us, which empties the very path
  // `self` holds. A flight begun while walking then looked like a stop where
  // we stood, and the body flew while we believed ourselves at the start
  // (first policy flight, Darkshire to Sentinel Hill, 25 Dec).
  const Vec3 from = self.position;
  const float facing = self.orientation;
  const Spline path = self.spline;   // Empty: the server stopped us where we are.
  // Held from here, so that whoever hears the walk end cannot begin another
  // under the carry.
  if (seat_ >= 0) {   // Out of the seat: the server puts us down beside the vehicle.
    leave_transport();
    spline_done(path.id, path.duration_ms);
  }
  carry_.position = from;
  carry_.spline = path;
  if (moving()) end(false, "moved by the server");
  flags_ &= moveflag::kRoot;
  position_ = from;
  orientation_ = facing;
  carry_.position = from;
  carry_.spline = path;
  last_ms_ = Loop::clock_ms();
}

// A fear carries us leg after leg: only the newest of a run is kept, so that a
// root before it stays in the list.
void Mover::order(const char* what) {
  if (!orders_.empty() && std::string_view(what) == "carried" && std::string_view(orders_.back().what) == "carried") orders_.pop_back();
  if (orders_.size() >= 16) orders_.erase(orders_.begin());
  orders_.push_back({what, Loop::clock_ms(), flags_});
}

std::string Mover::orders() const {
  std::string out;
  uint64_t now = Loop::clock_ms();
  for (const Order& o : orders_) {
    char line[64];
    snprintf(line, sizeof line, "%s%s %.1fs ago (0x%x)", out.empty() ? "" : ", ", o.what, (now - o.ms) / 1000.0, o.flags);
    out += line;
  }
  return out;
}

// Control taken away and never given back would hold us for ever, so it is
// believed for 45 s at most (the longest fear or charm is shorter).
bool Mover::held() {
  advance();
  if (control_lost_ms_ && Loop::clock_ms() - control_lost_ms_ > 45000) control_lost_ms_ = 0;
  // A fear moves us leg after leg; the next leg follows the last at once, so
  // the body is still the server's for a moment after one ends.
  if (carry_end_ms_ && Loop::clock_ms() - carry_end_ms_ < 400) return true;
  return !carry_.spline.path.empty() || control_lost_ms_ != 0;
}

void Mover::reset() {
  loop_.cancel(ride_timer_);
  ride_timer_ = 0, ride_guid_ = 0, ride_where_ = nullptr, seat_ = -1;
  loop_.cancel(done_timer_);
  done_timer_ = 0;
  loop_.cancel(timer_);
  loop_.cancel(land_timer_);
  timer_ = land_timer_ = 0;
  bool was_moving = moving();
  path_.clear();
  deck_.clear();
  deck_paced_ = ashore_wanted_ = false;
  next_ = 0;
  guid_ = 0;
  flags_ = 0;
  if (was_moving && hooks_.finished) hooks_.finished(false, "disconnected");
}

void Mover::write_info(Writer& w) const {
  // The server drops a packet holding a float that is not a number, without a word to us.
  if (!(std::isfinite(position_.x) && std::isfinite(position_.y) && std::isfinite(position_.z) &&
        std::isfinite(orientation_))) {
    static uint64_t seen = 0;
    if (seen++ % 200 == 0)
      WB_WARN("mover", "guid %llx: position %.2f %.2f %.2f facing %.3f is not finite (flags %x, %zu waypoints, %llu so far)",
              static_cast<unsigned long long>(guid_), position_.x, position_.y, position_.z, orientation_, flags_,
              path_.size(), static_cast<unsigned long long>(seen));
  }
  w.u32(flags_).u16(0).u32(hooks_.ticks() + static_cast<uint32_t>(stamp_offset_ms_));
  w.f32(position_.x).f32(position_.y).f32(position_.z).f32(orientation_);
  if (flags_ & moveflag::kOnTransport) {
    write_packed(w, ride_guid_);
    w.f32(ride_offset_.x).f32(ride_offset_.y).f32(ride_offset_.z).f32(ride_facing_);
    w.u32(hooks_.ticks()).u8(static_cast<uint8_t>(seat_));   // Transport time; 0xff: no seat.
  }
  // A swimmer states its pitch; the server reads it whenever the flag is set, and drops
  // the whole packet as malformed without it.
  if (flags_ & moveflag::kSwimming) w.f32(0);
  w.u32(fall_ms_);  // Fall time.
  // A falling body states its fall; the server reads these four whenever the flag is set,
  // and drops the whole packet as malformed without them.
  if (flags_ & moveflag::kFalling) w.f32(fall_[0]).f32(fall_[1]).f32(fall_[2]).f32(fall_[3]);
}

void Mover::report() {
  if (guid_ && !moving()) send_move(op::MSG_MOVE_HEARTBEAT);
}

float Mover::pace() const {
  if (flags_ & moveflag::kSwimming) return speeds_[kSwim];
  return speeds_[(flags_ & moveflag::kWalking) ? kWalk : kRun];
}

void Mover::send_move(uint16_t opcode) {
  // Into deep water or out of it: say so, as a client does. Until 23 Dec 2026 a route over a
  // lake was run on its surface, mounted, which no player can do.
  if (hooks_.swims && !ride_guid_ && !(flags_ & (moveflag::kFalling | moveflag::kOnTransport))) {
    bool swim = hooks_.swims(position_);
    if (swim != ((flags_ & moveflag::kSwimming) != 0)) {
      if (swim) flags_ |= moveflag::kSwimming;
      else flags_ &= ~moveflag::kSwimming;
      if (opcode == op::MSG_MOVE_HEARTBEAT) opcode = swim ? op::MSG_MOVE_START_SWIM : op::MSG_MOVE_STOP_SWIM;
    }
  }
  Writer w(64);
  write_packed(w, guid_);
  write_info(w);
  if (hooks_.send(opcode, w)) ++packets_sent_;
  told_ = position_;
  if (sent_any_ && !ride_guid_) {
    float d = std::fabs(std::remainder(orientation_ - sent_facing_, 2.0f * 3.14159265f));
    if (d > 2.0f) turned_ms_[turned_at_++ % turned_ms_.size()] = Loop::clock_ms();
  }
  sent_facing_ = orientation_;
  sent_any_ = true;
  // While the server carries us its path says where we are. Our own word would empty
  // that path in the world's copy, and a watcher would have no flight to show.
  if (hooks_.moved && carry_.spline.path.empty()) hooks_.moved(position_, orientation_, flags_);
}

unsigned Mover::about_turns(uint64_t ms) const {
  uint64_t now = Loop::clock_ms();
  unsigned n = 0;
  for (uint64_t at : turned_ms_) n += at && now - at <= ms;
  return n;
}

float Mover::remaining_yards() const {
  if (!deck_.empty()) {
    float left = 0;
    for (size_t i = deck_next_; i < deck_.size(); ++i) left += distance(i == deck_next_ ? ride_offset_ : deck_[i - 1], deck_[i]);
    return left;
  }
  if (path_.empty()) return 0;
  float total = distance(position_, path_[next_]);
  for (size_t i = next_ + 1; i < path_.size(); ++i) total += distance(path_[i - 1], path_[i]);
  return total;
}

Vec3 Mover::position() {
  advance();
  return position_;
}

// Moves position_ along the path by the time elapsed since the last call.
void Mover::advance() {
  uint64_t now = Loop::clock_ms();
  uint64_t elapsed = now - last_ms_;
  last_ms_ = now;
  if (seat_ >= 0) {
    Vec3 at;
    float turn = 0;
    if (ride_where_(&at, &turn)) orientation_ = ride_facing_, position_ = to_world(at, turn, ride_offset_, &orientation_);
    return;
  }
  if (!carry_.spline.path.empty()) {
    position_ = carry_.position_at(now);
    if (!carry_.spline.active(now)) {
      carry_.spline = {};
      carry_end_ms_ = now;
    }
    return;
  }
  if (!deck_.empty() && !rooted() && deck_advance(static_cast<float>(elapsed) / 1000.0f)) turned_ = true;
  if (path_.empty() || rooted() || elapsed == 0) return;
  float budget = pace() * static_cast<float>(elapsed) / 1000.0f;
  while (next_ < path_.size()) {
    const Vec3& target = path_[next_];
    // Speed is measured over the ground; height follows the terrain.
    float leg = flat_distance(position_, target);
    if (free_) leg = std::sqrt(leg * leg + (target.z - position_.z) * (target.z - position_.z));
    if (budget + kArriveEpsilon < leg) {
      float t = budget / leg;
      position_.x += (target.x - position_.x) * t;
      position_.y += (target.y - position_.y) * t;
      position_.z += (target.z - position_.z) * t;
      if (hooks_.ground && !free_) hooks_.ground(&position_);
      return;
    }
    budget -= leg;
    position_ = target;
    if (hooks_.swims && hooks_.ground && !free_) hooks_.ground(&position_);   // A waypoint on a lake is on its surface.
    ++next_;
    if (next_ < path_.size()) {
      if (flat_distance(position_, path_[next_]) > kArriveEpsilon)
        orientation_ = heading(position_, path_[next_]);
      turned_ = true;
    }
  }
}

uint64_t Mover::report_every() const {
  // Eighty characters each reporting ten times a second to eighty onlookers stalled the realm
  // (Alterac, 21 Dec 2026: 63 connections lost a match at 100 ms, none at 400). Past 12 players in
  // view the interval doubles, past 25 it is four times, never under 400 ms there.
  uint64_t delay = heartbeat_ms_;
  if (uint32_t crowd = hooks_.crowd ? hooks_.crowd() : 0; crowd > 25) delay = std::max<uint64_t>(delay * 4, 400);
  else if (crowd > 12) delay = std::max<uint64_t>(delay * 2, 200);
  return delay;
}

void Mover::schedule() {
  if (!deck_.empty()) return ride_tick();   // A walk on deck is told by the ride's own timer.
  loop_.cancel(timer_);
  timer_ = 0;
  if (path_.empty()) return;
  uint64_t delay = report_every();
  float speed = pace();
  if (!rooted() && speed > 0) {
    // Wake exactly at the next waypoint when it comes before the heartbeat.
    auto to_waypoint = static_cast<uint64_t>(
        (free_ ? distance(position_, path_[next_]) : flat_distance(position_, path_[next_])) / speed * 1000.0f) + 1;
    if (to_waypoint < delay) delay = to_waypoint;
  }
  timer_ = loop_.after(delay, [this] { on_timer(); });
}

void Mover::on_timer() {
  timer_ = 0;
  advance();
  if (next_ >= path_.size()) return end(true, "arrived");
  if (rooted()) return schedule();
  if (turned_) {
    turned_ = false;
    send_move(op::MSG_MOVE_SET_FACING);
  } else {
    send_move(op::MSG_MOVE_HEARTBEAT);
  }
  schedule();
}

std::string Mover::jump(const Vec3& to) {
  constexpr float kLaunch = 7.955547f;   // A player's jump, yards a second upward.
  if (!placed() || ride_guid_) return "not placed, or riding";
  if (held()) return "the server is moving us";
  if (rooted()) return "rooted";
  if (flags_ & (moveflag::kFalling | moveflag::kSwimming)) return "in the air or in water already";
  advance();
  float rise = to.z - position_.z;
  float under = kLaunch * kLaunch - 2.0f * kGravity * rise;
  if (!(under >= 0)) return "too high: a jump rises 1.6 yd";
  float seconds = (kLaunch + std::sqrt(under)) / kGravity;
  float far = flat_distance(position_, to);
  if (!(far >= 0.5f)) return "no distance to jump";
  if (seconds > 4.0f) return "too long a fall";
  float speed = far / seconds;
  if (speed > speeds_[kRun] + 0.05f) return "too far: " + std::to_string(far) + " yd in " + std::to_string(seconds) + " s is faster than we run";
  if (moving()) {
    loop_.cancel(timer_);
    timer_ = 0;
    path_.clear();
    if (hooks_.finished) hooks_.finished(false, "replaced");
  }
  orientation_ = heading(position_, to);
  send_move(op::MSG_MOVE_SET_FACING);
  jump_from_ = position_;
  jump_to_ = to;
  jump_seconds_ = seconds;
  jump_ms_ = Loop::clock_ms();
  fall_ms_ = 0;
  fall_ = {-kLaunch, std::sin(orientation_), std::cos(orientation_), speed};
  flags_ = (flags_ & ~(moveflag::kForward | moveflag::kBackward)) | moveflag::kFalling | moveflag::kForward;
  send_move(op::MSG_MOVE_JUMP);
  loop_.cancel(land_timer_);
  land_timer_ = loop_.after(100, [this] { jump_tick(); });
  return "";
}

void Mover::jump_tick() {
  constexpr float kLaunch = 7.955547f;
  land_timer_ = 0;
  if (!jump_ms_) return;
  float t = static_cast<float>(Loop::clock_ms() - jump_ms_) / 1000.0f;
  if (t >= jump_seconds_) {
    position_ = jump_to_;
    jump_ms_ = 0;
    fall_ms_ = 0;
    flags_ &= ~(moveflag::kFalling | moveflag::kForward);
    last_ms_ = Loop::clock_ms();
    send_move(op::MSG_MOVE_FALL_LAND);
    send_move(op::MSG_MOVE_STOP);
    if (hooks_.finished) hooks_.finished(true, "landed");
    return;
  }
  float part = t / jump_seconds_;
  position_.x = jump_from_.x + (jump_to_.x - jump_from_.x) * part;
  position_.y = jump_from_.y + (jump_to_.y - jump_from_.y) * part;
  position_.z = jump_from_.z + kLaunch * t - 0.5f * kGravity * t * t;
  fall_ms_ = static_cast<uint32_t>(t * 1000.0f);
  send_move(op::MSG_MOVE_HEARTBEAT);
  land_timer_ = loop_.after(100, [this] { jump_tick(); });
}

bool Mover::follow_free(std::vector<Vec3> path) {
  if (!follow(std::move(path))) return false;
  free_ = true;
  return true;
}

bool Mover::follow(std::vector<Vec3> path) {
  if (!placed() || path.size() < 2 || held() || ride_guid_ || jump_ms_) return false;
  free_ = false;
  for (const Vec3& p : path)
    if (!(std::fabs(p.x) < 1e6f && std::fabs(p.y) < 1e6f && std::fabs(p.z) < 1e6f)) return false;
  if (moving()) {
    advance();
    loop_.cancel(timer_);
    timer_ = 0;
    path_.clear();
    if (hooks_.finished) hooks_.finished(false, "replaced");
  }
  last_ms_ = Loop::clock_ms();
  path_ = std::move(path);
  // We start from where we actually are, whatever the planner assumed: a route worked out off the loop begins where
  // we stood when it was asked for, and we have walked on since. Going back to its first point turned a druid about
  // eight times a second for as long as its policy asked for the route anew each tick (Gilnus, 26 Dec 2026: 1.7 yd
  // back, 0.95 on, and no nearer). So the stretch of it we stand on already is where we go on from; no further along
  // it is looked than we are from its beginning.
  next_ = flat_distance(position_, path_[0]) < 0.5f ? 1 : 0;
  {
    float from_start = flat_distance(position_, path_[0]), along = 0;
    for (size_t i = 0; i + 1 < path_.size() && along <= from_start + 0.5f; ++i) {
      const Vec3 &a = path_[i], &b = path_[i + 1];
      float dx = b.x - a.x, dy = b.y - a.y, len2 = dx * dx + dy * dy;
      if (len2 > 0) {
        float t = ((position_.x - a.x) * dx + (position_.y - a.y) * dy) / len2;
        if (t >= 0 && t <= 1) {
          float z = a.z + (b.z - a.z) * t;
          if (std::hypot(position_.x - (a.x + dx * t), position_.y - (a.y + dy * t)) < 0.5f && std::fabs(position_.z - z) < 1.5f) {   // a step, as in the planner: not the floor above or below
            next_ = i + 1;
            break;
          }
        }
      }
      along += std::sqrt(len2);
    }
  }
  turned_ = false;
  if (flat_distance(position_, path_[next_]) > kArriveEpsilon) {
    float wanted = heading(position_, path_[next_]);
    if (std::fabs(wanted - orientation_) > 0.01f) {
      orientation_ = wanted;
      send_move(op::MSG_MOVE_SET_FACING);
    }
  }
  flags_ |= moveflag::kForward;
  send_move(op::MSG_MOVE_START_FORWARD);
  schedule();
  return true;
}

bool Mover::board(uint64_t transport, const Vec3& offset, std::function<bool(Vec3*, float*)> where) {
  if (!placed() || held() || !where || seat_ >= 0) return false;
  if (moving()) end(false, "boarding");
  ride_guid_ = transport;
  ride_offset_ = offset;
  ride_where_ = std::move(where);
  // We go on facing as we stood on land. Said to face the bow for one message, the viewers' camera swung round with us.
  Vec3 at;
  float turn = 0;
  ride_facing_ = 0;
  if (ride_where_(&at, &turn)) ride_facing_ = orientation_, to_offset(at, turn, position_, &ride_facing_);
  flags_ = (flags_ & moveflag::kRoot) | moveflag::kOnTransport;
  ride_tick();
  return true;
}

// Says where we are on the transport: once a second standing, as often as on land while we walk.
void Mover::ride_tick() {
  loop_.cancel(ride_timer_);
  ride_timer_ = 0;
  if (!ride_guid_) return;
  if (!deck_.empty()) advance();
  Vec3 at;
  float facing = 0;
  const bool known = ride_where_(&at, &facing);
  if (known) {
    orientation_ = ride_facing_;
    position_ = to_world(at, facing, ride_offset_, &orientation_);
    last_ms_ = Loop::clock_ms();
  }
  uint64_t delay = 1000;
  if (!deck_.empty() && deck_next_ >= deck_.size()) {
    bool off = std::exchange(ashore_wanted_, false);
    // A transport that has sailed meanwhile is not stepped off: the pier is behind us.
    const bool lies = known && distance(at, ashore_from_) < kArriveEpsilon;
    if (off && lies) {
      leave_transport();
      position_ = ashore_;
      return end(true, "arrived");
    }
    end(!off, off ? "the transport has sailed" : "arrived");
    if (!ride_guid_ || ride_timer_) return;   // Whoever heard of the end has already ordered the next.
  } else if (known) {
    send_move(turned_ && !deck_.empty() ? op::MSG_MOVE_SET_FACING : op::MSG_MOVE_HEARTBEAT);
    turned_ = false;
  }
  if (!deck_.empty()) {
    delay = report_every();
    // Exactly at the next point when that comes before the report.
    if (float speed = pace(); !rooted() && speed > 0)
      delay = std::min(delay, static_cast<uint64_t>(flat_distance(ride_offset_, deck_[deck_next_]) / speed * 1000.0f) + 1);
  }
  ride_timer_ = loop_.after(delay, [this] { ride_tick(); });
}

bool Mover::deck_advance(float seconds) {
  float budget = pace() * seconds;
  bool passed = false;
  while (deck_next_ < deck_.size()) {
    const Vec3& target = deck_[deck_next_];
    const float leg = flat_distance(ride_offset_, target);
    if (budget + kArriveEpsilon < leg) {
      const float t = budget / leg;
      ride_offset_.x += (target.x - ride_offset_.x) * t;
      ride_offset_.y += (target.y - ride_offset_.y) * t;
      ride_offset_.z += (target.z - ride_offset_.z) * t;
      break;
    }
    budget -= leg;
    ride_offset_ = target;
    if (++deck_next_ >= deck_.size()) break;
    passed = true;
    if (flat_distance(ride_offset_, deck_[deck_next_]) > kArriveEpsilon) ride_facing_ = heading(ride_offset_, deck_[deck_next_]);
  }
  return passed;
}

bool Mover::deck_walk(std::vector<Vec3> path, const Vec3* ashore) {
  if (!placed() || !ride_guid_ || path.empty() || held() || rooted()) return false;
  auto usable = [](const Vec3& p) { return std::fabs(p.x) < 1e6f && std::fabs(p.y) < 1e6f && std::fabs(p.z) < 1e6f; };
  for (const Vec3& p : path)
    if (!usable(p)) return false;
  if (ashore && !usable(*ashore)) return false;
  Vec3 at;
  float facing = 0;
  if (!ride_where_(&at, &facing)) return false;
  if (!deck_.empty()) {   // Another way than the one we are on: without a stop in between.
    deck_.clear();
    if (hooks_.finished) hooks_.finished(false, "replaced");
    if (!ride_guid_ || !deck_.empty()) return false;
  }
  last_ms_ = Loop::clock_ms();
  deck_ = std::move(path);
  deck_next_ = 0;
  turned_ = false;
  ashore_wanted_ = ashore != nullptr;
  if (ashore) ashore_ = *ashore, ashore_from_ = at;
  for (const Vec3& p : deck_)
    if (flat_distance(ride_offset_, p) > kArriveEpsilon) {
      ride_facing_ = heading(ride_offset_, p);
      break;
    }
  orientation_ = ride_facing_;
  position_ = to_world(at, facing, ride_offset_, &orientation_);
  if (!walking()) {
    flags_ |= moveflag::kWalking;
    deck_paced_ = true;
    send_move(op::MSG_MOVE_SET_WALK_MODE);
  }
  send_move(op::MSG_MOVE_SET_FACING);
  flags_ |= moveflag::kForward;
  send_move(op::MSG_MOVE_START_FORWARD);
  loop_.cancel(ride_timer_);
  ride_timer_ = loop_.after(1, [this] { ride_tick(); });
  return true;
}

void Mover::leave_transport() {
  loop_.cancel(ride_timer_);
  ride_timer_ = 0, ride_guid_ = 0, ride_where_ = nullptr, seat_ = -1;
  flags_ &= ~moveflag::kOnTransport;
}

void Mover::sit(uint64_t vehicle, int8_t seat, const Vec3& offset, float facing, uint32_t spline, uint64_t ms,
                std::function<bool(Vec3*, float*)> where) {
  if (!placed() || seat < 0 || !where) return;
  if (moving()) end(false, "seated by the server");
  leave_transport();
  order("seated");
  carry_.spline = {};
  carry_end_ms_ = 0;
  ride_guid_ = vehicle, seat_ = seat, ride_offset_ = offset, ride_facing_ = facing, ride_where_ = std::move(where);
  flags_ = (flags_ & moveflag::kRoot) | moveflag::kOnTransport;
  advance();
  // The root came before the seat, and our answer to it still spoke of the ground: the server keeps our last word,
  // and takes our place on the vehicle from it.
  send_move(op::MSG_MOVE_HEARTBEAT);
  spline_done(spline, ms);
}

// Into a seat and out of it the server moves us along a path and waits to hear that it is over: until then it
// passes no root or unroot of ours on to those who watch us.
void Mover::spline_done(uint32_t id, uint64_t after_ms) {
  loop_.cancel(done_timer_);
  done_timer_ = loop_.after(after_ms + 1, [this, id] {
    done_timer_ = 0;
    if (!placed()) return;
    advance();
    Writer w(64);
    write_packed(w, guid_);
    write_info(w);
    w.u32(id);
    hooks_.send(op::CMSG_MOVE_SPLINE_DONE, w);
  });
}

void Mover::alight(const Vec3& at) {
  if (!ride_guid_ || seat_ >= 0) return;
  if (!deck_.empty()) end(false, "off the transport");
  if (!ride_guid_) return;
  leave_transport();
  position_ = at;
  last_ms_ = Loop::clock_ms();
  send_move(op::MSG_MOVE_HEARTBEAT);
}

void Mover::end(bool arrived, const std::string& why) {
  loop_.cancel(timer_);
  timer_ = 0;
  path_.clear();
  next_ = 0;
  free_ = false;
  deck_.clear();
  ashore_wanted_ = false;
  flags_ &= ~moveflag::kForward;
  send_move(op::MSG_MOVE_STOP);
  if (std::exchange(deck_paced_, false) && walking()) {
    flags_ &= ~moveflag::kWalking;
    send_move(op::MSG_MOVE_SET_RUN_MODE);
  }
  if (hooks_.finished) hooks_.finished(arrived, why);
}

void Mover::stop(const std::string& why) {
  if (!moving()) return;
  if (!deck_.empty()) {
    advance();
    Vec3 at;
    float facing = 0;
    if (ride_where_(&at, &facing)) orientation_ = ride_facing_, position_ = to_world(at, facing, ride_offset_, &orientation_);
    end(false, why);
    if (ride_guid_ && !ride_timer_) ride_tick();
    return;
  }
  advance();
  end(false, why);
}

void Mover::face(float orientation) {
  if (!placed() || !std::isfinite(orientation) || held()) return;   // Held: the server would ignore it.
  advance();
  if (Vec3 at; ride_guid_) {   // Aboard: it is kept in the transport's frame, so that it holds as the transport turns.
    float turn = 0;
    if (!deck_.empty()) return;   // On the way we face the way.
    ride_facing_ = orientation;
    if (ride_where_(&at, &turn)) to_offset(at, turn, position_, &ride_facing_);
  }
  orientation_ = orientation;
  send_move(op::MSG_MOVE_SET_FACING);
}

bool Mover::walk(bool on) {
  if (!placed() || held()) return false;
  deck_paced_ = false;   // The pace is now somebody's choice, and a walk on deck leaves it alone.
  if (walking() == on) return true;
  advance();  // Distance already covered was covered at the old pace.
  flags_ = on ? flags_ | moveflag::kWalking : flags_ & ~moveflag::kWalking;
  send_move(on ? op::MSG_MOVE_SET_WALK_MODE : op::MSG_MOVE_SET_RUN_MODE);
  if (moving()) schedule();
  return true;
}

bool Mover::handle(uint16_t opcode, ByteView body) {
  for (const SpeedOrder& order : kSpeedOrders) {
    if (opcode != order.order) continue;
    Reader r(body);
    uint64_t guid = r.packed_guid();
    uint32_t counter = r.u32();
    if (order.which == kRun) r.u8();
    float value = r.f32();
    if (!r.done() || guid != guid_ || !(value >= 0) || value > 1000) return true;
    advance();  // Distance already covered was covered at the old speed.
    speeds_[order.which] = value;
    Writer w(64);
    write_packed(w, guid_);
    w.u32(counter);
    write_info(w);
    w.f32(value);
    hooks_.send(order.ack, w);
    if (moving()) schedule();
    return true;
  }
  if (opcode == op::SMSG_CLIENT_CONTROL_UPDATE) {
    Reader r(body);
    uint64_t guid = r.packed_guid();
    bool ours = r.u8() != 0;
    if (!r.ok() || guid != guid_) return true;
    advance();
    order(ours ? "control back" : "control taken");
    if (!ours && moving()) end(false, "the server took control");
    bool back = ours && control_lost_ms_ != 0;
    control_lost_ms_ = ours ? 0 : Loop::clock_ms();
    // Ours again: say where we stand and which way we face, so both sides agree from here.
    if (back && carry_.spline.path.empty()) send_move(op::MSG_MOVE_HEARTBEAT);
    return true;
  }
  if (opcode == op::SMSG_FORCE_MOVE_ROOT || opcode == op::SMSG_FORCE_MOVE_UNROOT) {
    Reader r(body);
    uint64_t guid = r.packed_guid();
    uint32_t counter = r.u32();
    if (!r.done() || guid != guid_) return true;
    advance();
    bool root = opcode == op::SMSG_FORCE_MOVE_ROOT;
    order(root ? "root" : "unroot");
    // A rooted body states no moving flags. The path is kept and resumes
    // when the root ends.
    flags_ = root ? (flags_ | moveflag::kRoot) & ~0x1ffu : flags_ & ~moveflag::kRoot;
    Writer w(64);
    write_packed(w, guid_);
    w.u32(counter);
    write_info(w);
    hooks_.send(root ? op::CMSG_FORCE_MOVE_ROOT_ACK : op::CMSG_FORCE_MOVE_UNROOT_ACK, w);
    if (!root && moving()) {
      flags_ |= moveflag::kForward;
      send_move(op::MSG_MOVE_START_FORWARD);
    }
    if (moving()) schedule();
    return true;
  }
  // While the server moves us (a fear), orders about our own body come in the
  // form meant for creatures: no counter, no acknowledgement. A stun that ends
  // inside a fear is released this way only; missed, we stood rooted for good
  // (a Gurubashi Berserker's roar, 24 Dec 2026).
  if (opcode == op::SMSG_SPLINE_MOVE_ROOT || opcode == op::SMSG_SPLINE_MOVE_UNROOT) {
    Reader r(body);
    uint64_t guid = r.packed_guid();
    if (!r.done() || guid != guid_) return false;
    advance();
    bool root = opcode == op::SMSG_SPLINE_MOVE_ROOT;
    order(root ? "root (carried)" : "unroot (carried)");
    flags_ = root ? (flags_ | moveflag::kRoot) & ~0x1ffu : flags_ & ~moveflag::kRoot;
    if (!root && moving()) {
      flags_ |= moveflag::kForward;
      send_move(op::MSG_MOVE_START_FORWARD);
    }
    if (moving()) schedule();
    return true;
  }
  for (const auto& [spline, which] : kSplineSpeeds) {
    if (opcode != spline) continue;
    Reader r(body);
    uint64_t guid = r.packed_guid();
    float value = r.f32();
    if (!r.done() || guid != guid_) return false;
    if (!(value >= 0) || value > 1000) return true;
    advance();
    speeds_[which] = value;
    if (moving()) schedule();
    return true;
  }
  if (opcode == op::SMSG_MOVE_KNOCK_BACK) {
    Reader r(body);
    uint64_t guid = r.packed_guid();
    uint32_t counter = r.u32();
    if (r.ok() && guid == guid_) order("knock back"), on_knockback(r, counter);
    return true;
  }
  return false;
}

// Thrown by the server: acknowledge the launch, then report the landing
// where a ballistic arc over flat ground would put us. Terrain along the arc
// is not simulated; the landing height comes from the ground hook.
void Mover::on_knockback(Reader& r, uint32_t counter) {
  float cos_angle = r.f32(), sin_angle = r.f32();
  float horizontal = r.f32(), vertical = r.f32();  // Vertical is negative for "up".
  if (!r.done()) return;
  if (moving()) {
    advance();
    loop_.cancel(timer_);
    timer_ = 0;
    path_.clear();
    deck_.clear();
    deck_paced_ = ashore_wanted_ = false;
    if (hooks_.finished) hooks_.finished(false, "knocked back");
  }
  jump_ms_ = 0;
  fall_ms_ = 0;
  flags_ = (flags_ & moveflag::kRoot) | moveflag::kFalling;
  fall_ = {vertical, sin_angle, cos_angle, horizontal};
  Writer w(80);
  write_packed(w, guid_);
  w.u32(counter);
  write_info(w);
  hooks_.send(op::CMSG_MOVE_KNOCK_BACK_ACK, w);

  float air_seconds = 2.0f * std::fabs(vertical) / kGravity;
  // A free throw would carry us this far; a wall or a drop stops a real
  // body sooner. Walk the line a yard at a time and land on the last spot
  // that is still walkable ground.
  float reach = horizontal * air_seconds;
  Vec3 landing = position_;
  if (hooks_.ground && std::isfinite(reach)) {
    int steps = static_cast<int>(std::fabs(reach)) + 1;
    if (steps > 60) steps = 60;
    for (int i = 1; i <= steps; ++i) {
      float d = reach * static_cast<float>(i) / static_cast<float>(steps);
      Vec3 probe{position_.x + cos_angle * d, position_.y + sin_angle * d, landing.z};
      if (!hooks_.ground(&probe)) break;
      // Behind a wall there may be walkable ground again: Firemaw's wing beat threw his tank through the wall of his room,
      // and the body lay where no healer could reach it (2 January 2027, twice). Half a yard is left before the wall.
      Vec3 beyond{probe.x + cos_angle * 0.5f, probe.y + sin_angle * 0.5f, probe.z};
      if (hooks_.clear && !hooks_.clear(landing, beyond)) break;
      landing = probe;
    }
  } else {
    landing.x += cos_angle * reach;
    landing.y += sin_angle * reach;
  }
  loop_.cancel(land_timer_);
  land_timer_ = loop_.after(static_cast<uint64_t>(air_seconds * 1000.0f) + 1, [this, landing] {
    land_timer_ = 0;
    position_ = landing;
    if (hooks_.ground) hooks_.ground(&position_);
    flags_ &= ~moveflag::kFalling;
    last_ms_ = Loop::clock_ms();
    send_move(op::MSG_MOVE_FALL_LAND);
  });
}

}  // namespace wb
