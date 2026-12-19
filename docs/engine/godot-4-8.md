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

The 4.7.2 rounds started at 01:59, 02:16, and 02:34 UTC, on the tree `525f2f89d983`. The 4.8 rounds started at 03:40, 03:59, and 04:15 UTC, on the tree `deed03e2` (the head of `chore/0034-godot-4-8` with the corrections F1 and F2; a fresh import with 4.8). A change in bold is worse by more than 15 %.

| Play test | Measure | 4.7.2: the three rounds | 4.7.2: median | 4.8: the three rounds | 4.8: median | Change |
|---|---|---|---|---|---|---|
| PT-37 | first frame (s), run 1 (a cold start: no shader cache) | 17.3, 17.5, 17.1 | 17.3 | 24.1, 14.8, 15.9 | 15.9 | -8 % |
| PT-37 | first frame (s), run 2 | 15.5, 16.1, 15.7 | 15.7 | 14.8, 13.6, 14.4 | 14.4 | -8 % |
| PT-37 | first frame (s), run 3 | 15.5, 17.3, 15.5 | 15.5 | 15.7, 13.3, 14.1 | 14.1 | -9 % |
| PT-37 | first frame (s), run 4 | 15.9, 15.5, 15.7 | 15.7 | 15.9, 13.5, 14.7 | 14.7 | -6 % |
| PT-37 | first frame (s), run 5 (`--web-start`) | 17.6, 18.1, 17.6 | 17.6 | 16.7, 14.9, 16.6 | 16.6 | -6 % |
| PT-37 | the world is built (s), run 1 | 6.5, 6.5, 6.4 | 6.5 | 6.4, 5.9, 6.4 | 6.4 | -2 % |
| PT-37 | the world is built (s), run 2 | 5.8, 6, 5.9 | 5.9 | 6.1, 5.4, 5.8 | 5.8 | -2 % |
| PT-37 | the world is built (s), run 3 | 5.8, 6, 5.7 | 5.8 | 6.3, 5.4, 5.5 | 5.5 | -5 % |
| PT-37 | the world is built (s), run 4 | 6.1, 5.7, 5.9 | 5.9 | 6.4, 5.2, 5.8 | 5.8 | -2 % |
| PT-37 | the world is built (s), run 5 | 3.7, 3.7, 3.8 | 3.7 | 3.7, 3.1, 3.5 | 3.5 | -5 % |
| PT-37 | process time in a frame (ms), run 1 | 169.3, 177.6, 170 | 170 | 193.3, 166.7, 173.2 | 173.2 | +2 % |
| PT-37 | the slowest chunk (ms), run 1 | 189, 192, 495 | 192 | 226, 202, 182 | 202 | +5 % |
| PT-37 | process time in a frame (ms), run 2 | 187.1, 206, 188.9 | 188.9 | 198.7, 174.2, 186.4 | 186.4 | -1 % |
| PT-37 | the slowest chunk (ms), run 2 | 202, 362, 361 | 361 | 384, 188, 198 | 198 | -45 % |
| PT-37 | process time in a frame (ms), run 3 | 187.8, 186.9, 184.3 | 186.9 | 214.9, 181.7, 196.1 | 196.1 | +5 % |
| PT-37 | the slowest chunk (ms), run 3 | 629, 358, 337 | 358 | 342, 425, 331 | 342 | -4 % |
| PT-37 | process time in a frame (ms), run 4 | 186.7, 192, 189.6 | 189.6 | 206, 177.3, 214.2 | 206 | +9 % |
| PT-37 | the slowest chunk (ms), run 4 | 386, 389, 385 | 386 | 374, 346, 545 | 374 | -3 % |
| PT-73 | Low, S1: draw calls | 165, 165, 165 | 165 | 165, 165, 165 | 165 | 0 % |
| PT-73 | Low, S1: triangles | 136 565, 136 565, 136 355 | 136 565 | 136 565, 136 565, 136 355 | 136 565 | 0 % |
| PT-73 | Low, S2: draw calls | 326, 326, 326 | 326 | 326, 326, 327 | 326 | 0 % |
| PT-73 | Low, S2: triangles | 258 538, 258 538, 258 538 | 258 538 | 258 538, 258 538, 258 538 | 258 538 | 0 % |
| PT-73 | Low, S4: draw calls | 237, 237, 237 | 237 | 237, 237, 237 | 237 | 0 % |
| PT-73 | Low, S4: triangles | 169 310, 169 310, 169 310 | 169 310 | 169 310, 169 310, 169 310 | 169 310 | 0 % |
| PT-73 | Low, S5: draw calls | 411, 411, 411 | 411 | 411, 411, 411 | 411 | 0 % |
| PT-73 | Low, S5: triangles | 245 874, 245 874, 245 874 | 245 874 | 245 874, 245 874, 245 874 | 245 874 | 0 % |
| PT-73 | Low, S1: video memory (MB) | 635, 635, 635 | 635 | 631, 631, 631 | 631 | -1 % |
| PT-73 | first frame (s) | 20.7, 20, 20.2 | 20.2 | 22.1, 16.3, 20.4 | 20.4 | +1 % |
| PT-94 | Low, along the street: draw calls (median) | 409, 409, 408 | 409 | 408, 409, 408 | 408 | 0 % |
| PT-94 | Low, along the street: triangles (median) | 216 726, 216 719, 216 663 | 216 719 | 216 643, 216 713, 216 650 | 216 650 | 0 % |
| PT-94 | Low, along the street: the traffic on the main thread, mean (ms) | 1.3, 1.28, 1.27 | 1.28 | 1.29, 1.13, 1.3 | 1.29 | +1 % |
| PT-94 | Low, along the street: the traffic on the main thread, 95 % (ms) | 1.61, 1.72, 1.71 | 1.71 | 1.91, 1.57, 1.94 | 1.91 | +12 % |
| PT-94 | Low, along the street: the median frame (ms) | 190, 190, 191 | 190 | 198, 176, 203 | 198 | +4 % |
| PT-94 | Low, at the junction: draw calls (median) | 272, 270, 271 | 271 | 272, 270, 270 | 270 | 0 % |
| PT-94 | Low, at the junction: triangles (median) | 129 690, 129 704, 129 684 | 129 690 | 129 678, 129 678, 129 684 | 129 678 | 0 % |
| PT-94 | Low, at the junction: the traffic on the main thread, mean (ms) | 1.34, 1.31, 1.31 | 1.31 | 1.65, 1.17, 1.28 | 1.28 | -2 % |
| PT-94 | Low, at the junction: the traffic on the main thread, 95 % (ms) | 1.7, 1.76, 1.65 | 1.7 | 2.69, 1.54, 1.83 | 1.83 | +8 % |
| PT-94 | Low, at the junction: the median frame (ms) | 172, 173, 171 | 172 | 198, 161, 171 | 171 | -1 % |
| PT-95 | the houses of today: the heap at the start (MB) | 449, 450, 449 | 449 | 470, 470, 469 | 470 | +5 % |
| PT-95 | the houses of today: the heap 20 s after the ground (MB) | 557, 557, 557 | 557 | 576, 576, 576 | 576 | +3 % |
| PT-95 | the houses of today: the nodes 20 s after the ground | 12 318, 12 318, 12 318 | 12 318 | 12 318, 12 318, 12 318 | 12 318 | 0 % |
| PT-95 | the houses of today: first frame (s) | 16.2, 15.9, 16 | 16 | 14.5, 15.1, 15.3 | 15.1 | -6 % |
| PT-95 | the houses of the data: the heap at the start (MB) | 468, 468, 468 | 468 | 492, 488, 489 | 489 | +4 % |
| PT-95 | the houses of the data: the heap 20 s after the ground (MB) | 608, 608, 608 | 608 | 627, 627, 627 | 627 | +3 % |
| PT-95 | the houses of the data: the nodes 20 s after the ground | 15 128, 15 128, 15 128 | 15 128 | 15 128, 15 128, 15 128 | 15 128 | 0 % |
| PT-95 | the houses of the data: first frame (s) | 16.2, 16.7, 16.7 | 16.7 | 15.3, 15.4, 15.4 | 15.4 | -8 % |
| PT-95 | the houses of today, again: the heap at the start (MB) | 450, 449, 450 | 450 | 470, 470, 470 | 470 | +4 % |
| PT-95 | the houses of today, again: the heap 20 s after the ground (MB) | 557, 557, 557 | 557 | 576, 576, 576 | 576 | +3 % |
| PT-95 | the houses of today, again: the nodes 20 s after the ground | 12 318, 12 318, 12 318 | 12 318 | 12 318, 12 318, 12 318 | 12 318 | 0 % |
| PT-95 | the houses of today, again: first frame (s) | 16, 16, 16.2 | 16 | 15.1, 14.7, 15.8 | 15.1 | -6 % |
| PT-96 | run 1, at 0.77 m/s: the most slide of a foot (cm) | 1, 1.2, 1.4 | 1.2 | 1.2, 1.8, 1.3 | 1.3 | +8 % |
| PT-96 | run 1, at 1.16 m/s: the most slide of a foot (cm) | 1.2, 1.6, 1.1 | 1.2 | 1.5, 1.3, 1.4 | 1.4 | **+17 %** |
| PT-96 | run 1, at 1.39 m/s: the most slide of a foot (cm) | 1.1, 1.2, 1.2 | 1.2 | 1.1, 1, 1.2 | 1.1 | -8 % |
| PT-96 | run 2, at 0.77 m/s: the most slide of a foot (cm) | 1.6, 1.7, 1.7 | 1.7 | 1.2, 1.6, 1.5 | 1.5 | -12 % |
| PT-96 | run 2, at 1.16 m/s: the most slide of a foot (cm) | 1.6, 1.5, 1.4 | 1.5 | 1.2, 1.6, 1.6 | 1.6 | +7 % |
| PT-96 | run 2, at 1.39 m/s: the most slide of a foot (cm) | 1.4, 1.4, 1.6 | 1.4 | 1.6, 1.6, 1.4 | 1.6 | +14 % |
| PT-96 | run 3, at 0.77 m/s: the most slide of a foot (cm) | 1.6, 1.7, 1.5 | 1.6 | 1.3, 1.6, 1.5 | 1.5 | -6 % |
| PT-96 | run 3, at 1.16 m/s: the most slide of a foot (cm) | 1.6, 1.5, 1.5 | 1.5 | 1.7, 1.5, 1.6 | 1.6 | +7 % |
| PT-96 | run 3, at 1.39 m/s: the most slide of a foot (cm) | 1.6, 1.6, 1.5 | 1.6 | 1.6, 1.6, 1.3 | 1.6 | 0 % |

