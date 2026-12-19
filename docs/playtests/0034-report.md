# Report 0034: the game moves to Godot 4.8

| Field | Value |
|---|---|
| Plan | [0034](../plans/0034-godot-4-8.md) |
| Branch | `chore/0034-godot-4-8` at `f4d6dd5` |
| Audit 1 | 2026-12-18 |
| Result | The move is good. The two numbers of D2 that are worse by more than 15 % are not a change of the game. One change of the engine reaches the player (D-0034-01). After its correction, the branch can go into `main`. |

## 1. What I audited

- The report of the builder, `docs/engine/godot-4-8.md` with its pictures and its small projects, and the changes of the code, CI, and AGENTS.md.
- CI of the branch and of `main` after the merge of plan 0033.
- My own runs with Godot 4.8 in my workspace:
  - A new import and all unit tests: 346 of 346 pass. No import file changed.
  - PT-96 `walk_feet`: two runs at the frame rate of the workspace, and three runs with `PLAYTEST_MAX_FPS=10`.
  - The small project of F1 with one more step, with 4.7.2 and 4.8.
  - A play test of my own for the shortcut of full screen, with 4.7.2 and 4.8 (not in the repository).
  - A probe of a packed array in a Dictionary and an Array, with 4.7.2 and 4.8 (the corrected note of AGENTS.md).

## 2. What is good

- **CI.** The head `f4d6dd5` is green two times (Test 49482668490, attempts 1 and 2). The Export run 49482579246 on `2d82119` passes each job. `f4d6dd5` changes only one line of `docs/engine/godot-4-8.md`, so that run is valid for the head.
- **Plan 0033 is in `main`.** CI on `main` after the merge is green (Test 49469060790, Export 49469060811, Models of World 49469060896).
- **D-0033-01 is corrected.** My five runs of PT-96 with 4.8 pass. The most slide of a foot in a step:

| Run | The man (0.77, 1.16, 1.39 m/s) | The woman (0.68, 1.03, 1.23 m/s) | The child (0.65, 0.86, 1.03 m/s) |
|---|---|---|---|
| 1, workspace | 1.5, 1.1, 1.1 cm | 1.4, 1.2, 1.3 cm | 1.7, 1.5, 1.6 cm |
| 2, workspace | 1.2, 1.1, 1.2 cm | 1.5, 1.6, 1.3 cm | 1.3, 1.3, 1.4 cm |
| 3, 10 fps | 1.1, 1.4, 1.2 cm | 1.5, 1.5, 1.5 cm | 0.9, 1.7, 1.2 cm |
| 4, 10 fps | 1.2, 1.2, 1.1 cm | 1.6, 1.5, 0.5 cm | 1.6, 1.6, 1.6 cm |
| 5, 10 fps | 1.1, 1.3, 1.3 cm | 1.4, 1.6, 1.4 cm | 1.6, 1.6, 1.6 cm |

  The limit is 3 cm. The walk in the screenshots of 4.8 looks the same as with 4.7.2.

- **D2.** The table has 58 rows, with three rounds of each engine on the same day. The draw calls, the triangles, and the nodes are the same. The first frame of PT-37 is 6 % to 9 % earlier with 4.8. The heap of PT-95 is 3 % to 5 % larger.
- **The sea (D4).** I looked at the six pictures side by side. The water, the shallow water at the shore, the sky, and the light of the hour are the same. The differences at 18:00 are on the crests of the waves.
- **F1, F2, and F3.** Each has its cause, a small project that shows it, a test that failed first, and a work-around.
  - F2: the CI log of run 49454695855 has "Undefined symbols for architecture x86_64" and the functions of AccessKit, as the document says. The new job builds for a device (arm64). That is also the build that goes to a phone.
  - F1: I ran the small project with the two engines and got the same lines as the document. I added one step: in the tree, at once after `add_child()`, the hat is at y 0.000 with the two engines, and at y 1.400 after one frame. Thus the work-around changes only the measure outside the tree. In the tree the two engines are the same.
  - F1: the other code that adds the transforms of the parents of a model (`WorldRow`, `TrafficView`, `Parked`) uses `WorldModel._global_of()`, which has the correction.
  - F3: a good find. CI does not start the web build, and the builder found the error in the console of PT-85.
- **D3.** Each note has a probe with the two engines. Two notes were false also with 4.7.2 (a packed array in a container is not a copy; the sun shadow of the Compatibility renderer is not three times too bright now). My probe of the packed arrays gives the same result as the builder with the two engines: the array in the Dictionary and in the Array changes.

## 3. Findings

**D-0034-01: Alt+Enter makes the window full screen, and the next change of a setting makes it a window again (medium).** Godot 4.8 adds a shortcut of full screen (Alt+Enter), on by default. The setting "Fullscreen" of the game does not follow it. My play test, with real keys and taps:

| Step | 4.7.2 | 4.8 |
|---|---|---|
| Alt+Enter | windowed; the setting is off | full screen; the setting is off |
| The Settings app | "Fullscreen" is off | "Fullscreen" is off, and the window is full screen |
| A tap on "Invert" (any setting) | windowed | windowed: the game made the window small again |

The cause: each change of a setting calls `Main._apply_window_mode()`, which makes the window agree with the setting. With 4.7.2 a player could not get to this state. The goal of the plan is that nothing that a player sees or does gets worse.

The correction in the scope of the plan: `display/window/size/enable_toggle_fullscreen_shortcut=false` in `project.godot`. With this value (my run with an `override.cfg`), Alt+Enter keeps the window, as with 4.7.2. Add a step to PT-16 `fp_settings` that finds the defect: Alt+Enter, then the window and the setting "Fullscreen" agree, also after a change of another setting. A shortcut that works with the setting is a new feature for a later plan (section 7 of the plan).

**D-0034-02: The rule of 15 % of D2 cannot judge a small number with a large spread (low, my error).** The slide of a foot in PT-96 is about 1.3 cm. With the same engine, it changes by up to 0.5 cm between runs. A median of three rounds changes by more than 15 % with no change of the engine. The builder did the right thing: ten runs of each engine by turns show no change (−8 % at 1.16 m/s). I accept the finding of PT-96. For the next move of the engine, a number with a large spread needs ten runs by turns, or a limit in its own unit.

**D-0034-03: R16 has less margin with 4.8 (low).** R16 passes, and its limit is 1 000 MB. Two parts:

- The memory of the engine grows in steps of 20 %. With 4.8 it takes one more step on the ride on Bãi Trước (412 MB to 495 MB). On Ba Cu it is 495 MB with the two engines. Thus the most memory of the engine in the game does not change. The memory of the whole page changed by −3 % to +3 %.
- The JavaScript heap at the end of a ride was 249 MB to 440 MB with 4.8, and 251 MB to 318 MB with 4.7.2. It depends on when the garbage collector ran. With the 495 MB of the engine on Ba Cu, one run of 4.8 had 938 MB (`ba_cu_no_traffic`, run 1 on `0249d57`). After the correction of the memory of the houses of the data (report 0032, D-0032-02), the highest value with 4.7.2 in `docs/web/load.md` is 846 MB.

I accept the finding of R16 for the merge. Correct one number: section 1 of `docs/engine/godot-4-8.md` and the report of the builder say that the highest run was 935 MB. The table has 938 MB. A measure of the JavaScript heap after a garbage collection makes R16 stable. That is a question for plan 0031 (I answer).

**Notes.**

- In frames of exactly 0.4 s (2.5 frames each second), a foot can slide 6.4 cm on a way that turns (report 0033, section 9). I accept it: no play test or phone runs at that frame rate now.
- F3 passed CI because CI makes the web build but does not start it. `test_web_classes.gd` finds the 33 classes. Another error that occurs only in the web build passes CI. A step of CI that starts the web build in headless Chromium to its first frame, and fails on a script error, finds all of them. That is a question for plan 0031 (I answer).
- With 4.8, `HTTPRequest.download_file` writes the file on the web. A later plan can use it.
- The iOS Simulator build waits for new templates of Godot. CI builds for a device until then.

## 4. The merge of plan 0034 (I decide)

My recommendation: accept the two numbers of D2 (D-0034-02 and D-0034-03), correct D-0034-01, and merge `chore/0034-godot-4-8` into `main` after CI is green two times on the new head.

## 5. What comes next

1. My decision on the merge (section 4).
2. D-0034-01 and the number of D-0034-03, CI green two times, the merge, and the deploy of the web build of `main`.
3. My look at the walkers on my phone (plan 0033, acceptance 2), on the web build of 4.8.
4. My answers to the questions of plan 0031 above (the JavaScript heap of R16, and the start of the web build in CI).

## 6. Audit 2 (2026-12-19): the correction of D-0034-01, the merge, and the web build of `main`

### 6.1 What I audited

- The commits on `main` from `df8d80c` to `58be176`: the new step of PT-16, the setting in `project.godot`, the notes of AGENTS.md and `docs/engine/godot-4-8.md`, the status of the plan, and the rows of PT-85.
- Each CI run of the report of the builder.
- My own runs with Godot 4.8 on `main` (`58be176`): PT-16 `fp_settings` at 1280 × 720, and my play test of the shortcut of full screen with real keys and taps (not in the repository).
- Probes of the 3D physics with 4.7.2 and 4.8, for the miss of PT-37 (section 6.3).

### 6.2 What is good

