// Exact terrain heights from the server's own height grids (maps/*.map, the
// files the worldserver reads). The navigation mesh is only an approximation
// of the ground, up to about half a yard off on slopes; a game client drops a
// character that is reported in the air, which shows as a hitch in its run.
//
// Files are mapped read-only on first use and shared by every process. Only
// the loop thread may call this.
#pragma once

#include <cstdint>
#include <string>

namespace wb {

// The terrain height at (x, y) on `map`, or false where there is no grid
// file or no height data. This is the outdoor ground only: floors of
// buildings, bridges and caves lie above or below it.
bool terrain_height(const std::string& maps_dir, uint32_t map, float x, float y, float* z);

}  // namespace wb
