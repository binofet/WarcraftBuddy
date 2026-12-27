#!/bin/bash
# Starts the statistics collector (tools/statsd.py) the one right way, and says whether it really reads.
#
#   tools/stats_start.sh             start it; refuses when one already runs on the same data folder
#   tools/stats_start.sh restart     stop that one first
#
# WB_ROOT  where build/wb and local/ are; if not set, the main checkout this worktree belongs to
# DATA     the data folder; if not set, $WB_ROOT/local/stats/next
# HOURS    it ends by itself after so many hours; if not set, 20
#
# The collector is often started from a worktree, which has no local/ and no build/. Without WB_ROOT it found
# nothing there and still wrote its files each minute: on 26 December 2026 the page stood still from 19:39 to 23:05.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
root=${WB_ROOT:-$(git -C "$here" worktree list --porcelain | sed -n '1s/^worktree //p')}
data=${DATA:-$root/local/stats/next}; hours=${HOURS:-20}
[ -x "$root/build/wb" ] && [ -d "$root/local/run" ] || { echo "no build/wb or no local/run in $root: set WB_ROOT" >&2; exit 2; }
mkdir -p "$data"
mine() { pgrep -f "^timeout [0-9]+h python3 tools/statsd.py --data $data\$" || true; }
old=$(mine)
if [ -n "$old" ]; then
  [ "${1:-}" = restart ] || { echo "already running: $old (tools/stats_start.sh restart)" >&2; exit 1; }
  kill $old
  for _ in $(seq 30); do [ -z "$(mine)" ] && break; sleep 1; done
  [ -z "$(mine)" ] || { echo "$old does not stop" >&2; exit 1; }
fi
began=$(date +%s)
cd "$here"
WB_ROOT=$root setsid nohup nice -n 15 timeout "${hours}h" python3 tools/statsd.py --data "$data" >> "$data/follow.log" 2>&1 < /dev/null &
# its first pass reads all that was written since the last one stopped, then takes a reading
for _ in $(seq 60); do
  sleep 5
  [ -n "$(mine)" ] || { echo "it ended at once:" >&2; tail -n 5 "$data/follow.log" >&2; exit 1; }
  at=$(python3 -c 'import json, sys; print(int(json.load(open(sys.argv[1])).get("at") or 0))' "$data/site/data/live.json" 2>/dev/null || echo 0)
  if [ "$at" -ge "$began" ]; then
    echo "running: $(mine), $(git log -1 --format=%h), first reading $(date -d "@$at" +%T), ends by itself $(date -d "+$hours hours" '+%d %b %H:%M')"
    exit 0
  fi
done
echo "it runs ($(mine)) but has taken no reading in five minutes: see $data/follow.log" >&2
exit 1
