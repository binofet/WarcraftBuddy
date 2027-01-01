#include "game/caster.h"

#include "base/log.h"
#include "net/opcodes.h"

namespace wb {
namespace {

constexpr size_t kKeep = 128;
constexpr uint64_t kAnswerTimeoutMs = 15000;
constexpr uint32_t kTargetItem = 0x10, kTargetUnit = 0x2, kTargetDestination = 0x40, kTargetObject = 0x800, kTargetTradeItem = 0x1000;
constexpr uint64_t kTradeSlotNotTraded = 6;

void write_packed(Writer& w, uint64_t guid) {
  uint8_t mask = 0, bytes[8];
  size_t n = 0;
  for (int i = 0; i < 8; ++i)
    if (auto b = static_cast<uint8_t>(guid >> (8 * i))) {
      mask = static_cast<uint8_t>(mask | (1u << i));
      bytes[n++] = b;
    }
  w.u8(mask).bytes({bytes, n});
}

}  // namespace

const char* stage_name(Press::Stage stage) {
  static const char* const names[] = {"not_sent", "sent", "started", "launched", "failed", "unknown"};
  return names[static_cast<int>(stage)];
}

const char* fail_reason_name(uint8_t reason) {
  switch (reason) {
    case 12: return "bad target";
    case 23: return "caster dead";
    case 40: return "interrupted";
    case 47: return "line of sight";
    case 51: return "moving";
    case 61: return "not in front";
    case 63: return "not known";
    case 67: return "not ready";
    case 76: return "no charges remain";
    case 84: return "no pet";
    case 85: return "not enough power";
    case 97: return "out of range";
    default: return "";
  }
}

void Caster::reset(uint64_t now_ms) {
  for (Press& p : presses_)
    if (p.pending()) {
      p.note = "connection ended before the server answered";
      resolve(p, Press::Stage::unknown, now_ms);
    }
  known_.clear();
  cooldown_until_.clear();
}

void Caster::resolve(Press& press, Press::Stage stage, uint64_t now_ms) {
  press.stage = stage;
  press.resolved_ms = now_ms;
}

void Caster::settle(Press& press, Press::Stage stage, uint64_t now_ms) {
  if (press.ambiguous_wire) {
    press.note = "the server's reply could belong to an earlier unanswered press with the same wire identity";
    press.fail_reason = 0;
    press.interrupted = false;
    resolve(press, Press::Stage::unknown, now_ms);
    return;
  }
  resolve(press, stage, now_ms);
}

// History is bounded; an unanswered press is never dropped to make room.
// Unanswered presses are themselves bounded by the 255 wire identities.
void Caster::trim() {
  size_t answered = 0;
  for (const Press& p : presses_) answered += !p.pending();
  for (auto it = presses_.begin(); answered > kKeep && it != presses_.end();) {
    if (it->pending()) {
      ++it;
    } else {
      it = presses_.erase(it);
      --answered;
    }
  }
}

void Caster::expire(uint64_t now_ms) {
  for (Press& p : presses_) {
    if (!p.pending()) continue;
    uint64_t allowed = kAnswerTimeoutMs + (p.stage == Press::Stage::started ? p.cast_time_ms : 0);
    if (now_ms - p.pressed_ms > allowed) {
      p.note = p.target.trade_slot ? "held by the server until both sides accept the trade" : "no answer from the server";
      resolve(p, Press::Stage::unknown, now_ms);
    }
  }
}

uint64_t Caster::press(uint32_t spell, const SpellTarget& target, uint64_t now_ms, uint32_t tag) {
  return press_any(spell, target, now_ms, tag, 0, 0, 0);
}

uint64_t Caster::press_item(uint8_t bag, uint8_t slot, uint64_t item, uint32_t spell, uint64_t now_ms,
                            uint32_t tag, const SpellTarget& target) {
  return press_any(spell, target, now_ms, tag, item, bag, slot);
}

bool Caster::fail_item(uint64_t item, uint8_t code, uint64_t now_ms) {
  for (Press& p : presses_)
    if (p.pending() && p.item == item) {
      p.item_error = code;
      p.note = "the server refused the item";
      settle(p, Press::Stage::failed, now_ms);
      return true;
    }
  return false;
}

uint64_t Caster::press_any(uint32_t spell, const SpellTarget& target, uint64_t now_ms, uint32_t tag,
                           uint64_t item, uint8_t bag, uint8_t slot) {
  expire(now_ms);
  Press p;
  p.item = item;
  p.id = next_id_++;
  p.spell = spell;
  if (stance && target.unit) stance(target.unit, &p.facing, &p.angle, &p.yards);
  p.tag = tag;
  p.target = target;
  p.pressed_ms = now_ms;
  // The wire identity is one byte. When it wraps onto a press that is still
  // unanswered, that older press can no longer be told apart: say so rather
  // than let it inherit the newer one's result.
  next_wire_ = static_cast<uint8_t>(next_wire_ == 255 ? 1 : next_wire_ + 1);
  p.wire_id = next_wire_;
  for (Press& old : presses_)
    if (old.pending() && old.wire_id == p.wire_id) {
      old.note = "wire identity reused before the server answered";
      resolve(old, Press::Stage::unknown, now_ms);
      if (old.spell == spell) p.ambiguous_wire = true;
    }

  Writer w(40);
  if (item) w.u8(bag).u8(slot).u8(p.wire_id).u32(spell).u64(item).u32(0).u8(0);
  else w.u8(p.wire_id).u32(spell).u8(0);
  // A guid in the item range is an item we hold (a weapon to imbue or poison).
  bool at_item = (target.unit >> 48) == 0x4000;
  uint32_t mask = (target.trade_slot ? kTargetTradeItem : at_item ? kTargetItem : target.unit ? kTargetUnit : target.object ? kTargetObject : 0) |
                  (target.has_destination ? kTargetDestination : 0);
  w.u32(mask);
  if (target.trade_slot) write_packed(w, kTradeSlotNotTraded);   // The slot's number stands where the guid would.
  else if (target.unit) write_packed(w, target.unit);
  else if (target.object) write_packed(w, target.object);
  if (target.has_destination) {
    w.u8(0);  // Not on a transport.
    w.f32(target.destination.x).f32(target.destination.y).f32(target.destination.z);
  }
  p.stage = send_(item ? op::CMSG_USE_ITEM : op::CMSG_CAST_SPELL, w) ? Press::Stage::sent : Press::Stage::not_sent;
  if (p.stage == Press::Stage::not_sent) {
    p.note = "no connection";
    p.resolved_ms = now_ms;
  }
  presses_.push_back(p);
  trim();
  return p.id;
}

bool Caster::cancel(uint32_t spell) {
  Writer w(5);
  w.u8(0).u32(spell);
  return send_(op::CMSG_CANCEL_CAST, w);
}

const Press* Caster::find(uint64_t id) const {
  for (const Press& p : presses_)
    if (p.id == id) return &p;
  return nullptr;
}

// The unanswered press carrying this wire identity and spell. No match means
// the result belongs to something we did not press (an item, a proc, a pet)
// or to a press already settled.
Press* Caster::by_wire(uint8_t wire_id, uint32_t spell) {
  for (auto it = presses_.rbegin(); it != presses_.rend(); ++it)
    if (it->pending() && it->wire_id == wire_id) {
      if (it->spell == spell) return &*it;
      // An item pressed before its spell was known: the server names it now.
      if (it->item && !it->spell) {
        it->spell = spell;
        return &*it;
      }
    }
  return nullptr;
}

uint64_t Caster::cooldown_left(uint32_t spell, uint64_t now_ms) const {
  auto it = cooldown_until_.find(spell);
  return it == cooldown_until_.end() || it->second <= now_ms ? 0 : it->second - now_ms;
}

bool Caster::handle(uint16_t opcode, ByteView body, uint64_t now_ms) {
  Reader r(body);
  switch (opcode) {
    case op::SMSG_INITIAL_SPELLS: {
      r.u8();
      uint16_t count = r.u16();
      // The server also uses this packet with no spells in it to send a cooldown (seen as 21
      // bytes after Will of the Forsaken, 21 Dec 2026): that is not a new, empty book.
      if (count > 0) known_.clear();
      for (uint16_t i = 0; i < count && r.ok(); ++i) {
        uint32_t spell = r.u32();
        r.u16();
        if (r.ok()) known_.insert(spell);
      }
      uint16_t cooldowns = r.u16();
      for (uint16_t i = 0; i < cooldowns && r.ok(); ++i) {
        uint32_t spell = r.u32();
        r.u16();  // Item.
        r.u16();  // Category.
        uint32_t own = r.u32(), category = r.u32();
        if (r.ok()) cooldown_until_[spell] = now_ms + (own > category ? own : category);
      }
      return true;
    }
    case op::SMSG_LEARNED_SPELL:
      if (uint32_t spell = r.u32(); r.ok()) known_.insert(spell);
      return true;
    case op::SMSG_REMOVED_SPELL:
      if (uint32_t spell = r.u32(); r.ok()) known_.erase(spell);
      return true;
    case op::SMSG_SUPERCEDED_SPELL: {
      uint32_t old_spell = r.u32(), new_spell = r.u32();
      if (r.ok()) {
        known_.erase(old_spell);
        known_.insert(new_spell);
        ++replaced_;
      }
      return true;
    }
    case op::SMSG_CLEAR_COOLDOWN: {   // A reset (Cold Snap, Readiness, a proc): spell, then whose.
      uint32_t spell = r.u32();
      uint64_t guid = r.u64();
      if (r.ok() && guid == self_) cooldown_until_.erase(spell);
      return true;
    }
    case op::SMSG_SPELL_COOLDOWN: {
      uint64_t guid = r.u64();
      r.u8();
      while (r.remaining() >= 8) {
        uint32_t spell = r.u32(), ms = r.u32();
        if (guid == self_) cooldown_until_[spell] = now_ms + ms;
      }
      return true;
    }
    case op::SMSG_CAST_FAILED: {
      uint8_t wire_id = r.u8();
      uint32_t spell = r.u32();
      uint8_t reason = r.u8();
      if (!r.ok()) return true;
      if (Press* p = by_wire(wire_id, spell)) {
        p->fail_reason = reason;
          if (stance && p->target.unit) stance(p->target.unit, &p->fail_facing, &p->fail_angle, &p->fail_yards);
        p->interrupted = p->stage == Press::Stage::started;
        settle(*p, Press::Stage::failed, now_ms);
      }
      world_.end_cast(self_, spell, wire_id, false, now_ms);
      return true;
    }
    case op::SMSG_SPELL_START:
    case op::SMSG_SPELL_GO: {
      r.packed_guid();  // Item or unit the spell came from.
      uint64_t caster = r.packed_guid();
      uint8_t wire_id = r.u8();
      uint32_t spell = r.u32();
      r.u32();  // Cast flags.
      uint32_t time = r.u32();
      if (!r.ok()) return true;
      if (opcode == op::SMSG_SPELL_START) {
        world_.begin_cast(caster, spell, wire_id, time, now_ms);
        if (caster == self_)
          if (Press* p = by_wire(wire_id, spell); p && p->stage == Press::Stage::sent) {
            p->stage = Press::Stage::started;
            p->cast_time_ms = time;
          }
        return true;
      }
      uint8_t hits = r.u8();
      r.skip(static_cast<size_t>(hits) * 8);
      uint8_t misses = r.u8();
      uint8_t miss_kind = 0;
      for (uint8_t i = 0; i < misses && r.ok(); ++i) {
        r.skip(8);
        uint8_t kind = r.u8();
        if (kind == 11) r.u8();  // A reflected spell carries how the reflection itself went.
        if (!miss_kind) miss_kind = kind;
      }
      if (!r.ok()) return true;  // Truncated: nothing is concluded from it.
      world_.end_cast(caster, spell, wire_id, true, now_ms);
      if (caster == self_)
        if (Press* p = by_wire(wire_id, spell)) {
          p->hits = hits;
          p->misses = misses;
          p->miss_kind = miss_kind;
          settle(*p, Press::Stage::launched, now_ms);
          ++launches_[p->spell];
          if (uint32_t ms = data_cooldown_ms ? data_cooldown_ms(p->spell) : 0) {
            uint64_t& until = cooldown_until_[p->spell];
            if (until < now_ms + ms) until = now_ms + ms;
          }
        }
      return true;
    }
    case op::SMSG_SPELL_FAILURE:
    case op::SMSG_SPELL_FAILED_OTHER: {
      uint64_t caster = r.packed_guid();
      uint8_t wire_id = r.u8();
      uint32_t spell = r.u32();
      uint8_t reason = r.u8();
      if (!r.ok()) return true;
      world_.end_cast(caster, spell, wire_id, false, now_ms);
      if (caster == self_ && opcode == op::SMSG_SPELL_FAILURE)
        if (Press* p = by_wire(wire_id, spell)) {
          p->fail_reason = reason;
          if (stance && p->target.unit) stance(p->target.unit, &p->fail_facing, &p->fail_angle, &p->fail_yards);
          p->interrupted = p->stage == Press::Stage::started;
          settle(*p, Press::Stage::failed, now_ms);
        }
      return true;
    }
    case op::MSG_CHANNEL_START: {  // 0x139: packed guid of the one channeling, the spell,
      // and the milliseconds it runs for (-1: no end was given).
      uint64_t caster = r.packed_guid();
      uint32_t spell = r.u32();
      uint32_t duration = r.u32();
      if (!r.ok()) return channel_cut(opcode, body);
      world_.begin_channel(caster, spell, duration, now_ms);
      return true;
    }
    case op::MSG_CHANNEL_UPDATE: {  // 0x13a: packed guid and a time; 0 says the channel
      // has ended. Any other number is the milliseconds it has left.
      uint64_t caster = r.packed_guid();
      uint32_t time = r.u32();
      if (!r.ok()) return channel_cut(opcode, body);
      world_.channel_update(caster, time, now_ms);
      return true;
    }
    case op::SMSG_TOTEM_CREATED: {  // 0x413: the slot a totem stands in, its guid (plain, not
      // packed), the milliseconds it lasts (-1: no end was given) and the spell that placed it.
      // The server sends this only for our own totems, so every one of them is ours.
      uint8_t slot = r.u8();
      uint64_t guid = r.u64();
      uint32_t duration = r.u32();
      uint32_t spell = r.u32();
      if (!r.ok()) return totem_cut(opcode, body);
      world_.begin_totem(slot, guid, spell, duration, now_ms);
      return true;
    }
    default:
      return false;
  }
}

bool Caster::channel_cut(uint32_t opcode, ByteView body) {
  if (!channel_cut_warned_) {
    channel_cut_warned_ = true;
    WB_WARN("caster", "cut-off channel message (opcode 0x%x, %zu bytes): nothing concluded from it",
            opcode, body.size());
  }
  return true;
}

bool Caster::totem_cut(uint32_t opcode, ByteView body) {
  if (!totem_cut_warned_) {
    totem_cut_warned_ = true;
    WB_WARN("caster", "cut-off totem message (opcode 0x%x, %zu bytes): nothing concluded from it",
            opcode, body.size());
  }
  return true;
}

}  // namespace wb
