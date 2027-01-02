# Report 0040: models with a finished surface

| Field | Value |
|---|---|
| Plan | [0040](../plans/0040-models-with-a-finished-surface.md) |
| Steps | 1: the finishing tool. 2: the Super Cub and the xích lô (2027-01-02). Then the work stops and waits for my answer (D7) |
| Branch | `feat/0040-finished-models` |
| Preview | https://feat-0040-finished-models-vung-tau.fifo.workers.dev |
| Pictures | `docs/playtests/0040/` |

If a line does not say another place, the numbers are from this computer (a software renderer), on Low.

## 1. What is worse than before, or not good yet

- **My scooter is not finished.** R7 names three places for the Super Cub: my scooter, the parked ones, and the traffic. But my scooter in the game is a modern scooter (`scooter_tay_ga_1`, since plan 0009), and not a Super Cub. I did not change it. See question 1.
- **A finished Cub makes the vehicle beside it look worse.** The black scooter and the white scooter in the same row are flat. Step 3 makes them.
- **Only the 3 nearest vehicles have the near form on Low** (section 6 of the plan). A fourth Cub in a row shows its low form, and the thin rods of that form are rough when I stand beside it.
- **Thin rods break into points on Low from about 5 m:** the rods of the roof, and the spokes. Low has no smooth edges. The spokes get wider with the distance, so this is less than before, but I can still see it.
- **The xích lô at 40 m is paler than before.** The old one had a large red seat. The new one has grey side panels, as in the photos.
- **The feet of the xích lô driver** are up to 13 cm from the pedals (14 cm before).
- **Ba Cu with the traffic is 2.6 % slower on the web** (304 ms to 312 ms for a frame, limit 5 %). This computer draws the web with no graphics card. Section 4 has the other values.
- **The pages of the web are larger:** the start pack by 0.45 MB (limit 1 MB), and the pack `models` by 2.6 MB (limit 1.5 MB for each model).
- **The traffic can cost a little more:** 0.05 ms to 0.19 ms for each frame in one run of CI, and less than `main` in another run. Section 4 has the values.
- **The traffic is off in `finished_models` (PT-114),** in the change of the form in `near_forms` (PT-115, run 3), and in the row on Lê Lợi (run 4). It is off in PT-106, run 3, too. The other two runs of PT-115 have the traffic on.

## 2. The sheets (R9)

Each sheet has the photos, then the model of today and the new model at 2 m, 5 m, 15 m, and 40 m, in the sun and in the shade at 14:00. The pictures at 15 m and at 40 m are two times and four times larger, because the vehicle is small there.

**The Super Cub, on the web renderer with Low:**

![The Super Cub, Low](0040/cub_50_low.jpg)

**The xích lô, on the web renderer with Low:**

![The xích lô, Low](0040/xich_lo_low.jpg)

**The two models on Medium:**

![The Super Cub, Medium](0040/cub_50_medium.jpg)

![The xích lô, Medium](0040/xich_lo_medium.jpg)

**In the street:**

![Lê Lợi and Ba Cu](0040/street.jpg)

**The xích lô with its goods (PT-106, traffic off):**

![The xích lô with its goods](0040/goods.jpg)

**In a real browser, from the preview of this branch** (the finished Cub stands between two motorbikes that are not finished):

![A finished Cub in the browser](0040/web_cub.jpg)

What I see:

- The Cub has a seat with folds, a headlight that is glass and not black, a red lamp at the back, tires with a profile, and dust on the low parts. On Medium its metal was bright blue. Now it is grey.
- I know the xích lô from its shape: the torn canvas on its bows, the round side panels, the seat of old vinyl, the step for the feet, and the three wheels with spokes. With the roof folded it is right too.
- **I changed the color of most xích lô.** The data had only greys. The frames in the photos of the South are blue, so now 60 % are a worn blue, and the others are grey (`data/traffic.json`). It has no decoration.

## 3. What I built

