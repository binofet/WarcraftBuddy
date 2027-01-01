#include "game/world.h"

#include <zlib.h>

#include <algorithm>
#include <cmath>
#include <cstring>

#include "base/loop.h"
#include "net/opcodes.h"

namespace wb {
namespace {

constexpr size_t kMaxInflated = 4u << 20;
constexpr uint32_t kMaxBlocks = 4096;
constexpr uint32_t kMaxSplinePoints = 4096;
constexpr size_t kMaxMaskWords = 64;  // Players need 42.

// Object update kinds.
constexpr uint8_t kValues = 0, kMovement = 1, kCreate = 2, kCreateSelf = 3, kOutOfRange = 4,
                  kNearObjects = 5;
// Movement block flags of a create or movement update.
constexpr uint16_t kHasTransportTime = 0x02, kHasTarget = 0x04, kHasUnknown = 0x08,
                   kHasLowGuid = 0x10, kLiving = 0x20, kStationary = 0x40, kVehicle = 0x80,
                   kPositioned = 0x100, kRotation = 0x200;
// Spline flags.
constexpr uint32_t kSplineParabolic = 0x800, kSplineFinalPoint = 0x8000,
                   kSplineFinalTarget = 0x10000, kSplineFinalAngle = 0x20000,
                   kSplineAnimation = 0x200000;
// SMSG_MONSTER_MOVE kinds.
constexpr uint8_t kMoveStop = 1, kMoveFacingSpot = 2, kMoveFacingTarget = 3, kMoveFacingAngle = 4;

bool sane(float v) { return std::fabs(v) < 1e6f; }  // Also false for NaN.

Vec3 read_vec3(Reader& r) {
  Vec3 v;
  v.x = r.f32();
  v.y = r.f32();
  v.z = r.f32();
  return v;
}

bool sane(const Vec3& v) { return sane(v.x) && sane(v.y) && sane(v.z); }

}  // namespace

const char* object_type_name(ObjectType type) {
  static const char* const names[] = {"object", "item", "container", "unit", "player",
                                      "gameobject", "dynamic_object", "corpse"};
  return names[static_cast<size_t>(type)];
}

float distance(const Vec3& a, const Vec3& b) {
  float dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
  return std::sqrt(dx * dx + dy * dy + dz * dz);
}

float Entity::f32(uint16_t index) const {
  uint32_t raw = u32(index);
  float v;
  std::memcpy(&v, &raw, 4);
  return v;
}

namespace {

// A flight's points are joined by a Catmull-Rom curve, on the server and in the game client alike, and each piece of
// it takes as long as it measures. On straight lines the place was wrong by 6 to 18 yards half the time, and by up to
// 65 (ten flights, 27 Dec 2026). The server's first point is followed by itself a yard behind, its last by
// itself, and it measures a piece as three straight ones: with that the speed comes out as a taxi's 32.00 yards a second.
Vec3 on_curve(const std::vector<Vec3>& path, size_t piece, float t) {
  const Vec3 &b = path[piece], &c = path[piece + 1];
  Vec3 a = b;
  if (piece) {
    a = path[piece - 1];
  } else if (float d = std::hypot(c.x - b.x, c.y - b.y); d > 0) {
    a.x -= (c.x - b.x) / d, a.y -= (c.y - b.y) / d;
  }
  const Vec3& d = piece + 2 < path.size() ? path[piece + 2] : c;
  auto mix = [t](float p, float q, float r, float s) {
    return 0.5f * (2 * q + t * (r - p + t * (2 * p - 5 * q + 4 * r - s + t * (3 * q - p - 3 * r + s))));
  };
  return {mix(a.x, b.x, c.x, d.x), mix(a.y, b.y, c.y, d.y), mix(a.z, b.z, c.z, d.z)};
}

float piece_length(const Spline& s, size_t piece) {
  if (!s.curved()) return distance(s.path[piece], s.path[piece + 1]);
  float length = 0;
  Vec3 from = s.path[piece];
  for (int i = 1; i <= 3; ++i) {
    Vec3 to = on_curve(s.path, piece, static_cast<float>(i) / 3);
    length += distance(from, to);
    from = to;
  }
  return length;
}

}  // namespace

Vec3 Entity::position_at(uint64_t now_ms) const {
  if (spline.path.empty()) return position;
  if (now_ms >= spline.start_ms + spline.duration_ms) return spline.path.back();
  float total = 0;
  for (size_t i = 0; i + 1 < spline.path.size(); ++i) total += piece_length(spline, i);
  if (total <= 0) return spline.path.back();
  float want = total * static_cast<float>(now_ms - spline.start_ms) /
               static_cast<float>(spline.duration_ms);
  for (size_t i = 0; i + 1 < spline.path.size(); ++i) {
    float length = piece_length(spline, i);
    if (want <= length && length > 0) {
      float t = want / length;
      if (spline.curved()) return on_curve(spline.path, i, t);
      const Vec3 &a = spline.path[i], &b = spline.path[i + 1];
      return {a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t};
    }
    want -= length;
  }
  return spline.path.back();
}

bool read_movement_info(Reader& r, MovementInfo* info) {
  info->flags = r.u32();
  info->extra_flags = r.u16();
  info->time = r.u32();
  info->position = read_vec3(r);
  info->orientation = r.f32();
  if (info->flags & moveflag::kOnTransport) {
    info->transport = r.packed_guid();
    info->transport_offset = read_vec3(r);
    info->transport_orientation = r.f32();
    info->transport_time = r.u32();
    info->transport_seat = r.u8();
    if (info->extra_flags & moveflag::kExtraInterpolatedMovement) r.u32();
  }
  if ((info->flags & moveflag::kPitchMask) || (info->extra_flags & moveflag::kExtraAlwaysAllowPitching))
    info->pitch = r.f32();
  info->fall_time = r.u32();
  if (info->flags & moveflag::kFalling) {
    info->jump_velocity = r.f32();
    info->jump_sin = r.f32();
    info->jump_cos = r.f32();
    info->jump_xy_speed = r.f32();
  }
  if (info->flags & moveflag::kSplineElevation) info->spline_elevation = r.f32();
  return r.ok() && sane(info->position) && sane(info->orientation);
}

const Entity* World::find(uint64_t guid) const {
  auto it = index_.find(guid);
  return it == index_.end() ? nullptr : &entities_[it->second];
}

Entity* World::find_mutable(uint64_t guid) {
  auto it = index_.find(guid);
  return it == index_.end() ? nullptr : &entities_[it->second];
}

Entity& World::create(uint64_t guid, ObjectType type, uint64_t now_ms) {
  if (Entity* existing = find_mutable(guid)) {
    // The server re-announces objects it believes we lost; start clean.
    --counts_[static_cast<size_t>(existing->type)];
    *existing = Entity{};
    existing->guid = guid;
    existing->type = type;
    existing->created_ms = existing->updated_ms = now_ms;
    ++counts_[static_cast<size_t>(type)];
    return *existing;
  }
  index_.emplace(guid, static_cast<uint32_t>(entities_.size()));
  Entity& entity = entities_.emplace_back();
  entity.guid = guid;
  entity.type = type;
  entity.created_ms = entity.updated_ms = now_ms;
  ++counts_[static_cast<size_t>(type)];
  return entity;
}

void World::remove(uint64_t guid, uint64_t now_ms) {
  // A totem leaves the list whether or not its object was ever shown to us.
  for (auto it = totems_.begin(); it != totems_.end();)
    if (it->guid == guid) it = totems_.erase(it); else ++it;
  auto it = index_.find(guid);
  if (it == index_.end()) return;
  uint32_t at = it->second;
  --counts_[static_cast<size_t>(entities_[at].type)];
  index_.erase(it);
  if (at != entities_.size() - 1) {
    entities_[at] = std::move(entities_.back());
    index_[entities_[at].guid] = at;
  }
  entities_.pop_back();
  threat_.erase(guid);
  ++stats_.destroys;
  if (listener_) listener_->on_destroy(guid, now_ms);
}

void World::clear(uint64_t now_ms) {
  entities_.clear();
  index_.clear();
  threat_.clear();
  totems_.clear();
  counts_.fill(0);
  if (listener_) listener_->on_clear(now_ms);
}

bool World::read_movement(Reader& r, Entity* e, uint64_t now_ms) {
  uint16_t flags = r.u16();
  if (flags & ~0x3ffu) return false;
  e->position_ms = now_ms;
  if (flags & kLiving) {
    MovementInfo info;
    if (!read_movement_info(r, &info)) return false;
    e->has_position = true;
    e->position = info.position;
    e->orientation = info.orientation;
    e->move_flags = info.flags;
    e->transport = info.transport;
    e->transport_offset = info.transport_offset;
    e->transport_orientation = info.transport_orientation;
    for (float& speed : e->speeds) {
      speed = r.f32();
      if (!(speed >= 0) || !sane(speed)) return false;
    }
    e->spline = {};
    if (info.flags & moveflag::kSplineEnabled) {
      uint32_t spline_flags = r.u32();
      if (spline_flags & kSplineFinalAngle) r.f32();
      else if (spline_flags & kSplineFinalTarget) r.u64();
      else if (spline_flags & kSplineFinalPoint) r.skip(12);
      uint32_t elapsed = r.u32(), duration = r.u32();
      uint32_t id = r.u32();
      r.skip(12);  // Duration modifiers, vertical acceleration.
      r.u32();     // Effect start time.
      uint32_t nodes = r.u32();
      if (nodes > kMaxSplinePoints || static_cast<size_t>(nodes) * 12 > r.remaining()) return false;
      std::vector<Vec3> points(nodes);
      for (Vec3& p : points) p = read_vec3(r);
      r.u8();  // Evaluation mode.
      Vec3 destination = read_vec3(r);
      if (!r.ok() || !sane(destination)) return false;
      // A flight is kept whole: who comes into view in the air is on its curve, and a straight run to the
      // landing would lead through the hills. The first and the last point only bend the curve's ends.
      // Of a walk what is kept is a straight run from where the unit is now to where it is going. The
      // next SMSG_MONSTER_MOVE replaces it with the exact path.
      bool whole = nodes >= 4 && now_ms >= elapsed;
      for (const Vec3& p : points) whole = whole && sane(p);
      e->spline.id = id;
      e->spline.flags = spline_flags;
      if (duration > elapsed && e->spline.curved() && whole) {
        e->spline.start_ms = now_ms - elapsed;
        e->spline.duration_ms = duration;
        e->spline.path.assign(points.begin() + 1, points.end() - 1);
      } else if (duration > elapsed) {
        e->spline.start_ms = now_ms;
        e->spline.duration_ms = duration - elapsed;
        e->spline.path = {info.position, destination};
      } else {
        e->spline = {};
        e->position = destination;
      }
    }
  } else if (flags & kPositioned) {
    e->transport = r.packed_guid();
    e->position = read_vec3(r);
    e->transport_offset = read_vec3(r);
    e->orientation = r.f32();
    r.f32();     // Corpse orientation.
    e->has_position = true;
    if (!sane(e->position)) return false;
  } else if (flags & kStationary) {
    e->position = read_vec3(r);
    e->orientation = r.f32();
    e->has_position = true;
    if (!sane(e->position)) return false;
  }
  if (flags & kHasUnknown) r.u32();
  if (flags & kHasLowGuid) r.u32();
  if (flags & kHasTarget) r.packed_guid();
  if (flags & kHasTransportTime) e->path_progress = r.u32(), e->path_progress_ms = Loop::clock_ms();
  if (flags & kVehicle) e->vehicle = r.u32(), r.f32();
  if (flags & kRotation) e->rotation = r.u64();
  return r.ok();
}

bool World::read_values(Reader& r, Entity* e) {
  changed_.clear();
  size_t words = r.u8();
  if (words > kMaxMaskWords) return false;
  ByteView masks = r.take(words * 4);
  if (!r.ok()) return false;
  for (size_t word = 0; word < words; ++word) {
    uint32_t mask;
    std::memcpy(&mask, masks.data() + word * 4, 4);
    while (mask) {
      auto bit = static_cast<unsigned>(__builtin_ctz(mask));
      mask &= mask - 1;
      auto index = static_cast<uint16_t>(word * 32 + bit);
      uint32_t value = r.u32();
      if (!r.ok()) return false;
      if (index >= e->fields.size()) e->fields.resize(static_cast<size_t>(index) + 1);
      e->fields[index] = value;
      changed_.push_back(index);
    }
  }
  return true;
}

bool World::apply_update(ByteView body, bool compressed, uint64_t now_ms, std::string* error) {
  ++stats_.update_packets;
  auto fail = [&](const char* message) {
    ++stats_.decode_errors;
    if (error) *error = message;
    return false;
  };
  ByteView data = body;
  if (compressed) {
    Reader head(body);
    uint32_t size = head.u32();
    if (!head.ok() || size < 4 || size > kMaxInflated) return fail("bad compressed update size");
    inflated_.resize(size);
    uLongf out_len = size;
    if (uncompress(inflated_.data(), &out_len, body.data() + 4, body.size() - 4) != Z_OK ||
        out_len != size)
      return fail("update object failed to inflate");
    data = inflated_;
  }
  Reader r(data);
  uint32_t count = r.u32();
  if (!r.ok() || count > kMaxBlocks) return fail("bad update block count");

  for (uint32_t i = 0; i < count; ++i) {
    uint8_t kind = r.u8();
    ++stats_.blocks;
    switch (kind) {
      case kValues:
      case kMovement: {
        uint64_t guid = r.packed_guid();
        if (!r.ok() || guid == 0) return fail("bad update guid");
        // An update for an object we never saw created must still be parsed
        // to stay aligned; it lands in a scratch entity and is dropped.
        Entity scratch;
        Entity* e = find_mutable(guid);
        bool known = e != nullptr;
        if (!known) e = &scratch;
        if (kind == kValues) {
          if (!read_values(r, e)) return fail("bad values block");
          if (known) {
            e->updated_ms = now_ms;
            ++stats_.value_updates;
            if (listener_) listener_->on_values(*e, changed_, now_ms);
          }
        } else {
          if (!read_movement(r, e, now_ms)) return fail("bad movement block");
          if (known) {
            ++stats_.moves;
            if (listener_) listener_->on_move(*e, now_ms);
          }
        }
        break;
      }
      case kCreate:
      case kCreateSelf: {
        uint64_t guid = r.packed_guid();
        uint8_t type = r.u8();
        if (!r.ok() || guid == 0 || type >= kObjectTypeCount) return fail("bad create header");
        // Decode into a local first so a malformed block never leaves a
        // half-built entity in the store.
        Entity fresh;
        if (!read_movement(r, &fresh, now_ms)) return fail("bad create movement block");
        if (!read_values(r, &fresh)) return fail("bad create values block");
        Entity& e = create(guid, static_cast<ObjectType>(type), now_ms);
        fresh.guid = guid;
        fresh.type = e.type;
        fresh.created_ms = fresh.updated_ms = now_ms;
        e = std::move(fresh);
        ++stats_.creates;
        if (listener_) listener_->on_create(e, now_ms);
        break;
      }
      case kOutOfRange:
      case kNearObjects: {
        uint32_t n = r.u32();
        if (!r.ok() || n > kMaxBlocks) return fail("bad guid list");
        for (uint32_t k = 0; k < n; ++k) {
          uint64_t guid = r.packed_guid();
          if (!r.ok()) return fail("bad guid list");
          if (kind == kOutOfRange) remove(guid, now_ms);
        }
        break;
      }
      default:
        return fail("unknown update kind");
    }
  }
  if (!r.done()) return fail("trailing bytes after update blocks");
  return true;
}

void World::apply_destroy(ByteView body, uint64_t now_ms) {
  Reader r(body);
  uint64_t guid = r.u64();
  if (r.ok()) remove(guid, now_ms);
}

bool World::apply_player_move(ByteView body, uint64_t now_ms, bool landed) {
  Reader r(body);
  uint64_t guid = r.packed_guid();
  MovementInfo info;
  if (!r.ok() || !read_movement_info(r, &info)) return false;
  Entity* e = find_mutable(guid);
  if (!e) return true;
  e->has_position = true;
  e->position = info.position;
  e->orientation = info.orientation;
  e->position_ms = now_ms;
  // The server sends a creature's flags from the walk it was on; the walk ended with the jump.
  e->move_flags = landed ? info.flags & ~(0xffu | moveflag::kSplineEnabled) : info.flags;
  e->transport = info.transport;
  e->transport_offset = info.transport_offset;
  e->transport_orientation = info.transport_orientation;
  e->spline = {};
  ++stats_.moves;
  if (listener_) listener_->on_move(*e, now_ms);
  return true;
}

void World::apply_self_move(uint64_t guid, const Vec3& position, float orientation,
                            uint32_t flags, uint64_t now_ms) {
  Entity* e = find_mutable(guid);
  if (!e) return;
  e->has_position = true;
  e->position = position;
  e->orientation = orientation;
  e->position_ms = now_ms;
  e->move_flags = flags;
  e->spline = {};
  ++stats_.moves;
  if (listener_) listener_->on_move(*e, now_ms);
}

bool World::read_monster_move(Reader& r, uint64_t now_ms, MonsterMove* move) {
  r.u8();
  Vec3 current = read_vec3(r);
  uint32_t id = r.u32();
  uint8_t kind = r.u8();
  if (!r.ok() || !sane(current)) return false;

  Spline& spline = move->spline;
  spline = {};
  spline.id = id;
  spline.start_ms = now_ms;
  move->from = current;
  move->kind = kind;
  move->has_final_angle = false;
  if (kind != kMoveStop) {
    if (kind == kMoveFacingSpot) r.skip(12);
    else if (kind == kMoveFacingTarget) r.u64();
    else if (kind == kMoveFacingAngle) {
      move->final_angle = r.f32();
      move->has_final_angle = true;
    }
    spline.flags = r.u32();
    if (spline.flags & kSplineAnimation) r.skip(5);
    spline.duration_ms = r.u32();
    if (spline.flags & kSplineParabolic) r.skip(8);
    uint32_t points = r.u32();
    if (!r.ok() || points == 0 || points > kMaxSplinePoints) return false;
    spline.path.reserve(static_cast<size_t>(points) + 1);
    spline.path.push_back(current);
    if (spline.curved()) {
      for (uint32_t i = 0; i < points; ++i) spline.path.push_back(read_vec3(r));
    } else {
      // The destination comes first; waypoints follow as 11/11/10-bit
      // quarter-yard offsets from the midpoint of the whole run.
      Vec3 destination = read_vec3(r);
      Vec3 middle{(current.x + destination.x) * 0.5f, (current.y + destination.y) * 0.5f,
                  (current.z + destination.z) * 0.5f};
      for (uint32_t i = 1; i < points; ++i) {
        auto packed = static_cast<int32_t>(r.u32());
        Vec3 p;
        p.x = middle.x - static_cast<float>((packed << 21) >> 21) * 0.25f;
        p.y = middle.y - static_cast<float>((packed << 10) >> 21) * 0.25f;
        p.z = middle.z - static_cast<float>(packed >> 22) * 0.25f;
        spline.path.push_back(p);
      }
      spline.path.push_back(destination);
    }
    if (!r.ok()) return false;
    for (const Vec3& p : spline.path)
      if (!sane(p)) return false;
  }
  return true;
}

bool World::apply_monster_move(ByteView body, uint64_t now_ms) {
  Reader r(body);
  uint64_t guid = r.packed_guid();
  MonsterMove move;
  if (!read_monster_move(r, now_ms, &move)) return false;
  const Vec3 current = move.from;
  const uint8_t kind = move.kind;
  const float final_angle = move.final_angle;
  const bool has_final_angle = move.has_final_angle;
  Spline& spline = move.spline;

  Entity* e = find_mutable(guid);
  if (!e) return true;
  e->has_position = true;
  e->position = current;
  e->position_ms = now_ms;
  if (kind == kMoveStop || spline.duration_ms == 0) {
    if (!spline.path.empty()) e->position = spline.path.back();
    e->spline = {};
  } else {
    // Face along the first leg; a stated final angle applies on arrival.
    const Vec3& next = spline.path[1];
    if (next.x != current.x || next.y != current.y)
      e->orientation = std::atan2(next.y - current.y, next.x - current.x);
    if (has_final_angle && spline.path.size() == 2 && distance(current, next) < 0.01f)
      e->orientation = final_angle;
    e->spline = std::move(spline);
    e->move_flags &= ~0xffu;   // Its own walk is over: the server moves it now, and it stands when the path ends.
  }
  ++stats_.moves;
  if (listener_) listener_->on_move(*e, now_ms);
  return true;
}

bool World::apply_auras(ByteView body, bool all, uint64_t now_ms) {
  // Decode the whole packet first; a malformed one changes nothing.
  Reader r(body);
  uint64_t guid = r.packed_guid();
  if (!r.ok()) return false;
  std::vector<Aura> updates;
  while (r.remaining() > 0) {
    Aura aura;
    aura.slot = r.u8();
    aura.spell = r.u32();
    if (aura.spell) {
      aura.flags = r.u8();
      aura.caster_level = r.u8();
      aura.stacks = r.u8();
      aura.caster = (aura.flags & 0x08) ? guid : r.packed_guid();
      if (aura.flags & 0x20) {
        aura.max_ms = r.u32();
        aura.expires_ms = now_ms + r.u32();
      }
    }
    if (!r.ok()) {
      ++stats_.decode_errors;
      return false;
    }
    updates.push_back(aura);
  }
  Entity* e = find_mutable(guid);
  if (!e) return true;
  if (all) e->auras.clear();
  for (const Aura& aura : updates) {
    auto it = std::find_if(e->auras.begin(), e->auras.end(),
                           [&](const Aura& a) { return a.slot == aura.slot; });
    if (!aura.spell) {
      if (it != e->auras.end()) e->auras.erase(it);
    } else if (it != e->auras.end()) {
      *it = aura;
    } else {
      e->auras.push_back(aura);
    }
  }
  ++stats_.aura_updates;
  if (listener_) listener_->on_auras(*e, now_ms);
  return true;
}

bool World::apply_threat(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  uint64_t creature = r.packed_guid();
  if (!r.ok() || !creature) return false;
  if (opcode == op::SMSG_THREAT_CLEAR) {
    threat_.erase(creature);
    return true;
  }
  if (opcode == op::SMSG_THREAT_REMOVE) {
    uint64_t who = r.packed_guid();
    if (!r.ok()) return false;
    auto it = threat_.find(creature);
    if (it == threat_.end()) return true;
    std::erase_if(it->second.list, [who](const auto& row) { return row.first == who; });
    if (it->second.holder == who) it->second.holder = 0;
    it->second.at_ms = now_ms;
    return true;
  }
  uint64_t holder = opcode == op::SMSG_HIGHEST_THREAT_UPDATE ? r.packed_guid() : 0;
  uint32_t count = r.u32();
  if (!r.ok() || count > 1000) return false;
  std::vector<std::pair<uint64_t, uint32_t>> list;
  list.reserve(count);
  for (uint32_t i = 0; i < count && r.ok(); ++i) {
    uint64_t who = r.packed_guid();
    list.emplace_back(who, r.u32());
  }
  if (!r.ok()) return false;
  std::sort(list.begin(), list.end(), [](const auto& a, const auto& b) { return a.second > b.second; });
  if (threat_.size() > 400) threat_.clear();   // Never in play; a bound all the same.
  Threat& t = threat_[creature];
  if (holder) t.holder = holder;
  t.at_ms = now_ms;
  t.list = std::move(list);
  return true;
}

bool World::apply_combat(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  CombatEvent event;
  event.at_ms = now_ms;
  if (opcode == op::SMSG_ATTACKERSTATEUPDATE) {
    uint32_t hit = r.u32();
    event.critical = (hit & 0x200u) != 0;  // HITINFO_CRITICALHIT
    event.kind = CombatEvent::melee;
    event.source = r.packed_guid();
    event.target = r.packed_guid();
    event.amount = r.u32();
    event.over = r.u32();
    if (hit & 0x10000u) event.flags |= CombatEvent::glancing;
    if (hit & 0x20000u) event.flags |= CombatEvent::crushing;
    if (hit & 0x4u) event.flags |= CombatEvent::off_hand;
    // The rest names the school and how the victim took it; a short packet leaves them unset.
    if (Reader t = r; t.ok()) {
      uint8_t parts = t.u8();
      for (uint8_t i = 0; i < parts && t.ok(); ++i) { uint32_t s = t.u32(); t.u32(); t.u32(); if (!i) event.school = static_cast<uint8_t>(s); }
      if (hit & 0x60u) for (uint8_t i = 0; i < parts; ++i) t.u32();    // Absorbed.
      if (hit & 0x180u) for (uint8_t i = 0; i < parts; ++i) t.u32();   // Resisted.
      uint8_t state = t.u8();
      if (t.ok() && parts <= 4) {
        static const uint8_t by_state[] = {0, 0, CombatEvent::dodge, CombatEvent::parry, 0, CombatEvent::block,
                                           CombatEvent::evade, CombatEvent::immune, CombatEvent::deflect};
        if (state < sizeof by_state) event.outcome = by_state[state];
        if (hit & 0x10u) event.outcome = CombatEvent::miss;
        else if (!event.outcome && (hit & 0x20u)) event.outcome = CombatEvent::absorb;
        else if (!event.outcome && (hit & 0x80u)) event.outcome = CombatEvent::resist;
        if (event.outcome == CombatEvent::block && event.amount) event.outcome = CombatEvent::landed;   // A partial block still lands.
      } else {
        event.school = 0;
      }
    }
  } else if (opcode == op::SMSG_SPELLNONMELEEDAMAGELOG) {
    event.kind = CombatEvent::spell_damage;
    event.target = r.packed_guid();
    event.source = r.packed_guid();
    event.spell = r.u32();
    event.amount = r.u32();
    event.over = r.u32();
    // Wrath spell log: school, absorb, resist, physical, unused, blocked, hit info.
    event.school = r.u8();
    r.u32(); r.u32(); r.u8(); r.u8(); r.u32();
    event.critical = (r.u32() & 0x02u) != 0;  // SPELL_HIT_TYPE_CRIT
  } else if (opcode == op::SMSG_SPELLHEALLOG) {
    event.kind = CombatEvent::heal;
    event.target = r.packed_guid();
    event.source = r.packed_guid();
    event.spell = r.u32();
    event.amount = r.u32();
    event.over = r.u32();
    r.u32();  // Absorb.
    event.critical = r.u8() != 0;
  } else if (opcode == op::SMSG_PERIODICAURALOG) {
    // One tick of a damage or healing effect over time. Without these a warlock's
    // recorded damage was a fifth of the scoreboard's, a priest's healing 60% (21 Dec 2026).
    event.target = r.packed_guid();
    event.source = r.packed_guid();
    event.spell = r.u32();
    if (r.u32() != 1) return false;       // The server sends one effect a packet.
    uint32_t aura = r.u32();
    if (aura == 3 || aura == 89) event.kind = CombatEvent::spell_damage;   // Periodic damage, and by percent.
    else if (aura == 8 || aura == 20) event.kind = CombatEvent::heal;      // Periodic heal, and by percent of health.
    else return false;                    // Power gains and drains: not damage or healing.
    event.amount = r.u32();
    event.over = r.u32();
    event.flags |= CombatEvent::periodic;
    if (event.kind == CombatEvent::heal) {
      r.u32();  // Absorb.
    } else {
      event.school = static_cast<uint8_t>(r.u32());
      r.u32(); r.u32();  // Absorb, resist.
    }
    event.critical = r.u8() != 0;
  } else {
    return false;
  }
  if (!r.ok() || !event.source || !event.target) return false;
  if (event.over > event.amount) event.over = 0;  // Overkill is sent as -1 when there is none.
  if (event.critical) event.flags |= CombatEvent::crit;
  // 1,536 lines: a whole raid try (a 20-player boss fight writes about seven a second; 256 held 35 seconds of one).
  if (combat_.size() >= 1536) combat_.erase(combat_.begin(), combat_.begin() + 256);
  combat_.push_back(event);
  ++stats_.combat_events;
  if (listener_) listener_->on_combat(event);
  return true;
}

void World::note_cast(const CastEvent& e) {
  if (casts_.size() >= 384) casts_.erase(casts_.begin(), casts_.begin() + 128);
  casts_.push_back(e);
}

void World::begin_cast(uint64_t guid, uint32_t spell, uint8_t wire_id, uint32_t cast_time_ms,
                       uint64_t now_ms) {
  if (Entity* e = find_mutable(guid)) {
    e->casting_spell = spell;
    e->casting_wire_id = wire_id;
    e->casting_until_ms = now_ms + cast_time_ms;
  }
  note_cast({CastEvent::started, now_ms, guid, spell, wire_id, cast_time_ms});
  if (listener_)
    listener_->on_cast({CastEvent::started, now_ms, guid, spell, wire_id, cast_time_ms});
}

void World::end_cast(uint64_t guid, uint32_t spell, uint8_t wire_id, bool launched,
                     uint64_t now_ms) {
  Entity* e = find_mutable(guid);
  if (e && e->casting_spell == spell && e->casting_wire_id == wire_id) {
    e->casting_spell = 0;
    e->casting_wire_id = 0;
    e->casting_until_ms = 0;
  }
  if (launched) note_cast({CastEvent::launched, now_ms, guid, spell, wire_id, 0});
  if (listener_)
    listener_->on_cast({launched ? CastEvent::launched : CastEvent::failed, now_ms, guid, spell,
                        wire_id, 0});
}

void World::begin_channel(uint64_t guid, uint32_t spell, uint32_t duration_ms, uint64_t now_ms) {
  if (Entity* e = find_mutable(guid)) {
    e->channeling_spell = spell;
    // The server sends -1 for a channel with no end; 0 here is that "no end".
    e->channeling_until_ms = duration_ms == 0xffffffffu ? 0 : now_ms + duration_ms;
  }
}

void World::channel_update(uint64_t guid, uint32_t time_ms, uint64_t now_ms) {
  Entity* e = find_mutable(guid);
  if (!e || !e->channeling_spell) return;
  if (time_ms == 0) {
    e->channeling_spell = 0;
    e->channeling_until_ms = 0;
  } else {
    e->channeling_until_ms = now_ms + time_ms;
  }
}

void World::channeling(uint64_t guid, uint64_t now_ms, uint32_t* spell, double* left_s) const {
  *spell = 0;
  *left_s = -1;
  const Entity* e = find(guid);
  if (!e) return;
  uint32_t s = e->u32(field::UNIT_CHANNEL_SPELL);
  // The field's update has not reached us yet. Only until the end the server named: should the word that it is over
  // ever be missed, nobody is taken to channel for good.
  if (!s && e->channeling_until_ms > now_ms) s = e->channeling_spell;
  if (!s) return;
  *spell = s;
  // The seconds come from the channel start we heard of, when it is this spell.
  if (e->channeling_spell == s && e->channeling_until_ms != 0)
    *left_s = std::max(0.0, static_cast<double>(static_cast<int64_t>(e->channeling_until_ms) -
                                                static_cast<int64_t>(now_ms)) / 1000.0);
}

void World::begin_totem(uint8_t slot, uint64_t guid, uint32_t spell, uint32_t duration_ms, uint64_t now_ms) {
  // The server sends -1 for a duration with no end; 0 here is that "no end".
  const uint64_t until = duration_ms == 0xffffffffu ? 0 : now_ms + duration_ms;
  for (StandingTotem& t : totems_) {
    if (t.slot != slot) continue;
    t.guid = guid, t.spell = spell, t.until_ms = until;
    t.placed = false, t.x = t.y = t.z = 0;   // The new totem's object has not been shown yet.
    return;                                  // A new totem in the slot replaces the one that was.
  }
  StandingTotem t;
  t.slot = slot, t.guid = guid, t.spell = spell, t.until_ms = until;
  totems_.push_back(t);
}

std::vector<StandingTotem> World::totems(uint64_t now_ms) const {
  std::vector<StandingTotem> out;
  for (const StandingTotem& t : totems_) {
    if (t.until_ms && t.until_ms <= now_ms) continue;   // The duration is spent.
    StandingTotem shown = t;
    shown.left_s = t.until_ms
                      ? std::max(0.0, static_cast<double>(static_cast<int64_t>(t.until_ms) -
                                                          static_cast<int64_t>(now_ms)) / 1000.0)
                      : -1.0;
    if (const Entity* e = find(t.guid))
      if (e->has_position) {
        shown.placed = true;
        shown.x = e->position.x, shown.y = e->position.y, shown.z = e->position.z;
      }
    out.push_back(shown);
  }
  return out;
}

std::vector<const Entity*> World::units_near(const Vec3& origin, float radius,
                                             uint64_t now_ms) const {
  std::vector<std::pair<float, const Entity*>> found;
  for (const Entity& e : entities_) {
    if (!e.is_unit() || !e.has_position) continue;
    float d = distance(origin, e.position_at(now_ms));
    if (d <= radius) found.emplace_back(d, &e);
  }
  std::sort(found.begin(), found.end(),
            [](const auto& a, const auto& b) { return a.first < b.first; });
  std::vector<const Entity*> out;
  out.reserve(found.size());
  for (const auto& entry : found) out.push_back(entry.second);
  return out;
}

}  // namespace wb
