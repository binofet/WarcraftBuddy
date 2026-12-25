#!/bin/bash
# A raider whose policy fails on every tick stands still and says nothing of it: one mage did for
# minutes, 662 errors, before anybody looked (25 Dec 13:44). Once a minute this reads lua_errors of
# all of a half and, when a count has risen, tells its leader, who writes "ERRORS <name> <risen by>".
# It only reads and tells; it restarts nothing, and ends by itself.
#
#   WB=path/to/build/wb dev/raid-errors.sh <minutes> <leader> <prefix>... [-- <leader> <prefix>...]
WB=${WB:-build/wb}
minutes=${1:?minutes}; shift
declare -A was
end=$((SECONDS + minutes * 60))
count() { timeout 5 "$WB" ctl "$1" brain 2>/dev/null; }
while [ $SECONDS -lt $end ]; do
  leader=
  for word in "$@"; do
    if [ "$word" = "--" ]; then leader=; continue; fi
    if [ -z "$leader" ]; then leader=$word; continue; fi
    for kind in dan mir tok syn bel; do
      name=$word$kind
      out=$(count "$name")
      now=$(sed -n 's/^lua_errors=//p' <<<"$out")
      [ -n "$now" ] || continue
      # A client begun anew counts from nothing again.
      if [ -n "${was[$name]}" ] && [ "$now" -gt "${was[$name]}" ]; then
        risen=$((now - was[$name]))
        echo "$(date +%T) ERRORS $name $risen $(sed -n 's/^last_error=//p' <<<"$out")"
        timeout 5 "$WB" ctl "$leader" brain input "errors $name $risen" >/dev/null
      fi
      was[$name]=$now
    done
  done
  sleep 60
done
