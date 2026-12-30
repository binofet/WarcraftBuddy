#include "nav/nav.h"
#include "nav/vmap.h"

#include <algorithm>

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <chrono>
#include <deque>
#include <map>
#include <thread>
#include <unordered_set>

#include "DetourCommon.h"
#include "DetourNavMesh.h"
#include "DetourNavMeshQuery.h"
#include "base/log.h"
#include "base/loop.h"

namespace wb {
namespace {

constexpr float kGridSize = 533.3333333f;
constexpr uint32_t kMmapMagic = 0x4d4d4150;  // "MMAP"
constexpr uint32_t kMmapVersion = 20;
constexpr size_t kTileHeaderSize = 56;       // MMAP20: 20-byte header + 36-byte recast config.
constexpr int kMaxPathPolys = 8192;

uint64_t steady_seconds() {
  return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::seconds>(
      std::chrono::steady_clock::now().time_since_epoch()).count());
}

// How long a tile may go unasked for before it is taken out. A walker asks for the tile it stands on at every
// step and a plan for every tile between its ends, so an idle tile is one nobody is on or going through.
// WB_NAV_TILE_IDLE_S changes it (0: never take any out); the log's "loaded again" count says when it is too short.
uint64_t tile_idle_seconds() {
  static const uint64_t value = [] {
    const char* e = getenv("WB_NAV_TILE_IDLE_S");
    return e && *e ? static_cast<uint64_t>(strtoull(e, nullptr, 10)) : uint64_t{600};
  }();
  return value;
}
constexpr int kMaxPathPoints = 1024;
constexpr int kMaxNodes = 65535;
constexpr int kFarNodes = 262143;            // For a second look after the first ran out of nodes.
constexpr int kWiderTiles = 4;               // Ground on every side for a second look, when the first finds no whole route.
constexpr int kMaxSpanTiles = 14;            // Longest route planned in one call, in tiles.
// Polygon flags written by the mesh generator.
constexpr unsigned short kNavGround = 0x01;
constexpr unsigned short kNavMagma = 0x02;   // Lava and slime polygons: never walked, used to tell a start is in one.
constexpr unsigned short kNavSlime = 0x04;   // Molten Core's lava carries this one (read off its tiles: flag 4, area 4).
constexpr unsigned short kNavWater = 0x08;   // Liquid polygons in these mmaps (read off a ford: flag 8, area 8).
constexpr int kNavAreaWater = 8;
constexpr float kPlayerSlope = 1.1918f;      // tan 50 degrees: what a player can climb.
constexpr uint64_t kRefusedMs = 300000;

// Detour is y-up: (x, y, z) there is (y, z, x) here.
void to_detour(const Vec3& p, float* out) {
  out[0] = p.y;
  out[1] = p.z;
  out[2] = p.x;
}
Vec3 from_detour(const float* p) { return {p[2], p[0], p[1]}; }

int grid(float coordinate) { return static_cast<int>(std::floor(32.0f - coordinate / kGridSize)); }

}  // namespace

NavMap::NavMap(std::string mmaps_dir, uint32_t map_id) : dir_(std::move(mmaps_dir)), map_id_(map_id) {
  char name[32];
  snprintf(name, sizeof name, "/%03u.mmap", map_id_);
  std::string path = dir_ + name;
  dtNavMeshParams params{};
  FILE* f = fopen(path.c_str(), "rb");
  if (!f || fread(&params, sizeof params, 1, f) != 1) {
    error_ = "cannot read " + path;
    if (f) fclose(f);
    return;
  }
  fclose(f);
  dtNavMesh* mesh = dtAllocNavMesh();
  dtNavMeshQuery* query = dtAllocNavMeshQuery();
  if (!mesh || !query || dtStatusFailed(mesh->init(&params)) ||
      dtStatusFailed(query->init(mesh, kMaxNodes))) {
    error_ = "cannot initialise the navigation mesh for map " + std::to_string(map_id_);
    dtFreeNavMesh(mesh);
    dtFreeNavMeshQuery(query);
    return;
  }
  mesh_ = mesh;
  query_ = query;
  ground_query_ = dtAllocNavMeshQuery();
  if (!ground_query_ || dtStatusFailed(ground_query_->init(mesh, 64))) {
    dtFreeNavMeshQuery(ground_query_);
    ground_query_ = nullptr;
  }
  filter_ = new dtQueryFilter();
  // Ground, and water at four times the price: a ford or a river is crossed
  // when there is no dry way, and dry routes stay as they were. Steep ground,
  // magma and slime stay out.
  filter_->setIncludeFlags(kNavGround | kNavWater);
  filter_->setExcludeFlags(static_cast<unsigned short>(~(kNavGround | kNavWater)));
  filter_->setAreaCost(kNavAreaWater, 4.0f);
  std::string beside = dir_ + "/../mmaps-second";
  if (access((beside + name).c_str(), R_OK) == 0) {
    second_ = std::make_unique<NavMap>(beside, map_id_);
    if (!second_->ok()) second_.reset();
  }
}

NavMap::~NavMap() {
  dtFreeNavMeshQuery(query_);
  dtFreeNavMeshQuery(far_query_);
  dtFreeNavMeshQuery(ground_query_);
  dtFreeNavMesh(mesh_);  // Tiles were added without DT_TILE_FREE_DATA.
  delete filter_;
  for (auto& entry : tiles_)
    if (entry.second.base) munmap(entry.second.base, entry.second.size);
}

