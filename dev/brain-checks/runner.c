/* A small Lua host for the offline checks: runner <script.lua> <brains folder>. */
#include <stdio.h>

#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"

int main(int argc, char** argv) {
  static const luaL_Reg libs[] = {{"", luaopen_base}, {"math", luaopen_math}, {"string", luaopen_string}, {"table", luaopen_table}};
  if (argc != 3) {
    fprintf(stderr, "usage: runner <script.lua> <brains folder>\n");
    return 2;
  }
  lua_State* L = luaL_newstate();
  for (size_t i = 0; i < sizeof libs / sizeof *libs; ++i) {
    lua_pushcfunction(L, libs[i].func);
    lua_pushstring(L, libs[i].name);
    lua_call(L, 1, 0);
  }
  lua_pushstring(L, argv[2]);
  lua_setglobal(L, "BRAINS");
  if (luaL_dofile(L, argv[1])) {
    fprintf(stderr, "%s\n", lua_tostring(L, -1));
    return 1;
  }
  return 0;
}
