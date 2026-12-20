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
  uint64_t leader = 0;
  std::vector<PartyMember> members;  // Everyone but this character.
  std::string invite_from;           // A pending invitation, or empty.

  void clear() {
    in_group = false;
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
  // SMSG_PARTY_MEMBER_STATS and its _FULL variant.
  bool apply_member_stats(ByteView body, bool full);
  // SMSG_GROUP_INVITE.
  bool apply_invite(ByteView body);
};

}  // namespace wb