bool NavMap::load_tile(int gx, int gy) {
  if (gx < 0 || gx > 63 || gy < 0 || gy > 63) return false;
  auto key = static_cast<uint32_t>(gx << 8 | gy);
  uint64_t now = steady_seconds();
  bool again = false;
  if (auto it = tiles_.find(key); it != tiles_.end()) {
    if (it->second.present) { it->second.touched = now; return true; }
    if (!it->second.released) return false;
    again = true;   // Taken out for idleness and wanted once more.
  }
  Mapping& mapping = tiles_[key] = Mapping{nullptr, 0, false};  // Remember misses too.
  mapping.released = again;

  char name[48];
  snprintf(name, sizeof name, "/%03u%02d%02d.mmtile", map_id_, gx, gy);
  std::string path = dir_ + name;
  int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return false;  // Ocean and unused corners have no tile.
  struct stat st {};
  void* base = MAP_FAILED;
  if (fstat(fd, &st) == 0 && static_cast<size_t>(st.st_size) > kTileHeaderSize)
    base = mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ | PROT_WRITE, MAP_PRIVATE, fd, 0);
  close(fd);
  if (base == MAP_FAILED) return false;
  auto size = static_cast<size_t>(st.st_size);
  uint32_t header[4];
  std::memcpy(header, base, sizeof header);
  if (header[0] != kMmapMagic || header[1] != static_cast<uint32_t>(DT_NAVMESH_VERSION) ||
      header[2] != kMmapVersion || header[3] != size - kTileHeaderSize) {
    WB_WARN("", "%s: not an MMAP%u/Detour%d tile", path.c_str(), kMmapVersion, DT_NAVMESH_VERSION);
    munmap(base, size);
    return false;
  }
  auto* data = static_cast<unsigned char*>(base) + kTileHeaderSize;
  dtStatus added;
  dtTileRef ref = 0;
  {
    std::unique_lock<std::shared_mutex> stitch(mesh_lock_);  // The only writer of the mesh.
    added = mesh_->addTile(data, static_cast<int>(header[3]), 0, 0, &ref);
  }
  if (dtStatusFailed(added)) {
    WB_WARN("", "%s: Detour rejected the tile", path.c_str());
    munmap(base, size);
    return false;
  }
  mapping = Mapping{base, size, true, static_cast<uint64_t>(ref), now, again};
  ++tiles_loaded_;
  if (again) ++loaded_again_;
  return true;
}

void NavMap::release_idle(bool all) {
  uint64_t idle = tile_idle_seconds(), now = steady_seconds();
  if (!all && (!idle || now - swept_ < idle / 4 + 1)) return;
  swept_ = now;
  size_t out = 0, kept = 0;
  for (auto& entry : tiles_) {
    Mapping& m = entry.second;
    if (!m.present) continue;
    if (!all && now - m.touched <= idle) { ++kept; continue; }
    {
      std::unique_lock<std::shared_mutex> stitch(mesh_lock_);
      mesh_->removeTile(static_cast<dtTileRef>(m.ref), nullptr, nullptr);
    }
    munmap(m.base, m.size);
    m = Mapping{nullptr, 0, false, 0, 0, true};
    --tiles_loaded_;
    ++out;
  }
  if (out) {
    released_ += out;
    WB_INFO("", "nav map %u: %zu tiles nobody asked for in %llu s taken out, %zu kept (%zu taken out so far, %zu of them loaded again)",
            map_id_, out, static_cast<unsigned long long>(idle), kept, released_, loaded_again_);
  }
}

void NavMap::load_around(const Vec3& p, int radius) {
  int gx = grid(p.x), gy = grid(p.y);
  for (int x = gx - radius; x <= gx + radius; ++x)
    for (int y = gy - radius; y <= gy + radius; ++y) load_tile(x, y);
}

void NavMap::load(const Vec3& p) {
  if (!ok()) return;
  std::lock_guard<std::mutex> turn(plan_lock_);
  load_tile(grid(p.x), grid(p.y));
  release_idle();
}

bool NavMap::ground(Vec3* p, float reach) {
  if (!ok() || !ground_query_) return false;
  std::shared_lock<std::shared_mutex> reading(mesh_lock_, std::try_to_lock);
  if (!reading) return false;
  float center[3], nearest[3];
  to_detour(*p, center);
  // Not simply the nearest polygon: Detour prefers one straight below us however far down, and under a
  // building's floor that is the terrain beneath it. Height counts double against a step sideways.
  const float extents[3] = {1.5f, reach, 1.5f};
  dtPolyRef around[16];
  int found = 0;
  ground_query_->queryPolygons(center, extents, filter_, around, &found, 16);
  dtPolyRef poly = 0;
  float best = 1e9f;
  for (int i = 0; i < found; ++i) {
    float at[3];
    if (dtStatusFailed(ground_query_->closestPointOnPoly(around[i], center, at, nullptr))) continue;
    float side = std::hypot(at[0] - center[0], at[2] - center[2]), up = std::fabs(at[1] - center[1]);
    if (up > reach) continue;
    float cost = side + 2.0f * up;
    if (cost < best) best = cost, poly = around[i], dtVcopy(nearest, at);
  }
  if (!poly) return second_ && second_->ground(p, reach);   // On a stone only the second map knows.
  float height = 0;
  if (dtStatusSucceed(ground_query_->getPolyHeight(poly, center, &height))) {
    p->z = height;
    return true;
  }
  // Just off the polygon's edge: accept the nearest point's height.
  p->z = nearest[1];
  return true;
}

