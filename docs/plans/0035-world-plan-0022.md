# Plan 0035: the game takes World plan 0022

| Field | Value |
|---|---|
| Status | Done (2026-12-20). In `main` since 2026-12-20: the merge `014939e7` of `feat/0035-world-plan-0022`, after my look at the pictures of R4 (report 0035, audit 1, acceptance 3). Approved (2026-12-19). |
| Depends on | Plan 0033 (the new World, the sets of people), plan 0034 (Godot 4.8), World plan 0022 (`82a4a77` on `main` of `sntran/World`) |
| Branch | `feat/0035-world-plan-0022` |

## 1. Goal

The game moves its lock of World from `e22e001` to `82a4a77`. Then:

- The people wear the colors of their orders. A red aerobics suit is red, not near black, and a yellow suit has no green top.
- The game stops two of its own steps for the sets: `tools/world/set.exs` and the extraction of the photos (`worldfiles.set_photos()`).
- No budget gets worse.

## 2. What changed in World

World plan 0022 (`docs/plans/0022-what-a-set-needs.md` of World) did the five requests of `docs/world/new-world.md`, section 7:

| Request | World plan 0022 | What it changes in the game |
|---|---|---|
| W1: no task for a set | D1: `mix world.set SET.json DIR LEVEL... [--origin URL]` writes the files of a set with the names and the bytes of `/s/`, and `DIR/SET.json`, and prints the hash. | `fetch.py` uses it in place of `tools/world/set.exs`. |
| W2: the materials of an atlas were full metal | D2: a group of an atlas with no finish image has the roughness and the metal of its members (0.75 and 0.0 for the people of the game). | Nothing in the game: the game gives the roles `atlas` and `atlas_*` its own material `person_atlas` (plan 0023, D3: a material of the game for each role). |
| W3: the photo of the skin in each GLB | D3: each image that is not in the atlas is one file of the set, `HASH.photo.SHA.EXT`, and each GLB refers to it by a URI. | `fetch.py` takes these files in place of `set_photos()`. |
| W4: the documents did not say that a level with no maps has no UVs | D4: text in `docs/format.md` and `docs/projects.md`. | Nothing: the import files already have `meshes/ensure_tangents=false`. |
| W5: the color of a garment was not the color of its order | D5: the texture of a garment gives only the light (0.85 to 1.2 of its median), and the order gives the color. 35 of the 52 garments of MakeHuman failed before, with one color or more. | Each person of the sets with a color in its order changes. |

World measured the two sets of the game (section 8 of World plan 0022): the count of the materials of the atlas does not change (people: 8 at `mid`, 1 at `far`; riders: 4 and 1). The files of `mid` and `far` together are 17.1 % smaller for `people` and 10.0 % smaller for `riders`.

World also puts the hair under the clothes at `far`, so that a hat shows. No person of the game has a hat of MakeHuman.

## 3. Out of scope

- The trim of a garment (a belt, a buckle, a sole, a stripe) now takes the color of the order too. That is an idea in `TODO.md` of World, for a later World plan. At `mid` and `far` these parts are small.
- The patch of skin at the left hip of `female_sportsuit01` at `mid`. It was there before. It is open in World.
- A deploy of the factory of World. The job "Models of World" builds the files in a clone.
- New people, new clothes, new colors.

## 4. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | The lock goes to World `82a4a77`: the job "Models of World" (`.github/workflows/world.yml`) builds the files with a clone at that commit (`fetch.py --source=checkout --mix=mix.com`), as in plan 0033. Only the members of the two sets and their impostors may change. Another model whose files change is a finding: write it in section 9 and stop. | World `main` had only plan 0022 after `e22e001`. |
| D2 | `fetch.py` builds a set with `mix world.set` (World D1). `tools/world/set.exs` goes away. | The functions that `set.exs` called are not an interface of World. The task is. |
| D3 | The photos of a set come from World as files of the set (World D3). The game keeps its names, `SET.photo.SHA.jpg` with the id of the set, and changes the URI of each GLB as it does for the pictures of the atlas. A photo with the same bytes keeps its name and its file. `set_photos()` goes away. The check of `worldfiles.py` that no GLB of a member has a photo in it stays. | World gives one file for each photo now. The game must not do it again. |
| D4 | The material `person_atlas` of the game stays as it is. | The look of the people in the game was reviewed with it (plan 0033). |
| D5 | The budgets hold: PT-73 on Low (at most 560 draw calls, at most 1 024 MB of video memory), PT-95, and R16 of plan 0031 on the web (at most 1 000 MB; the highest until now is 939 MB). The bytes of the files of the two sets, and of the pack `people` of the web, before and after, go in a table. | The new files must not make the game heavier. |
| D6 | The sheets of each changed model, before and after, are in `docs/world/new-world.md` (`tools/world/new_world.py`), with a picture of the morning exercise and of the walkers in the game, before and after, for my look. | I cannot judge a color from a number. |

