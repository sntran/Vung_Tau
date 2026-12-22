"""Report 0035, D-0035-06: a page of PT-85 that must get the packs and gets
none is a failure, not a pass (tools/web/frame_limit.js), and PT-85 writes the
state of each pack with its times (tools/web/pack_state.js)."""
import json
import pathlib
import subprocess

TOOLS = pathlib.Path(__file__).resolve().parents[1]


def run(module, expression):
    script = f"const m = require({json.dumps(str(TOOLS / module))}); console.log(JSON.stringify({expression}));"
    out = subprocess.run(["node", "-e", script], check=True, capture_output=True, text=True)
    return json.loads(out.stdout)


# The page of run 1 with the traffic (docs/web/load.md, 2026-12-21): no pack came.
NO_PACK = {"label": "ba_cu_traffic", "frames": {"count": 900, "medianMs": 220, "longestMs": 759}, "packs": {}}


def test_a_page_that_must_get_the_packs_and_gets_none_is_a_failure():
    row = NO_PACK | {"must": ["models", "people"], "packStates": {"models": {"state": "asked for"}}}
    failures = run("frame_limit.js", f"m.packFrameFailures({json.dumps(row)})")
    assert len(failures) == 2, failures
    assert "the pack models" in failures[0] and "asked for" in failures[0]
    assert "the pack people" in failures[1] and "not asked for" in failures[1]


def test_a_pack_that_came_with_no_frame_measured_is_a_failure():
    row = NO_PACK | {"must": ["models"], "packs": {"models": {"times": {"readyMs": 60000}}},
                     "packStates": {"models": {"state": "loaded"}}}
    failures = run("frame_limit.js", f"m.packFrameFailures({json.dumps(row)})")
    assert len(failures) == 1 and "no frame" in failures[0]


def test_a_page_that_got_its_packs_passes():
    row = NO_PACK | {"must": ["models"], "packs": {"models": {"times": {"longestFrameMs": 300}}},
                     "packStates": {"models": {"state": "loaded"}}}
    assert run("frame_limit.js", f"m.packFrameFailures({json.dumps(row)})") == []
    # A build with no packs (one whole pack) has no pack that a page must get.
    assert run("frame_limit.js", f"m.packFrameFailures({json.dumps(NO_PACK | {'must': []})})") == []


def test_the_state_of_each_pack_has_its_times():
    page = {"asked": {"state": "loading", "bytes": 0, "size": 72.0e6, "fromCache": 0, "startMs": 61040},
            "part": {"state": "loading", "bytes": 30.0e6, "size": 72.0e6, "fromCache": 0, "startMs": 61000},
            "there": {"state": "done", "bytes": 18.0e6, "size": 18.0e6, "fromCache": 0, "startMs": 80000, "ms": 4000},
            "ready": {"state": "done", "bytes": 72.0e6, "size": 72.0e6, "fromCache": 72.0e6, "startMs": 61000, "ms": 12000},
            "bad": {"state": "error", "error": "Error: the part p/1.pck: HTTP 503"}}
    game = {"ready": {"downloadMs": 13500, "loadMs": 240, "readyMs": 70000}}
    states = run("pack_state.js", f"m.packStates(['none', 'asked', 'part', 'there', 'ready', 'bad'], {json.dumps(page)}, {json.dumps(game)})")
    assert states["none"] == {"state": "not asked for"}
    assert states["asked"]["state"] == "asked for" and states["asked"]["askedS"] == 61.0
    assert states["part"]["state"] == "in download" and (states["part"]["mb"], states["part"]["ofMB"]) == (30.0, 72.0)
    # All the bytes are there, but the game has not loaded them.
    assert states["there"]["state"] == "in download" and states["there"]["downloadedS"] == 84.0
    assert states["ready"]["state"] == "loaded"
    assert (states["ready"]["downloadedS"], states["ready"]["loadedS"], states["ready"]["loadMs"]) == (73.0, 74.5, 240)
    assert states["bad"] == {"state": "failed", "error": "Error: the part p/1.pck: HTTP 503"}
    text = run("pack_state.js", f"m.stateText('models', {json.dumps(states['ready'])})")
    assert text == "models: loaded (asked for at 61 s, 72 MB of 72 MB (72 MB from the cache), downloaded at 73 s, loaded at 74.5 s)"


def test_the_packs_that_a_page_must_get():
    packs = json.loads((TOOLS.parents[1] / "data" / "web" / "packs.json").read_text(encoding="utf-8"))["packs"]
    ids = [p["id"] for p in packs]

    def must(points, there=ids):
        return run("pack_state.js", f"m.mustPacks({json.dumps(packs)}, {json.dumps(points)}, {json.dumps(there)})")
    # On Bãi Trước: the models and the people.
    assert must([{"x": 0, "z": 0}]) == ["models", "people"]
    # Far from the showcase: only the models. A ride that comes near it: the people too.
    assert must([{"x": 354, "z": -715}]) == ["models"]
    assert must([{"x": 354, "z": -715}, {"x": 71, "z": -534}]) == ["models", "people"]
    # A build with one whole pack.
    assert must([{"x": 0, "z": 0}], []) == []
