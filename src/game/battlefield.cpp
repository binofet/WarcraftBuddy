// Battlegrounds: queueing, the invitation, entering, leaving, the scoreboard
// and the map's world states. These are Errands methods; the outcome of each
// request is read from what the server then says about the queue slot.
#include "base/bytes.h"
#include "game/errands.h"

#include "base/loop.h"
#include "net/opcodes.h"

namespace wb {
namespace {
constexpr uint16_t kPortMagic = 0x1F90;
constexpr uint32_t kMaxScores = 80, kMaxObjectives = 8;
}  // namespace

const BgSlot* Errands::bg_slot(uint32_t type) const {
  for (const BgSlot& s : bg_slots_)
    if (s.status != BgSlot::Status::none && (!type || s.type == type)) return &s;
  return nullptr;
}

const BgSlot* Errands::bg_active() const {
  for (const BgSlot& s : bg_slots_)
    if (s.status == BgSlot::Status::in_progress) return &s;
  return nullptr;
}

uint64_t Errands::bg_join(uint32_t type, bool as_group, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::bg_join, 0, type, as_group ? 1 : 0, now_ms);
  Writer w(17);
  // The game client names the character itself when queueing from its panel.
  w.u64(*self_).u32(type).u32(0).u8(as_group ? 1 : 0);
  return post(e, op::CMSG_BATTLEMASTER_JOIN, w);
}

uint64_t Errands::bg_enter(uint32_t type, uint64_t now_ms) {
  const BgSlot* slot = bg_slot(type);
  Errand& e = begin(Errand::Kind::bg_enter, 0, slot ? slot->type : type, 0, now_ms);
  if (!slot) {
    e.note = "not queued for that";
    e.resolved_ms = now_ms;
    return e.id;
  }
  Writer w(9);
  w.u8(slot->arena_type).u8(0).u32(slot->type).u16(kPortMagic).u8(1);
  return post(e, op::CMSG_BATTLEFIELD_PORT, w);
}

uint64_t Errands::bg_leave(uint32_t type, uint64_t now_ms) {
  const BgSlot* slot = bg_slot(type);
  Errand& e = begin(Errand::Kind::bg_leave, 0, slot ? slot->type : type, 0, now_ms);
  if (!slot) {
    e.note = "not queued for that";
    e.resolved_ms = now_ms;
    return e.id;
  }
  Writer w(9);
  if (slot->status == BgSlot::Status::in_progress) {
    w.u8(0).u8(0).u32(slot->type).u16(kPortMagic);
    return post(e, op::CMSG_LEAVE_BATTLEFIELD, w);
  }
  w.u8(slot->arena_type).u8(0).u32(slot->type).u16(kPortMagic).u8(0);
  return post(e, op::CMSG_BATTLEFIELD_PORT, w);
}

uint64_t Errands::spirit_queue(uint64_t npc, uint64_t now_ms) {
  Errand& e = begin(Errand::Kind::spirit_queue, npc, 0, 0, now_ms);
  Writer w(8);
  w.u64(npc);
  return post(e, op::CMSG_AREA_SPIRIT_HEALER_QUEUE, w);
}

void Errands::ask_scores() { send_(op::MSG_PVP_LOG_DATA, {}); }

int32_t Errands::world_state(uint32_t id, bool* known) const {
  auto it = world_states_.find(id);
  if (known) *known = it != world_states_.end();
  return it == world_states_.end() ? 0 : it->second;
}