## 5. Requirements

- **R1.** The lock at `82a4a77` (D1), with `fetch.py --check` green in CI. A list of the models whose files changed.
- **R2.** `fetch.py` with `mix world.set` (D2), and `tools/world/set.exs` removed. The tests of `tools/world/tests/` for the set change with it: a set with two members at `mid` and `far`, the hash, and the error of a set that World refuses.
- **R3.** The photos of D3, with a test: two members with the same photo give one file, and each GLB refers to it by the name of the game.
- **R4.** The sheets of D6:
  - PT-56 before and after for each changed model (`tools/world/new_world.py`).
  - PT-58 `morning_exercise` at 05:30: the screenshots of the group, before (`main`) and after (the branch), side by side.
  - PT-75 `showcase_people`: one screenshot of the walkers, before and after.
- **R5.** The measures of D5, in a table in `docs/world/new-world.md`, section 9.
- **R6.** AGENTS.md, section 5e: the lock, `mix world.set`, the photos of World. `docs/world/new-world.md`, section 7: each of W1 to W5, done in World `82a4a77`.

## 6. Play-test scenarios

No new scenario. These must pass on the branch, and their screenshots must look correct:

- PT-56 `world_models`, PT-57 `parked_rows`, PT-58 `morning_exercise`, PT-73 `showcase_budget`, PT-75 `showcase_people`, PT-93 `walkers_boids`, PT-95 `data_memory`, PT-96 `walk_feet`.
- PT-90 to PT-92 (the riders of the traffic).
- PT-85 on the web build of the branch (R16, and the console).

## 7. Acceptance

1. All unit tests and all play tests pass. CI is green two times on the head.
2. `fetch.py --check` is green, and the job "Models of World" is green on the head.
3. I looked at the sheets of R4 and said yes.
4. The table of R5: no budget of D5 is worse than its limit.

## 8. Steps

1. A branch from `main`. The lock and the files (D1, R1), with the new `fetch.py` (D2, D3, R2, R3).
2. The sheets (R4) and the measures (R5).
3. The documents (R6).
4. The web build of the branch (`tools/web/deploy.sh`) and PT-85.
5. Stop for my look. The merge comes after it.

## 9. Open questions

- The builder writes here each choice that the plan does not give, and each finding of D1.

The choices of the builder (2026-12-20):

- **D1: no finding.** The files of 26 models changed, and each is a member of the set `people` or `riders`: only their levels `mid` and `far`. The 37 other models, the pictures of the atlas, and the photos have the same bytes. The list and the causes (World D2 and D5) are in `docs/world/new-world.md`, section 8.
- **How the job built the files.** The first commit of the branch (`c5b4715a`) gave the lock the commit `82a4a77` and kept only the models that `tools/bikes/build.py` makes (`cub_50` and `dream_100`). Thus `fetch.py --check` failed in the job "Models of World" (run 50568058282), and the job built the 61 models of World and the two sets from the clone. It took 4 h 42 min of its limit of 300 min, and it pushed `6bade12e`. I stopped the runs of Test (50568058290) and Export (50568058289) of `c5b4715a`, because that commit had no files of World. The push of the job does not start Test.
- **The name of a photo (D3).** `fetch.py` checks that the bytes of each photo of World have the SHA-256 of its name, and gives it the name of the game with the first 12 digits of that SHA-256, as before. A photo of a type that the game does not take (only `jpg` and `png`), a GLB of a member with an image in it, and a URI that is not a file of the set are errors.
- **The impostors.** The riders have impostors. I made them again with `tools/world/impostors.py` (Blender 5.2.3 as a module of Python): 5 of the 6 pictures changed, and `impostors.py --check` is green.
- **The sheets of R4.** `tools/world/new_world.py` has a new option `--only ID...`. The sheets of the 26 changed models are in `docs/world/new-world/0035/`, and the sheets of plan 0033 stay in `docs/world/new-world/`.
- **The measures of R5.** "Before" is `main` at `cbfc1679` (World `e22e001`), and "after" is the branch, in the same workspace (llvmpipe). I did the measure of W5 on the files of the game too (`docs/world/new-world.md`, section 8).
- **The credits.** The unit test of the credits failed on the branch: `assets/CREDITS.md` and `data/credits.json` named World `e22e001`. Now they name `82a4a77` (`6089e144`).
- **PT-93 in the workspace.** Its first run on the branch failed on "no walker stands for more than 4 s: 4.6 s at most" (run 5, frames of about 0.93 s of game time). The next run passed (runs 5 and 6: 1.1 s and 1.3 s). The same check failed on `main` before the branch (Test 50567614179, part 8, run 6: 4.8 s). The branch does not change the clips or the boids of the walkers.
- **CI on the head `6089e144`.** Test 50606986332 is green two times (attempts 1 and 2), and Export 50606986340 is green. The push did not change `orders.json` or `lock.json`, so I started the job "Models of World" by hand on the branch (run 50607027586): `fetch.py --check` is green, and the job built nothing.
- **The web.** The build `6089e14407a1` is at `https://feat-0035-world-plan-0022-vung-tau.fifo.workers.dev`. PT-85 ran one time on it (`docs/web/load.md`): R16 passes (932 MB at most), and R18 fails only on the pack `models`, as before.