bool NavMap::nearest(Vec3* p, float radius) {
  if (!ok() || !ground_query_) return false;
  std::shared_lock<std::shared_mutex> reading(mesh_lock_, std::try_to_lock);
  if (!reading) return false;
  float center[3];
  to_detour(*p, center);
  const float extents[3] = {radius, radius, radius};
  dtPolyRef around[128];
  int found = 0;
  ground_query_->queryPolygons(center, extents, filter_, around, &found, 128);
  float best = 1e9f, at_best[3] = {};
  for (int i = 0; i < found; ++i) {
    float at[3];
    if (dtStatusFailed(ground_query_->closestPointOnPoly(around[i], center, at, nullptr))) continue;
    float side = std::hypot(at[0] - center[0], at[2] - center[2]), up = std::fabs(at[1] - center[1]);
    if (side > radius || up > radius) continue;
    float cost = side + 2.0f * up;   // As in ground(): a floor above or below is a worse answer than a step aside.
    if (cost < best) best = cost, dtVcopy(at_best, at);
  }
  if (best > 1e8f) return false;
  *p = from_detour(at_best);
  return true;
}

namespace {
// The map's own filter, with ground inside the avoided circles made dearer.
class AvoidFilter : public dtQueryFilter {
 public:
  AvoidFilter(const dtQueryFilter& base, const std::vector<NavMap::Avoid>& avoid) : avoid_(avoid) {
    setIncludeFlags(base.getIncludeFlags());
    setExcludeFlags(base.getExcludeFlags());
    for (int i = 0; i < DT_MAX_AREAS; ++i) setAreaCost(i, base.getAreaCost(i));
  }
  float getCost(const float* pa, const float* pb, const dtPolyRef prev_ref, const dtMeshTile* prev_tile,
                const dtPoly* prev_poly, const dtPolyRef cur_ref, const dtMeshTile* cur_tile,
                const dtPoly* cur_poly, const dtPolyRef next_ref, const dtMeshTile* next_tile,
                const dtPoly* next_poly) const override {
    float cost = dtQueryFilter::getCost(pa, pb, prev_ref, prev_tile, prev_poly, cur_ref, cur_tile, cur_poly,
                                        next_ref, next_tile, next_poly);
    // Detour's x is the game's y, its z the game's x. Either end or the middle inside a circle counts.
    for (const NavMap::Avoid& a : avoid_) {
      // Most circles are nowhere near this step: told by the box round both, without the division.
      if (std::min(pa[2], pb[2]) > a.x + a.radius || std::max(pa[2], pb[2]) < a.x - a.radius ||
          std::min(pa[0], pb[0]) > a.y + a.radius || std::max(pa[0], pb[0]) < a.y - a.radius) continue;
      float r2 = a.radius * a.radius;
      float sx = pb[2] - pa[2], sy = pb[0] - pa[0], len2 = sx * sx + sy * sy;
      float t = len2 > 0 ? std::clamp(((a.x - pa[2]) * sx + (a.y - pa[0]) * sy) / len2, 0.0f, 1.0f) : 0;
      float gx = pa[2] + sx * t - a.x, gy = pa[0] + sy * t - a.y;
      if (gx * gx + gy * gy < r2) return cost * 8.0f;
    }
    return cost;
  }

 private:
  // Held by value: find_path hands in a temporary when the caller names nothing to avoid, and a
  // reference to it dangled for the whole search (a planner thread died in getCost, 23 Dec 19:33).
  std::vector<NavMap::Avoid> avoid_;
};
}  // namespace

namespace {
// Whether the piece of ground `a` belongs to is smaller than that of `b`: both are walked outward by turns, one polygon
// each, and the one that runs out first is the smaller. The same piece, or two of one size: not smaller.
bool smaller_piece(const dtNavMesh& mesh, const dtQueryFilter& filter, dtPolyRef a, dtPolyRef b) {
  struct Piece { std::unordered_set<dtPolyRef> seen; std::deque<dtPolyRef> open; } piece[2];
  piece[0].seen.insert(a), piece[0].open.push_back(a);
  piece[1].seen.insert(b), piece[1].open.push_back(b);
  for (;;) {
    if (piece[1].open.empty()) return false;
    if (piece[0].open.empty()) return true;
    for (int i = 0; i < 2; ++i) {
      dtPolyRef ref = piece[i].open.front();
      piece[i].open.pop_front();
      if (piece[1 - i].seen.count(ref)) return false;
      const dtMeshTile* tile = nullptr;
      const dtPoly* poly = nullptr;
      if (dtStatusFailed(mesh.getTileAndPolyByRef(ref, &tile, &poly))) continue;
      for (unsigned int k = poly->firstLink; k != DT_NULL_LINK; k = tile->links[k].next) {
        dtPolyRef next = tile->links[k].ref;
        const dtMeshTile* next_tile = nullptr;
        const dtPoly* next_poly = nullptr;
        if (!next || dtStatusFailed(mesh.getTileAndPolyByRef(next, &next_tile, &next_poly)) ||
            !filter.passFilter(next, next_tile, next_poly))
          continue;
        if (piece[i].seen.insert(next).second) piece[i].open.push_back(next);
      }
    }
  }
}
}  // namespace

