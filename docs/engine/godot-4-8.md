# The move to Godot 4.8 (plan 0034)

This document records the measures and the checks of plan 0034: the table of D2 (R2), the checks of D4 with their pictures (R4), and each failure on 4.8 with its cause and its correction (D6). The notes of D3 are in AGENTS.md section 5 (R3); section 2 of this document gives the probe of each note.

## 1. D2: the measures before and after

### How I measured

- **The computer.** The development workspace: 4 processors (Intel Xeon, 2.10 GHz), 15 GB of memory, and no GPU (lavapipe for the Mobile renderer, llvmpipe for the Compatibility renderer).
- **The day.** 2026-12-15, for the two engines.
- **The trees.** 4.7.2: `525f2f89d983`, the merge of plan 0033 into `main` (the head of `main`). 4.8: the head of `chore/0034-godot-4-8` (the table gives the commit).
- **The play tests.** Each play test with `tools/playtest.sh` at 1280 × 720, at the frame rate of the workspace, in three rounds. In each round: PT-37 (`geo_chunks`, five runs), PT-73 (`showcase_budget`, phase 1: the level Low), PT-94 (`traffic_budget`, phases 1 and 2: Low, along a street and at a junction), PT-95 (`data_memory`, three runs), and PT-96 (`walk_feet`, three runs). Before each play test, my script looked for old Godot processes and stopped if it found one; it found none. Before PT-37, it deleted the shader cache and the pipeline cache of the game (`user://shader_cache` and `user://vulkan`), so that run 1 of PT-37 is a cold start, as in each part of CI. All the play tests passed in the three rounds.
- **The number.** The median of the three rounds. A number that is worse by more than 15 % with 4.8 is a finding (plan 0034, D2).

### The table

The 4.7.2 rounds started at 01:59, 02:16, and 02:34 UTC.

