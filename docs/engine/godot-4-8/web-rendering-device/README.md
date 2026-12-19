# RenderingDevice on the web (plan 0034, F3)

A small project that shows F3 of `docs/engine/godot-4-8.md`: the web build of Godot 4.8 has no class `RenderingDevice`. A script that names the class does not compile in the web build. Each function of that script then gives an empty value, with no other error.

- `kind.gd` (`class_name Kind`) has the same `match` as `Quality.default_preset()` of the game before the correction.
- `early.gd` is an autoload that calls `Kind.preset()`.
- `main.gd` writes the version of the engine, `ClassDB.class_exists("RenderingDevice")`, `Kind.preset()`, and each class of `ClassDB`.

To make the two web builds (with the Web export templates of each engine):

```bash
cp -r docs/engine/godot-4-8/web-rendering-device /tmp/webrd && cd /tmp/webrd
godot --headless --import
mkdir -p build && godot --headless --export-release Web build/index.html
node check.js build      # needs Playwright and Chromium
```

What I saw on 2026-12-15:

| | Godot 4.7.2 | Godot 4.8 |
|---|---|---|
| The console at the start | no error | "Parse Error: Identifier "RenderingDevice" not declared in the current scope" (`kind.gd`, lines 8 and 10), then "Failed to load script "res://early.gd"" |
| `ClassDB.class_exists("RenderingDevice")` | true | false |
| `Kind.preset()` in the autoload and in the main scene | `low` | an empty value |
| Classes in `ClassDB` | 910 | 904 |

The web build of 4.8 does not have these 33 classes of the web build of 4.7.2: `RenderingDevice`, `FramebufferCacheRD`, `IPWeb`, `RenderDataRD`, `RenderSceneBuffersRD`, `RenderSceneDataRD`, `UniformSetCacheRD`, the 16 `RD...` classes of the pipelines and the shaders, and the 7 `Texture...RD` classes. `tests/unit/test_web_classes.gd` has the full list.

The work-around in the game: `scripts/quality.gd` keeps the two values of the kind of graphics card in its own constants (`DEVICE_INTEGRATED_GPU` and `DEVICE_DISCRETE_GPU`). `tests/unit/test_quality.gd` compares them with the values of the class on a computer, and `tests/unit/test_web_classes.gd` fails when a script of the web build names one of the 33 classes.
