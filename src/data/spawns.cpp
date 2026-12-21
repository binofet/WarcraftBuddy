#include "data/spawns.h"

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstdlib>
#include <cstring>

namespace wb {

const Spawns* Spawns::get() {
  static Spawns spawns;
  static bool tried = false;
  if (tried) return spawns.data_ ? &spawns : nullptr;
  tried = true;
  std::string path;
  if (const char* env = getenv("WB_SPAWNS")) path = env;
  else if (const char* home = getenv("HOME")) path = std::string(home) + "/.local/share/wb/spawns.bin";
  int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
  if (fd < 0) return nullptr;
  struct stat st {};
  if (fstat(fd, &st) == 0 && st.st_size >= 12) {
    void* map = mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_SHARED, fd, 0);
    if (map != MAP_FAILED) {
      const auto* bytes = static_cast<const uint8_t*>(map);
      uint32_t entries = 0;
      memcpy(&entries, bytes + 8, 4);
      if (memcmp(bytes, "WBSPAWN1", 8) == 0 && 12 + size_t{entries} * 12 <= static_cast<size_t>(st.st_size)) {
        spawns.data_ = bytes, spawns.size_ = static_cast<size_t>(st.st_size), spawns.entries_ = entries;
      } else {
        munmap(map, static_cast<size_t>(st.st_size));
      }
    }
  }
  close(fd);
  return spawns.data_ ? &spawns : nullptr;
}

const SpawnPoint* Spawns::find(uint32_t entry, size_t* count) const {
  *count = 0;
  size_t lo = 0, hi = entries_;
  while (lo < hi) {
    size_t mid = (lo + hi) / 2;
    uint32_t row[3];
    memcpy(row, data_ + 12 + mid * 12, 12);
    if (row[0] == entry) {
      size_t first = 12 + size_t{entries_} * 12 + size_t{row[1]} * sizeof(SpawnPoint);
      if (first + size_t{row[2]} * sizeof(SpawnPoint) > size_) return nullptr;
      *count = row[2];
      return reinterpret_cast<const SpawnPoint*>(data_ + first);
    }
    if (row[0] < entry) lo = mid + 1; else hi = mid;
  }
  return nullptr;
}

}  // namespace wb