| Play test | Measure | 4.7.2: the three rounds | 4.7.2: median | 4.8: the three rounds | 4.8: median | Change |
|---|---|---|---|---|---|---|
| PT-37 | first frame (s), run 1 (a cold start: no shader cache) | 17.3, 17.5, 17.1 | 17.3 | – | – | – |
| PT-37 | first frame (s), run 2 | 15.5, 16.1, 15.7 | 15.7 | – | – | – |
| PT-37 | first frame (s), run 3 | 15.5, 17.3, 15.5 | 15.5 | – | – | – |
| PT-37 | first frame (s), run 4 | 15.9, 15.5, 15.7 | 15.7 | – | – | – |
| PT-37 | first frame (s), run 5 (`--web-start`) | 17.6, 18.1, 17.6 | 17.6 | – | – | – |
| PT-37 | the world is built (s), run 1 | 6.5, 6.5, 6.4 | 6.5 | – | – | – |
| PT-37 | the world is built (s), run 2 | 5.8, 6, 5.9 | 5.9 | – | – | – |
| PT-37 | the world is built (s), run 3 | 5.8, 6, 5.7 | 5.8 | – | – | – |
| PT-37 | the world is built (s), run 4 | 6.1, 5.7, 5.9 | 5.9 | – | – | – |
| PT-37 | the world is built (s), run 5 | 3.7, 3.7, 3.8 | 3.7 | – | – | – |
| PT-37 | process time in a frame (ms), run 1 | 169.3, 177.6, 170 | 170 | – | – | – |
| PT-37 | the slowest chunk (ms), run 1 | 189, 192, 495 | 192 | – | – | – |
| PT-37 | process time in a frame (ms), run 2 | 187.1, 206, 188.9 | 188.9 | – | – | – |
| PT-37 | the slowest chunk (ms), run 2 | 202, 362, 361 | 361 | – | – | – |
| PT-37 | process time in a frame (ms), run 3 | 187.8, 186.9, 184.3 | 186.9 | – | – | – |
| PT-37 | the slowest chunk (ms), run 3 | 629, 358, 337 | 358 | – | – | – |
| PT-37 | process time in a frame (ms), run 4 | 186.7, 192, 189.6 | 189.6 | – | – | – |
| PT-37 | the slowest chunk (ms), run 4 | 386, 389, 385 | 386 | – | – | – |
| PT-73 | Low, S1: draw calls | 165, 165, 165 | 165 | – | – | – |
| PT-73 | Low, S1: triangles | 136 565, 136 565, 136 355 | 136 565 | – | – | – |
| PT-73 | Low, S2: draw calls | 326, 326, 326 | 326 | – | – | – |
| PT-73 | Low, S2: triangles | 258 538, 258 538, 258 538 | 258 538 | – | – | – |
| PT-73 | Low, S4: draw calls | 237, 237, 237 | 237 | – | – | – |
| PT-73 | Low, S4: triangles | 169 310, 169 310, 169 310 | 169 310 | – | – | – |
| PT-73 | Low, S5: draw calls | 411, 411, 411 | 411 | – | – | – |
| PT-73 | Low, S5: triangles | 245 874, 245 874, 245 874 | 245 874 | – | – | – |
| PT-73 | Low, S1: video memory (MB) | 635, 635, 635 | 635 | – | – | – |
| PT-73 | first frame (s) | 20.7, 20, 20.2 | 20.2 | – | – | – |
| PT-94 | Low, along the street: draw calls (median) | 409, 409, 408 | 409 | – | – | – |
| PT-94 | Low, along the street: triangles (median) | 216 726, 216 719, 216 663 | 216 719 | – | – | – |
| PT-94 | Low, along the street: the traffic on the main thread, mean (ms) | 1.3, 1.28, 1.27 | 1.28 | – | – | – |
| PT-94 | Low, along the street: the traffic on the main thread, 95 % (ms) | 1.61, 1.72, 1.71 | 1.71 | – | – | – |
| PT-94 | Low, along the street: the median frame (ms) | 190, 190, 191 | 190 | – | – | – |
| PT-94 | Low, at the junction: draw calls (median) | 272, 270, 271 | 271 | – | – | – |
| PT-94 | Low, at the junction: triangles (median) | 129 690, 129 704, 129 684 | 129 690 | – | – | – |
| PT-94 | Low, at the junction: the traffic on the main thread, mean (ms) | 1.34, 1.31, 1.31 | 1.31 | – | – | – |
| PT-94 | Low, at the junction: the traffic on the main thread, 95 % (ms) | 1.7, 1.76, 1.65 | 1.7 | – | – | – |
| PT-94 | Low, at the junction: the median frame (ms) | 172, 173, 171 | 172 | – | – | – |
| PT-95 | the houses of today: the heap at the start (MB) | 449, 450, 449 | 449 | – | – | – |
| PT-95 | the houses of today: the heap 20 s after the ground (MB) | 557, 557, 557 | 557 | – | – | – |
| PT-95 | the houses of today: the nodes 20 s after the ground | 12 318, 12 318, 12 318 | 12 318 | – | – | – |
| PT-95 | the houses of today: first frame (s) | 16.2, 15.9, 16 | 16 | – | – | – |
| PT-95 | the houses of the data: the heap at the start (MB) | 468, 468, 468 | 468 | – | – | – |
| PT-95 | the houses of the data: the heap 20 s after the ground (MB) | 608, 608, 608 | 608 | – | – | – |
| PT-95 | the houses of the data: the nodes 20 s after the ground | 15 128, 15 128, 15 128 | 15 128 | – | – | – |
| PT-95 | the houses of the data: first frame (s) | 16.2, 16.7, 16.7 | 16.7 | – | – | – |
| PT-95 | the houses of today, again: the heap at the start (MB) | 450, 449, 450 | 450 | – | – | – |
| PT-95 | the houses of today, again: the heap 20 s after the ground (MB) | 557, 557, 557 | 557 | – | – | – |
| PT-95 | the houses of today, again: the nodes 20 s after the ground | 12 318, 12 318, 12 318 | 12 318 | – | – | – |
| PT-95 | the houses of today, again: first frame (s) | 16, 16, 16.2 | 16 | – | – | – |
| PT-96 | run 1, at 0.77 m/s: the most slide of a foot (cm) | 1, 1.2, 1.4 | 1.2 | – | – | – |
| PT-96 | run 1, at 1.16 m/s: the most slide of a foot (cm) | 1.2, 1.6, 1.1 | 1.2 | – | – | – |
| PT-96 | run 1, at 1.39 m/s: the most slide of a foot (cm) | 1.1, 1.2, 1.2 | 1.2 | – | – | – |
| PT-96 | run 2, at 0.77 m/s: the most slide of a foot (cm) | 1.6, 1.7, 1.7 | 1.7 | – | – | – |
| PT-96 | run 2, at 1.16 m/s: the most slide of a foot (cm) | 1.6, 1.5, 1.4 | 1.5 | – | – | – |
| PT-96 | run 2, at 1.39 m/s: the most slide of a foot (cm) | 1.4, 1.4, 1.6 | 1.4 | – | – | – |
| PT-96 | run 3, at 0.77 m/s: the most slide of a foot (cm) | 1.6, 1.7, 1.5 | 1.6 | – | – | – |
| PT-96 | run 3, at 1.16 m/s: the most slide of a foot (cm) | 1.6, 1.5, 1.5 | 1.5 | – | – | – |
| PT-96 | run 3, at 1.39 m/s: the most slide of a foot (cm) | 1.6, 1.6, 1.5 | 1.6 | – | – | – |

