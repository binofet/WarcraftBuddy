#include "spectator/spectator.h"

#include <cerrno>
#include <chrono>
#include <cstring>

#include "net/opcodes.h"
#include "base/log.h"
#include "game/update_fields.h"

namespace wb {
namespace {

using namespace spectate;

constexpr size_t kBatchLimit = 48000;  // Stay well inside one datagram.
constexpr uint64_t kFlushMs = 50;

uint64_t wall_ms() {
  return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(
                                   std::chrono::system_clock::now().time_since_epoch()).count());
}

void put_path(Writer& w, const Spline& s, uint64_t now_ms) {
  uint64_t elapsed = now_ms > s.start_ms ? now_ms - s.start_ms : 0;
  w.u32(s.flags).u32(s.duration_ms).u32(static_cast<uint32_t>(elapsed > s.duration_ms ? s.duration_ms : elapsed));
  w.u32(static_cast<uint32_t>(s.path.size()));
  for (const Vec3& p : s.path) w.f32(p.x).f32(p.y).f32(p.z);
}

void put_auras(Writer& w, const Entity& e, uint64_t now_ms) {
  for (const Aura& a : e.auras) {
    w.u8(a.slot).u8(a.flags).u8(a.stacks).u8(a.caster_level).u32(a.spell).u64(a.caster).u32(a.max_ms);
    w.u32(!a.expires_ms ? 0xffffffffu
                        : a.expires_ms > now_ms ? static_cast<uint32_t>(a.expires_ms - now_ms) : 0);
  }
}

void put_entity(Writer& w, const Entity& e, uint64_t now_ms) {
  bool path = !e.spline.path.empty();
  uint16_t fields = 0;
  for (uint32_t v : e.fields) fields = static_cast<uint16_t>(fields + (v != 0));
  w.u8(static_cast<uint8_t>(e.type)).u8(static_cast<uint8_t>((e.has_position ? 1 : 0) | (path ? 2 : 0)));
  w.u16(static_cast<uint16_t>(e.auras.size())).u16(fields).u16(0);
  w.u32(e.move_flags).f32(e.position.x).f32(e.position.y).f32(e.position.z).f32(e.orientation);
  w.f32(e.speeds[kRun]).f32(e.speeds[kWalk]);
  bool casting = e.casting_spell && e.casting_until_ms > now_ms;
  w.u32(casting ? e.casting_spell : 0);
  w.u32(casting ? static_cast<uint32_t>(e.casting_until_ms - now_ms) : 0);
  w.u8(casting ? e.casting_wire_id : 0).zeros(3);
  if (path) put_path(w, e.spline, now_ms);
  put_auras(w, e, now_ms);
  for (size_t i = 0; i < e.fields.size(); ++i)
    if (e.fields[i]) w.u16(static_cast<uint16_t>(i)).u32(e.fields[i]);
}

void put_record(Writer& out, uint16_t type, uint64_t time_ms, uint64_t guid, ByteView payload) {
  out.u16(type).u16(0).u32(static_cast<uint32_t>(kRecordHeader + payload.size())).u64(time_ms).u64(guid);
  out.bytes(payload);
}

bool get_path(Reader& r, Spline* s, uint64_t time_ms) {
  s->flags = r.u32();
  s->duration_ms = r.u32();
  uint32_t elapsed = r.u32(), points = r.u32();
  if (!r.ok() || points > r.remaining() / 12) return false;
  s->start_ms = time_ms - elapsed;
  s->path.resize(points);
  for (Vec3& p : s->path) p.x = r.f32(), p.y = r.f32(), p.z = r.f32();
  return r.ok();
}

bool get_auras(Reader& r, uint16_t count, std::vector<Aura>* out, uint64_t time_ms) {
  out->clear();
  for (uint16_t i = 0; i < count; ++i) {
    Aura a;
    a.slot = r.u8(), a.flags = r.u8(), a.stacks = r.u8(), a.caster_level = r.u8();
    a.spell = r.u32(), a.caster = r.u64(), a.max_ms = r.u32();
    uint32_t remaining = r.u32();
    a.expires_ms = remaining == 0xffffffffu ? 0 : time_ms + remaining;
    if (!r.ok()) return false;
    out->push_back(a);
  }
  return true;
}

bool get_fields(Reader& r, uint16_t count, Entity* e) {
  for (uint16_t i = 0; i < count; ++i) {
    uint16_t index = r.u16();
    uint32_t value = r.u32();
    if (!r.ok()) return false;
    if (index >= e->fields.size()) e->fields.resize(size_t{index} + 1);
    e->fields[index] = value;
  }
  return true;
}

}  // namespace

