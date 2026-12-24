# Report 0035: the game takes World plan 0022

| Field | Value |
|---|---|
| Plan | [0035](../plans/0035-world-plan-0022.md) |
| Branch | `feat/0035-world-plan-0022` at `ad2eab3` |
| Audit 1 | 2026-12-20 |
| Audit 2 | 2026-12-21, `main` at `d96f4b5` (section 6) |
| Audit 3 | 2026-12-21, `main` at `9be17db` (section 7) |
| Audit 4 | 2026-12-22, `fix/0035-report-3` at `0637d0d` (section 8) |
| Audit 5 | 2026-12-23, `fix/0032-street-lines` at `261f096` (section 9) |
| Result | The plan is built as it says. The people wear the colors of their orders, and no budget is worse. The merge waits for my look (acceptance 3). Two findings are on `main`, not on the branch: a bump of PT-91 (D-0035-01) and three checks that depend on the frame rate (D-0035-02). |

## 1. What I audited

- The report of the builder, the five commits of the branch, and the two commits of part A and of the status on `main` (`6d18f8c`, `cbfc167`).
- The lock of the branch against the lock of `main`, file by file (D1).
- The new set code of `tools/world/fetch.py` and `tools/world/worldfiles.py`, and their tests.
- Each CI run of the report.
- The pictures of R4: PT-58 and PT-75 before and after, and the sheets of `aerobics_leader`, `walker_1`, `rider_6`, and `swimmer_2`.
- My own run of PT-58 `morning_exercise` on the branch, with Godot 4.8.

## 2. What is good

- **D1.** The lock goes from `e22e001` to `82a4a77`. My comparison of the two locks: 26 models changed, each a member of the set `people` or `riders`, and in each only `mid.glb` and `far.glb`. The 37 other models, the hashes of the orders, the hashes of the two sets, the pictures of the atlas, and the photos did not change.
- **D2 and D3.** `fetch.py` calls `mix world.set` and reads its answer (`HASH.json`). It checks the hash, the atlas, and the count of the members, and it checks that each photo has the SHA-256 of its name. Each URI of a GLB must point to a file that the task wrote. `tools/world/set.exs` is removed, and `set_photos()` with it.
- **The colors.** In the pictures, each person wears the color of the order. The suit of `aerobics_leader` (`#c4362c`) is red, not near black, and the suit of `aerobics_5` (`#f2c33c`) is yellow. The trousers of `rider_6` (`#3f3b38`) are dark grey brown, not blue jeans. The shorts of `walker_1` (`#3c4654`) are dark blue. The builder measured the colors of the 26 people: each garment is now in the limits of World plan 0022, D5 (before: 15 of 38 results were out).
- **R5.** No budget is worse: PT-73 on Low 514 draw calls (limit 560) and 633 MB (limit 1 024 MB), the heap of PT-95 the same, R16 932 MB (limit 1 000 MB). The files of the sets are almost the same bytes as before: the game already took the photos out of each GLB (plan 0033), so the 17 % of World plan 0022 was already in the game.
- **The web build of the branch.** R18 of the pack `people` passes on the three pages now, and the frames are faster than on `main` the day before. R18 fails only on the pack `models`, as since plan 0032.
- **CI.** Each run of the report is as the builder says. On the code head `6089e14`: Test 50606986332 green in attempts 1 and 2, Export 50606986340 green, Models of World 50607027586 green. On the last head `ad2eab3`: Test 50629524755 green in attempts 1 and 2, Export 50629524835 and Models of World 50629576218 green. Each commit has my identity and no trailer.
- **My run of PT-58 on the branch** passed (250 s, Godot 4.8). Its screenshots show the same colors as the pictures of the builder: the blue T-shirts, the yellow top, and the white shirt of the group at 05:30.
- **The credits.** The builder found that `assets/CREDITS.md` and `data/credits.json` still named World `e22e001`, and a unit test failed on it. Corrected in `6089e14`.

## 3. Findings