The slowest chunk of PT-37 changes much between rounds with the same engine (189 ms to 629 ms in run 3), thus I do not compare it at 15 %.

### PT-85 on the web

I deployed the web build of the tree `525f2f89d983` with 4.7.2 to the preview URL `https://chore-0034-godot-4-7-2-vung-tau.fifo.workers.dev` (`BRANCH=chore/0034-godot-4-7-2 tools/web/deploy.sh`), and ran PT-85 two times on it: Bãi Trước (`bai_truoc_ride`), and Ba Cu with `look=data`, with the traffic and with no traffic (`node tools/web/check.js URL OUT --pt85 --only=bai_truoc_ride,ba_cu_traffic,ba_cu_no_traffic`). No old Godot process.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, 4.7.2, run 1 | 35.9 s | 44.9 s | 305 m | 203 ms / 646 ms | – | – | **642 ms** / **503 ms** (453 ms) | 671 MB (1 863 MB) | FAIL (R18) |
| `ba_cu_traffic`, 4.7.2, run 1 | 35.7 s | 65.1 s | 303 m | 228 ms / 809 ms | 192, 44.6 s, 3 095 ms, 60 | 6.9 % | **754 ms** / 437 ms (478 ms) | 815 MB (2 288 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, 4.7.2, run 1 | 36.1 s | 66.5 s | 301 m | 212 ms / 836 ms | 219, 47.9 s, 9 ms, 0 | 0 % | 284 ms / 454 ms (462 ms) | 750 MB (2 067 MB) | pass |
| `bai_truoc_ride`, 4.7.2, run 2 | 34.2 s | 43.1 s | 304 m | 202 ms / 693 ms | – | – | **694 ms** / **472 ms** (452 ms) | 730 MB (1 938 MB) | FAIL (R18) |
| `ba_cu_traffic`, 4.7.2, run 2 | 36.4 s | 67.5 s | 301 m | 232 ms / 856 ms | 191, 44.8 s, 3 139 ms, 60 | 7 % | **765 ms** / 455 ms (482 ms) | 843 MB (2 291 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, 4.7.2, run 2 | 36.2 s | 57.6 s | 306 m | 219 ms / 825 ms | 206, 45.4 s, 9 ms, 0 | 0 % | **672 ms** / 406 ms (469 ms) | 756 MB (2 047 MB) | FAIL (R18) |

R18 fails on the pack `models` with 4.7.2 too, as in all the measures of plans 0032 and 0033 (`docs/web/load.md`). The first frame was 31 s to 34 s on 2026-12-14 (`docs/web/load.md`, plan 0033, R5) and 34 s to 36 s on this day: the computer of this day is slower. Thus I compare 4.8 only with the 4.7.2 rows of this day.

## 4. The failures on 4.8

I ran all the unit tests (`tools/test.sh`) with 4.8 after a full import with no `.godot` folder: 343 of 344 tests passed. GUT 9.7.1 runs on 4.8, thus D5 is not necessary. The first import of 4.8 and of 4.7.2 gives the same four errors: the project font loads before its import (`BeVietnamPro-Regular.ttf`).

### F1: a person of World stands 0.21 m above the ground (unit test, D6)

- **What failed.** `test_world_models.gd`, `test_each_model_loads_with_the_axes_of_gltf`: the height of `non_rong_vanh` (the man with the conical hat), level `mid`, was 1.6516 m. The test wants 1.4862 m ± 0.0297 m (the height of the order of World). In CI (run 49454410302, part 12, on `3e51beeb`), PT-56 (`world_models`) failed on the same model: "non_rong_vanh mid: the model stands on the ground (lowest point 0.212 m)", and the same for the level `far` (0.209 m).
- **The cause, in the engine.** The import of 4.8 saves a `BoneAttachment3D` of a glTF model with no transform. In the scene of `non_rong_vanh.mid.glb`, the hat is in the `BoneAttachment3D` "head" (bone 44). With 4.7.2, the saved attachment has the origin (0, 1.304, 0.049), the place of the head. With 4.8, it has the origin (0, 0, 0). In the scene tree, the attachment takes the pose of its bone, and the hat is on the head with the two engines. But `WorldModel` measures its levels outside the tree (`_global_of()` adds the transforms of the parents). With 4.8, the hat was at the feet, 0.21 m below the lowest point of the body, and the model went up by 0.21 m to put its lowest point on the ground.
- **The small project.** [`godot-4-8/bone-attachment/`](godot-4-8/bone-attachment/): a glTF of 2.3 kB (a body with two bones, and a hat that is a child of the bone "head" at y 1.3; `make_gltf.py` writes it) and `check.gd`. Run `godot --headless --path . --import`, then `godot --headless --path . -s check.gd`. With 4.7.2: "the attachment head (bone head) has the origin (0.0, 1.3, 0.05)", and the hat is at y 1.400. With 4.8: "the attachment head (bone head) has the origin (0.0, 0.0, 0.0)", "the hat by the transforms of its parents is at y 0.100; with the pose of the bone, at y 1.400". In the tree, the hat is at y 1.400 with the two engines.
- **The work-around.** `WorldModel._local_of()` gives the pose of the bone (`Skeleton3D.get_bone_global_pose()`) for a `BoneAttachment3D` outside the tree; `_global_of()` and `Showcase._model_box()` use it. With 4.7.2, it gives the same transform as before: `test_world_models.gd` passes with 4.7.2 and with 4.8 (22 of 22). I do not wait for a new Godot.

### F2: the iOS Simulator build of CI does not link (D4, D6)

- **What failed.** The job "iOS Simulator build" of the Export workflow (run 49454695855, on `3e51beeb`): "Undefined symbols for architecture x86_64", 123 functions of AccessKit (`_accesskit_node_set_...`), and "AccessKit.xcframework is missing architecture(s) required by this target (x86_64)". With 4.7.2, the same job passed on `main`.
- **The cause, in the engine.** The iOS templates of 4.8 have a new library, `AccessKit.xcframework` (the accessibility of Godot), and `libgodot.a` calls it. Its simulator part has only arm64 code. The simulator part of `libgodot.a` has only x86_64 code, also with 4.7.2, but its `Info.plist` names arm64 and x86_64. Thus no simulator build can link the two: an x86_64 build has no AccessKit, and an arm64 build has no engine. The device parts of the two libraries have arm64 code.
- **The small project.** [`godot-4-8/ios-simulator/check_archs.py`](godot-4-8/ios-simulator/check_archs.py) reads the `ios.zip` of the templates and gives, for each part, the CPUs that `Info.plist` names and the CPUs of the objects. With 4.8: "libgodot.ios.debug.xcframework ios-arm64_x86_64-simulator: Info.plist names arm64, x86_64; the objects: 2339 x86_64" and "AccessKit.xcframework ios-arm64-simulator: Info.plist names arm64; the objects: 374 arm64". With 4.7.2: the same simulator part of the engine (2292 x86_64), and no AccessKit.
- **The work-around.** The job builds the Xcode project for an iOS device (`-sdk iphoneos`, arm64, with no signature) and has the name "iOS build (device, no signature)". This is also the build that goes to a phone. The export of the Xcode project on Linux (the job "iOS Xcode project") does not change.
