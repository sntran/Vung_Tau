"""Makes data/geo/build/hidden.json: what an eye in a street does not see (plan
0037, R1; tools/geo/geodata/hidden.py). Run it after build.py, lots.py, and
fronts.py: python tools/geo/hidden.py"""

import json
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from geodata import hidden  # noqa: E402


def main() -> int:
    build = ROOT / "data" / "geo" / "build"
    start = time.time()
    world = json.loads((build / "world.json").read_text(encoding="utf-8"))
    roads = json.loads((build / "roads.json").read_text(encoding="utf-8"))
    result = hidden.build(build, world, roads["roads"] if isinstance(roads, dict) else roads)
    text = json.dumps(result, separators=(",", ":"), ensure_ascii=False)
    (build / "hidden.json").write_text(text + "\n", encoding="utf-8")
    print(f"hidden.json: {result['cells']} cells, {len(text)} bytes, {time.time() - start:.0f} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