**D-0035-01: in PT-91, a vehicle came toward me while I rode in the stream (medium, on `main`).** Test 50568212692, part 11, `traffic_ride` run 1, on `cbfc167` (a commit with no change of the game). The record: I rode at 5.6 m/s (20 km/h); vehicle 4 was 1.0 m ahead and 0.4 m to my left; the hit was at 25 km/h. A hit faster than my speed means that the vehicle came toward me: from the other lane, or in a turn across my way. This is not a check of time, and the builder correctly did not re-run it. The same game passed part 11 on `6d18f8c`. A vehicle that hits me is a defect of the traffic (plan 0032, the rules of section 9). The record and the artifact of the job (156033791114) are the start.

**D-0035-02: three checks depend on the frame rate, and each failed one time in CI (low).**

- **PT-80 `scooter_ride`, run 1:** "0 to 20 km/h takes 7.50 s of game time" (about 4 s ± 0.5 s, plan 0018, D2). The motion runs in each physics step, so the time from rest to 20 km/h does not depend on the frame rate. The measure starts at `_phys_start`. A scooter does not start while the showcase near it is not built (`Player.ride_hold`). On a slow computer that wait is longer, and it is in the measure. That is my guess, not a found cause.
- **PT-93 `walkers_boids`, runs 5 and 6:** "no walker stands for more than 4 s" (4.8 s in CI, 4.6 s one time in the workspace). The check adds the game time of each frame. At 6 times the speed a frame is about 0.9 s of game time in the workspace, so one frame more or less changes the result by 0.9 s.
- **PT-12 `fp_collision`, run 4 at 2400 × 1080:** "the scenario takes more than 180 seconds" (180.2 s). The run is at the limit of 180 s. AGENTS.md, section 5, says that a longer run must be split into phases.

Each of them costs a re-run of one to two hours of CI. A check of a time in a play test must measure what it names (the motion, the stand of a walker in the ticks of the simulation), and a run must have room under its limit.

**Not a finding: CI with Godot 4.8.** I counted the Test runs since 2026-11-25: I cannot show that Godot 4.8 made CI less stable. The failures of D-0034-06 and D-0035-02 are checks that depend on the speed of the computer.

## 4. The status of plan 0035

Built (2026-12-20). The merge waits for my look at the pictures of R4 (acceptance 3).

## 5. What comes next

1. My look at the pictures of R4, and the merge of plan 0035.
2. D-0035-01 and D-0035-02.
3. D-0034-04 (the miss of PT-37) stays open until a CI run gives a record.

## 6. Audit 2 (2026-12-21)

### 6.1 What I audited

- The report of the builder, and the commits from `2e50abc` to `d96f4b5` on `main`.
- Each CI run of the report. The merge of plan 0035 (`014939e`) has the tree of `2e50abc`, and the merge of `fix/0035-report-1` (`d96f4b5`) has the tree of `bd2ed7a`. Each commit has my identity and no trailer.
- The changes of `TrafficRoutes.join()`, `Traffic` (`_gives_way_in()`, `_in_my_way()`, `_comes_toward_me()`, `_dodge()`, `_pass_line()`), the three play tests of D-0035-02, and the notes in plan 0032, section 9, and in `docs/sim/boids-requests.md` (item 19).
- My runs on `main` at `d96f4b5`, with Godot 4.8 in the workspace: the unit tests, PT-91 two times, PT-93 run 5 with PLAYTEST_MAX_FPS=3, `hem_walk` run 8 at 2400 × 1080, and PT-94 (all four runs, then run 4 again on `d96f4b5` and on `09a14d9`, the commit before the corrections).
- The logs of each failed part of a Test run since 2026-11-25: 179 runs, 227 failed parts of the play tests.

### 6.2 What is good

