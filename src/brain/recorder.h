// Records what a brain saw, what it did and what came of it, one file per
// character, for training. It sits at the brain seam, so a Lua policy, an
// inference service and any later brain are recorded the same way.
//
// Off by default and switched live: `wb ctl <name> record <file> [minutes]
// [megabytes]`. While off no TrainingRecorder exists. A recording always ends by
// itself, at its time or size limit, whichever comes first.
//
// File (little-endian). docs/recording.md says how to read it from Python.
//
//   "WBREC001" | u32 length | header text, `key=value` lines
//   chunks:  u32 'CHNK' | u32 raw bytes | u32 packed bytes | zlib stream
//
// A chunk holds whole records and starts with a tick, so chunks decode
// independently and a file cut short loses at most its last chunk.
//
//   Record   u16 type | u16 0 | u32 payload bytes | u64 time_ms (monotonic)
//   tick     Observation then Senses, as the 32-bit words that differ from
//            the previous tick of the chunk (from zeros for the first):
//            a bit mask, least significant bit first, then those words
//   action   Action | u64 result (press or errand id, 1 done, 0 not carried
//            out) | u8 origin | u8[7] 0 | why it was not carried out
//   press    PressRecord, each time what is known of a press changes
//   combat   CombatRecord: damage and healing we or our pet dealt or took
//   death    u64 guid | u8 player | u8 ourselves | u8[6] 0: a unit in view died
//   score    u8 ended | u8 winner (1 alliance) | u16 rows, then per row
//            u64 guid | u32 killing blows, honorable kills, deaths, bonus
//            honor, damage, healing | u32 n | u32[n] objectives. Our own row
//            when it changes; everybody's once the match has ended
//   policy   text: which brain, and what it says of itself
//   end      text: why the recording stopped
#pragma once
#include <memory>
#include <string>
#include <unordered_map>

#include "base/bytes.h"
#include "base/disk.h"
#include "brain/contract.h"
#include "game/caster.h"
#include "game/errands.h"
#include "game/world.h"

namespace wb {
namespace rec {
constexpr char kFileMagic[] = "WBREC001";
constexpr uint32_t kChunkMagic = 0x4b4e4843;  // "CHNK"
enum Type : uint16_t { kTick = 1, kAction = 2, kPress = 3, kCombat = 4, kDeath = 5, kScore = 6, kPolicy = 7, kEnd = 8 };
// Who asked for an action: the brain in its tick, the brain at another time
// (a message, an inference service's answer), or someone at the controls.
enum Origin : uint8_t { kInTick = 0, kBetweenTicks = 1, kByHand = 2 };

#pragma pack(push, 1)
struct PressRecord {        // 64 bytes
  uint64_t id;
  uint32_t spell, tag;
  uint64_t target;
  uint64_t pressed_ms, resolved_ms;
  uint32_t cast_time_ms;
  float yards, facing, angle;   // To the target when pressed; NaN without one.
  uint8_t stage, fail_reason, interrupted, hits, misses, item_error;
  uint8_t pad[2];
};
struct CombatRecord {       // 32 bytes
  uint64_t source, target;
  uint32_t spell, amount, over;
  uint8_t kind;             // 0 melee, 1 spell damage, 2 heal.
  uint8_t who;              // Bits: 1 we did it, 2 our pet or totem did, 4 it was done to us.
  uint8_t pad[2];
};
#pragma pack(pop)
static_assert(sizeof(PressRecord) == 64 && sizeof(CombatRecord) == 32);
}  // namespace rec

class TrainingRecorder final : public WorldListener {
 public:
  struct Limits {
    uint64_t ms = 30 * 60000ull;
    uint64_t bytes = 256ull << 20;
  };
  // Creates the file, which must not exist yet. `next` is told of every
  // world event as well. Null with *error set on failure.
  static std::unique_ptr<TrainingRecorder> open(const std::string& path, Limits limits, uint64_t self, const World& world,
                                        const std::string& header, WorldListener* next, uint64_t now_ms,
                                        std::string* error);
  ~TrainingRecorder() override;

  void tick(const brain::Observation& observation, const brain::Senses& senses, uint64_t now_ms);
  void action(const brain::Action& action, uint64_t result, rec::Origin origin, const std::string& why, uint64_t now_ms);
  void outcomes(const Caster& caster, const BgScores& scores, uint64_t now_ms);
  void policy(const std::string& text, uint64_t now_ms);
  // Writes what is buffered and closes the file. Idempotent.
  void stop(const std::string& why, uint64_t now_ms);
  // Stops when the time is up. Returns false once stopped.
  bool check(uint64_t now_ms);
  std::string status(uint64_t now_ms) const;

  void on_create(const Entity& e, uint64_t now) override { next_->on_create(e, now); }
  void on_values(const Entity& e, const std::vector<uint16_t>& changed, uint64_t now) override;
  void on_move(const Entity& e, uint64_t now) override { next_->on_move(e, now); }
  void on_destroy(uint64_t guid, uint64_t now) override { next_->on_destroy(guid, now); }
  void on_auras(const Entity& e, uint64_t now) override { next_->on_auras(e, now); }
  void on_combat(const CombatEvent& c) override;
  void on_cast(const CastEvent& c) override { next_->on_cast(c); }
  void on_clear(uint64_t now) override { next_->on_clear(now); }

 private:
  TrainingRecorder(const World& world, WorldListener* next) : world_(world), next_(next) {}
  void add(uint16_t type, uint64_t time_ms, ByteView payload);
  void flush(uint64_t now_ms);
  // Lets go of the file, whose end is `why`.
  void end(const std::string& why, uint64_t now_ms);
  bool failed(uint64_t now_ms);   // The disk did not take it: ended, and said so.

  const World& world_;
  WorldListener* next_;
  uint64_t self_ = 0;
  Disk::FilePtr file_, closing_;   // Written by the disk's thread; the one that has ended.
  std::string path_, ended_;
  Limits limits_;
  uint64_t started_ms_ = 0, stopped_ms_ = 0, bytes_ = 0, raw_bytes_ = 0;
  uint64_t ticks_ = 0, actions_ = 0, tick_us_ = 0, flush_us_ = 0, flush_max_us_ = 0;
  Writer chunk_, scratch_;
  struct Frame {
    brain::Observation observation;
    brain::Senses senses;
  };
  Frame frame_{}, last_{};
  std::unordered_map<uint64_t, uint16_t> presses_;   // Press id: the stage last written.
  Bytes own_score_;
  uint64_t scores_at_ms_ = 0;
  bool match_ended_ = false;
};

}  // namespace wb
