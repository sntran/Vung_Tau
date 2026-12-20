# The new World in the game (plans 0033 and 0035)

This document records what changed when the game took the new World. Plan 0033 asks for it (D1, D4, and D5), and plan 0035 (World plan 0022) adds sections 8 and 9 (D6, R4, R5). I keep it with the measures and the pictures.

## 1. The lock

The lock of the game went from World `e8754d6` (2026-11) to World `e22e001` (2026-11-27), with `tools/world/fetch.py --update`. The job "Models of World" made the files of each model again from the clone of World at that commit.

## 2. The import of the new files

Two changes of the import came with the new files (R1):

- **No tangents of Godot.** A level of World with no maps has colors at its points and no UV. The import of Godot made tangents for each mesh, and it needs UVs for them: 572 errors "UVs are required to generate tangents". A mesh with a normal map has its tangents in the GLB. Thus each `.import` file of World has `meshes/ensure_tangents=false`. A test of `tools/world` checks that each mesh with a normal map has its tangents, and a unit test checks the import files.
- **The colors at the points.** In the far level of `walker_1`, the import of Godot did not set "vertex color as albedo" on the material of the sandals. That surface has colors at its points and no image map. The sandals were white in the game and in the merge of the far level. Now a material that keeps the look of the GLB shows the colors at the points of a surface that has them and has no image map.

## 3. The sheets before and after

I compared the review sheets of PT-56 (`world_models`) before and after the new lock: before, World `e8754d6` (the sheets of CI on `main`); after, World `e22e001` (CI run 49174350276, part 12, on `16654b1ca4de`). `tools/world/new_world.py` put the two sheets of each model side by side in `docs/world/new-world/ID.jpg`, for the 63 models of `data/world/orders.json`. I looked at each pair. The mean difference of the pixels of a pair is 0.0000 to 0.0098; the largest are `aerobics_leader` (0.0098), `aerobics_5` (0.0075), and `rider_5` (0.0051).

- **The same.** The houses, the hotels, the walls, the stairs, the lamps, the plants, the boats, the vehicles, and the other things look the same before and after.
- **Better.** The people show the colors of their clothes and shoes in their orders. Before, a surface with colors at its points and no image map was white (section 2). I saw this on the shoes of `rider_4`, `rider_5`, `rider_6`, and `walker_4` (white before, brown or red now), on the trousers of `sitter_3` (white before, red-brown now), and on the sport suits of `aerobics_leader` and `aerobics_5`.
- **Worse in one point.** The sport suits of `aerobics_leader` and `aerobics_5` now have colors, but not the colors of their orders: they are dark, with bright streaks, as satin or metal, and the top of `aerobics_5` is green. Before, the suits were white, which was also not the color of the order. I keep the new files (Q1) and I give the request W5 (section 7).

![The two sport suits before (left) and after (right)](new-world/aerobics_suits.jpg)

The pairs of these two models: [aerobics_leader](new-world/aerobics_leader.jpg), [aerobics_5](new-world/aerobics_5.jpg).

## 4. The walkers: the clips at the speed of the boid

Each walker of World has the clips `walk`, `stroll`, and `idle`, and the extras of each clip: its speed, its stride, its cadence, and its contacts (when each foot is on the ground). I made these changes (D2, R2):

- **The clip and its play speed.** `WalkerGait.choose()` takes the clip from the speed of the boid: `stroll` under 0.9 m/s, `walk` over it, and `idle` under the band of the clips, with a blend of 0.3 s. The play speed of the clip is the speed of the walker divided by the speed of the clip, from 0.6 to 1.4 (the band). The boid of a walker goes at most at the top of the band (`_most_speed()`).
- **The speed in each frame.** The play speed of the clip is the speed at which the walker goes on the screen in the frame. A walker is shown one tick of the simulation (0.1 s) back in time, on the line of its last steps. Before, a walker was shown between its places before and after its last step. A step of the simulation comes each tick, at the first frame after that time: in frames of 0.069 s the steps were 0.069 s and 0.138 s long, and the walker went at 0.8 to 2.2 m/s on the screen. In a frame over the band, the foot slid 4 to 6 cm. In a frame longer than a tick, the speed of the step was its length over a tick (2.5 times its speed in a frame of 0.25 s). `TownSim` now gives the time of each step (`step_dt`) in its snapshot. Two unit tests check this: the speed on the screen in each frame is in 10 % of its mean (frames of 0.069 s, 0.045 s, 0.16 s, and a mix), and the clip plays the length that the walker goes in each frame (frames of 1/30 s, 0.069 s, 0.25 s, and a mix).
- **No turn back while a walker near it goes on.** With the new places on the screen, a unit test of the meetings at the bench of the spot S2 found a walker that turned back in a meeting. The simulation did the same before, but out of a meeting: the window of the meeting moved. A walker stood 3 s behind a slower walker of its direction while a walker came, or at the bench while two walkers came through, and then turned back. Now a walker turns back after `HOLD_S` only when no walker nearer than 2 m went on in that time (`_near_mark()`). In the 32 runs of that test (1 200 s each), the walkers turned back 12 times before and 1 time now.
- **My side at a bend of a way.** PT-93 (run 5) failed one time in CI and one time in 22 runs here: a walker turned back near me at a bend of the line of the spot S5. The walker measured my place to the side of the line of its own part of the way. Near a bend that is not the line at my place: at (-54.8, -258.5) I am 0.13 m from the line of the part before the bend, and 1.0 m from the line at my place. Past the bend the walker chose the other side around me, waited behind me for a walker that came on that side, and turned back. Now my side is on the line of the way at my place (`_off_line()`). A unit test puts me at the two bends of S5: before the change, the walker changed its side around me in 6 of 12 cases; now in none, and no walker turns back.