Spectator::~Spectator() {
  loop_.cancel(flush_timer_);
  if (file_) Disk::get().close(std::move(file_));
}

void Spectator::begin_batch(Writer& out, uint16_t flags, uint32_t seq) const {
  out.u32(kMagic).u16(kVersion).u16(flags).u32(seq).u32(map_).u64(guid_);
  out.u64(Loop::clock_ms()).u64(wall_ms());
}

bool Spectator::watched(int stream) const {
  bool packets = stream == 1;
  if (file_ && file_packets_ == packets) return true;
  for (const Subscriber& s : subscribers_)
    if (s.packets == packets) return true;
  return false;
}

void Spectator::put(int stream, uint16_t type, uint64_t time_ms, uint64_t guid, ByteView body) {
  Writer& batch = batch_[stream];
  if (!batch.data().empty() && batch.data().size() + kRecordHeader + body.size() > kBatchLimit) flush_stream(stream);
  if (batch.data().empty()) {
    begin_batch(batch, 0, next_seq_[stream]);
    if (!flush_timer_)
      flush_timer_ = loop_.after(kFlushMs, [this] {
        flush_timer_ = 0;
        flush();
      });
  }
  put_record(batch, type, time_ms, guid, body);
}

void Spectator::add(uint16_t type, uint64_t time_ms, uint64_t guid, const Writer& payload) {
  if (!active()) return;
  for (int stream = 0; stream < 2; ++stream)
    if (watched(stream)) put(stream, type, time_ms, guid, payload);
  ++records_;
}

bool spectate::packet_wanted(uint8_t direction, uint16_t opcode, ByteView body) {
  if (direction == 1) {  // Of what the character sends, its own movement only.
    switch (opcode) {
      case 0x0c9: case 0x0ca: case 0x0cb: case 0x0da: case 0x0db: case 0x0ec: case 0x0ed: case 0x0ee: case 0x0f1:
      case 0x0f7: case 0x2b0: case 0x2b1: case 0x359: case 0x35a: case 0x3a7: case 0x3ad: case 0x4d2: case 0x518:
        return true;
      default:
        return opcode >= 0x0b5 && opcode <= 0x0c3;
    }
  }
  switch (opcode) {
    case 0x1ec: case 0x1ee: case 0x2e6: case 0x50d: case 0x2ef: case 0x03b: case 0x4ab: case 0x0fd:  // auth, warden, redirect, addons, characters, cache, tutorial
    case 0x209: case 0x20c: case 0x463: case 0x1dd: case 0x390:                                      // account data, pong, time sync
    case 0x04c: case 0x04d: case 0x04f:                                                              // logout
    case 0x3b3:                                                                                      // GM chat
      return false;
    case 0x096:  // Chat: no whispers (7 to us, 8 foreign, 9 our own echoed).
      return body.empty() || !(body[0] >= 7 && body[0] <= 9);
    default:
      return true;
  }
}

void Spectator::packet(uint8_t direction, uint16_t opcode, ByteView body, uint64_t now_ms) {
  if (!watched(1) || !packet_wanted(direction, opcode, body)) return;
  constexpr size_t kPiece = 40000;
  uint32_t number = ++packet_number_;
  size_t at = 0;
  do {
    size_t n = body.size() - at < kPiece ? body.size() - at : kPiece;
    bool more = at + n < body.size();
    Writer payload;
    payload.u8(direction).u8(more ? kPacketMore : 0).u16(opcode).u32(number);
    payload.data().insert(payload.data().end(), body.data() + at, body.data() + at + n);
    put(1, kPacket, now_ms, 0, payload);
    at += n;
  } while (at < body.size());
  ++packets_;
}

