#include "game/loot.h"

#include "net/opcodes.h"

namespace wb {
namespace {
constexpr size_t kKeep = 16;
constexpr uint64_t kTimeoutMs = 5000;
}  // namespace

const char* loot_stage_name(LootAttempt::Stage stage) {
  static const char* const names[] = {"not_sent", "opening", "taking", "done", "failed", "unknown"};
  return names[static_cast<int>(stage)];
}

LootAttempt* Looter::active() {
  for (auto it = attempts_.rbegin(); it != attempts_.rend(); ++it)
    if (it->pending()) return &*it;
  return nullptr;
}

void Looter::finish(LootAttempt& attempt, LootAttempt::Stage stage, uint64_t now_ms) {
  attempt.stage = stage;
  attempt.resolved_ms = now_ms;
}

void Looter::reset(uint64_t now_ms) {
  for (LootAttempt& a : attempts_)
    if (a.pending()) {
      a.note = "connection ended";
      finish(a, LootAttempt::Stage::unknown, now_ms);
    }
}

void Looter::expire(uint64_t now_ms) {
  for (LootAttempt& a : attempts_) {
    if (!a.pending() || now_ms <= (a.give_up_ms ? a.give_up_ms : a.started_ms + kTimeoutMs)) continue;
    if (a.stage == LootAttempt::Stage::opening) {
      a.note = "no answer from the server";
      finish(a, LootAttempt::Stage::unknown, now_ms);
    } else {
      // The window opened but something in it never resolved (a roll, a full
      // bag): close it and report what was actually taken.
      Writer w(8);
      w.u64(a.guid);
      send_(op::CMSG_LOOT_RELEASE, w);
      a.note = "closed with items left";
      finish(a, LootAttempt::Stage::done, now_ms);
    }
  }
}

uint64_t Looter::open(uint64_t guid, uint64_t now_ms) {
  Writer w(8);
  w.u64(guid);
  return begin(guid, op::CMSG_LOOT, w, now_ms);
}

uint64_t Looter::open_item(uint64_t guid, uint8_t bag, uint8_t slot, uint64_t now_ms) {
  Writer w(2);
  w.u8(bag).u8(slot);
  return begin(guid, op::CMSG_OPEN_ITEM, w, now_ms);
}

uint64_t Looter::begin(uint64_t guid, uint32_t opcode, ByteView body, uint64_t now_ms) {
  expire(now_ms);
  // The game has one loot window. Opening another closes the first.
  if (LootAttempt* old = active()) {
    Writer w(8);
    w.u64(old->guid);
    send_(op::CMSG_LOOT_RELEASE, w);
    old->note = "closed for a newer attempt";
    finish(*old, old->stage == LootAttempt::Stage::taking ? LootAttempt::Stage::done
                                                          : LootAttempt::Stage::unknown, now_ms);
  }
  LootAttempt a;
  a.id = next_id_++;
  a.guid = guid;
  a.started_ms = now_ms;
  if (send_(opcode, body)) {
    a.stage = LootAttempt::Stage::opening;
  } else {
    a.note = "no connection";
    a.resolved_ms = now_ms;
  }
  attempts_.push_back(std::move(a));
  while (attempts_.size() > kKeep) attempts_.pop_front();
  return attempts_.back().id;
}

uint64_t Looter::expect(uint64_t guid, uint64_t now_ms, uint64_t within_ms) {
  expire(now_ms);
  if (LootAttempt* old = active(); old && old->guid == guid && old->stage == LootAttempt::Stage::opening) {
    old->give_up_ms = now_ms + within_ms;  // Pressed again: the same wait, renewed.
    return old->id;
  }
  LootAttempt a;
  a.id = next_id_++;
  a.guid = guid;
  a.started_ms = now_ms;
  a.give_up_ms = now_ms + within_ms;
  a.stage = LootAttempt::Stage::opening;
  attempts_.push_back(std::move(a));
  while (attempts_.size() > kKeep) attempts_.pop_front();
  return attempts_.back().id;
}

void Looter::release_if_empty(LootAttempt& a, uint64_t now_ms) {
  if (a.gold && !a.gold_taken) return;
  // Each refusal from the bags (full, unique, not ours) accounts for one item that will never be taken:
  // waiting for it would hold the attempt until the timeout.
  size_t waiting = 0;
  for (const LootItem& item : a.items)
    if (!item.taken && item.takeable()) ++waiting;
  if (waiting > a.inventory_errors) return;
  Writer w(8);
  w.u64(a.guid);
  send_(op::CMSG_LOOT_RELEASE, w);
  finish(a, LootAttempt::Stage::done, now_ms);
}

bool Looter::handle(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  switch (opcode) {
    case op::SMSG_LOOT_RESPONSE: {
      uint64_t guid = r.u64();
      uint8_t type = r.u8();
      LootAttempt* a = active();
      if (!r.ok() || !a || a->guid != guid || a->stage != LootAttempt::Stage::opening) return true;
      if (type == 0) {
        a->error = r.u8();
        finish(*a, LootAttempt::Stage::failed, now_ms);
        return true;
      }
      uint32_t gold = r.u32();
      uint8_t count = r.u8();
      std::vector<LootItem> items;
      for (uint8_t i = 0; i < count; ++i) {
        LootItem item;
        item.slot = r.u8();
        item.item = r.u32();
        item.count = r.u32();
        r.u32();  // Display.
        r.u32();  // Random suffix.
        r.u32();  // Random property.
        item.slot_type = r.u8();
        items.push_back(item);
      }
      if (!r.ok()) {
        a->note = "malformed loot list";
        finish(*a, LootAttempt::Stage::unknown, now_ms);
        return true;
      }
      a->gold = gold;
      a->items = std::move(items);
      a->stage = LootAttempt::Stage::taking;
      a->give_up_ms = now_ms + kTimeoutMs;
      if (gold) send_(op::CMSG_LOOT_MONEY, {});
      for (const LootItem& item : a->items)
        if (item.takeable()) {
          Writer w(1);
          w.u8(item.slot);
          send_(op::CMSG_AUTOSTORE_LOOT_ITEM, w);
        }
      release_if_empty(*a, now_ms);
      return true;
    }
    case op::SMSG_LOOT_REMOVED: {
      uint8_t slot = r.u8();
      if (LootAttempt* a = active(); a && r.ok() && a->stage == LootAttempt::Stage::taking) {
        for (LootItem& item : a->items)
          if (item.slot == slot) item.taken = true;
        release_if_empty(*a, now_ms);
      }
      return true;
    }
    case op::SMSG_LOOT_CLEAR_MONEY:
      if (LootAttempt* a = active(); a && a->stage == LootAttempt::Stage::taking) {
        a->gold_taken = true;
        release_if_empty(*a, now_ms);
      }
      return true;
    case op::SMSG_LOOT_MONEY_NOTIFY:
    case op::SMSG_LOOT_RELEASE_RESPONSE:
      return true;
    case op::SMSG_INVENTORY_CHANGE_FAILURE:
      if (LootAttempt* a = active(); a && a->stage == LootAttempt::Stage::taking && r.u8() != 0)
      {
        ++a->inventory_errors;
        release_if_empty(*a, now_ms);
      }
      return true;
    default:
      return false;
  }
}

}  // namespace wb
