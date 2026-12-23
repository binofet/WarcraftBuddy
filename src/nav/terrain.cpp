#include "nav/terrain.h"

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstring>
#include <unordered_map>

#include "base/log.h"

namespace wb {
namespace {

constexpr float kGridYards = 533.33333f;
constexpr int kCells = 128;

struct Grid {
  const uint8_t* base = nullptr;   // Null: no file, or nothing usable in it.
  size_t size = 0;
  bool flat = false;
  uint32_t flags = 0;
  float low = 0, high = 0;
  const uint8_t* v9 = nullptr;     // 129 x 129 corner heights,
  const uint8_t* v8 = nullptr;     // 128 x 128 cell-centre heights.
  bool heights = false;            // The file has a height section.
  bool areas = false;              // The file has an area section:
  uint16_t area = 0;               // one area for the whole grid,
  const uint8_t* area_map = nullptr;   // or 16 x 16 of them.
  const uint8_t* holes = nullptr;  // 16 x 16 masks of the squares with no ground.
  bool liquid = false;             // The file has a liquid section:
  uint8_t liquid_kind = 0;         // one kind for the whole grid (0: none),
  const uint8_t* liquid_kinds = nullptr;   // or 16 x 16 of them;
  float liquid_level = 0;          // one level,
  const uint8_t* liquid_map = nullptr;     // or width x height of them from (off_x, off_y).
  int liquid_off_x = 0, liquid_off_y = 0, liquid_w = 0, liquid_h = 0;
};

uint32_t u32_at(const uint8_t* p) {
  uint32_t v;
  memcpy(&v, p, 4);
  return v;
}
float f32_at(const uint8_t* p) {
  float v;
  memcpy(&v, p, 4);
  return v;
}

Grid open_grid(const std::string& path) {
  Grid g;
  int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return g;
  struct stat st {};
  void* base = fstat(fd, &st) == 0 && st.st_size >= 44
                   ? mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_SHARED, fd, 0)
                   : MAP_FAILED;
  close(fd);
  if (base == MAP_FAILED) return g;
  const auto* b = static_cast<const uint8_t*>(base);
  size_t size = static_cast<size_t>(st.st_size);
  // Header: magic, version, build, then offset/size pairs for area, height, liquid, holes.
  uint32_t area_at = u32_at(b + 12), at = u32_at(b + 20), holes_at = u32_at(b + 36), holes_size = u32_at(b + 40);
  bool ok = memcmp(b, "MAPS", 4) == 0;
  if (ok && at != 0 && size_t{at} + 16 <= size && memcmp(b + at, "MHGT", 4) == 0) {
    g.flags = u32_at(b + at + 4);
    g.low = f32_at(b + at + 8);
    g.high = f32_at(b + at + 12);
    g.flat = (g.flags & 1) != 0;
    size_t each = (g.flags & 2) ? 2 : (g.flags & 4) ? 1 : 4;
    size_t need = size_t{at} + 16 + (129 * 129 + 128 * 128) * each;
    g.heights = g.flat || need <= size;
    g.v9 = b + at + 16;
    g.v8 = g.v9 + 129 * 129 * each;
  }
  if (ok && area_at != 0 && size_t{area_at} + 8 <= size && memcmp(b + area_at, "AREA", 4) == 0) {
    uint16_t flags;
    memcpy(&flags, b + area_at + 4, 2);
    memcpy(&g.area, b + area_at + 6, 2);
    g.areas = true;
    if (!(flags & 1)) {
      if (size_t{area_at} + 8 + 512 <= size) g.area_map = b + area_at + 8;
      else g.areas = false;
    }
  }
  uint32_t liq_at = u32_at(b + 28);
  if (ok && liq_at != 0 && size_t{liq_at} + 16 <= size && memcmp(b + liq_at, "MLIQ", 4) == 0) {
    // fourcc, flags (1: no per-square kinds, 2: no height map), the grid's kind, entry,
    // offset x/y, width, height, level; then the kinds (entries, flags) and the heights.
    const uint8_t* h = b + liq_at;
    uint8_t flags = h[4];
    g.liquid_kind = h[5] ? h[5] : h[6];
    g.liquid_off_x = h[8], g.liquid_off_y = h[9], g.liquid_w = h[10], g.liquid_h = h[11];
    g.liquid_level = f32_at(h + 12);
    size_t at_now = size_t{liq_at} + 16;
    g.liquid = true;
    if (!(flags & 1)) {
      if (at_now + 768 <= size) g.liquid_kinds = b + at_now + 512;
      else g.liquid = false;
      at_now += 768;
    }
    if (g.liquid && !(flags & 2)) {
      if (at_now + size_t{4} * static_cast<size_t>(g.liquid_w) * static_cast<size_t>(g.liquid_h) <= size) g.liquid_map = b + at_now;
      else g.liquid = false;
    }
  }
  if (ok && holes_size >= 512 && size_t{holes_at} + 512 <= size) g.holes = b + holes_at;
  if (!ok) {
    munmap(base, size);
    return g;
  }
  g.base = b;
  g.size = size;
  return g;
}

float sample(const Grid& g, const uint8_t* table, int index) {
  if (g.flags & 2) {
    uint16_t v;
    memcpy(&v, table + index * 2, 2);
    return static_cast<float>(v) * (g.high - g.low) / 65535.0f + g.low;
  }
  if (g.flags & 4) return static_cast<float>(table[index]) * (g.high - g.low) / 255.0f + g.low;
  return f32_at(table + index * 4);
}

const Grid* grid_at(const std::string& maps_dir, uint32_t map, float wx, float wy, float* fx, float* fy) {
  if (maps_dir.empty()) return nullptr;
  *fx = 32.0f - wx / kGridYards, *fy = 32.0f - wy / kGridYards;
  if (!(*fx >= 0 && *fx < 64 && *fy >= 0 && *fy < 64)) return nullptr;
  int gx = static_cast<int>(*fx), gy = static_cast<int>(*fy);
  static std::unordered_map<std::string, std::unordered_map<uint32_t, Grid>> grids;   // Never unmapped.
  auto& of_dir = grids[maps_dir];
  uint32_t key = map << 12 | static_cast<uint32_t>(gx) << 6 | static_cast<uint32_t>(gy);
  auto it = of_dir.find(key);
  if (it == of_dir.end())
    it = of_dir.emplace(key, open_grid(maps_dir + strf("/%03u%02d%02d.map", map, gx, gy))).first;
  return it->second.base ? &it->second : nullptr;
}

// `holes`: answer false in a square the map cuts out of the ground (a cave mouth), as the server does.
bool height_in(const Grid& g, float fx, float fy, bool holes, float* z) {
  if (!g.heights) return false;
  int gx = static_cast<int>(fx), gy = static_cast<int>(fy);
  if (g.flat) {
    *z = g.low;
    return true;
  }
  // The same four-triangle interpolation the server uses for each cell.
  float x = kCells * (fx - static_cast<float>(gx)), y = kCells * (fy - static_cast<float>(gy));
  int xi = static_cast<int>(x), yi = static_cast<int>(y);
  if (xi > kCells - 1) xi = kCells - 1;
  if (yi > kCells - 1) yi = kCells - 1;
  x -= static_cast<float>(xi);
  y -= static_cast<float>(yi);
  if (holes && g.holes) {
    uint16_t mask;
    memcpy(&mask, g.holes + ((xi / 8) * 16 + yi / 8) * 2, 2);
    static const uint16_t across[4] = {0x1111, 0x2222, 0x4444, 0x8888}, down[4] = {0x000F, 0x00F0, 0x0F00, 0xF000};
    if (mask & across[yi % 8 / 2] & down[xi % 8 / 2]) return false;
  }
  auto corner = [&](int i, int j) { return sample(g, g.v9, i * 129 + j); };
  float h5 = 2 * sample(g, g.v8, xi * 128 + yi);
  float a, b, c;
  if (x + y < 1) {
    float h1 = corner(xi, yi);
    if (x > y) {
      float h2 = corner(xi + 1, yi);
      a = h2 - h1, b = h5 - h1 - h2, c = h1;
    } else {
      float h3 = corner(xi, yi + 1);
      a = h5 - h1 - h3, b = h3 - h1, c = h1;
    }
  } else {
    float h4 = corner(xi + 1, yi + 1);
    if (x > y) {
      float h2 = corner(xi + 1, yi);
      a = h2 + h4 - h5, b = h4 - h2, c = h5 - h4;
    } else {
      float h3 = corner(xi, yi + 1);
      a = h4 - h3, b = h3 + h4 - h5, c = h5 - h4;
    }
  }
  *z = a * x + b * y + c;
  return true;
}

}  // namespace

