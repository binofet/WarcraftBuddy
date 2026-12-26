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

// The liquid a building holds over a point (a canal, a sunken temple, a cave lake that is part of an
// instance's model): its surface and the building floor under the point, in game coordinates. The
// terrain grids know nothing of these; the server reads them from the same vmaps (WmoLiquid).
// False where the room found under the point is dry or no building is there. Loop thread only.
bool building_liquid(const std::string& data_dir, uint32_t map, float x, float y, float z, float* level, float* floor);

// What one could stand on at (x, y): the surface of a building, and with `doodads` of a small
// bridge, a stone or a root too, nearest to z, within `reach` yards up or down. False where there
// is none; the terrain is not in it (terrain_height). Under a microsecond. Loop thread only.
bool surface(const std::string& data_dir, uint32_t map, float x, float y, float z, float reach, bool doodads, float* height);

// The height a body stands at, where the walkable mesh says `mesh`: the mesh is only near the
// ground, so the nearest of the terrain and a building's floor, within `reach`; a doodad where
// neither is as near as kMeshStray; the mesh where nothing is. (Until 26 Dec 2026 the terrain counted
// up to one yard from the mesh and the mesh beyond that: where the two were a yard apart a runner
// went up and down by it from step to step, one step in a hundred for one who quested in hills.)
constexpr float kMeshStray = 1.5f;   // 99% of 116,000 recorded steps had their floor nearer to the mesh than this.
float standing_height(const std::string& data_dir, uint32_t map, float x, float y, float mesh, float reach);

// "Can I see it?", as the server asks before it lets a spell go.
//
// AzerothCore refuses a spell with SPELL_FAILED_LINE_OF_SIGHT (reason 47) when
// Map::isInLineOfSight says no. For a spell that is a ray through the building
// models (WMOs) of the same vmaps, stopping at the first triangle met; doodads
// (M2: trees, stumps, fences, tents) are passed over, which is the server's
// ModelIgnoreFlags::M2 and its shipped configuration (vmap.BlizzlikePvPLOS = 1,
// vmap.BlizzlikeLOSInOpenWorld = 1). The terrain itself never blocks: a hill
// between two units stops nothing on the server and nothing here.
//
// Not modelled: game objects (the server's dynamic tree: doors, portcullises,
// battleground gates, destructible walls), so a closed gate reads as clear; a
// realm that has set either option above to 0, where doodads block as well;
// vmap.enableLOS = 0 and `disables` rows; and a spell that asks for no check
// at all (SPELL_ATTR2_IGNORE_LINE_OF_SIGHT and the like).
constexpr float kSightMaxYards = 1000.0f;   // Further apart than this is not answered.

struct SightInfo {          // For `wb ctl <name> sight`.
  bool known = false;       // False: files are missing or unreadable; `why` says which.
  bool clear = true;
  std::string why;
  float from[3] = {0, 0, 0}, to[3] = {0, 0, 0};   // The line tested, in game coordinates.
  std::string model;        // Blocked: the nearest building in the way (its file),
  float at = 0;             //   and how many yards along the line its wall is.
};

// True when nothing stands between the two points, which are used as given: the
// server's heights are added by sight_line. *known is false, and the answer true,
// when the files needed are not there. `data_dir` is as for outdoors(). Loop thread only.
bool sight(const std::string& data_dir, uint32_t map, const float from[3], const float to[3], bool* known,
           SightInfo* info = nullptr);

// Unit::GetCollisionHeight: how tall the server takes a unit to be, from its
// native display id, the display of its mount (0 on foot) and its scale
// (OBJECT_FIELD_SCALE_X), over CreatureDisplayInfo.dbc and CreatureModelData.dbc.
// *known is false, and the answer the server's default (2.03128 x scale), when
// those files are not in `dbc_dir`.
float collision_height(const std::string& dbc_dir, uint32_t native_display, uint32_t mount_display, float scale,
                       bool* known);

struct SightBody {
  bool player = false;
  float x = 0, y = 0, z = 0;   // Its feet.
  float height = 0;            // collision_height; 0 for what is not a unit.
  float reach = 0;             // UNIT_FIELD_COMBATREACH; 0 for what is not a unit.
};

// The two ends of the line the server tests when a player (`us`) casts at
// `them` (WorldObject::IsWithinLOSInMap): from our feet raised by our height
// to, for a player, its feet raised by its height; for anything else, the point
// on a sphere of its combat reach about the middle of its top that is nearest
// our end.
void sight_line(const SightBody& us, const SightBody& them, float from[3], float to[3]);
// And when a player casts at a spot on the ground (WorldObject::IsWithinLOS):
// both ends are raised by the caster's height.
void sight_line(const SightBody& us, float x, float y, float z, float from[3], float to[3]);

// One line for a person: the line tested, the answer and what blocks.
std::string sight_text(const SightInfo& info);

}  // namespace wb
