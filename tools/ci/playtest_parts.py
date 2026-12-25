#!/usr/bin/env python3
"""Divides the play tests of CI into parts that take about the same time.

    tools/ci/playtest_parts.py 3/12 < RUNS     the runs of the part 3 of 12, one in each line
    tools/ci/playtest_parts.py --write LOG...  writes playtest_times.txt from the logs of the jobs

A run is SCENARIO:SIZE:RENDERER, or SCENARIO:SIZE:RENDERER:K-N for the part K of N of a long
scenario, as in tools/playtest.sh. playtest_times.txt has the time of each run in a run of CI (s).
A part that is not in the file counts as its part of the time of the whole scenario. Another run that
is not in the file counts as the mean of the others.
The longest run goes first, each to the part with the least time. In the older way (the runs
in turn), the parts took 39 to 120 minutes (CI 51539549567).
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

TIMES = Path(__file__).resolve().parent / "playtest_times.txt"
## The lines of tools/playtest.sh: "PASS SCENARIO SIZE [RENDERER] [part K-N] (N s)".
RESULT = re.compile(r"(?:PASS|FAIL) (\S+) (\d+x\d+)(?: (?!part )(\S+))?(?: part (\d+-\d+))? \((\d+) s\)")


def read_times(path: Path = TIMES) -> dict[str, int]:
    times = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            seconds, run = line.split()
            times[run] = int(seconds)
    return times


def times_of_logs(texts: list[str]) -> dict[str, int]:
    times = {}
    for text in texts:
        for scenario, size, renderer, part, seconds in RESULT.findall(text):
            times[f"{scenario}:{size}:{renderer or 'mobile'}" + (f":{part}" if part else "")] = int(seconds)
    return times


def time_of(run: str, times: dict[str, int], mean: float) -> float:
    if run in times:
        return times[run]
    whole, _, part = run.rpartition(":")
    if "-" in part and whole in times:
        return times[whole] / int(part.split("-")[1])
    return mean


def divide(runs: list[str], count: int, times: dict[str, int]) -> list[list[str]]:
    """The runs of each part. Each part keeps the order of the runs."""
    mean = sum(times.values()) / len(times) if times else 1.0
    parts: list[list[str]] = [[] for _ in range(count)]
    sums = [0.0] * count
    for run in sorted(runs, key=lambda r: (-time_of(r, times, mean), r)):
        least = sums.index(min(sums))
        parts[least].append(run)
        sums[least] += time_of(run, times, mean)
    return [sorted(part, key=runs.index) for part in parts]


def main(args: list[str]) -> int:
    if len(args) > 1 and args[0] == "--write":
        times = times_of_logs([Path(a).read_text(encoding="utf-8", errors="replace") for a in args[1:]])
        lines = [f"{seconds} {run}" for run, seconds in sorted(times.items())]
        TIMES.write_text("# tools/ci/playtest_parts.py: the time of each play test in CI (s)\n" + "\n".join(lines) + "\n", encoding="utf-8")
        print(f"{TIMES}: {len(lines)} runs, {sum(times.values())} s")
        return 0
    if len(args) != 1 or not re.fullmatch(r"[1-9]\d*/[1-9]\d*", args[0]):
        print(__doc__, file=sys.stderr)
        return 2
    part, count = (int(n) for n in args[0].split("/"))
    if part > count:
        print(f"There is no part {part} of {count}.", file=sys.stderr)
        return 2
    runs = [line.strip() for line in sys.stdin if line.strip()]
    print("\n".join(divide(runs, count, read_times())[part - 1]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
