/* A small Lua host for the offline checks: runner <script.lua> <brains folder> [more]. */
#include <stdio.h>

#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"

/* source(path): a file's text, nil when there is none; for checks that read the policies themselves. */
static int source(lua_State* L) {
  FILE* f = fopen(luaL_checkstring(L, 1), "rb");
  char part[4096];
  size_t n;
  luaL_Buffer b;
  if (!f) return 0;
  luaL_buffinit(L, &b);
  while ((n = fread(part, 1, sizeof part, f)) > 0) luaL_addlstring(&b, part, n);
  fclose(f);
  luaL_pushresult(&b);
  return 1;
}

int main(int argc, char** argv) {
  static const luaL_Reg libs[] = {{"", luaopen_base}, {"math", luaopen_math}, {"string", luaopen_string}, {"table", luaopen_table}};
  if (argc < 3) {
    fprintf(stderr, "usage: runner <script.lua> <brains folder> [more]\n");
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
  lua_register(L, "source", source);
  lua_newtable(L); /* MORE: what else was named, for a check that takes settings. */
  for (int i = 3; i < argc; ++i) {
    lua_pushstring(L, argv[i]);
    lua_rawseti(L, -2, i - 2);
  }
  lua_setglobal(L, "MORE");
  if (luaL_dofile(L, argv[1])) {
    fprintf(stderr, "%s\n", lua_tostring(L, -1));
    return 1;
  }
  return 0;
}