bool terrain_height(const std::string& maps_dir, uint32_t map, float wx, float wy, float* z) {
  float fx, fy;
  const Grid* g = grid_at(maps_dir, map, wx, wy, &fx, &fy);
  return g && height_in(*g, fx, fy, false, z);
}

bool terrain_liquid(const std::string& maps_dir, uint32_t map, float wx, float wy, float* level, float* floor) {
  float fx, fy;
  const Grid* g = grid_at(maps_dir, map, wx, wy, &fx, &fy);
  if (!g || !g->liquid) return false;
  int xi = static_cast<int>(kCells * fx) & 127, yi = static_cast<int>(kCells * fy) & 127;
  uint8_t kind = g->liquid_kinds ? g->liquid_kinds[(xi >> 3) * 16 + (yi >> 3)] : g->liquid_kind;
  if (!kind) return false;
  int lx = xi - g->liquid_off_y, ly = yi - g->liquid_off_x;
  if (lx < 0 || lx >= g->liquid_h || ly < 0 || ly >= g->liquid_w) return false;
  *level = g->liquid_map ? f32_at(g->liquid_map + (lx * g->liquid_w + ly) * 4) : g->liquid_level;
  if (!height_in(*g, fx, fy, false, floor)) *floor = *level - 100.0f;
  return *level > *floor;
}

bool terrain_cell(const std::string& maps_dir, uint32_t map, float wx, float wy, float* height, uint16_t* area) {
  float fx, fy;
  const Grid* g = grid_at(maps_dir, map, wx, wy, &fx, &fy);
  if (!g) return false;
  if (!height_in(*g, fx, fy, true, height)) *height = kNoTerrain;
  *area = 0;
  if (g->areas && !g->area_map) *area = g->area;
  if (g->areas && g->area_map) {
    int lx = static_cast<int>(16 * fx) & 15, ly = static_cast<int>(16 * fy) & 15;
    memcpy(area, g->area_map + (lx * 16 + ly) * 2, 2);
  }
  return true;
}

}  // namespace wb
