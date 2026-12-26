#!/usr/bin/env bash
# The kept lives, from outside the game. Reads the kept files, writes none.
#   dev/lives.sh worst [HOURS]                       lives with so many hours on record, the worst among its own level first
#   dev/lives.sh stuck                               who has gone longest without any experience, the longest first
#   dev/lives.sh child GUID NAME alliance|horde [small|strong]
#                                                    a child's first kept file, on standard output;
#                                                    how far it stands from its parents (strong)
# KEPT: the folder of the kept files. RUNNER: a built dev/brain-checks/runner.c, if there is one.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
kept=${KEPT:-$HOME/.local/state/wb/kept}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
runner=${RUNNER:-}
if [ -z "$runner" ]; then
  runner=$tmp/runner
  lua=$here/../third_party/lua/src
  cc -O1 -I "$lua" "$here/brain-checks/runner.c" $(ls "$lua"/*.c | grep -v -e '/lua\.c$' -e '/luac\.c$') -o "$runner" -lm 2> "$tmp/cc" || { cat "$tmp/cc" >&2; exit 1; }
fi
find "$kept" -maxdepth 1 -name '*.lua' | sort > "$tmp/list"
case ${1:-} in
  worst) "$runner" "$here/lives.lua" "$here/../examples/brains" worst "$tmp/list" "${2:-0}" ;;
  stuck) "$runner" "$here/lives.lua" "$here/../examples/brains" stuck "$tmp/list" ;;
  child) [ $# = 4 ] || [ $# = 5 ] || { sed -n 2,8p "$0" >&2; exit 2; }
         # As the client writes it: 16 hex digits in small letters.
         guid=${2,,}; guid=${guid#0x}
         [[ $guid =~ ^[0-9a-f]{1,16}$ ]] || { echo "no guid: $2 (hex digits, 16 at most)" >&2; exit 2; }
         guid=$(printf '%16s' "$guid" | tr ' ' 0)
         "$runner" "$here/lives.lua" "$here/../examples/brains" child "$tmp/list" "$guid" "$3" "$4" "$(date +%s)" "${5:-strong}" ;;
  *) sed -n 2,8p "$0" >&2; exit 2 ;;
esac
