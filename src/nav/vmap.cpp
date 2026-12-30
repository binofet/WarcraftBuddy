#include "nav/vmap.h"

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <mutex>
#include <unordered_map>
#include <vector>

#include "base/log.h"
#include "nav/terrain.h"

// The traversal and the tests below follow AzerothCore's src/common/Collision
// (BoundingIntervalHierarchy.h, MapTree.cpp, ModelInstance.cpp, WorldModel.cpp)
// step for step, in single precision as the server computes them, so that a
// point near a wall or a doorway gets the server's answer and not a nearly
// equal one. Names in comments are the server's.

namespace wb {
namespace {

constexpr char kMagic[] = "VMAP_4.8";
constexpr float kGridYards = 533.33333f;
constexpr float kMid = 32.0f * kGridYards;
constexpr float kNoFloor = -100000.0f;          // VMAP_INVALID_HEIGHT; the same as terrain's kNoTerrain.
constexpr float kGroundTolerance = 0.05f;       // GROUND_HEIGHT_TOLERANCE.
constexpr uint32_t kModM2 = 1, kModHasBound = 4;
constexpr uint32_t kAreaInside = 0x02000000, kAreaOutside = 0x04000000;
constexpr float kInf = std::numeric_limits<float>::infinity();

struct V3 {
  float x = 0, y = 0, z = 0;
  float operator[](int i) const { return i == 0 ? x : i == 1 ? y : z; }
};
V3 operator+(V3 a, V3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
V3 operator-(V3 a, V3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
V3 operator*(V3 a, float s) { return {a.x * s, a.y * s, a.z * s}; }
float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
V3 cross(V3 a, V3 b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }

struct Box {
  V3 lo, hi;
  bool contains(V3 p) const {
    return p.x >= lo.x && p.y >= lo.y && p.z >= lo.z && p.x <= hi.x && p.y <= hi.y && p.z <= hi.z;
  }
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

// G3D's fuzzy comparisons, which the server's height rules are written in.
float eps(float a) {
  float aa = std::fabs(a) + 1.0f;
  return aa == kInf ? 0.00001f : 0.00001f * aa;
}
bool fuzzy_ne(float a, float b) { return !(a == b || std::fabs(a - b) <= eps(a)); }
bool fuzzy_ge(float a, float b) { return a > b - eps(a); }
bool fuzzy_lt(float a, float b) { return a < b - eps(a); }

// A file mapped for good. Lookups are scattered: do not read around them.
struct Mapped {
  const uint8_t* base = nullptr;
  size_t size = 0;
};
Mapped map_file(const std::string& path) {
  Mapped m;
  int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return m;
  struct stat st {};
  void* base = fstat(fd, &st) == 0 && st.st_size > 0
                   ? mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_SHARED, fd, 0)
                   : MAP_FAILED;
  close(fd);
  if (base == MAP_FAILED) return m;
  madvise(base, static_cast<size_t>(st.st_size), MADV_RANDOM);
  m.base = static_cast<const uint8_t*>(base);
  m.size = static_cast<size_t>(st.st_size);
  return m;
}
bool is_dir(const std::string& path) {
  struct stat st {};
  return stat(path.c_str(), &st) == 0 && S_ISDIR(st.st_mode);
}

// Walks a file; `ok` goes false, and stays false, on the first read past the end.
struct Cursor {
  const uint8_t* p;
  const uint8_t* end;
  bool ok = true;
  bool room(size_t n) {
    if (ok && static_cast<size_t>(end - p) < n) ok = false;
    return ok;
  }
  uint32_t u32() {
    if (!room(4)) return 0;
    p += 4;
    return u32_at(p - 4);
  }
  uint16_t u16() {
    if (!room(2)) return 0;
    uint16_t v;
    memcpy(&v, p, 2);
    p += 2;
    return v;
  }
  float f32() {
    if (!room(4)) return 0;
    p += 4;
    return f32_at(p - 4);
  }
  V3 v3() {
    V3 v;
    v.x = f32(), v.y = f32(), v.z = f32();
    return v;
  }
  const uint8_t* take(size_t n) {
    if (!room(n)) return nullptr;
    p += n;
    return p - n;
  }
  bool tag(const char* text) {
    size_t n = strlen(text);
    const uint8_t* at = take(n);
    if (at && memcmp(at, text, n) != 0) ok = false;
    return ok;
  }
  bool peek(const char* text) const { return ok && static_cast<size_t>(end - p) >= strlen(text) && memcmp(p, text, strlen(text)) == 0; }
};

// ---- BIH: the server's bounding interval hierarchy, read in place ----

struct Bih {
  Box bounds;
  const uint8_t* tree = nullptr;
  uint32_t nodes = 0;
  const uint8_t* objects = nullptr;
  uint32_t count = 0;
  // A read off the end answers an empty leaf, which every walk steps out of.
  uint32_t node(uint32_t i) const { return i < nodes ? u32_at(tree + size_t{i} * 4) : 3u << 30; }
  float split(uint32_t i) const { return i < nodes ? f32_at(tree + size_t{i} * 4) : 0.0f; }
};

bool read_bih(Cursor& c, Bih* out) {   // BIH::readFromFile.
  out->bounds.lo = c.v3();
  out->bounds.hi = c.v3();
  out->nodes = c.u32();
  out->tree = c.take(size_t{out->nodes} * 4);
  out->count = c.u32();
  out->objects = c.take(size_t{out->count} * 4);
  return c.ok;
}

constexpr int kStack = 64;        // MAX_STACK_SIZE.
constexpr int kMaxSteps = 1 << 20;   // No sound tree needs a fraction of this; a damaged one cannot spin.

struct Ray {
  V3 origin, dir;
};

// BIH::intersectRay. hit(ray, object, max_dist, stop_at_first) -> bool.
template <typename Hit>
void bih_ray(const Bih& t, const Ray& r, Hit&& hit, float& max_dist, bool stop_at_first) {
  float interval_min = -1.0f, interval_max = -1.0f;
  float org[3] = {r.origin.x, r.origin.y, r.origin.z}, dir[3] = {r.dir.x, r.dir.y, r.dir.z};
  for (int i = 0; i < 3; ++i)
    if (!std::isfinite(org[i]) || !std::isfinite(dir[i])) return;
  float inv[3];
  for (int i = 0; i < 3; ++i) {
    inv[i] = 1.0f / dir[i];
    if (fuzzy_ne(dir[i], 0.0f)) {
      float t1 = (t.bounds.lo[i] - org[i]) * inv[i];
      float t2 = (t.bounds.hi[i] - org[i]) * inv[i];
      if (t1 > t2) std::swap(t1, t2);
      if (t1 > interval_min) interval_min = t1;
      if (t2 < interval_max || interval_max < 0.0f) interval_max = t2;
      if (interval_max <= 0 || interval_min >= max_dist) return;
    }
  }
  if (interval_min > interval_max) return;
  interval_min = std::max(interval_min, 0.0f);
  interval_max = std::min(interval_max, max_dist);

  uint32_t front[3], back[3], front3[3], back3[3];
  for (int i = 0; i < 3; ++i) {
    front[i] = std::signbit(dir[i]) ? 1 : 0;
    back[i] = front[i] ^ 1;
    front3[i] = front[i] * 3;
    back3[i] = back[i] * 3;
    ++front[i];
    ++back[i];
  }
  struct { uint32_t node; float tnear, tfar; } stack[kStack];
  int depth = 0, steps = 0;
  uint32_t node = 0;
  while (true) {
    while (true) {
      if (++steps > kMaxSteps) return;
      uint32_t tn = t.node(node);
      uint32_t axis = tn >> 30;
      bool bvh2 = (tn & (1u << 29)) != 0;
      uint32_t offset = tn & ~(7u << 29);
      if (!bvh2) {
        if (axis < 3) {
          float tf = (t.split(node + front[axis]) - org[axis]) * inv[axis];
          float tb = (t.split(node + back[axis]) - org[axis]) * inv[axis];
          if (tf < interval_min && tb > interval_max) break;   // Passes between the two children.
          uint32_t far_child = offset + back3[axis];
          node = far_child;
          if (tf < interval_min) {
            interval_min = tb >= interval_min ? tb : interval_min;
            continue;
          }
          node = offset + front3[axis];
          if (tb > interval_max) {
            interval_max = tf <= interval_max ? tf : interval_max;
            continue;
          }
          if (depth >= kStack) return;
          stack[depth].node = far_child;
          stack[depth].tnear = tb >= interval_min ? tb : interval_min;
          stack[depth].tfar = interval_max;
          ++depth;
          interval_max = tf <= interval_max ? tf : interval_max;
          continue;
        }
        int n = static_cast<int>(t.node(node + 1));   // A leaf.
        while (n > 0) {
          if (offset >= t.count) break;
          bool did = hit(r, u32_at(t.objects + size_t{offset} * 4), max_dist, stop_at_first);
          if (stop_at_first && did) return;
          --n;
          ++offset;
        }
        break;
      }
      if (axis > 2) return;
      float tf = (t.split(node + front[axis]) - org[axis]) * inv[axis];
      float tb = (t.split(node + back[axis]) - org[axis]) * inv[axis];
      node = offset;
      interval_min = tf >= interval_min ? tf : interval_min;
      interval_max = tb <= interval_max ? tb : interval_max;
      if (interval_min > interval_max) break;
    }
    while (true) {
      if (depth == 0) return;
      --depth;
      interval_min = stack[depth].tnear;
      if (max_dist < interval_min) continue;
      node = stack[depth].node;
      interval_max = stack[depth].tfar;
      break;
    }
  }
}

// BIH::intersectPoint. visit(object).
template <typename Visit>
void bih_point(const Bih& t, V3 p, Visit&& visit) {
  if (!t.bounds.contains(p)) return;
  uint32_t stack[kStack];
  int depth = 0, steps = 0;
  uint32_t node = 0;
  while (true) {
    while (true) {
      if (++steps > kMaxSteps) return;
      uint32_t tn = t.node(node);
      uint32_t axis = tn >> 30;
      bool bvh2 = (tn & (1u << 29)) != 0;
      uint32_t offset = tn & ~(7u << 29);
      if (!bvh2) {
        if (axis < 3) {
          float tl = t.split(node + 1), tr = t.split(node + 2);
          if (tl < p[static_cast<int>(axis)] && tr > p[static_cast<int>(axis)]) break;
          uint32_t right = offset + 3;
          node = right;
          if (tl < p[static_cast<int>(axis)]) continue;
          node = offset;
          if (tr > p[static_cast<int>(axis)]) continue;
          if (depth >= kStack) return;
          stack[depth++] = right;
          continue;
        }
        int n = static_cast<int>(t.node(node + 1));
        while (n > 0) {
          if (offset >= t.count) break;
          visit(u32_at(t.objects + size_t{offset} * 4));
          --n;
          ++offset;
        }
        break;
      }
      if (axis > 2) return;
      float tl = t.split(node + 1), tr = t.split(node + 2);
      node = offset;
      if (tl > p[static_cast<int>(axis)] || tr < p[static_cast<int>(axis)]) break;
    }
    if (depth == 0) return;
    node = stack[--depth];
  }
}

// ---- A building: WorldModel and its rooms (GroupModel) ----

struct Group {
  Box bound;                 // iBound.
  uint32_t mogp = 0, id = 0; // The room's flags and its group id.
  const uint8_t* vertices = nullptr;
  uint32_t vertex_count = 0;
  const uint8_t* triangles = nullptr;
  uint32_t triangle_count = 0;
  Bih mesh;
  const uint8_t* liquid = nullptr;   // The room's LIQU chunk (WmoLiquid), empty for a dry room.
  uint32_t liquid_size = 0;

  // WmoLiquid::GetLiquidHeight: the surface over a point of the room, in the building's own space.
  bool liquid_height(V3 p, float* height) const {
    if (liquid_size < 24) return false;
    uint32_t tiles_x = u32_at(liquid), tiles_y = u32_at(liquid + 4);
    if (!tiles_x || !tiles_y || tiles_x > 4096 || tiles_y > 4096) return false;
    size_t heights = size_t{tiles_x + 1} * (tiles_y + 1), flags = size_t{tiles_x} * tiles_y;
    if (liquid_size < 24 + heights * 4 + flags) return false;
    float corner_x = f32_at(liquid + 8), corner_y = f32_at(liquid + 12);
    const float tile = 533.33333f / 128.0f;
    float fx = (p.x - corner_x) / tile, fy = (p.y - corner_y) / tile;
    if (!(fx >= 0) || !(fy >= 0)) return false;
    uint32_t tx = static_cast<uint32_t>(fx), ty = static_cast<uint32_t>(fy);
    if (tx >= tiles_x || ty >= tiles_y) return false;
    const uint8_t* h = liquid + 24;
    if ((h[heights * 4 + tx + size_t{ty} * tiles_x] & 0x0F) == 0x0F) return false;   // No liquid on this tile.
    float dx = fx - static_cast<float>(tx), dy = fy - static_cast<float>(ty);
    size_t row = tiles_x + 1;
    auto at = [&](size_t i) { return f32_at(h + i * 4); };
    float base = at(tx + ty * row);
    if (dx > dy) {
      float sx = at(tx + 1 + ty * row) - base, sy = at(tx + 1 + (ty + 1) * row) - at(tx + 1 + ty * row);
      *height = base + dx * sx + dy * sy;
    } else {
      float sx = at(tx + 1 + (ty + 1) * row) - at(tx + (ty + 1) * row), sy = at(tx + (ty + 1) * row) - base;
      *height = base + dx * sx + dy * sy;
    }
    return true;
  }

  V3 vertex(uint32_t i) const {
    const uint8_t* p = vertices + size_t{i} * 12;
    return {f32_at(p), f32_at(p + 4), f32_at(p + 8)};
  }

  bool triangle(uint32_t entry, const Ray& ray, float& distance) const {   // IntersectTriangle.
    if (entry >= triangle_count) return false;
    const uint8_t* t = triangles + size_t{entry} * 12;
    uint32_t i0 = u32_at(t), i1 = u32_at(t + 4), i2 = u32_at(t + 8);
    if (i0 >= vertex_count || i1 >= vertex_count || i2 >= vertex_count) return false;
    V3 p0 = vertex(i0);
    V3 e1 = vertex(i1) - p0, e2 = vertex(i2) - p0;
    V3 p = cross(ray.dir, e2);
    float a = dot(e1, p);
    if (std::fabs(a) < 1e-5f) return false;
    float f = 1.0f / a;
    V3 s = ray.origin - p0;
    float u = f * dot(s, p);
    if (u < 0.0f || u > 1.0f) return false;
    V3 q = cross(s, e1);
    float v = f * dot(ray.dir, q);
    if (v < 0.0f || u + v > 1.0f) return false;
    float at = f * dot(e2, q);
    if (at > 0.0f && at < distance) {
      distance = at;
      return true;
    }
    return false;
  }

  bool ray(const Ray& r, float& distance, bool stop_at_first) const {   // GroupModel::IntersectRay.
    if (triangle_count == 0) return false;
    bool any = false;
    bih_ray(mesh, r, [&](const Ray& ray, uint32_t entry, float& dist, bool) {
      if (triangle(entry, ray, dist)) any = true;
      return any;
    }, distance, stop_at_first);
    return any;
  }

  enum Inside { kInside = 0, kMaybeInside = 1, kAbove = 2, kOutOfBounds = -1 };
  Inside inside(const Ray& r, float& z_dist) const {   // GroupModel::IsInsideObject.
    V3 o = r.origin;
    bool in_or_above = o.x >= bound.lo.x && o.y >= bound.lo.y && o.z >= bound.lo.z && o.x <= bound.hi.x && o.y <= bound.hi.y;
    if (triangle_count == 0 || !in_or_above) return kOutOfBounds;
    if (mesh.bounds.hi.z >= o.z) {
      float dist = kInf;
      if (ray(r, dist, false)) {
        z_dist = dist - 0.1f;
        return kInside;
      }
      if (mesh.bounds.contains(o)) return kMaybeInside;
    } else {
      // A room with no floor of its own: look for one in the part below it.
      float dist = kInf;
      float delta = o.z - mesh.bounds.hi.z;
      Ray bumped{o + r.dir * delta, r.dir};
      if (ray(bumped, dist, false)) {
        z_dist = dist - 0.1f + delta;
        return kAbove;
      }
    }
    return kOutOfBounds;
  }
};

struct Model {
  bool ok = false;
  uint32_t root = 0;
  std::vector<Group> groups;
  Bih tree;

  // WorldModel::GetLocationInfo: the room `p` is in, and how far below it the floor is.
  const Group* locate(V3 p, V3 down, float* dist) const {
    if (groups.empty()) return nullptr;
    const Group* found[3] = {nullptr, nullptr, nullptr};
    Ray r{p - down * 0.1f, down};
    V3 extent = tree.bounds.hi - tree.bounds.lo;
    float z_dist = std::sqrt(dot(extent, extent));
    bih_ray(tree, r, [&](const Ray& ray, uint32_t entry, float& distance, bool) {
      if (entry >= groups.size()) return false;
      float group_z;
      Group::Inside result = groups[entry].inside(ray, group_z);
      if (result == Group::kOutOfBounds) return false;
      if (result != Group::kMaybeInside) {
        if (group_z < distance) {
          distance = group_z;
          found[result] = &groups[entry];
          return true;
        }
      } else {
        found[result] = &groups[entry];
      }
      return false;
    }, z_dist, false);
    *dist = z_dist;
    if (found[Group::kInside]) return found[Group::kInside];
    if (found[Group::kMaybeInside] && found[Group::kAbove]) return found[Group::kMaybeInside];
    return nullptr;
  }

  // WorldModel::IntersectRay. Doodads (M2) are never in the store, which is the server's
  // ModelIgnoreFlags::M2: it is what every spell's line of sight check asks for.
  bool ray(const Ray& r, float& distance, bool stop_at_first) const {
    if (groups.empty()) return false;
    if (groups.size() == 1) return groups[0].ray(r, distance, stop_at_first);
    bool any = false;
    bih_ray(tree, r, [&](const Ray& in, uint32_t entry, float& dist, bool stop) {
      if (entry < groups.size() && groups[entry].ray(in, dist, stop)) any = true;
      return any;
    }, distance, stop_at_first);
    return any;
  }
};

// G3D's Ray::intersectionTime(AABox) != inf, which is Woo's test as G3D wrote it
// (CollisionDetection::collisionLocationForMovingPointFixedAABox): does the ray, however
// long, meet the box. An origin inside the box meets it.
bool ray_meets(const Ray& r, const Box& box) {
  auto bits = [](float f) { return u32_at(reinterpret_cast<const uint8_t*>(&f)); };
  float org[3] = {r.origin.x, r.origin.y, r.origin.z}, dir[3] = {r.dir.x, r.dir.y, r.dir.z};
  float max_t[3] = {-1.0f, -1.0f, -1.0f};
  bool inside = true;
  for (int i = 0; i < 3; ++i) {
    if (org[i] < box.lo[i]) {
      inside = false;
      if (bits(dir[i])) max_t[i] = (box.lo[i] - org[i]) / dir[i];
    } else if (org[i] > box.hi[i]) {
      inside = false;
      if (bits(dir[i])) max_t[i] = (box.hi[i] - org[i]) / dir[i];
    }
  }
  if (inside) return true;
  int plane = 0;
  if (max_t[1] > max_t[plane]) plane = 1;
  if (max_t[2] > max_t[plane]) plane = 2;
  if (bits(max_t[plane]) & 0x80000000u) return false;
  for (int i = 0; i < 3; ++i) {
    if (i == plane) continue;
    float at = org[i] + max_t[plane] * dir[i];
    if (at < box.lo[i] || at > box.hi[i]) return false;
  }
  return true;
}

// WorldModel::readFile, keeping pointers into the mapping instead of copies. The liquid of
// each room is stepped over: it plays no part in inside or outside.
Model open_model(const std::string& path) {
  Model m;
  Mapped file = map_file(path);
  if (!file.base) return m;
  Cursor c{file.base, file.base + file.size};
  c.tag(kMagic);
  c.tag("WMOD");
  c.u32();
  m.root = c.u32();
  if (c.peek("GMOD")) {
    c.tag("GMOD");
    uint32_t count = c.u32();
    if (c.ok && count <= file.size / 32) m.groups.resize(count);
    else c.ok = false;
    for (uint32_t i = 0; i < count && c.ok; ++i) {   // GroupModel::readFromFile.
      Group& g = m.groups[i];
      g.bound.lo = c.v3();
      g.bound.hi = c.v3();
      g.mogp = c.u32();
      g.id = c.u32();
      c.tag("VERT");
      c.u32();
      uint32_t vertices = c.u32();
      if (!vertices) continue;   // A room with no collision geometry ends here.
      g.vertices = c.take(size_t{vertices} * 12);
      g.vertex_count = vertices;
      c.tag("TRIM");
      c.u32();
      uint32_t triangles = c.u32();
      g.triangles = c.take(size_t{triangles} * 12);
      g.triangle_count = triangles;
      c.tag("MBIH");
      read_bih(c, &g.mesh);
      c.tag("LIQU");
      uint32_t liquid = c.u32();
      g.liquid = c.take(liquid);
      g.liquid_size = c.ok ? liquid : 0;
    }
    c.tag("GBIH");
    read_bih(c, &m.tree);
  }
  m.ok = c.ok;
  if (!m.ok) {
    m.groups.clear();
    munmap(const_cast<uint8_t*>(file.base), file.size);
  }
  return m;
}

// ---- A placed building: ModelSpawn / ModelInstance ----

struct Instance {
  uint32_t flags = 0;
  uint16_t adt = 0;
  uint32_t id = 0;
  V3 pos;
  float scale = 1, inv_scale = 1;
  Box bound;
  std::string name;
  float rot[3][3];             // Model to world; its transpose is the server's iInvRot.
  const Model* model = nullptr;   // Opened the first time a point falls inside `bound`.
  bool tried = false;

  V3 to_model(V3 v) const {
    return {rot[0][0] * v.x + rot[1][0] * v.y + rot[2][0] * v.z, rot[0][1] * v.x + rot[1][1] * v.y + rot[2][1] * v.z,
            rot[0][2] * v.x + rot[1][2] * v.y + rot[2][2] * v.z};
  }
  V3 to_world(V3 v) const {
    return {rot[0][0] * v.x + rot[0][1] * v.y + rot[0][2] * v.z, rot[1][0] * v.x + rot[1][1] * v.y + rot[1][2] * v.z,
            rot[2][0] * v.x + rot[2][1] * v.y + rot[2][2] * v.z};
  }
};

bool read_spawn(Cursor& c, Instance* out) {   // ModelSpawn::readFromFile.
  out->flags = c.u32();
  out->adt = c.u16();
  out->id = c.u32();
  out->pos = c.v3();
  V3 rot = c.v3();
  out->scale = c.f32();
  if (out->flags & kModHasBound) {
    out->bound.lo = c.v3();
    out->bound.hi = c.v3();
  }
  uint32_t length = c.u32();
  if (length > 500) c.ok = false;
  const uint8_t* name = c.take(length);
  if (!c.ok) return false;
  out->name.assign(reinterpret_cast<const char*>(name), length);
  out->inv_scale = 1.0f / out->scale;
  // G3D's Matrix3::fromEulerAnglesZYX(pi * rot.y / 180, pi * rot.x / 180, pi * rot.z / 180).
  const double pi = 3.14159265358979323846;
  float za = static_cast<float>(pi * rot.y / 180.0f), ya = static_cast<float>(pi * rot.x / 180.0f),
        xa = static_cast<float>(pi * rot.z / 180.0f);
  float cz = std::cos(za), sz = std::sin(za), cy = std::cos(ya), sy = std::sin(ya), cx = std::cos(xa), sx = std::sin(xa);
  float zm[3][3] = {{cz, -sz, 0}, {sz, cz, 0}, {0, 0, 1}};
  float ym[3][3] = {{cy, 0, sy}, {0, 1, 0}, {-sy, 0, cy}};
  float xm[3][3] = {{1, 0, 0}, {0, cx, -sx}, {0, sx, cx}};
  float yx[3][3];
  for (int i = 0; i < 3; ++i)
    for (int j = 0; j < 3; ++j) yx[i][j] = ym[i][0] * xm[0][j] + ym[i][1] * xm[1][j] + ym[i][2] * xm[2][j];
  for (int i = 0; i < 3; ++i)
    for (int j = 0; j < 3; ++j) out->rot[i][j] = zm[i][0] * yx[0][j] + zm[i][1] * yx[1][j] + zm[i][2] * yx[2][j];
  return true;
}

// ---- One game map: StaticMapTree ----

struct MapTree {
  bool present = false;   // The realm has a tree for this map,
  bool ok = false;        // and it reads.
  bool tiled = false;
  Bih tree;
  // The buildings met so far, by their place in the tree. Doodads (M2 models: trees, stones, small
  // bridges) are kept apart: they never say where one is and stop no spell, but one can stand on them.
  std::unordered_map<uint32_t, Instance> buildings, doodads;
  std::unordered_map<uint32_t, bool> tiles;   // Tile -> its file read without error.
};

struct Store {
  bool vmaps = false, maps = false;
  std::string vmaps_dir, maps_dir;
  std::unordered_map<uint32_t, MapTree> trees;
  std::unordered_map<std::string, Model> models;   // By file name; several maps place the same building.
};

void open_tree(const Store& store, uint32_t map, MapTree* out) {   // StaticMapTree::InitMap.
  Mapped file = map_file(store.vmaps_dir + strf("/%03u.vmtree", map));
  if (!file.base) return;
  out->present = true;
  Cursor c{file.base, file.base + file.size};
  c.tag(kMagic);
  const uint8_t* tiled = c.take(1);
  c.tag("NODE");
  read_bih(c, &out->tree);
  c.tag("GOBJ");
  if (!c.ok) {
    munmap(const_cast<uint8_t*>(file.base), file.size);
    return;
  }
  out->tiled = *tiled != 0;
  out->ok = true;
  // A map with no terrain tiles is one building, placed once, first in the tree.
  Instance spawn;
  if (!out->tiled && c.p < c.end && read_spawn(c, &spawn) && !(spawn.flags & kModM2)) out->buildings.emplace(0, std::move(spawn));
}

// StaticMapTree::LoadMapTile. A tile with no file has nothing standing on it.
bool load_tile(const Store& store, uint32_t map, int tx, int ty, MapTree* tree) {
  Mapped file = map_file(store.vmaps_dir + strf("/%03u_%02d_%02d.vmtile", map, ty, tx));
  if (!file.base) return true;
  Cursor c{file.base, file.base + file.size};
  c.tag(kMagic);
  uint32_t count = c.u32();
  for (uint32_t i = 0; i < count && c.ok; ++i) {
    Instance spawn;
    if (!read_spawn(c, &spawn)) break;
    uint32_t slot = c.u32();
    if (!c.ok) break;
    auto& kept = spawn.flags & kModM2 ? tree->doodads : tree->buildings;
    kept.emplace(slot, std::move(spawn));   // The first to claim a slot keeps it.
  }
  bool ok = c.ok;
  munmap(const_cast<uint8_t*>(file.base), file.size);
  return ok;
}

// ---- The client tables that turn a room into inside or outside ----

struct Tables {
  bool ok = false;
  struct Room { uint32_t id, flags, area; };
  std::unordered_map<uint64_t, Room> rooms;        // WMOAreaTable.dbc by root, adt set and group.
  std::unordered_map<uint32_t, uint32_t> areas;    // AreaTable.dbc: id -> flags.
};

// The server keys rooms by (int16 root, int8 adt, int32 group): GetWMOAreaTableEntryByTripple.
uint64_t room_key(int32_t root, int32_t adt, int32_t group) {
  return uint64_t{static_cast<uint16_t>(static_cast<int16_t>(root))} << 40 |
         uint64_t{static_cast<uint8_t>(static_cast<int8_t>(adt))} << 32 | static_cast<uint32_t>(group);
}

struct Dbc {
  Mapped file;
  uint32_t records = 0, fields = 0;
  const uint8_t* record(uint32_t i) const { return file.base + 20 + size_t{i} * fields * 4; }
};
bool open_dbc(const std::string& path, uint32_t min_fields, Dbc* out) {
  out->file = map_file(path);
  const Mapped& f = out->file;
  if (!f.base) return false;
  bool ok = f.size >= 20 && memcmp(f.base, "WDBC", 4) == 0;
  if (ok) {
    out->records = u32_at(f.base + 4);
    out->fields = u32_at(f.base + 8);
    ok = out->fields >= min_fields && u32_at(f.base + 12) == out->fields * 4 &&
         20 + uint64_t{out->records} * out->fields * 4 <= f.size;
  }
  return ok;
}

Tables load_tables(const std::string& dbc_dir) {
  Tables t;
  Dbc rooms, areas;
  if (!dbc_dir.empty() && open_dbc(dbc_dir + "/WMOAreaTable.dbc", 11, &rooms) && open_dbc(dbc_dir + "/AreaTable.dbc", 5, &areas)) {
    t.rooms.reserve(rooms.records);
    for (uint32_t i = 0; i < rooms.records; ++i) {
      const uint8_t* r = rooms.record(i);
      Tables::Room room{u32_at(r), u32_at(r + 36), u32_at(r + 40)};
      uint64_t key = room_key(static_cast<int32_t>(u32_at(r + 4)), static_cast<int32_t>(u32_at(r + 8)), static_cast<int32_t>(u32_at(r + 12)));
      // Where two rows share a key the server keeps the one with the higher id.
      auto [it, fresh] = t.rooms.emplace(key, room);
      if (!fresh && it->second.id < room.id) it->second = room;
    }
    t.areas.reserve(areas.records);
    for (uint32_t i = 0; i < areas.records; ++i) t.areas[u32_at(areas.record(i))] = u32_at(areas.record(i) + 16);
    t.ok = true;
  }
  if (rooms.file.base) munmap(const_cast<uint8_t*>(rooms.file.base), rooms.file.size);
  if (areas.file.base) munmap(const_cast<uint8_t*>(areas.file.base), areas.file.size);
  return t;
}

// Everything kept between calls (the stores, the tables, the bodies) is behind this one lock: the route planner's
// thread asks sight() too (a route begun behind a wall, 30 Dec 2026). The same thread may come in again (outdoors() asks surface()).
std::recursive_mutex& kept_lock() {
  static std::recursive_mutex lock;
  return lock;
}

// The realm's data under one directory, opened once and kept: outdoors() and sight() share it.
Store& store_at(const std::string& data_dir) {
  static std::unordered_map<std::string, Store> stores;
  auto found = stores.find(data_dir);
  if (found == stores.end()) {
    found = stores.emplace(data_dir, Store{}).first;
    Store& fresh = found->second;
    fresh.vmaps_dir = data_dir + "/vmaps";
    fresh.maps_dir = data_dir + "/maps";
    fresh.vmaps = is_dir(fresh.vmaps_dir);
    fresh.maps = is_dir(fresh.maps_dir);
  }
  return found->second;
}

MapTree& tree_of(Store& store, uint32_t map) {
  auto tree_at = store.trees.find(map);
  if (tree_at == store.trees.end()) {
    tree_at = store.trees.emplace(map, MapTree{}).first;
    open_tree(store, map, &tree_at->second);
  }
  return tree_at->second;
}

// The tile a spot is on, as its file is numbered; false off the edge of the world.
bool tile_of(float x, float y, int* tx, int* ty) {
  float fx = 32.0f - x / kGridYards, fy = 32.0f - y / kGridYards;
  if (!(fx >= 0 && fx < 64 && fy >= 0 && fy < 64)) return false;
  *tx = static_cast<int>(fx), *ty = static_cast<int>(fy);
  return true;
}

// The buildings of one tile, read the first time it is asked for. False: its file is damaged.
bool tile_ready(const Store& store, uint32_t map, int tx, int ty, MapTree* tree) {
  uint32_t key = static_cast<uint32_t>(tx) << 8 | static_cast<uint32_t>(ty);
  auto tile = tree->tiles.find(key);
  if (tile == tree->tiles.end()) tile = tree->tiles.emplace(key, load_tile(store, map, tx, ty, tree)).first;
  return tile->second;
}

// A placed building's model, opened the first time it is needed. Null: its file is missing or damaged.
const Model* model_of(Store& store, Instance& inst) {
  if (!inst.tried) {
    inst.tried = true;
    auto model = store.models.find(inst.name);
    if (model == store.models.end())
      model = store.models.emplace(inst.name, open_model(store.vmaps_dir + "/" + inst.name + ".vmo")).first;
    if (model->second.ok) inst.model = &model->second;
  }
  return inst.model;
}

// CreatureDisplayInfo.dbc and CreatureModelData.dbc: what Unit::GetCollisionHeight reads.
struct Bodies {
  bool ok = false;
  struct Display { uint32_t model; float scale; };
  struct Shape { float scale, height, mount_height; };
  std::unordered_map<uint32_t, Display> displays;
  std::unordered_map<uint32_t, Shape> shapes;
};

Bodies load_bodies(const std::string& dbc_dir) {
  Bodies b;
  Dbc displays, shapes;
  if (!dbc_dir.empty() && open_dbc(dbc_dir + "/CreatureDisplayInfo.dbc", 5, &displays) &&
      open_dbc(dbc_dir + "/CreatureModelData.dbc", 17, &shapes)) {
    b.displays.reserve(displays.records);
    for (uint32_t i = 0; i < displays.records; ++i) {
      const uint8_t* r = displays.record(i);
      b.displays[u32_at(r)] = {u32_at(r + 4), f32_at(r + 16)};
    }
    b.shapes.reserve(shapes.records);
    for (uint32_t i = 0; i < shapes.records; ++i) {
      const uint8_t* r = shapes.record(i);
      b.shapes[u32_at(r)] = {f32_at(r + 16), f32_at(r + 60), f32_at(r + 64)};
    }
    b.ok = true;
  }
  if (displays.file.base) munmap(const_cast<uint8_t*>(displays.file.base), displays.file.size);
  if (shapes.file.base) munmap(const_cast<uint8_t*>(shapes.file.base), shapes.file.size);
  return b;
}

}  // namespace

bool building_liquid(const std::string& data_dir, uint32_t map, float x, float y, float z, float* level, float* floor) {
  std::lock_guard<std::recursive_mutex> hold(kept_lock());
  if (data_dir.empty() || !std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z)) return false;
  Store& store = store_at(data_dir);
  if (!store.vmaps) return false;
  MapTree& tree = tree_of(store, map);
  if (!tree.ok) return false;
  if (tree.tiled) {
    int tx, ty;
    if (tile_of(x, y, &tx, &ty) && !tile_ready(store, map, tx, ty, &tree)) return false;
  }
  // StaticMapTree::GetLocationInfo, then ModelInstance::GetLiquidLevel on the room found. The point is
  // raised first: a swimmer's feet can be under the room's floor line only by a rounding.
  V3 pos{kMid - x, kMid - y, z};
  float ground = -kInf;
  bool wet = false;
  bih_point(tree.tree, pos, [&](uint32_t entry) {
    auto it = tree.buildings.find(entry);
    if (it == tree.buildings.end()) return;
    Instance& inst = it->second;
    if (!inst.bound.contains(pos) || !model_of(store, inst)) return;
    V3 p_model = inst.to_model(pos - inst.pos) * inst.inv_scale;
    V3 down_model = inst.to_model(V3{0.0f, 0.0f, -1.0f});
    float z_dist;
    const Group* group = inst.model->locate(p_model, down_model, &z_dist);
    if (!group) return;
    float world_z = (inst.to_world(p_model + down_model * z_dist) * inst.scale + inst.pos).z;
    if (ground >= world_z) return;
    ground = world_z;
    float height;
    wet = group->liquid_height(p_model, &height);
    if (wet) *level = (inst.to_world(V3{p_model.x, p_model.y, height}) * inst.scale + inst.pos).z;
  });
  if (wet) *floor = ground;
  return wet;
}

bool surface(const std::string& data_dir, uint32_t map, float x, float y, float z, float reach, bool doodads, float* height) {
  std::lock_guard<std::recursive_mutex> hold(kept_lock());
  if (data_dir.empty() || !std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z) || !(reach > 0)) return false;
  Store& store = store_at(data_dir);
  if (!store.vmaps) return false;
  MapTree& tree = tree_of(store, map);
  if (!tree.ok) return false;
  if (tree.tiled) {
    int tx, ty;
    if (tile_of(x, y, &tx, &ty) && !tile_ready(store, map, tx, ty, &tree)) return false;
  }
  float best = reach;
  bool found = false;
  // From above downwards, surface by surface: the first one under `z` is the last that can be nearest.
  for (float top = z + reach; top > z - best;) {
    Ray ray{V3{kMid - x, kMid - y, top}, V3{0.0f, 0.0f, -1.0f}};
    float distance = top - (z - reach);
    bool hit = false;
    bih_ray(tree.tree, ray, [&](const Ray& r, uint32_t entry, float& dist, bool stop) {
      auto it = tree.buildings.find(entry);
      if (it == tree.buildings.end()) {
        if (!doodads) return false;
        it = tree.doodads.find(entry);
        if (it == tree.doodads.end()) return false;
      }
      Instance& inst = it->second;
      if (!ray_meets(r, inst.bound)) return false;
      const Model* model = model_of(store, inst);
      if (!model) return false;
      Ray in_model{inst.to_model(r.origin - inst.pos) * inst.inv_scale, inst.to_model(r.dir)};
      float d = dist * inst.inv_scale;
      if (!model->ray(in_model, d, stop)) return false;
      dist = d * inst.scale;
      hit = true;
      return true;
    }, distance, false);
    if (!hit) break;
    float at = top - distance;
    if (std::fabs(at - z) < best) best = std::fabs(at - z), *height = at, found = true;
    if (at <= z) break;
    top = at - 0.01f;   // On below that surface.
  }
  return found;
}

float standing_height(const std::string& data_dir, uint32_t map, float x, float y, float mesh, float reach) {
  float best = mesh, off = reach, at;
  auto consider = [&] {
    if (std::fabs(at - mesh) < off) off = std::fabs(at - mesh), best = at;
  };
  if (terrain_height(data_dir + "/maps", map, x, y, &at)) consider();
  if (surface(data_dir, map, x, y, mesh, reach, false, &at)) consider();
  if (off >= kMeshStray && surface(data_dir, map, x, y, mesh, reach, true, &at)) consider();
  return best;
}

bool outdoors(const std::string& data_dir, const std::string& dbc_dir, uint32_t map, float x, float y, float z,
              bool* known, OutdoorsInfo* info) {
  std::lock_guard<std::recursive_mutex> hold(kept_lock());
  OutdoorsInfo local;
  OutdoorsInfo& out = info ? *info : local;
  out = OutdoorsInfo{};
  if (known) *known = false;
  auto unknown = [&](std::string why) {
    out.why = std::move(why);
    return true;
  };
  if (data_dir.empty()) return unknown("no navigation data directory");
  if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z)) return unknown("not a position");

  static std::unordered_map<std::string, Tables> all_tables;
  Store& store = store_at(data_dir);
  if (!store.vmaps) return unknown("no vmaps directory beside the mmaps");
  if (!store.maps) return unknown("no maps directory beside the mmaps");
  auto tables_at = all_tables.find(dbc_dir);
  if (tables_at == all_tables.end()) tables_at = all_tables.emplace(dbc_dir, load_tables(dbc_dir)).first;
  const Tables& tables = tables_at->second;
  if (!tables.ok) return unknown("no WMOAreaTable.dbc and AreaTable.dbc (dbc_dir)");

  MapTree& tree = tree_of(store, map);
  if (tree.present && !tree.ok) return unknown(strf("%03u.vmtree is not a %s file", map, kMagic));

  // VMapMgr2::convertPositionToInternalRep.
  V3 pos{kMid - x, kMid - y, z};
  const Instance* hit_instance = nullptr;
  const Group* hit_group = nullptr;
  int32_t hit_root = -1;
  float ground = -kInf;
  std::string broken;
  if (tree.ok) {
    if (tree.tiled) {
      // Every building is listed in each tile its bounds reach into, so the tile under
      // the point names all that could hold it.
      int tx, ty;
      if (tile_of(x, y, &tx, &ty) && !tile_ready(store, map, tx, ty, &tree))
        return unknown(strf("%03u_%02d_%02d.vmtile is damaged", map, ty, tx));
    }
    // StaticMapTree::GetLocationInfo over ModelInstance::GetLocationInfo.
    bih_point(tree.tree, pos, [&](uint32_t entry) {
      auto it = tree.buildings.find(entry);
      if (it == tree.buildings.end()) return;
      Instance& inst = it->second;
      if (!inst.bound.contains(pos)) return;
      if (!model_of(store, inst)) {
        broken = inst.name;
        return;
      }
      V3 p_model = inst.to_model(pos - inst.pos) * inst.inv_scale;
      V3 down_model = inst.to_model(V3{0.0f, 0.0f, -1.0f});
      float z_dist;
      const Group* group = inst.model->locate(p_model, down_model, &z_dist);
      if (!group) return;
      V3 model_ground = p_model + down_model * z_dist;
      float world_z = (inst.to_world(model_ground) * inst.scale + inst.pos).z;
      if (ground < world_z) {
        ground = world_z;
        hit_instance = &inst;
        hit_group = group;
        hit_root = static_cast<int32_t>(inst.model->root);
      }
    });
  }
  if (!broken.empty()) return unknown(broken + ".vmo is missing or damaged");

  // Map::GetFullTerrainStatusForPosition.
  float terrain_z = kNoTerrain;
  uint16_t area = 0;
  terrain_cell(store.maps_dir, map, x, y, &terrain_z, &area);
  out.terrain = terrain_z > kNoTerrain;
  out.terrain_z = terrain_z;
  out.area = area;
  float floor = kNoFloor;
  if (hit_group) {
    floor = ground;
    out.wmo_under = true;
    out.model = hit_instance->name;
    out.root = hit_root;
    out.adt = hit_instance->adt;
    out.group = static_cast<int32_t>(hit_group->id);
    out.mogp = hit_group->mogp;
    out.floor = floor;
  }
  // The building's floor is the one stood on when it is under the feet and either the
  // feet are below the terrain or the floor is above it.
  out.wmo_decides = floor > kNoFloor && fuzzy_ge(z, floor - kGroundTolerance) &&
                    (fuzzy_lt(z, terrain_z - kGroundTolerance) || floor > terrain_z);
  if (out.wmo_decides) {
    out.outdoors = (out.mogp & 0x8) != 0;
    auto row = tables.rooms.find(room_key(out.root, out.adt, out.group));
    if (row != tables.rooms.end()) {
      out.wmo_row = true;
      out.wmo_flags = row->second.flags;
      if (out.wmo_flags & 4) out.outdoors = true;
      else if (out.wmo_flags & 2) out.outdoors = false;
    }
  } else {
    out.outdoors = true;
    auto row = tables.areas.find(area);
    if (row != tables.areas.end()) {
      out.area_flags = row->second;
      out.outdoors = (out.area_flags & (kAreaInside | kAreaOutside)) != kAreaInside;
    }
  }
  out.known = true;
  if (known) *known = true;
  return out.outdoors;
}

