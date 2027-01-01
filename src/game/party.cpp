#include "game/party.h"

namespace wb {

bool Party::apply_group_list(ByteView body) {
  Reader r(body);
  uint8_t type = r.u8();
  uint8_t own_subgroup = r.u8();
  r.u8();  // Our flags.
  r.u8();  // Our roles.
  if (type & 0x08) r.skip(5);  // Dungeon-finder state.
  r.u64();  // Group guid.
  r.u32();  // Update counter.
  uint32_t count = r.u32();
  if (!r.ok() || count > 40) return false;
  std::vector<PartyMember> next;
  for (uint32_t i = 0; i < count; ++i) {
    PartyMember m;
    m.name = std::string(r.cstr());
    m.guid = r.u64();
    m.online = r.u8() & 1;
    uint8_t subgroup = r.u8();
    uint8_t flags = r.u8();
    r.u8();  // Roles.
    if (!r.ok() || !m.guid) return false;
    if (const PartyMember* old = find(m.guid)) {  // Keep what we knew of them.
      bool online = m.online;
      std::string name = std::move(m.name);
      m = *old;
      m.online = online;
      m.name = std::move(name);
    }
    m.subgroup = subgroup;
    m.flags = flags;
    next.push_back(std::move(m));
  }
  uint64_t new_leader = r.u64();
  uint8_t method = 0;
  uint64_t master = 0;
  if (count) {
    method = r.u8();
    master = r.u64();
    r.skip(1 + 1 + 1 + 1);  // Loot threshold and difficulties.
  }
  if (!r.ok()) return false;
  raid = count && (type & 0x02);
  subgroup = own_subgroup;
  loot_method = method;
  master_looter = master;
  members = std::move(next);
  leader = count ? new_leader : 0;
  in_group = count != 0;
  invite_from.clear();
  return true;
}

bool Party::apply_member_stats(ByteView body, bool full) {
  Reader r(body);
  if (full) r.u8();
  uint64_t guid = r.packed_guid();
  PartyMember scratch;
  PartyMember* m = &scratch;
  for (PartyMember& candidate : members)
    if (candidate.guid == guid) m = &candidate;
  return read_member_stats(body, full, &guid, m);
}

bool Party::read_member_stats(ByteView body, bool full, uint64_t* guid, PartyMember* m) {
  Reader r(body);
  if (full) r.u8();
  *guid = r.packed_guid();
  uint32_t mask = r.u32();
  PartyMember next = *m;
  if (mask & 0x001) next.online = r.u16() & 1;
  if (mask & 0x002) next.health = r.u32();
  if (mask & 0x004) next.max_health = r.u32();
  if (mask & 0x008) next.power_type = r.u8();
  if (mask & 0x010) next.power = r.u16();
  if (mask & 0x020) next.max_power = r.u16();
  if (mask & 0x040) next.level = r.u16();
  if (mask & 0x080) next.zone = r.u16();
  if (mask & 0x100) {
    next.x = static_cast<float>(static_cast<int16_t>(r.u16()));
    next.y = static_cast<float>(static_cast<int16_t>(r.u16()));
    next.has_position = true;
  }
  // Auras and pet state follow; nothing after this point is needed here.
  if (!r.ok()) return false;
  next.has_stats = true;
  *m = std::move(next);
  return true;
}

bool Party::apply_invite(ByteView body) {
  Reader r(body);
  r.u8();  // 1 when it can be accepted.
  std::string name(r.cstr());
  if (!r.ok() || name.empty()) return false;
  invite_from = std::move(name);
  return true;
}

}  // namespace wb