Report 0035, audit 1 (2026-12-20):

- **My look at R4 (acceptance 3): yes.** The merge `014939e7` of `feat/0035-world-plan-0022` into `main`. CI on it: Test 50671177664, Export 50671177679, and Models of World 50671177630 are green.
- **D-0035-01 (PT-91, a vehicle in my way).** The cause, the correction, and the tests that failed first are in plan 0032, section 9. On the first push of these corrections (`298a56b4`), CI run 50698328995 failed in part 11 (job 156441189497): PT-91 run 1, a touch of −0.57 m against the stream. The cause was in main before, and it is not a check of time. Its correction is also in plan 0032, section 9 ("Report 0035, audit 1").
- **D-0035-02, PT-80 `scooter_ride` (0 to 20 km/h in 7.50 s, CI run 50567614179, part 1).** The cause is not `Player.ride_hold`. The hold sets the stick to zero only while the speed is less than 0.05 m/s, and the measure starts at 0.5 km/h. The measure counts the physics steps, not the frames. My record of each frame with PLAYTEST_MAX_FPS=3: no hold, the speed goes up 1.3 km/h in each 16 physics steps, and 0 to 20 km/h takes 4.0 s. I did not find the cause of the 7.50 s. Thus I did not change the check. When the check fails, a new step writes the record of the start: for each frame from 0.5 km/h to 20 km/h, the physics steps, the speed, the stick, the hold, and a new hit.
- **D-0035-02, PT-93 `walkers_boids` (a stand of 4.8 s, CI run 50567614179, part 8).** The check added the game time of each frame in which a walker went less than 0.15 m/s. In run 6 a frame was 1.58 s of game time, so a stand of at most 2.5 s (`WAIT_MAX_S`) could touch three frames: 4.8 s. Now the check counts the time between the steps of each walker in the simulation (`TownSim.after_step`: each `TICK_MS`, or a step of at most 0.4 s in a long frame). The limit stays `HOLD_S` and 1 s (4 s). The longest stand in runs 1 to 6: 0.0 s to 1.2 s with PLAYTEST_MAX_FPS=3 (frames of 1.8 s of game time in runs 5 and 6), and 0.0 s to 2.4 s at the normal frame rate.
- **D-0035-02, PT-12 `fp_collision` (run 4 at 2400×1080 took more than 180 s, CI run 50568212692, part 2).** Run 4 is now the beach wall, and the new run 15 is the two palm trees. Run 15 starts on the sand with a setup step, where the walk of run 12 comes onto it (as the second half of `hem_walk`): with the walk along the hẻm, run 15 took more than 180 s with PLAYTEST_MAX_FPS=3. Run 15 is at 12:00: at dawn the exercisers stand on the sand (`Beach._build_exercisers()`), and with PLAYTEST_MAX_FPS=3 the walk to the first palm stopped at one of them, at (40.25, −0.7). Before each push the player taps the sand at the start of the push, and a new check gives 0.15 m to the side at most (`PALM_SIDE`): with PLAYTEST_MAX_FPS=3 the joystick stopped 0.69 m from the start, and the push went past the palm. The game time at 2400×1080: run 4 149.0 s with PLAYTEST_MAX_FPS=3 and 63.9 s at the normal frame rate; run 15 112.2 s and 34.2 s.

Report 0035, audit 2 (2026-12-21):

