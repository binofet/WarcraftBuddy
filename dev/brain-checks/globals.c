// globals <file.lua>...: prints "file:line: name" for every global a policy file
// reads that no file given assigns and the sandbox does not provide. A local used
// above the line that declares it compiles to exactly that: a read of a nil
// global, silent until the line runs (22 Dec: post_state and MAILBOX in errands.lua).
#include <stdio.h>
#include <string.h>
#include "lua.h"
#include "lauxlib.h"
#include "lobject.h"
#include "lopcodes.h"
#include "lstate.h"

static const char* kGiven[] = {
    "wb", "memory", "include", "_G", "_VERSION", "assert", "error", "getmetatable", "ipairs", "next", "pairs",
    "pcall", "print", "rawequal", "rawget", "rawset", "select", "setmetatable", "tonumber", "tostring", "type",
    "unpack", "xpcall", "math", "string", "table", 0};

#define MAX 8192
static const char* set_names[MAX];
static int sets = 0;
static struct { const char* file; int line; const char* name; } gets[MAX * 4];
static int ngets = 0;

static void walk(const Proto* p, const char* file) {
  for (int i = 0; i < p->sizecode; ++i) {
    Instruction ins = p->code[i];
    OpCode op = GET_OPCODE(ins);
    if (op != OP_GETGLOBAL && op != OP_SETGLOBAL) continue;
    const char* name = svalue(&p->k[GETARG_Bx(ins)]);
    if (op == OP_SETGLOBAL) { if (sets < MAX) set_names[sets++] = name; }
    else if (ngets < MAX * 4) { gets[ngets].file = file; gets[ngets].line = p->lineinfo ? p->lineinfo[i] : 0; gets[ngets++].name = name; }
  }
  for (int i = 0; i < p->sizep; ++i) walk(p->p[i], file);
}

int main(int argc, char** argv) {
  lua_State* L = luaL_newstate();
  int bad = 0;
  for (int a = 1; a < argc; ++a) {
    if (luaL_loadfile(L, argv[a])) { printf("%s\n", lua_tostring(L, -1)); bad = 1; continue; }
    walk(clvalue(L->top - 1)->l.p, argv[a]);   // The chunk stays on the stack, so its names stay alive.
  }
  for (int g = 0; g < ngets; ++g) {
    int known = 0;
    for (int i = 0; kGiven[i] && !known; ++i) known = !strcmp(kGiven[i], gets[g].name);
    for (int i = 0; i < sets && !known; ++i) known = !strcmp(set_names[i], gets[g].name);
    if (!known) { printf("%s:%d: %s\n", gets[g].file, gets[g].line, gets[g].name); bad = 1; }
  }
  return bad;
}