The slowest chunk of PT-37 changes much between rounds with the same engine (189 ms to 629 ms in run 3 with 4.7.2), thus I do not compare it at 15 %. The draw calls, the triangles, and the nodes are the same with the two engines. The heap of PT-95 is 19 MB to 24 MB larger with 4.8 (+3 % to +5 %).

### The finding: PT-96, the man at 1.16 m/s (+15 %)

One number of the table is worse by more than 15 %: in PT-96 run 1 (the man), at 1.16 m/s, the most slide of a foot has the median 1.24 cm with 4.7.2 (1.24, 1.57, 1.08 cm in the three rounds) and 1.43 cm with 4.8 (1.47, 1.28, 1.43 cm): +15.3 %. The table gives the values to 1 mm, thus it shows 1.2 cm and 1.4 cm. At 0.77 m/s the same man has +14.8 % (1.15 cm and 1.32 cm). The limit of PT-96 is 3 cm, and all the runs passed.

To find the cause, I ran PT-96 run 1 (`walk_feet --only-phase=1`) ten times with each engine, by turns (4.7.2, then 4.8, ten times), on the same computer and on the same day (04:35 to 04:57 UTC). The 4.7.2 tree was `525f2f89d983` in a separate folder with its own 4.7.2 import. All 20 runs passed.

