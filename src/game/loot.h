// Looting, with each attempt's outcome built from what the server said.
//
// An attempt opens a corpse (or chest), takes the money and every item
// offered, and closes it again. Like a spell press it is sent as asked: the
// server decides whether the corpse is in reach, ours to loot, or empty.
#pragma once
#include <deque>
#include <functional>
#include <string>
#include <vector>

#include "base/bytes.h"

namespace wb {

struct LootItem {
  uint8_t slot = 0;
  uint32_t item = 0, count = 0;
  // 0 free to take, 4 ours alone (the server's usual answer for a solo kill);
  // 1 being rolled for, 2 master loot, 3 locked.
  uint8_t slot_type = 0;
  bool takeable() const { return slot_type == 0 || slot_type == 4; }
  bool taken = false;
};

struct LootAttempt {
  enum class Stage { not_sent, opening, taking, done, failed, unknown };
  uint64_t id = 0, guid = 0;
  Stage stage = Stage::not_sent;
  uint64_t started_ms = 0, resolved_ms = 0, give_up_ms = 0;
  uint32_t gold = 0;        // Copper offered.
  bool gold_taken = false;
  std::vector<LootItem> items;
  uint8_t error = 0;        // Server loot error when failed.
  uint8_t inventory_errors = 0;  // Items the bags refused.
  std::string note;
  bool pending() const { return stage == Stage::opening || stage == Stage::taking; }
  size_t taken() const {
    size_t n = 0;
    for (const LootItem& i : items) n += i.taken;
    return n;
  }
};
const char* loot_stage_name(LootAttempt::Stage stage);

class Looter {
 public:
  using Send = std::function<bool(uint32_t opcode, ByteView body)>;
  explicit Looter(Send send) : send_(std::move(send)) {}

  uint64_t open(uint64_t guid, uint64_t now_ms);
  // A box or a bag of things in our own bags. The server names it by its place, and answers with the same window.
  // One that is still locked it refuses without a word here: that attempt ends as unknown.
  uint64_t open_item(uint64_t guid, uint8_t bag, uint8_t slot, uint64_t now_ms);
  // An object is being opened by other means (a cast, a click): the server
  // will show its contents unasked within `within_ms`. Take them when it does.
  uint64_t expect(uint64_t guid, uint64_t now_ms, uint64_t within_ms);
  bool handle(uint16_t opcode, ByteView body, uint64_t now_ms);
  // Gives up on attempts the server stopped answering.
  void expire(uint64_t now_ms);
  void reset(uint64_t now_ms);

  const std::deque<LootAttempt>& attempts() const { return attempts_; }  // Oldest first.
  const LootAttempt* last() const { return attempts_.empty() ? nullptr : &attempts_.back(); }

 private:
  uint64_t begin(uint64_t guid, uint32_t opcode, ByteView body, uint64_t now_ms);
  LootAttempt* active();
  void finish(LootAttempt& attempt, LootAttempt::Stage stage, uint64_t now_ms);
  void release_if_empty(LootAttempt& attempt, uint64_t now_ms);

  Send send_;
  uint64_t next_id_ = 1;
  std::deque<LootAttempt> attempts_;
};

}  // namespace wb
