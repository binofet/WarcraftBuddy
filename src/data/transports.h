// Where a scheduled transport (a boat or zeppelin: game object type 15) is at
// each moment of its loop, worked out from the client's TaxiPathNode.dbc the
// way AzerothCore's TransportMgr::GeneratePath and MotionTransport::Update do,
// so a character can tell when one is waiting at a dock. The templates (which
// path, how fast) come from a prebuilt index of public world data
// (tools/transports.py). Reference data: the realm says where in the loop a
// transport is, this says what that time means.
#pragma once
#include <cstdint>
#include <string>
#include <vector>

#include "game/world.h"

namespace wb {

// The part of a type-15 game object template that shapes its path.
struct TransportTemplate {
  uint32_t entry = 0;
  uint32_t taxi_path = 0;    // data0
  uint32_t move_speed = 0;   // data1, yards a second
  uint32_t accel_rate = 0;   // data2, yards a second squared
  bool can_be_stopped = false;   // data8: a script may hold it, so its clock is not a schedule
  std::string name;
};

// A wait in the loop. The transport rests at `pos` from arrive_ms until depart_ms.
struct TransportStop {
  uint32_t map = 0;
  Vec3 pos;
  float orientation = 0;
  uint32_t arrive_ms = 0, depart_ms = 0;
};

class TransportPath {
 public:
  TransportTemplate tmpl;
  uint32_t period_ms = 0;        // the loop's length; path time wraps here
  bool changes_map = false;      // it visits more than one map
  std::vector<uint32_t> maps;    // each map visited, ascending
  std::vector<TransportStop> stops;   // in path order

  // Where it is at `path_ms` (taken modulo the period). `moving` is false
  // while it waits at a stop or has no path to move on.
  Vec3 at(uint32_t path_ms, uint32_t* map = nullptr, float* orientation = nullptr, bool* moving = nullptr) const;

 private:
  friend class Transports;
  // One kept path node, with the times the server derives for it.
  struct Frame {
    uint32_t map = 0;
    Vec3 pos;
    uint32_t delay_s = 0;
    bool stop = false;         // the node's flag says wait here
    bool teleport = false;     // the next frame is reached by a jump, not by sailing
    uint32_t spline = 0;       // where this frame's spline starts in points_
    uint32_t index = 0;        // this frame's point within that spline; 0 when it has none
    float initial_orientation = 0;
    float dist_since_stop = -1, dist_until_stop = -1, dist_from_prev = -1, next_dist_from_prev = 0;
    float time_from = 0, time_to = 0;
    uint32_t arrive_ms = 0, depart_ms = 0, next_arrive_ms = 0;
  };
  std::vector<Frame> frames_;
  std::vector<Vec3> points_;   // every segment's spline points, end to end
  float accel_time_ = 0, accel_dist_ = 0;

  Vec3 rest(size_t frame, uint32_t* map, float* orientation) const;
  bool in_spline(const Frame& f) const;
};

// A lift or tram (game object type 11): the client's TransportAnimation.dbc moves it about the
// place where it stands in the world, over and over.
struct LiftPath {
  struct Frame { uint32_t ms = 0; Vec3 offset; };
  uint32_t entry = 0, period_ms = 0;
  std::vector<Frame> frames;                 // by time, the first at 0
  std::vector<TransportStop> stops;          // `pos` is an offset too; where it rests a second or more
  Vec3 at(uint32_t path_ms, bool* moving = nullptr) const;   // the offset, path_ms modulo the period
};

class Transports {
 public:
  // WB_DBC_DIR for the client files; WB_TRANSPORTS, else
  // ~/.local/share/wb/transports.bin, for the templates. Null if either is absent.
  static const Transports* get();

  // Reads TaxiPathNode.dbc from `dbc_dir`, then builds a path for every
  // template in the index at `index_path`. False if either cannot be read.
  bool load(const std::string& dbc_dir, const std::string& index_path);
  // The two halves of load(), for a caller that has templates of its own.
  bool load_nodes(const std::string& dbc_dir);
  // Builds the path for one template. False when the server would not run it:
  // no such taxi path, a gap in it, or no speed or acceleration.
  bool add(const TransportTemplate& tmpl);

  // Reads TransportAnimation.dbc. False when it is absent or malformed: then no lifts, nothing else lost.
  bool load_lifts(const std::string& dbc_dir);
  const LiftPath* lift(uint32_t entry) const;

  const TransportPath* path(uint32_t entry) const;
  // The first transport whose name contains `text`, or null.
  const TransportPath* named(const std::string& text) const;
  const std::vector<TransportPath>& all() const { return paths_; }

  // Where transport `entry` is at `path_ms` into its loop. An unknown entry
  // gives the origin and map 0xffffffff.
  Vec3 position_at(uint32_t entry, uint32_t path_ms, uint32_t* map = nullptr, float* orientation = nullptr) const;

 private:
  struct Node {
    uint32_t path, index, map;
    Vec3 pos;
    uint32_t flags, delay_s;
  };
  std::vector<Node> nodes_;           // sorted by path, then index
  std::vector<TransportPath> paths_;  // sorted by entry
  std::vector<LiftPath> lifts_;       // sorted by entry
};

// A passenger's place in the world from its offset on a transport, and back:
// the offset is turned by the transport's facing and moved to its position.
// `orientation`, when given, is converted the same way.
Vec3 to_world(const Vec3& transport_pos, float transport_orientation, const Vec3& offset, float* orientation = nullptr);
Vec3 to_offset(const Vec3& transport_pos, float transport_orientation, const Vec3& world, float* orientation = nullptr);

}  // namespace wb
