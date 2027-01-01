# Report 0036: the whole town, step by step

| Field | Value |
|---|---|
| Plan | [0036](../plans/0036-whole-town.md) |
| Branch | `feat/0036-whole-town` |
| Steps | 1: the fronts of the whole town (2026-12-23). 2: one system. 3: the ground. 4: the life of the streets. 5: the known places (2026-12-24) |
| Pictures | `docs/playtests/0036/`: the same streets before and after, on Low, at 09:30, 1280 × 720 |

All the numbers are from this computer (a software renderer), on Low, if a line does not say another place. The numbers of the web are in the last part of each step.

**The merges and the deploys.** Each head had CI green two times before its merge, and `main` had CI green before its deploy to https://vung-tau.fifo.workers.dev. The live check opens this address one time on Ba Cu at 17:00 in a new browser, 1280 × 720.

| Step | Head: Test (two times), Export | On `main`: Test, Export | Deployed build | Live check: first frame, can move | Heap, most draw calls, most triangles |
|---|---|---|---|---|---|
| 1 | 51503484613, 51503484482 | `7e2cbdbd`: 51539549567, 51539549575 | `7e2cbdbdae57` | 24.8 s, 36.4 s | 495 MB, 386, 251 389 |
| 2 | 51533849962, 51533849996 | `3cef34bb`: 51568217852, 51568217528 | `3cef34bb044c` | 22.3 s, 28.0 s | 495 MB, 319, 216 316 |
| 3 | 51534696618, 51534696689 | `5f36c04f`: 51570142843, 51570142879 | `5f36c04fdbd2` | 30.1 s, 39.1 s | 495 MB, 319, 215 088 |
| 4 | 51608302481, 51608302835 | `71f1b4b1`: 51633664805, 51633664784 | `71f1b4b1289b` | 24.4 s, 29.4 s | 495 MB, 323, 208 801 |
| 5 | 51676059351, 51676059357 | `c6824b36`: 51699898338, 51699898339 | `c6824b3676a3` | 21.3 s, 25.7 s | 495 MB, 322, 214 445 |

One start over the network changes by several seconds from one time to the next. The pairs of each section compare the steps.

## 1. Step 1: each house has a front (R1 to R6)

**What is worse than before.**

- **The web start on Ba Cu.** I can move 9.9 % later than with `look=old` (mean of 17 pairs on one day; the limit is 10 %), and 3.2 s later than on `main` (33.2 s against 30.0 s, four pairs). The last 12 pairs alone are over the limit (+12.6 %). The cause is the old houses of the 12 streets (D-0035-13): on `main` they had +12.7 % too. Step 2 removes them, and has +6.3 %.
- **The web ride on Ba Cu at 17:00** had one frame of 317 043 triangles in one ride and 301 611 in another ride (292 259 in the third, 297 608 on the branch before). The views of PT-69 and PT-99 stay in the budget. The shared parts have at most 15 200 of them; the old houses of Ba Cu have the most. Step 2 has at most 253 533 on the same ride.
- **The longest frame just after "can move" on Ba Cu** was 1.2 s and 1.3 s in two of 17 starts (at most 1.06 s on `main`).
- **The web pack** is 101.2 MB (98.7 MB before).
- **A view has more to draw:** +5 to +31 draw calls and +1 400 to +32 300 triangles in the views of the table below. All views stay in the budget.
- **The parked scooters on Low** now lose their small parts from 21 m (25 m before) and end at 150 m: with the houses, one place on Quang Trung was over 300 000 triangles (302 238).

**The data (R1, R4, R9).**

| What | Value | Limit |
|---|---|---|
| Buildings of the town | 46 507 | |
| With a front on a street or a hẻm | 46 361 (99.7 %) | 99 % |
| Lots (houses side by side) | 188 823 | |
| Signs (the kind of a shop, no real name) | 35 124 | |
| Buildings with more than 1 m² on the asphalt | 0 | 0 |
| Boxes that I cut at a road or a hẻm | 7 400 | |
| Boxes that are out (more than half on a road) | 120 | |
| Houses of two buildings side by side that are the same | 0 | |

**The parts (R3).** 14 ground floors, 12 upper floors, 10 roofs, and 8 things in front of a house, from the shapes of the house kit. A unit test compares the lists of the tool and the game.

**PT-99, the ride through the town.** I rode 13 400 m, and I was at the end of each part.

| Part | Draw calls (most, 600) | Triangles (most, 300 000) | Heap, MB | Plain walls (1 in 50) | Houses in a frame (4 ms) |
|---|---|---|---|---|---|
| Bãi Trước to Ba Cu | 440 | 269 510 | 588 | 0 of 57 | 3.46 ms |
| Ba Cu to Lê Hồng Phong | 382 | 257 513 | 589 | 0 of 123 | 3.55 ms |
| Trương Công Định | 331 | 129 543 | 581 | 0 of 144 | 3.53 ms |
| Six hẻm | 302 | 155 609 | 578 | 0 of 47 | 2.90 ms |
| Nguyễn An Ninh to Bình Giã | 334 | 149 012 | 576 | 0 of 153 | 1.90 ms |
| Bình Giã to Đường 2 Tháng 9 | 294 | 132 733 | 567 | 0 of 142 | 3.56 ms |
| Nguyễn Hữu Cảnh | 221 | 125 159 | 567 | 0 of 90 | 3.49 ms |
| Nguyễn An Ninh to Thùy Vân | 342 | 136 983 | 556 | 0 of 95 | 3.08 ms |
| Thùy Vân | 272 | 192 321 | 550 | 0 of 77 | 3.67 ms |
| Thùy Vân to Hạ Long | 204 | 185 635 | 551 | 0 of 55 | 3.52 ms |
| Hạ Long, south | 293 | 180 902 | 542 | 0 of 27 | 1.32 ms |
| Hạ Long to Bãi Trước | 415 | 289 703 | 556 | 0 of 78 | 2.61 ms |

