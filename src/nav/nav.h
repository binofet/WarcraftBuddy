// Navigation over AzerothCore's Detour meshes (the server's own mmaps).
//
// Tile files are mapped copy-on-write straight from disk. Detour rewrites
// only the link tables when it stitches a tile in, so the geometry, which is
// nearly all of every file, stays in the page cache and is shared by every
// wb process on the machine. Tiles load on demand around the points asked
// about.
//
// One NavMap per game map per process, shared by every character hosted in
// it. Routes are planned on the Router's worker thread, because the first
// query in an area maps tiles and can take a tenth of a second; the loop
// thread only ever asks for ground heights, and never waits for the mesh.
#pragma once
#include <atomic>
#include <condition_variable>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <shared_mutex>
#include <string>
#include <unordered_map>
#include <vector>

#include "game/world.h"

class dtNavMesh;
class dtNavMeshQuery;
class dtQueryFilter;

namespace wb {

class NavMap {
 public:
  NavMap(std::string mmaps_dir, uint32_t map_id);
  ~NavMap();
  NavMap(const NavMap&) = delete;
  NavMap& operator=(const NavMap&) = delete;

  bool ok() const { return mesh_ != nullptr; }
  const std::string& error() const { return error_; }
  size_t tiles_loaded() const { return tiles_loaded_.load(); }
  // Takes every tile out at once, as idleness does one by one; they load again when asked for. For the self-test.
  void release_all() { std::lock_guard<std::mutex> turn(plan_lock_); release_idle(true); }

  struct Avoid { float x, y, radius; };   // A circle on the ground that routes should go round.
  struct Path {
    std::vector<Vec3> points;  // Game coordinates, start to end.
    float length = 0;
    bool partial = false;      // Ends at the closest reachable point.
    bool leg = false;          // Only the first leg of a journey too long for one search.
    bool second = false;       // Found on the second map (see find_path).
  };
  // Walkable route over ground. False with *error when either end is off
  // the mesh or the tiles are missing. Any thread; planners take turns.
  // Blocks while tiles load: on the loop thread use Router::plan instead.
  // `lane` (yards) moves the route's corners that far out from the walls they
  // turn around, where the mesh has the room, so characters given different
  // lanes do not all run the same line. 0 is the tight route.
  // `avoid`: ground inside these circles costs eight times as much, so a route
  // goes round them when a way round exists and through them when none does.
  //
  // Beside a map directory may lie a second one, `<mmaps_dir>/../mmaps-second`: the same world built with steeper
  // ground allowed. A mesh built at a player's 50 degrees drops small steep stones too and shuts some paths anyone
  // can walk (Trollbane's Tomb, 26 Dec 2026). So where this map has no whole way, the second is asked, and its way
  // is taken when the ground along it is nowhere steeper than a player can climb. `second` false: do not ask it.
  bool find_path(const Vec3& from, const Vec3& to, Path* path, std::string* error, float lane = 0,
                 const std::vector<Avoid>* avoid = nullptr, bool second = true);

  // Sets p->z to the mesh height at (x, y), searching `reach` yards up and
  // down from the given z. False when no ground is there, when the tile
  // has not been mapped yet (routes map the tiles they cross), or in the
  // moment a tile is being stitched in. Loop thread only; never blocks.
  bool ground(Vec3* p, float reach = 4.0f);
  // Moves p to the nearest point of the mesh within `radius` yards sideways and up or down. False
  // when there is none, or on the same terms as ground(): only tiles already mapped are searched.
  bool nearest(Vec3* p, float radius);
  // Maps the tile under a point. Blocks; for tools and tests.
  void load(const Vec3& p);

 private:
  bool find_here(const Vec3& from, const Vec3& to, Path* path, std::string* error, float lane,
                 const std::vector<Avoid>* avoid, bool wide);
  // Does the ground along a route found here rise or fall at more than a player's slope over three yards?
  bool too_steep(const Path& path);
  bool load_tile(int gx, int gy);
  void load_around(const Vec3& p, int radius);

