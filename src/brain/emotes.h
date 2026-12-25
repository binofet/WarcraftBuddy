// Text emotes (/cheer, /dance, /wave) by the client's own tokens.
#pragma once

#include <cstdint>
#include <cstring>

namespace wb::brain {

struct TextEmote {
  const char* token;
  uint32_t id;
};
inline constexpr TextEmote kTextEmotes[] = {
#include "brain/emotes.inc"
};
// The id of a token in lower case ("cheer"), or 0.
inline uint32_t text_emote_id(const char* token) {
  for (const TextEmote& e : kTextEmotes)
    if (strcmp(e.token, token) == 0) return e.id;
  return 0;
}
// The token of an id, or nullptr.
inline const char* text_emote_token(uint32_t id) {
  for (const TextEmote& e : kTextEmotes)
    if (e.id == id) return e.token;
  return nullptr;
}

}  // namespace wb::brain
