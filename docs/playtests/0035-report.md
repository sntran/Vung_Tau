# Report 0035: the game takes World plan 0022

| Field | Value |
|---|---|
| Plan | [0035](../plans/0035-world-plan-0022.md) |
| Branch | `feat/0035-world-plan-0022` at `ad2eab3` |
| Audit 1 | 2026-12-20 |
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