PT-96 `walk_feet` measures the ball of each foot of three walkers of the showcase from the side, at three speeds, for 8 s at each speed (after 2 s at that speed). The ball of a foot is on the ground when it is in the contact of the clip and at most 1 cm over its lowest height in the clip. A foot of World turns round its heel at the start of the contact and round its toe tip at the end, and the ball is in the air then. At the speed of the clip, the ball moved 3.3 to 3.7 cm in all the contact and 1.3 to 1.8 cm while it was on the ground (a probe on `walker_1`, `walker_4`, and `walker_5`). The feet of World have no bone at the heel or the toe tip. The limit of PT-96 is 3 cm.

The speeds of PT-96 are 0.95 times the speed of `stroll`, the speed of `walk`, and 1.2 times the speed of `walk` of each walker. The boid goes faster than that speed (its rule `follow`), and the clip follows the boid. "Before" is the game before R2: one clip `walk` at its speed, whatever the speed of the boid. I measured it with the same PT-96 and the gait off.

| Walker | Speed of the walk | The most slide before | The most slide after |
|---|---|---|---|
| A man (`walker_1`) | 0.77 m/s | 0.197 m | 0.018 m |
| | 1.16 m/s | 0.157 m | 0.023 m |
| | 1.39 m/s | 0.298 m | 0.012 m |
| A woman of 62 (`walker_4`) | 0.68 m/s | 0.060 m | 0.016 m |
| | 1.03 m/s | 0.148 m | 0.016 m |
| | 1.23 m/s | 0.232 m | 0.014 m |
| A child of 8 (`walker_5`) | 0.65 m/s | 0.120 m | 0.021 m |
| | 0.86 m/s | 0.127 m | 0.015 m |
| | 1.03 m/s | 0.192 m | 0.015 m |

After R2 the slow speed of the woman and of the child plays `stroll`; the slow speed of the man plays `walk`, because his boid goes at 0.96 m/s.

Each walker from the side at the moment of a step, before (left) and after (right). After, the picture is at the moment when the ball of the left foot comes on the ground:

![The walkers from the side, before and after](new-world/feet.jpg)

**Report 0033, D-0033-01: the slide in a turn (2026-12-14).** PT-96 failed in 2 of your 3 runs (the man at 1.16 m/s: 3.6 cm and 3.0 cm), and I measured 1.6 cm to 4.7 cm at 10 frames each second. I found two causes, and I changed `ShowcasePeople` for each:

- **The turn round the middle of the body.** The boid of a walker goes to the side of its way (its rules), and the walker turns 9° to 14° in a step on a straight way. The walker turned round the middle of its body, and the ball of the foot on the ground went on a circle round that middle: in a step, the ball moved 1.8 cm to 2.6 cm more than the 1.3 cm of the clip. PT-96 with no renderer (about 140 frames each second) measured 3.7 cm in a step with a turn of 14.4°. Now a walker turns round the ball of the foot that is on the ground, as a person turns: its place shifts on the ground (`turn_round_feet()`). The shift is at most 0.15 m, and it goes back to the line of the steps at 1 cm/s. A turn of more than 30° in a frame (a turn back) is not round a foot. The turn comes after the clips of the frame (`_AfterClips`, `process_priority` 100). With the pose of the frame before, the turn was 13 cm from the ball at 10 frames each second, and the ball slid 5.2 cm.
- **The front at a turn back.** At the end of its way, the boid turns back in one step. But a walker is shown one tick back in time, and on the screen it goes forward for one more tick. Its front turned with the boid: the walker went forward with its front to the back, and the clip moved the foot on the ground forward too. The foot slid 10 cm to 23 cm (with no renderer: the woman at 1.23 m/s 23.1 cm, the child at 0.65 m/s 11.3 cm). PT-96 does not count a step with a turn of more than 15°, but the slide of this step came before the turn. Now the front of a walker follows its motion in its last step on the screen.

