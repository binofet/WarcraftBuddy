// Activity counters for spectator discovery: a director choosing among
// hundreds of possible cameras asks each character for a few numbers instead
// of subscribing to its full stream. The counters only ever grow, so a
// consumer polls and takes differences; nothing is encoded or allocated
// between polls, and no brain has to be running.
#pragma once
#include <cstdint>
#include <unordered_set>

#include "game/world.h"

namespace wb {

struct Activity {
  uint64_t combat_events = 0;         // Damage or healing this character dealt or took.
  uint64_t damage_done = 0, damage_taken = 0, healing_done = 0, healing_taken = 0;
  uint64_t deaths = 0;                // This character's own.
  uint64_t seen_combat_events = 0;    // Everything in view, whoever it involved.
  uint64_t seen_damage = 0, seen_healing = 0;
  uint64_t seen_deaths = 0, seen_player_deaths = 0;
  uint64_t casts_started = 0;         // In view.
  uint64_t last_combat_ms = 0, last_seen_combat_ms = 0, last_death_ms = 0, last_seen_death_ms = 0;
};

// Sits between the world model and its listener, counting as events pass.
class ActivityTee final : public WorldListener {
 public:
  explicit ActivityTee(WorldListener* next) : next_(next) {}
  void set_self(uint64_t guid) { self_ = guid; }
  void set_next(WorldListener* next) { next_ = next; }
  const Activity& activity() const { return a_; }

  void on_create(const Entity& e, uint64_t now) override {
    if (e.dead()) dead_.insert(e.guid);
    next_->on_create(e, now);
  }
  void on_values(const Entity& e, const std::vector<uint16_t>& changed, uint64_t now) override {
    if (e.is_unit()) {
      if (e.health() == 0 && e.max_health() != 0) {
        if (dead_.insert(e.guid).second) {
          ++a_.seen_deaths, a_.last_seen_death_ms = now;
          if (e.type == ObjectType::player) ++a_.seen_player_deaths;
          if (e.guid == self_) ++a_.deaths, a_.last_death_ms = now;
        }
      } else if (e.health() != 0) {
        dead_.erase(e.guid);
      }
    }
    next_->on_values(e, changed, now);
  }
  void on_move(const Entity& e, uint64_t now) override { next_->on_move(e, now); }
  void on_destroy(uint64_t guid, uint64_t now) override {
    dead_.erase(guid);
    next_->on_destroy(guid, now);
  }
  void on_auras(const Entity& e, uint64_t now) override { next_->on_auras(e, now); }
  void on_combat(const CombatEvent& c) override {
    bool heal = c.kind == CombatEvent::heal;
    ++a_.seen_combat_events, a_.last_seen_combat_ms = c.at_ms;
    (heal ? a_.seen_healing : a_.seen_damage) += c.amount;
    if (self_ && (c.source == self_ || c.target == self_)) {
      ++a_.combat_events, a_.last_combat_ms = c.at_ms;
      if (c.source == self_) (heal ? a_.healing_done : a_.damage_done) += c.amount;
      if (c.target == self_) (heal ? a_.healing_taken : a_.damage_taken) += c.amount;
    }
    next_->on_combat(c);
  }
  void on_cast(const CastEvent& c) override {
    if (c.kind == CastEvent::started) ++a_.casts_started;
    next_->on_cast(c);
  }
  void on_clear(uint64_t now) override {
    dead_.clear();
    next_->on_clear(now);
  }

 private:
  WorldListener* next_;
  uint64_t self_ = 0;
  Activity a_;
  std::unordered_set<uint64_t> dead_;
};

}  // namespace wb