std::string outdoors_text(const OutdoorsInfo& info) {
  if (!info.known) return "unknown: " + info.why;
  std::string text = info.outdoors ? "outdoors" : "indoors";
  if (info.wmo_decides) {
    text += strf(": room %d of %s (root %d, adt set %d), floor %.2f, room flags 0x%x", info.group, info.model.c_str(), info.root,
                 info.adt, info.floor, info.mogp);
    text += info.wmo_row ? strf(", WMOAreaTable flags 0x%x", info.wmo_flags) : std::string(", no WMOAreaTable row");
  } else {
    text += info.wmo_under ? strf(": the floor of %s at %.2f is not the one stood on", info.model.c_str(), info.floor)
                           : std::string(": no building floor under the point");
    text += strf("; area %u flags 0x%x", info.area, info.area_flags);
  }
  text += info.terrain ? strf("; terrain %.2f", info.terrain_z) : std::string("; no terrain");
  return text;
}

// ---- Line of sight ----

bool sight(const std::string& data_dir, uint32_t map, const float from[3], const float to[3], bool* known, SightInfo* info) {
  std::lock_guard<std::recursive_mutex> hold(kept_lock());
  SightInfo local;
  SightInfo& out = info ? *info : local;
  out = SightInfo{};
  for (int i = 0; i < 3; ++i) out.from[i] = from[i], out.to[i] = to[i];
  if (known) *known = false;
  auto unknown = [&](std::string why) {
    out.why = std::move(why);
    return true;
  };
  auto clear = [&] {
    out.known = true;
    if (known) *known = true;
    return true;
  };
  if (data_dir.empty()) return unknown("no navigation data directory");
  for (int i = 0; i < 3; ++i)
    if (!std::isfinite(from[i]) || !std::isfinite(to[i])) return unknown("not a position");
  Store& store = store_at(data_dir);
  if (!store.vmaps) return unknown("no vmaps directory beside the mmaps");
  MapTree& tree = tree_of(store, map);
  if (!tree.present) return clear();   // A map with no buildings: the server has no tree to ask either.
  if (!tree.ok) return unknown(strf("%03u.vmtree is not a %s file", map, kMagic));

  // StaticVMapCollisionData::isInLineOfSight, then StaticMapTree::isInLineOfSight.
  V3 pos1{kMid - from[0], kMid - from[1], from[2]}, pos2{kMid - to[0], kMid - to[1], to[2]};
  if (pos1.x == pos2.x && pos1.y == pos2.y && pos1.z == pos2.z) return clear();
  V3 span = pos2 - pos1;
  float max_dist = std::sqrt(dot(span, span));
  if (!std::isfinite(max_dist)) return unknown("not a position");
  if (max_dist < 1e-10f) return clear();
  if (max_dist > kSightMaxYards) return unknown(strf("%.0f yd is further than a line of sight is asked for", max_dist));
  Ray ray{pos1, span * (1.0f / max_dist)};

  if (tree.tiled) {
    // A building is listed in every tile its bounds reach into, so the tiles the line
    // passes over name all it could meet. The server has them loaded: both ends are near
    // a player.
    int ax, ay, bx, by;
    bool a = tile_of(from[0], from[1], &ax, &ay), b = tile_of(to[0], to[1], &bx, &by);
    if (a && !b) bx = ax, by = ay;
    if (b && !a) ax = bx, ay = by;
    if (a || b)
      for (int tx = std::min(ax, bx); tx <= std::max(ax, bx); ++tx)
        for (int ty = std::min(ay, by); ty <= std::max(ay, by); ++ty)
          if (!tile_ready(store, map, tx, ty, &tree)) return unknown(strf("%03u_%02d_%02d.vmtile is damaged", map, ty, tx));
  }

  std::string broken;
  const Instance* blocker = nullptr;
  // MapRayCallback over ModelInstance::intersectRay.
  auto cast = [&](float& distance, bool stop_at_first) {
    bool any = false;
    bih_ray(tree.tree, ray, [&](const Ray& r, uint32_t entry, float& dist, bool stop) {
      auto it = tree.buildings.find(entry);
      if (it == tree.buildings.end()) return false;   // A doodad, or a tile the line is nowhere near.
      Instance& inst = it->second;
      if (!ray_meets(r, inst.bound)) return false;
      const Model* model = model_of(store, inst);
      if (!model) {
        broken = inst.name;
        return false;
      }
      Ray in_model{inst.to_model(r.origin - inst.pos) * inst.inv_scale, inst.to_model(r.dir)};
      float d = dist * inst.inv_scale;
      if (!model->ray(in_model, d, stop)) return false;
      dist = d * inst.scale;
      blocker = &inst;
      any = true;
      return true;
    }, distance, stop_at_first);
    return any;
  };
  float distance = max_dist;
  bool hit = cast(distance, true);
  if (!broken.empty()) return unknown(broken + ".vmo is missing or damaged");
  out.known = true;
  if (known) *known = true;
  out.clear = !hit;
  if (hit && info) {
    // The server stops at the first wall it finds; a person wants the nearest one.
    distance = max_dist;
    cast(distance, false);
    out.model = blocker->name;
    out.at = distance;
  }
  return out.clear;
}