The unit tests in `tests/unit/test_showcase_people.gd` failed before the changes:

| Unit test | Before | After |
|---|---|---|
| `test_a_walker_that_turns_turns_round_the_foot_on_the_ground`: the man at 1.155 m/s on a line with a bend of 40° each 4 m, at 60, 30, and 10 frames each second | 3.6 cm, 3.3 cm, 3.4 cm | 2.2 cm, 2.2 cm, 2.3 cm |
| `test_a_walker_that_turns_back_does_not_slide_its_feet`: the woman at 1.23 m/s on ways of 10.25 m and 14.75 m, at 140, 60, 30, and 10 frames each second | 8.6 cm to 18.5 cm | 1.5 cm to 1.9 cm |

PT-96 after the changes, the most slide of the runs at each speed (the limit is 3 cm; before the changes, the man at 1.16 m/s: 1.6 cm to 4.7 cm at 10 frames each second):

| Walker | Speed of the walk | 10 runs at the frame rate of the workspace (median 8 frames each second) | 10 runs with `PLAYTEST_MAX_FPS=10` (median 8) | 10 runs with no renderer (median 145) |
|---|---|---|---|---|
| A man (`walker_1`) | 0.77 m/s | 1.1 cm to 1.4 cm | 1.1 cm to 1.6 cm | 1.5 cm to 1.6 cm |
| | 1.16 m/s | 1.1 cm to 1.5 cm | 1.2 cm to 1.6 cm | 1.4 cm to 1.6 cm |
| | 1.39 m/s | 0.9 cm to 1.4 cm | 0.9 cm to 1.4 cm | 1.3 cm |
| A woman of 62 (`walker_4`) | 0.68 m/s | 1.2 cm to 1.7 cm | 1.4 cm to 1.8 cm | 1.7 cm to 1.8 cm |
| | 1.03 m/s | 1.3 cm to 1.6 cm | 1.4 cm to 1.6 cm | 1.6 cm to 1.7 cm |
| | 1.23 m/s | 1.3 cm to 1.5 cm | 1.3 cm to 1.6 cm | 1.6 cm to 1.7 cm |
| A child of 8 (`walker_5`) | 0.65 m/s | 1.3 cm to 2.0 cm | 1.4 cm to 2.0 cm | 2.0 cm to 2.1 cm |
| | 0.86 m/s | 1.4 cm to 1.8 cm | 1.2 cm to 1.8 cm | 1.8 cm to 2.0 cm |
| | 1.03 m/s | 1.2 cm to 1.6 cm | 1.2 cm to 1.7 cm | 1.8 cm |

All the 20 runs with a renderer and the 10 runs with no renderer passed. The workspace renders at 1 to 12 frames each second (median 8), thus the limit of 10 frames each second changed little. The run with no renderer is PT-96 with no screenshot (the dummy renderer makes no screenshot), at 65 to 145 frames each second. Before the changes, PT-96 with no renderer measured 2.8 cm to 3.7 cm for the man at 1.16 m/s.

**Report 0033, D-0033-01: the slide in long frames (2026-12-15).** The first CI run of the head `ea48bb53` failed PT-96 (CI run 49410746757, part 7): the man at 1.16 m/s, 3.2 cm in a step with a turn of 13°. All the other parts passed. In CI a frame of PT-96 is 0.1 s to 0.4 s. My 30 runs did not have such frames: the workspace renders at a median of 8 frames each second, and the run with no renderer at 145.

The cause: in a frame, the clip moves the foot on the ground back along the front of the walker at the start of the frame, and then `turn_round_feet()` turns the walker round that foot to its new front. In a frame of a tick (0.1 s) or less, the walker goes on the screen along its front of the frame before: the line of its steps is one tick back in time, and its front comes from its last step. But in a longer frame, the simulation makes one step as long as the frame, and the walker goes mostly along the front of this frame. The foot then slides to the side, by the motion of the frame times the angle between the two fronts. PT-96 with no renderer at 3 frames each second (frames of 0.27 s) showed it: in one frame the man went 0.33 m and turned 6.3°, and the ball slid 2.7 cm.

