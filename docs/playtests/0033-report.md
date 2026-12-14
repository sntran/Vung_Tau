# Report 0033: the game takes the new World

| Field | Value |
|---|---|
| Plan | [0033](../plans/0033-new-world.md) |
| Branch | `feat/0033-new-world` at `9fdb834` |
| Audit 1 | 2026-12-14 |
| Result | The plan is built, and its numbers are good. One play test (PT-96) fails in two of my three runs, so the branch does not go into `main` yet. |

## 1. What I audited

The report of the builder, `docs/world/new-world.md` with its sheets, CI, and my own runs in my workspace: the import of the new files, the unit tests (342 pass), PT-96 `walk_feet` (three runs), and PT-97 `windows_by_hour`.

## 2. What is good

- **CI** is green two times on the head (Test 573 on `9b14070`, Test 574 on `9fdb834`, which changes only `docs/`).
- **The walk.** The feet of a walker now stay on the ground at most speeds: the most slide went from 6 cm to 30 cm to about 1 cm to 2 cm. The pictures show a real step.

![The walk before and after](0033/audit-2026-12-14/walk.jpg)

- **The people in sets.** The memory of the pictures of the people went from 79.2 MB to 13.8 MB, and the load of their scenes from 980 ms to 229 ms.
- **The atlas of World.** World gives each material of an atlas a full metal finish (request W2). The builder found it and gives these parts a material of the game (`person_atlas`), so no person shines like metal.
- **The colors of the clothes.** Before, a garment with a color in its order was white (the shoes of `rider_4`, the suits of the aerobics group). Now it has its color. The suits of `aerobics_leader` and `aerobics_5` are darker than their orders and shine a little (request W5), but they are nearer to the order than the white of before.
- **The light of the hour.** At 12:00 the panes are dark glass; at 20:00 the lit panes glow. My run of PT-97 passes.

![The windows at 12:00 and at 20:00](0033/audit-2026-12-14/windows.jpg)

- **The two corrections of CI** (a vehicle that a curb held, and the deck of the jetty in pieces of 8 m) each have a unit test that failed first.

## 3. Findings

**D-0033-01: PT-96 fails in two of my three runs (high).** The limit is 3 cm of slide in a step. In my workspace (1280 × 720, the frame rate of the workspace, no limit):

| Run | The man at 1.16 m/s | Result |
|---|---|---|
| 1 | 3.6 cm (in a turn of 13.8°) | Fail |
| 2 | 3.0 cm (over the limit by less than 1 mm) | Fail |
| 3 | 1.5 cm | Pass |

The other walkers and speeds stay at 1 cm to 2 cm. The builder saw the same: 1.6 cm to 4.7 cm at 10 frames each second, and 1.8 cm or less at the frame rate of CI. CI passed two times because its frames are slow, not because the slide is gone. A phone draws more frames than CI. The cause must be found before the merge; a larger limit is not a correction.

**D-0033-02: The speed of a walker is often far from its clip (low).** In PT-96 the child set to 1.03 m/s walked at 0.45 m/s on average, and the woman set to 1.23 m/s at 0.92 m/s. The play speed of the clip follows the boid (D2), so the feet do not slide, but a walker can move in slow motion. The band of D2 (0.6 to 1.4 of the clip) allows it. This is a note for a later look, not a defect of the plan.

**D-0033-03: The street at 20:00 is dark (low).** In the picture of 20:00, two of the four houses of the row have lit windows, and each shop front is closed and dark. In 2019, at 20:00 the shops of Quang Trung were open and lit, and most homes had a light on. This is how the models of World are made now, not a defect of this plan. It is a question for a later plan of the town at night (I answer).

**Notes.**

- R18 of plan 0031 still fails on the pack `models` (483 ms to 625 ms), as before the new World. On the pack `people` it is at its limit on Bãi Trước, in some runs over it, in the old build too.
- The lidar (D-0032-08): the builder pinned `sliderule==5.8.1`, and the service also refuses it without an account. The lidar needs an account of SlideRule, or it stays as it is: the files of the last good run are in the release (I answer).
- The five requests to World (W1 to W5) are in `docs/world/new-world.md`, section 7. I send them to World.

## 4. What comes next

1. D-0033-01, then the merge of `feat/0033-new-world` into `main`.
2. Plan 0034: the move to Godot 4.8 (draft).
3. My look at the walkers on my phone (acceptance 2).
