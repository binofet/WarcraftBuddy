#include "brain/recorder.h"

#include <fcntl.h>
#include <unistd.h>
#include <zlib.h>

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstring>

#include "base/log.h"
#include "game/update_fields.h"

namespace wb {
namespace {

constexpr size_t kChunkBytes = 64 * 1024;
constexpr uint64_t kSpare = 2 * kChunkBytes;   // Kept free under the size limit for the last chunks.

uint64_t micros() {
  return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(
                                   std::chrono::steady_clock::now().time_since_epoch()).count());
}

template <class T>
ByteView raw(const T& v) {
  return {reinterpret_cast<const uint8_t*>(&v), sizeof(v)};
}

bool write_all(int fd, ByteView data) {
  size_t at = 0;
  while (at < data.size()) {
    ssize_t n = write(fd, data.data() + at, data.size() - at);
    if (n < 0 && errno == EINTR) continue;
    if (n <= 0) return false;
    at += static_cast<size_t>(n);
  }
  return true;
}

}  // namespace

std::unique_ptr<TrainingRecorder> TrainingRecorder::open(const std::string& path, Limits limits, uint64_t self, const World& world,
                                         const std::string& header, WorldListener* next, uint64_t now_ms,
                                         std::string* error) {
  int fd = ::open(path.c_str(), O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0644);
  if (fd < 0) return *error = path + ": " + strerror(errno), nullptr;
  std::unique_ptr<TrainingRecorder> r(new TrainingRecorder(world, next));
  r->file_ = fd, r->path_ = path, r->limits_ = limits, r->self_ = self, r->started_ms_ = now_ms;
  r->chunk_.data().reserve(kChunkBytes + sizeof(Frame));
  Writer w;
  w.str(rec::kFileMagic).u32(static_cast<uint32_t>(header.size())).str(header);
  if (!write_all(fd, w)) {
    *error = path + ": " + strerror(errno);
    return nullptr;
  }
  r->bytes_ = w.data().size();
  return r;
}

TrainingRecorder::~TrainingRecorder() {
  if (file_ >= 0) close(file_);
}

void TrainingRecorder::add(uint16_t type, uint64_t time_ms, ByteView payload) {
  if (file_ < 0) return;
  chunk_.u16(type).u16(0).u32(static_cast<uint32_t>(payload.size())).u64(time_ms).bytes(payload);
}

void TrainingRecorder::flush(uint64_t now_ms) {
  if (file_ < 0 || chunk_.data().empty()) return;
  uint64_t begin = micros();
  uLongf packed = compressBound(static_cast<uLong>(chunk_.data().size()));
  Bytes out(12 + packed);
  bool ok = compress2(out.data() + 12, &packed, chunk_.data().data(), static_cast<uLong>(chunk_.data().size()), 1) == Z_OK;
  uint32_t head[3] = {rec::kChunkMagic, static_cast<uint32_t>(chunk_.data().size()), static_cast<uint32_t>(packed)};
  memcpy(out.data(), head, sizeof(head));
  out.resize(12 + packed);
  ok = ok && write_all(file_, out);
  if (!ok) {
    ended_ = std::string("writing failed: ") + strerror(errno);
    WB_WARN("recorder", "%s: %s", path_.c_str(), ended_.c_str());
    close(file_);
    file_ = -1, stopped_ms_ = now_ms;
  } else {
    bytes_ += out.size(), raw_bytes_ += chunk_.data().size();
  }
  chunk_.data().clear();
  last_ = Frame{};   // The next chunk stands on its own.
  uint64_t took = micros() - begin;
  flush_us_ += took;
  flush_max_us_ = std::max(flush_max_us_, took);
}

void TrainingRecorder::stop(const std::string& why, uint64_t now_ms) {
  if (file_ < 0) return;
  add(rec::kEnd, now_ms, view(why));
  flush(now_ms);
  if (file_ < 0) return;
  close(file_);
  file_ = -1, ended_ = why, stopped_ms_ = now_ms;
  chunk_ = Writer(), scratch_ = Writer();
  WB_INFO("recorder", "%s: %s after %llu ticks", path_.c_str(), why.c_str(), static_cast<unsigned long long>(ticks_));
}

bool TrainingRecorder::check(uint64_t now_ms) {
  if (file_ >= 0 && now_ms - started_ms_ >= limits_.ms) stop("time limit", now_ms);
  return file_ >= 0;
}

void TrainingRecorder::tick(const brain::Observation& observation, const SenseBuilder::Inputs& in, uint64_t now_ms) {
  if (!check(now_ms)) return;
  if (chunk_.data().size() >= kChunkBytes) {
    flush(now_ms);
    if (bytes_ + kSpare > limits_.bytes) stop("size limit", now_ms);
    if (file_ < 0) return;
  }
  uint64_t begin = micros();
  frame_.observation = observation;
  senses_.build(in, observation, now_ms, &frame_.senses);
  static_assert(sizeof(Frame) % 4 == 0 && sizeof(Frame) == sizeof(brain::Observation) + sizeof(brain::Senses));
  constexpr size_t words = sizeof(Frame) / 4, mask_bytes = (words + 7) / 8;
  Bytes& out = scratch_.data();
  out.assign(mask_bytes + sizeof(Frame), 0);
  const auto* now = reinterpret_cast<const uint8_t*>(&frame_);
  const auto* before = reinterpret_cast<const uint8_t*>(&last_);
  size_t at = mask_bytes;
  for (size_t i = 0; i < words; ++i) {
    if (memcmp(now + i * 4, before + i * 4, 4) == 0) continue;
    out[i / 8] = static_cast<uint8_t>(out[i / 8] | 1u << (i % 8));
    memcpy(out.data() + at, now + i * 4, 4);
    at += 4;
  }
  add(rec::kTick, now_ms, {out.data(), at});
  last_ = frame_;
  ++ticks_;
  tick_us_ += micros() - begin;
}

