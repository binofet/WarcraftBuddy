#!/bin/bash
# Sends the statistics page and its data files to the web server.
#
#   STATS_DEST=host:/directory/served/as/warcraft/stats tools/stats_publish.sh SITE_DIR [live|all]
#
# "live" sends only data/live.json (each minute); "all" sends what has changed of the page and its data files since the
# last "all" that arrived there (every five minutes): the raiders' pictures alone are 38 MB (measured 29 December 2026).
# To send everything again, delete SITE_DIR/.sent-*.
# Each file arrives under a temporary name and is renamed into place, so a reader never sees half a file.
# Nothing outside the destination directory is touched, and nothing is deleted there.
# The destination is given from outside (a unit file or the shell); it is never written in this repository.
set -euo pipefail
site=${1:?the site directory}; what=${2:-all}
: "${STATS_DEST:?set STATS_DEST=host:/directory}"
host=${STATS_DEST%%:*}; dir=${STATS_DEST#*:}
case "$dir" in /*) ;; *) echo "the destination directory must be absolute" >&2; exit 2;; esac
cd "$site"
sent=.sent-$(printf %s "$STATS_DEST" | sha256sum | cut -c1-16)
if [ "$what" = live ]; then files=(data/live.json); else
  # By the time of the change on this disk (ctime): a copied page keeps the older date of its source.
  : > "$sent.new"
  since=(); if [ -e "$sent" ]; then since=(-cnewer "$sent"); fi
  mapfile -t files < <(find . -type f ! -name '.*' "${since[@]}" -printf '%P\n' | sort)
  if [ ${#files[@]} = 0 ]; then rm "$sent.new"; exit 0; fi
fi
tar -czf - "${files[@]}" | timeout 60 ssh -o BatchMode=yes "$host" "set -e; d='$dir'; in=\"\$d/.incoming.\$\$\"; mkdir -p \"\$in\"; tar -xzf - -C \"\$in\"; cd \"\$in\"; find . -type f | while read -r f; do mkdir -p \"\$d/\$(dirname \"\$f\")\"; chmod 644 \"\$f\"; mv -f \"\$f\" \"\$d/\$f\"; done; cd /; rm -rf \"\$in\""
if [ "$what" != live ]; then mv -f "$sent.new" "$sent"; fi       # only now: what did not arrive is sent again
