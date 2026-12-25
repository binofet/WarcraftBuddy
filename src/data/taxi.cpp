#include "data/taxi.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <queue>
#include <unordered_map>

namespace wb {
namespace {

bool read_file(const std::string& path, std::vector<uint8_t>* out) {
  FILE* f = fopen(path.c_str(), "rbe");
  if (!f) return false;
  uint8_t buffer[65536];
  size_t n;
  while ((n = fread(buffer, 1, sizeof buffer, f)) > 0) out->insert(out->end(), buffer, buffer + n);
  bool ok = !ferror(f);
  fclose(f);
  return ok;
}
uint32_t u32_at(const uint8_t* record, uint32_t field) {
  uint32_t v;
  memcpy(&v, record + size_t{field} * 4, 4);
  return v;
}
float f32_at(const uint8_t* record, uint32_t field) {
  float v;
  memcpy(&v, record + size_t{field} * 4, 4);
  return v;
}

// A WDBC file's records and string block, or false when its shape is not the one expected.
struct Table {
  std::vector<uint8_t> file;
  uint32_t records = 0, record_size = 0, string_size = 0;
  bool open(const std::string& path, uint32_t fields) {
    if (!read_file(path, &file) || file.size() < 20 || memcmp(file.data(), "WDBC", 4) != 0) return false;
    records = u32_at(file.data(), 1);
    record_size = u32_at(file.data(), 3);
    string_size = u32_at(file.data(), 4);
    return u32_at(file.data(), 2) == fields && record_size == fields * 4 &&
           20 + uint64_t{records} * record_size + string_size == file.size();
  }
  const uint8_t* record(uint32_t i) const { return file.data() + 20 + size_t{i} * record_size; }
  std::string text(uint32_t offset) const {
    if (offset >= string_size) return {};
    const char* s = reinterpret_cast<const char*>(file.data()) + 20 + size_t{records} * record_size + offset;
    return std::string(s, strnlen(s, string_size - offset));
  }
};

}  // namespace

// TaxiNodes.dbc, 3.3.5a (build 12340): id, map, x, y, z, name in 16 languages and their flags,
// the Horde's mount, the Alliance's mount. TaxiPath.dbc: id, from, to, price.
bool Taxi::load(const std::string& dbc_dir) {
  Table nodes, paths;
  if (dbc_dir.empty() || !nodes.open(dbc_dir + "/TaxiNodes.dbc", 24) || !paths.open(dbc_dir + "/TaxiPath.dbc", 4)) return false;
  nodes_.clear();
  legs_.clear();
  for (uint32_t i = 0; i < nodes.records; ++i) {
    const uint8_t* r = nodes.record(i);
    TaxiNode n;
    n.id = u32_at(r, 0), n.map = u32_at(r, 1);
    n.pos = {f32_at(r, 2), f32_at(r, 3), f32_at(r, 4)};
    n.name = nodes.text(u32_at(r, 5));
    n.horde_mount = u32_at(r, 22), n.alliance_mount = u32_at(r, 23);
    nodes_.push_back(std::move(n));
  }
  for (uint32_t i = 0; i < paths.records; ++i) {
    const uint8_t* r = paths.record(i);
    if (u32_at(r, 1) && u32_at(r, 2)) legs_.push_back({u32_at(r, 1), u32_at(r, 2), u32_at(r, 3)});
  }
  return true;
}

const Taxi* Taxi::get() {
  static Taxi taxi;
  static const bool loaded = [] {
    const char* dbc = getenv("WB_DBC_DIR");
    return dbc && taxi.load(dbc);
  }();
  return loaded ? &taxi : nullptr;
}

const TaxiNode* Taxi::node(uint32_t id) const {
  for (const TaxiNode& n : nodes_)
    if (n.id == id) return &n;
  return nullptr;
}

// Cheapest by price, then by legs: the server charges each leg, and the map a
// player sees offers the same.
std::vector<uint32_t> Taxi::route(uint32_t from, uint32_t to, const std::vector<uint32_t>& known, uint32_t* cost) const {
  if (cost) *cost = 0;
  if (from == to || !from || !to || !in_mask(known, to)) return {};
  struct Best { uint64_t cost; uint32_t legs, prev; };
  std::unordered_map<uint32_t, Best> best;
  using Item = std::pair<std::pair<uint64_t, uint32_t>, uint32_t>;   // (cost, legs), node
  std::priority_queue<Item, std::vector<Item>, std::greater<Item>> open;
  best[from] = {0, 0, 0};
  open.push({{0, 0}, from});
  while (!open.empty()) {
    auto [key, at] = open.top();
    open.pop();
    const Best b = best[at];
    if (key.first != b.cost || key.second != b.legs) continue;
    if (at == to) break;
    for (const Leg& leg : legs_) {
      if (leg.from != at || !in_mask(known, leg.to)) continue;
      uint64_t c = b.cost + leg.price;
      auto it = best.find(leg.to);
      if (it != best.end() && (it->second.cost < c || (it->second.cost == c && it->second.legs <= b.legs + 1))) continue;
      best[leg.to] = {c, b.legs + 1, at};
      open.push({{c, b.legs + 1}, leg.to});
    }
  }
  auto end = best.find(to);
  if (end == best.end()) return {};
  std::vector<uint32_t> out;
  for (uint32_t at = to; at; at = best[at].prev) out.push_back(at);
  std::reverse(out.begin(), out.end());
  if (cost) *cost = static_cast<uint32_t>(std::min<uint64_t>(end->second.cost, 0xffffffffu));
  return out;
}

}  // namespace wb