bool Spectator::deliver(Subscriber& subscriber, ByteView batch) {
  if (bus_.send_to_path(subscriber.path, bus::kSpectate, 0, 0, guid_, batch)) {
    ++subscriber.batches;
    return true;
  }
  // A full queue loses this batch and the consumer will see the gap. Any
  // other failure means the consumer is gone.
  if (errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOBUFS) {
    ++subscriber.lost;
    return true;
  }
  return false;
}

void Spectator::write_file(ByteView batch) {
  if (!file_ || file_failed()) return;
  // In one piece: a recording whose disk fails ends after a whole batch.
  Writer whole(4 + batch.size());
  whole.u32(static_cast<uint32_t>(batch.size())).bytes(batch);
  Disk::get().write(file_, whole);
  file_bytes_ += 4 + batch.size();
}

bool Spectator::file_failed() {
  int why = file_ ? file_->error.load() : 0;
  if (!why) return false;
  file_error_ = file_path_ + ": " + strerror(why);
  WB_WARN("spectator", "recording %s ended: %s", file_path_.c_str(), strerror(why));
  Disk::get().close(std::move(file_));
  file_ = nullptr;
  return true;
}

void Spectator::flush() {
  flush_stream(0);
  flush_stream(1);
}

void Spectator::flush_stream(int stream) {
  if (batch_[stream].data().empty()) return;
  ByteView batch = batch_[stream];
  bool packets = stream == 1;
  for (size_t i = 0; i < subscribers_.size();) {
    if (subscribers_[i].packets != packets || deliver(subscribers_[i], batch)) {
      ++i;
    } else {
      WB_INFO("spectator", "subscriber %s is gone", subscribers_[i].path.c_str());
      subscribers_.erase(subscribers_.begin() + static_cast<long>(i));
    }
  }
  if (file_packets_ == packets) write_file(batch);
  batch_[stream].data().clear();
  ++next_seq_[stream];
  ++batches_;
}

std::vector<Bytes> Spectator::snapshot(uint32_t seq) const {
  uint64_t now = Loop::clock_ms();
  std::vector<Bytes> out;
  Writer batch, payload;
  auto start = [&] { begin_batch(batch, kFlagSnapshot, seq); };
  auto emit = [&](uint16_t type, uint64_t guid) {
    if (batch.data().size() + kRecordHeader + payload.data().size() > kBatchLimit) {
      out.push_back(std::move(batch.data()));
      batch.data().clear();
      start();
    }
    put_record(batch, type, now, guid, payload);
    payload.data().clear();
  };
  start();
  auto count = static_cast<uint32_t>(world_.entities().size());
  payload.u32(count);
  emit(kSnapshotBegin, guid_);
  for (const Entity& entity : world_.entities()) {
    put_entity(payload, entity, now);
    emit(kEntity, entity.guid);
  }
  payload.u32(count);
  emit(kSnapshotEnd, guid_);
  out.push_back(std::move(batch.data()));
  return out;
}

Bytes spectate::rest_of_flight(const Entity& e, uint64_t now_ms) {
  constexpr uint32_t kFlying = 0x2000, kCatmullRom = 0x40000;
  const Spline& s = e.spline;
  if (!s.active(now_ms) || s.path.size() < 2 || now_ms < s.start_ms || !(s.flags & (kFlying | kCatmullRom))) return {};
  auto length = [&](size_t i) { return distance(s.path[i - 1], s.path[i]); };
  float total = 0;
  for (size_t i = 1; i < s.path.size(); ++i) total += length(i);
  float flown = total * static_cast<float>(now_ms - s.start_ms) / static_cast<float>(s.duration_ms);
  size_t next = 1;   // The first point still ahead.
  while (next + 1 < s.path.size() && flown >= length(next)) flown -= length(next++);
  auto points = static_cast<uint32_t>(s.path.size() - next);
  auto vec3 = [](Writer& w, const Vec3& p) { w.f32(p.x).f32(p.y).f32(p.z); };
  Writer w;
  size_t mask = w.data().size();
  w.u8(0);
  for (int i = 0; i < 8; ++i)
    if (auto byte = static_cast<uint8_t>(e.guid >> (8 * i))) {
      w.data()[mask] |= static_cast<uint8_t>(1u << i);
      w.u8(byte);
    }
  w.u8(0);
  vec3(w, e.position_at(now_ms));
  w.u32(s.id).u8(0);
  w.u32(points > 1 ? s.flags & (kFlying | kCatmullRom) : kFlying);   // No curve through a single point.
  w.u32(static_cast<uint32_t>(s.start_ms + s.duration_ms - now_ms)).u32(points);
  for (size_t i = next; i < s.path.size(); ++i) vec3(w, s.path[i]);
  return std::move(w.data());
}

