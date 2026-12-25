#include "data/spawns.h"

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cmath>
#include <cstdlib>
#include <cstring>

namespace wb {

namespace {

std::string data_path(const char* name) {
  const char* home = getenv("HOME");
  return std::string(home ? home : "") + "/.local/share/wb/" + name;
}

// Maps a file whose header is an 8-byte tag and a u32 row count of 12-byte rows.
const uint8_t* map_index(const std::string& path, const char* tag, size_t* size, uint32_t* rows) {
  int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return nullptr;
  const uint8_t* out = nullptr;
  struct stat st {};
  if (fstat(fd, &st) == 0 && st.st_size >= 12) {
    void* map = mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_SHARED, fd, 0);
    if (map != MAP_FAILED) {
      const auto* bytes = static_cast<const uint8_t*>(map);
      uint32_t n = 0;
      memcpy(&n, bytes + 8, 4);
      if (memcmp(bytes, tag, 8) == 0 && 12 + size_t{n} * 12 <= static_cast<size_t>(st.st_size))
        out = bytes, *size = static_cast<size_t>(st.st_size), *rows = n;
      else
        munmap(map, static_cast<size_t>(st.st_size));
    }
  }
  close(fd);
  return out;
}

// The row for `key` in a sorted table of (key, first, count) rows, or false.
bool find_row(const uint8_t* data, uint32_t rows, uint32_t key, uint32_t* first, uint32_t* count) {
  size_t lo = 0, hi = rows;
  while (lo < hi) {
    size_t mid = (lo + hi) / 2;
    uint32_t row[3];
    memcpy(row, data + 12 + mid * 12, 12);
    if (row[0] == key) return *first = row[1], *count = row[2], true;
    if (row[0] < key) lo = mid + 1; else hi = mid;
  }
  return false;
}

}  // namespace

const Levels* Levels::get() {
  static const Levels* shared = [] {
    static Levels levels;
    const char* path = getenv("WB_LEVELS");
    levels.data_ = map_index(path && *path ? path : data_path("levels.bin"), "WBLEVEL1", &levels.size_, &levels.cells_);
    return levels.data_ ? &levels : nullptr;
  }();
  return shared;
}

bool Levels::about(uint32_t map, float x, float y, bool horde, int* typical, int* highest) const {
  auto cell = [](float v) { return static_cast<int>(std::floor(v / 50.0f)); };
  int cx = cell(x), cy = cell(y);
  *typical = *highest = 0;
  for (int dx = -1; dx <= 1; ++dx) {
    for (int dy = -1; dy <= 1; ++dy) {
      size_t lo = 0, hi = cells_;
      while (lo < hi) {   // Rows are sorted by (map, cx, cy).
        size_t mid = (lo + hi) / 2;
        const uint8_t* row = data_ + 12 + mid * 12;
        uint32_t m;
        int16_t rx, ry;
        memcpy(&m, row, 4), memcpy(&rx, row + 4, 2), memcpy(&ry, row + 6, 2);
        int order = m != map ? (m < map ? -1 : 1) : rx != cx + dx ? (rx < cx + dx ? -1 : 1) : ry != cy + dy ? (ry < cy + dy ? -1 : 1) : 0;
        if (order == 0) {
          const uint8_t* pair = row + (horde ? 10 : 8);
          if (pair[0] > *typical) *typical = pair[0];
          if (pair[1] > *highest) *highest = pair[1];
          break;
        }
        if (order < 0) lo = mid + 1; else hi = mid;
      }
    }
  }
  return *highest > 0;
}

bool Spawns::load(const std::string& path) {
  data_ = map_index(path, "WBSPAWN1", &size_, &entries_);
  return data_ != nullptr;
}

const Spawns* Spawns::get() {
  static Spawns spawns;
  static bool ok = spawns.load(getenv("WB_SPAWNS") ? getenv("WB_SPAWNS") : data_path("spawns.bin"));
  return ok ? &spawns : nullptr;
}