bool Errands::handle_battlefield(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  switch (opcode) {
    case op::SMSG_BATTLEFIELD_STATUS: {
      uint32_t index = r.u32();
      if (!r.ok() || index >= bg_slots_.size()) return true;
      BgSlot s;
      if (r.remaining() == 8) {  // An emptied slot.
        if (r.u64() != 0) return true;
      } else {
        s.arena_type = r.u8();
        r.u8();
        s.type = r.u32();
        r.u16();
        s.min_level = r.u8(), r.u8();  // Level bracket.
        s.instance = r.u32();
        r.u8();          // Rated.
        uint32_t status = r.u32();
        switch (status) {
          case 1: s.status = BgSlot::Status::queued, s.average_wait_ms = r.u32(), s.time_ms = r.u32(); break;
          case 2: s.status = BgSlot::Status::invited, s.map = r.u32(), r.u64(), s.time_ms = r.u32(); break;
          case 3:
            s.status = BgSlot::Status::in_progress, s.map = r.u32(), r.u64();
            r.u32(), s.time_ms = r.u32();
            s.team = r.u8() ? 1 : 0;  // 1 alliance, 0 horde, as the server sends it.
            break;
          default: return true;  // 4 (leaving) carries nothing we keep.
        }
        if (!r.ok()) return true;
      }
      s.since_ms = now_ms;
      BgSlot old = bg_slots_[index];
      bg_slots_[index] = s;
      // What the slot now says settles what was asked of it.
      if (s.status == BgSlot::Status::queued || s.status == BgSlot::Status::invited)
        if (Errand* e = pending(Errand::Kind::bg_join, 0, s.type)) settle(*e, Errand::Stage::done, now_ms);
      if (s.status == BgSlot::Status::in_progress)
        if (Errand* e = pending(Errand::Kind::bg_enter, 0, s.type)) settle(*e, Errand::Stage::done, now_ms);
      if (s.status == BgSlot::Status::none && old.status != BgSlot::Status::none) {
        if (Errand* e = pending(Errand::Kind::bg_leave, 0, old.type)) settle(*e, Errand::Stage::done, now_ms);
        if (old.status == BgSlot::Status::in_progress) scores_ = {};
      }
      return true;
    }
    case op::SMSG_GROUP_JOINED_BATTLEGROUND: {
      int32_t result = static_cast<int32_t>(r.u32());
      if (!r.ok()) return true;
      Errand* e = pending(Errand::Kind::bg_join);
      if (e && result <= 0) {  // Positive is the battleground joined; the slot status settles that.
        e->code = static_cast<uint32_t>(-result);
        settle(*e, Errand::Stage::failed, now_ms);
      }
      return true;
    }
    case op::MSG_PVP_LOG_DATA: {
      if (r.u8() != 0) return true;  // Arena layout: not read.
      BgScores board;
      uint8_t ended = r.u8();
      if (ended == 1) board.ended = true, board.winner = r.u8();
      uint32_t count = r.u32();
      if (!r.ok() || ended > 1 || count > kMaxScores) return true;
      for (uint32_t i = 0; i < count; ++i) {
        BgScore p;
        p.guid = r.u64();
        p.killing_blows = r.u32(), p.honorable_kills = r.u32(), p.deaths = r.u32(), p.bonus_honor = r.u32();
        p.damage = r.u32(), p.healing = r.u32();
        uint32_t n = r.u32();
        if (!r.ok() || n > kMaxObjectives) return true;
        for (uint32_t j = 0; j < n; ++j) p.objectives.push_back(r.u32());
        board.players.push_back(std::move(p));
      }
      if (!r.ok()) return true;
      board.known = true;
      board.at_ms = now_ms;
      scores_ = std::move(board);
      return true;
    }
    case op::SMSG_INIT_WORLD_STATES: {
      r.u32(), r.u32(), r.u32();  // Map, zone, area.
      uint16_t count = r.u16();
      if (!r.ok() || r.remaining() < static_cast<size_t>(count) * 8) return true;
      world_states_.clear();
      for (uint16_t i = 0; i < count; ++i) {
        uint32_t id = r.u32();
        world_states_[id] = static_cast<int32_t>(r.u32());
      }
      return true;
    }
    case op::SMSG_UPDATE_WORLD_STATE: {
      uint32_t id = r.u32();
      int32_t value = static_cast<int32_t>(r.u32());
      if (r.ok()) {
        auto it = world_states_.find(id);
        if (it != world_states_.end() && it->second != value)
          ++world_state_changes_, world_state_changed_ms_ = Loop::clock_ms();
        world_states_[id] = value;
      }
      return true;
    }
    case op::SMSG_AREA_SPIRIT_HEALER_TIME: {
      uint64_t npc = r.u64();
      uint32_t ms = r.u32();
      if (!r.ok()) return true;
      spirit_raise_at_ms_ = now_ms + ms;
      if (Errand* e = pending(Errand::Kind::spirit_queue, npc)) settle(*e, Errand::Stage::done, now_ms);
      return true;
    }
    default:
      return false;
  }
}

}  // namespace wb