// Somebody already in the air: the server tells the path once, at take-off, and nothing more until the
// landing. Who joins in between gets the rest of it.
void Spectator::tell_flight() {
  uint64_t now = Loop::clock_ms();
  if (const Entity* self = world_.find(guid_))
    if (Bytes rest = spectate::rest_of_flight(*self, now); !rest.empty()) packet(0, op::SMSG_MONSTER_MOVE, rest, now);
}

std::vector<uint32_t> spectate::items_named(uint16_t opcode, ByteView body) {
  std::vector<uint32_t> out;
  auto at = [&](size_t offset) {
    Reader r(body);
    r.skip(offset);
    uint32_t item = r.u32();
    if (r.ok() && item) out.push_back(item);
  };
  switch (opcode) {
    case op::SMSG_LOOT_RESPONSE:   // Guid, kind u8, money u32, count u8; then 22 bytes each: slot u8, item u32, ...
      if (body.size() > 13)
        for (size_t i = 0; i < body[13]; ++i) at(14 + 22 * i + 1);
      break;
    case op::SMSG_LOOT_START_ROLL: at(16); break;
    case op::SMSG_LOOT_ROLL: at(20); break;
    case op::SMSG_LOOT_ROLL_WON:
    case op::SMSG_LOOT_ALL_PASSED: at(12); break;
    case op::SMSG_ITEM_PUSH_RESULT: at(25); break;
    case op::SMSG_MESSAGECHAT: {   // "|Hitem:2318:0:..."
      std::string_view text(reinterpret_cast<const char*>(body.data()), body.size());
      constexpr std::string_view link = "|Hitem:";
      for (size_t p = text.find(link); p != text.npos; p = text.find(link, p + 1)) {
        uint64_t item = 0;
        for (size_t i = p + link.size(); i < text.size() && text[i] >= '0' && text[i] <= '9' && item < 0xffffffffull; ++i)
          item = item * 10 + static_cast<uint64_t>(text[i] - '0');
        if (item && item <= 0xffffffffull) out.push_back(static_cast<uint32_t>(item));
      }
      break;
    }
  }
  return out;
}

void Spectator::subscribe(const std::string& socket_path, bool packets) {
  flush();  // What is buffered describes changes the snapshot will already contain.
  unsubscribe(socket_path);
  packet_joins_ += packets;
  Subscriber subscriber{socket_path, packets};
  for (const Bytes& batch : snapshot(next_seq_[packets ? 1 : 0]))
    if (!deliver(subscriber, batch)) return;
  subscribers_.push_back(std::move(subscriber));
  if (packets) tell_flight();
}

bool Spectator::unsubscribe(const std::string& socket_path) {
  for (size_t i = 0; i < subscribers_.size(); ++i)
    if (subscribers_[i].path == socket_path) {
      subscribers_.erase(subscribers_.begin() + static_cast<long>(i));
      return true;
    }
  return false;
}

bool Spectator::record(const std::string& file, std::string* error, bool packets) {
  flush();
  stop_recording();
  file_ = Disk::create(file, error);  // Never overwrites.
  if (!file_) return false;
  file_error_.clear();
  file_path_ = file;
  file_packets_ = packets;
  packet_joins_ += packets;
  file_bytes_ = 8;
  Disk::get().write(file_, view(std::string_view(kFileMagic, 8)));
  for (const Bytes& batch : snapshot(next_seq_[packets ? 1 : 0])) write_file(batch);
  if (packets && file_) tell_flight();
  return file_ != nullptr;
}