The correction (`ShowcasePeople._front_step()`): in each frame of at most 0.5 s, the walker goes along its front of the frame before, as far as it goes on the screen (as the clip moves the foot), and after the clip it turns round the foot. The difference to its place on the line of its steps goes into its shift, as the turns round the foot do (at most 0.15 m, back at 1 cm/s). Two limits came from the unit tests of the meetings of PT-93. Before them, two shown walkers came 0.45 m to 0.51 m apart, nearer than their bodies (0.51 m):

- Only the direction of the motion between the front before and the front after the frame counts. A walker that goes to the side more than `FACE_TURN` from its way (it passes a walker) goes there with no shift, as before.
- Only frames of at most 0.5 s (`FRONT_STEP_MOST_S`). In a longer frame, no foot is on the ground for all of the frame: a contact of the clip walk lasts 0.48 s at 1.4 times its speed. The unit tests of the meetings have frames of 1.12 s to 2 s of game time, as PT-93 in CI.

The unit test failed before the change (the most slide of a step that counts):

| Frames of `test_a_walker_that_turns_turns_round_the_foot_on_the_ground` (the man at 1.155 m/s, a bend of 40° each 4 m) | Before | After |
|---|---|---|
| 1/60 s | 2.2 cm | 2.2 cm |
| 1/30 s | 2.2 cm | 2.2 cm |
| 0.1 s | 2.3 cm | 2.3 cm |
| 0.3 s | 3.1 cm | 2.7 cm |
| 0.1 s and 0.4 s by turns | 5.2 cm | 2.3 cm |
| 0.12 s, 0.3 s, 0.2 s, and 0.4 s by turns | 2.8 cm | 1.2 cm |

Out of reach: in frames of 0.4 s each, the walker turns 17° each second on this way, and its front of the frame before is 6° behind its motion. To keep the foot still, the walker must go more than 0.15 m from its place: the shift stayed at 0.15 m, and a ball slid 6.4 cm (6.7 cm before). That frame rate is not in the unit test.

PT-96 with no renderer and with frames as in CI: the run of PT-96 with no screenshot, with a wait of 90 ms to 390 ms at random in each frame of the measure (3 to 5 frames each second). The most slide of the runs at each speed:

| Walker | Speed of the walk | Before the change: 5 runs | After the change: 5 runs |
|---|---|---|---|
| A man (`walker_1`) | 0.77 m/s | 1.3 cm to 1.7 cm | 1.0 cm to 1.6 cm |
| | 1.16 m/s | 2.5 cm to 3.6 cm (2 runs failed) | 1.2 cm to 1.8 cm |
| | 1.39 m/s | 0.9 cm to 1.2 cm | 1.0 cm to 1.4 cm |
| A woman of 62 (`walker_4`) | 0.68 m/s | | 1.1 cm to 1.5 cm |
| | 1.03 m/s | | 1.3 cm to 1.6 cm |
| | 1.23 m/s | | 1.2 cm to 1.6 cm |
| A child of 8 (`walker_5`) | 0.65 m/s | | 1.2 cm to 1.5 cm |
| | 0.86 m/s | | 1.1 cm to 1.5 cm |
| | 1.03 m/s | | 1.2 cm to 1.7 cm |

Then PT-96 with a renderer, the most slide of the runs at each speed (the limit is 3 cm):

| Walker | Speed of the walk | 10 runs at the frame rate of the workspace (median 9 frames each second, 1 to 19) | 10 runs with `PLAYTEST_MAX_FPS=10` (median 8, 1 to 11) |
|---|---|---|---|
| A man (`walker_1`) | 0.77 m/s | 1.1 cm to 1.4 cm | 1.1 cm to 1.7 cm |
| | 1.16 m/s | 1.1 cm to 1.5 cm | 1.2 cm to 1.5 cm |
| | 1.39 m/s | 1.1 cm to 1.4 cm | 1.0 cm to 1.4 cm |
| A woman of 62 (`walker_4`) | 0.68 m/s | 1.5 cm to 1.7 cm | 1.4 cm to 1.7 cm |
| | 1.03 m/s | 1.3 cm to 1.6 cm | 1.4 cm to 1.6 cm |
| | 1.23 m/s | 1.2 cm to 1.6 cm | 1.3 cm to 1.6 cm |
| A child of 8 (`walker_5`) | 0.65 m/s | 1.5 cm to 1.9 cm | 1.3 cm to 1.8 cm |
| | 0.86 m/s | 1.5 cm to 1.8 cm | 1.4 cm to 1.8 cm |
| | 1.03 m/s | 1.4 cm to 1.8 cm | 1.4 cm to 1.7 cm |

All the 20 runs passed. A restart of the workspace stopped the eighth run at the frame rate of the workspace before its end; I did not count it, and runs 8 to 10 came after it.