- **D-0035-03, `hem_walk` run 8 at 2400×1080: the player stops at (21.50, 0.70).** The failures: Test 50734910976 on `d96f4b56` (job 156556949205) and Test 49358342634 on `50ba0069` (job 151898233042).
  - The record. When a part of the walk stops short, the run now writes three steps: the frame rate and the point where each part of the walk ended; the contacts of the last slide of the player and the things at 3 cm or less from the capsule; and each thing at 2 m or less (a person, a cart and its seller, a stool, a stack of stools, a box of the hẻm, a wall), with its place, its size, and its range in x and z. The scan also writes the things at the two edges of the narrowest free path.
  - The thing at the edge of the free path at x 21.8 at 18:00. The free path goes from z −0.30 to z 0.70. At one side is the cart of the hủ tiếu gõ (`Cart_go`, z −1.06 to −0.31). At the other side is the plant pot in front of the gates of the opposite row: a box of 0.50 × 1.00 × 0.50 m at (22.00, 0.98), from x 21.75 to 22.25 and from z 0.73 to 1.23 (`HemSolid`, `Hem._build_ground()`). The free path is correct.
  - The frame rate of the CI part. The log has no frame rate. In run 8, the 5 frames after the setup took 1.61 s (steps 3 and 4 of its `log.json`): about 3 frames each second.
  - The stop in my workspace. With PLAYTEST_MAX_FPS=3 (8 physics steps in each frame), the part to (20.25, −0.20) ended at (20.72, −0.20), and the part to (21.00, 0.15) ended at (21.42, 0.67): 0.6 m past its point, and out of the free path. The check of a part (0.6 m) lets it pass. At 4, 5, 6, 8, and 10 frames each second, the same part ended at z 0.33 to 0.36. From (21.42, 0.67), the next part slides past the corner of the pot. When the next part starts at (21.50, 0.70) or at (21.45, 0.72), the player stops at (21.50, 0.70) or at (21.50, 0.72), 6.77 m and 6.78 m before (28.25, 0.15), as in CI. This occurred in 4 runs of 4, with the helper of the cart at x 0.7, 6.0, 20.1, and 26.8. The record: the contacts are on the corner of the pot at (21.75, 0.73), with the normal (−0.99, 0, −0.12). The walk goes almost straight into the corner, and the player does not slide.
  - The cause is the walk, not the game. At a low frame rate, the stick moves the player for 2 or 3 frames more than the time of the hold, so a part ends some steps past its point. The next part started where the player was, out of the free path.
  - The correction. Before each part, the walk checks that the capsule stays in the free path of the scan on the straight walk to the point (`_out_of_path()`). When it does not, the player steps across the hẻm onto the line of the walk with the stick, as a player does: the view does not turn. The stick is at 0.2 (0.28 m/s): at 3 frames each second, the step goes approximately 0.1 m past the line (at 0.4, it went 0.20 m past the line, near the cart). Then the walk checks again. A part that still goes out of the free path fails, with the record.
  - The test that failed first is this check at the start of each part. Run 8 with PLAYTEST_MAX_FPS=3 failed: "18:01: the part to (28.25, 0.15) starts at (21.42, 0.67), and its walk goes 0.20 m out of the free path at x 21.75 (z −0.30 to 0.70)". With the step back, it passes: "the player steps back onto the free path, from (21.42, 0.67) to (21.42, 0.07)". From the stop point of CI, (21.50, 0.70), the player steps back to (21.49, 0.03), and the run passes. My first check (0.2 m or less across the hẻm from the line of the walk) failed one part before, at (20.72, −0.20), where the free path is wide. Thus the check uses the free path of the scan.
  - My runs at 2400×1080 after the correction: run 7 and run 8, three times each. At the normal frame rate, all pass (game time: run 7 82.3 s, 80.7 s, and 80.6 s; run 8 47.1 s, 40.2 s, and 39.9 s). With PLAYTEST_MAX_FPS=3, all pass (run 7 120.2 s, three times; run 8 150.6 s, three times, each with the step back) of the limit of 180 s. Before the correction, run 8 with PLAYTEST_MAX_FPS=3 took 119.7 s. The step back takes 6.7 s; the rest is the last walk to the beach road, which needed more turns (44.3 s, before 12.4 s), because the part to (28.25, 0.15) ended at (28.89, 0.16).
  - In CI after the correction, all 10 runs of `hem_walk` at 2400×1080 pass: Test 50854942992 on `28b1f1b3` (the head of `fix/0035-report-2`), attempt 1 (part 9, job 156961320197) and attempt 2 (job 157019681856), and Test 50894211685 on the merge `7b9029df` (job 157097934620). In attempt 2, runs 6, 8, and 10 stepped back onto the free path: from (21.43, 0.64), (21.42, 0.67), and (21.42, 0.67). This is the overshoot of my workspace at 3 frames each second. The longest game time was 112.6 s (run 10). On the merge, no run stepped back. Attempt 2 replaced the artifacts of attempt 1, thus I have no record of the steps of attempt 1.
- **D-0035-04, PT-94 run 4 at its limit.** The values of CI, the cause, the change of `TrafficView`, and the measures are in plan 0032, section 9 ("Report 0035, audit 2").