- No bump into a building or a pole. One bump into a vehicle on Ba Cu in one of two runs: PT-91 and PT-98 test the traffic.
- Two steps of the ground stop the scooter: the junction of Lê Hồng Phong and Đường 2 Tháng 9 at (1386, −1101), where the ground drops 0.26 m, and Đường 3 Tháng 2 at (2539, −1647), 0.22 m. At the second place the scooter goes over the step in the last run. The test puts the rider 8 m farther when the scooter cannot go on. Step 3 (the ground) corrects them, and then a step is a failure.

**PT-100, solid walls (R6).** I walked and I rode into the fronts of 20 buildings on 20 streets. On foot I stand 0.45 m to 0.47 m before the wall, and the scooter stops 1.11 m to 1.16 m before it: 20 of 20.

**The same streets before and after.**

![Nguyễn An Ninh, Lê Hồng Phong, Bình Giã, Trương Công Định](0036/step1_streets_a.jpg)
![Nguyễn Hữu Cảnh, Hoàng Hoa Thám, Phan Chu Trinh, Nam Kỳ Khởi Nghĩa](0036/step1_streets_b.jpg)
![Thùy Vân, hẻm 139 Huyền Trân Công Chúa, Ba Cu, Lê Lợi](0036/step1_streets_c.jpg)

| Street | Draw calls, before → after | Triangles, before → after |
|---|---|---|
| Nguyễn An Ninh | 182 → 209 | 79 867 → 97 891 |
| Lê Hồng Phong | 193 → 224 | 111 765 → 122 429 |
| Bình Giã | 317 → 348 | 126 299 → 137 621 |
| Trương Công Định | 274 → 304 | 128 811 → 138 016 |
| Nguyễn Hữu Cảnh | 143 → 165 | 72 063 → 104 346 |
| Hoàng Hoa Thám | 154 → 184 | 83 395 → 92 817 |
| Phan Chu Trinh | 111 → 142 | 57 552 → 70 660 |
| Nam Kỳ Khởi Nghĩa | 245 → 273 | 101 386 → 112 158 |
| Thùy Vân | 164 → 177 | 135 187 → 136 915 |
| Hẻm 139 Huyền Trân Công Chúa | 178 → 209 | 85 432 → 93 639 |
| Ba Cu | 275 → 294 | 179 761 → 181 979 |
| Lê Lợi | 214 → 219 | 147 560 → 149 003 |

I looked at each picture. What I still see:

- Bare soil between the sidewalk and the houses, and in the hẻm: step 3.
- The plain green wall on Ba Cu is a house of the old way (`DataLots`), and Lê Lợi and Ba Cu do not change in this step: step 2.
- Near a wall, a roller door of one color can fill half of the view (the test of a flat picture counts at most 50 %).

**Failures in CI, and their corrections.** The first run of this step (51434713727, on `073b9462`) had four failures. Each one was a real defect of this step, and no limit changed:

| Job | Test | What was wrong | Correction |
|---|---|---|---|
| 158936414930 (part 5) | PT-62 `cau_da_jetty`, run 1 | The player stopped at (−313.9, 516.0): the walls are solid now, and the box `ee223844-010` stood on the deck of the jetty | The map tool cuts the way over the jetty out of the boxes (`jetty_ways()`), with a test |
| 158936415153 (part 8) | PT-74 `showcase_walk`, run 8 | The player stopped at (−297.4, 485.7): the same box closed the way from the path of the port to the jetty | The tool cuts this way too (`jetty_access()`), with a test |
| 158936415005 (part 4) | PT-57 `parked_rows`, run 1 | At 20 m the parked scooters were already flat pictures: I had put the range at 18 m | The range is 21 m |
| 158936415205 (part 2) | PT-68 `town_views`, run 1 | The towers had the saturation 0.14, the photo has 0.05 (at most 0.08 apart): the twin towers were orange, and one tower was cyan | A building of 25 m or more takes a color of the towers of the photos, with a test. The saturation is 0.08 now |

The second run (51456972635, on `b87181ac`) had one failure:

| Job | Test | What was wrong | Correction |
|---|---|---|---|
| 159012366165 (part 10) | PT-79 `street_houses`, 2400 × 1080, run 1 | All the steps were good, but the run took 301 s. The limit is 300 s. This play test took 488 s on `main`, 463 s on the branch before, and 447 s on `073b9462`: run 1 was always near its limit | The left side of the street is in two runs now, as the right side. No step and no limit changed |

The third run (51491769010, on `bdd9ddce`) had one failure:

| Job | Test | What was wrong | Correction |
|---|---|---|---|
| 159129107241 (part 9) | `town_pictures`, run 2 (the renderer of the web) | All the pictures were good, but at the end the engine wrote that two textures were still in memory. The defect is older than this plan: `main` has it too, and this run is the first play test of Vũng Tàu with the renderer of the web. The scene had the sky of the test street, the sky of Vũng Tàu replaced it before the first frame, and the renderer lost the two pictures of the first one (0.7 MB) | The main scene makes the sky of the test street only for the test street. The textures use 699 048 bytes less |

**Tests.** 405 unit tests of the game and 368 tests of the tools pass, and the four play tests of the table above pass.

**The web** (the build `bfaf80639de6` on the preview, and the same build from a server on this computer). The tables are in `docs/web/load.md`.