float collision_height(const std::string& dbc_dir, uint32_t native_display, uint32_t mount_display, float scale, bool* known) {
  std::lock_guard<std::recursive_mutex> hold(kept_lock());
  static std::unordered_map<std::string, Bodies> all;
  auto at = all.find(dbc_dir);
  if (at == all.end()) at = all.emplace(dbc_dir, load_bodies(dbc_dir)).first;
  const Bodies& bodies = at->second;
  if (known) *known = bodies.ok;
  const float fallback = 2.03128f * scale;   // DEFAULT_COLLISION_HEIGHT.
  if (!bodies.ok) return fallback;
  // Unit::GetCollisionHeight. The server asserts that both rows exist.
  auto display = bodies.displays.find(native_display);
  if (display == bodies.displays.end()) return fallback;
  auto shape = bodies.shapes.find(display->second.model);
  if (shape == bodies.shapes.end()) return fallback;
  float height = 0.0f;
  if (mount_display) {
    auto mount = bodies.displays.find(mount_display);
    auto mount_shape = mount == bodies.displays.end() ? bodies.shapes.end() : bodies.shapes.find(mount->second.model);
    if (mount_shape != bodies.shapes.end())
      height = scale * (mount_shape->second.mount_height +
                        shape->second.height * shape->second.scale * display->second.scale * 0.5f);
  } else {
    height = scale * shape->second.height * shape->second.scale * display->second.scale;
  }
  return height == 0.0f ? fallback : height;
}