| Speed | 4.7.2: median (lowest to highest) of 10 runs | 4.8: median (lowest to highest) of 10 runs | Change |
|---|---|---|---|
| 0.77 m/s | 1.27 cm (1.16 to 1.66) | 1.30 cm (1.11 to 1.75) | +2 % |
| 1.16 m/s | 1.38 cm (1.06 to 1.53) | 1.27 cm (1.17 to 1.46) | -8 % |
| 1.39 m/s | 1.19 cm (0.99 to 1.53) | 1.16 cm (0.94 to 1.25) | -3 % |

**The cause** is the spread of the measure, not the engine: with the same engine, the slide of one walker at one speed changes by up to 0.5 cm between runs (the frames of the workspace are long, 3 to 9 frames each second, and the slide depends on the times of the frames; report 0033, D-0033-01). Three rounds do not give a median that is stable to 15 % for a number of about 1.3 cm. With ten runs of each engine, the man at 1.16 m/s slides less with 4.8.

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

Then I deployed the web build of 4.8 to `https://chore-0034-godot-4-8-vung-tau.fifo.workers.dev` (`BRANCH=chore/0034-godot-4-8 tools/web/deploy.sh`) and ran the same PT-85 two times. The first build (`45eea7dd341a`) had F3 (section 4): a script error at the start, and no quality preset. After the correction of F3, I deployed the build `0249d5798120` and ran PT-85 two times again.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, 4.8 with F3 (`45eea7dd341a`), run 1 | 31.6 s | 40.7 s | 303 m | 325 ms / 654 ms | – | – | **660 ms** / **589 ms** (575 ms) | 713 MB (1 803 MB) | FAIL (R18, the script error of F3) |
| `ba_cu_traffic`, 4.8 with F3 (`45eea7dd341a`), run 1 | 33.7 s | 72.4 s | 306 m | 348 ms / 957 ms | 188, 50.1 s, 3 216 ms, 60 | 6.4 % | **941 ms** / 487 ms (598 ms) | 799 MB (2 156 MB) | FAIL (R18, the script error of F3) |
| `ba_cu_no_traffic`, 4.8 with F3 (`45eea7dd341a`), run 1 | 32.1 s | 68.5 s | 303 m | 324 ms / 867 ms | 184, 48.8 s, 7 ms, 0 | 0 % | **699 ms** / 522 ms (574 ms) | 936 MB (2 155 MB) | FAIL (R18, the script error of F3) |
| `bai_truoc_ride`, 4.8 with F3 (`45eea7dd341a`), run 2 | 32.6 s | 42.6 s | 300 m | 340 ms / 769 ms | – | – | **707 ms** / 580 ms (590 ms) | 848 MB (1 942 MB) | FAIL (R18, the script error of F3) |
| `ba_cu_traffic`, 4.8 with F3 (`45eea7dd341a`), run 2 | 33.5 s | 71.9 s | 305 m | 380 ms / 914 ms | 183, 48.8 s, 3 477 ms, 60 | 7.1 % | **949 ms** / 453 ms (630 ms) | 799 MB (2 158 MB) | FAIL (R18, the script error of F3) |
| `ba_cu_no_traffic`, 4.8 with F3 (`45eea7dd341a`), run 2 | 33.6 s | 70.5 s | 301 m | 343 ms / 779 ms | 188, 49.9 s, 6 ms, 0 | 0 % | **687 ms** / **643 ms** (593 ms) | 936 MB (2 163 MB) | FAIL (R18, the script error of F3) |
| `bai_truoc_ride`, 4.8 (`0249d5798120`), run 1 | 34.8 s | 45.8 s | 301 m | 240 ms / 627 ms | – | – | **623 ms** / **516 ms** (490 ms) | 744 MB (1 835 MB) | FAIL (R18) |
| `ba_cu_traffic`, 4.8 (`0249d5798120`), run 1 | 35.4 s | 60.3 s | 302 m | 265 ms / 1034 ms | 206, 51.2 s, 3 836 ms, 60 | 7.5 % | **982 ms** / 497 ms (515 ms) | 801 MB (2 217 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, 4.8 (`0249d5798120`), run 1 | 34.8 s | 63.2 s | 306 m | 240 ms / 870 ms | 205, 48.9 s, 10 ms, 0 | 0 % | **711 ms** / 420 ms (490 ms) | 938 MB (2 230 MB) | FAIL (R18) |
| `bai_truoc_ride`, 4.8 (`0249d5798120`), run 2 | 33.6 s | 42.7 s | 305 m | 227 ms / 619 ms | – | – | **623 ms** / **489 ms** (477 ms) | 797 MB (1 915 MB) | FAIL (R18) |
| `ba_cu_traffic`, 4.8 (`0249d5798120`), run 2 | 35.7 s | 67.9 s | 303 m | 251 ms / 815 ms | 205, 50.7 s, 3 491 ms, 60 | 6.9 % | **809 ms** / 444 ms (501 ms) | 800 MB (2 252 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, 4.8 (`0249d5798120`), run 2 | 37.2 s | 71.5 s | 304 m | 232 ms / 709 ms | 204, 47.7 s, 8 ms, 0 | 0 % | **737 ms** / 401 ms (482 ms) | 763 MB (2 056 MB) | FAIL (R18) |

The four runs of the build `0249d5798120` were after the two runs of 4.7.2 (03:00 to 03:30 UTC), at 05:20 to 05:45 UTC. Some numbers were worse by more than 15 % than the 4.7.2 rows of the morning: the median frame of `bai_truoc_ride` (234 ms and 203 ms, the means of two runs), and the longest frame of the pack `models` on `ba_cu_traffic` (896 ms and 760 ms). Thus I ran PT-85 on the two builds again, one after the other, in the order 4.7.2, 4.8, 4.8, 4.7.2, 4.7.2, 4.8, from 05:50 to 06:24 UTC (three runs of each engine). No old Godot process, no other test on the computer. The table gives the median of the three runs of each engine, and the lowest and the highest value.

| Page | Number | 4.7.2: median (lowest–highest) | 4.8: median (lowest–highest) | Change |
|---|---|---|---|---|
| `bai_truoc_ride` | First frame | 33.0 s (32.9–34.0) | 31.9 s (31.8–32.8) | -3 % |
| `bai_truoc_ride` | Can move | 42.5 s (42.5–43.5) | 41.5 s (41.2–41.9) | -2 % |
| `bai_truoc_ride` | Median frame | 230 ms (219–239) | 220 ms (210–224) | -4 % |
| `bai_truoc_ride` | Longest frame | 654 ms (591–705) | 648 ms (564–783) | -1 % |
| `bai_truoc_ride` | Pack models: longest frame (R18) | 650 ms (606–695) | 575 ms (571–576) | -12 % |
| `bai_truoc_ride` | Pack people: longest frame (R18) | 482 ms (470–518) | 527 ms (433–652) | +9 % |
| `bai_truoc_ride` | Heaps at the end (R16) | 672 MB (664–673) | 799 MB (797–932) | +19 % |
| `bai_truoc_ride` | Page at the end | 1 862 MB (1 852–1 872) | 1 921 MB (1 917–2 040) | +3 % |
| `ba_cu_traffic` | First frame | 33.3 s (33.1–35.6) | 33.3 s (33.3–33.3) | +0 % |
| `ba_cu_traffic` | Can move | 61.6 s (57.3–70.0) | 61.5 s (61.2–61.9) | -0 % |
| `ba_cu_traffic` | Median frame | 245 ms (241–257) | 240 ms (237–245) | -2 % |
| `ba_cu_traffic` | Longest frame | 800 ms (766–826) | 789 ms (775–818) | -1 % |
| `ba_cu_traffic` | Pack models: longest frame (R18) | 848 ms (781–920) | 751 ms (734–779) | -11 % |
| `ba_cu_traffic` | Pack people: longest frame (R18) | 446 ms (440–504) | 436 ms (308–461) | -2 % |
| `ba_cu_traffic` | Heaps at the end (R16) | 776 MB (758–792) | 799 MB (799–800) | +3 % |
| `ba_cu_traffic` | Page at the end | 2 220 MB (2 173–2 262) | 2 244 MB (2 216–2 248) | +1 % |
| `ba_cu_traffic` | Traffic in the frame time (D11) | 7.0 % (6.7–7.0) | 6.7 % (6.6–6.8) | -4 % |
| `ba_cu_no_traffic` | First frame | 33.5 s (33.4–36.1) | 33.9 s (33.2–34.6) | +1 % |
| `ba_cu_no_traffic` | Can move | 63.6 s (61.5–71.3) | 63.7 s (58.4–68.5) | +0 % |
| `ba_cu_no_traffic` | Median frame | 229 ms (223–239) | 233 ms (193–252) | +1 % |
| `ba_cu_no_traffic` | Longest frame | 696 ms (690–749) | 765 ms (734–788) | +10 % |
| `ba_cu_no_traffic` | Pack models: longest frame (R18) | 636 ms (294–688) | 694 ms (321–793) | +9 % |
| `ba_cu_no_traffic` | Pack people: longest frame (R18) | 485 ms (451–499) | 361 ms (314–459) | -26 % |
| `ba_cu_no_traffic` | Heaps at the end (R16) | 807 MB (752–807) | 747 MB (747–763) | -7 % |
| `ba_cu_no_traffic` | Page at the end | 2 140 MB (2 074–2 144) | 2 068 MB (2 042–2 073) | -3 % |
| `ba_cu_no_traffic` | Traffic in the frame time (D11) | 0.0 % (0.0–0.0) | 0.0 % (0.0–0.0) | +0 % |

With the runs one after the other, the median frame, the frames of the packs (R18), the first frame, and "can move" of 4.8 are the same as with 4.7.2 or better. The numbers of the first runs of the build `0249d5798120` were worse because of the time of the runs, not because of the engine: the same build had its first frame at 33.6 s to 37.2 s at 05:20 and at 31.8 s to 34.6 s at 05:50, and the first frame of 4.7.2 was 34.2 s to 36.4 s at 03:00 and 32.9 s to 36.1 s at 05:50.

### The finding: the heaps at the end of the ride on Bãi Trước (R16, +19 %)

One number of PT-85 is worse by more than 15 % with the runs one after the other: the heaps of the engine and of JavaScript at the end of the ride on Bãi Trước (R16), 672 MB with 4.7.2 and 799 MB with 4.8 (+19 %). The limit of R16 is 1 000 MB, and all the runs passed (the highest: 938 MB with 4.8, `ba_cu_no_traffic`, run 1 on `0249d5798120`).

The number has two parts (`tools/web/page.js`, `vt.times()`): the size of the memory of the engine (the WebAssembly memory) and the used JavaScript heap.

- **The memory of the engine.** It does not get smaller, and it grows in steps of 20 % (344 MB, 412 MB, 495 MB). At the first frame it is 344 MB with the two engines. I sampled it each 2 s during four more rides on Bãi Trước (4.7.2, 4.8, 4.8, 4.7.2, with a copy of `pt85.js` that I did not keep). With 4.8, it grows from 412 MB to 495 MB at 136 m to 247 m of the ride. In all the rides of this day, the memory of the engine at the end was 495 MB in 7 of 7 rides with 4.8, and 412 MB in 6 of 6 full rides with 4.7.2 (one more ride of 4.7.2 stopped at 232 m for 10 minutes, and its memory grew to 495 MB there). On Ba Cu it is 495 MB with the two engines.
- **The JavaScript heap.** It changes with the garbage collection: in one ride it goes from 257 MB to 438 MB. At the end it was 249 MB to 440 MB with 4.8 (median 302 MB) and 251 MB to 318 MB with 4.7.2 (median 260 MB).

**The cause:** the engine of 4.8 needs a bit more memory than the engine of 4.7.2 on the ride on Bãi Trước. The peak is just above 412 MB, thus the WebAssembly memory grows one more step, and the number gets 83 MB more. The step of 20 % makes a small change of the use into a large change of the number. I did not find which part of the engine uses more memory: Godot counts its memory only in a debug build, and I did not make a debug web build. The two web builds also have a different Emscripten (4.0.20 for 4.7.2, 6.0.12 for 4.8). The JavaScript heap adds about 40 MB more at the end in 2 of 3 runs, but its spread in one ride is larger than that.

I did not merge plan 0034: two numbers of D2 are worse by more than 15 % (PT-96 in the table, and R16 on Bãi Trước), and the merge waits for my decision. My decision (2026-12-18): I accept the two numbers (report 0034, D-0034-02 and D-0034-03). The merge waits only for the correction of D-0034-01 (section 5).

## 2. D3: the notes of AGENTS.md section 5, tested again

I tested each note of AGENTS.md section 5 that depends on the engine with 4.7.2 and with 4.8, on 2026-12-15, on the computer of section 1. Each probe was a small script (`godot --headless -s`) or a play test that I did not keep in the repository. The notes in AGENTS.md now say "still true with 4.8 (2026-12-15)" or what changed.

| Note | The probe | 4.7.2 | 4.8 | The note now |
|---|---|---|---|---|
| The Mobile renderer can stop with an empty shader cache; `max_threads=16` | PT-75 (`showcase_people`) with no `shader_cache` and no `vulkan` in `user://` | with no `max_threads=16`: 4 of 4 runs stopped at 300 s | with no `max_threads=16`: 4 of 4 runs passed; with it: 5 of 5 passed | Not seen with 4.8 in 4 runs; the setting stays. |
| The pipeline cache writes no file to `user://vulkan/` | the folder after a run | – | no file (74 files in `shader_cache`) | Still true. |
| No import of `EXT_mesh_gpu_instancing`; the plugin `addons/gpu_instancing/` | a glTF with the extension, with no plugin; the import and `GLTFDocument` | 4 `MeshInstance3D`, no `MultiMeshInstance3D` | the same | Still true. |
| The headless renderer does not keep `MultiMesh.set_instance_transform()`, but keeps `MultiMesh.buffer` | `--headless` | buffer of 0 floats after `set_instance_transform()`; 24 floats after `buffer =`, also after a save and a load | the same | Still true. |
| The name suffixes of the glTF import (`_wheel`) | `cub_50.glb` with the default options | 2 `VehicleWheel3D` | the same | Still true. |
| `Logger` and `OS.add_logger()` | `ClassDB` | there | there | Still true. |
| `HTTPRequest.download_file` writes 0 bytes on the web | `check.js --packtest` on the two web builds of section 1 | the way "file": 0 bytes, "load_resource_pack() returned false"; the way "memory": 2 090 440 bytes, the scene loads | the way "file": 2 090 184 bytes, the scene loads | Changed: with 4.8 the file has its bytes. The page still gives the packs to the engine. |
| The occlusion warning of the web engine | the console of PT-85 on the two web builds | "Occlusion culling is disabled at build-time" on the pages of Ba Cu | the same | Still true. |
| The sun shadow of the Compatibility renderer under llvmpipe: three times too bright | the hẻm from above at 12:00, Low, shadow on and off | 0.4 % near white in the lower half with and with no shadow; mean 0.63 and 0.55 | the same | Not true now with the two engines; the web build keeps the shadow off. |
| A quit in the first seconds does not end the process | 14 quits after 2, 5, 10, and 30 frames of the Vũng Tàu world | all ended in 7 s to 12 s | all ended in 7 s to 12 s (the first start: 54 s, the shaders) | Not seen with the two engines; the wait of 1 s stays. |
| A 3D scene with shadows under `xvfb-run` and `opengl3`, a PNG screenshot | the pictures of the shadow probe | yes | yes | Still true. |
| GUT 9.7.1 | `tools/test.sh` | 344 of 344 | 344 of 344 (after F1) | Still true. |
| A 16-bit PNG loads as 8 bits | `Image.load()` | `FORMAT_L8` | `FORMAT_L8` | Still true. |
| `decompress_dynamic(-1, COMPRESSION_DEFLATE)` reads zlib | a zlib stream | yes | yes | Still true. |
| `Vector2` has 32-bit floats | 100 000 001 in a `Vector2` | 100 000 000 | 100 000 000 | Still true. |
| `Camera3D.project_ray_normal()` and the frustum offset | the ray of the middle pixel with an offset | no offset | no offset | Still true. |
| "Could not set V-Sync mode" at each start | a start with each renderer | only with `opengl3` | only with `opengl3` | Changed: only the Compatibility renderer. |
| `--audio-driver Dummy` and ALSA | a start with `Dummy` and with the audio of the system | 0 and 9 ALSA lines | 0 and 9 ALSA lines | Still true. |
| A packed array in a Dictionary or an Array is a copy when it changes | 12 cases (`append()`, `resize()`, one item; typed and untyped) | the array in the container changed in each case | the same | Not true, also with 4.7.2; the note changed. |
| The export of the iOS Xcode project on Linux | the job "iOS Xcode project" of CI | passed | passed | Still true (F2 for the build of that project). |
| GitHub release downloads (Godot, the templates) | `tools/setup.sh --templates` | – | downloaded | Still true. |

## 3. D4: the sea, the shortcut of full screen, and the exports

### The sea at 12:00 and at 18:00

I made the pictures with a play test that I did not keep in the repository, at 1280×720 on the computer of section 1, on 2026-12-15 between 04:57 and 05:10 UTC: 4.8 on the tree `deed03e2`, then 4.7.2 on the tree `525f2f89d983`. The play test starts the Vũng Tàu world at the hour, flies to the middle of Bãi Trước, and makes two pictures: "sand" (the eye 1.6 m above the sand, to the sea) and "above" (15 m above the sand, down to the sea). It does this with each renderer: Mobile (the default quality), Forward+ (High), and Compatibility (Low).

Each file has the two views. In each view, 4.7.2 is on the left and 4.8 is on the right.

| Renderer | 12:00 | 18:00 |
|---|---|---|
| Mobile | [mobile_1200.jpg](godot-4-8/sea/mobile_1200.jpg) | [mobile_1800.jpg](godot-4-8/sea/mobile_1800.jpg) |
| Forward+ | [forward_plus_1200.jpg](godot-4-8/sea/forward_plus_1200.jpg) | [forward_plus_1800.jpg](godot-4-8/sea/forward_plus_1800.jpg) |
| Compatibility | [compatibility_1200.jpg](godot-4-8/sea/compatibility_1200.jpg) | [compatibility_1800.jpg](godot-4-8/sea/compatibility_1800.jpg) |

The difference of the two engines, from the full PNG pictures: the mean of the difference of each pixel (0 is the same picture, 1 is black against white), and the part of the pixels with a difference of more than 10 %.

| Renderer, hour | Sand: mean | Sand: more than 10 % | Above: mean | Above: more than 10 % |
|---|---|---|---|---|
| Mobile, 12:00 | 0.0013 | 0.0 % | 0.0034 | 0.0 % |
| Mobile, 18:00 | 0.0141 | 3.7 % | 0.0185 | 1.3 % |
| Forward+, 12:00 | 0.0010 | 0.0 % | 0.0023 | 0.0 % |
| Forward+, 18:00 | 0.0039 | 0.0 % | 0.0057 | 0.0 % |
| Compatibility, 12:00 | 0.0025 | 0.0 % | 0.0079 | 0.0 % |
| Compatibility, 18:00 | 0.0121 | 2.4 % | 0.0143 | 0.2 % |

What I see:

- The color of the sea, the sky, the sand, and the light of the hour are the same with the two engines. I see no change of the water shader, the fog, or the sky.
- The sea reads `hint_depth_texture` (plan 0034, section 3). The shallow water near the sand and the line of the shore are the same with the two engines. The game has no MSAA (`msaa_3d=0`, and `Quality` does not change it), thus the change of `access_resolved_depth` does not touch the sea.
- The larger differences at 18:00 are the waves: they are not at the same place in the two pictures, because the time of the waves is not the same when the play test makes the picture. The pixels with a difference are on the crests of the waves and on the reflection of the sun.
- The boats, the jetty, and the shore are at the same places.
- The line on the sea in the Forward+ picture "above" at 12:00 is in the two pictures. It is not new.
- At the end of the two Compatibility runs, the two engines write "Texture with GL ID of 133: leaked 349524 bytes" (and the ID 134). This is not new.

### The shortcut of full screen

Godot 4.8 adds the project setting `display/window/size/enable_toggle_fullscreen_shortcut` (on by default) and the input action `ui_toggle_fullscreen` (Alt+Enter). 4.7.2 has neither. I tested the keys with a play test that I did not keep, on the two engines, at 1280×720, on 2026-12-15 at 05:07 UTC.

| The step | 4.7.2 | 4.8 |
|---|---|---|
| The start | windowed; the setting "Full screen" of the game off | the same |
| Alt+Enter | windowed | full screen; the setting of the game stays off |
| Alt+Enter again | windowed | windowed |
| Enter (no Alt) | windowed | windowed |
| Tab (the phone) | the phone opens | the phone opens |
| Alt+Enter with the phone open | windowed; the phone stays open | full screen; the phone stays open |

The shortcut does not take a key of the game: Enter and Tab do the same thing with the two engines. But the setting "Full screen" in the phone of the game does not follow the shortcut. After Alt+Enter, the window is full screen and the setting says off. From the code (`_apply_window_mode()` in `scenes/main.gd`), when the player then changes a setting in the phone, the game makes the window windowed again. I did not test that step. I did not change this, because a change is a new feature of 4.8 (plan 0034, section 7). It waits for my decision (section 5).

**The correction (report 0034, D-0034-01, 2026-12-19).** First I added a step to the end of run 3 of PT-16 (`fp_settings`). In the Settings app, the step presses Alt+Enter with a key event (`InputEventKey`, Enter with `alt_pressed`; `PlaytestDriver.key()` has the argument `alt` now). Then it checks that the window is full screen only when the setting "Fullscreen" is on, and that Alt+Enter changes no setting. Then it taps "Invert" two times (the setting changes and goes back), and checks the window and the setting after each tap. With 4.8 and no correction, the step failed at 1280×720:

```
[playtest] ok   key Alt+Enter
[playtest] FAIL expect: after Alt+Enter the window is full screen and the setting Fullscreen is off
[playtest] ok   tap settings.invert
[playtest] ok   tap settings.invert
PLAYTEST FAIL fp_settings phase 3
```

The checks after the taps passed: the first tap made the window windowed again (`Main._apply_window_mode()`), as report 0034 says. Then I set `display/window/size/enable_toggle_fullscreen_shortcut=false` in `project.godot`. PT-16 passed at its two sizes, 1280×720 (144 s) and 2400×1080 (192 s): after Alt+Enter the window stays windowed, as with 4.7.2. I did not make the shortcut follow the setting: that is a feature for a later plan.

The other change of input in the guide is the auto-calibration of the gyroscope of a gamepad. The game reads only the gyroscope of the phone (`Input.get_gyroscope()` in `scripts/sensor_source.gd`), not that of a gamepad. I have no phone in the workspace, thus I did not test the gyroscope.

### The exports of CI

The Export workflow does not start on a push to a `chore/` branch. I started it by hand two times on the branch.

| Job | 4.7.2 (`main`, run 49358342347) | 4.8 (`3e51beeb`, run 49454695855) | 4.8 (`deed03e2`, run 49456787808) |
|---|---|---|---|
| Desktop builds (Windows, macOS universal, Linux) | passed | passed | passed |
| macOS look build | passed | passed | passed |
| Android debug APK | passed | passed | passed |
| iOS Xcode project | passed | passed | passed |
| iOS Simulator build | passed | failed (F2) | – |
| iOS build (device, no signature) | – | – | passed (F2) |
| Web | passed | passed | passed |

The sizes of the files of `main` and of `deed03e2` are not from the same tree (plan 0033 is not in that `main`), thus I do not compare them. The macOS look build of the tree of plan 0033 with 4.7.2 (run 49442757832) is 293.1 MB; with 4.8 it is 291.3 MB.

## 4. The failures on 4.8

I ran all the unit tests (`tools/test.sh`) with 4.8 after a full import with no `.godot` folder: 343 of 344 tests passed. GUT 9.7.1 runs on 4.8, thus D5 is not necessary. After the corrections of F1 and F3 (with three new tests), the unit tests of CI passed: 346 of 346 (run 49473503539, on `c2f6ac76`). The first import of 4.8 and of 4.7.2 gives the same four errors: the project font loads before its import (`BeVietnamPro-Regular.ttf`).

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

### F3: the web build loads no quality preset (PT-85, D6)

- **What failed.** PT-85 on the first web build of 4.8 (`45eea7dd341a`, two runs): the check "no script error or engine error in the console" failed on each page. The console has "Parse Error: Identifier "RenderingDevice" not declared in the current scope" at `res://scripts/quality.gd:30` and `:32`, then "Failed to compile depended scripts" for `save_format.gd`, `game_state.gd`, `web_packs.gd`, `world_model.gd`, `tube_house.gd`, `content_checker.gd`, and `content.gd`, and "Failed to load script "res://autoload/content.gd"". The game started and the ride went 300 m, but the median frame was 324 ms to 380 ms (202 ms to 232 ms with 4.7.2 on the same day, section 1). The CI play tests do not run the web build, thus CI did not see this.
- **The cause, in the engine.** The web build of 4.8 has no class `RenderingDevice` and no class of the renderers that use it: 33 classes of the web build of 4.7.2 are not there (`ClassDB.class_exists("RenderingDevice")` is false). `Quality.default_preset()` named `RenderingDevice.DEVICE_TYPE_DISCRETE_GPU` and `DEVICE_TYPE_INTEGRATED_GPU`, thus `quality.gd` did not compile in the web build. A function of a script that does not compile gives an empty value, with no other error. Thus `Quality.apply()` did nothing on the web: the preset Low did not set the render scale 0.75, the distance of the shadow, or the other values.
- **The small project.** [`godot-4-8/web-rendering-device/`](godot-4-8/web-rendering-device/README.md): an autoload that calls a class with the same `match` as `Quality.default_preset()`. With 4.7.2, the web build writes "Kind.preset() = low". With 4.8, it writes the parse error and "Kind.preset() = " with an empty value.
- **The tests.** `tests/unit/test_web_classes.gd` fails when a script that the preset Web exports names one of the 33 classes. Before the correction, it failed on `quality.gd` lines 30 and 32. `test_quality.gd` compares the new constants of `Quality` with the values of `RenderingDevice` on a computer.
- **The work-around.** `Quality` keeps the two values in its own constants (`DEVICE_INTEGRATED_GPU := 1`, `DEVICE_DISCRETE_GPU := 2`). No other script of the game names one of the 33 classes.

## 5. What waits for my decision

- **The merge of plan 0034.** Two numbers of D2 are worse by more than 15 % (section 1): PT-96, the man at 1.16 m/s (+15.3 % in three rounds; −8 % in ten runs of each engine), and R16 at the end of the ride on Bãi Trước (+19 %: one more step of the WebAssembly memory; R16 passes). The branch has all the corrections (F1, F2, F3). **My decision (2026-12-18):** I accept the two numbers (report 0034, D-0034-02 for PT-96 and D-0034-03 for R16). The merge waits only for the correction of D-0034-01.
- **The shortcut of full screen** (section 3, report 0034, D-0034-01). With 4.8, Alt+Enter makes the window full screen, but the setting "Full screen" of the game stays off, and a change of a setting in the phone makes the window windowed again. My decision (2026-12-18): the shortcut is off in this plan (`display/window/size/enable_toggle_fullscreen_shortcut=false`), and a step of PT-16 finds the defect. Done on 2026-12-19 (section 3). A shortcut that follows the setting is a feature for a later plan.
- **The iOS Simulator build** (F2). CI now builds for a device. A simulator build needs new templates of Godot.
- **The packs on the web** (section 2). With 4.8, `HTTPRequest.download_file` writes the file on the web. The page still gives the packs to the engine; a later plan can use `download_file`.
