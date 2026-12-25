// The spectator stream: everything one character's world model learns, as
// timestamped records a renderer or recorder can follow without touching the
// character.
//
// A consumer subscribes with a socket path and receives a snapshot of every
// entity in view, then each change as it happens. The stream is lossless
// with respect to the world model: a snapshot plus the records after it
// rebuild the same entities, fields, paths, auras and casts. SpectatorMirror
// below is that rebuild, and the self-tests hold the two equal.
//
// Wire format (little-endian). One bus::kSpectate datagram, or one
// length-prefixed chunk of a recording, is a batch:
//
//   Batch   u32 magic 'SPC1' | u16 version | u16 flags (1 = snapshot part)
//           u32 seq | u32 map | u64 observer_guid
//           u64 mono_ms | u64 wall_ms          (the same instant on both clocks)
//           records...
//   Record  u16 type | u16 reserved | u32 size (header included)
//           u64 time_ms (observer's monotonic clock) | u64 guid
//           payload
//
// Batches from one character are numbered consecutively. A snapshot's
// batches carry the seq of the next live batch: apply the snapshot, then
// live batches from that seq on. A gap in seq means a batch was lost (the
// consumer's queue was full): subscribe again for a fresh snapshot.
//
// Payloads:
//   snapshot_begin  u32 entity_count
//   snapshot_end    u32 entity_count
//   entity          u8 object_type | u8 bits (1 position, 2 path) | u16 auras | u16 fields | u16 0
//                   u32 move_flags | f32 x y z orientation | f32 run_speed walk_speed
//                   u32 casting_spell | u32 cast_remaining_ms | u8 cast_wire_id | u8[3] 0
//                   [path] | aura[auras] | (u16 index, u32 value)[fields]
//   move            u32 move_flags | f32 x y z orientation | u8 has_path | u8[3] 0 | [path]
//   path            u32 flags | u32 duration_ms | u32 elapsed_ms | u32 points | (f32 x y z)[points]
//   values          u16 count | u16 0 | (u16 index, u32 value)[count]     raw update fields
//   auras           u16 count | u16 0 | aura[count]                       the unit's full set
//   aura            u8 slot | u8 flags | u8 stacks | u8 caster_level | u32 spell | u64 caster
//                   u32 max_ms | u32 remaining_ms (0xffffffff = no timer)
//   cast            u8 kind (0 started, 1 launched, 2 failed) | u8 wire_id | u16 0
//                   u32 spell | u32 cast_time_ms
//   combat          u8 kind (0 melee, 1 spell damage, 2 heal)
//                   u8 flags (1 crit, 2 periodic tick, 4 glancing, 8 crushing, 16 off hand)
//                   u8 outcome (0 landed, 1 miss, 2 dodge, 3 parry, 4 block, 5 evade, 6 immune,
//                               7 resist, 8 deflect, 9 absorb, 10 reflect)
//                   u8 school mask (1 physical, 2 holy, 4 fire, 8 nature, 16 frost, 32 shadow, 64 arcane; 0 unknown)
//                   u64 target        (the three bytes were zero before 24 Dec 2026)
//                   u32 spell | u32 amount | u32 over                     guid = source
//   destroy, clear  (empty)
//
// A recording is the 8 bytes "WBSPEC1\n", then u32 length + batch, repeated.
#pragma once
#include <string>
#include <unordered_map>
#include <vector>

#include "base/bytes.h"
#include "base/loop.h"
#include "bus/bus.h"
#include "game/world.h"

