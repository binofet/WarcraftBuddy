// An in-process Lua brain on the same contract as every other brain.
#pragma once
#include <memory>
#include <string>

#include "brain/brain.h"

namespace wb {

// Loads `path`. Returns null with *error set if the file cannot be read; a
// script that fails to compile or run still yields a brain, which reports
// the error and can be reloaded once the script is fixed.
std::unique_ptr<Brain> make_lua_brain(const std::string& path, const BrainContext& context,
                                      std::string* error);

}  // namespace wb