bool NavMap::find_path(const Vec3& from, const Vec3& to, Path* path, std::string* error, float lane,
                       const std::vector<Avoid>* avoid, bool second) {
  // A goal nobody can walk to is asked for again and again, by a walker every few steps, and is the dearest route
  // there is: the wider look and the second map took a third of a thread for fifty characters (26 Dec 2026). So a
  // refusal holds for the neighbourhood it was asked from: 64 yards, or 8 when the goal is itself that near.
  const float cell = std::hypot(to.x - from.x, to.y - from.y) < 96.0f ? 8.0f : 64.0f;
  uint64_t key = 1469598103934665603ull;
  auto mix = [&key](float v, float size) {
    key = (key ^ static_cast<uint64_t>(static_cast<uint32_t>(static_cast<int32_t>(std::floor(v / size))))) * 1099511628211ull;
  };
  mix(from.x, cell), mix(from.y, cell), mix(from.z, cell), mix(to.x, 8.0f), mix(to.y, 8.0f), mix(to.z, 8.0f);
  uint64_t now = Loop::clock_ms();
  bool refused = false;
  {
    std::lock_guard<std::mutex> hold(refused_lock_);
    auto it = refused_.find(key);
    refused = it != refused_.end() && now < it->second;
  }
  bool found = find_here(from, to, path, error, lane, avoid, !refused);
  if ((found && !path->partial) || path->leg || refused || !second) return found;
  Path other;
  std::string why;
  if (second_ && second_->find_here(from, to, &other, &why, lane, avoid, true) && !other.partial && !second_->too_steep(other)) {
    other.second = true;
    *path = std::move(other);
    error->clear();
    return true;
  }
  std::lock_guard<std::mutex> hold(refused_lock_);
  if (refused_.size() > 4096) refused_.clear();
  refused_[key] = now + kRefusedMs;
  return found;
}

bool NavMap::too_steep(const Path& path) {
  std::lock_guard<std::mutex> turn(plan_lock_);
  std::shared_lock<std::shared_mutex> reading(mesh_lock_);
  constexpr float kStep = 0.75f, kOver = 3.0f;
  constexpr float kSlack = 0.4f;   // The mesh knows its ground to about this.
  struct Spot { float along, z; };
  std::deque<Spot> behind;         // The ground of the last three yards.
  float along = 0;
  for (size_t i = 1; i < path.points.size(); ++i) {
    const Vec3 &a = path.points[i - 1], &b = path.points[i];
    float flat = std::hypot(b.x - a.x, b.y - a.y);
    int steps = std::max(1, static_cast<int>(std::ceil(flat / kStep)));
    for (int k = i == 1 ? 0 : 1; k <= steps; ++k) {
      float t = static_cast<float>(k) / static_cast<float>(steps);
      Vec3 p{a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, behind.empty() ? a.z : behind.back().z};
      float at = along + flat * t;
      // The surface goes on from the last height we stood at, not from the straight line between two corners.
      float center[3], on[3], height;
      to_detour(p, center);
      const float reach[3] = {0.4f, 3.0f, 0.4f};
      dtPolyRef poly = 0;
      query_->findNearestPoly(center, reach, filter_, &poly, on);
      if (!poly) continue;
      if (dtStatusFailed(query_->getPolyHeight(poly, center, &height))) height = on[1];
      while (behind.size() > 1 && at - behind[1].along >= kOver) behind.pop_front();
      if (!behind.empty() && at - behind.front().along >= kOver &&
          std::fabs(height - behind.front().z) > (at - behind.front().along) * kPlayerSlope + kSlack)
        return true;
      behind.push_back({at, height});
    }
    along += flat;
  }
  return false;
}