- **The merge of plan 0035.** Test 50671177664, Export 50671177679, and Models of World 50671177630 on `014939e` are green. The status is Done (2026-12-20). The web build of `main` is at `09a14d9`.
- **D-0035-01.** The builder found the true cause, and my text of audit 1 was wrong (section 6.3). The correction has five parts, and each has a test that failed first: `test_traffic_routes.gd` (384 lines of the game went back across a corner, now 0) and `test_i_ride_ba_cu_through_the_junctions_and_no_body_touches_my_scooter` (12 of 40 rides with a touch, now 0). The first push failed in CI on a touch against the stream (Test 50698328995, part 11). The builder did not run it again, found that the cause was on `main` before, and corrected it with a second test that failed first (`test_i_ride_against_the_stream_on_ba_cu_and_no_body_touches_my_scooter`: 6 of 19 rides on `main`, now 0). The builder also wrote what the library boids does not have (request 19, a side for `dodge`).
- **My runs of PT-91 on `main`.** Two full runs: no bump, no frame with a touch. The least gap on the ride 0.59 m and 0.82 m, against the stream 0.53 m and 0.67 m. At the stop of 20 s, 9 and 11 vehicles went around me. In my first run, run 1 failed before the ride: "wait timed out after 30.0 s: the ground is ready", with 3 builds of the houses of the data not done (the first frame 31.8 s after the start of the engine, against 24.0 s in the second run). The last such failure in CI was on 2026-11-28 (7 of the 227 failed parts, all from 2026-11-26 to 2026-11-28). It is the slow start of my workspace, not a finding.
- **PT-93.** The stand of a walker now counts the steps of its simulation. A step is at most 0.4 s (`ShowcasePeople.MAX_DT`), less than `GAP_S` (1 s), so a long frame cannot hide a long stand. My run 5 with PLAYTEST_MAX_FPS=3 passes.
- **PT-12.** Run 4 is the beach wall, and run 15 the two palm trees, with a setup step on the sand. The walk from the hẻm onto the sand stays in run 12. The runs of the builder with PLAYTEST_MAX_FPS=3 at 2400 × 1080: 149.0 s and 112.2 s of the limit of 180 s.
- **The unit tests.** 350 of 350 pass in my workspace.

### 6.3 My errors in audit 1

- **D-0035-01.** I wrote that the vehicle came toward me faster than my speed, because the record said "the hit: 25.0 km/h". That number is the speed of my own scooter (`Player.hit_note`, `ride.speed`), not the speed of the hit. The velocity of vehicle 4 in the same record was 0.27 m/s. The vehicle stood almost still in my way, and I rode into it, as the builder found. The finding was correct (a defect of the traffic); my reading of its record was not.
- **D-0035-02, PT-80.** My guess was `Player.ride_hold`. The builder showed that it is not the cause: the hold acts only under 0.05 m/s, and the measure starts at 0.5 km/h.

### 6.4 Findings

**D-0035-02, PT-80, stays open.** The builder did not find the cause of the 7.50 s, and did not change the check. When the check fails, a new step writes the record of each frame of the start (the speed, the stick, the hold, a hit). That is correct: the next failure gives the cause.

**D-0035-03: `hem_walk` run 8 at 2400 × 1080 stops at the same point (low, on `main`).** Two failures in about 180 Test runs since 2026-11-25, each at 18:01, with the same point: Test 49358342634 on `50ba0069` (job 151898233042), the player stops at (21.48, 0.72), and Test 50734910976 on `d96f4b5` (job 156556949205), at (21.50, 0.70); each 6.75 m before the point (28.25, 0.15). A failure at the same point two times is not chance. In my run on `main` (it passes): the narrowest free path at 18:00 is 1.00 m at x 21.8, and the walk turns at (20.25, −0.20), (21.00, 0.15), and (28.25, 0.15). A free path of 1.00 m with the line at z 0.15 goes from z −0.35 to z 0.65. The player stopped at z 0.70: out of the free path. With the radius of the player (0.25 m), the middle of the player must stay from z −0.10 to z 0.40 there. `stick_straight()` stops 0.6 m or less from its point, and the next part of the walk starts where the player is, not on the line. My guess: at a low frame rate the walk to (21.00, 0.15) ended up to 0.55 m to the side, and the straight walk from there to (28.25, 0.15) went into the thing at the edge of the free path. I did not find the thing, and I did not prove the guess.

