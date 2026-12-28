// TCP connections from one machine to servers another one can reach, all in one compressed stream. A game server sends each
// client many tiny packets; through an ssh forward each gets wrappings of its own and a radio link carries more wrapping than game.
#pragma once

#include <cstdint>
#include <vector>

namespace wb {

// Over standard input and output, which reach the same on the other machine. With `ports`: listens there on 127.0.0.1.
// Without: connects for the other side to 127.0.0.1 on the port asked. Until the stream ends or a SIGTERM.
int way(const std::vector<uint16_t>& ports);

}  // namespace wb
