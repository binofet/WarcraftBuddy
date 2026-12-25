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

// How strong the creatures are that would attack a player standing somewhere, from where the
// reference data spawns them (tools/levels.py): 50 yd squares, the square asked and its eight
// neighbours taken together. Routes know where a character can walk, not what stands there.
class Levels {
 public:
  static const Levels* get();   // ~/.local/share/wb/levels.bin (WB_LEVELS). Null if absent.
  // The typical and highest level of creatures hostile to that side about the point; false if none.
  bool about(uint32_t map, float x, float y, bool horde, int* typical, int* highest) const;

 private:
  const uint8_t* data_ = nullptr;
  size_t size_ = 0;
  uint32_t cells_ = 0;
};

// Spawned NPCs that offer a service, by map (tools/services.py).
#pragma pack(push, 1)
struct ServiceNpc {
  uint32_t map;
  float x, y, z;
  uint32_t entry, npc_flags;
  uint16_t faction;
  uint8_t trainer_class, pad;
};
#pragma pack(pop)

class Services {
 public:
  static const Services* get();   // ~/.local/share/wb/services.bin. Null if absent.
  // Every row for a map, in one run.
  const ServiceNpc* on_map(uint32_t map, size_t* count) const;

 private:
  const ServiceNpc* rows_ = nullptr;
  size_t count_ = 0;
};

// A key to a list of numbers, from tools/quests.py: who starts and ends each
// quest, and which quests each giver has. Mapped read-only like the above.
class ListIndex {
 public:
  static const ListIndex* quest_people();   // quest -> entries (bit 31 object, bit 30 ender)
  static const ListIndex* vendor_items();   // vendor entry -> items sold for money (tools/vendors.py)
  static const ListIndex* item_vendors();   // item -> vendor entries, sorted
  static const ListIndex* item_sources();   // item -> pairs: entry (bit 31 object), chance in 0.01% (tools/loot.py)
  static const ListIndex* tameable();       // key 0 -> pairs: beast entry, lowest level * 256 + highest (tools/tameable.py)
  static const ListIndex* giver_quests();   // entry (bit 31 object) -> quests (bit 30 ender)
  const uint32_t* find(uint32_t key, size_t* count) const;

 private:
  const uint8_t* data_ = nullptr;
  size_t size_ = 0;
  uint32_t keys_ = 0;
  bool load(const std::string& name);
};

}  // namespace wb
