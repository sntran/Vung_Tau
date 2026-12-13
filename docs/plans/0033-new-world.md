# 0033 The game takes the new World: people who walk, and light that follows the hour

| Field | Value |
|---|---|
| Status | In progress (2026-12-13). Approved (2026-12-12). Q1: the new file of the model, and a request to World (my decision, 2026-12-12). |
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