const Spawns* Spawns::objects() {
  static Spawns spawns;
  static bool ok = spawns.load(data_path("objects.bin"));
  return ok ? &spawns : nullptr;
}

const SpawnPoint* Spawns::find(uint32_t entry, size_t* count) const {
  *count = 0;
  uint32_t first = 0, n = 0;
  if (!find_row(data_, entries_, entry, &first, &n)) return nullptr;
  size_t at = 12 + size_t{entries_} * 12 + size_t{first} * sizeof(SpawnPoint);
  if (at + size_t{n} * sizeof(SpawnPoint) > size_) return nullptr;
  *count = n;
  return reinterpret_cast<const SpawnPoint*>(data_ + at);
}

const Services* Services::get() {
  static Services services;
  static bool tried = false;
  if (!tried) {
    tried = true;
    std::string path = data_path("services.bin");
    int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
    struct stat st {};
    if (fd >= 0 && fstat(fd, &st) == 0 && st.st_size >= 12) {
      void* map = mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_SHARED, fd, 0);
      if (map != MAP_FAILED) {
        const auto* bytes = static_cast<const uint8_t*>(map);
        uint32_t n = 0;
        memcpy(&n, bytes + 8, 4);
        if (memcmp(bytes, "WBSERV01", 8) == 0 && 12 + size_t{n} * sizeof(ServiceNpc) <= static_cast<size_t>(st.st_size))
          services.rows_ = reinterpret_cast<const ServiceNpc*>(bytes + 12), services.count_ = n;
        else
          munmap(map, static_cast<size_t>(st.st_size));
      }
    }
    if (fd >= 0) close(fd);
  }
  return services.rows_ ? &services : nullptr;
}

const ServiceNpc* Services::on_map(uint32_t map, size_t* count) const {
  size_t lo = 0, hi = count_;
  while (lo < hi) {
    size_t mid = (lo + hi) / 2;
    if (rows_[mid].map < map) lo = mid + 1; else hi = mid;
  }
  size_t end = lo;
  while (end < count_ && rows_[end].map == map) ++end;
  *count = end - lo;
  return rows_ + lo;
}

bool ListIndex::load(const std::string& name) {
  data_ = map_index(data_path(name.c_str()), "WBLIST01", &size_, &keys_);
  return data_ != nullptr;
}

const ListIndex* ListIndex::quest_people() {
  static ListIndex index;
  static bool ok = index.load("quest_people.bin");
  return ok ? &index : nullptr;
}

const ListIndex* ListIndex::vendor_items() {
  static ListIndex index;
  static bool ok = index.load("vendor_items.bin");
  return ok ? &index : nullptr;
}

const ListIndex* ListIndex::item_vendors() {
  static ListIndex index;
  static bool ok = index.load("item_vendors.bin");
  return ok ? &index : nullptr;
}

const ListIndex* ListIndex::item_sources() {
  static ListIndex index;
  static bool ok = index.load("item_sources.bin");
  return ok ? &index : nullptr;
}

const ListIndex* ListIndex::giver_quests() {
  static ListIndex index;
  static bool ok = index.load("giver_quests.bin");
  return ok ? &index : nullptr;
}

const ListIndex* ListIndex::tameable() {
  static ListIndex index;
  static bool ok = index.load("tameable.bin");
  return ok ? &index : nullptr;
}

const uint32_t* ListIndex::find(uint32_t key, size_t* count) const {
  *count = 0;
  uint32_t first = 0, n = 0;
  if (!find_row(data_, keys_, key, &first, &n)) return nullptr;
  size_t at = 12 + size_t{keys_} * 12 + size_t{first} * 4;
  if (at + size_t{n} * 4 > size_) return nullptr;
  *count = n;
  return reinterpret_cast<const uint32_t*>(data_ + at);
}

}  // namespace wb
