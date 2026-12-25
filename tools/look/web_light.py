#!/usr/bin/env python3
"""Plan 0037, step 1: finds the part "web" of data/look/grading.json.

The Compatibility renderer (the web) draws a sun with shade in a second pass, and it
adds the two finished pictures, not their light. So a surface in the sun was almost
white. This tool shows ten paints in the light of the town at three hours
(tools/look/web_light.gd): first with the Forward+ renderer (the reference), then with
the Compatibility renderer and many values of the light. It keeps the values with the
smallest difference (CIE Lab).

  tools/look/web_light.py            measures the values of the data
  tools/look/web_light.py --search   searches new values (10 minutes), and prints them

Run it with a Python that has numpy, and with xvfb-run."""

import argparse
import json
import math
import os
import subprocess
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", str(ROOT / ".tools/godot/godot"))
GRADING = json.loads((ROOT / "data/look/grading.json").read_text())
HOURS = [7.0, 14.0, 17.2]
KEYS = ["sun_with_shade", "sun", "exposure", "ambient", "contrast", "saturation", "brightness", "agx_contrast", "agx_white"]
LOWEST = np.array([0.08, 0.6, 0.4, 0.7, 0.8, 0.8, 1.0, 1.0, 3.0])
HIGHEST = np.array([0.7, 1.5, 1.2, 1.4, 1.25, 1.3, 1.45, 1.7, 16.3])
SPREAD = np.array([0.07, 0.1, 0.1, 0.1, 0.06, 0.06, 0.06, 0.1, 3.0])


def smoothstep(a: float, b: float, x: float) -> float:
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def color(text: str) -> np.ndarray:
    return np.array([int(text[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])


def mix(a, b, t: float):
    return a + (b - a) * t


def html(value: np.ndarray) -> str:
    return "#%02X%02X%02X" % tuple(int(round(min(max(v, 0.0), 1.0) * 255.0)) for v in value)


def light_of(hour: float) -> dict:
    """The light of a clear day in January: the same steps as VungTau.update_time()."""
    hours = GRADING["hours"]
    i = max(k for k in range(len(hours) - 1) if hours[k]["hour"] <= hour)
    a, b = hours[i], hours[i + 1]
    grade = {k: mix(a[k], b[k], (hour - a["hour"]) / (b["hour"] - a["hour"])) for k in a}
    turn = math.radians((hour - 11.93) * 15.0)
    latitude, tilt = math.radians(10.35), math.radians(-22.5)
    height = math.degrees(math.asin(math.sin(latitude) * math.sin(tilt) + math.cos(latitude) * math.cos(tilt) * math.cos(turn)))
    high = smoothstep(4.0, 25.0, height)
    ambient = mix(mix(color("#373C4F"), color("#C8A48E"), smoothstep(-9.0, 1.0, height)), color(GRADING["shade_day"]), high)
    sun = mix(mix(color("#FFA45C"), color(GRADING["sun_day"]), high), color(GRADING["sun_color"]), grade["sun_warmth"])
    return {"sun": grade["sun"] * smoothstep(-3.0, 6.0, height), "sun_color": html(sun), "ambient": grade["ambient"],
            "ambient_color": html(mix(ambient, color(GRADING["ambient_color"]), grade["ambient_mix"])),
            "exposure": mix(1.5, 1.0, high) * grade["exposure"], "saturation": grade["saturation"], "contrast": grade["contrast"],
            "brightness": 1.0, "agx_contrast": 1.25, "agx_white": 16.29, "shade": True}


def for_web(light: dict, web: dict, shade: bool) -> dict:
    """The same steps as Grading._for_web()."""
    out = dict(light, shade=shade, sun=light["sun"] * web["sun_with_shade" if shade else "sun"])
    for key in ("exposure", "ambient", "contrast", "saturation"):
        out[key] = light[key] * web[key]
    for key in ("brightness", "agx_contrast", "agx_white"):
        out[key] = web[key]
    return out


def show(lights: list, driver: str, method: str) -> list:
    """The colors of each light: [the full sun, a part of the sun, the shade], as CIE Lab."""
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "lights.json"
        path.write_text(json.dumps(lights))
        out = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 640x480x24", GODOT, "--path", str(ROOT), "--rendering-driver", driver,
                              "--rendering-method", method, "--resolution", "600x300", "--disable-vsync", "--audio-driver", "Dummy",
                              "-s", "res://tools/look/web_light.gd", "--", f"--lights={path}"], capture_output=True, text=True).stdout
    rows = [lab(json.loads(line[6:])) for line in out.splitlines() if line.startswith("LIGHT ")]
    if len(rows) != len(lights):
        raise SystemExit(f"{method}: {len(rows)} of {len(lights)} lights\n{out[-2000:]}")
    return rows


