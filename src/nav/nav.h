// Navigation over AzerothCore's Detour meshes (the server's own mmaps).
//
// Tile files are mapped copy-on-write straight from disk. Detour rewrites
// only the link tables when it stitches a tile in, so the geometry, which is
// nearly all of every file, stays in the page cache and is shared by every
// wb process on the machine. Tiles load on demand around the points asked
// about.
//
// One NavMap per game map per process, shared by every character hosted in
// it. Everything runs on the loop thread.
#pragma once
#include <memory>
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
  size_t tiles_loaded() const { return tiles_.size(); }

  struct Path {
    std::vector<Vec3> points;  // Game coordinates, start to end.
    float length = 0;
    bool partial = false;      // Ends at the closest reachable point.
  };
  // Walkable route over ground. False with *error when either end is off
  // the mesh or the tiles are missing.
  bool find_path(const Vec3& from, const Vec3& to, Path* path, std::string* error);

  // Sets p->z to the mesh height at (x, y), searching `reach` yards up and
  // down from the given z. False when no ground is there.
  bool ground(Vec3* p, float reach = 4.0f);

 private:
  bool load_tile(int gx, int gy);
  void load_around(const Vec3& p, int radius);

  std::string dir_;
  uint32_t map_id_;
  std::string error_;
  dtNavMesh* mesh_ = nullptr;
  dtNavMeshQuery* query_ = nullptr;
  dtQueryFilter* filter_ = nullptr;
  struct Mapping {
    void* base;
    size_t size;
    bool present;
  };
  std::unordered_map<uint32_t, Mapping> tiles_;  // Keyed by gx << 8 | gy.
};

// Process-wide registry. Returns nullptr when `mmaps_dir` is empty.
NavMap* nav_map(const std::string& mmaps_dir, uint32_t map_id);

}  // namespace wb
