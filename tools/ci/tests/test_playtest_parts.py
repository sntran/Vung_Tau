"""Tests of the parts of the play tests in CI (tools/ci/playtest_parts.py)."""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "ci"))

import playtest_parts as parts  # noqa: E402

RUNS = ["a:1x1:mobile", "b:1x1:mobile", "c:1x1:mobile", "d:1x1:compatibility", "new:1x1:mobile"]
TIMES = {"a:1x1:mobile": 100, "b:1x1:mobile": 60, "c:1x1:mobile": 50, "d:1x1:compatibility": 30}


def test_each_run_is_in_one_part():
    for count in range(1, 8):
        divided = parts.divide(RUNS, count, TIMES)
        assert len(divided) == count
        assert sorted(run for part in divided for run in part) == sorted(RUNS)


def test_the_parts_take_about_the_same_time():
    # The mean time is 60 s: 300 s in all.
    assert parts.divide(RUNS, 2, TIMES) == [[RUNS[0], RUNS[2]], [RUNS[1], RUNS[3], RUNS[4]]]


def test_the_times_come_from_the_lines_of_the_test_tool():
    log = "2026-12-24T08:00:00Z PASS hem_walk 2400x1080 (1283 s)\nx FAIL frame_walk 1280x720 compatibility (60 s)\nPASS nothing"
    assert parts.times_of_logs([log]) == {"hem_walk:2400x1080:mobile": 1283, "frame_walk:1280x720:compatibility": 60}


def test_a_long_scenario_goes_in_parts():
    times = {"long:1x1:mobile": 100, "b:1x1:mobile": 40}
    runs = ["long:1x1:mobile:1-2", "long:1x1:mobile:2-2", "b:1x1:mobile"]
    assert parts.time_of(runs[0], times, 70) == 50
    assert parts.divide(runs, 2, times) == [[runs[0], runs[2]], [runs[1]]]
    log = "PASS long 1280x720 part 2-2 (55 s)\nPASS long 1280x720 forward_plus part 1-2 (45 s)"
    assert parts.times_of_logs([log]) == {"long:1280x720:mobile:2-2": 55, "long:1280x720:forward_plus:1-2": 45}


def test_the_file_has_most_of_the_play_tests():
    times = parts.read_times()
    scenarios = {p.stem for p in (ROOT / "playtests").glob("*.gd")}
    known = {run.split(":")[0] for run in times}
    assert len(scenarios & known) >= 0.8 * len(scenarios), sorted(scenarios - known)