void Spectator::stop_recording() {
  if (file_) flush();   // May find that it failed.
  if (!file_ || file_failed()) return;
  closing_ = file_;
  Disk::get().close(std::move(file_));
  file_ = nullptr;
}

std::string Spectator::status(bool full) const {
  std::string out = strf("records=%llu\nbatches=%llu\nnext_seq=%u\n",
                         static_cast<unsigned long long>(records_),
                         static_cast<unsigned long long>(batches_), next_seq_[0]);
  if (full)
    out += strf("packets=%llu\npacket_next_seq=%u\n", static_cast<unsigned long long>(packets_), next_seq_[1]);
  if (file_)
    out += strf("recording=%s%s\nrecorded_bytes=%llu\n", file_path_.c_str(), file_packets_ ? " packets" : "",
                static_cast<unsigned long long>(file_bytes_));
  for (const Subscriber& s : subscribers_)
    out += strf("subscriber=%s%s batches=%llu lost=%llu\n", s.path.c_str(), s.packets ? " packets" : "",
                static_cast<unsigned long long>(s.batches), static_cast<unsigned long long>(s.lost));
  if (!active()) out += "nobody is watching\n";
  if (file_) out += strf("recording_waiting=%llu\n", static_cast<unsigned long long>(file_->waiting));
  if (closing_ && !closing_->closed)
    out += strf("recording_closing=%s\nclosing_waiting=%llu\n", closing_->path.c_str(), static_cast<unsigned long long>(closing_->waiting));
  if (!file_error_.empty()) out += "recording_failed=" + file_error_ + "\n";
  return out;
}

void Spectator::on_create(const Entity& e, uint64_t now_ms) {
  if (!active()) return;
  Writer w(256);
  put_entity(w, e, now_ms);
  add(kEntity, now_ms, e.guid, w);
}

void Spectator::on_values(const Entity& e, const std::vector<uint16_t>& changed, uint64_t now_ms) {
  if (!active() || changed.empty()) return;
  Writer w(4 + changed.size() * 6);
  w.u16(static_cast<uint16_t>(changed.size())).u16(0);
  for (uint16_t index : changed) w.u16(index).u32(e.u32(index));
  add(kValues, now_ms, e.guid, w);
}

void Spectator::on_move(const Entity& e, uint64_t now_ms) {
  if (!active()) return;
  Writer w(64);
  bool path = !e.spline.path.empty();
  w.u32(e.move_flags).f32(e.position.x).f32(e.position.y).f32(e.position.z).f32(e.orientation);
  w.u8(path).zeros(3);
  if (path) put_path(w, e.spline, now_ms);
  add(kMove, now_ms, e.guid, w);
}

void Spectator::on_destroy(uint64_t guid, uint64_t now_ms) {
  if (active()) add(kDestroy, now_ms, guid, Writer());
}

void Spectator::on_auras(const Entity& e, uint64_t now_ms) {
  if (!active()) return;
  Writer w(4 + e.auras.size() * 24);
  w.u16(static_cast<uint16_t>(e.auras.size())).u16(0);
  put_auras(w, e, now_ms);
  add(kAuras, now_ms, e.guid, w);
}

void Spectator::on_combat(const CombatEvent& c) {
  if (!active()) return;
  Writer w(24);
  w.u8(c.kind).u8(c.flags).u8(c.outcome).u8(c.school).u64(c.target).u32(c.spell).u32(c.amount).u32(c.over);
  add(kCombat, c.at_ms, c.source, w);
}

void Spectator::on_cast(const CastEvent& c) {
  if (!active()) return;
  Writer w(12);
  w.u8(c.kind).u8(c.wire_id).u16(0).u32(c.spell).u32(c.cast_time_ms);
  add(kCast, c.at_ms, c.caster, w);
}

void Spectator::on_clear(uint64_t now_ms) {
  if (active()) add(kClear, now_ms, guid_, Writer());
}