| What | Value | Limit |
|---|---|---|
| Ba Cu, "can move" against `look=old`, 17 pairs | 30.9 s → 33.9 s, **+9.9 %** | 10 % |
| Nguyễn An Ninh, "can move" against `look=old`, 6 pairs | 23.9 s → 24.5 s, +2.5 % | |
| The heaps at the end of the ride (PT-85) | 747 MB, 750 MB, 921 MB; 932 MB in the hẻm | 1 000 MB |
| The traffic on Ba Cu (D11) | 3.7 % | 10 % |
| The longest frame in the 8 s to 15 s after "can move", Ba Cu, 17 starts | 0.75 s to 1.29 s (0.6 s to 0.9 s on `main`, four starts) | |
| The same, Nguyễn An Ninh | 0.9 s to 1.0 s (2.3 s in the first build of this step) | |
| The same, Bãi Trước | 0.9 s to 1.0 s (1.2 s to 1.4 s on `main`, D-0035-19) | |

What I corrected on the web in this step:

- **The near parts were black and green on the web only.** The renderer of the web multiplies the color of a vertex by a color of the instance. When a MultiMesh has custom data and no colors, that color was (0, 1, 0, 1). My play tests use another renderer, and the numbers of the web were all good: only the pictures of the web showed it. The tint of a part is in `CUSTOM0` now. A unit test finds a shader that reads `COLOR` and `INSTANCE_CUSTOM` together, and `town_pictures` has a second run with the renderer of the web.
- **The first houses came in one frame of 2.3 s after "can move".** The web waits for the houses within 100 m now, and draws their two materials one time before I can move.
- **The first frame of the traffic** (D-0035-19): the traffic shows after all its parts drew one time, at most one new kind of material in a frame.
- **The far boxes of the 12 streets**: the start waits only for the boxes within 150 m.

![The renderer of the web on Low: the twelve streets](0036/step1_web.jpg)

PT-85 passes but for two checks. R18 (the longest frame while the pack `models` loads) fails as in all measures since plan 0032. The frames each second with the traffic are 89 % and 92 % of the frames without it in two rides (the check asks for 90 %).

## 2. Step 2: one system (R7, R8)

**What is worse than before.** The ride of PT-99 from Bãi Trước to Ba Cu has more triangles: 286 234 (269 510 after step 1, the limit is 300 000). On the web, the frames each second on Ba Cu with the traffic are 88 % of the frames without it (89 % and 92 % in step 1; the check of PT-85 asks for 90 %). The hanging plants and the water tanks of the houses on these 12 streets are different now: the shared parts choose them.

**What changed.** The 12 streets of `lots.json` are lots of the town now, as each other street. Their 1 383 lots keep their place, height, color, and sign. They replace 831 boxes of the map, and 340 rests of boxes stay behind them. `DataLots` does not build houses at run time any more: it lost 810 lines, and the tool that joined the houses into one mesh is gone.

| What | Before | After |
|---|---|---|
| Ride of PT-69 on Low, most triangles (300 000) | 287 420 | 240 645 |
| PT-99, Bãi Trước to Ba Cu, most triangles (300 000) | 269 510 | 286 234 |
| PT-99, Bãi Trước to Ba Cu, most draw calls (600) | 440 | 410 |
| PT-99, Bãi Trước to Ba Cu, heap | 588 MB | 565 MB |
| PT-99, Bãi Trước to Ba Cu, houses in a frame (4 ms) | 3.46 ms | 2.81 ms |
| Buildings with a front | 99.7 % | 99.7 % (47 254 of 47 399) |

**The same places before and after.**

![Lê Lợi at Ba Cu, Ba Cu, Lê Lai, Nguyễn Văn Trỗi](0036/step2_streets.jpg)
![Lê Lợi: the street, the houses at 8 m, from above, and a walk](0036/step2_le_loi.jpg)

I looked at each picture. The plain gray, brown, and green walls on Lê Lợi and Ba Cu are gone. The shops are open and have shelves, the towers have windows, and the houses far away have floors and doors. What I still see: bare soil at the houses on the corners of Lê Lợi and Nguyễn Văn Trỗi (step 3).

**Tests.** 400 unit tests of the game and 370 tests of the tools pass. PT-69, PT-90, PT-91, PT-92, PT-94, and PT-99 pass in the parts that ride through the old center.

**One failure in CI**, and its correction. The run 51504032054 (on `c646ee13`) was green the first time. In its second attempt it had one failure, and the run 51525330180 of step 3 (job 159238584578) had the same one:

| Job | Test | What was wrong | Correction |
|---|---|---|---|
| 159226078735 (part 4) | PT-33 `geo_views`, run 1 | "The ground is ready" took more than 30 s after the first frame. The same wait took 2 s to 19 s on `main`: the test had luck there. In each frame, the showcase of Bãi Trước took all the time that was left for the start, so the far ground got one tile in a frame. When the showcase was ready first, 11 more chunks of the town came | On a computer, the showcase takes one step and then the next pass comes in the same frame (`VungTau.showcase_pass_ms()`). After "can move", the ground comes before the showcase, and the work may take as long as the draw of the last frame. The wait is 2.0 s to 2.6 s in seven runs of seven (17 s before, while other programs ran) |
| (no failure yet) | The same test, the view from Núi Lớn | After step 1, the town builds only the chunks in its range, one in a frame. With frames of 500 ms the view waited 49 s; the limit is 60 s | The town takes the done chunks first, and builds more at the same time when the draw is slow (`TownField.chunks_at_once()`): 23 s before, 9 s now. At 60 frames each second it stays at 2 |

No limit and no wait of a test changed. The web build keeps its way in each of these parts.

**The web (R8)** (this build from a server on this computer; the tables are in `docs/web/load.md`). D-0035-13, the slow start on Ba Cu, is closed: the start is in the limit.