**D-0035-04: PT-94 run 4 is at its limit (low, on `main`).** PT-94 fails when the traffic takes more than 2 ms of the main thread in a frame (`MAIN_MS`, the mean). This is a time on the clock of the computer, not the game time. My full run on `main` failed in run 4 (the junction, High): 2.02 ms. Run 4 again: 1.93 ms on `d96f4b5`, and 1.94 ms on `09a14d9`, before the corrections. Thus the corrections of D-0035-01 did not make the traffic slower (the rules, "upkeep", 0.40 ms to 0.42 ms), but the check has no room: the builder gave 1.22 ms to 1.92 ms. The largest part is "show", the draw of the vehicles (`TrafficView`): 1.15 ms to 1.23 ms of the 1.93 ms to 2.02 ms. In runs 1 to 3 the means were 1.36 ms, 1.35 ms, and 1.58 ms.

**Not a finding, but a note: a job run again outside my rule.** After the merge of `fix/0035-report-1`, `hem_walk` failed in part 9 of Test 50734910976. That is not a check of time, and my rule said to stop. The builder ran the job again (job 156607380376, green) and told me why: the same failure was on `main` before, and the tree of `d96f4b5` is the tree of `bd2ed7a`, where the part passed two times. The reasons are correct, and the builder wrote them in the report. My rule did not cover a failure that was on `main` before; the next prompt covers it.

### 6.5 The status

- Plan 0035: Done (2026-12-20).
- D-0035-01: corrected.
- D-0035-02: PT-93 and PT-12 corrected; PT-80 open until a CI run gives its record.
- D-0035-03 and D-0035-04: open.
- D-0034-04 (the miss of PT-37): open. No miss in this round.

### 6.6 What comes next

1. D-0035-03 and D-0035-04.
2. The web build of `main` after the corrections of the traffic (it is at `09a14d9`), and PT-85 with the traffic.

## 7. Audit 3 (2026-12-21)

### 7.1 What I audited

- The report of the builder, and the commits from `efe0a70` to `9be17db` on `main`. The merge `7b9029d` has the tree of `28b1f1b`. Each commit has my identity and no trailer.
- Each CI run of the report. All are green, and Test 50854942992 is green in attempts 1 and 2.
- The changes of `scenes/world/traffic_view.gd` and `playtests/hem_walk.gd`, and the code of PT-85.
- My runs on `main` at `9be17db`: the unit tests (350 of 350 pass), PT-94 (all runs), `hem_walk` run 8 at 2400 × 1080 with PLAYTEST_MAX_FPS=3, PT-90, and PT-91. All pass. I looked at the screenshots of PT-90 and PT-91.
- I did not open the web build: my workspace cannot reach its address. The values of PT-85 are those of the builder.

### 7.2 What is good

- **D-0035-04, corrected.** My run of PT-94: 1.01 ms, 0.95 ms, 1.02 ms, and 1.21 ms in runs 1 to 4 (the limit is 2 ms). Run 4 was 1.93 ms to 2.02 ms in audit 2, and its part "show" went from about 1.2 ms to 0.61 ms. The view now keeps which parts show. I looked for other code that hides a part and leaves the view with an old value: there is none. The switch of the traffic (off, some, town) passes in PT-90.
- **D-0035-03, corrected.** My guess of audit 2 was correct: the walk ended out of the free path at a low frame rate. The thing is a plant pot. In my run the player ended at (21.42, 0.67), stepped back to (21.42, 0.07), and the run passed. The walk also has a record now for the next stop.
- **PT-91.** No bump and no touch. The least gap is 0.60 m on the ride and 0.82 m against the stream.

### 7.3 Findings

**D-0035-05: buildings stand on the asphalt of the traffic streets, and riders go through them (medium).** In the two screenshots of PT-91 on Ba Cu, a grey box and an orange box stand on the right lane. In the first picture, parts of a rider come out of the grey wall. All checks of the run passed.

![Boxes of the town on the asphalt of Ba Cu](0035/boxes_on_ba_cu.jpg)

- These are the plain boxes of the town (`TownField`), not the lots of the data. They have no collision. PT-90 looks for a vehicle off the road, in a lot, or in a parked row, but not in a box of the town. D-0032-05 corrected the lots only. My runs of PT-91 in audit 2 made screenshots at the same places, and I did not report it: my error.
- The box `bc0f3067-0ac` is 2.1 m from the place of my stop, and it goes 4.4 m into the asphalt.
- My count from `data/geo/build/town/` and `roads.json`, on the streets of `routes.json`: 406 boxes go more than 0.3 m into the asphalt, and 303 more than 1 m. This is the most that can show: the game leaves out a box under a lot. The most are on Ba Cu (96 boxes), Trần Phú (91), Trương Công Định (33), Thống Nhất (17), and Lê Lai (15).
- One cause on Ba Cu is its width: 26 m of asphalt in the data, but the fronts of 2019 are 22.5 m apart (plan 0032, Q5). With 12 m, 40 boxes stay on the asphalt. Thus the width is not the only cause: the boxes also need the cut of the roads, which only the boxes of the raster have now (D-0009-27).

