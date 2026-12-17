#!/usr/bin/env bash
# Snapshot tables before a manual production change.
#
#   backup-tables.sh <app-dir> <label> <table> [<table> ...]
#   backup-tables.sh ~/shop republish items item_images
#
# Reads DATABASE_URL from <app-dir>/.env without printing it, writes a
# custom-format dump to $BACKUP_DIR (default ~/db-backups) named
# <app>_<label>_<timestamp>.dump, checks that the dump can be read back, and
# prints the matching restore command. It refuses to run when the disk is
# nearly full, because a half-written dump is worse than none.
set -euo pipefail

usage() { echo "usage: $0 <app-dir> <label> <table> [<table> ...]" >&2; exit 2; }
[[ $# -ge 3 ]] || usage

app_dir=$1; label=$2; shift 2
backup_dir=${BACKUP_DIR:-$HOME/db-backups}
min_free_mb=${MIN_FREE_MB:-1024}

[[ -f "$app_dir/.env" ]] || { echo "no .env in $app_dir" >&2; exit 1; }
[[ $label =~ ^[a-z0-9_-]+$ ]] || { echo "label must be [a-z0-9_-]" >&2; exit 1; }

# Read DATABASE_URL in a subshell: the rest of .env never enters this shell, and nothing is echoed.
# shellcheck source=/dev/null
db_url=$(set -a; . "$app_dir/.env"; printf '%s' "${DATABASE_URL:-}")
[[ -n $db_url ]] || { echo "DATABASE_URL not set in $app_dir/.env" >&2; exit 1; }
db_url=${db_url/postgresql+psycopg2:/postgresql:}
db_url=${db_url/postgresql+psycopg:/postgresql:}

mkdir -p "$backup_dir"
free_mb=$(df -Pm "$backup_dir" | awk 'NR==2 {print $4}')
if (( free_mb < min_free_mb )); then
  echo "only ${free_mb}MB free in $backup_dir (need $min_free_mb); clean up first" >&2
  exit 1
fi

table_args=()
for t in "$@"; do table_args+=(-t "$t"); done

out="$backup_dir/$(basename "$app_dir")_${label}_$(date +%Y%m%d-%H%M%S).dump"
pg_dump -Fc --no-owner "${table_args[@]}" -f "$out" "$db_url"

# A dump that pg_restore cannot list is not a backup.
objects=$(pg_restore -l "$out" | grep -c ' TABLE DATA ' || true)
if (( objects != $# )); then
  echo "dump has $objects table(s), expected $#: $out" >&2
  exit 1
fi

echo "saved $out ($(du -h "$out" | cut -f1), $objects table(s))"
echo "restore (replaces the rows in these tables; use a plain postgresql:// URL):"
echo "  pg_restore --clean --if-exists --no-owner -d \"\$DATABASE_URL\" $out"
