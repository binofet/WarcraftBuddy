// Joins the characters of two machines. One relay runs on each, their pipes tied together (over ssh, say). Whoever runs
// on the one has a socket on the other too, in its own name, so policies, tools and cameras reach it as if it ran there.
#pragma once

#include <string>

namespace wb {

// Until the pipe (standard input and output) ends or a SIGTERM. Then the names of the others are gone here.
int relay(const std::string& runtime_dir);

}  // namespace wb