**D-0035-06: PT-85 passes a page that got no pack (low).** In run 1 with the traffic, no pack came, and the page passed. `packFrameFailures()` gives no failure when there is no pack, and R16 (650 MB) had no pack in it. A test with nothing to measure must not pass.

**Not new: R18 and R19 on the web.** The longest frames of 759 ms to 896 ms are over the limits. Plan 0031, section 9, round 4, says that these limits are out of reach on the web. PT-85 measures with a slow software renderer. The web build is for a quick review. No work now.

### 7.4 The status

- D-0035-01, D-0035-03, and D-0035-04: corrected.
- D-0035-02: PT-80 open until a CI run gives its record.
- D-0034-04 (the miss of PT-37): open. No miss in this round.
- D-0035-05 and D-0035-06: open.

## 8. Audit 4 (2026-12-22)

### 8.1 What I audited

- The report of the builder, and the five commits of `fix/0035-report-3`. Each has my identity and no trailer.
- Each CI run of the report. The results are as the report gives them. Test 50999005164 on the head `0637d0d` is green in attempts 1 and 2. The first run of the branch (50969843917) failed in three jobs, and the report names them.
- The change of the traffic, of the play tests, and of PT-85. I looked at the nine sheets.
- My runs on the branch: the unit tests (356 of 356 pass), PT-91 (one time), and PT-90 run 1 (four times, and three times on `main`). I did not finish PT-94: the values are those of CI.
- I did not open the preview: my workspace cannot reach its address.

### 8.2 What is good

- **D-0035-05, corrected.** No box of the town stands on the asphalt of a traffic street in the test of the data. In my run of PT-91, no vehicle was in a box. Ba Cu now looks like a street: 12 m of asphalt, sidewalks, trees, and shop fronts on the two sides.
- **The ride.** No bump and no touch. The least gap is 1.11 m with the stream and 0.67 m against it.
- **D-0035-06, corrected.** A page of PT-85 that must get a pack and gets none now fails.
- The builder made the tests first, and did not change a limit. The questions Q9 to Q14 give the measurements for each street.

### 8.3 Findings

**D-0035-07: fewer vehicles pass me at the busy hour (medium, on the branch).** PT-90 run 1 needs 20 vehicles past me in 60 s at 17:00. In my workspace:

| Version | Vehicles that passed me | Result |
|---|---|---|
| `main` | 29, 29, 29 | 3 of 3 pass |
| the branch | 19, 17, 23, 19 | 3 of 4 fail |

In CI the count went from 47 to 34, so CI passes. The builder gave the two values in plan 0032, but did not name the drop in the report. More vehicles are in the view along the street (about 15 in place of 5), but not nearer: 4.6 to 6.0 within 100 m, as on `main`. The cap of 60 is full in each run. My guess: a vehicle that I see now stays to the end of the cards, and it takes a place of the 60, so fewer come near me. I did not prove it. D-0032-04 (the street is thin at the busy hour) was the reason for this work, so the flow at my place must not go down.

**D-0035-08: a sidewalk goes across the road at the junctions (medium, on `main` also).** At Ba Cu and Lê Lai, the sidewalk of Lê Lai covers the full width of Ba Cu (the first picture).

![A sidewalk across Ba Cu at Lê Lai, and ground on the asphalt of Trương Công Định](0035/sidewalk_across_the_road.jpg)

- The cause of the sidewalk: `DataLots._add_sidewalk()` draws one strip along the full piece of a street. It does not stop at another road. The sidewalk of `RoadBuilder` stops there (D-0026-30).
- My count from `lots.json` and `roads.json`: about 120 places where such a strip lies on another road.
- The second picture is a different thing: triangles and bands of light ground lie on the asphalt of the junction of Trương Công Định. This is D-0009-29 of 2026-11-25, which is still open.

