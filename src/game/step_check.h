// Does the server still take our steps? It says nothing when it drops one, so it has to be asked.
#pragma once
#include <cstdint>

#include "game/world.h"

namespace wb {

// A server that holds our body rooted while we believe it free drops every movement message and tells nobody:
// one of ours walked seven and a half hours and a sea crossing in its own head (27 Dec 2026). Asked for a party
// member's state by our own guid, the server answers with the place it has us at, in whole yards. That answer
// comes after every message we sent before the question, so it is held against the last place we told.
class StepCheck {
 public:
  enum class Is { fine, unheard, still_unheard, heard_again };

  // The question goes out now; `told` is the last place we told the server.
  void ask(const Vec3& told) { asked_ = true, ax_ = whole(told.x), ay_ = whole(told.y); }
  // The server moved us: an answer on its way is about the place before.
  void moved() { asked_ = false, differed_ = false; }

  // Unheard: two answers running it had us at one and the same place, and we had told it two others.
  // One answer that differs proves nothing: the server may be carrying us.
  Is answer(int x, int y, uint64_t now) {
    if (!asked_) return Is::fine;
    asked_ = false;
    if (x == ax_ && y == ay_) {
      differed_ = false;
      // At the very place it held us at, we may only be standing where a new login put us.
      if (!since_ms_ || (x == x_ && y == y_)) return Is::fine;
      since_ms_ = 0;
      return Is::heard_again;
    }
    if (!differed_ || x != x_ || y != y_) {
      differed_ = true, x_ = x, y_ = y, tx_ = ax_, ty_ = ay_, first_ms_ = now;
      return Is::fine;
    }
    if (ax_ == tx_ && ay_ == ty_) return Is::fine;   // We stood as well.
    if (since_ms_) return Is::still_unheard;
    since_ms_ = first_ms_;
    return Is::unheard;
  }

  uint64_t since_ms() const { return since_ms_; }   // The first answer that differed; 0 when we are heard.
  int x() const { return x_; }                      // Where the server has us.
  int y() const { return y_; }

 private:
  static int whole(float v) { return static_cast<int16_t>(static_cast<int>(v)); }   // As the server cuts it.
  bool asked_ = false, differed_ = false;
  int ax_ = 0, ay_ = 0, tx_ = 0, ty_ = 0, x_ = 0, y_ = 0;
  uint64_t first_ms_ = 0, since_ms_ = 0;
};

}  // namespace wb