## 5. The people in sets with one atlas

The people of the game are two sets of World with one atlas (D3): the set `people` (the 20 people of the showcase and of the morning exercise) and the set `riders` (the 6 riders of the traffic). Each set has one picture for each level (`people.mid.color.png`, `people.far.color.png`, and the same for `riders`), and each member refers to it.

Three changes made the sets work in the game:

- **The photos of the members.** World.Atlas puts a material that is not a bake in the GLB of each member: the skin of a person is a photo. The 52 level files of the two sets had 6 photos in them (4.9 MB). `fetch.py` wrote each photo one time, as a file of its set (`people.photo.SHA.jpg`), and the GLB referred to it (`set_photos()`). Since plan 0035, World gives each photo as a file of the set (W3), and `fetch.py` keeps the same names.
- **The form of the import.** Godot 4.7 with Basis Universal in the scene (form 2) makes a copy of each picture of a scene, also of a file of the set: each member had its own copy of the atlas, and the import had 160 errors (no mipmaps for the copy of a compressed file). A member of a set now imports with form 3: it refers to the files of the set, and these files import as Basis Universal.
- **The material of the atlas.** World.Atlas gives the materials of the atlas the roles `atlas`, `atlas_2`, and so on. The game had no material for them, and no person loaded. The game material `person_atlas` keeps the texture, the tint (the hair color), and the transparency of the GLB, with one roughness (0.9) for all the parts in the atlas. At the far level a part takes the mean of the atlas at the UVs of its points, not the mean of all the atlas.

On the web the pictures of the set `people` are in the pack `people` (plan 0031). The pictures of the set `riders` are in the main pack with the riders.

I measured the pack `people` with `tools/web/people_forms.gd` (the renderer of the web build: OpenGL compatibility, here on llvmpipe): all its scenes in one scene.

| Files | Scenes | Imported files | Memory of the textures | Load of the scenes | Static memory |
|---|---|---|---|---|---|
| World `e8754d6`, a file for each person (before) | 40 | 56.7 MB | 79.2 MB | 980 ms | 81.6 MB |
| World `e22e001`, a file for each person | 40 | 56.8 MB | 79.2 MB | 929 ms | 82.3 MB |
| World `e22e001`, the sets (after) | 40, and 8 pictures | 17.9 MB | 13.8 MB | 229 ms | 83.0 MB |

The sheet of `walker_1` at 5 m (the mid level, then the far level) of the three rows, from the left:

![walker_1 before and after the sets](new-world/people_sets.png)

## 6. The light of the hour

The lit panes of the models of World glow only when the lamps are on (D4): `WorldMaterials.set_lamps()`, with the rule of the lamps of the showcase (`DayLight.lamps_on()`). By day a lit pane shows the glass of its base color. A far level keeps its picture. No file of the lock has the attribute `_LIGHT` now: the levels with no maps of the lock have no lit pane.

PT-97 `windows_by_hour` looks at the three houses of World on Quang Trung at 12:00 and at 20:00. The glow image of these houses has lit panes and lit signs. World makes a lit pane with the color of glass in its base color, so a part of the glow with the base color of glass is a pane. A lit sign has a light base color, and PT-97 does not check it.

| Run | The panes (mean) | Their walls (mean) | Result |
|---|---|---|---|
| 12:00, the glow always on (before R4) | 0.87 to 0.92 | 0.38 to 0.72 | Fail: each of the 27 panes is brighter than its wall. |
| 12:00, the light of the hour | 0.18 to 0.22 | 0.31 to 0.70 | Pass |
| 20:00, the light of the hour | 0.92 to 0.98 | 0.09 to 0.19 | Pass |

The street of `quang_trung_4_10` at 12:00 before R4, at 12:00, and at 20:00:

![12:00 before R4](new-world/light_1200_before.jpg)

![12:00](new-world/light_1200.jpg)

![20:00](new-world/light_2000.jpg)

## 7. The requests to World

I do not change the repository of World. These are the things that World lacks, as I found them with the new files. On 2026-12-19 they went to World as its plan 0022 (`docs/plans/0022-what-a-set-needs.md` of `sntran/World`, commit `860fb81`). When World has them, a plan of this game moves the lock. I wrote each request for any user of World, not only for this game. Each request has what World does now, why that is a problem for a user, and what I ask.

World plan 0022 did the five requests, in World `82a4a77` (2026-12-19). Plan 0035 moved the lock of the game to that commit (sections 8 and 9). Each request has a line "Done" with what World did.

### W1. A task that builds the files of a set in a clone