void sight_line(const SightBody& us, const SightBody& them, float from[3], float to[3]) {
  // WorldObject::IsWithinLOSInMap with a player casting.
  from[0] = us.x, from[1] = us.y, from[2] = us.z + us.height;
  if (them.player) {
    to[0] = them.x, to[1] = them.y, to[2] = them.z + them.height;
    return;
  }
  // WorldObject::GetHitSpherePointFor: from the middle of its top towards our feet raised by
  // our own height, as far as its reach or the distance between the two, whichever is less.
  V3 top{them.x, them.y, them.z + them.height};
  V3 aim{us.x, us.y, us.z + us.height};
  V3 feet{them.x, them.y, them.z};
  V3 d = aim - top;
  float length = std::sqrt(dot(d, d));
  V3 unit = length < 0.0000001f ? V3{} : (length < 1.00001f && length > 0.99999f) ? d : d * (1.0f / length);   // directionOrZero.
  V3 apart = aim - feet;
  V3 contact = top + unit * std::min(std::sqrt(dot(apart, apart)), them.reach);
  to[0] = contact.x, to[1] = contact.y, to[2] = contact.z;
}

void sight_line(const SightBody& us, float x, float y, float z, float from[3], float to[3]) {
  // WorldObject::IsWithinLOS with a player casting: both ends are raised by our height.
  from[0] = us.x, from[1] = us.y, from[2] = us.z + us.height;
  to[0] = x, to[1] = y, to[2] = z + us.height;
}

std::string sight_text(const SightInfo& info) {
  std::string line = strf("(%.2f, %.2f, %.2f) to (%.2f, %.2f, %.2f): ", info.from[0], info.from[1], info.from[2], info.to[0],
                          info.to[1], info.to[2]);
  if (!info.known) return line + "unknown: " + info.why;
  if (info.clear) return line + "clear";
  return line + strf("blocked by %s, %.2f yd along", info.model.c_str(), info.at);
}

}  // namespace wb