**D-0035-09: the wires end at a wrong height at the houses (low, on `main`).** The builder found it: `StreetPoles._add_drop()` reads the height of the ground at the wrong point. 216 of 371 ends are more than 1 m wrong.

**D-0035-10: PT-91 stops at the wait for the ground on a slow computer (low, a test).** In my run, five houses of the data were not built after 30 s. All the other checks passed. The time of a setup wait says nothing about the game. It can be longer.

**D-0035-11: 209 buildings of 2019 are missing in the town (medium, on `main` since `dbd6b64e`).** The builder found it in the work for Q9 to Q14. The build takes the buildings out that stand on the water of a lake. That check reads a place of the map (x, north) as a place of the game (x, south). So it looks at the mirror place, on the other side of the middle of the map: 209 buildings on land are out, and 0 buildings are really on the water. Not corrected: my rule for the streets of 2019 was that no building moves, and this change adds buildings.

**PT-37, one slow chunk in CI (3 577 ms).** It did not come again, and PT-37 now writes the parts of the slowest load. No work until it comes again.

### 8.4 The status

- D-0035-05 and D-0035-06: corrected. In `main` since 2026-12-22 (the merge `f0a423a7` of `fix/0035-report-3`).
- D-0035-07 to D-0035-10: open. I want D-0035-07 corrected before the merge. Later the same day: corrected on `fix/0035-report-3` (the notes of plan 0032, section 9), and in `main` with the same merge. CI was green two times on the head `cac12e5b` (run 51152016423, attempts 1 and 2). The price: the traffic takes 1.4 ms to 1.6 ms of a frame in PT-94 run 1, against 1.1 ms to 1.3 ms on `main` (the limit is 2 ms).
- PT-91 failed two times in CI on the branch: a touch at 5 cm, and a scooter that a vehicle pushed at the place where the test put it. Both are corrected (the notes of plan 0032, section 9).
- D-0035-02 (PT-80) and D-0034-04 (PT-37): open until a CI run gives a record.
- D-0035-11: open.

## 9. Audit 5 (2026-12-23)

### 9.1 What I audited

- The report of the builder on part A (in `main` since `f0a423a`) and part B (`fix/0032-street-lines` at `261f096`, not merged). Each commit has my identity and no trailer.
- The CI runs of the green results: Test 51152016423 and 51235561478 (each green in attempts 1 and 2), Test 51197475447, and Export 51197475348.
- The code of the traffic, of the start of the world, and of the play tests, and the 12 sheets of the streets.
- My runs on the branch, on a computer with 2 processors and no graphics card: the unit tests (373 of 373 pass), PT-90 run 1 (two times), PT-91 (two times), PT-92, PT-94, and the ride of PT-80 with the traffic on (run 1 one time, run 5 three times).
- I did not open the preview: my workspace cannot reach its address. The values of the web are those of the builder.

### 9.2 What is good

- **D-0035-07, corrected.** 29 and 30 vehicles passed me in 60 s in PT-90. Before the correction it was 17 to 23.
- **D-0035-08 and D-0009-29, corrected.** The sheets show no sidewalk and no ground on the asphalt of the junctions.
- **The streets of 2019 (Q9 to Q14).** Ba Cu, Lê Lai, Thống Nhất, Trần Phú, and Trương Công Định look like streets now: the line is in the middle, and the two sides have a sidewalk where there is room.
- **PT-91 passes:** no bump and no touch. The least gap is 0.44 m with the stream, 0.65 m against it, and 1.57 m on foot.
- **The scooter near Bãi Trước with the traffic on.** PT-80 has no traffic now, because the rider had a bump in 3 of 7 runs of the builder. I rode it with the traffic: 4 of 4 runs with no bump.
- The report says first what got worse, as I asked.

**Not a finding: two stops for time.** My first run of PT-91 and run 3 of PT-94 went over 300 s on my slow computer. PT-91 passed the second time, and the two are green in CI. Runs 1 and 2 of PT-94 are in the limit (1.28 ms and 1.60 ms of 2 ms).

