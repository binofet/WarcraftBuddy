// Names the server hands out on request: creatures and items.
//
// One cache per process, shared by every character in it. A name nobody has
// yet is requested once, by whichever character first needs it.
#pragma once
#include <string>
#include <unordered_map>
#include <vector>

#include "base/bytes.h"

namespace wb {

struct CreatureName {
  std::string name, subname;
  uint32_t type = 0, family = 0, rank = 0;  // Beast, humanoid...; pet family; elite, boss...
};
struct ItemName {
  std::string name;
  uint32_t item_class = 0, subclass = 0, quality = 0;
};

class Names {
 public:
  static Names& get();

  // Null when not known yet; the entry is then marked wanted.
  const CreatureName* creature(uint32_t entry);
  const ItemName* item(uint32_t entry);
  // Entries wanted and not yet requested by anyone, up to `max`; they are
  // marked requested.
  std::vector<uint32_t> take_wanted_creatures(size_t max);
  std::vector<uint32_t> take_wanted_items(size_t max);

  // SMSG_CREATURE_QUERY_RESPONSE and SMSG_ITEM_QUERY_SINGLE_RESPONSE.
  bool apply_creature(ByteView body);
  bool apply_item(ByteView body);
  size_t creatures_known() const { return creatures_.size(); }
  size_t items_known() const { return items_.size(); }

 private:
  // An entry with no value yet: 1 wanted, 2 requested, 3 the server has none.
  std::unordered_map<uint32_t, CreatureName> creatures_;
  std::unordered_map<uint32_t, ItemName> items_;
  std::unordered_map<uint32_t, uint8_t> creature_state_, item_state_;
};

}  // namespace wb