void TrainingRecorder::action(const brain::Action& action, uint64_t result, rec::Origin origin, const std::string& why,
                      uint64_t now_ms) {
  if (file_ < 0) return;
  Writer w(160);
  w.bytes(raw(action)).u64(result).u8(origin).zeros(7);
  if (!result) w.str(std::string_view(why).substr(0, 96));
  add(rec::kAction, now_ms, w);
  ++actions_;
}

void TrainingRecorder::outcomes(const Caster& caster, const BgScores& scores, uint64_t now_ms) {
  if (file_ < 0) return;
  const auto& all = caster.presses();
  for (const Press& p : all) {
    // Presses from before the recording began are left out.
    if (p.pressed_ms < started_ms_) continue;
    auto state = static_cast<uint16_t>(static_cast<unsigned>(p.stage) + 1);
    uint16_t& seen = presses_[p.id];
    if (seen == state) continue;
    seen = state;
    rec::PressRecord r{};
    r.id = p.id, r.spell = p.spell, r.tag = p.tag, r.target = p.target.unit ? p.target.unit : p.target.object;
    r.pressed_ms = p.pressed_ms, r.resolved_ms = p.resolved_ms, r.cast_time_ms = p.cast_time_ms;
    r.yards = p.yards, r.facing = p.facing, r.angle = p.angle;
    r.stage = static_cast<uint8_t>(p.stage), r.fail_reason = p.fail_reason, r.interrupted = p.interrupted;
    r.hits = p.hits, r.misses = p.misses, r.item_error = p.item_error;
    add(rec::kPress, now_ms, raw(r));
  }
  if (presses_.size() > 1024 && !all.empty())
    std::erase_if(presses_, [&](const auto& kv) { return kv.first < all.front().id; });

  if (!scores.known) {
    match_ended_ = false, scores_at_ms_ = 0;
    own_score_.clear();
    return;
  }
  if (scores.at_ms == scores_at_ms_ || match_ended_) return;
  scores_at_ms_ = scores.at_ms;
  Writer w;
  uint16_t rows = 0;
  for (const BgScore& p : scores.players) {
    if (!scores.ended && p.guid != self_) continue;
    ++rows;
    w.u64(p.guid).u32(p.killing_blows).u32(p.honorable_kills).u32(p.deaths).u32(p.bonus_honor).u32(p.damage);
    w.u32(p.healing).u32(static_cast<uint32_t>(p.objectives.size()));
    for (uint32_t v : p.objectives) w.u32(v);
  }
  if (!scores.ended && w.data() == own_score_) return;
  own_score_ = w.data();
  match_ended_ = scores.ended;
  Writer whole;
  whole.u8(scores.ended).u8(scores.winner).u16(rows).bytes(w);
  add(rec::kScore, scores.at_ms, whole);
}

void TrainingRecorder::policy(const std::string& text, uint64_t now_ms) { add(rec::kPolicy, now_ms, view(text)); }

void TrainingRecorder::on_values(const Entity& e, const std::vector<uint16_t>& changed, uint64_t now) {
  if (e.is_unit() && e.health() == 0 && e.max_health() != 0 &&
      std::find(changed.begin(), changed.end(), static_cast<uint16_t>(field::UNIT_HEALTH)) != changed.end()) {
    Writer w(16);
    w.u64(e.guid).u8(e.type == ObjectType::player).u8(e.guid == self_).zeros(6);
    add(rec::kDeath, now, w);
  }
  next_->on_values(e, changed, now);
}

void TrainingRecorder::on_combat(const CombatEvent& c) {
  uint8_t who = 0;
  if (c.source == self_) who |= 1;
  else if (const Entity* e = world_.find(c.source);
           e && e->type == ObjectType::unit &&
           (e->u64(field::UNIT_SUMMONED_BY) == self_ || e->u64(field::UNIT_CREATED_BY) == self_ ||
            e->u64(field::UNIT_CHARMED_BY) == self_))
    who |= 2;
  if (c.target == self_) who |= 4;
  if (who) {
    rec::CombatRecord r{};
    r.source = c.source, r.target = c.target, r.spell = c.spell, r.amount = c.amount, r.over = c.over;
    r.kind = c.kind, r.who = who;
    add(rec::kCombat, c.at_ms, raw(r));
  }
  next_->on_combat(c);
}

std::string TrainingRecorder::status(uint64_t now_ms) const {
  auto n = [](uint64_t v) { return static_cast<unsigned long long>(v); };
  return strf("recording=%s\nfile=%s\nended=%s\nseconds=%llu\nlimit_seconds=%llu\nbytes=%llu\nraw_bytes=%llu\n"
              "limit_bytes=%llu\nticks=%llu\nactions=%llu\ntick_mean_us=%llu\nflush_total_us=%llu\nflush_max_us=%llu\n",
              file_ >= 0 ? "yes" : "no", path_.c_str(), ended_.c_str(),
              n(((stopped_ms_ ? stopped_ms_ : now_ms) - started_ms_) / 1000), n(limits_.ms / 1000), n(bytes_),
              n(raw_bytes_), n(limits_.bytes), n(ticks_), n(actions_), n(ticks_ ? tick_us_ / ticks_ : 0), n(flush_us_),
              n(flush_max_us_));
}

}  // namespace wb