namespace wb {
namespace spectate {
constexpr uint32_t kMagic = 0x31435053;  // "SPC1"
constexpr uint16_t kVersion = 1;
constexpr uint16_t kFlagSnapshot = 1;
constexpr size_t kBatchHeader = 40, kRecordHeader = 24;
enum Type : uint16_t {
  kSnapshotBegin = 1, kSnapshotEnd = 2, kEntity = 3, kMove = 4, kValues = 5, kAuras = 6,
  kCast = 7, kCombat = 8, kDestroy = 9, kClear = 10,
};
constexpr char kFileMagic[] = "WBSPEC1\n";
}  // namespace spectate

class Spectator final : public WorldListener {
 public:
  Spectator(Loop& loop, Bus& bus, const World& world) : loop_(loop), bus_(bus), world_(world) {}
  ~Spectator() override;

  void set_identity(uint64_t guid, uint32_t map) { guid_ = guid, map_ = map; }

  // Adds a subscriber (or refreshes one) and sends it a snapshot.
  void subscribe(const std::string& socket_path);
  bool unsubscribe(const std::string& socket_path);
  // Records to a file, starting with a snapshot.
  bool record(const std::string& file, std::string* error);
  void stop_recording();
  bool active() const { return !subscribers_.empty() || file_ >= 0; }
  size_t subscriber_count() const { return subscribers_.size(); }
  std::string status() const;
  // Sends what is buffered now instead of at the next flush tick.
  void flush();

  void on_create(const Entity&, uint64_t now_ms) override;
  void on_values(const Entity&, const std::vector<uint16_t>& changed, uint64_t now_ms) override;
  void on_move(const Entity&, uint64_t now_ms) override;
  void on_destroy(uint64_t guid, uint64_t now_ms) override;
  void on_auras(const Entity&, uint64_t now_ms) override;
  void on_combat(const CombatEvent&) override;
  void on_cast(const CastEvent&) override;
  void on_clear(uint64_t now_ms) override;

 private:
  struct Subscriber {
    std::string path;
    uint64_t batches = 0, lost = 0;
  };
  void begin_batch(Writer& out, uint16_t flags, uint32_t seq) const;
  void add(uint16_t type, uint64_t time_ms, uint64_t guid, const Writer& payload);
  // The whole world as snapshot batches, each within one datagram.
  std::vector<Bytes> snapshot() const;
  bool deliver(Subscriber& subscriber, ByteView batch);
  void write_file(ByteView batch);

  Loop& loop_;
  Bus& bus_;
  const World& world_;
  uint64_t guid_ = 0;
  uint32_t map_ = 0;
  std::vector<Subscriber> subscribers_;
  int file_ = -1;
  std::string file_path_;
  uint64_t file_bytes_ = 0;
  Writer batch_;           // The live batch being filled; empty when none.
  uint32_t next_seq_ = 1;
  Loop::TimerId flush_timer_ = 0;
  uint64_t records_ = 0, batches_ = 0;
};

// The reference consumer: rebuilds entities from batches.
class SpectatorMirror {
 public:
  // Applies one batch. Returns false if it is malformed. When `text` is
  // given, a line per record is appended to it.
  bool apply(ByteView batch, std::string* text = nullptr);

  const std::unordered_map<uint64_t, Entity>& entities() const { return entities_; }
  const Entity* find(uint64_t guid) const {
    auto it = entities_.find(guid);
    return it == entities_.end() ? nullptr : &it->second;
  }
  bool synced() const { return synced_; }          // A complete snapshot has been applied.
  uint64_t gaps() const { return gaps_; }           // Live batches missed since then.
  uint64_t records() const { return records_; }
  uint64_t observer() const { return observer_; }
  uint32_t map() const { return map_; }
  // The observer's monotonic clock at the newest batch.
  uint64_t now_ms() const { return now_ms_; }
  const std::vector<CombatEvent>& combat() const { return combat_; }

 private:
  std::unordered_map<uint64_t, Entity> entities_;
  std::vector<CombatEvent> combat_;
  bool synced_ = false, in_snapshot_ = false;
  uint32_t expect_seq_ = 0;
  uint64_t gaps_ = 0, records_ = 0, observer_ = 0, now_ms_ = 0;
  uint32_t map_ = 0;
};

}  // namespace wb