def lab(srgb: list) -> np.ndarray:
    c = np.array(srgb, float) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    matrix = np.array([[0.4124564, 0.3575761, 0.1804375], [0.2126729, 0.7151522, 0.0721750], [0.0193339, 0.1191920, 0.9503041]])
    x = c @ matrix.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(x > 0.008856, np.cbrt(x), 7.787 * x + 16.0 / 116.0)
    return np.stack([116.0 * f[..., 1] - 16.0, 500.0 * (f[..., 0] - f[..., 1]), 200.0 * (f[..., 1] - f[..., 2])], -1)


def error(rows: list, references: list) -> float:
    """The mean difference of a set of values: the shade counts more, and the sun with shade counts more."""
    total = 0.0
    for k, row in enumerate(rows):
        delta = row - references[k // 2]
        delta[..., 1:] *= 0.7
        part = (np.sqrt((delta ** 2).sum(-1)).mean(1) * np.array([1.0, 1.0, 1.6])).sum() / 3.6
        total += part * (1.4 if k % 2 == 0 else 0.6)
    return total / len(rows)


def search(lights: list, references: list) -> dict:
    random = np.random.default_rng(2)
    mean, spread = np.array([GRADING["web"][k] for k in KEYS]), SPREAD.copy()
    best = (math.inf, mean)
    for turn in range(9):
        values = np.clip(mean + spread * random.standard_normal((90, len(KEYS))), LOWEST, HIGHEST)
        values[0] = best[1]
        wanted = [for_web(light, dict(zip(KEYS, map(float, v))), shade) for v in values for light in lights for shade in (True, False)]
        rows = show(wanted, "opengl3", "gl_compatibility")
        step = len(lights) * 2
        errors = np.array([error(rows[i * step:(i + 1) * step], references) for i in range(len(values))])
        order = np.argsort(errors)
        mean, spread = values[order[:14]].mean(0), np.maximum(values[order[:14]].std(0), 0.004) * 1.15
        if errors[order[0]] < best[0]:
            best = (errors[order[0]], values[order[0]])
        print(f"{turn}: {best[0]:.2f}", dict(zip(KEYS, best[1].round(3).tolist())), flush=True)
    return dict(zip(KEYS, best[1].round(3).tolist()))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--search", action="store_true")
    arguments = parser.parse_args()
    lights = [light_of(hour) for hour in HOURS]
    references = show(lights, "vulkan", "forward_plus")
    web = search(lights, references) if arguments.search else GRADING["web"]
    plain = {key: 1.0 for key in KEYS} | {"agx_contrast": 1.25, "agx_white": 16.29}
    for name, values in (("no correction", plain), ("the values", web)):
        rows = show([for_web(light, values, shade) for light in lights for shade in (True, False)], "opengl3", "gl_compatibility")
        for k, row in enumerate(rows):
            delta = row - references[k // 2]
            parts = np.sqrt((delta ** 2).sum(-1)).mean(1).round(1).tolist()
            print(f"{name}, {HOURS[k // 2]:4.1f} h, {'shade on ' if k % 2 == 0 else 'shade off'}: the difference in the sun {parts[0]},"
                  f" in a part of the sun {parts[1]}, in the shade {parts[2]}; L of the road {row[:, 0, 0].round().tolist()}"
                  f" (the reference {references[k // 2][:, 0, 0].round().tolist()})")


if __name__ == "__main__":
    main()
