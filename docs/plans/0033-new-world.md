# 0033 The game takes the new World: people who walk, and light that follows the hour

| Field | Value |
|---|---|
| Status | In progress (2026-12-13). Approved (2026-12-12). Q1: the new file of the model, and a request to World (my decision, 2026-12-12). R1 to R6 are built (section 9, 2026-12-14). In `main` since 2026-12-15: the merge `525f2f89` of `feat/0033-new-world`, with the corrections of report 0033 (D-0033-01). Acceptance 2 (the walkers on my phone) waits for me. |
| Branch | `feat/0033-new-world`, made from `main` after `fix/0032-report-1` is in `main`. |
| Depends on | 0023 (the models of World), 0026 (the people of the showcase), 0032 (the walkers and the riders with boids), 0031 (the web build and its measures). |
| Changes | 0023 (the lock, the import, sets), 0026 (R10: the walkers), 0032 (D8, D10: the riders and the walkers), AGENTS.md section 5e. |

## 1. Goal

The people of the town walk as people walk. A walker's feet stay on the ground with no slide, a slow person strolls, a person who stops stands with the idle movement, and a child walks as a child. The windows of a house are dark by day and lit at night. The people take less memory than now.

## 2. Out of scope

- New kinds of people or new clothes (a request to World that I send).
- The shared skin picture of a set by URL (a proposal of World that I did not decide).
- A change of the pose "stand" of World.
- New models of buildings.

## 3. What is there now

- The lock of the game is World `e8754d6` (2026-11). World is at `e22e001` (2026-11-27). Between them, World made (report 0009, section 10.5a):
  - plans 0020 and 0021 of World: the clips `walk`, `stroll`, and `idle` with feet on the ground, steps 7 cm to 11 cm wide, arms 15° to 22° to the front, a trunk lean of 1° to 2.5°, people of 8 to 75 years, and the hand `hang`;
  - the extras of each clip: `speed` (m/s), `stride`, `cadence`, `contacts` (when each foot is on the ground);
  - sets of people with one atlas (`POST /sets`, `"atlas": true`; World `docs/requests.md`, "Many people"): 12 people at the mid level are 6.4 MB, against 16.6 MB alone;
  - the light of a level: `COLOR_0` (alpha the occlusion), `_FINISH` (roughness, metal), `_LIGHT` (the light of a point for a level with no bake); a lit pane is glass in its base color, and its light is only in the glow image or `_LIGHT`;
  - the corrected trousers at the mid and the far level.
- The walkers of the showcase and of the sidewalks move by boids (plan 0032, D10). The game plays one walk clip at one speed: the speed of the boid and the speed of the clip are not the same, so the feet slide.
- The windows of the models of World are lit by day.

## 4. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | The lock goes to the newest World (`e22e001` or later) with `tools/world/fetch.py --update`. Each model gets its new files. The review sheets of PT-56 show each model before and after, side by side, in `docs/world/new-world.md`. A model that looks worse is a finding, not a reason to keep the old lock. | One step for all the work of World since 2026-11. |
| D2 | A walker plays its clip at the speed of its boid: the play speed of the clip is the speed of the boid divided by the `speed` of the clip. Under 0.9 m/s a walker plays `stroll`, over it `walk`, with a blend of 0.3 s. A walker that stops plays `idle`. A walker never plays a clip at less than 0.6 or more than 1.4 of its speed: the boid of a walker keeps its speed in that band of its clip. | The feet stay on the ground. |
| D3 | The people of a place are one set with one atlas: the walkers, the sitters, and the swimmers of the showcase; the walkers of the sidewalks; the riders of the traffic. `tools/world/fetch.py` orders a set (`POST /sets`) and gets the images of the set, and the lock has the set. On the web the images of the set are in the pack `people` (plan 0031). | Less memory, fewer files, fewer draw calls. |
| D4 | The light of the models of World follows the hour: by day a lit pane shows its glass, and the glow and `_LIGHT` show only at the hours of `data/look/grading.json` when the lamps are on. A far level keeps its image. | The windows are lit by day now. |
| D5 | The budgets hold: PT-73 on Low (at most 560 draw calls), PT-94, and R16 of plan 0031 on the web (at most 1 000 MB). The memory of the people is measured before and after, in a table in `docs/world/new-world.md`. | The new files must not make the game heavier. |

## 5. Requirements

- **R1.** The new lock (D1), with `fetch.py --check` green in CI, and the sheets before and after.
- **R2.** The clips of D2, with a unit test: for a boid at 0.5, 0.9, 1.2, and 1.6 m/s, the clip and its play speed; and the band of the boid speed.
- **R3.** The sets of D3, in `data/world/orders.json` and the lock, and their load in the game. `fetch.py` gets each image of a set one time.
- **R4.** The light of D4, with a unit test on one model with lit panes at 12:00 and 20:00.
- **R5.** The measures of D5.
- **R6.** AGENTS.md, section 5e: the sets, the clips, and the light.

