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
  // Creatures: WB_SPAWNS, else ~/.local/share/wb/spawns.bin. Null if absent.
  static const Spawns* get();
  // Game objects: ~/.local/share/wb/objects.bin (same shape). Null if absent.
  static const Spawns* objects();
  // The points for an entry; `count` is 0 when it has none.
  const SpawnPoint* find(uint32_t entry, size_t* count) const;

 private:
  const uint8_t* data_ = nullptr;
  size_t size_ = 0;
  uint32_t entries_ = 0;
  bool load(const std::string& path);
};

// A key to a list of numbers, from tools/quests.py: who starts and ends each
// quest, and which quests each giver has. Mapped read-only like the above.
class ListIndex {
 public:
  static const ListIndex* quest_people();   // quest -> entries (bit 31 object, bit 30 ender)
  static const ListIndex* giver_quests();   // entry (bit 31 object) -> quests (bit 30 ender)
  const uint32_t* find(uint32_t key, size_t* count) const;

 private:
  const uint8_t* data_ = nullptr;
  size_t size_ = 0;
  uint32_t keys_ = 0;
  bool load(const std::string& name);
};

}  // namespace wb