  std::string dir_;
  uint32_t map_id_;
  std::string error_;
  dtNavMesh* mesh_ = nullptr;
  dtNavMeshQuery* query_ = nullptr;         // Planners', under plan_lock_.
  dtNavMeshQuery* far_query_ = nullptr;     // The same with more room, made when a search first runs out of it.
  dtNavMeshQuery* ground_query_ = nullptr;  // The loop thread's.
  std::mutex plan_lock_;                    // One planner at a time; guards tiles_.
  std::shared_mutex mesh_lock_;             // Exclusive while a tile is added.
  std::atomic<size_t> tiles_loaded_{0};
  dtQueryFilter* filter_ = nullptr;
  struct Mapping {
    void* base;
    size_t size;
    bool present;
    uint64_t ref = 0;       // Detour's handle, to take the tile out again.
    uint64_t touched = 0;   // Steady seconds when a walker or a plan last asked for it.
    bool released = false;  // Taken out once already: a second loading of it is counted.
  };
  // Tiles nobody has asked for in a while are taken out of the mesh and unmapped. Each tile is a private copy
  // Detour writes its links into (measured 27 Dec 2026 on a raider fifteen hours up: 429 tiles, 148 MB that
  // no other process shares), and a character that has crossed two continents needs only where it is now.
  // Under plan_lock_.
  void release_idle(bool all = false);
  uint64_t swept_ = 0;
  size_t released_ = 0, loaded_again_ = 0;
  std::unordered_map<uint32_t, Mapping> tiles_;  // Keyed by gx << 8 | gy.
  std::unique_ptr<NavMap> second_;
  std::mutex refused_lock_;
  std::unordered_map<uint64_t, uint64_t> refused_;   // From round here to there no wider look and no second map had a way: until when.
};

// Process-wide registry. Returns nullptr when `mmaps_dir` is empty. Any thread.
NavMap* nav_map(const std::string& mmaps_dir, uint32_t map_id);

class Loop;

// Plans routes on one worker thread per process and hands each result back
// on the asking loop's thread.
class Router {
 public:
  // ok, the route, the error when not ok, and how long planning took.
  using Done = std::function<void(bool ok, NavMap::Path& path, const std::string& error, uint64_t micros)>;
  static Router& get();

  // Returns a ticket, or 0 when `done` has already run: with the worker idle
  // the caller waits up to `wait_us` for the answer, which is long enough for
  // any route over tiles already mapped, so only slow plans come back later.
  // Call on `loop`'s thread; `done` runs there too.
  uint64_t plan(Loop& loop, const std::string& mmaps_dir, uint32_t map_id, const Vec3& from,
                const Vec3& to, Done done, uint32_t wait_us = 1000, float lane = 0,
                std::vector<NavMap::Avoid> avoid = {});
  // Forgets a ticket: its `done` will not run. Unknown tickets are ignored.
  void cancel(uint64_t ticket);
  uint64_t planned() const { return planned_.load(); }
  uint64_t answered_late() const { return late_.load(); }

 private:
  struct Job {
    uint64_t ticket;
    Loop* loop;
    std::string dir;
    uint32_t map;
    Vec3 from, to;
    float lane;
    std::vector<NavMap::Avoid> avoid;
  };
  struct Result {
    bool ok = false;
    NavMap::Path path;
    std::string error;
    uint64_t micros = 0;
  };
  Router();
  void work();
  void deliver(uint64_t ticket, Result& result);

  std::mutex lock_;
  std::condition_variable wake_, finished_;
  std::deque<Job> jobs_;
  std::unordered_map<uint64_t, Done> waiting_;            // Tickets whose callers still want an answer.
  std::unordered_map<uint64_t, Result> ready_;            // Finished while the caller was still inside plan().
  uint64_t next_ticket_ = 1, inline_ticket_ = 0;
  bool busy_ = false;
  std::atomic<uint64_t> planned_{0}, late_{0};
};

}  // namespace wb
