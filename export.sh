#!/usr/bin/env bash
# Bind object definers to the importing account so views load on a clean server.
set -euo pipefail
cd "$(dirname "$0")"
temp=$(mktemp ./project_db.XXXXXXXX)
trap 'rm -f "$temp"' EXIT
mysqldump "$@" --single-transaction --routines --triggers --events --no-tablespaces --set-gtid-purged=OFF --databases shop_lab |
  LC_ALL=C sed -E '/^INSERT INTO /!s/DEFINER=`[^`]+`@`[^`]+`/DEFINER=CURRENT_USER/g' |
  gzip -6 > "$temp"
gzip -t "$temp"
mv "$temp" project_db.sql.gz