## 6. Play-test scenarios

- **PT-96 `walk_feet`.** Three walkers of the showcase (a man, a woman of 62, a child of 8) at three speeds each: in each step, a foot that is on the ground (the `contacts` of the clip) moves at most 3 cm along the ground. The screenshots: each walker from the side at 3 m, at the moment of a step, at 12:00.
- **PT-97 `windows_by_hour`.** A street of houses of World at 12:00 and at 20:00: by day no pane is brighter than the wall next to it; at night the lit panes are.
- PT-56, PT-73, PT-75, PT-90 to PT-95, and the other play tests pass.

## 7. Acceptance criteria

| # | Criterion |
|---|---|
| 1 | The play tests pass, and CI is green two times on the head. |
| 2 | I look at the walkers of Bãi Trước and Ba Cu on my phone, and they walk as people walk. |

## 8. Open questions

- **Q1.** A model of the new World that looks worse than the old one: does the builder keep the old file of that model, or send me the request to World? (I answer. The audit recommends: the new file, and the request to World.) **Answer (2026-12-12):** a model of the new World that looks worse keeps its new file, and the builder gives me a request to World for it, written for any user of World.

## 9. Notes of the build (2026-12-14)

The record of the work, with the pictures and the measures, is `docs/world/new-world.md`.

- **R1.** The lock is World `e22e001`. The job "Models of World" made the files of each model again. The import of the new files has no tangents of Godot and shows the colors at the points (`docs/world/new-world.md`, section 2). I looked at the sheets of PT-56 before and after for the 63 models (section 3 of that document). The people now show the colors of their clothes and shoes. Two models look worse in one point: the sport suits of `aerobics_leader` and `aerobics_5` are dark with bright streaks, not the colors of their orders. They keep the new files (Q1), and the request W5 is for World.
- **R2.** A walker plays `stroll`, `walk`, or `idle` at the speed of its boid, in the band of 0.6 to 1.4 (`WalkerGait`). The clip plays at the speed at which the walker goes on the screen in each frame: a walker is shown one tick of the simulation back in time, on the line of its last steps, and `TownSim` gives the time of each step. PT-96 passes: the most slide of a foot on the ground is 0.012 m to 0.023 m (before R2: 0.060 m to 0.298 m). Two changes of the walkers came with the new places on the screen: a walker does not turn back while a walker near it goes on (`_near_mark()`), and a walker measures my side on the line of the way at my place (`_off_line()`; PT-93 failed one time in CI at a bend of the line of S5). PT-96 also stops the time for its screenshot at the end of a frame: with the stop in `process_frame`, the time limit of the play test counted one frame as 100 s, and the runs went over 180 s in CI.
- **R3.** The people are two sets with one atlas, `people` and `riders`. The pack `people` of the web is 17.9 MB (56.7 MB before), with 13.8 MB of textures in memory (79.2 MB before), and its scenes load in 229 ms (980 ms before).
- **R4.** The lit panes glow only when the lamps are on. PT-97 passes at 12:00 and at 20:00, and failed before R4 (each of the 27 panes was brighter than its wall at 12:00).
- **R5.** The budgets hold. The numbers are from CI: before, `main` at `db2c97ef` (run 49157063308); after, `16654b1ca4de` (run 49174350276).

| Measure | Limit | Before | After |
|---|---|---|---|
| PT-73, Low: the most draw calls of a shot | 560 | 514 (S3) | 514 (S3) |
| PT-73, Low: the most triangles of a shot | 300 000 | 254 598 (S3) | 258 538 (S2) |
| PT-73, Low: video memory | 1 024 MB | 656 MB to 658 MB | 635 MB to 637 MB |
| PT-73, High: the most draw calls of a shot | 2 000 | 1 060 (S3) | 1 060 (S3) |
| PT-94, Low: the draw calls that the traffic adds | 40 | 26 | 26 to 27 |
| PT-94, Low: the triangles that the traffic adds | 40 000 | 9 422 to 9 579 | 9 549 to 9 636 |
| PT-94, Low: the most draw calls with the traffic | 600 | 413 | 414 |
| PT-94: the time of the traffic on the main thread (mean) | 2.0 ms | 0.87 ms to 1.30 ms | 1.02 ms to 1.26 ms |
| PT-69, Low: the most draw calls of a view | 600 | 269 | 269 |
| PT-69, Low: video memory | none | 655 MB to 662 MB | 634 MB to 641 MB |

  On the web (`docs/web/load.md`, plan 0033, R5): the build of `16654b1ca4de`, with PT-85 on Bãi Trước and on Ba Cu with `look=data`, two runs. R16 passes (671 MB to 789 MB of 1 000 MB) and D11 passes. R18 of plan 0031 is still out of reach (the longest frame of the pack `models` is 478 ms to 698 ms, as before the new World). On 2026-12-14 I deployed the head `9b14070f66b9` (the branch URL `https://feat-0033-new-world-vung-tau.fifo.workers.dev`) and ran PT-85 two times again: R16 passes (672 MB to 803 MB), D11 passes (92 % and 93 %), and the pack `models` is 483 ms to 625 ms. On Bãi Trước, the frames of the pack `people` are at the limit of R18: in five runs of each build on the same day, 2 of 5 runs of the head and 1 of 5 runs of `16654b1ca4de` are above it.
