#!/bin/bash
# Sends the statistics page and its data files to the web server.
#
#   STATS_DEST=host:/directory/served/as/warcraft/stats tools/stats_publish.sh SITE_DIR [live|all]
#
# "live" sends only data/live.json (each minute); "all" sends the page and every data file (every five minutes).
# Each file arrives under a temporary name and is renamed into place, so a reader never sees half a file.
# Nothing outside the destination directory is touched, and nothing is deleted there.
# The destination is given from outside (a unit file or the shell); it is never written in this repository.
set -euo pipefail
site=${1:?the site directory}; what=${2:-all}
: "${STATS_DEST:?set STATS_DEST=host:/directory}"
host=${STATS_DEST%%:*}; dir=${STATS_DEST#*:}
case "$dir" in /*) ;; *) echo "the destination directory must be absolute" >&2; exit 2;; esac
cd "$site"
if [ "$what" = live ]; then files=(data/live.json); else mapfile -t files < <(find . -type f ! -name '.*' -printf '%P\n' | sort); fi
tar -czf - "${files[@]}" | timeout 60 ssh -o BatchMode=yes "$host" "set -e; d='$dir'; in=\"\$d/.incoming.\$\$\"; mkdir -p \"\$in\"; tar -xzf - -C \"\$in\"; cd \"\$in\"; find . -type f | while read -r f; do mkdir -p \"\$d/\$(dirname \"\$f\")\"; chmod 644 \"\$f\"; mv -f \"\$f\" \"\$d/\$f\"; done; cd /; rm -rf \"\$in\""
