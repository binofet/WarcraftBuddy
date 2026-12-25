// Flight paths: the nodes (flight masters' places) and the priced legs between
// them, from the client's TaxiNodes.dbc and TaxiPath.dbc, and the cheapest way
// from one node to another over nodes a character knows.
#pragma once
#include <cstdint>
#include <string>
#include <vector>

#include "game/world.h"

namespace wb {

struct TaxiNode {
  uint32_t id = 0, map = 0;
  Vec3 pos;
  std::string name;
  uint32_t horde_mount = 0, alliance_mount = 0;   // a side flies from here when its mount is set
};

class Taxi {
 public:
  // WB_DBC_DIR for the client files. Null if they are absent.
  static const Taxi* get();
  bool load(const std::string& dbc_dir);

  const std::vector<TaxiNode>& nodes() const { return nodes_; }
  const TaxiNode* node(uint32_t id) const;
  // The nodes to pass, first `from` and last `to`, and the copper it costs
  // before any discount; empty when there is none. `known` is the server's
  // mask of nodes learned (bit id-1); every node of the way but the first
  // must be in it.
  std::vector<uint32_t> route(uint32_t from, uint32_t to, const std::vector<uint32_t>& known, uint32_t* cost = nullptr) const;
  static bool in_mask(const std::vector<uint32_t>& mask, uint32_t id) {
    return id >= 1 && (id - 1) / 32 < mask.size() && ((mask[(id - 1) / 32] >> ((id - 1) % 32)) & 1u);
  }
  // For tests: a leg added by hand.
  void add_node(TaxiNode n) { nodes_.push_back(std::move(n)); }
  void add_leg(uint32_t from, uint32_t to, uint32_t price) { legs_.push_back({from, to, price}); }

 private:
  struct Leg { uint32_t from, to, price; };
  std::vector<TaxiNode> nodes_;
  std::vector<Leg> legs_;
};

}  // namespace wb
