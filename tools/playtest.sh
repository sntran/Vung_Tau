#!/usr/bin/env bash
# Run the play tests under Xvfb with real input events.
#
# Usage:
#   tools/playtest.sh NAME [--size=WxH] [--renderer=mobile|forward_plus|compatibility]
#                                         Run one scenario (default 1280x720, mobile).
#   tools/playtest.sh --all               Run all scenarios at all their sizes.
#   tools/playtest.sh NAME --only-phase=N  Run only phase N of a scenario (to
#                                          find a defect in a long scenario).
#   tools/playtest.sh --all --shard=I/N    Run the I-th of N parts of the
#                                          scenarios (CI runs the parts at the
#                                          same time; tools/ci/playtest_parts.py).
#
# Output goes to build/playtest/NAME/WxH/: numbered screenshots, log.json,
# and godot-N.log (the Godot output of run N).
#
# A scenario file can have these header lines:
#   # sizes: 1280x720 2400x1080            The sizes for --all.
#   # compatibility: 1280x720              With --all, also one run at this size
#                                          with the Compatibility renderer (the
#                                          renderer of the web build).
#   # parts: N                             With --all, the runs of the scenario
#                                          go in N parts, so that --shard can
#                                          give them to different computers. A
#                                          part starts with a new save file.
#   # phase: ARGS                          One run with these arguments. Each
#                                          phase line is one run, in order.
#                                          The runs use the same save file.
#                                          The argument --fresh-save deletes
#                                          the save file before the run.
#                                          The argument --each-part runs this
#                                          phase in each of the parts (the
#                                          sheets of the pictures of a part).
#                                          The argument --renderer=NAME runs
#                                          this phase with another renderer
#                                          (mobile, forward_plus, or
#                                          compatibility).
#
# The environment variable PLAYTEST_MAX_FPS limits the frame rate, so that a
# fast computer can test like a slow one (for example PLAYTEST_MAX_FPS=3).
# The environment variable PLAYTEST_ARGS comes before the arguments of a run, and the
# first value of an argument counts (for example PLAYTEST_ARGS="--start-time=07:00").
#
# A play test fails when an expect() fails or a wait times out, when Godot
# prints "SCRIPT ERROR" or "ERROR:" (not the audio driver lines), or when the
# scenario takes more than 180 seconds.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$ROOT/.tools/godot/godot}"
DEFAULT_SIZES="1280x720 2400x1080"
# The real time of one run, to stop a run that does not end. The game stops a
# run after 180 s of game time. The CI computers are about two times slower
# than the workspace, and the house kit of plan 0004 makes a frame at
# 2400x1080 slower, so a run there can take more than 200 s of real time.
TIME_LIMIT=300

if [[ ! -x "$GODOT" ]]; then
  echo "playtest.sh: Godot is missing. Run tools/setup.sh first." >&2
  exit 2
fi

usage() {
  echo "Usage: tools/playtest.sh NAME [--size=WxH] [--renderer=mobile|forward_plus|compatibility] | --all" >&2
  exit 2
}

all=0
name=""
size=""
renderer="mobile"
only_phase=""
shard=""
for arg in "$@"; do
  case "$arg" in
    --all) all=1 ;;
    --size=*) size="${arg#--size=}" ;;
    --renderer=*) renderer="${arg#--renderer=}" ;;
    --only-phase=*) only_phase="${arg#--only-phase=}" ;;
    --shard=*) shard="${arg#--shard=}" ;;
    -*) usage ;;
    *) name="$arg" ;;
  esac
done
[[ "$all" == 1 || -n "$name" ]] || usage

# Prints the lines of a Godot log that are errors. An error line is ignored
# when it, or the "at:" line after it, is about the audio driver.
error_lines() {
  awk '
    function report() { if (pending != "" && !audio) print pending; pending = ""; audio = 0 }
    /SCRIPT ERROR|ERROR:/ {
      report(); pending = $0; audio = ($0 ~ /ALSA|audio_driver/); next
    }
    pending != "" && /^[[:space:]]+at:/ { if ($0 ~ /ALSA|audio_driver/) audio = 1; report(); next }
    { report() }
    END { report() }
  ' "$1"
}

