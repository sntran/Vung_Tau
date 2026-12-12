#!/usr/bin/env bash
# Plan 0032, R3: write tests/data/boids/numbers.json with the library boids.
#
# Usage: tools/boids/numbers.sh
#
# The Mix project in tools/boids/ has boids as its only dependency, at the
# commit that the port in scripts/boids/ follows. BEAM.com (npx beam.com)
# builds it and runs it: its application writes the file of
# BOIDS_NUMBERS_OUT and stops. The unit tests in
# tests/unit/test_boids_*.gd compare the port with these numbers.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BEAM_COM_VERSION="0.1.0-rc.8"
OUT="$ROOT/tests/data/boids/numbers.json"

mkdir -p "$(dirname "$OUT")"
cd "$ROOT"
BOIDS_NUMBERS_OUT="$OUT" npx --yes "beam.com@$BEAM_COM_VERSION" tools/boids
echo "numbers.sh: wrote $OUT"