- **R6.** AGENTS.md, section 5e: the new World, the sets, the clips of a walker, and the light of the hour, with PT-96 and PT-97.
- **The CI of `1d49b917` (run 49186973194), and the changes after it.** Two play tests failed, and I changed the game for each, with a unit test that failed first.
  - PT-92: a vehicle of Lê Lợi stood 19.1 s on the asphalt of Ba Cu, 26 m from the middle of the junction. It went through the junction 6 m to the left of its lane, and on its next lane the north curb of Ba Cu held it: the point that it follows was across the corner of the block. Thirteen CI runs before (also on `main`) had stands of 1.4 s to 2.9 s at the same place. Now a vehicle that a curb holds almost still (slower than 0.5 m/s), more than 1 m out of the half of its lane, goes along the curb toward its lane when I am not near it (`fdc56792`). In five runs of PT-92 after the change, the longest stand was 0.6 s, near me.
  - PT-74, run 8: the body was 9 cm in the deck of the jetty of Cầu Đá for one step, 3.3 m from the land end. The same failure was on `main` before `f2b94c65` (CI runs 49122663822 and 49127818523). The deck was one box of 107 m: on it, `test_move()` of Godot Physics goes down through the top at some points, so `up_out_of_parts()` does not find the top. A unit test makes this box as `KnownPlaces` makes it: the body stayed in the deck at 6 of 54 points, and a cast down went through the top at 6 of 54 points. Now a box of a known place is in pieces of 8 m or less (`9b14070f`): the unit test passes, and a probe of 3 600 points found no point where the body stays in the deck.
  - A walker measures my side only when I am in front of it, and it finds its place on its line with a binary search (`a309b228`). The walkers do the same things as before.
- **Report 0033, D-0033-01 (2026-12-14).** PT-96 failed in 2 of your 3 runs (the man at 1.16 m/s: 3.6 cm and 3.0 cm). Two causes: a walker turned round the middle of its body, and in a step with a turn of 9° to 14° the ball of the foot on the ground moved 1.8 cm to 2.6 cm more than with no turn; and at a turn back, the front of a walker turned with its boid one tick before the walker turned on the screen, and the foot slid 10 cm to 23 cm. Now a walker turns round the ball of the foot that is on the ground (`turn_round_feet()`), and its front follows its motion in its last step on the screen. Two unit tests failed first (3.3 cm to 3.6 cm, and 8.6 cm to 18.5 cm). PT-96 passed 10 times in a row at the frame rate of the workspace and 10 times with `PLAYTEST_MAX_FPS=10`, and with no renderer at about 140 frames each second (`docs/world/new-world.md`, section 4).
- **Report 0033, D-0033-01, round 2 (2026-12-15).** The first CI run of the head `ea48bb53` failed PT-96: the man at 1.16 m/s, 3.2 cm in a step with a turn of 13°. The cause: in CI a frame is 0.1 s to 0.4 s, longer than a tick of the simulation. In such a frame, the clip moved the foot on the ground along the front of the frame before, but the walker went mostly along the front of this frame, and the foot slid to the side. Now in a frame of at most 0.5 s, the walker goes along its front of the frame before and then turns round the foot (`_front_step()`). The unit test with long frames failed first (3.1 cm in frames of 0.3 s, 5.2 cm in frames of 0.1 s and 0.4 s by turns). PT-96 with no renderer and frames of 0.1 s to 0.4 s at random: 2.5 cm to 3.6 cm before (2 of 5 runs failed), 1.2 cm to 1.8 cm after. Then PT-96 passed 10 times in a row at the frame rate of the workspace and 10 times with `PLAYTEST_MAX_FPS=10` (`docs/world/new-world.md`, section 4). Out of reach: in frames of 0.4 s each, on a way that turns 17° each second, a foot slides 6.4 cm (a shift of more than 0.15 m from the place of the walker is necessary).
- **What is left.** The feet of World have no bone at the heel or the toe tip: PT-96 measures the ball of the foot. R18 of plan 0031 is out of reach on the web: the pack `models` in all the pages, and the pack `people` on Bãi Trước in some runs (`docs/web/load.md`). D11 on the web is near its limit: two runs of `a309b2289c41` failed at 88 %. Acceptance 2 (I look at the walkers on my phone) waits for me.
- **The requests to World** (`docs/world/new-world.md`, section 7): W1, a task that builds the files of a set in a clone; W2, the finish of the materials of an atlas; W3, one file for an image that is not in the atlas; W4, say that a level with no maps has no UVs; W5, a garment with a color has that color.