# The renderer arguments for each renderer name.
renderer_args() {
  case "$1" in
    mobile) echo "--rendering-driver vulkan --rendering-method mobile" ;;
    forward_plus) echo "--rendering-driver vulkan --rendering-method forward_plus" ;;
    compatibility) echo "--rendering-driver opengl3 --rendering-method gl_compatibility" ;;
    *) echo "playtest.sh: unknown renderer $1" >&2; exit 2 ;;
  esac
}

# Runs one scenario at one size, or its part K-N. Returns 0 when it passes.
run_one() {
  local scenario="$1" run_size="$2" renderer="${3:-mobile}" part="${4:-1-1}"
  local file="$ROOT/playtests/$scenario.gd"
  local out="$ROOT/build/playtest/$scenario/$run_size"
  [[ "$renderer" == mobile ]] || out="$out-$renderer"
  local RENDERER_ARGS
  RENDERER_ARGS="$(renderer_args "$renderer")"
  if [[ ! -f "$file" ]]; then
    echo "playtest.sh: no scenario $file" >&2
    return 1
  fi
  local part_number="${part%-*}" part_count="${part#*-}"
  if [[ "$part_number" == 1 ]]; then
    rm -rf "$out"
  fi
  mkdir -p "$out"
  rm -f "$out/save.json"
  local phases=()
  while IFS= read -r line; do
    phases+=("${line#\# phase:}")
  done < <(grep -E '^# phase:' "$file")
  [[ ${#phases[@]} -gt 0 ]] || phases=("")

  local result=0 n=0
  for args in "${phases[@]}"; do
    n=$((n + 1))
    if [[ -n "$only_phase" && "$n" != "$only_phase" ]]; then
      continue
    fi
    if [[ " $args " != *" --each-part "* ]] && (( (n - 1) * part_count / ${#phases[@]} + 1 != part_number )); then
      continue
    fi
    local log="$out/godot-$n.log"
    if [[ " $args " == *" --fresh-save "* ]]; then
      rm -f "$out/save.json"
      args="${args/--fresh-save/}"
    fi
    args="${args/--each-part/}"
    [[ "$part_count" == 1 ]] || args="$args --run-part=$part"
    local phase_renderer_args="$RENDERER_ARGS"
    if [[ "$args" =~ --renderer=([a-z_]+) ]]; then
      phase_renderer_args="$(renderer_args "${BASH_REMATCH[1]}")"
      args="${args/--renderer=${BASH_REMATCH[1]}/}"
    fi
    # shellcheck disable=SC2086
    timeout "$TIME_LIMIT" xvfb-run -a -s "-screen 0 2560x2560x24" \
      "$GODOT" --path "$ROOT" $phase_renderer_args --audio-driver Dummy ${PLAYTEST_MAX_FPS:+--max-fps "$PLAYTEST_MAX_FPS"} \
      --resolution "$run_size" -- \
      --playtest="$scenario" --out="$out" --save-path="$out/save.json" --phase="$n" ${PLAYTEST_ARGS:-} $args \
      >"$log" 2>&1 &
    local pid=$!
    # A script that does not parse never ends the run. Stop it at once.
    # Godot can also hang at the quit after the result (the main thread waits
    # for a worker thread, see AGENTS.md). Then stop it 20 s after the result,
    # and use the result that it printed.
    local result_seen=0 stopped=0
    while kill -0 "$pid" 2>/dev/null; do
      if grep -q "Parse Error" "$log" 2>/dev/null; then
        sleep 2
        pkill -P "$pid" 2>/dev/null
        kill "$pid" 2>/dev/null
        break
      fi
      if grep -q "^PLAYTEST \(PASS\|FAIL\)" "$log" 2>/dev/null; then
        result_seen=$((result_seen + 1))
        if (( result_seen > 20 )); then
          pkill -f -- "--out=$out --save-path=$out/save.json --phase=$n" 2>/dev/null
          stopped=1
        fi
      fi
      sleep 1
    done
    wait "$pid"
    local status=$?
    if [[ $stopped == 1 ]]; then
      echo "  note: run $n did not quit 20 s after its result; the script stopped it" >&2
      status=0
      grep -q "PLAYTEST PASS" "$log" || status=1
    fi
    if [[ $status == 124 ]]; then
      echo "  FAIL: run $n takes more than $TIME_LIMIT seconds" >&2
      result=1
    elif [[ $status != 0 ]]; then
      echo "  FAIL: run $n exit code $status" >&2
      grep -E '^  - ' "$log" >&2
      result=1
    fi
    if ! grep -q "PLAYTEST PASS" "$log"; then
      result=1
    fi
    local errors
    errors="$(error_lines "$log")"
    if [[ -n "$errors" ]]; then
      echo "  FAIL: Godot printed errors in run $n:" >&2
      echo "$errors" | sed 's/^/    /' >&2
      result=1
    fi
    [[ $result == 0 ]] || break
  done
  return $result
}

sizes_of() {
  local found
  found="$(grep -E '^# sizes:' "$ROOT/playtests/$1.gd" | head -1 | sed 's/^# sizes://')"
  echo "${found:-$DEFAULT_SIZES}"
}

mkdir -p "$ROOT/build/playtest"
# Godot must not import the screenshots in build/.
touch "$ROOT/build/.gdignore"
echo "Import the project."
"$GODOT" --headless --path "$ROOT" --import >"$ROOT/build/playtest/import.log" 2>&1

failed=()
passed=0
if [[ "$all" == 1 ]]; then
  scenarios=()
  for f in "$ROOT"/playtests/*.gd; do
    scenarios+=("$(basename "$f" .gd)")
  done
else
  scenarios=("$name")
fi

# All runs: scenario, size, and renderer.
runs=()
for scenario in "${scenarios[@]}"; do
  if [[ "$all" == 1 ]]; then
    run_sizes="$(sizes_of "$scenario")"
  else
    run_sizes="${size:-1280x720}"
  fi
  parts=1
  if [[ "$all" == 1 ]]; then
    parts="$(grep -E '^# parts:' "$ROOT/playtests/$scenario.gd" | head -1 | tr -dc '0-9')"
  fi
  for s in $run_sizes; do
    if [[ "${parts:-1}" == 1 ]]; then
      runs+=("$scenario:$s:$renderer")
      continue
    fi
    for part in $(seq "$parts"); do
      runs+=("$scenario:$s:$renderer:$part-$parts")
    done
  done
  if [[ "$all" == 1 ]]; then
    for s in $(grep -E '^# compatibility:' "$ROOT/playtests/$scenario.gd" | head -1 | sed 's/^# compatibility://'); do
      runs+=("$scenario:$s:compatibility")
    done
  fi
done

# A shard I/N: tools/ci/playtest_parts.py divides the runs into N parts that take about the same time.
if [[ -n "$shard" ]]; then
  selected=()
  while read -r run; do
    [[ -n "$run" ]] && selected+=("$run")
  done < <(printf '%s\n' "${runs[@]}" | python3 "$ROOT/tools/ci/playtest_parts.py" "$shard")
  if [[ ${#selected[@]} == 0 ]]; then
    echo "The part $shard has no run." >&2
    exit 2
  fi
  runs=("${selected[@]}")
fi

for run in "${runs[@]}"; do
  IFS=: read -r scenario s r part <<<"$run"
  label="$scenario $s"
  [[ "$r" == mobile ]] || label="$label $r"
  [[ -z "$part" ]] || label="$label part $part"
  start=$(date +%s)
  if run_one "$scenario" "$s" "$r" "${part:-1-1}"; then
    echo "PASS $label ($(( $(date +%s) - start )) s)"
    passed=$((passed + 1))
  else
    echo "FAIL $label ($(( $(date +%s) - start )) s)"
    failed+=("$label")
  fi
done

echo "Passed: $passed. Failed: ${#failed[@]}."
for f in "${failed[@]}"; do
  echo "  failed: $f"
done
[[ ${#failed[@]} == 0 ]]