| Rule | What |
|---|---|
| R1 | `tools/finish/finish.py` puts the materials of a model on pictures. The recipes are data: `data/look/finish.json` (paint, metal, rubber, vinyl, cloth, plastic, glass, plate), each with an age. The recipe for wood has no model yet |
| R2 | Three forms: near (at most 12 000 triangles and 1 024 pixels), low (one picture of 256 pixels), and the card, which comes from the near form |
| R3 | The wheels, the pedals, the front wheel, the stand, and the driver move. Each wheel has its place in the picture |
| R4 | The metal in the shade: b* between -4.0 and 0.9 (limit -8 to 8). The headlight has L* 71 to 81 |
| R5 | Two full runs gave the same bytes. CI compares only the hashes |
| R6 | Six photos for the xích lô, and the three photos of the Cub, with their licenses (`SOURCES` in `tools/finish/xich_lo.py`, `assets/CREDITS.md`) |
| R7 | The Cub in the rows, in front of the houses, and in the traffic. My scooter: question 1 |
| R8 | The xích lô rides, waits with its driver asleep in it, and carries its goods, with the roof up or folded |
| R9 | The sheets above |

| Model | Near form | Low form | In the pack `models` |
|---|---|---|---|
| Super Cub | 11 599 triangles | 1 900 | 1.2 MB |
| Xích lô | 11 898 triangles | 1 800, and 2 999 with its driver and its crank (limit 3 000) | 1.4 MB |

**A fault that I found in the pictures, and that is in the live game too:** the wheels of the parked vehicles stood 11 cm to 16 cm deep in the brick of the sidewalk on the 12 streets of `lots.json`, for example on Lê Lợi and Ba Cu. The stools of the quán cóc had the same fault, and so had the feet of the walkers on a street such as Lê Lợi. They took the height of the ground, and not the height of the sidewalk on it. Now all of them use the height that the game draws (`DataLots.walk_top()`). `test_parked_rows.gd` failed before (124 of 124 wheels), and now it passes. The first two pictures of the sheet "In the street" show it.

## 4. The budgets (section 6 of the plan)

"Before" is `main` at `cab5f38d`, and "after" is this branch at `4e58d919`, both in CI.

| What | Before | After | Limit |
|---|---|---|---|
| Near forms at the same time on Low (PT-115) | – | 3 | 3 |
| The near forms: triangles, draw calls | – | 35 096, 2 | 36 000, 12 more |
| PT-94, along a street on Low: median draw calls and triangles | 381 and 173 786 | 387 and 187 113 | 600 and 300 000 |
| PT-94, along a street on Low: the most triangles | 182 545 | 207 003 | 300 000 |
| PT-94, the time of the traffic in a frame: runs 1, 2 (Low), 3, 4 (High) | 1.05, 1.09, 1.14, 1.23 ms | 1.10, 1.20, 1.27, 1.42 ms | 2 ms |
| PT-99, 8 rides: the most draw calls and triangles | 428 and 221 628 | 427 and 224 940 | 600 and 300 000 |
| PT-99, the video memory on Low | 753 MB to 800 MB | 732 MB to 801 MB | 60 MB more, 1 024 MB in all |
| Web, the start pack | 108.05 MB | 108.51 MB | 1 MB more |
| Web, the pack `models` | 128.80 MB | 131.42 MB | 20 MB more |
| Web, a ride on Ba Cu with the traffic: the middle frame time | 304 ms | 312 ms (2.6 % more) | 5 % more |
| Web, a ride at Bãi Trước: the middle frame time | 258 ms | 259 ms (0.3 % more) | 5 % more |
| Web, a ride on Ba Cu: the most triangles | 210 265 | 236 644 | 300 000 |
| Web, the heaps | 856 MB to 859 MB | 860 MB to 863 MB | 1 000 MB |

The web values are from eight pages for each build, on this computer, in the order before, after, after, before. My first measure compared the preview with the live game, always in the same order, and it gave 7.6 % more on Ba Cu. That was not a fair measure: the live game was older, and this computer got slower from one page to the next one. So I measured again with two builds on the same server.

The last head with a change of the game (`414f67ab`, Test 53281589559) has these values: the time of the traffic 0.89 ms to 1.13 ms, and for the 12 rides of PT-99 at most 433 draw calls, 243 943 triangles, and 818 MB of video memory (`main`: 235 270 triangles and 804 MB). So the time of the traffic changes more from one CI computer to the next one than from `main` to this branch.

One ride of PT-99 (Nguyễn An Ninh to Bình Giã) had 168 608 triangles at most on `main`, and 210 096 and 210 986 in two runs of this branch, at the same place. That is 42 000 more, and the limit is 36 000 more. So I did this ride again on this computer with the two builds, and I counted the triangles of each part. At this place:

- The three near forms have 34 797. Their low forms and the ones beside them have 1 972 less than before. So this plan adds 32 825, and that is in the limit.
- The other 10 900 are not vehicles of this plan: one near tree (5 958), one more piece of the ground (2 304), and the traffic of that moment. I stood 1 m from the place of the other ride.

At the place with the same things in the view, the difference was 33 073.

The pictures of the near forms were 3.3 MB and 3.7 MB for each model at first. Now the color has 1 024 pixels with a small loss, and the relief and the shine have 512 pixels. I compared the two at 2 m and I see no difference.

## 5. The play tests

| Play test | Result |
|---|---|
| PT-114 `finished_models` (new), 4 runs | Pass |
| PT-115 `near_forms` (new), 4 runs | Pass. On Ba Cu I pass 30 vehicles with a near form, on Lê Lợi 15 |
| The change of a form (PT-115, run 3) | Cub: color 1.0 to 3.1, outline 2.2 % to 3.6 %. Xích lô: color 1.4 to 2.2, outline 1.1 % to 3.0 % (limits 6 and 5 %) |
| PT-106 `wide_vehicles`, run 3 (the goods) | Pass |
| All unit tests | Pass |
| CI on `4e58d919`, the first head of this branch | Test 53252372222: 18 jobs pass. The job "Tree build check" (164912390875) failed: its computer had no scipy, and the card of a finished model needs it. I put scipy in `tools/trees/requirements.txt`. Export 53252372197 and Models of World 53252372216 pass |
| CI on `13112206`, the second head | Test 53263555432: 16 jobs pass, and 3 fail (below). Export 53263555434 passes |
| CI on `414f67ab`, the last head with a change of the game | Test 53281589559 is green: 19 of 19 jobs. Export 53281589619 is green. In PT-109, 5, 12, 7, and 12 people crossed. In the 12 rides of PT-99 I touched no person |
| PT-85 on the preview | The page starts in 21 s to 24 s, and I can move at 23 s to 26 s. Four lines fail: a long frame while the packs `models` and `people` load. The live game has the same four |

**The three failures of Test 53263555432:**

1. `cross_the_street` (PT-109), run 6, job 164947770447: nobody crossed Ba Cu in 75 s. In the three runs 4, 5, and 6 there were 4 people together, and 19 to 33 in the three earlier runs of CI. **I think that my correction of the height was a part of the cause, but I cannot prove it.** A person steps aside only on the same sidewalk, and the code compared the heights. The new height changes a little along one sidewalk, so some free places were not free. And it took 52 microseconds for each point, so a new way took longer. Now the code compares the level of the sidewalk, and the height takes 19 microseconds. A new unit test failed before. I counted twenty runs with no pictures: 182 people cross on this branch, and 181 on `main`.
2. `finished_models` (PT-114), run 3, job 164947770413: the run took more than 300 s. It waited for 40 frames before each picture, and a frame of Medium takes 0.8 s in CI. Now it waits for 40 frames, or for 2 s when 10 frames are done.
3. `town_ride_north` (PT-99), run 2, job 164947770476: at Bình Giã and 2 Tháng 9, I rode into one person at 22.4 km/h, at (2539.8, -1646.5), after a stop behind a vehicle at a junction. This check is new (D-0038-06), and it must find such touches. No finished model and no changed sidewalk is on this street. So I wrote it here, and I did not change the traffic.

**A name in the files.** The files of the motorbikes from World have the name of a real model in the name of a part (`assets/world/cub_50.glb`, `dream_100.glb`, `scooter_tay_ga_1.glb`). No picture shows it. The finished files in `assets/finished/` do not have it. I did not change the files of World.

## 6. Open questions

| # | Question | Until I answer |
|---|---|---|
| 1 | My scooter in the game is a modern scooter, and not a Super Cub. Do I want to ride the finished Super Cub, or does my scooter get its own finish in step 3 (R10, "the Dream and the scooter")? | My scooter stays as it is |
| 2 | Is the blue frame right for a xích lô of Vũng Tàu, as I remember it? My photos are from Sài Gòn and Nha Trang | 60 % blue, the others grey |
| 3 | Are the two models good enough to make the others in the same way (step 3)? | The work stops here |