bool NavMap::find_here(const Vec3& from, const Vec3& goal, Path* path, std::string* error, float lane,
                       const std::vector<Avoid>* avoid, bool wide) {
  Vec3 to = goal;
  bool leg = false;   // The goal is further than one search spans: this call plans the first leg toward it.
  path->points.clear();
  path->length = 0;
  path->partial = path->leg = path->second = false;
  if (!ok()) {
    *error = error_;
    return false;
  }
  std::lock_guard<std::mutex> turn(plan_lock_);
  int x0 = std::min(grid(from.x), grid(to.x)), x1 = std::max(grid(from.x), grid(to.x));
  int y0 = std::min(grid(from.y), grid(to.y)), y1 = std::max(grid(from.y), grid(to.y));
  if (x1 - x0 > kMaxSpanTiles || y1 - y0 > kMaxSpanTiles) {
    // A long journey (a trainer two zones off, 24 Dec 2026: 14 of 22 training trips ended "cannot get there"
    // in seconds). Plan to the ground nearest a point on the straight line, five tiles on; the walker asks
    // again from there. The answer is marked partial, as any route that ends short of its goal is.
    float reach = (kMaxSpanTiles - 1) * 533.33333f;
    float far = std::max(std::fabs(goal.x - from.x), std::fabs(goal.y - from.y));
    float f = reach / far;
    to = {from.x + (goal.x - from.x) * f, from.y + (goal.y - from.y) * f, from.z + (goal.z - from.z) * f};
    leg = path->leg = true;
    x0 = std::min(grid(from.x), grid(to.x)), x1 = std::max(grid(from.x), grid(to.x));
    y0 = std::min(grid(from.y), grid(to.y)), y1 = std::max(grid(from.y), grid(to.y));
  }
  for (int x = x0 - 1; x <= x1 + 1; ++x)
    for (int y = y0 - 1; y <= y1 + 1; ++y) load_tile(x, y);
  release_idle();
  std::shared_lock<std::shared_mutex> reading(mesh_lock_);

  float start[3], end[3], start_on[3], end_on[3];
  to_detour(from, start);
  to_detour(to, end);
  const float extents[3] = {3.0f, 6.0f, 3.0f};
  dtPolyRef start_poly = 0, end_poly = 0;
  query_->findNearestPoly(start, extents, filter_, &start_poly, start_on);
  query_->findNearestPoly(end, extents, filter_, &end_poly, end_on);
  // Thrown or dropped somewhere the mesh does not cover (a ledge, behind a
  // wall): the way back begins at the nearest walkable ground, looked for
  // much further out. A goal just off the mesh gets a smaller second look.
  if (!start_poly) {
    const float wide[3] = {25.0f, 15.0f, 25.0f};
    query_->findNearestPoly(start, wide, filter_, &start_poly, start_on);
  }
  if (!end_poly && leg) {   // A point on a line across the map: whatever ground is nearest it, at any height.
    const float column[3] = {80.0f, 1500.0f, 80.0f};
    query_->findNearestPoly(end, column, filter_, &end_poly, end_on);
  }
  if (!end_poly) {
    const float wider[3] = {8.0f, 10.0f, 8.0f};
    query_->findNearestPoly(end, wider, filter_, &end_poly, end_on);
  }
  if (!start_poly) {
    *error = "the start is not on walkable ground";
    return false;
  }
  if (!end_poly) {
    *error = "the destination is not on walkable ground";
    return false;
  }

  std::vector<dtPolyRef> corridor_store(kMaxPathPolys);
  dtPolyRef* corridor = corridor_store.data();
  int corridor_len = 0;
  AvoidFilter dear(*filter_, avoid ? *avoid : std::vector<Avoid>());
  const dtQueryFilter* costs = avoid && !avoid->empty() ? &dear : filter_;
  dtStatus status = query_->findPath(start_poly, end_poly, start_on, end_on, costs, corridor,
                                     &corridor_len, kMaxPathPolys);
  if (dtStatusFailed(status) || corridor_len == 0) {
    *error = "no route";
    return false;
  }
  if (wide && !leg && corridor[corridor_len - 1] != end_poly) {
    // The road can swing wider than the ground looked at: Menethil to Dun Algaz leaves the box round its two ends
    // by three tiles (25 Dec 2026). Look once more with more ground on every side, if there is any not yet loaded.
    reading.unlock();
    size_t before = tiles_loaded_;
    for (int x = x0 - kWiderTiles; x <= x1 + kWiderTiles; ++x)
      for (int y = y0 - kWiderTiles; y <= y1 + kWiderTiles; ++y) load_tile(x, y);
    bool more = tiles_loaded_ > before;
    reading.lock();
    // On ground with a player's slopes a road takes more search than there was room for: Loch Modan to Menethil
    // stopped 441 yards short, though the way is there (25 Dec 2026).
    if (!far_query_) {
      far_query_ = dtAllocNavMeshQuery();
      if (far_query_ && dtStatusFailed(far_query_->init(query_->getAttachedNavMesh(), kFarNodes))) {
        dtFreeNavMeshQuery(far_query_);
        far_query_ = nullptr;
      }
    }
    dtNavMeshQuery* second = far_query_ ? far_query_ : query_;
    if (more || (status & DT_OUT_OF_NODES)) {
      std::vector<dtPolyRef> wider(kMaxPathPolys);
      int n = 0;
      dtStatus again = second->findPath(start_poly, end_poly, start_on, end_on, costs, wider.data(), &n, kMaxPathPolys);
      if (!dtStatusFailed(again) && n > 0) {
        std::copy(wider.begin(), wider.begin() + n, corridor);
        corridor_len = n;
      }
    }
  }
  path->partial = leg || corridor[corridor_len - 1] != end_poly;
  // Knocked into lava or slime (Ragnaros, 23 Dec 2026): the lake bed is walkable ground in the mesh but joins no
  // shore, so a route from it ends at a dead end in the lake. With such a liquid at the start and no whole route,
  // begin instead at the nearest ground from which the goal can be reached, and wade straight to it.
  if (path->partial) {
    dtQueryFilter liquid;
    liquid.setIncludeFlags(kNavMagma | kNavSlime);
    liquid.setExcludeFlags(0);
    const float over[3] = {2.0f, 15.0f, 2.0f};
    dtPolyRef in_liquid = 0;
    float liquid_at[3];
    query_->findNearestPoly(start, over, &liquid, &in_liquid, liquid_at);
    // The same with a second floor under ours (Shadowfang Keep's courtyard, 23 Dec 2026: the terrain under the
    // keep's own floor is in the mesh and joins nothing; a body a yard off the floor's edge was started on it and
    // paced between two routes for ten minutes). There the right ground is within a few yards.
    {
      const float wide[3] = {45.0f, 20.0f, 45.0f}, narrow[3] = {4.0f, 6.0f, 4.0f};
      const float* around = in_liquid ? wide : narrow;
      const float apart = in_liquid ? 6.0f : 0.5f;
      constexpr float kStepYards = 1.5f;
      dtPolyRef near[512];
      int found = 0;
      query_->queryPolygons(start, around, filter_, near, &found, 512);
      struct Shore { float d; dtPolyRef poly; float at[3]; bool out = false; };
      std::vector<Shore> shores;
      // How far the ground we began on is from where we stand, by ground()'s measure. In Blackwing Lair a scrap of six
      // polygons lies 2.4 yards above the edge of a ramp and joins nothing: straight above counts as nearest.
      auto off = [&](const float* at) { return std::hypot(at[0] - start[0], at[2] - start[2]) + 2.0f * std::fabs(at[1] - start[1]); };
      const bool begun_above = start_on[1] > start[1] + kStepYards;
      // A wall between us and that ground, by the buildings' own models, a yard over both (Zul'Farrak, 30 Dec 2026: a
      // ruin's wall at Ukorz's door is thinner than a step and a scrap of ground lies behind it; with a foe at the wall
      // the tank was walked through it, out of the healer's sight, and both died). Not known: no wall.
      auto walled = [&](const float* at) {
        Vec3 a = from_detour(start), b = from_detour(at);
        const float from[3] = {a.x, a.y, a.z + 1.0f}, to[3] = {b.x, b.y, b.z + 1.0f};
        bool known = false;
        return !sight(dir_ + "/..", map_id_, from, to, &known) && known;
      };
      // One that is behind such a wall already stands on the scrap, and the true ground is past a step from there
      // (the same tank's body: 1.6 yards). From less ground than the other, through the wall is the way out, to four yards.
      constexpr float kOutYards = 4.0f;
      auto on_scrap = [&](dtPolyRef other_poly) { return smaller_piece(*query_->getAttachedNavMesh(), *filter_, start_poly, other_poly); };
      for (int i = 0; i < found; ++i) {
        Shore c{0, near[i], {0, 0, 0}, false};
        if (dtStatusFailed(query_->closestPointOnPoly(near[i], start, c.at, nullptr))) continue;
        c.d = dtVdist(start, c.at);
        // Dry, no further than a step: four yards reached through the wall of a building into a sealed gap beside it,
        // and seven yards down through a floor, whenever a goal lay in there (Ruins of Ahn'Qiraj, 24 Dec 2026: a rogue stood in it twice).
        // Up is another matter: under a ramp's true surface lies a strip of ground that joins nothing (a priest, 2.5 yards).
        // Begun on ground higher than a step, any that is nearer than that and level with us is the better guess.
        const bool level = begun_above && std::fabs(c.at[1] - start[1]) <= kStepYards && off(c.at) < off(start_on);
        const float aside = std::hypot(c.at[0] - start[0], c.at[2] - start[2]);
        const bool out = !in_liquid && aside > kStepYards && aside <= kOutYards && std::fabs(c.at[1] - start[1]) <= kStepYards;
        if (!in_liquid && !level && !out && (aside > kStepYards || c.at[1] < start[1] - kStepYards || c.at[1] > start[1] + 4.0f))
          continue;
        c.out = out && !level;
        shores.push_back(c);
      }
      std::sort(shores.begin(), shores.end(), [](const Shore& l, const Shore& r) { return l.d < r.d; });
      std::vector<const Shore*> tried;
      std::vector<dtPolyRef> other(kMaxPathPolys);
      for (const Shore& c : shores) {
        if (tried.size() >= (in_liquid ? 12u : 3u)) break;   // Few when dry: a far goal is often only partly reachable.
        bool close = false;   // Ground beside a start that already failed is the same dead end.
        for (const Shore* t : tried) close = close || dtVdist(t->at, c.at) < apart;
        if (close || c.poly == start_poly || dtVdist(c.at, start_on) < apart) continue;
        // Up onto less ground than we stand on is no way out but a way in: a goal at the ramp's edge fell on that scrap,
        // and the walker was lifted up to it and shut in (a raider, 27 Dec 2026 03:11:43).
        if (!in_liquid && c.at[1] > start[1] + kStepYards && smaller_piece(*query_->getAttachedNavMesh(), *filter_, c.poly, start_poly)) continue;
        if (!in_liquid) {
          // Past a step only as the way out; through a wall only as the way out.
          const bool wall = walled(c.at);
          if ((c.out || wall) && !(wall && on_scrap(c.poly))) continue;
        }
        tried.push_back(&c);
        int n = 0;
        dtStatus got = query_->findPath(c.poly, end_poly, c.at, end_on, costs, other.data(), &n, kMaxPathPolys);
        if (dtStatusFailed(got) || n == 0 || other[static_cast<size_t>(n - 1)] != end_poly) continue;
        start_poly = c.poly;
        dtVcopy(start_on, c.at);
        std::copy(other.begin(), other.begin() + n, corridor);
        corridor_len = n;
        path->partial = false;
        break;
      }
    }
  }
  float target[3];
  dtVcopy(target, end_on);
  if (path->partial)
    query_->closestPointOnPoly(corridor[corridor_len - 1], end_on, target, nullptr);

  std::vector<float> buffer(kMaxPathPoints * 3);
  float* points = buffer.data();
  int count = 0;
  std::vector<dtPolyRef> corner_poly(kMaxPathPoints);
  status = query_->findStraightPath(start_on, target, corridor, corridor_len, points, nullptr,
                                    corner_poly.data(), &count, kMaxPathPoints);
  if (dtStatusFailed(status) || count < 1) {
    *error = "no route";
    return false;
  }
  // A route cut short by a full buffer does not reach the goal either.
  if (dtStatusDetail(status, DT_BUFFER_TOO_SMALL) || dtStatusDetail(status, DT_PARTIAL_RESULT))
    path->partial = true;
  std::vector<dtPolyRef> point_poly(static_cast<size_t>(count), 0);
  point_poly[0] = start_poly;
  auto clear = [&](dtPolyRef poly, const float* a, const float* b, dtPolyRef* at_b) {
    float t = 0, normal[3];
    dtPolyRef seen[48];
    int n = 0;
    if (!poly || dtStatusFailed(query_->raycast(poly, a, b, filter_, &t, normal, seen, &n, 48)) || t < 1.0f || n == 0)
      return false;
    if (at_b) *at_b = seen[n - 1];
    return true;
  };
  // Slides `from` sideways by `by` yards (left of the direction dx,dz) along the mesh.
  auto sidestep = [&](dtPolyRef poly, const float* origin, float dx, float dz, float by, float* got, dtPolyRef* got_poly) {
    float len = std::sqrt(dx * dx + dz * dz);
    if (len < 0.01f || !poly) return false;
    float want[3] = {origin[0] - dz / len * by, origin[1], origin[2] + dx / len * by};
    dtPolyRef visited[16];
    int n = 0;
    if (dtStatusFailed(query_->moveAlongSurface(poly, origin, want, filter_, got, visited, &n, 16)) || n == 0) return false;
    float mx = got[0] - origin[0], mz = got[2] - origin[2];
    if (mx * mx + mz * mz < 0.25f * by * by) return false;   // A wall on this side.
    float h = got[1];
    if (dtStatusSucceed(query_->getPolyHeight(visited[n - 1], got, &h))) got[1] = h;
    *got_poly = visited[n - 1];
    return true;
  };
  if (lane != 0 && count > 2) {
    // Corners sit on the wall vertices the route turns around. Push each one
    // sideways along the mesh (it slides along walls, never through them),
    // towards whichever side has the room. A moved corner is kept only if the
    // legs into and out of it are still clear; otherwise that corner stays tight.
    float last[3];
    dtVcopy(last, points);
    dtPolyRef last_poly = start_poly;
    for (int i = 1; i + 1 < count; ++i) {
      float* here = points + i * 3;
      const float* next = points + (i + 1) * 3;
      bool kept = false;
      for (float side : {1.0f, -1.0f}) {
        float got[3];
        dtPolyRef got_poly = 0;
        if (!sidestep(corner_poly[i], here, next[0] - last[0], next[2] - last[2], lane * side, got, &got_poly)) continue;
        if (!clear(last_poly, last, got, nullptr) || !clear(got_poly, got, next, nullptr)) continue;
        dtVcopy(here, got);
        last_poly = got_poly;
        kept = true;
        break;
      }
      if (!kept) last_poly = corner_poly[i];
      point_poly[static_cast<size_t>(i)] = last_poly;
      dtVcopy(last, here);
    }
  }
  path->points.reserve(static_cast<size_t>(count) * 2);
  for (int i = 0; i < count; ++i) {
    Vec3 p = from_detour(points + i * 3);
    if (lane != 0 && i > 0) {
      // A long straight leg gets a waypoint in the middle, off to this
      // character's own side, so a group that sets out together fans out
      // instead of running in one file. Kept only where both halves are clear.
      const float* a = points + (i - 1) * 3;
      const float* b = points + i * 3;
      float dx = b[0] - a[0], dz = b[2] - a[2];
      dtPolyRef a_poly = point_poly[static_cast<size_t>(i - 1)], mid_poly = 0, got_poly = 0;
      float mid[3] = {(a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2}, got[3];
      if (dx * dx + dz * dz > 16.0f * 16.0f && clear(a_poly, a, mid, &mid_poly) &&
          sidestep(mid_poly, mid, dx, dz, lane, got, &got_poly) && clear(a_poly, a, got, nullptr) &&
          clear(got_poly, got, b, nullptr)) {
        Vec3 m = from_detour(got);
        path->length += distance(path->points.back(), m);
        path->points.push_back(m);
      }
    }
    if (!path->points.empty()) path->length += distance(path->points.back(), p);
    path->points.push_back(p);
  }
  if (avoid && !avoid->empty()) {
    // Cost steers the route between polygons; inside one big open polygon it
    // still runs straight through a circle. Bend each such leg round the
    // circle's nearer side, through points on the mesh with clear legs between.
    auto place = [&](const Vec3& want, float* on, dtPolyRef* poly) {
      float c[3];
      to_detour(want, c);
      const float reach[3] = {3.0f, 12.0f, 3.0f};
      *poly = 0;
      if (dtStatusFailed(query_->findNearestPoly(c, reach, filter_, poly, on)) || !*poly) return false;
      return std::hypot(on[0] - c[0], on[2] - c[2]) < 2.5f;
    };
    for (const Avoid& circle : *avoid) {
      auto inside = [&](const Vec3& p) { return std::hypot(p.x - circle.x, p.y - circle.y) < circle.radius; };
      for (size_t i = 1; i < path->points.size() && path->points.size() < 400; ++i) {
        Vec3 a = path->points[i - 1];
        if (inside(a)) continue;   // Starts inside: that is where we stand, nothing to bend.
        // The stretch from `a` that passes through the circle ends at the next point outside it.
        size_t j = i;
        while (j < path->points.size() && inside(path->points[j])) ++j;
        if (j == path->points.size()) break;   // The route ends inside: we were asked to go there.
        Vec3 b = path->points[j];
        float abx = b.x - a.x, aby = b.y - a.y, len2 = abx * abx + aby * aby;
        if (len2 < 1.0f) continue;
        float t = std::clamp(((circle.x - a.x) * abx + (circle.y - a.y) * aby) / len2, 0.0f, 1.0f);
        float qx = a.x + abx * t, qy = a.y + aby * t, off = std::hypot(qx - circle.x, qy - circle.y);
        if (j == i && off >= circle.radius) continue;   // A single leg that misses the circle.
        float len = std::sqrt(len2), ux = abx / len, uy = aby / len;
        float nx = off > 0.5f ? (qx - circle.x) / off : -uy, ny = off > 0.5f ? (qy - circle.y) / off : ux;
        for (float side : {1.0f, -1.0f}) {
          // Three points on that side: abreast of the circle before, beside and after it.
          float out = circle.radius * 1.15f, along = circle.radius * 0.9f;
          float on[3][3], af[3], bf[3];
          dtPolyRef poly[3] = {0, 0, 0}, a_poly = 0, b_poly = 0;
          bool ok = place(a, af, &a_poly) && place(b, bf, &b_poly);
          for (int k = 0; k < 3 && ok; ++k) {
            float step = static_cast<float>(k - 1) * along;
            ok = place({circle.x + nx * side * out + ux * step, circle.y + ny * side * out + uy * step,
                        a.z + (b.z - a.z) * t}, on[k], &poly[k]);
          }
          ok = ok && clear(a_poly, af, on[0], nullptr) && clear(poly[0], on[0], on[1], nullptr) &&
               clear(poly[1], on[1], on[2], nullptr) && clear(poly[2], on[2], bf, nullptr);
          if (!ok) continue;
          Vec3 round[3] = {from_detour(on[0]), from_detour(on[1]), from_detour(on[2])};
          path->points.erase(path->points.begin() + static_cast<long>(i), path->points.begin() + static_cast<long>(j));
          path->points.insert(path->points.begin() + static_cast<long>(i), round, round + 3);
          i += 3;
          break;
        }
      }
    }
    path->length = 0;
    for (size_t i = 1; i < path->points.size(); ++i) path->length += distance(path->points[i - 1], path->points[i]);
  }
  if (path->points.size() == 1) path->points.push_back(path->points[0]);
  return true;
}

NavMap* nav_map(const std::string& mmaps_dir, uint32_t map_id) {
  if (mmaps_dir.empty()) return nullptr;
  // Never destroyed: the worker thread may still be planning at exit.
  static std::mutex lock;
  static auto* maps = new std::map<std::pair<std::string, uint32_t>, std::unique_ptr<NavMap>>();
  std::lock_guard<std::mutex> hold(lock);
  auto& slot = (*maps)[{mmaps_dir, map_id}];
  if (!slot) slot = std::make_unique<NavMap>(mmaps_dir, map_id);
  return slot.get();
}

Router& Router::get() {
  static Router* router = new Router();  // Never destroyed, like the maps it plans on.
  return *router;
}

Router::Router() { std::thread([this] { work(); }).detach(); }

uint64_t Router::plan(Loop& loop, const std::string& mmaps_dir, uint32_t map_id, const Vec3& from,
                      const Vec3& to, Done done, uint32_t wait_us, float lane,
                      std::vector<NavMap::Avoid> avoid) {
  std::unique_lock<std::mutex> hold(lock_);
  uint64_t ticket = next_ticket_++;
  bool idle = !busy_ && jobs_.empty();
  jobs_.push_back(Job{ticket, &loop, mmaps_dir, map_id, from, to, lane, std::move(avoid)});
  ++planned_;
  wake_.notify_one();
  if (idle && wait_us) {
    // The worker starts on this at once. Until this returns, its answer is
    // kept here instead of being posted to the loop.
    inline_ticket_ = ticket;
    bool in_time = finished_.wait_for(hold, std::chrono::microseconds(wait_us),
                                      [&] { return ready_.count(ticket) != 0; });
    inline_ticket_ = 0;
    if (in_time) {
      Result result = std::move(ready_[ticket]);
      ready_.erase(ticket);
      hold.unlock();
      done(result.ok, result.path, result.error, result.micros);
      return 0;
    }
  }
  ++late_;
  waiting_[ticket] = std::move(done);
  return ticket;
}

void Router::cancel(uint64_t ticket) {
  if (!ticket) return;
  std::lock_guard<std::mutex> hold(lock_);
  waiting_.erase(ticket);
}

void Router::deliver(uint64_t ticket, Result& result) {
  Done done;
  {
    std::lock_guard<std::mutex> hold(lock_);
    auto it = waiting_.find(ticket);
    if (it == waiting_.end()) return;  // Cancelled meanwhile.
    done = std::move(it->second);
    waiting_.erase(it);
  }
  done(result.ok, result.path, result.error, result.micros);
}

void Router::work() {
  for (;;) {
    Job job;
    {
      std::unique_lock<std::mutex> hold(lock_);
      busy_ = false;
      wake_.wait(hold, [&] { return !jobs_.empty(); });
      job = std::move(jobs_.front());
      jobs_.pop_front();
      // Dropped by its asker before its turn came: nothing to plan.
      if (job.ticket != inline_ticket_ && !waiting_.count(job.ticket)) continue;
      busy_ = true;
    }
    auto result = std::make_shared<Result>();
    auto begin = std::chrono::steady_clock::now();
    NavMap* nav = nav_map(job.dir, job.map);
    if (!nav) result->error = "no navigation data";
    else result->ok = nav->find_path(job.from, job.to, &result->path, &result->error, job.lane, &job.avoid);
    result->micros = static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(
                                               std::chrono::steady_clock::now() - begin).count());
    std::unique_lock<std::mutex> hold(lock_);
    if (inline_ticket_ == job.ticket) {
      ready_[job.ticket] = std::move(*result);
      finished_.notify_all();
      continue;
    }
    if (!waiting_.count(job.ticket)) continue;
    hold.unlock();
    uint64_t ticket = job.ticket;
    job.loop->post([this, ticket, result] { deliver(ticket, *result); });
  }
}

}  // namespace wb
