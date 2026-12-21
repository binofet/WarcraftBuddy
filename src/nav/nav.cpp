#include "nav/nav.h"

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cmath>
#include <cstdio>
#include <cstring>
#include <chrono>
#include <map>
#include <thread>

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
constexpr int kMaxPathPolys = 2048;
constexpr int kMaxPathPoints = 1024;
constexpr int kMaxNodes = 32768;
constexpr int kMaxSpanTiles = 6;             // Longest route planned in one call, in tiles.
// Polygon flags written by the mesh generator.
constexpr unsigned short kNavGround = 0x01;
constexpr unsigned short kNavWater = 0x08;   // Liquid polygons in these mmaps (read off a ford: flag 8, area 8).
constexpr int kNavAreaWater = 8;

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
}

NavMap::~NavMap() {
  dtFreeNavMeshQuery(query_);
  dtFreeNavMeshQuery(ground_query_);
  dtFreeNavMesh(mesh_);  // Tiles were added without DT_TILE_FREE_DATA.
  delete filter_;
  for (auto& entry : tiles_)
    if (entry.second.base) munmap(entry.second.base, entry.second.size);
}

bool NavMap::load_tile(int gx, int gy) {
  if (gx < 0 || gx > 63 || gy < 0 || gy > 63) return false;
  auto key = static_cast<uint32_t>(gx << 8 | gy);
  if (auto it = tiles_.find(key); it != tiles_.end()) return it->second.present;
  Mapping& mapping = tiles_[key] = Mapping{nullptr, 0, false};  // Remember misses too.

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
  {
    std::unique_lock<std::shared_mutex> stitch(mesh_lock_);  // The only writer of the mesh.
    added = mesh_->addTile(data, static_cast<int>(header[3]), 0, 0, nullptr);
  }
  if (dtStatusFailed(added)) {
    WB_WARN("", "%s: Detour rejected the tile", path.c_str());
    munmap(base, size);
    return false;
  }
  mapping = Mapping{base, size, true};
  ++tiles_loaded_;
  return true;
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
}

bool NavMap::ground(Vec3* p, float reach) {
  if (!ok() || !ground_query_) return false;
  std::shared_lock<std::shared_mutex> reading(mesh_lock_, std::try_to_lock);
  if (!reading) return false;
  float center[3], nearest[3];
  to_detour(*p, center);
  const float extents[3] = {0.5f, reach, 0.5f};
  dtPolyRef poly = 0;
  if (dtStatusFailed(ground_query_->findNearestPoly(center, extents, filter_, &poly, nearest)) || !poly)
    return false;
  float height = 0;
  if (dtStatusSucceed(ground_query_->getPolyHeight(poly, center, &height))) {
    p->z = height;
    return true;
  }
  // Just off the polygon's edge: accept the nearest point's height.
  p->z = nearest[1];
  return true;
}

bool NavMap::find_path(const Vec3& from, const Vec3& to, Path* path, std::string* error, float lane) {
  path->points.clear();
  path->length = 0;
  path->partial = false;
  if (!ok()) {
    *error = error_;
    return false;
  }
  std::lock_guard<std::mutex> turn(plan_lock_);
  int x0 = std::min(grid(from.x), grid(to.x)), x1 = std::max(grid(from.x), grid(to.x));
  int y0 = std::min(grid(from.y), grid(to.y)), y1 = std::max(grid(from.y), grid(to.y));
  if (x1 - x0 > kMaxSpanTiles || y1 - y0 > kMaxSpanTiles) {
    *error = "destination is too far for one route";
    return false;
  }
  for (int x = x0 - 1; x <= x1 + 1; ++x)
    for (int y = y0 - 1; y <= y1 + 1; ++y) load_tile(x, y);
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
  dtStatus status = query_->findPath(start_poly, end_poly, start_on, end_on, filter_, corridor,
                                     &corridor_len, kMaxPathPolys);
  if (dtStatusFailed(status) || corridor_len == 0) {
    *error = "no route";
    return false;
  }
  path->partial = corridor[corridor_len - 1] != end_poly;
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
                      const Vec3& to, Done done, uint32_t wait_us, float lane) {
  std::unique_lock<std::mutex> hold(lock_);
  uint64_t ticket = next_ticket_++;
  bool idle = !busy_ && jobs_.empty();
  jobs_.push_back(Job{ticket, &loop, mmaps_dir, map_id, from, to, lane});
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
    else result->ok = nav->find_path(job.from, job.to, &result->path, &result->error, job.lane);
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
