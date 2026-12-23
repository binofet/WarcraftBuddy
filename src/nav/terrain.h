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

// What the server's own grid holds at (x, y): the height it would answer, kNoTerrain in a
// hole cut for a cave mouth or where the grid has no heights, and the area id painted there
// (0 when none). False where there is no grid file at all.
constexpr float kNoTerrain = -100000.0f;
bool terrain_cell(const std::string& maps_dir, uint32_t map, float x, float y, float* height, uint16_t* area);

// Open water at (x, y), by the server's own liquid grid and rule: `level` is the surface and
// `floor` the terrain under it. False where the grid has no liquid there or the ground stands
// above it. Lakes, rivers and the sea only: water inside buildings and caves is in other files.
bool terrain_liquid(const std::string& maps_dir, uint32_t map, float x, float y, float* level, float* floor);

}  // namespace wb