- **Now.** A user of a clone of World (with no server) builds the files of a model with `mix world.order`. For a set (`POST /sets`) there is no task. I use a script with `mix run` (`tools/world/set.exs`) that calls `World.Orders.Set.place/2` and `World.Orders.Set.files/2`.
- **The problem.** These two functions are not an interface of World. When they change, the script stops, and a user finds out only when the job of the models fails.
- **The request.** A task `mix world.set SET.json DIR LEVEL...` that writes the files of a set (the files of each member at each level, the maps of the atlas, and the answer of `POST /sets`) and prints the hash of the set, as `mix world.order` does for a model.
- **Done** in World `82a4a77` (World plan 0022, D1): `mix world.set SET.json DIR LEVEL... [--origin URL]` writes the files of a set with the names and the bytes of the factory (`/s/`), and `DIR/HASH.json`, the answer of `POST /sets`. `fetch.py` uses it, and `tools/world/set.exs` is gone (plan 0035, D2).

### W2. The finish of the materials of an atlas

- **Now.** World.Atlas gives each material of an atlas (`atlas`, `atlas_2`, and so on) `metallicFactor` 1.0 and `roughnessFactor` 1.0. When no member of the set has a map of its finish, the material has no `metallicRoughnessTexture`. The members had `metallicFactor` 0.0 and `roughnessFactor` 0.9 before the set.
- **The problem.** In glTF, a factor with no texture is the value of the surface. Thus each part in the atlas is a full metal: a viewer of glTF shows the skin and the clothes of a person dark, with the reflection of the sky. I must give these materials a material of my own (`person_atlas`).
- **The request.** When no member has a map of its finish, give the material of the atlas the factors of its members (they are the same in one group of the atlas), or bake the finish of each member into a `metallicRoughnessTexture` of the atlas.
- **Done** in World `82a4a77` (World plan 0022, D2): a group of an atlas with no finish image has the roughness and the metalness of its members (0.75 and 0.0 for the people of the game). The game keeps its material `person_atlas` (plan 0035, D4).

### W3. One file for an image that is not in the atlas

- **Now.** World.Atlas keeps a material that is not a bake (for a person: the photo of the skin) in the GLB of each member of the set. The 52 level files of my two sets had 6 photos in them, 4.9 MB in all, and the same photo was in many files.
- **The problem.** A set is to share its pictures. A user that loads many members of a set loads the same photo again and again, and an engine that imports each GLB makes a copy of the photo for each member.
- **The request.** Give each such image one time, as a file of the set (as the maps of the atlas), and refer to it from the GLB of each member with a URI. (`tools/world/worldfiles.py`, `set_photos()`, did this for the game, after the job.)
- **Done** in World `82a4a77` (World plan 0022, D3): each image out of the atlas is one file of the set (`HASH.photo.SHA.EXT`, with the SHA-256 of its bytes), and each GLB refers to it with a URI. `fetch.py` takes these files with the names of the game (`SET.photo.SHA.jpg`), and `set_photos()` is gone (plan 0035, D3).

### W4. A level with no maps has no UVs: say so

- **Now.** A level of World with no maps has colors at its points and no UVs. This is correct.
- **The problem.** An importer that makes tangents for each mesh needs UVs. The import of Godot does this by default, and it gave 572 errors ("UVs are required to generate tangents") for the new files. A user does not know why from the documents of World.
- **The request.** Say in the documents of the levels that a level with no maps has no UVs and no tangents, and that an importer must not make tangents for it (in Godot: `meshes/ensure_tangents=false`).
- **Done** in World `82a4a77` (World plan 0022, D4): `docs/format.md` and `docs/projects.md` of World say it, for each primitive with no image. The import files of the game already have `meshes/ensure_tangents=false`.

### W5. A garment with a color has that color

- **Now.** An order of a person gives the colors of its clothes (`clothes_colors`, one color for each garment). In the level `mid` of World `e22e001`, a garment with no map has colors at its points. For `female_sportsuit01` (the sport suit, one garment for the top and the trousers) these colors are not the color of the order. I measured the colors at the points of the suit (sRGB, the median of the points of the top and of the trousers):

| Model | The color of the order | The top | The trousers | The brightest points (95 %) |
|---|---|---|---|---|
| `aerobics_leader` | `#c4362c` (196, 54, 44) | (78, 37, 44) | (88, 31, 22) | (167, 50, 49) |
| `aerobics_5` | `#f2c33c` (242, 195, 60) | (96, 135, 60) | (109, 115, 32) | (210, 184, 67) |

  The brightness of the median point is 21 % (`aerobics_leader`) and 34 % (`aerobics_5`) of the brightness of the color of the order, and the brightest point is 180 % and 160 %. For other garments the median is near the color of the order: the trousers of `aerobics_3` (`mindfront_male_trousers_1`, `#3a3f4a`) 106 %, its polo shirt (`namuhekam_male_polo_shirt`, `#e8e6e0`) 102 %, and the trousers of `aerobics_1` (`mindfront_female_trousers_1`, `#2b2d35`) 92 %.
