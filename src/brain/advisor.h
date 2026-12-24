// Advice for a Lua policy from an inference service.
//
// The policy keeps the body: movement, objectives, when to press. While an
// advisor is on, the character sends the service the same Observation and
// Senses an external brain would get, and keeps the newest Advice that comes
// back: a spell and whom to press it on. The policy reads it with wb.advice()
// and does as it likes with it. Nothing here presses anything, and with the
// service slow or gone the policy simply finds no fresh advice.
//
//   wb ctl <name> brain input advice <service socket> | advice off | advice
#pragma once
#include <array>
#include <cmath>
#include <cstring>
#include <string>
#include <string_view>
#include <utility>

#include "base/log.h"
#include "brain/contract.h"
#include "bus/bus.h"

namespace wb {

class Advisor {
 public:
  Advisor(Bus& bus, std::string service) : bus_(bus), service_(std::move(service)) {}
  const std::string& service() const { return service_; }

  void send(const brain::Observation& observation, const brain::Senses& senses) {
    memcpy(frame_.data(), &observation, sizeof(observation));
    memcpy(frame_.data() + sizeof(observation), &senses, sizeof(senses));
    tick_ = observation.tick;
    (bus_.send_to_path(service_, bus::kObservation, 0, static_cast<uint32_t>(tick_), observation.guid, frame_)
         ? sent_ : undelivered_)++;
  }

  // An Advice datagram. Only the service that was asked may advise, only
  // about a tick it was shown, and never with something older than we hold.
  void take(const bus::Message& message) {
    brain::Advice a;
    if (message.from != service_ || message.body.size() != sizeof(a)) return void(++rejected_);
    memcpy(&a, message.body.data(), sizeof(a));
    if (a.magic != brain::kAdviceMagic || a.version != brain::kAdviceVersion || a.tick > tick_ || a.tick < newest_.tick ||
        !std::isfinite(a.confidence))
      return void(++rejected_);
    newest_ = a;
    ++received_;
  }

  // The newest advice and how many ticks ago the state it answers was. False
  // when there is none, or when the newest says to press nothing.
  bool newest(brain::Advice* out, uint64_t* age) const {
    if (!newest_.spell) return false;
    *out = newest_, *age = tick_ - newest_.tick;
    return true;
  }

  // The policy's own account of what became of it: wb.advised("pressed"). "masked": advice at a unit out
  // of sight, left to the rotation.
  static constexpr std::array<const char*, 6> kNotes = {"pressed", "refused", "fell_back", "rotation", "rotation_refused",
                                                             "masked"};
  bool note(std::string_view what) {
    for (size_t i = 0; i < kNotes.size(); ++i)
      if (what == kNotes[i]) return ++notes_[i], true;
    return false;
  }

  std::string status() const {
    std::string out = strf("advice=%s\nadvice_asked=%llu\nadvice_undelivered=%llu\nadvice_received=%llu\nadvice_rejected=%llu\n",
                           service_.c_str(), n(sent_), n(undelivered_), n(received_), n(rejected_));
    for (size_t i = 0; i < kNotes.size(); ++i) out += strf("advice_%s=%llu\n", kNotes[i], n(notes_[i]));
    return out;
  }

 private:
  static unsigned long long n(uint64_t v) { return v; }
  Bus& bus_;
  std::string service_;
  Bytes frame_ = Bytes(sizeof(brain::Observation) + sizeof(brain::Senses), 0);
  brain::Advice newest_{};
  uint64_t tick_ = 0, sent_ = 0, undelivered_ = 0, received_ = 0, rejected_ = 0;
  std::array<uint64_t, kNotes.size()> notes_{};
};

}  // namespace wb
