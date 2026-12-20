// Answers the stock AzerothCore build-12340 Warden exchange from a recorded
// profile of an unmodified client, so a headless character on your own realm
// is treated like any other client. Anything outside that profile is refused
// with an explicit error rather than guessed at.
#pragma once
#include <optional>
#include <string>

#include "base/bytes.h"
#include "crypto/crypto.h"

namespace wb {

class Warden {
 public:
  Warden(const SessionKey& key, uint64_t started_ms);

  // Takes one SMSG_WARDEN_DATA body. Returns the CMSG_WARDEN_DATA body to
  // send (possibly empty when no reply is due), or nullopt with *error set.
  std::optional<Bytes> handle(ByteView payload, uint64_t now_ms, std::string* error);

 private:
  enum class Phase { module, hash, initialize, active };
  bool checks(ByteView body, uint32_t ticks, Bytes* result, std::string* error);

  Rc4 send_, recv_;
  Phase phase_ = Phase::module;
  size_t initialized_ = 0;
  uint64_t started_ms_;
};

}  // namespace wb
