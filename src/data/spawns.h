// Where each kind of creature stands, from a prebuilt index of public world
// data (tools/spawns.py). Reference data, not the live realm. Mapped
// read-only and searched in place, so all processes share one copy.
#pragma once
#include <cstddef>
#include <cstdint>
#include <string>

namespace wb {

#pragma pack(push, 1)
struct SpawnPoint {
  uint32_t map;
  float x, y, z;
};
#pragma pack(pop)

class Spawns {
 public:
  // The index at WB_SPAWNS, else ~/.local/share/wb/spawns.bin. Null if absent.
  static const Spawns* get();
  // The points for an entry; `count` is 0 when it has none.
  const SpawnPoint* find(uint32_t entry, size_t* count) const;

 private:
  const uint8_t* data_ = nullptr;
  size_t size_ = 0;
  uint32_t entries_ = 0;
};

}  // namespace wb