### 9.3 Findings

**D-0035-12: on Low, a scooter of the traffic near me has missing parts (medium, on `main` since plan 0032).** The web build uses Low.

![The three scooters of the traffic at 5 m, on Low and on Medium](0035/scooters_low_medium.jpg)

- The Cub has no fork and no handlebar, and its front wheel stands free in the air. The rear tires of the Cub and the Dream are missing, and the front tires have corners. The helmets have holes.
- The cause: on Low, each vehicle with meshes has the level "low" at each distance. `WorldRow.simpler()` keeps about 20 % of the triangles of the far level, and it takes away thin parts first. The spokes stay and the tires go.
- Plan 0032 says that the rider keeps the helmet at this level. My picture shows that this is not true for two of the three riders. I did not look at a vehicle this near in audits 1 to 4.
- One vehicle with its rider has 1 874 triangles on Low and 12 530 on Medium.

**D-0035-11: 209 buildings of 2019 are missing (medium, on `main`).** The builder found it. I read the code and agree: `on_water()` takes a place of the map (x, −z), and `buildings_on_land()` gives it a place of the game (x, z). `write_houses()` in `tools/geo/build.py` has the same mistake for the houses of World. It takes no house out now, but it can later.

**D-0035-13: with the houses of the data, the web start on Ba Cu is too late (medium, on the branch).** I can move after 48 s as a computer (20 s with the old look), and after 231 s as a phone with an empty cache (114 s with the old look). `start_waits_for()` waits for all the houses within 85 m on Low, and `DataLots` builds each side of a piece of a street as a whole. On a computer there is no difference. The times are from a slow software renderer, so a real phone is faster, but the houses cost the same share there.

**D-0035-14: D11 fails (low, on the branch).** The traffic takes 9.1 % to 11.1 % of the time of a frame on the web in the six measures of the last two builds (the limit is 10 %). The new rules added about 7 % to the time of the traffic.

**Small things in the sheets (low):**

- A piece of ground of 1 m by 3 m comes through the left sidewalk of Ba Cu at Trần Hưng Đạo.
- Two pieces of sidewalk lie between the carriageways at Trương Công Định and Quang Trung.
- The sidewalks of Lê Lợi stop at each footway of the map that crosses the street.

**Known and not new:** many houses of Trần Phú and Trương Công Định are plain boxes. That is the next step of plan 0009, not a defect of this branch. R18 and R19 are out of reach on the web (plan 0031).

### 9.4 The status

- D-0035-07 to D-0035-10: corrected, in `main`.
- D-0035-11 to D-0035-14: open. I want them corrected on `fix/0032-street-lines` before its merge. Later the same day: corrected on that branch (the notes of plan 0032, section 9, and the measures in `docs/web/load.md`). The sheets of the scooters on Low, before and after: [3 m](0035/scooters_low_3m.jpg), [5 m](0035/scooters_low_5m.jpg), [10 m](0035/scooters_low_10m.jpg), and [the parked motorbikes](0035/scooters_parked.jpg).
- The three small things of the sheets: corrected on the same branch.
- D-0035-15 to D-0035-17: open, low (the notes of plan 0032, section 9). The build found them: small rests of boxes at the curb of Ba Cu, a vehicle that passes on the left of a scooter that slows for a left turn, and the far ground over a sidewalk.
- **The merge.** CI on `fix/0032-street-lines` was green two times on its head `d49c8d8f` (Test 51399176672, attempts 1 and 2). The merge into `main` is `d47cd2b0`. CI on `main` is green (Test 51441591817, Export 51441591785). The web build of `main` is `d47cd2b0e183`: the measures are in `docs/web/load.md`.
- D-0035-19: corrected in step 1 of plan 0036. On the web at Bãi Trước, the first frames of the traffic just after "can move" have one frame of 1.2 s to 1.4 s (0.6 s to 0.7 s before audit 5). With the traffic off it is 0.45 s. Now the traffic shows after all its parts drew one time, at most one new kind of material in a frame: the longest frame is 0.8 s to 1.0 s (report 0036, section 1).
- D-0035-02 (PT-80) and D-0034-04 (PT-37): open until a CI run gives a record.
