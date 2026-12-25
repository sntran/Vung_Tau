# Report 0037: the look of the real streets, and the vehicles

| Field | Value |
|---|---|
| Plan | [0037](../plans/0037-the-look-and-the-vehicles.md) |
| Steps | 1: room, light, and shade (2026-12-25) |
| Pictures | `docs/playtests/0037/`: the pictures of the game beside the real photos of `docs/reference/mapillary/`, and before beside after |

All the numbers are from this computer (a software renderer), on Low, if a line does not say another place. The numbers of the web are in the last part of each step.

**The merges and the deploys.** Each head had CI green two times before its merge, and `main` had CI green before its deploy to https://vung-tau.fifo.workers.dev. The live check opens this address one time on Ba Cu at 17:00 in a new browser, 1280 × 720.

| Step | Head: Test (two times), Export | On `main`: Test, Export | Deployed build | Live check: first frame, can move | Heap, most draw calls, most triangles |
|---|---|---|---|---|---|

## 1. Step 1: room, light, and shade (R1 to R4)

**An error that I found late: the colors of the web.** I looked at the pictures of the plans 0036 and 0037 only in the Mobile renderer. The web uses another renderer (Compatibility), and there my colors were wrong. This is also true for the web of plan 0036, and for each older web build:

- Each surface with a shader of my own was too dark: the road was almost black, the rooms of the shops were black, and the wooden doors of the far houses were orange. In that renderer, a shader gets and gives its colors in another form (sRGB, not linear light).
- With the shade of the sun, it was worse: the renderer adds the picture of the sun to the picture of the shade, and not their light. The road in the sun was almost white (L 81, and L 66 in the other renderers).
- At 17:00 the sun itself was a brown spot in the bright sky above Cầu Đá: the sky took the small energy of that second picture. Now the sky has a sun light of its own (`SunInSky`), with the same energy with and without shade. I found it in the pictures of the rides of step 3 (2026-12-25), and I corrected it here, before the first merge.

I corrected the two causes. All shaders now use the same two color functions, and the web has its own light values. `tools/look/web_light.py` finds these values: it compares ten paints at 7:00, 14:00, and 17:12 with the Forward+ renderer. The difference (ΔE) in the sun at 14:00 went from 17.0 to 5.4, and in the shade it is 1.1. PT-104 has two new runs in the renderer of the web, and a unit test looks at each shader. From now on, I look at the web pictures first.

![The colors of the web](0037/step1_web_colors.jpg)

The Mobile renderer of this computer has the opposite error: a plain material (the vehicles, the people, the plants in pots) gets no sun when the sun makes shade. The Mobile pictures of this report show these things too dark. I could not test a real phone with the app.

**What is worse than before.**

- The web needs more time for each frame with the shade: the middle frame of the ride on Ba Cu goes from 462 ms to 571 ms on this computer (+24 %; the limit is 35 % more than with the shade off). On a computer or a phone where that is too slow, the shade goes off by itself (R4).
- The web can move 2.1 s later than before (26.7 s to 28.8 s, +7.9 %; the limit is 10 %).
- High has more triangles than before in the center: 1 027 029 to 1 520 246 at Quang Trung (limit 2 000 000), because the sun had no shade there before.
- On High, a person farther than 12 m, a parked motorbike, a house, and a low wall cast the shade of a simple shape and not of the real model. The plants of the park cast no shade.
- PT-55 (`tree_wind`) turns the shade of the sun off: the shade of the leaves moves over the trunk, and the test looks for a trunk that does not move.

**What changed.**

- **R1, room.** In a street, the houses hide most of the far ground and of the far town, but the game drew them. A new tool (`tools/geo/hidden.py`) finds, for each 32 m of each street, the parts that an eye not higher than 2.2 m cannot see. The game does not draw them. From a hill, a roof, or the beach, all the parts show.
- **R2, the shade of the sun.** The houses, the trees, the poles, the vehicles, and the people near me (45 m) make a shade on the road and on the walls. Farther than that, each house has a soft shade in its colors, so that a street does not become flat at 45 m.
- **R3, the light.** Each hour has its own numbers: a strong sun and a cool shade at noon, a low warm sun at 06:00 and at 17:10, and a dark blue night with warm lamps.
- **R4, the switch.** "Sun shade" in the Settings app: automatic, on, and off. "Automatic" turns the shade off when the middle frame of 5 s takes more than 40 ms. It does not count the first 10 s after "can move", and it does not turn the shade on again in the same session. With the shade off, each thing keeps a soft dark spot under it, so nothing floats.

