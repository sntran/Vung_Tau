# Report 0032: the streets are alive

| Field | Value |
|---|---|
| Plan | [0032](../plans/0032-streets-alive.md) |
| Branches | `feat/0009-lots-from-data` at `c33d69a` (part A), `feat/0032-streets-alive` at `90df49c` (part B) |
| Audit 1 | 2026-12-08 |
| Result | The traffic and the walkers are built, and they do what the plan says in my runs. The branch is not in `main`: CI is red on one check (PT-37), and two play tests of the walkers can fail with no change. The houses of the data take much memory. |

## 1. What I audited

The report of the builder, the builder notes (plan 0032, section 9; report 0009, sections 11.4 and 11.5; `docs/sim/test.md`; `docs/sim/boids-requests.md`), CI, and my own runs in my workspace: the unit tests (291 pass), PT-90, PT-91, PT-92, a scenario of my own (section 3), and a measure of the memory (section 4). My workspace cannot open the web build; the numbers of the web are those of the builder.

## 2. What is good

- **Part A.** Each of the 11 failures of CI run 510 has a cause. Three did not come from the branch: the image of CI changed its Vulkan driver (Mesa 26.2.4), and the indirect light of High became darker. The builder showed it with a run of the old head, and CI now installs the driver of before. `reply_modes` has a real cause now: the touch box of a person and its body were at the same distance on the ray of a tap, so a tap on a person could be a walk. A unit test shows it.
- **The test of D2** has each number, the program of way A, and the page of the test in the repository.
- **The port** (way B) is checked against numbers that the library makes: the largest difference of a rule is 0.00052 (the limit is 0.001).
- **The list for boids** has 18 items, each with what is missing, why a user needs it, and what the game made in its place.
- **The traffic.** In my runs the vehicles keep to the right, flow through the junction, go around me, and sound the horn. No vehicle stood.

![The traffic at 17:00](0032/audit-2026-12-08/traffic.jpg)

## 3. My runs

| Run | Result |
|---|---|
| PT-90 `traffic_flow` | The checks of the flow pass: 32 vehicles in 60 s at 29 to 42 km/h, 95 % of the positions on the right half, each vehicle with a rider. Then my workspace stopped the game: it had 5.1 GB of memory, and my workspace has 8 GB (section 4). |
| PT-91 `traffic_ride` | Pass: no bump, no touch, 7 horns in the stop. |
| PT-92 `traffic_junction` | Pass: 20 to 30 vehicles by each way, the longest stand 1.5 s. |

PT-91 rides at 25 km/h on the line of the lane. A player does other things, so I did them (a temporary scenario, real input, Ba Cu at 17:00 on Low):

| What I did | Bumps | Frames with a touch | Least gap | Horns |
|---|---|---|---|---|
| 300 m at the full speed (40 km/h) on the right lane | 0 | 0 | 0.94 m | 1 |
| 220 m at the full speed on the middle line of the road | 0 | 0 | 0.41 m | 9 |
| 250 m in a zigzag of 2.5 m to each side | 0 | 0 | 0.57 m | 12 |
| My scooter across the right lane for 30 s (40 vehicles came) | 0 | 0 | 0.14 m | 5 |
| I stand in the middle of the junction for 60 s (79 vehicles came) | 0 | 0 | 0.07 m | 66 |
| I walk 57 m in the right lane with my back to the stream, then I turn | 0 | 0 | 0.77 m | 14 |

No vehicle touched me, and no vehicle stood. I found no defect of the movement.

## 4. Findings

**D-0032-01: The branch is not in `main` (high).** CI run 536 on the head passes 17 of 18 jobs. PT-37 fails: the first frame at 31.0 s (the limit is 26.4 s). The builder found the cause: the limit is for a start with the cache of the graphics driver, and a part of CI starts with no cache; with no cache the head of plan 0031 was at 49 s too, and CI did not see it because another play test of the same world ran first in that part. The builder gives three ways (report 0009, section 11.5). The audit recommends way a, in its form that does not depend on CI: the check of the first frame is the second start of the world in its part of CI. A player with a graphics card does not compile the shaders with a processor, so a limit for that case (way c) measures CI, and way b is work of days for the same reason. (I decide.)

**D-0032-02: The houses of the data take much memory, from the first frame (high).** I measured the game at Ba Cu at 17:00 on Low in my workspace (software graphics, so the memory of the pictures is in the same number):

| Start | All memory of the game | The heap of Godot | Nodes |
|---|---|---|---|
| Ba Cu, the houses of today | 3 758 MB | 551 MB | 12 169 |
| Ba Cu with `look=data`, no traffic | 5 117 MB | 1 196 MB | 33 652 |
| Ba Cu with `look=data` and the traffic | 5 272 MB | 1 211 MB | 33 734 |

The traffic adds 15 MB of heap. The houses of the data add 645 MB of heap and 21 500 nodes, and 643 MB of them are there at the first frame (1 088 MB against 445 MB), before I see one house. This is the cause of three things: the heap of the web build at the end of the ride on Ba Cu (1 470 MB to 1 546 MB; the limit of plan 0031, R16 is 1 000 MB), a slower start with `look=data` (the first frame at 35 s to 48 s in my runs), and the stop of PT-90 in my workspace. A phone can stop a page with such a heap. The houses of the data must be made when I come near them, and what the game keeps for a far lot must be small.