| What | Step 1 | Step 2 | Limit |
|---|---|---|---|
| Ba Cu, "can move" against `look=old` | +9.9 % (17 pairs) | **+6.3 %** (6 pairs: 27.4 s → 29.1 s) | 10 % |
| Nguyễn An Ninh, the same | +2.5 % (6 pairs) | +2.7 % (2 pairs) | |
| Ba Cu, the ride with the traffic: most triangles | 317 043 | **253 533** | |
| The same: most draw calls | 557 | 433 | |
| The heaps at the end of the ride (PT-85), the most | 932 MB | 923 MB | 1 000 MB |
| The traffic on Ba Cu (D11) | 3.7 % | 3.9 % | 10 % |

PT-85 passes but for two checks: R18, as in all measures since plan 0032, and the frames each second with the traffic (3.6 against 4.1 without it: 88 %, the check asks for 90 %). The street without the traffic is faster now, and the traffic costs the same time: thus its part is larger.

![The web build: Ba Cu at the start and after 300 m, Bãi Trước, Hẻm 2 Hải Đăng](0036/step2_web.jpg)

## 3. Step 3: the ground (R9, R10)

**What is worse than before.** The map data is larger: 44.0 MB in place of 40.5 MB (the paved ground is a small picture for each tile). The most triangles on the ride from Bãi Trước to Ba Cu are 281 951 (286 234 after step 2, the limit is 300 000): not worse, but this ride stays the nearest one to the limit.

**What changed.**

- **Concrete at the houses (R10).** The ground between a sidewalk and a front is concrete, and a hẻm is concrete too. 1 158 ha of the town are paved. A median has grass (18.4 ha). An empty lot, a park, a slope, and a beach keep their soil and their grass.
- **The level of the street.** The ground at the houses was up to 1.2 m over the street, because the height data has noise in a town. The sidewalk of Ba Cu had hollows, and a parked scooter stood half in the ground. The ground goes up or down at most 3 cm in each meter now, to 9 m from the asphalt. 1 145 767 cells of 2 m changed; 336 005 of them more than 25 cm, and 11 589 more than 1 m. A hill keeps its form.
- **No step on a road.** Where two ways met at two heights, the ground had a step, and my scooter stopped there. 1 160 places are even now (873 of them on slopes).
- **No ground over the asphalt.** On all roads, 360 912 points of the ground were over the asphalt (4.81 m at most). Now there are none.
- **No house on a road (R9)** was ready in step 1: no building has more than 1 m² on the asphalt.

**The same places before and after.**

![Eight streets before and after](0036/step3_streets.jpg)
![The sidewalk of Ba Cu before and after](0036/step3_sidewalk.jpg)

I looked at the twelve pictures of the streets, the 34 pictures of the rides, and nine pictures of sidewalks. No bare soil is at a house on the named streets. What I still see is in the list "To correct later".

**PT-99.** All 12 rides pass (13 801 m). The test has a new step now: a step or a hole of the ground on a road is a failure. It found none.

| Ride | Draw calls (most, 600) | Triangles (most, 300 000) | Heap, MB | Plain walls (1 in 50) | Houses in a frame (4 ms) |
|---|---|---|---|---|---|
| Bãi Trước to Ba Cu | 401 | 281 951 | 567 | 0 of 85 | 3.67 ms |
| Ba Cu to Lê Hồng Phong | 347 | 187 018 | 583 | 0 of 146 | 2.60 ms |
| Trương Công Định | 333 | 133 331 | 582 | 0 of 147 | 3.63 ms |
| Six hẻm | 308 | 157 366 | 575 | 0 of 47 | 3.95 ms |
| Nguyễn An Ninh to Bình Giã | 334 | 148 892 | 575 | 0 of 151 | 2.97 ms |
| Bình Giã to Đường 2 Tháng 9 | 290 | 131 589 | 566 | 0 of 138 | 3.44 ms |
| Nguyễn Hữu Cảnh | 219 | 125 137 | 566 | 0 of 94 | 2.61 ms |
| Nguyễn An Ninh to Thùy Vân | 340 | 143 711 | 555 | 0 of 95 | 3.27 ms |
| Thùy Vân | 272 | 192 807 | 548 | 0 of 77 | 2.90 ms |
| Thùy Vân to Hạ Long | 203 | 185 519 | 550 | 0 of 55 | 3.23 ms |
| Hạ Long, south | 294 | 181 054 | 540 | 0 of 27 | 3.07 ms |
| Hạ Long to Bãi Trước | 407 | 284 507 | 557 | 0 of 60 | 1.91 ms |

On the ride from Ba Cu to Lê Hồng Phong, I hit two vehicles at 38 km/h. PT-99 writes such a hit, and does not fail: the ride does not brake for the traffic.

**PT-100** passes: the walls stop me at 20 of 20 buildings, 10 on foot (0.45 m to 0.47 m before the wall) and 10 on the scooter (1.15 m to 1.16 m).

**Tests.** 405 unit tests of the game and 387 tests of the tools pass.

**One failure in CI** (run 51515638445, on `79b1e441`), and its correction:

| Job | Test | What was wrong | Correction |
|---|---|---|---|
| 159207179644 (part 4) | PT-33 `geo_views`, run 2, the view up the Hải Đăng road at 12:00 | The mean value of the land was 0.398. The range of D-0005-09 is 0.40 to 0.55. The road is 21 cm higher there (its steps are even now), so some points of the crest are on dark crowns. The value was 0.403 before: the land was always at the dark end | The ground of the hills near the eye has more light (`hill_light` in `terrain.gdshader`), as under the thin crowns of the dry season. The value is 0.407. The limit and the view did not change |