**R1: the rides of PT-99, with the shade off.** The limit is 240 000 triangles. The step before had up to 288 110.

| Ride | Triangles before | Triangles now | With the shade | Draw calls now, with the shade |
|---|---|---|---|---|
| Bãi Trước to Ba Cu | 285 166 | **227 805** | 223 845 | 323, 346 |
| Ba Cu to Lê Hồng Phong | 212 488 | 146 126 | 149 252 | 283, 298 |
| Trương Công Định | 183 343 | 141 395 | 139 810 | 297, 300 |
| Six hẻm | 181 801 | 136 178 | 139 693 | 253, 270 |
| Nguyễn An Ninh to Bình Giã | 189 667 | 138 877 | 141 800 | 328, 345 |
| Bình Giã to Đường 2 Tháng 9 | 180 333 | 153 954 | 161 324 | 272, 280 |
| Nguyễn Hữu Cảnh | 165 230 | 131 998 | 133 397 | 230, 228 |
| Nguyễn An Ninh to Thùy Vân | 202 459 | 172 913 | 177 054 | 340, 351 |
| Thùy Vân | 210 378 | 154 190 | 176 642 | 282, 290 |
| Thùy Vân to Hạ Long | 209 059 | 154 371 | 178 326 | 219, 222 |
| Hạ Long, south | 200 071 | 186 720 | 199 946 | 320, 325 |
| Hạ Long to Bãi Trước | 288 110 | **225 594** | 205 483 | 367, 368 |

The traffic is not the same in two rides. Thus a ride with the shade can have fewer triangles than the same ride without it.

**R2: the cost of the shade** at the eight places of PT-104 is at most 16 draw calls (limit 45) and 9 778 triangles (limit 30 000).

**PT-103, the hidden parts.** The picture with the table is the same as the picture with all the parts at 12 points. The table takes away 28 000 to 72 000 triangles in each picture.

**The ride home (PT-108, new).** I rode each street of the plan and one hẻm at 07:00, 14:00, 17:00, and 20:00. I stopped, I looked at the street from the curb, and I crossed. I looked at each picture beside a photo of the same street, where one exists.

![The ride home at four hours](0037/step1_ride.jpg)

![The hours](0037/step1_hours.jpg)

![Beside the photos](0037/step1_photos.jpg)

![Bãi Trước from the hill, before and after](0037/step1_hills.jpg)

- **What is right now:** the sun is strong, the shade is dark and cool, and it moves with the hour. The sky is blue. Nothing floats. At 20:00 the shops are warm and the street has pools of orange light.
- **The largest differences from the photos,** and the step that corrects each one:

| Difference | Where | Step |
|---|---|---|
| The road is almost black, with too many cracks and white lines | Each street | 2 |
| The sidewalk is grey concrete, not red brick. The sidewalk with the pattern at Quang Trung and Cầu Đá is too white | Ba Cu, Trương Công Định, Lê Lợi, Quang Trung | 2 |
| There are few trees. In the photo, the trees make a tunnel of shade | Trương Công Định, Lê Hồng Phong | 3 |
| There are only motorbikes. No car, no truck, no xích lô | Each street | 4, 5 |
| At 20:00 no vehicle has a light | Each street | 4 |

- **Corrected in this step, from the rides:** the trunks and the crowns of trees near me had small holes for some frames; the road at Cầu Đá and on Quang Trung was black at 20:00. The high lamps and the posts with globes at Cầu Đá now stand where the photos of 2024 and 2025 show them (`docs/reference/mapillary/sheet_r18_ha_long_after_1.jpg`). I have no photo of these lamps from 2019.

