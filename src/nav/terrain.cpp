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
  uint32_t at = u32_at(b + 20);
  bool ok = memcmp(b, "MAPS", 4) == 0 && at != 0 && size_t{at} + 16 <= size && memcmp(b + at, "MHGT", 4) == 0;
  if (ok) {
    g.flags = u32_at(b + at + 4);
    g.low = f32_at(b + at + 8);
    g.high = f32_at(b + at + 12);
    g.flat = (g.flags & 1) != 0;
    size_t each = (g.flags & 2) ? 2 : (g.flags & 4) ? 1 : 4;
    size_t need = size_t{at} + 16 + (129 * 129 + 128 * 128) * each;
    if (!g.flat && need > size) ok = false;
    g.v9 = b + at + 16;
    g.v8 = g.v9 + 129 * 129 * each;
  }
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

}  // namespace

bool terrain_height(const std::string& maps_dir, uint32_t map, float wx, float wy, float* z) {
  if (maps_dir.empty()) return false;
  float fx = 32.0f - wx / kGridYards, fy = 32.0f - wy / kGridYards;
  if (!(fx >= 0 && fx < 64 && fy >= 0 && fy < 64)) return false;
  int gx = static_cast<int>(fx), gy = static_cast<int>(fy);
  static std::unordered_map<std::string, std::unordered_map<uint32_t, Grid>> grids;   // Never unmapped.
  auto& of_dir = grids[maps_dir];
  uint32_t key = map << 12 | static_cast<uint32_t>(gx) << 6 | static_cast<uint32_t>(gy);
  auto it = of_dir.find(key);
  if (it == of_dir.end())
    it = of_dir.emplace(key, open_grid(maps_dir + strf("/%03u%02d%02d.map", map, gx, gy))).first;
  const Grid& g = it->second;
  if (!g.base) return false;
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

}  // namespace wb
