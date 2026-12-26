#!/bin/bash
# memory_types.sh <file or folder under examples/brains>...: memory_types.lua asked of other files than
# the raid's. A folder stands for all .lua files in it. Name together what one policy loads together:
# two policies that never share a memory may use one word as they like.
here=$(cd "$(dirname "$0")" && pwd); root=$here/../..; B=$root/examples/brains
[ $# -gt 0 ] || { sed -n '2,4p' "$0"; exit 2; }
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
lua=$root/third_party/lua/src
cc -O1 -I "$lua" "$here/runner.c" $(ls "$lua"/*.c | grep -v -e '/lua\.c$' -e '/luac\.c$') -o "$t/runner" -lm 2>/dev/null || exit 2
files=()
for f in "$@"; do
  if [ -d "$B/$f" ]; then for g in "$B/$f"/*.lua; do files+=("${f%/}/$(basename "$g")"); done; else files+=("$f"); fi
done
"$t/runner" "$here/memory_types.lua" "$B" "${files[@]}"