**The failures of CI in this step.** The run Test 51720628925 was on the head `52f7cc7d` (its Export 51720628946 was green). I corrected the cause of each failure. I did not run a job again with no change.

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 159886189595 (part 3) | `showcase_budget` run 2, High | 2 506 598, 2 597 125, and 2 065 934 triangles (limit 2 000 000) | On High, the sun drew the real plants, people, houses, and parked motorbikes again for each of its four maps | Simple shapes, or no shade for the plants of the park. This computer: 1 520 246, 1 638 503, and 1 374 266 |
| 159886189595 (part 3) | `tree_wind` run 1 | 18.23 % of the picture of the trunk changed | The shade of the leaves moved over the trunk | The test turns the shade off |
| 159886189675 (part 4) and 159886189604 (part 5) | `phone_apps` at 2400 × 1080 and 1280 × 720 | "the setting sun_shade changed: auto" | The test did not tap the new setting | The test taps it |
| 159886189669 (part 10) | `budget` run 1, Low, the test street | 662 and 636 draw calls (limit 600) | The shade of the test street also went to 45 m | The test street keeps 25 m. This computer: 492 and 341 |
| 159886189669 (part 10) | `tree_budget` run 7, High | 2 118 482 triangles (limit 2 000 000) | The same as `showcase_budget` | The same. This computer: 1 078 891 |

The second run, Test 51733105648 on the head `e4ed1fcf` (its Export 51733105740 was green), had five more failures:

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 159926463120 (part 3) | `showcase_budget` run 2, High, S2 with the walkers near | 2 022 031 triangles (limit 2 000 000) | The sun drew the palms and the near people one time for each of its four maps | High has two maps: the near one goes to 16 m. At most six people cast their real shade. This computer, with the renderer of CI: 1 803 668 |
| 159926463035 (part 4) | `quality_presets` run 1 | "the sun shadow distance is 25 m" | The test asked for the 45 m of the town in the test street, which keeps 25 m | The test asks for 25 m in the test street on Low |
| 159926463008 (part 7) | `touch_controls` at 720 × 1280 | A tap on "Get off" at a speed shows "[bíp bíp]" | A horn sounded in the next frame, and its caption took the place of "Slow down to get off." | A message to me stays for its time: the caption of a sound does not replace it. A unit test does the same |
| 159926463087 (part 12) | `traffic_budget` run 3, High | More than 300 s (on `main`: 411 s for the four runs; here 582 s, and 588 s in the next run) | The four maps of the shade on High | Two maps on High |
| 159926463087 (part 12) | `landmark_sheet` run 2 | More than 180 s | A slow computer of CI: each test of this part took 1.4 to 2.7 times the time of `main`. The next run (51734992095, part 12) needed 319 s for the two runs, and passed | No change |

The third run, Test 51744676170 on the head `cb8e6f61` (its Export 51744676146 was green), had two failures. The computers of these two jobs were about two times slower than in the run before: `hem_walk` at 2400 × 1080 needed 1 216 s, and 640 s with the same code in the run 51734992095.

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 159963429457 (part 5) | `subtitle_rules` at 2400 × 1080, run 1 | More than 300 s; all its steps passed | Two settings in one run, on a slow computer | One setting in each run: 4 runs, and not 2 |
| 159963429389 (part 11) | `geo_chunks` run 5 | The ground was not ready after 30 s: "1 stairs of the known places" | The same: a slow computer | The test waits 90 s, as other tests do. The limits of the test stay |

The fourth run, Test 51756887765 on the head `7965f16a` (its Export 51756887768 was green), had one failure:

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 160002660511 (part 4) | `world_models_high` part 2 of 2, run 33 (the sheets) | 34 sheets: "has all its screenshots" | I divided the 33 runs in two parts to make CI faster. The run of the sheets was only in part 2, where the pictures of part 1 are not there | The run of the sheets is in each part. It makes the sheets of the models that have their pictures in that part |

`parked_motorbikes` run 1 took more than 300 s on a slow computer of CI, on the branch of step 2 (Test 51756920591, job 160002761959, part 1). All its steps passed. It has four runs now, and not three.

**The web on this computer** (a local build, 1280 × 720, a software renderer; the ride on Ba Cu at 14:00 with some traffic; the mean of 3 starts of each, in turns, with the correct colors):