The next run (51525330180, on `5489113c`) had the slow start of PT-33 that section 2 describes.

**The web** (this build from a server on this computer; the tables are in `docs/web/load.md`).

| What | Step 2 | Step 3 | Limit |
|---|---|---|---|
| Ba Cu, "can move" against `look=old` | +6.3 % (6 pairs) | **−1.9 %** (6 pairs: 32.0 s → 31.4 s) | 10 % |
| Nguyễn An Ninh, the same | +2.7 % (2 pairs) | +4.3 % (2 pairs) | |
| Ba Cu, the ride with the traffic: most triangles | 253 533 | 253 215 | |
| The heaps at the end of the ride (PT-85), the most | 923 MB | 935 MB | 1 000 MB |
| The traffic on Ba Cu (D11) | 3.9 % | 3.6 % to 4.1 % (3 rides) | 10 % |

PT-85 passes but for R18, as in all measures since plan 0032 (789 ms to 983 ms; step 1 had 814 ms to 947 ms). The frames each second with the traffic are 106 %, 92 %, and 87 % of the frames without it in three pairs, a mean of 95 %: the check asks for 90 % in each pair, and one pair fails.

## 4. Step 4: the life of the streets (R11 to R13)

**What is worse than before.**

- **The web start on Ba Cu** is 5.7 % later than with `look=old` (limit 10 %). Step 3 had −1.9 %.
- **The web has more to draw:** at most 292 624 triangles near Bãi Trước (286 807 in step 3), 290 515 in the hẻm (283 717), and 269 948 on Ba Cu (254 985).
- **The rides have more to draw:** +6 to +44 draw calls, and up to +59 787 triangles. All rides stay in the budget (the most: 422 draw calls and 289 182 triangles).
- **The heap on the rides** is 15 MB to 20 MB larger (603 MB at the most).
- **The map data in git** is 49.0 MB (44.0 MB in step 3, 40.1 MB in step 1). The lanes of the traffic are the most of it.
- **PT-94, run 4: the traffic takes 2.09 ms and 2.24 ms at the junction on this computer, in two runs** (limit 2 ms), so this run fails here. It had 2.15 ms to 2.46 ms here in step 1, and 2.50 ms to 2.80 ms before plan 0036: this computer is at the limit. In CI the same run has 1.80 ms (run 51568192921) and 1.37 ms (run 51594274815), and passes. PT-94 is a play test of CI, thus CI is the judge.
- **I hit a vehicle two times in the 12 rides of PT-99** (from Ba Cu to Lê Hồng Phong at 5 km/h, and from Nguyễn An Ninh to Thùy Vân at 15 km/h). There is traffic on each road now, and a frame of this computer takes about 0.5 s. PT-99 writes such a hit, and does not fail.

**What I changed in a test, with no change of a limit.**

- PT-33 (`geo_views`) hides the poles and the wires while it reads the color and the green part of the land. Its eye on the road at Bãi Sau stands 5 m or more from a pole: a new pole was 1.6 m before it.
- The rider of PT-99 keeps a distance from the vehicle ahead, as a person does. Before, the rider went past each vehicle, or into it.
- `town_pictures` has the traffic off (`--traffic=off`), so that the pictures before and after are of the same view. The life of the streets has its own sheet.

**What changed.**

- **The traffic is on all roads (R11).** The graph of the traffic has 15 668 lanes (504 before) and 6 516 nodes (223 before), with each named street, each other road, and each hẻm that a motorbike can use. A vehicle that comes to the end of a hẻm stands there while I see it.
- **Poles, wires, and lamps (R13).** 377 streets have them: 12 328 poles and 5 420 lamps. 5 483 poles have their place from the street photos. The others are an estimate, one pole each 32 m. No pole is on the asphalt.
- **Parked motorbikes (R12).** They stand at the shops, the cafés, and the hotels, more of them where the kind of the shop has more guests, and fewer at night. On Low I see them to 90 m, and the 8 nearest have the full model.
- **People (R12).** They walk and stand on the shop streets near me. Low has at most 8 who walk and 3 who stand. The number changes with the hour, and nobody new comes in a frame that is near the budget of the triangles.
- **Side walls.** A side wall of a house has at least one small window in each floor. The green wall in the picture of Hẻm Huyền Trân had almost none.
- `--look=old` has no people and no parked motorbikes, as before plan 0036.
- **The parts of the play tests in CI take the same time** (`tools/ci/playtest_parts.py`): the parts had 39 to 120 minutes in run 51539549567, and 24 to 82 minutes in run 51568192921. The tool now has the times of the second run. PT-56 is two tests for this, `world_models` (Low) and `world_models_high`.

**Two defects that the tests of this step found.**

- **A vehicle and I waited for each other in an alley, with no end.** An alley of 3.5 m has no room for the two. In a fast test of the rides (no picture), 14 of 80 rides stopped for this. Now a vehicle turns around after 4 s when I am at rest before it: 0 of 80 rides stopped, and the longest wait is 22 s. A unit test has this case.
- **The people did not see the vehicles.** They looked only for me before they crossed a road: nothing connected them to the traffic. Now they look for each vehicle within 40 m, and PT-101 checks it.

**Three failures in CI** (run 51568192921, first attempt, on `6fda088f`), and their corrections. All the other jobs were green.