- **The problem.** A user orders a red suit and gets a suit that is near black with red streaks, or a yellow suit with a green top. The streaks look as a shine of satin or metal, also with a rough material (the material of the suit has `metallicFactor` 0.0 and `roughnessFactor` 0.9).
- **The request.** The color of the order is the main color of the garment: the median of the colors at its points (or of its map) is near the color of the order, for each part of the garment, and the pattern of the garment changes the color only a little. A check that a user can run: for each garment with a color, the brightness of the median point is from 80 % to 125 % of the brightness of the color of the order, and the hue is the hue of the order. The orders are `aerobics_leader` and `aerobics_5` in `data/world/orders.json` of the game (a woman of 44 and of 47, `female_sportsuit01`).
- **Done** in World `82a4a77` (World plan 0022, D5): the texture of a garment of MakeHuman gives only the light, and the color of the order gives the hue. A test of `World.People` checks the limits of the request at each level. I did the measure of D5 on the files of the game (section 8): each garment with colors at its points is in the limits now, at `mid` and at `far`. The suit of `aerobics_leader` is (204, 57, 46) at `mid` (110 %), and the suit of `aerobics_5` is (252, 203, 63) (110 %).

## 8. The lock at World `82a4a77` (plan 0035)

The lock of the game went from World `e22e001` to World `82a4a77` (2026-12-19), the commit of World plan 0022 (D1). The job "Models of World" (run 50568058282) made the files of 61 models again from a clone at that commit, with `mix world.order` for each model and `mix world.set` for the two sets (D2). `fetch.py --check` is green on its commit (`6bade12e`). The hashes of the orders and of the sets did not change: `people` is `ba6059bb38612539c99e4792adf82d43`, and `riders` is `4e6c4f50e582868a0ed5c841b488f484`.

### The models whose files changed (D1, R1)

26 models have new files, and each is a member of the set `people` or of the set `riders`. No other model changed (D1 has no finding).

- `people`: `aerobics_1` to `aerobics_6`, `aerobics_leader`, `sitter_1` to `sitter_3`, `swimmer_1` to `swimmer_4`, and `walker_1` to `walker_6` (20 models).
- `riders`: `rider_1` to `rider_6` (6 models).

Only the two level files of each member changed (`ID.mid.glb` and `ID.far.glb`). The receipts, the parts, the pictures of the atlas, and the photos have the same bytes. The 37 other models have the same files. The changes in the files of the members are these:

- **The finish of the atlas (World D2).** Each material of the atlas (`atlas`, `atlas_2`, and so on) had `metallicFactor` 1.0 and `roughnessFactor` 1.0. Now it has 0.0 and 0.75. The game gives these materials its material `person_atlas` (D4), so the game does not use these factors.
- **The colors of the clothes (World D5).** A garment of MakeHuman with a color in its order has new colors at its points. I did the measure of W5 on each garment with colors at its points, at `mid` and at `far` (38 results). Before, 15 results were out of the limits of D5 of World. Now each result is in the limits: the median point has 84 % to 110 % of the brightness of the color of the order, and its hue is within 2° of the hue of the order.

| Model | Garment | The color of the order | Before (`mid`) | After (`mid`) |
|---|---|---|---|---|
| `aerobics_leader` | `female_sportsuit01` | `#c4362c` | (78, 37, 44), 21 % | (204, 57, 46), 110 % |
| `aerobics_5` | `female_sportsuit01` | `#f2c33c` | (96, 134, 60), 34 % | (252, 203, 63), 110 % |
| `aerobics_4` | `joepal_crude_t-shirt_female` | `#2f72c4` | (91, 220, 255), 365 % | (47, 114, 196), 100 % |
| `aerobics_6` | `elvs_crude_t-shirt_male` | `#2f72c4` | (70, 171, 255), 226 % | (47, 114, 196), 100 % |
| `walker_1` | `elvs_male_trouser_short_1` | `#3c4654` | (41, 48, 58), 48 % | (55, 64, 78), 84 % |
| `sitter_2` | `elvs_male_trouser_short_1` | `#c9c3b5` | (138, 134, 125), 44 % | (187, 181, 168), 85 % |
| `rider_6` | `mindfront_female_trousers_1` | `#3f3b38` | (35, 51, 90), 77 %, blue | (58, 54, 51), 84 % |

  The trousers `mindfront_female_trousers_1` (`aerobics_1`, `aerobics_2`, `walker_2`, `sitter_1`, `rider_4`, and `rider_6`) had a correct brightness and hue before, but a much higher saturation: for `walker_2` (`#2f3440`) the median point was blue, (26, 45, 103). Now it is (43, 48, 59). This change shows in PT-75.

  The garments of World (`world_t_shirt`, `world_pants`, `world_quan_dui`, `world_rain_shell`) have their color in the maps of the atlas, and the atlas did not change.