- **D-0034-01 is corrected.** My play test on `main`, with real keys and taps:

| Step | The window | The setting "Fullscreen" |
|---|---|---|
| The start | windowed | off |
| Alt+Enter in the world | windowed | off |
| Alt+Enter in the Settings app | windowed | off |
| A tap on "Fullscreen" | full screen | on |
| Alt+Enter in full screen | full screen | on |
| A second tap on "Fullscreen" | windowed | off |

  PT-16 passes at 1280 × 720 (194 s), with the new step. The new step finds the defect: the builder ran it before the change, and it failed ("after Alt+Enter the window is full screen and the setting Fullscreen is off").
- **The merge.** The tree of the merge `82f797e6` is the tree of the head of the branch `03fc446`. Each commit has my identity and no trailer.
- **CI.** Each run of the report is as the builder says: Test 50442506488 on `03fc446` green in attempts 1 and 2; Export 50442511386 green; on `main`, Test 50463311204, Export 50463311210, and Models of World 50463522599 green on the merge; Test 50474233235 and Export 50474233164 green on `34512bd`; Test 50475347702 on `58be176` green in attempt 2 (section 6.3).
- **The web build of `main`** (`34512bd5e216`) has no script error and no engine error in the console of the three pages of PT-85. R16 passes. D11 passes.

### 6.3 Findings

**D-0034-04: in one CI run, PT-37 had one frame with no ground under the eye (low, the cause is not known).** In Test 50475347702, attempt 1, part 1, run 4 of `geo_chunks`: "1 of 432 frames miss". The commit changes only `docs/web/load.md`, and the re-run of the job passed. A frame with no floor under the player can let the player fall, so the cause must be found. What I know:

- With 4.7.2, this failure is not in the last 60 failed Test runs. With 4.8 it came one time in about ten runs of PT-37 in CI.
- The builder ran phase 4 eighteen times in the workspace, also at 3 frames each second: no miss.
- My probes give the same result with 4.7.2 and 4.8:
  - 200 000 rays down on a height map of a chunk (129 × 129 samples, a scale of 2, a flat part and slopes, also on the lines of the grid): no miss.
  - 80 000 rays within 1 mm of the shared edge of two chunks: no miss.
  - A new `StaticBody3D` is not found by a ray in the frame where it comes into the tree. It is found after the next physics step. A body that `queue_free()` removes stays until the end of its frame.
- Thus a ray can miss in the frame after `VungTau._show_fine()` changes the collision of a chunk, but only when that frame has no physics step. I did not see such a frame. That is a possible cause, not a found one.

The next CI failure must give the cause. At each miss, PT-37 must write the frame, the eye, the chunk under the eye and its detail, the frame of the last `_show_fine()` or `_show_far()` of that chunk, and the physics steps of that frame (`Engine.get_physics_frames()`). The rule stays: no miss.

**Notes.**

- **The line of the times on the build of `main`.** Its two checks fail on each page of PT-85. The game is correct: on `main` it shows the line only with `times` in the address (plan 0031, D11, `LoadTimes.shows()`). `tools/web/pt85.js` removes the query of the address that it gets (`ctx.url.replace(/[?#].*$/, '')`) and does not add `times`. That is a defect of the test tool.
- **R18** fails on the pack `models` on the three pages (606 ms to 742 ms), as in each measure of plans 0032 to 0034. It fails on the pack `people` on Bãi Trước (515 ms against 440 ms): it was also over its limit in 7 of the 8 rows of plan 0033 of 2026-12-14 and in the two runs of 4.7.2 of 2026-12-15. It is not new.
- **R16** on Bãi Trước is 932 MB, against the limit of 1 000 MB (D-0034-03). My question of plan 0031 (the JavaScript heap after a garbage collection) waits for my answer.
- **52 warnings "invalid UID … using text path instead"** on each page, for the files of the pack `people`. They were also so with 4.7.2. The files of a later pack are not in the UID cache of the start pack. The game loads them by their path, so this is not a defect that a player sees. A later step of plan 0031 can put the UIDs of each pack in its pack.

### 6.4 The status of plan 0034

Done (2026-12-19), but for D-0034-04.

### 6.5 What comes next

1. The prompt of 2026-12-19: D-0034-04 (the record at a miss of PT-37), and `times` in the addresses of `tools/web/pt85.js`, with one run of PT-85 on `main` that shows the two checks of the line of the times pass.
2. The requests W1 to W5 of `docs/world/new-world.md` go to World as its plan 0022 (Draft, 2026-12-19).
3. My look at the walkers on my phone (plan 0033, acceptance 2): https://vung-tau.fifo.workers.dev/?start=bai_truoc
4. My answers to the questions of plan 0031 (section 3) and of plan 0032 (Q1, Q3, Q4, Q5).
