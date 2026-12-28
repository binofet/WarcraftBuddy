// The group this character is in, as the server describes it.
#pragma once
#include <string>
#include <vector>

#include "base/bytes.h"

namespace wb {

struct PartyMember {
  uint64_t guid = 0;
  std::string name;
  bool online = false;
  uint8_t subgroup = 0;   // 0-7 in a raid.
  uint8_t flags = 0;      // 1 assistant, 2 main tank, 4 main assist.
  uint16_t zone = 0;      // From member stats: the area id, 0 until sent.
  // From SMSG_PARTY_MEMBER_STATS, which the server sends for members too far
  // away to be in view. Members in view are read from the world model.
  bool has_stats = false, has_position = false;
  uint32_t health = 0, max_health = 0, power = 0, max_power = 0;
  uint8_t power_type = 0;
  uint16_t level = 0;
  float x = 0, y = 0;  // No height: the server sends map coordinates only.
};

struct Party {
  bool in_group = false;
  bool raid = false;       // More than five can join, in subgroups.
  uint8_t subgroup = 0;    // Our own.
  uint8_t loot_method = 0; // 0 free for all, 1 round robin, 2 master, 3 group, 4 need before greed.
  uint64_t master_looter = 0;
  uint64_t leader = 0;
  std::vector<PartyMember> members;  // Everyone but this character.
  std::string invite_from;           // A pending invitation, or empty.

  void clear() {
    in_group = false;
    raid = false;
    subgroup = 0;
    loot_method = 0;
    master_looter = 0;
    leader = 0;
    members.clear();
  }
  const PartyMember* find(uint64_t guid) const {
    for (const PartyMember& m : members)
      if (m.guid == guid) return &m;
    return nullptr;
  }
  // SMSG_GROUP_LIST. A malformed packet changes nothing.
  bool apply_group_list(ByteView body);
  // Whom such a message is about, and what it says of them laid over `m`. False: malformed.
  static bool read_member_stats(ByteView body, bool full, uint64_t* guid, PartyMember* m);
  // SMSG_PARTY_MEMBER_STATS and its _FULL variant.
  bool apply_member_stats(ByteView body, bool full);
  // SMSG_GROUP_INVITE.
  bool apply_invite(ByteView body);
};

}  // namespace wb
