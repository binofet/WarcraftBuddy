// What a Lua state's memory is spent on: every table with a name of its own (a field of `memory` or of one of those, a
// file's local) with the size of all that hangs on it and on no other named one. For `wb ctl NAME brain memory`.
#pragma once
#include <string>

struct lua_State;

namespace wb {

// Reads the state's objects and changes nothing, asks Lua for no memory and runs none of it. Between two calls only.
// used: bytes Lua has now; what is not found hanging on anything waits for the next collection.
std::string lua_memory_text(lua_State* L, size_t used, size_t lines);

}  // namespace wb