| Job | Test | What was wrong | Correction |
|---|---|---|---|
| 159380045298 (Unit tests) | `test_in_an_alley_with_no_room_…_turns_around` | A vehicle waited 16.27 s before me in an alley (limit 12 s). It turned around, but the line behind it stood still, and its rules kept it at its place beside me | A vehicle that turned drives away from me on the free side, and the line behind it turns around too. In 72 runs with other seeds, the longest wait is 8.4 s, and the box never touches me |
| 159380045899 (part 3) | PT-91 `traffic_ride`, run 2, "I cross Ba Cu on foot" | I walked 14 m in 36.9 s with no touch, but I was not at the end point. A frame took 0.28 s, and each push of the stick went past the point | The driver of the test uses a slower stick for a short way at a low frame rate. It passes at 3 and 4 frames each second and at the normal rate |
| 159380045519 (part 10) | PT-90 `traffic_flow`, run 1 (the step of D-0035-05) | One position of 8 520 was in a house: vehicle 138 at (465.3, −821.0). The new alleys have houses 0.25 m from the asphalt at the corners, and the box of a vehicle goes over the curb in a turn. In a fast test with no picture, a box went up to 0.33 m into a house | The graph now has 30 381 points on the walls near the junctions. In a turn, a box moves to the side of the wall, or stops before it. In the fast test the deepest is 0.01 m, no vehicle stands for longer than 3 s, and all 456 turns beside a house are free. A unit test has this case |

**The same places before and after.**

![Six streets before and after](0036/step4_streets_a.jpg)
![Six more streets before and after](0036/step4_streets_b.jpg)

![The life of the streets, with the traffic on](0036/step4_life.jpg)

I looked at each picture, and at the 34 pictures of the rides. No house is on a road, no house has bare soil at its front, and no front is a plain wall. The side wall of a corner house has small windows and stains, but no door and no sign: Vũng Tàu has many such walls. The end of Thùy Vân has sand and grass at both sides.

**PT-99.** All 12 rides pass (13 801 m), with no step of the ground, no bump into a building or a pole, and two hits of a vehicle.

| Ride | Draw calls (most, 600) | Triangles (most, 300 000) | Heap, MB | Plain walls (1 in 50) | Houses in a frame (4 ms) |
|---|---|---|---|---|---|
| Bãi Trước to Ba Cu | 407 | 289 182 | 584 | 0 of 83 | 1.58 ms |
| Ba Cu to Lê Hồng Phong | 362 | 200 815 | 603 | 0 of 147 | 3.79 ms |
| Trương Công Định | 377 | 187 161 | 601 | 0 of 145 | 2.77 ms |
| Six hẻm | 331 | 178 893 | 592 | 0 of 46 | 1.97 ms |
| Nguyễn An Ninh to Bình Giã | 370 | 191 432 | 594 | 0 of 151 | 2.12 ms |
| Bình Giã to Đường 2 Tháng 9 | 322 | 171 737 | 583 | 0 of 140 | 3.10 ms |
| Nguyễn Hữu Cảnh | 261 | 177 806 | 584 | 0 of 86 | 2.25 ms |
| Nguyễn An Ninh to Thùy Vân | 370 | 203 498 | 572 | 0 of 95 | 1.94 ms |
| Thùy Vân | 291 | 222 219 | 565 | 0 of 78 | 3.95 ms |
| Thùy Vân to Hạ Long | 227 | 190 480 | 565 | 0 of 54 | 2.61 ms |
| Hạ Long, south | 318 | 200 047 | 555 | 0 of 28 | 1.68 ms |
| Hạ Long to Bãi Trước | 422 | 282 034 | 573 | 0 of 59 | 3.27 ms |

**PT-100** passes: the walls stop me at 20 of 20 buildings.

**PT-101**, the new test of the people and the parked motorbikes, passes on six streets at 17:00: Trương Công Định, Nam Kỳ Khởi Nghĩa, Lê Hồng Phong, Bình Giã, Nguyễn An Ninh, and Hoàng Hoa Thám. In each street 8 people walk (108 m to 164 m in all, in the time of the test). A person was on a small road in 69 of 5 476 looks, and no vehicle came at a person. The people take 0.41 ms to 0.55 ms of a frame (the median). A view has at most 365 draw calls and 177 457 triangles.

**Tests.** 433 unit tests of the game and 401 tests of the tools pass.

**The web** (this build from a server on this computer; the tables are in `docs/web/load.md`).

| What | Step 3 | Step 4 | Limit |
|---|---|---|---|
| Ba Cu, "can move" against `look=old` | −1.9 % (6 pairs) | **+5.7 %** (4 pairs: 24.5 s → 25.9 s; two builds before it: +4.9 % in 6 pairs, and +4.5 % in 4 pairs) | 10 % |
| Nguyễn An Ninh, the same | +4.3 % (2 pairs) | +2.7 % (3 pairs: 20.7 s → 21.3 s) | |
| The longest frame in the 8 s after "can move": Ba Cu / Nguyễn An Ninh | | 0.93 s / 0.99 s (0.58 s / 0.53 s with `look=old`) | |
| The most triangles: Bãi Trước / the hẻm / Ba Cu with the traffic | 286 807 / 283 717 / 253 215 | 292 624 / 290 515 / 263 947 | 300 000 (in PT-69 and PT-99) |
| The heaps at the end of the ride (PT-85), the most | 935 MB | 753 MB (939 MB in the build before) | 1 000 MB |
| The traffic on Ba Cu (D11) | 3.6 % to 4.1 % | 3.9 % | 10 % |
| The frames each second on Ba Cu, with / without the traffic | 95 % (the mean of 3 pairs) | 4.4 / 4.0 | 90 % |

PT-85 passes but for R18, as in all measures since plan 0032.

What I corrected on the web in this step:

- **Two pages of PT-85 were over 300 000 triangles** in the first build: 304 018 near Bãi Trước, and 300 589 in the hẻm. On Low, a new person now comes only when the last frame has room for all the people (30 000 triangles), and the farthest person goes when the room is less than 8 000.
- **The first draw of the traffic stayed in the frame.** On the web, each part of the vehicles draws one time before the traffic shows. The parts of the frames before did not go away until the last one: 12 000 triangles more for 5 s. A unit test has this case now.
- **One frame of 2 s just after "can move" on Nguyễn An Ninh** in the first build (0.9 s in step 2). The browser compiles a shader at its first use, and the first parked motorbikes and the first parts of the traffic came in the same frame: three new kinds of material. Now all of them together have one new kind in a frame (`scripts/first_draw.gd`): 0.90 s to 0.99 s. A unit test has this case.

![The web build: Ba Cu at the start and after 300 m, Bãi Trước, Hẻm 2 Hải Đăng](0036/step4_web.jpg)

**One defect in this picture:** near Bãi Trước, the concrete between the road and the building at the left has heaps of about 1 m. Step 3 has them too, and I did not see them there. The rule for the level of the ground ends 9 m from the asphalt. Step 5 corrects it.

## 5. Step 5: the known places (R14), and the heaps of the ground

**What is worse than before.**

- **The rides have more triangles in some streets:** up to +18 579 (Thùy Vân to Hạ Long: 190 480 → 209 059). Hạ Long to Bãi Trước has 288 110 (282 034 before). All rides stay in the budget. The most is 288 110 triangles and 421 draw calls.
- **The heap on the rides** is 9 MB to 12 MB larger (614 MB at the most).
- **I hit a vehicle three times in the 12 rides of PT-99** (two times in step 4), each at less than 10 km/h: one time from Ba Cu to Lê Hồng Phong, and two times from Bình Giã to Đường 2 Tháng 9. PT-99 writes such a hit, and does not fail.
- **One frame of 2.3 s to 2.6 s in the ride on Ba Cu on the web** (open finding D-0036-01, see "The web" below). It is not new: the build of step 4 has it too. I did not see it in step 4.
- **The computer that measured the web was slower on this day:** `look=old` took 33.9 s to "can move", and 24.5 s for step 4. So I compare only numbers of the same hour.

**What changed.**

- **Nine known places have a stand-in (R14).** They are chợ Vũng Tàu, chợ phường 1, chợ Xóm Lưới, nhà thờ Vũng Tàu, tượng Trần Hưng Đạo, ngã năm, vòng xoay lớn, bến xe, and chùa Tam Bảo. The outline and the height of a building come from its box of 2019. The other sizes and all the colors are estimates. I copied no photo. A sign shows the kind of the place ("CHỢ", "BẾN XE"), not its name.
- **The heaps of the concrete near the houses are smaller.** Section 4 has this defect. In the whole town, 154 places had a heap or a hollow in the concrete near a house. Now 49 places have one, all of them on a hill, beside a flight of stairs, or far from a house. Near Bãi Trước and on Ba Cu there is none.

**The three causes of the heaps.**

| Cause | Correction |
|---|---|
| The elevation model has small heaps and hollows between the houses (old trees, walls, and roofs). The rule of step 3 for the level of the ground ends 9 m from the asphalt | `level_heaps()` takes away each heap and each hollow that is less than 26 m wide and more than 0.2 m high near a house |
| The rule of step 3 itself made a small bank between the street and the ground behind it | The same function runs again after that rule. Within 9 m of a street, the ground goes toward the level of the street, and not past it |
| Each model of World has its own flat floor, and the ground around it did not follow | The same function runs one more time around these floors |

**One more defect that I found:** the map build stopped, because the stand-ins read `landmarks.json` before the build wrote it. The order is correct now, and a test has this case.

![The ground near Bãi Trước, before and after](0036/step5_banks.jpg)

The heaps between the road and the building are gone. Small waves of about 0.2 m stay, and the grass at the edge of the block goes down to the sidewalk.

**The known places, from the eye of a person and from higher.**

![Chợ Vũng Tàu, ngã năm, vòng xoay lớn, bến xe](0036/step5_places_a.jpg)
![Chợ phường 1, chợ Xóm Lưới, nhà thờ Vũng Tàu, tượng Trần Hưng Đạo, chùa Tam Bảo](0036/step5_places_b.jpg)

I looked at each picture. All nine places are there, and I know each one from the street but two:

- Trees hide the monument of vòng xoay lớn from the street. I see it from higher.
- A tree is in front of the sign of chợ phường 1.

**The same streets before plan 0036 and now.**

![Six streets before and after](0036/step5_streets_a.jpg)
![Six more streets before and after](0036/step5_streets_b.jpg)

I looked at each picture. No house is on a road, no house has bare soil at its front, and no front is a plain wall. The big side walls in Hẻm Huyền Trân have small windows and no sign.

**PT-99.** All 12 rides pass (13 801 m), with no step of the ground and no bump into a building or a pole.

| Ride | Draw calls (most, 600) | Triangles (most, 300 000) | Heap, MB | Plain walls (1 in 50) | Houses in a frame (4 ms) |
|---|---|---|---|---|---|
| Bãi Trước to Ba Cu | 411 | 285 166 | 595 | 0 of 83 | 3.76 ms |
| Ba Cu to Lê Hồng Phong | 363 | 212 488 | 614 | 0 of 148 | 3.21 ms |
| Trương Công Định | 372 | 183 343 | 612 | 0 of 146 | 3.91 ms |
| Six hẻm | 330 | 181 801 | 603 | 0 of 46 | 3.65 ms |
| Nguyễn An Ninh to Bình Giã | 365 | 189 667 | 605 | 0 of 150 | 2.52 ms |
| Bình Giã to Đường 2 Tháng 9 | 321 | 180 333 | 595 | 0 of 136 | 2.38 ms |
| Nguyễn Hữu Cảnh | 258 | 165 230 | 593 | 0 of 83 | 3.30 ms |
| Nguyễn An Ninh to Thùy Vân | 371 | 202 459 | 582 | 0 of 97 | 2.10 ms |
| Thùy Vân | 293 | 210 378 | 576 | 0 of 77 | 2.81 ms |
| Thùy Vân to Hạ Long | 234 | 209 059 | 576 | 0 of 52 | 2.13 ms |
| Hạ Long, south | 314 | 200 071 | 567 | 0 of 28 | 3.75 ms |
| Hạ Long to Bãi Trước | 421 | 288 110 | 584 | 0 of 61 | 3.57 ms |