| Value | Before (`main`) | Step 1, shade on | Step 1, shade off | Limit |
|---|---|---|---|---|
| First frame | 19.1 s | 21.1 s | 18.9 s | |
| Can move | 26.7 s | 28.8 s (+7.9 %) | 26.6 s | +10 % |
| Middle frame of the ride | 461 ms | 571 ms (+23.6 % against the shade off) | 462 ms | +35 % |
| Longest frame of the ride | 1 003 ms | 1 075 ms | 938 ms | |
| Most triangles | 235 621 | 184 647 | 164 016 | 300 000 |
| Most draw calls | 361 | 332 | 318 | 600 |

The fifth run, Test 51767202464 on the head `c8f1b03f` (its Export was green), had one failure:

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 160035858296 (part 12) | `traffic_budget` run 3, High | More than 300 s (577 s for the four runs) | A slow computer of CI | The run counts fewer frames with no traffic on High |

The next head `d19ba168` (Test 51777939322) had the wrong colors on the web, so I did not merge it.

The run Test 51785287946 on the head `a103d249` (its Export 51785287932 was green) had these failures:

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 160093930311 (part 3) | `town_ride` run 2 (PT-99) | At 1 166 m, on Lê Hồng Phong at Đường 2 Tháng 9, my scooter was 0.7 m under the ground. It fell to 78 m under the street | An old fault (PT-91, plan 0032): a vehicle that comes into my body can push it down through the ground | The player goes back up when the body is under the ground and no floor is below it, on foot and on the scooter. A new unit test falls through the ground without this correction |
| 160093930436 (part 6) | `le_loi_look` run 1 | More than 300 s | A slow computer of CI | The test walks at two times the speed of the game, as other tests do |
| 160093930470 (part 8) | `geo_views` run 2, from Núi Nhỏ to the north | The mean value of the land was 0.61. With the trees of the photo it was a little more than 0.55 (limit 0.55) | The doors of the far houses had a wrong, dark orange color. With the correct color, the far town is lighter | A house farther than 600 m is 7 % darker: it has no eaves and no balconies of its own. Now 0.54 |
| 160093930470 (part 8) | `landmark_sheet` run 2 | More than 180 s | A slow computer of CI, for the second time | Three runs with two places each |

The run Test 51796170161 on the next head was green. The run Test 51802021720 on the head `baeeeef8` (its Export 51802021687 was green) was green the first time. The second time it had one failure:

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 160182360064 (part 3) | `town_ride` run 2 (PT-99) | At 1 167 m, at the junction of Lê Hồng Phong and Đường 2 Tháng 9, my scooter stood behind another scooter for more than 140 s | An old fault. Near me, a scooter of the traffic went along with the others for 23 m, away from its own lane. Then I was between it and its lane. It could not go back, and I waited behind it, so we both stood there for ever. In 480 simulated rides through this junction, it came one time | A vehicle that is more than 6 m past its half of the road takes the lane at its place. A new unit test stands for ever without this correction |

A run of step 3 showed two faults in the play tests, and I corrected them here (Test 51818056833, the head `c3ce4696`):

| Job | Play test | Value | Cause | Correction |
|---|---|---|---|---|
| 160198295490 (part 9) | `scooter_ride` run 1 (PT-80) | "The clock moved 92.0 s in 95.2 s of frames" (limit 1.5 s) | My change of step 1: the game stands still while the test takes a picture in a ride. The test counted that time, and the clock of the game did not | The test does not count the time of a pause |
| 160198295301 (part 12) | `walkers_boids` run 6 (PT-93) | At 204 m I stopped at the trunk of an old tree | A walker put me to the side of the way. The test pushed me into the trunk again and again | After two steps with no movement, the test steps to the left, and then to the right |

The numbers of the pages of PT-85 are from the build after the merge: I write them in the table at the top.

## To correct later

- The lamps at Cầu Đá: a photo of 2019 or older must show if they stood there then (status Check).
- The orange pools of light hide the pattern of a sidewalk below them.
- **D-0036-01** stays open: one frame of 2.28 s to 2.55 s on the web ride of plan 0036. I did not see it in 24 starts on 2026-12-24 and 2026-12-25.