- **The impostors.** The riders have impostors (plan 0032). `tools/world/impostors.py` made them again from the new files: the pictures of `rider_1` to `rider_4` and `rider_6` changed, and `rider_5` has the same picture. `impostors.py --check` is green.

### The sheets and the pictures (D6, R4)

`tools/world/new_world.py` put the sheets of PT-56 before (`main` at `cbfc1679`, World `e22e001`) and after (the branch, World `82a4a77`) side by side for the 26 changed models: `docs/world/new-world/0035/ID.jpg`. The mean difference of the pixels of a pair is 0.0000 to 0.0041. I looked at each pair:

- **Better.** The sport suits of `aerobics_leader` and `aerobics_5` have the colors of their orders: red and yellow, with no dark streaks. The t-shirts of `aerobics_4` and `aerobics_6` are the blue of their orders (before, a bright cyan). The trousers of `rider_6` are dark brown (before, blue), and the trousers `mindfront_female_trousers_1` of the other people are dark gray (before, blue).
- **The same.** The skin, the hair, the shoes, and the garments of World (in the atlas) look the same. The other differences are the sea and the sky behind the people.

The morning exercise (PT-58, 05:30): the group, and the view in the group. Before on the left, after on the right.

![PT-58 before and after](new-world/0035_morning_exercise.jpg)

The walkers and the sitters of the showcase (PT-75, S5 at 17:00):

![PT-75 before and after](new-world/0035_showcase_people.jpg)

## 9. The budgets (plan 0035, D5 and R5)

"Before" is `main` at `cbfc1679` (World `e22e001`), and "after" is the branch (World `82a4a77`). I measured both in the same workspace (llvmpipe, 1280x720). The draw calls and the triangles of PT-73 did not change. No budget is worse than its limit.

| Measure | Limit | Before | After |
|---|---|---|---|
| PT-73 on Low, the most draw calls (S3) | 560 | 514 | 514 |
| PT-73 on Low, the draw calls of S1, S2, S4, S5 | 560 | 165, 326, 237, 411 | 165, 326, 237, 411 |
| PT-73 on Low, the most video memory (the textures) | 1 024 MB | 637 MB (456 MB) | 633 MB (456 MB) |
| PT-95, the heap at the start: look=data more than today | 100 MB | +21 MB (491 MB, 470 MB) | +19 MB (488 MB, 469 MB) |
| PT-95, the heap 20 s after the ground | 250 MB | +51 MB (627 MB, 576 MB) | +51 MB (627 MB, 576 MB) |
| PT-95, the nodes more (at the start, after 20 s) | 5 000 | +812, +2 810 | +671, +2 810 |
| PT-95, the first frame of look=data | 15 % later | −13 % (15.8 s, 18.0 s) | −4 % (16.9 s, 17.7 s) |
| R16 of plan 0031 on the web (PT-85) | 1 000 MB | 939 MB (`main` at `8b647e8c`) | 932 MB (the branch at `6089e144`; 748 MB to 932 MB on the three pages, `docs/web/load.md`) |

The bytes of the files of the two sets (the photos are the same files at the two levels):

| Files | Before | After |
|---|---|---|
| `people`: the GLBs of the 20 members (`mid` and `far`) | 11 634 540 | 11 635 064 |
| `people`: the pictures of the atlas (`mid` and `far`) | 2 873 348 | 2 873 348 |
| `people`: the photos (6) | 610 314 | 610 314 |
| `people`: all (48 files) | 15 118 202 | 15 118 726 |
| `riders`: the GLBs of the 6 members (`mid` and `far`) | 2 763 628 | 2 763 680 |
| `riders`: the pictures of the atlas (`mid` and `far`) | 2 834 449 | 2 834 449 |
| `riders`: the photos (5) | 487 619 | 487 619 |
| `riders`: all (19 files) | 6 085 696 | 6 085 748 |
| The pack `people` of the web (`tools/web/make_pack.gd`, its 48 files) | 17 953 956 | 17 948 644 |
