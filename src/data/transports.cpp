#include "data/transports.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>

namespace wb {
namespace {

// The server works in single precision throughout; so does this, in the same
// order of operations, so the times it derives round the same way.
constexpr float kPi = 3.14159265358979323846f;
constexpr float kTwoPi = 2.0f * kPi;
constexpr uint32_t kNoMap = 0xffffffffu;

// TaxiPathNode.dbc, 3.3.5a (build 12340): id, path, index, map, x, y, z, flags, delay, two event ids.
constexpr uint32_t kNodeFields = 11, kNodePath = 1, kNodeIndex = 2, kNodeMap = 3, kNodeX = 4, kNodeFlags = 7,
                   kNodeDelay = 8;
constexpr uint32_t kFlagTeleport = 1, kFlagStop = 2;

// The template index (tools/transports.py): tag, u32 rows, then fixed rows.
constexpr char kIndexTag[] = "WBTRAN01";
constexpr size_t kIndexRow = 64, kIndexName = 44;

float normalize_angle(float o) {
  if (o < 0) return -std::fmod(-o, kTwoPi) + kTwoPi;
  return std::fmod(o, kTwoPi);
}

Vec3 add(const Vec3& a, const Vec3& b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
Vec3 sub(const Vec3& a, const Vec3& b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
Vec3 scale(const Vec3& a, float s) { return {a.x * s, a.y * s, a.z * s}; }
float length(const Vec3& a) { return std::sqrt(a.x * a.x + a.y * a.y + a.z * a.z); }
// A point on the line through a and b; t outside 0..1 runs past the ends.
Vec3 along(const Vec3& a, const Vec3& b, float t) { return add(a, scale(sub(b, a), t)); }

// Catmull-Rom over four consecutive points: the curve runs from p[1] to p[2].
constexpr float kCatmullRom[4][4] = {
    {-0.5f, 1.5f, -1.5f, 0.5f}, {1.0f, -2.5f, 2.0f, -0.5f}, {-0.5f, 0.0f, 0.5f, 0.0f}, {0.0f, 1.0f, 0.0f, 0.0f}};

Vec3 weigh(const Vec3* p, const float powers[4]) {
  float w[4];
  for (int i = 0; i < 4; ++i) {
    w[i] = 0.0f;
    for (int j = 0; j < 4; ++j) w[i] += powers[j] * kCatmullRom[j][i];
  }
  return add(add(add(scale(p[0], w[0]), scale(p[1], w[1])), scale(p[2], w[2])), scale(p[3], w[3]));
}
Vec3 curve(const Vec3* p, float t) {
  const float powers[4] = {t * t * t, t * t, t, 1.0f};
  return weigh(p, powers);
}
Vec3 curve_slope(const Vec3* p, float t) {
  const float powers[4] = {3.0f * t * t, 2.0f * t, 1.0f, 0.0f};
  return weigh(p, powers);
}
// The server measures a segment as three straight pieces.
float curve_length(const Vec3* p) {
  constexpr int kSteps = 3;
  Vec3 at = p[1];
  double sum = 0;
  for (int i = 1; i <= kSteps; ++i) {
    Vec3 next = curve(p, static_cast<float>(i) / static_cast<float>(kSteps));
    sum += length(sub(next, at));
    at = next;
  }
  return static_cast<float>(sum);
}
// The way a transport faces: against its direction of travel.
float facing(const Vec3& slope) { return normalize_angle(std::atan2(slope.y, slope.x) + kPi); }

uint32_t to_ms(float seconds) {
  float ms = seconds * 1000;
  return ms > 0 ? static_cast<uint32_t>(ms) : 0;
}

bool read_file(const std::string& path, std::vector<uint8_t>* out) {
  FILE* f = fopen(path.c_str(), "rbe");
  if (!f) return false;
  uint8_t buffer[65536];
  size_t n;
  while ((n = fread(buffer, 1, sizeof buffer, f)) > 0) out->insert(out->end(), buffer, buffer + n);
  bool ok = !ferror(f);
  fclose(f);
  return ok;
}

uint32_t u32_at(const uint8_t* record, uint32_t field) {
  uint32_t v;
  memcpy(&v, record + size_t{field} * 4, 4);
  return v;
}
float f32_at(const uint8_t* record, uint32_t field) {
  float v;
  memcpy(&v, record + size_t{field} * 4, 4);
  return v;
}

}  // namespace

bool Transports::load_nodes(const std::string& dbc_dir) {
  std::vector<uint8_t> file;
  if (dbc_dir.empty() || !read_file(dbc_dir + "/TaxiPathNode.dbc", &file) || file.size() < 20) return false;
  uint32_t records = u32_at(file.data(), 1), fields = u32_at(file.data(), 2), record_size = u32_at(file.data(), 3),
           string_size = u32_at(file.data(), 4);
  if (memcmp(file.data(), "WDBC", 4) != 0 || fields != kNodeFields || record_size != fields * 4 ||
      20 + uint64_t{records} * record_size + string_size != file.size())
    return false;
  nodes_.clear();
  nodes_.reserve(records);
  for (uint32_t i = 0; i < records; ++i) {
    const uint8_t* r = file.data() + 20 + size_t{i} * record_size;
    nodes_.push_back({u32_at(r, kNodePath), u32_at(r, kNodeIndex), u32_at(r, kNodeMap),
                      {f32_at(r, kNodeX), f32_at(r, kNodeX + 1), f32_at(r, kNodeX + 2)},
                      u32_at(r, kNodeFlags), u32_at(r, kNodeDelay)});
  }
  std::stable_sort(nodes_.begin(), nodes_.end(), [](const Node& a, const Node& b) {
    return a.path != b.path ? a.path < b.path : a.index < b.index;
  });
  return true;
}

bool Transports::load(const std::string& dbc_dir, const std::string& index_path) {
  std::vector<uint8_t> index;
  if (!load_nodes(dbc_dir) || !read_file(index_path, &index) || index.size() < 12 ||
      memcmp(index.data(), kIndexTag, 8) != 0)
    return false;
  uint32_t rows = u32_at(index.data(), 2);
  if (12 + uint64_t{rows} * kIndexRow > index.size()) return false;
  paths_.clear();
  for (uint32_t i = 0; i < rows; ++i) {
    const uint8_t* r = index.data() + 12 + size_t{i} * kIndexRow;
    TransportTemplate t;
    t.entry = u32_at(r, 0);
    t.taxi_path = u32_at(r, 1);
    t.move_speed = u32_at(r, 2);
    t.accel_rate = u32_at(r, 3);
    t.can_be_stopped = (u32_at(r, 4) & 1) != 0;
    const char* name = reinterpret_cast<const char*>(r + 20);
    t.name.assign(name, strnlen(name, kIndexName));
    add(t);   // a template the server would skip is skipped here too
  }
  return true;
}

// TransportAnimation.dbc, 3.3.5a: id, transport entry, time in ms, x, y, z, sequence.
bool Transports::load_lifts(const std::string& dbc_dir) {
  std::vector<uint8_t> file;
  if (dbc_dir.empty() || !read_file(dbc_dir + "/TransportAnimation.dbc", &file) || file.size() < 20) return false;
  uint32_t records = u32_at(file.data(), 1), size = u32_at(file.data(), 3);
  if (memcmp(file.data(), "WDBC", 4) != 0 || size < 28 || 20 + uint64_t{records} * size > file.size()) return false;
  std::vector<std::pair<uint32_t, LiftPath::Frame>> all;
  all.reserve(records);
  for (uint32_t i = 0; i < records; ++i) {
    const uint8_t* r = file.data() + 20 + size_t{i} * size;
    all.push_back({u32_at(r, 1), {u32_at(r, 2), {f32_at(r, 3), f32_at(r, 4), f32_at(r, 5)}}});
  }
  std::stable_sort(all.begin(), all.end(), [](const auto& a, const auto& b) {
    return a.first != b.first ? a.first < b.first : a.second.ms < b.second.ms;
  });
  lifts_.clear();
  for (const auto& [entry, frame] : all) {
    if (lifts_.empty() || lifts_.back().entry != entry) lifts_.emplace_back(), lifts_.back().entry = entry;
    lifts_.back().frames.push_back(frame);
    lifts_.back().period_ms = frame.ms;
  }
  std::erase_if(lifts_, [](const LiftPath& l) { return l.frames.size() < 2 || !l.period_ms || l.frames[0].ms; });
  for (LiftPath& l : lifts_) {
    for (size_t i = 0; i + 1 < l.frames.size(); ++i) {
      const LiftPath::Frame &a = l.frames[i], &b = l.frames[i + 1];
      if (distance(a.offset, b.offset) > 0.05f) continue;
      if (!l.stops.empty() && l.stops.back().depart_ms == a.ms) l.stops.back().depart_ms = b.ms;
      else l.stops.push_back({0, a.offset, 0, a.ms, b.ms});
    }
    // A rest over the turn of the loop is one rest.
    if (l.stops.size() > 1 && l.stops.front().arrive_ms == 0 && l.stops.back().depart_ms == l.period_ms &&
        distance(l.stops.front().pos, l.stops.back().pos) < 0.05f) {
      l.stops.front().arrive_ms = l.stops.back().arrive_ms;
      l.stops.pop_back();
    }
    std::erase_if(l.stops, [&](const TransportStop& s) {
      return (s.depart_ms + l.period_ms - s.arrive_ms) % l.period_ms < 1000 && s.depart_ms - s.arrive_ms != l.period_ms;
    });
  }
  return true;
}

const LiftPath* Transports::lift(uint32_t entry) const {
  auto it = std::lower_bound(lifts_.begin(), lifts_.end(), entry, [](const LiftPath& l, uint32_t e) { return l.entry < e; });
  return it != lifts_.end() && it->entry == entry ? &*it : nullptr;
}

Vec3 LiftPath::at(uint32_t path_ms, bool* moving) const {
  if (moving) *moving = false;
  if (frames.size() < 2 || !period_ms) return {};
  path_ms %= period_ms;
  size_t i = 1;
  while (i + 1 < frames.size() && frames[i].ms <= path_ms) ++i;
  const Frame &a = frames[i - 1], &b = frames[i];
  float part = b.ms > a.ms ? static_cast<float>(path_ms - a.ms) / static_cast<float>(b.ms - a.ms) : 0.0f;
  if (moving) *moving = distance(a.offset, b.offset) > 0.05f;
  return {a.offset.x + (b.offset.x - a.offset.x) * part, a.offset.y + (b.offset.y - a.offset.y) * part,
          a.offset.z + (b.offset.z - a.offset.z) * part};
}

const Transports* Transports::get() {
  static Transports transports;
  static bool ok = [] {
    const char* dbc = getenv("WB_DBC_DIR");
    const char* index = getenv("WB_TRANSPORTS");
    const char* home = getenv("HOME");
    // Either half serves without the other.
    bool lifts = dbc && transports.load_lifts(dbc);
    return (dbc && transports.load(dbc, index ? index : std::string(home ? home : "") + "/.local/share/wb/transports.bin")) || lifts;
  }();
  return ok ? &transports : nullptr;
}

bool Transports::add(const TransportTemplate& tmpl) {
  auto first = std::lower_bound(nodes_.begin(), nodes_.end(), tmpl.taxi_path,
                                [](const Node& n, uint32_t path) { return n.path < path; });
  auto last = first;
  while (last != nodes_.end() && last->path == tmpl.taxi_path) ++last;
  const size_t count = static_cast<size_t>(last - first);
  if (count < 2 || tmpl.move_speed == 0 || tmpl.accel_rate == 0) return false;
  for (size_t i = 0; i < count; ++i)
    if (first[i].index != i) return false;   // the server indexes nodes by their own number
  const Node* node = &*first;

  TransportPath out;
  out.tmpl = tmpl;
  std::vector<TransportPath::Frame>& frames = out.frames_;

  // Facing at each node comes from one curve through the whole path, with a
  // point run on before the start and two after the end so every node has
  // neighbours on both sides.
  std::vector<Vec3> whole;
  whole.reserve(count + 3);
  whole.push_back(along(node[0].pos, node[1].pos, -0.2f));
  for (size_t i = 0; i < count; ++i) whole.push_back(node[i].pos);
  whole.push_back(along(whole.back(), whole[whole.size() - 2], -0.2f));
  whole.push_back(along(whole.back(), whole[whole.size() - 2], -1.0f));

  // A node flagged as a jump, or the last one before another map, is dropped
  // together with the node after it; the frame before them does the jumping.
  std::vector<Vec3> kept;
  bool jumped = false;
  for (size_t i = 0; i < count; ++i) {
    if (jumped) {
      jumped = false;
      continue;
    }
    if (i + 1 != count && ((node[i].flags & kFlagTeleport) || node[i].map != node[i + 1].map)) {
      if (frames.empty()) return false;
      frames.back().teleport = true;
      jumped = true;
      continue;
    }
    TransportPath::Frame f;
    f.map = node[i].map;
    f.pos = node[i].pos;
    f.delay_s = node[i].delay_s;
    f.stop = node[i].flags == kFlagStop;
    f.initial_orientation = facing(curve_slope(&whole[i], 0.0f));
    frames.push_back(f);
    kept.push_back(node[i].pos);
    if (std::find(out.maps.begin(), out.maps.end(), f.map) == out.maps.end()) out.maps.push_back(f.map);
  }
  // The first and last kept nodes only shape the curve; the loop does not visit them.
  if (kept.size() >= 2) {
    kept.erase(kept.begin());
    frames.erase(frames.begin());
    kept.pop_back();
    frames.pop_back();
  }
  if (frames.empty()) return false;
  std::sort(out.maps.begin(), out.maps.end());
  out.changes_map = out.maps.size() > 1;
  const size_t n = frames.size();

  // Going from the last frame back to the first is always a jump.
  frames.back().teleport = true;

  const float speed = static_cast<float>(tmpl.move_speed);
  const float accel = static_cast<float>(tmpl.accel_rate);
  const float accel_dist = 0.5f * speed * speed / accel;
  out.accel_time_ = speed / accel;
  out.accel_dist_ = accel_dist;

  int first_stop = -1, last_stop = -1;
  frames[0].dist_from_prev = 0;
  frames[0].index = 1;
  if (frames[0].stop) first_stop = last_stop = 0;

  // Each run of frames between jumps gets its own curve. A curve is stored as
  // a made-up point one yard before its first frame, the frames, and the last
  // frame again; `lengths` are the server's running lengths along it.
  std::vector<Vec3>& points = out.points_;
  size_t start = 0;
  for (size_t i = 1; i < n; ++i) {
    if (frames[i - 1].teleport || i + 1 == n) {
      const size_t extra = !frames[i - 1].teleport ? 1 : 0;
      const size_t controls = i - start + extra;
      const uint32_t base = static_cast<uint32_t>(points.size());
      points.push_back(sub(kept[start], Vec3{1.0f, 0.0f, 0.0f}));
      for (size_t c = 0; c < controls; ++c) points.push_back(kept[start + c]);
      points.push_back(kept[start + controls - 1]);
      std::vector<double> lengths(controls + 1, 0.0);
      double run = 0;
      for (size_t c = 1; c < controls; ++c) {
        run += curve_length(&points[base + c - 1]);
        lengths[c + 1] = run;
      }
      for (size_t j = start; j < i + extra; ++j) {
        frames[j].index = static_cast<uint32_t>(j - start + 1);
        frames[j].dist_from_prev = static_cast<float>(lengths[j + 1 - start] - lengths[j - start]);
        if (j > 0) frames[j - 1].next_dist_from_prev = frames[j].dist_from_prev;
        frames[j].spline = base;
      }
      if (frames[i - 1].teleport) {
        // The frame after a jump starts the next curve; it belongs to none yet.
        frames[i].index = 0;
        frames[i].dist_from_prev = 0.0f;
        frames[i - 1].next_dist_from_prev = 0.0f;
      }
      start = i;
    }
    if (frames[i].stop) {
      if (first_stop == -1) first_stop = static_cast<int>(i);
      last_stop = static_cast<int>(i);
    }
  }
  frames.back().next_dist_from_prev = frames.front().dist_from_prev;
  if (first_stop == -1 || last_stop == -1) first_stop = last_stop = 0;

  // Distance since the stop behind each frame and to the stop ahead of it. A
  // stop is zero since itself, so two stops in a row work.
  float dist = 0.0f;
  for (size_t i = 0; i < n; ++i) {
    size_t j = (i + static_cast<size_t>(last_stop)) % n;
    if (frames[j].stop || j == static_cast<size_t>(last_stop))
      dist = 0.0f;
    else
      dist += frames[j].dist_from_prev;
    frames[j].dist_since_stop = dist;
  }
  dist = 0.0f;
  for (size_t i = n; i-- > 0;) {
    size_t j = (i + static_cast<size_t>(first_stop)) % n;
    dist += frames[(j + 1) % n].dist_from_prev;
    frames[j].dist_until_stop = dist;
    if (frames[j].stop || j == static_cast<size_t>(first_stop)) dist = 0.0f;
  }

  // Time from each frame to the stop ahead: speed up at `accel`, cruise at
  // `speed`, slow at `accel`.
  for (TransportPath::Frame& f : frames) {
    const float total = f.dist_since_stop + f.dist_until_stop;
    if (total < 2 * accel_dist) {   // too short to reach full speed
      if (f.dist_since_stop < f.dist_until_stop) {
        float leg = 2.0f * std::sqrt((f.dist_until_stop + f.dist_since_stop) / accel);
        f.time_to = leg - std::sqrt(2 * f.dist_since_stop / accel);
      } else {
        f.time_to = std::sqrt(2 * f.dist_until_stop / accel);
      }
    } else if (f.dist_since_stop < accel_dist) {   // still speeding up
      float leg = (f.dist_until_stop + f.dist_since_stop) / speed + (speed / accel);
      f.time_to = leg - std::sqrt(2 * f.dist_since_stop / accel);
    } else if (f.dist_until_stop < accel_dist) {   // already slowing
      f.time_to = std::sqrt(2 * f.dist_until_stop / accel);
    } else {
      f.time_to = (f.dist_until_stop / speed) + (0.5f * speed / accel);
    }
  }
  float leg_time = 0.0f;
  for (size_t i = 0; i < n; ++i) {
    size_t j = (i + static_cast<size_t>(last_stop)) % n;
    if (frames[j].stop || j == static_cast<size_t>(last_stop)) leg_time = frames[j].time_to;
    frames[j].time_from = leg_time - frames[j].time_to;
  }

  // Path times. A stop is reached, waited at, then left; any other frame is
  // passed at one instant.
  frames[0].arrive_ms = 0;
  float clock = 0.0f;
  if (frames[0].stop) {
    clock = static_cast<float>(frames[0].delay_s);
    frames[0].depart_ms = to_ms(clock);
  }
  for (size_t i = 1; i < n; ++i) {
    clock += frames[i - 1].time_to;
    if (frames[i].stop) {
      frames[i].arrive_ms = to_ms(clock);
      frames[i - 1].next_arrive_ms = frames[i].arrive_ms;
      clock += static_cast<float>(frames[i].delay_s);
      frames[i].depart_ms = to_ms(clock);
    } else {
      clock -= frames[i].time_to;
      frames[i].arrive_ms = to_ms(clock);
      frames[i - 1].next_arrive_ms = frames[i].arrive_ms;
      frames[i].depart_ms = frames[i].arrive_ms;
    }
  }
  frames.back().next_arrive_ms = frames.back().depart_ms;
  out.period_ms = frames.back().depart_ms;

  for (size_t i = 0; i < n; ++i) {
    if (!frames[i].stop) continue;
    TransportStop stop;
    stop.pos = out.rest(i, &stop.map, &stop.orientation);
    stop.arrive_ms = frames[i].arrive_ms;
    stop.depart_ms = frames[i].depart_ms;
    out.stops.push_back(stop);
  }

  auto at = std::lower_bound(paths_.begin(), paths_.end(), tmpl.entry,
                             [](const TransportPath& p, uint32_t entry) { return p.tmpl.entry < entry; });
  if (at != paths_.end() && at->tmpl.entry == tmpl.entry)
    *at = std::move(out);
  else
    paths_.insert(at, std::move(out));
  return true;
}

const TransportPath* Transports::path(uint32_t entry) const {
  auto at = std::lower_bound(paths_.begin(), paths_.end(), entry,
                             [](const TransportPath& p, uint32_t e) { return p.tmpl.entry < e; });
  return at != paths_.end() && at->tmpl.entry == entry ? &*at : nullptr;
}

const TransportPath* Transports::named(const std::string& text) const {
  for (const TransportPath& p : paths_)
    if (p.tmpl.name.find(text) != std::string::npos) return &p;
  return nullptr;
}

Vec3 Transports::position_at(uint32_t entry, uint32_t path_ms, uint32_t* map, float* orientation) const {
  const TransportPath* p = path(entry);
  if (p) return p->at(path_ms, map, orientation);
  if (map) *map = kNoMap;
  if (orientation) *orientation = 0;
  return {};
}

// Whether the curve from this frame to the next one exists.
bool TransportPath::in_spline(const Frame& f) const {
  return f.index >= 1 && size_t{f.spline} + f.index + 2 < points_.size() && !f.teleport;
}

// Where the transport sits while frame `i` is current and it is not sailing.
Vec3 TransportPath::rest(size_t i, uint32_t* map, float* orientation) const {
  const size_t n = frames_.size();
  const Frame& f = frames_[i];
  if (f.teleport && n > 1) {
    // The jump happens as this frame becomes current: it waits at the far end.
    const Frame& next = frames_[(i + 1) % n];
    if (map) *map = next.map;
    if (orientation) *orientation = next.initial_orientation;
    return next.pos;
  }
  if (map) *map = f.map;
  const Frame& prev = frames_[(i + n - 1) % n];
  if (i == 0 || !in_spline(prev)) {
    // It arrived here by a jump and has not moved since.
    if (orientation) *orientation = f.initial_orientation;
    return f.pos;
  }
  // It sailed in: the end of the previous frame's piece of curve.
  const Vec3* p = &points_[prev.spline + prev.index - 1];
  if (orientation) *orientation = facing(curve_slope(p, 1.0f));
  return curve(p, 1.0f);
}

Vec3 TransportPath::at(uint32_t path_ms, uint32_t* map, float* orientation, bool* moving) const {
  if (moving) *moving = false;
  const size_t n = frames_.size();
  if (n == 0) {
    if (map) *map = kNoMap;
    if (orientation) *orientation = 0;
    return {};
  }
  if (n == 1 || period_ms == 0) return rest(0, map, orientation);
  const uint32_t timer = path_ms % period_ms;
  // The server walks the frames in order until one's wait or sailing time
  // holds the timer; this finds the same frame from the start of the loop.
  size_t current = n - 1;
  bool waiting = true;
  for (size_t i = 0; i < n; ++i) {
    const Frame& f = frames_[i];
    if (timer >= f.arrive_ms && timer < f.depart_ms) {
      current = i;
      break;
    }
    if (timer >= f.depart_ms && timer < f.next_arrive_ms) {
      current = i;
      waiting = false;
      break;
    }
  }
  const Frame& f = frames_[current];
  if (waiting || !in_spline(f) || !(f.next_dist_from_prev > 0)) return rest(current, map, orientation);

  // How far along the piece from this frame to the next, measured from
  // whichever stop is nearer in time.
  const float speed = static_cast<float>(tmpl.move_speed);
  const float accel = static_cast<float>(tmpl.accel_rate);
  const float now = static_cast<float>(timer) * 0.001f;
  const float departed = (1.0f / 1000) * static_cast<float>(f.depart_ms);
  const float since_stop = f.time_from + (now - departed);
  const float until_stop = f.time_to - (now - departed);
  float along_piece, dist;
  if (since_stop < until_stop) {
    if (since_stop < accel_time_)
      dist = 0.5f * accel * since_stop * since_stop;
    else
      dist = accel_dist_ + (since_stop - accel_time_) * speed;
    along_piece = dist - f.dist_since_stop;
  } else {
    if (until_stop < accel_time_)
      dist = 0.5f * accel * until_stop * until_stop;
    else
      dist = accel_dist_ + (until_stop - accel_time_) * speed;
    along_piece = f.dist_until_stop - dist;
  }
  float t = along_piece / f.next_dist_from_prev;
  // The server does not clamp; rounding can put it a hair outside the piece.
  t = t > 0.0f ? (t < 1.0f ? t : 1.0f) : 0.0f;
  const Vec3* p = &points_[f.spline + f.index - 1];
  if (map) *map = f.map;
  if (orientation) *orientation = facing(curve_slope(p, t));
  if (moving) *moving = true;
  return curve(p, t);
}

Vec3 to_world(const Vec3& transport_pos, float transport_orientation, const Vec3& offset, float* orientation) {
  if (orientation) *orientation = normalize_angle(transport_orientation + *orientation);
  const float c = std::cos(transport_orientation), s = std::sin(transport_orientation);
  return {transport_pos.x + offset.x * c - offset.y * s, transport_pos.y + offset.y * c + offset.x * s,
          transport_pos.z + offset.z};
}

Vec3 to_offset(const Vec3& transport_pos, float transport_orientation, const Vec3& world, float* orientation) {
  if (orientation) *orientation = normalize_angle(*orientation - transport_orientation);
  // The server's own inverse divides by cos + sin * tan, which is 1 / cos and
  // fails facing due east or west; turning back by the same angle is the same
  // answer without that hole.
  const float c = std::cos(transport_orientation), s = std::sin(transport_orientation);
  const float x = world.x - transport_pos.x, y = world.y - transport_pos.y;
  return {x * c + y * s, y * c - x * s, world.z - transport_pos.z};
}

}  // namespace wb