**D-0032-03: Two play tests of the walkers can fail with no change (high).** The builder writes it: at the slow frames of CI, two walkers that meet at a corner do not pass in about 3 of 2 184 meetings, which is about a 27 % chance that a CI run fails; and in CI run 533 a walker came 0.48 m into my body, with no cause found. Three CI runs in a row had no such failure, but "green two times" then is luck. The rule of the play tests is that I must not find a defect that a play test can find; a play test that fails one time in four finds nothing. Before the merge: the cause of each, or a rule of the walkers that cannot make it (for example, the walker with the lower id waits and the other goes).

**D-0032-04: At the busy hour the street is thin (medium).** At 17:00 ("busy") I see 2 to 4 scooters on Ba Cu from the sidewalk (the third picture). Three causes:
- The cap of D4 (60 vehicles on Low and on the web) is my number. The demand of the hour near Ba Cu is 110.
- The vehicles are in all the circle of 180 m around me. Most of them are behind a house or behind me.
- Ba Cu is 26 m wide in the data, with 2 lanes. The width comes from a tag of OpenStreetMap (`width_source: tag`); the other streets of the old center are 8 m to 16 m. I think that 26 m is the width from house to house, not the width of the asphalt. The lots of the data stand at 14.5 m from the middle line, so they follow that number. (I answer: Q5 of the plan.)

**D-0032-05: Houses of the data stand in the road (medium).** The builder found it: 57 of the 1 440 lots go more than 0.3 m into a road, and 31 more than 1 m. In my run my scooter across the right lane of Ba Cu was in the wall of a house, and in PT-91 a house covers the right part of the lane. The traffic goes around them. This is a defect of `tools/city/lots.py` (report 0009); it must be corrected before `look=data` is the look of the old center (Q3).

![Houses of the data in the road](0032/audit-2026-12-08/houses_in_road.jpg)

**D-0032-06: The limits of the test of D2 were mine, and one was wrong (medium; my error).** Way A, the library itself, failed on two numbers, each by a small part: 7.5 to 8.0 steps of each boid each second with the processor four times slower (I asked for 10), and 8.69 MB over the network (I asked for 8 MB). But a boid of the library waits its tick of 100 ms after each step, so it makes 9.85 steps each second on a fast computer: my limit of "at least 10" was out of reach for the library at each speed. All the other numbers of way A pass: 75 MB of memory, 0.3 s to start on a computer, a snapshot in 10 ms. So the test does not say that the library cannot move the town; it says that it was near. The audit recommends that the port stays for now: it runs in each build (the apps too), it is checked against the library, and the traffic takes 6 % of a frame on the web. (I decide: Q6 of the plan.)

**D-0032-07: The horns (low).** In the middle of the junction, 66 horns sounded in 60 s: each vehicle that I am in the way of sounds its horn one time (D9). That is my rule, and it is a wall of sound. I want a relaxing game. A limit for all the traffic near me (for example at most one horn in 3 s) is more like a street. (I answer: Q7 of the plan.)

**Notes.**

- World has no cloth mask at the commit of the lock, so no rider has a mask. The lock is still `e8754d6`; World is at `e22e001`.
- PT-73 S3 has 563 draw calls with the traffic: a margin of 37, and the test asks for 40. This matters only when the traffic is at the showcase (Q3).
- In one ride of the builder a vehicle was 0.01 m in my scooter for one frame. In my six runs the least gap was 0.07 m.
- `GeoData.road_at()` misses a wide road near the edge of a chunk (the builder found it and did not correct it).
- The first frame of each of my runs with `look=data` came 35 s to 48 s after the start of the engine.

## 5. What the audit recommends next

1. My decision on PT-37 (D-0032-01), then the walkers (D-0032-03), then CI green two times and the merge into `main`. The merge does not wait for the other findings: `look=data` is a switch, and the game with no switch is as before.
2. The memory and the start of the houses of the data (D-0032-02), and the houses in the road (D-0032-05). This is work of plan 0009.
3. The street at the busy hour (D-0032-04): the vehicles where I can see them, and the width of Ba Cu.
4. My ride on my phone: https://feat-0032-streets-alive-vung-tau.fifo.workers.dev/?start=ba_cu&ride&look=data&time=17:00

### 5.1 The limits for the corrections (2026-12-10)

- **D-0032-02, the memory.** At Ba Cu at 17:00 on Low with no traffic, the game with `look=data` against the game with the houses of today: the heap of Godot at the first frame at most 100 MB more (now 643 MB more); 20 s after the ground is ready at most 250 MB more (now 645 MB more); at most 5 000 nodes more (now 21 500 more). The first frame with `look=data` comes at most 10 % later than with the houses of today. On the web, the ride on Ba Cu passes R16 of plan 0031 (1 000 MB). A play test measures the heap and the nodes.
- **D-0032-05, the houses in the road.** No lot goes more than 0.3 m into the asphalt of a road (now 57 lots). A test of `tools/city` checks it on the data.
- **D-0032-04, the busy hour.** In the view "along" of PT-90 (Ba Cu at 17:00 on Low, from the sidewalk), at least 8 vehicles are in the view on average over 60 s, with the cap of 60 as it is. No vehicle comes or goes where I can see it.
- **D-0032-07, the horns** (if I say yes to Q7): at most one horn in 3 s within 40 m of me.
- **D-0032-03, the walkers.** PT-93 passes 20 times in a row at 3 frames each second (`PLAYTEST_MAX_FPS=3`) in the workspace, each run of it, before CI counts.

## 6. What is open

- My answers: PT-37; Q1, Q3, and Q4 of the plan; the new Q5 (the width of Ba Cu), Q6 (the library or the port), and Q7 (the horns).
- D-0032-01 to D-0032-05.
- The list for boids (`docs/sim/boids-requests.md`): I send it to boids.
- The game still uses World at the commit of 2026-11: the new people, the walk clips, and the sets with one picture wait for a plan.
