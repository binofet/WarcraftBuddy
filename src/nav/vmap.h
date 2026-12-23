// "Is this spot outdoors?", answered the way the realm's server answers it.
//
// AzerothCore refuses a mount (and every other outdoors-only spell) with
// SPELL_FAILED_ONLY_OUTDOORS when the caster's position is not outdoors. It
// decides that in Map::GetFullTerrainStatusForPosition: a ray straight down
// through the building models (WMOs) of its vmaps finds the room stood in;
// that room's flags, with WMOAreaTable.dbc, say inside or outside; and where
// no building floor is under the point, or the terrain lies between, the
// area painted on the terrain grid decides (AreaTable.dbc). This is a port
// of that rule over the same files the server reads: vmaps/ (VMAP_4.8),
// maps/ and dbc/.
//
// Files are mapped read-only and shared through the page cache by every wb
// process; only what a query touches is ever read. A map's tree is opened
// on first use, a tile's list of buildings the first time a point in that
// tile is asked about, and a building the first time a point falls inside
// its bounds. Nothing is unloaded. Loop thread only, like the terrain grids
// it reads.
//
// Not modelled: buildings that are game objects (the server's dynamic tree:
// ships, zeppelins, a few doors and platforms), and vmap checks an operator
// has disabled for a map in the server's `disables` table.
#pragma once

#include <cstdint>
#include <string>

namespace wb {

struct OutdoorsInfo {       // How the answer was reached; for `wb ctl <name> outdoors`.
  bool known = false;       // False: files are missing or unreadable; `why` says which.
  bool outdoors = true;
  std::string why;
  bool wmo_under = false;   // A building floor was found under the point:
  std::string model;        //   its file,
  int32_t root = 0, adt = 0, group = 0;   // its ids as WMOAreaTable.dbc keys them,
  uint32_t mogp = 0;        //   the room's flags (0x8 outdoor, 0x2000 interior),
  float floor = 0;          //   and the height of its floor.
  bool wmo_decides = false; // That floor is the one stood on, so the room decides, not the terrain.
  bool wmo_row = false;     // WMOAreaTable.dbc has a row for the room:
  uint32_t wmo_flags = 0;   //   its flags (0x4 outside, 0x2 inside).
  bool terrain = false;     // The terrain grid has a height here:
  float terrain_z = 0;
  uint32_t area = 0;        // The area painted on the terrain, and its AreaTable.dbc flags.
  uint32_t area_flags = 0;
};

// True when the server would call (x, y, z) on `map` outdoors, in game
// coordinates. `data_dir` holds vmaps/ and maps/ (the directory the mmaps sit
// in); `dbc_dir` the client's DBC files. *known is false, and the answer true,
// when the files needed are not there.
bool outdoors(const std::string& data_dir, const std::string& dbc_dir, uint32_t map, float x, float y,
              float z, bool* known, OutdoorsInfo* info = nullptr);

// One line for a person: the answer and what decided it.
std::string outdoors_text(const OutdoorsInfo& info);

}  // namespace wb
