#!/usr/bin/env bash
# Import the project and run all unit tests in tests/unit/, or one of the two parts of CI:
#   tools/test.sh [--part=traffic | --part=others]
# "traffic" has the files of the traffic (TRAFFIC below), and "others" has each other file. Each part takes about half of the time: all
# the tests in one job needed 28 to 30 minutes, and the job has a limit of 30 minutes (Test 52897926969, 2026-12-31).
# The exit code is 0 only when all tests pass.
set -euo pipefail

TRAFFIC='/test_(traffic|wide|sidewalk)[a-z_0-9]*\.gd$'
PART=""
for arg in "$@"; do
  case "$arg" in
    --part=traffic | --part=others) PART="${arg#--part=}" ;;
    *) echo "test.sh: unknown argument $arg" >&2; exit 2 ;;
  esac
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$ROOT/.tools/godot/godot}"
if [[ ! -x "$GODOT" ]]; then
  echo "test.sh: Godot is missing. Run tools/setup.sh first." >&2
  exit 2
fi

mkdir -p "$ROOT/build"
# Godot must not import the screenshots in build/.
touch "$ROOT/build/.gdignore"
LOG="$ROOT/build/unit-tests.log"

# Report 0026, D-0026-44: the import files in the repository are the files
# that Godot writes. A short form (as tools/world/fetch.py writes it for a new
# model) changes at each import, and each play test leaves changed files. The
# check compares the import files before and after the import.
imports_state() {
  git -C "$ROOT" diff -- '*.import' 2>/dev/null | sha256sum
}
in_git=false
git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 && in_git=true
$in_git && before=$(imports_state)

echo "Import the project."
"$GODOT" --headless --path "$ROOT" --import >"$ROOT/build/import.log" 2>&1 || {
  cat "$ROOT/build/import.log"
  echo "test.sh: the import failed." >&2
  exit 1
}

if $in_git && [[ "$(imports_state)" != "$before" ]]; then
  git -C "$ROOT" status --porcelain -- '*.import' | grep -v '^??' || true
  echo "test.sh: the import changed import files of the repository. Commit the files that Godot writes." >&2
  exit 1
fi

echo "Run the unit tests${PART:+ (part "$PART")}."
WHICH=(-gdir=res://tests/unit -ginclude_subdirs)
if [[ -n "$PART" ]]; then
  MATCH=-E
  [[ "$PART" == others ]] && MATCH=-vE
  WHICH=("-gtest=$(cd "$ROOT" && find tests/unit -name "test_*.gd" | sort | grep $MATCH "$TRAFFIC" | sed "s|^|res://|" | paste -sd, -)")
fi
set +e
"$GODOT" --headless --path "$ROOT" --audio-driver Dummy \
  -s addons/gut/gut_cmdln.gd "${WHICH[@]}" -gexit 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}
set -e

# A script error is a failure, also when GUT does not see it.
if grep -E "SCRIPT ERROR|Parse Error" "$LOG" >/dev/null; then
  echo "test.sh: Godot printed a script error." >&2
  exit 1
fi
exit "$status"