// ---------------------------------------------------------------------------

bool SpectatorMirror::apply(ByteView bytes, std::string* text) {
  Reader r(bytes);
  if (r.u32() != kMagic || r.u16() != kVersion) return false;
  uint16_t flags = r.u16();
  uint32_t seq = r.u32();
  uint32_t map = r.u32();
  uint64_t observer = r.u64(), mono = r.u64();
  r.u64();  // Wall clock.
  if (!r.ok()) return false;
  bool snapshot = flags & kFlagSnapshot;
  if (snapshot) {
    expect_seq_ = seq;  // Live batches resume here.
  } else {
    if (!synced_) return true;        // Nothing to build on yet.
    if (seq < expect_seq_) return true;  // Already contained in the snapshot.
    if (seq != expect_seq_) ++gaps_;
    expect_seq_ = seq + 1;
  }
  observer_ = observer, map_ = map, now_ms_ = mono;
  auto line = [&](const std::string& s) {
    if (text) *text += s;
  };

  while (r.remaining() > 0) {
    uint16_t type = r.u16();
    r.u16();
    uint32_t size = r.u32();
    uint64_t time_ms = r.u64(), guid = r.u64();
    if (!r.ok() || size < kRecordHeader || size - kRecordHeader > r.remaining()) return false;
    Reader p(r.take(size - kRecordHeader));
    ++records_;
    auto g = static_cast<unsigned long long>(guid);
    switch (type) {
      case kSnapshotBegin:
        entities_.clear();
        in_snapshot_ = true;
        synced_ = false;
        line(strf("snapshot: %u entities, map %u\n", p.u32(), map));
        break;
      case kSnapshotEnd:
        if (!in_snapshot_ || p.u32() != entities_.size()) return false;
        in_snapshot_ = false;
        synced_ = true;
        break;
      case kEntity: {
        Entity e;
        e.guid = guid;
        e.type = static_cast<ObjectType>(p.u8());
        uint8_t bits = p.u8();
        uint16_t auras = p.u16(), fields = p.u16();
        p.u16();
        e.has_position = bits & 1;
        e.move_flags = p.u32();
        e.position.x = p.f32(), e.position.y = p.f32(), e.position.z = p.f32();
        e.orientation = p.f32();
        e.speeds[kRun] = p.f32(), e.speeds[kWalk] = p.f32();
        e.casting_spell = p.u32();
        uint32_t cast_left = p.u32();
        e.casting_wire_id = p.u8();
        p.skip(3);
        e.casting_until_ms = e.casting_spell ? time_ms + cast_left : 0;
        e.position_ms = e.created_ms = e.updated_ms = time_ms;
        if (!p.ok() || ((bits & 2) && !get_path(p, &e.spline, time_ms)) ||
            !get_auras(p, auras, &e.auras, time_ms) || !get_fields(p, fields, &e) || !p.done())
          return false;
        if (!in_snapshot_)
          line(strf("%llu  + %016llx type %u entry %u at %.1f %.1f %.1f\n",
                    static_cast<unsigned long long>(time_ms), g, static_cast<unsigned>(e.type),
                    e.entry(), e.position.x, e.position.y, e.position.z));
        entities_[guid] = std::move(e);
        break;
      }
      case kMove: {
        auto it = entities_.find(guid);
        Entity scratch;
        Entity& e = it == entities_.end() ? scratch : it->second;
        e.move_flags = p.u32();
        e.position.x = p.f32(), e.position.y = p.f32(), e.position.z = p.f32();
        e.orientation = p.f32();
        bool path = p.u8();
        p.skip(3);
        e.spline = {};
        if (!p.ok() || (path && !get_path(p, &e.spline, time_ms)) || !p.done()) return false;
        e.has_position = true;
        e.position_ms = time_ms;
        line(strf("%llu  > %016llx at %.1f %.1f %.1f%s\n", static_cast<unsigned long long>(time_ms),
                  g, e.position.x, e.position.y, e.position.z,
                  path ? strf(" path %zu points %u ms", e.spline.path.size(), e.spline.duration_ms).c_str() : ""));
        break;
      }
      case kValues: {
        uint16_t count = p.u16();
        p.u16();
        auto it = entities_.find(guid);
        Entity scratch;
        Entity& e = it == entities_.end() ? scratch : it->second;
        uint32_t health_before = e.health();
        if (!p.ok() || !get_fields(p, count, &e) || !p.done()) return false;
        e.updated_ms = time_ms;
        if (e.is_unit() && e.health() != health_before)
          line(strf("%llu  = %016llx health %u/%u\n", static_cast<unsigned long long>(time_ms), g,
                    e.health(), e.max_health()));
        break;
      }
      case kAuras: {
        uint16_t count = p.u16();
        p.u16();
        auto it = entities_.find(guid);
        Entity scratch;
        Entity& e = it == entities_.end() ? scratch : it->second;
        if (!p.ok() || !get_auras(p, count, &e.auras, time_ms) || !p.done()) return false;
        line(strf("%llu  * %016llx %u auras\n", static_cast<unsigned long long>(time_ms), g, count));
        break;
      }
      case kCast: {
        uint8_t kind = p.u8(), wire_id = p.u8();
        p.u16();
        uint32_t spell = p.u32(), cast_time = p.u32();
        if (!p.done()) return false;
        if (auto it = entities_.find(guid); it != entities_.end()) {
          Entity& e = it->second;
          if (kind == CastEvent::started) {
            e.casting_spell = spell, e.casting_wire_id = wire_id, e.casting_until_ms = time_ms + cast_time;
          } else if (e.casting_spell == spell && e.casting_wire_id == wire_id) {
            e.casting_spell = 0, e.casting_wire_id = 0, e.casting_until_ms = 0;
          }
        }
        static const char* const kinds[] = {"starts", "launches", "fails"};
        line(strf("%llu  ~ %016llx %s spell %u%s\n", static_cast<unsigned long long>(time_ms), g,
                  kinds[kind < 3 ? kind : 2], spell,
                  kind == 0 ? strf(" (%u ms)", cast_time).c_str() : ""));
        break;
      }
      case kCombat: {
        CombatEvent c;
        c.kind = static_cast<CombatEvent::Kind>(p.u8());
        c.flags = p.u8(), c.outcome = p.u8(), c.school = p.u8();
        c.critical = (c.flags & CombatEvent::crit) != 0;
        c.at_ms = time_ms, c.source = guid, c.target = p.u64();
        c.spell = p.u32(), c.amount = p.u32(), c.over = p.u32();
        if (!p.done()) return false;
        if (combat_.size() >= 256) combat_.erase(combat_.begin(), combat_.begin() + 64);
        combat_.push_back(c);
        static const char* const kinds[] = {"hits", "spell-hits", "heals"};
        line(strf("%llu  ! %016llx %s %016llx for %u%s\n", static_cast<unsigned long long>(time_ms), g,
                  kinds[c.kind < 3 ? c.kind : 0], static_cast<unsigned long long>(c.target), c.amount,
                  c.spell ? strf(" (spell %u)", c.spell).c_str() : ""));
        break;
      }
      case kDestroy:
        entities_.erase(guid);
        line(strf("%llu  - %016llx\n", static_cast<unsigned long long>(time_ms), g));
        break;
      case kClear:
        entities_.clear();
        line(strf("%llu  world cleared\n", static_cast<unsigned long long>(time_ms)));
        break;
      case kPacket: {
        uint8_t direction = p.u8(), flags = p.u8();
        uint16_t opcode = p.u16();
        uint32_t number = p.u32();
        if (!p.ok()) return false;
        size_t bytes = size - kRecordHeader - 8;
        packet_bytes_ += bytes;
        if (!(flags & kPacketMore)) ++packets_;
        line(strf("%llu  packet %u %s 0x%03x %zu bytes%s\n", static_cast<unsigned long long>(time_ms), number,
                  direction ? "sent" : "received", opcode, bytes, flags & kPacketMore ? " (more follow)" : ""));
        break;
      }
      default:
        break;  // A newer record type: skipped by its size.
    }
  }
  return r.ok();
}

}  // namespace wb
