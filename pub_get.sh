#!/usr/bin/env bash
# Run `flutter pub get` in every package, example and app in the repo, in parallel.
# The output of every package that fails is written to errors.log at the repo root.
# Usage: ./pub_get.sh              # JOBS=<n> ./pub_get.sh to change parallelism (default: CPU count)
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

command -v flutter >/dev/null || { echo "flutter is not on PATH."; exit 1; }

LOG=errors.log
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN)}
OUT=$(mktemp -d)
export OUT
trap 'rm -rf "$OUT"' EXIT
rm -f "$LOG" # don't leave errors from a previous run behind

# Every pubspec.yaml, skipping hidden dirs (.dart_tool, .symlinks, .git, ...) and build output.
dirs=$(find . \( -name '.?*' -o -name build -o -name ephemeral -o -name node_modules \) -prune \
  -o -name pubspec.yaml -print | sed 's|^\./||; s|/pubspec\.yaml$||' | sort)

# One package. Output goes to its own file, so parallel runs don't interleave.
pub_get() {
  local log
  log="$OUT/$(echo "$1" | tr / _)"
  if (cd "$1" && flutter pub get) >"$log" 2>&1; then
    echo "  ok    $1"
  else
    echo "  FAIL  $1"
    { echo "=== $1"; cat "$log"; echo; } >"$log.failed"
  fi
}
export -f pub_get

echo "flutter pub get in $(echo "$dirs" | wc -l | tr -d ' ') packages, $JOBS at a time..."
# macOS ships bash 3.2 (no `wait -n`), so xargs -P does the job pooling.
echo "$dirs" | xargs -P "$JOBS" -I{} bash -c 'pub_get "$1"' _ {}

shopt -s nullglob
failed=("$OUT"/*.failed)
if [ ${#failed[@]} -eq 0 ]; then
  echo "All packages resolved."
  exit 0
fi

cat "${failed[@]}" >"$LOG"
echo "${#failed[@]} package(s) failed, see $LOG"
exit 1