**PT-100** passes: the walls stop me at 20 of 20 buildings.

**PT-102**, the new test of the known places, passes at the nine places. A view has at most 378 draw calls and 252 684 triangles (the gate of chợ phường 1).

**Tests.** 436 unit tests of the game and 414 tests of the tools pass. These play tests pass too on this map: PT-33 (run 1), PT-69 (`town_budget` run 1 and `old_center_streets` run 1), PT-101 (all 3 runs), `showcase_steps`, `showcase_places`, `showcase_budget`, and `showcase_walk` (run 1 of each), and `town_pictures`. CI runs all the parts.

**The web** (this build from a server on this computer; the tables are in `docs/web/load.md`).

| What | Step 4 | Step 5 | Limit |
|---|---|---|---|
| Ba Cu, "can move" against `look=old` | +5.7 % (4 pairs) | **+5.1 %** (4 pairs: 33.9 s → 35.7 s) | 10 % |
| Nguyễn An Ninh, the same | +2.7 % (3 pairs) | +3.7 % (2 pairs: 26.8 s → 27.8 s) | |
| Ba Cu, "can move", the two builds in turns, 3 pairs | 37.3 s | 35.2 s | |
| The most triangles: Bãi Trước / the hẻm / Ba Cu with the traffic | 292 624 / 290 515 / 276 958 | 293 503 / 290 511 / 282 041 | 300 000 |
| The heaps at the end of the ride (PT-85), the most | 760 MB | 939 MB (755 MB to 761 MB on the other pages with the traffic) | 1 000 MB |
| The traffic on Ba Cu (D11) | 4.6 % and 5.0 % | 4.4 % to 4.8 % (3 rides) | 10 % |
| The longest frame of the ride on Ba Cu | 0.96 s, **2.28 s** | **2.55 s**, 0.93 s, 0.94 s | |

PT-85 passes but for R18, as in all measures since plan 0032.

**D-0036-01, open: one frame of 2.3 s to 2.6 s.** Two of five rides on Ba Cu had one such frame, one with the build of step 4 and one with the build of step 5. The other rides had at most 0.96 s. I do not know the cause. Plan 0037 starts with the web (R1), and I look for the cause there.

**Three failures in CI, with two causes, and their corrections.** All the other jobs of these runs that ended were green.

| Run and commit | Job | Test | Value |
|---|---|---|---|
| Test 51649086225, `0f60c9f9` | 159650257799 (part 7) | PT-61 `statue_stairs`, run 5 | A tap at 251 m of the stairs did not move me |
| The same | 159650257802 (part 3) | PT-95 `data_memory`, run 3 | The first frame came 26 % later than with the houses of before (25.7 s, 20.4 s; the limit is 15 %) |
| Test 51667894608, `801bf287` | 159712750331 (part 3) | PT-95 `data_memory`, run 3 | 18 % later (15.8 s, 13.3 s) |

- **The stairs of the statue of Christ.** The rule of the heaps also changed the hill at these stairs: up to 2.1 m lower and 1.9 m higher, because small buildings stand there. My tap hit the ground beside the stairs. `level_heaps()` now keeps the ground within 16 m of each flight of stairs (`roadside.beside_stairs()`), with a test. I built the map again, and all 12 runs pass.
- **The first frame.** My first correction (only the places within 250 m at the start) was wrong: it did nothing. The profile of the start then showed the cause. The shader and the signs of the known places gave eight more pipelines to the first frame (88 in place of 80), about 1.4 s. The known places now build after the first frame, as the poles of the streets, with a test. The first frame has 80 pipelines again, the same as in step 4. I did not change the limit.

## To correct later

The places where I chose alive in place of exact:

- Each kind, each sign, and each color of a house is a choice with the status "Check". Only the places of `data/city/places.json` give a real kind.
- A flower shop, a barber, and a shop for motorbike parts show the same shelves with boxes as a grocery.
- 5 boxes at the streets of the traffic and 115 boxes at the other roads and hẻm are out, because more than half of the box is on the road. `data/geo/build/town/index.json` lists them (`numbers.on_roads.gone`).
- The corners of some blocks have a small bank of up to 0.4 m between the sidewalk and the concrete (Ba Cu at 1 016 m of the first ride), because two streets with two heights meet there.
- The sidewalk of a street with no block next to it ends as a slab with an open edge (Nam Kỳ Khởi Nghĩa, Ba Cu at 300 m of the second ride).
- The houses on the slope at the end of Thùy Vân stand on soil and grass, not on concrete.
- The nine stand-ins: the height of the roof edge, the tower, the statue, the stalls, and all the colors are estimates. The statue has the shape of a person from far away, with no face.
- The trees in front of the monument of vòng xoay lớn and of the sign of chợ phường 1 hide them from the street.
- 49 places at the hills, beside flights of stairs, or far from the houses, still have a small heap in the concrete.

## Audit

The audit of 2027-01-01 is in [report 0038, section 6](0038-report.md#6-audit-1-2027-01-01). It looks at step 5.
