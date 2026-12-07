# 0032 The streets are alive: traffic and walkers with boids

| Field | Value |
|---|---|
| Status | In progress (2026-12-07), on `feat/0032-streets-alive`, made from `main` with `feat/0009-lots-from-data` merged into it (that branch waits for my decision on PT-37, report 0009, section 11.5, before it goes into `main`). Approved (2026-12-06). Q2: yes, the apps of Android and iOS can have no traffic for now (my decision, 2026-12-06). Q1, Q3, and Q4 wait for my answers; until then the numbers of Q1 have the status Check, the traffic is on the streets with `look=data`, and each rider has a helmet. R1: way B, the port (`docs/sim/test.md`). |
| Branch | `feat/0032-streets-alive`, made from `main` after `feat/0009-lots-from-data` is in `main`. |
| Depends on | 0018 (the scooter that I ride), 0009 (the houses and the streets of the old center), 0023 (the models of World), 0026 (the walkers of the showcase), 0031 (the web build and its measures). |
| Changes | 0018 (its later part "traffic" is this plan), 0026 (R10 and R11: the walkers move with boids, and the riders on fixed loops are not made), AGENTS.md section 5. |
| Uses | [boids](https://github.com/sntran/boids), my library of flocks for Erlang and Elixir, and [BEAM.com](https://www.npmjs.com/package/beam.com), which makes one file of an Erlang program for a computer and for WebAssembly. |

## 1. Goal

I ride along Ba Cu at 17:00. Scooters ride with me and against me. They keep to the right, pass the slow ones, flow through a junction, and go around me when I stop. People walk on the sidewalks. Nothing goes through a thing or a person. The town is alive, and the rules that move it are those of my library boids.

## 2. Out of scope

- Traffic lights, police, parking fees, and the rent of the scooter (the later parts of plan 0018).
- Buses, trucks, xích lô, bicycles, and two or three people on one scooter. They come when World has their models (D8).
- People who go into a shop, sit down, buy, or talk. This plan moves them; plan 0006 gives them a life.
- Boats and birds.
- A town that all players share on a server.

## 3. What is there now

- **No thing moves in a crowd.** The game has no boids logic. The walkers of the showcase (`scenes/world/showcase_people.gd`) go along fixed ways with one rule of their own: a walker stops and steps aside when I am in front of it. A walker can stand in an opening and wait for me there (plan 0031, round 4, PT-77). No vehicle moves: the riders on fixed loops of plan 0026 (R11) were not made.
- **boids** is Erlang code: each boid is a process with its own clock. Its steering rules (`boids_steer`) are functions with no state: `separation`, `alignment`, `cohesion`, `seek`, `arrive`, `follow` (a path), `cruise` (a speed), `leader`, `dodge`, `flow` (a field), `walls`, `avoid`. Its page "Two streams of boids" measures the rules that let two streams pass in a narrow way and cross in open land: `separation` with `oncoming => false`, and `dodge` to the right. A stream of scooters in Vietnam moves like that.
- **Godot does not run Erlang code.** A game of Godot cannot call the library.
- **BEAM.com** makes one file (`app.com`) of an Erlang program. That file runs on Windows, macOS, and Linux, and the npm package `beam.com` runs it in WebAssembly. The site of the examples of boids runs so; there the VM in WebAssembly has one processor and no JIT, and the site keeps to 80 boids at 10 steps each second.
- **The data.** `data/geo/build/roads.json` has 4 124 roads (692 km) with their points, width, `oneway`, `lanes`, and `hem`. The game has three two-wheelers (`scooter_tay_ga_1`, `cub_50`, `dream_100`) and six walkers. World has the blueprint `traveler` with the scene `ride`: a person on a motorbike in the pose of the vehicle, with a helmet.
- **The budget.** On Low the streets of the old center with the houses of the data are over the budget before any traffic: 698 to 801 draw calls (the limit is 600; report 0009, section 11).

## 4. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | All things that move in a crowd move by the rules of boids: the traffic and the walkers. The game has no steering rule of its own. | One model of movement, which I know and which I make better for all my games. |
| D2 | A measured test says how the game uses boids. **Way A, the library itself:** the simulation of the town is a small Erlang program in this repository (`sim/`), with boids as its only dependency. BEAM.com makes one file of it (`town.com`). On a computer the game starts it as a second process and talks with it on a local socket. On the web the page runs it in the WebAssembly runtime of `beam.com` in a Web Worker, and gives the positions to the game. **Way B, a port:** the rules of `boids_vec`, `boids_steer`, and the step of `boids_boid` in GDScript (`scripts/boids/`), with the same names, options, and results, and a check against numbers that the library makes. The builder makes the test of way A first and takes way A only if all its numbers pass (R1). If one fails, the builder takes way B and tells me the numbers. | I want to use my library. But the web build is my test place, a phone is slow, and a second program in each build is a risk. A test of some hours is cheaper than a wrong choice. Way A has one more good point on the web: the simulation is not on the main thread of the game. |
| D3 | The game talks to the simulation through one class (`TownSim`) with the words of boids: a world, boids with a group and rules, a snapshot. The class has the two backends of D2 behind it. A play test can use a third one with fixed positions. | The choice of D2 can change later with no change of the traffic. |
| D4 | The simulation is near me only. Boids are within 250 m of the player. A vehicle comes in and goes out where I cannot see it: past 120 m and behind a corner, a house, or the end of the view. At most 150 boids at one time (100 vehicles and 50 walkers on High; 60 and 25 on Low and on the web). The simulation makes 10 steps each second, and the game moves each model smoothly between two steps. | A phone cannot move a town. I see only what is near. |
| D5 | The rules of the traffic are those of a town of Vietnam in 2019 (Q1): most vehicles are scooters. They keep to the right half of a two-way road and use all the width of a one-way road. They do not ride in lanes: they fill the width, and a faster one passes a slower one on the side that is free. At a junction with no light they slow down and flow through the other stream; they do not stop and wait. A scooter that turns left goes through the stream that comes. Speeds: 25 to 40 km/h on a street, 10 to 15 km/h in a hẻm. With boids: `follow` along the right side of the road (the path of its route), `cruise`, `separation` with `oncoming => false`, `dodge` for the stream that comes (no brake on a road, with the brake at a junction), `arrive` at a stop, and `avoid` for a parked thing. | This is what I remember, and it is what the page "Two streams of boids" measures. |
| D6 | The routes come from `roads.json`: a graph of the roads. A vehicle has a route of some roads, and at a junction it goes straight on or turns, with a chance by the kind of the two roads. The first streets: the streets of the old center that have the houses of the data (Lê Lợi, Ba Cu, Lê Lai, Nguyễn Văn Trỗi, and the others of `lots.json`), and Quang Trung, Hạ Long, and Trương Công Định at Bãi Trước. | These are the streets that look like a town now. |
| D7 | How many vehicles a street has is data (`data/traffic.json`): for each kind of road and each hour of the day, the vehicles each minute, and the mix of the kinds of vehicles. The first numbers have the status Check until I confirm them (Q1). | Content is data. I know the town at each hour; the builder does not. |
| D8 | The first vehicles: the three two-wheelers of the game, each with a rider of World (the blueprint `traveler`, the scene `ride`, with a helmet; six riders: men and women of some ages, in the clothes of the town). Only the mid and the far level. The vehicles of one kind and level are one MultiMesh, as the parked rows. Where the sun makes no shadow (the web build, and past the shadow distance of a preset), each vehicle and each walker has a soft dark patch on the ground under it, so that it does not float. The riders wear what the town wore in 2019 (Q4): a half helmet in a plain color, a shirt or a thin sun jacket with long sleeves in a pale color, and some women a cloth mask; no bright color that the photos of the street do not show. A request to World for a car of 2019, and later for a passenger, a bus, and a bicycle, is a request that I send. | A scooter with no rider is a ghost. A MultiMesh keeps the draw calls low. |
| D9 | The traffic sees me. On foot or on the scooter, I am a body in the world of the simulation, and each boid goes around me. A vehicle that cannot pass slows down, stops behind me, and sounds its horn one time (the caption "[bíp bíp]"). A vehicle within 30 m has a simple solid body, so that my scooter bumps on it as on a wall (plan 0018). No vehicle hits me when I stand or ride in a straight line. | No "game over". The people of the town react to what I do. |
| D10 | The walkers of the showcase and of the sidewalks move by boids too: `follow` along their way, `separation`, `dodge`, and `avoid` for me and for the things on the sidewalk. Their own rule goes. A walker does not stand in a narrow place and wait: it goes around, or it turns back. | The walker that stood in an opening (PT-77). |
| D11 | The budgets hold with the traffic. First the streets come back in the budget of Low (the fold of `feat/0009-lots-from-data`). Then the traffic adds at most 40 draw calls and 40 000 triangles on Low, and at most 2 ms to the frame of the main thread on a computer. On the web, the line of the times of plan 0031 gives the frames each second with and without the traffic; the traffic takes at most one frame in ten. | The streets are over the budget now. A town that is alive and does not move smoothly is worse than an empty one. |
| D12 | The sounds: the engine of the four nearest vehicles (the tones of plan 0018), softer with the distance, and the horn. The captions are in `data/sounds.json`. | A street has a sound. |

## 5. Requirements

- **R1.** The test of D2, with its numbers in `docs/sim/test.md`. The scene of the test: 150 boids with the rules of D5 on Ba Cu and its junctions. Way A passes only if all these are true:
  - `town.com` builds in the workspace and in CI with no secret, and its build is a step of `tools/setup.sh` or of CI that takes at most 3 minutes.
  - On a computer, the game starts the second process in at most 2 s, and stops it when the game ends (also when the game stops with an error). No process stays (`pgrep`).
  - In Chromium as a phone (`tools/web/check.js`, the processor four times slower): each of the 150 boids makes at least 10 steps each second; the game gets each snapshot at most 150 ms after its step; the main thread of the game gives at most 2 ms of a frame to the traffic.
  - The web build gets at most 8 MB more over the network (compressed), after "can move"; the heaps of the page grow by at most 150 MB; the simulation is ready at most 5 s after "can move".
  - The play tests run with it in CI.
  The builder also writes what Android and iOS can do (Q2), with no work on them.
- **R2.** `TownSim` of D3, with unit tests on the fixed backend.
- **R3.** If way B: `scripts/boids/` with unit tests that compare each rule with numbers of the library. The numbers are a file that a tool of this repository makes with the library (`npx beam.com`), in `tests/data/boids/`. A difference of more than 0.001 fails.
- **R4.** The graph of the roads and the routes of D6 (`data/geo/build/routes.json`, made by `tools/geo/build.py`), with a unit test: each route stays on its roads, and a one-way road has one direction.
- **R5.** `data/traffic.json` of D7, checked at the start (`Content`).
- **R6.** The vehicles of D8: the orders of the riders, their place on each two-wheeler, and one MultiMesh for each kind and level. The wheels of a vehicle nearer than 15 m turn.
- **R7.** The traffic of D4, D5, and D9 on the first streets.
- **R8.** The walkers of D10.
- **R9.** The sounds of D12.
- **R10.** The budgets of D11 in PT-73, PT-79, and the new play tests, and the measure on the web in `docs/web/load.md`.
- **R11.** A switch in the Settings app of the phone, "Traffic", with three values (off, some, as the town). The web build starts on "some".
- **R12.** AGENTS.md, section 5: the simulation, its build, and its commands.

## 6. Play-test scenarios

The boids move on their own clocks, so two runs are not the same. Each check counts over a time; no check needs one boid at one place.

- **PT-90 `traffic_flow`.** I stand on the sidewalk of Ba Cu at 17:00 for 60 s. At least 20 vehicles pass. At least 90 % of the vehicle positions are on the right half of the road. No two vehicles are nearer than 0.5 m for more than 1 s. No vehicle is on a sidewalk, in a house, or in a parked row. Each vehicle has a rider. The speeds are 10 to 45 km/h. The screenshots: along the street, a junction, and a vehicle at 5 m. The same at 03:00: at most 3 vehicles.
- **PT-91 `traffic_ride`.** I ride with the joystick 300 m along Ba Cu in the stream, at 25 km/h on the right side: no bump. I stop in my lane for 20 s: the vehicles go around me, at most 5 wait behind me at the end, and I hear a horn. I cross the street on foot at a steady walk: no vehicle touches me. I ride against the stream on the wrong side for 50 m: the vehicles go around me. The frames of the ride stay in the limit of plan 0018 (R9).
- **PT-92 `traffic_junction`.** I stand at the junction of Lê Lợi and Ba Cu for 90 s. Vehicles of each of the four ways pass through. No vehicle stands for more than 10 s. No group of more than 6 vehicles stands at one time.
- **PT-93 `walkers_boids`.** The walks of PT-74 and PT-77 with the walkers there (no `clear_walkers()`): I walk through each opening of the low wall, and no walker holds me for more than 3 s. Two walkers that meet pass each other. No walker goes through a wall, a bench, a tree, or me.
- **PT-94 `traffic_budget`.** The views of PT-90 and PT-92 on Low and on High, with the traffic of 17:00: the limits of D11.
- **PT-85** (the web): the ride of 300 m with the traffic on "some". The times and the frames with and without the traffic.
- The play tests of the other plans pass. A play test that needs an empty street starts with the traffic off.

## 7. Acceptance criteria

| # | Criterion |
|---|---|
| 1 | The play tests of section 6 and all the others pass, and CI is green two times on the head. |
| 2 | I ride on my phone through the old center at 17:00, and the street is alive and moves smoothly. |
| 3 | `docs/sim/test.md` has the numbers of the test of D2 and the choice. |

## 8. Open questions

- **Q1.** The traffic of Vũng Tàu in 2019: are the rules of D5 correct, and what are the busy hours and the quiet hours of the old center and of the coast road (D7)? (I answer.) The builder starts with these numbers, with the status Check: busy from 06:30 to 07:30, from 11:00 to 11:30, and from 16:30 to 18:00; an evening ride along the coast from 19:00 to 21:00; almost empty from 23:00 to 04:30.
- **Q2.** With way A, the apps of Android and iOS cannot start a second program in the same way. May they have no traffic until a later plan? (I answer. The audit recommends yes: my test place is the web build.)
- **Q3.** Are the houses of the data (`look=data`) the houses of the old center from now on, in place of the boxes of the town? (I answer.) The traffic of this plan is on those streets.
- **Q4.** Did almost each rider wear a helmet in Vũng Tàu in 2019, and the children too? (I answer.)

## 9. Notes of the build

- **R1 to R6.** See `docs/sim/test.md` (the test of D2: way B, the port), `scripts/sim/` (`TownSim`, `TrafficRoutes`, `TrafficTable`), `data/geo/build/routes.json`, `data/traffic.json` (the numbers have the status Check, Q1), and `scenes/world/traffic_view.gd` (the riders of World, one MultiMesh for each kind and level).
- **R7: how the traffic moves.** `Traffic` (`scenes/world/traffic.gd`) keeps the vehicles of the hour (`data/traffic.json`) within 250 m of the eye, at most `Traffic.MOST` of the preset (D4), on the lanes of `data/geo/build/routes.json` (`TrafficRoutes`). Each vehicle has a line in its lane, at a random distance from the middle of the lane, to the right or to the left: at most 0.6 of the half width of the lane (`Traffic.SPREAD`), and these rules of boids: `follow` (its line, joined with the line of its next lane near the end of its lane), `cruise`, `separation` with `oncoming => false`, and `dodge` with a radius of 0.3 m and a horizon of 1.5 s. Before a turn of more than 30° it slows to 4.5 m/s. The things that the rules of boids do not give, I made in `scripts/sim/` and in `Traffic` (the list for boids: `docs/sim/boids-requests.md`):
  - The curb. After each step a vehicle that is out of the band of its lane comes back to the nearest point of the band, and the part of its velocity that goes out stops (`TrafficRoutes.road_point()`).
  - The houses of the data that go into a road (report 0009: 57 of the 1 440 lots go more than 0.3 m into a road, and 31 more than 1 m; on Thống Nhất, a road of two carriageways of one way, `lots.py` used one line, so the lots of one side stand on the other carriageway, up to 5.5 m in). A vehicle in the outline of a lot comes out of it (`DataLots.outside_point()`), and a new vehicle does not come in a lot.
  - The corner. Where a lane goes into its next lane with a turn, the two lines meet at the point where they cross (`TrafficRoutes.join()`), so that a vehicle does not cut the corner over the sidewalk.
  - D9, the stop and the horn. A vehicle near me looks 20 m ahead along its lane for me and for the vehicles that wait. With no room to pass at the side in its half of the road (the width of a vehicle and 0.3 m), it brakes at 4 m/s² and stops 0.8 m behind the body; the gap is between the bodies along the line (the box of a vehicle is 1.9 m long, and my scooter too), not between the circles of the boids. It sounds its horn one time when I am in its way for 0.6 s within 12 m ahead: in its line, or in its lane while I go slower than 2 m/s along it (I stand, walk, ride slowly, or ride against it). The first rule (only in its line) gave a horn in 5 of 16 vehicles that went around me on a street as wide as Ba Cu, and in PT-91 no horn in a stop of 20 s; with the second rule each vehicle of my lane that goes around me sounds its horn (the unit test), as the riders of the town do.
- **R7, D11: the time of the main thread.** The first measure of PT-94 on Low was 5.2 ms in a frame (the limit is 2 ms). In the workspace a frame is about 200 ms (the processor draws the pictures), so each vehicle makes about two steps in a frame, and the work of each step was on the main thread. I made these changes, each with its unit test or with the check of PT-94 that failed first:
  - The part of a step that is not in the rules of boids (the curb, the houses, the place along the lane, the turn, the brake) runs after the step of the boid in the thread of the simulation (`TownSim.after_step`), and the thread makes the packed snapshot after its steps. On the web it runs in `begin_advance()`, as the steps.
  - A vehicle finds its place along its lane near its last place (`TrafficRoutes.along_near()`), and looks for the road only when it is out of the band of its lane. `DataLots.lot_at()` tests the box of a lot before its outline.
  - A vehicle farther than 30 m (the solid bodies) and more than 5 m behind the eye is not in the view: I cannot see it, nor its shadow. Its place stays (the play tests and the sounds use it).
  - A new vehicle shows from the frame after it comes (no second snapshot); it comes where I cannot see it.
  The steps of PT-94 give the time of each part of `Traffic.update()` (`Traffic.cost_usec`).
- **R7: the measures (workspace, `look=data`, 17:00).**
  - PT-90: 31 vehicles passed me in 60 s at 28 to 43 km/h; 96.9 % of the positions on the right half of the road (13 894 of 14 339); no pair nearer than 0.5 m; no vehicle off the road, in a lot, or in a parked row; each vehicle in the view has its rider (0 of 240 samples with no rider). At 03:00: 2 vehicles, 1 passed me.
  - PT-91: the ride of 300 m at 25 km/h, no bump, the least gap between my scooter and a vehicle 0.63 m, no touch; the stop of 20 s: 5 vehicles went around me, none waits at the end, 5 horns with the caption; against the stream: 1 vehicle went around me, the least gap 3.12 m; the crossing on foot (28 m in 21.3 s): 7 vehicles came within 8 m, the least gap 0.64 m, no touch. The frames of the ride (plan 0018, R9): 214 frames, median 221 ms, the longest 295 ms, no frame longer than three times the median. Plan 0018 did not set the limit of R9 (it says "I set the limit after the first measure"); in CI PT-80 gave the longest frame of 1 903 to 2 744 ms and 7 frames longer than three times the median.
  - PT-92: in 90 s, 14, 14, 17, and 13 vehicles came in by each of the four ways and went through; no vehicle stood.
  - PT-94 (D11):

    | View | Preset | Draw calls with / with no traffic (added) | Triangles with / with no traffic (added) | Main thread, mean (the median frame) |
    |---|---|---|---|---|
    | Along Ba Cu | Low | 402 / 379 (+23) | 228 674 / 203 263 (+25 411) | 1.20 ms (191 ms) |
    | The junction | Low | 271 / 248 (+23) | 152 180 / 120 355 (+31 825) | 1.25 ms (166 ms) |
    | Along Ba Cu | High | 670 / 635 (+35) | 972 938 / 893 791 (+79 147) | 1.57 ms (279 ms) |
    | The junction | High | 388 / 345 (+43) | 603 706 / 497 470 (+106 236) | 1.86 ms (284 ms) |

    The parts on High at the junction: the snapshot 0.10 ms, the reactions near me 0.29 ms, the new vehicles 0.30 ms, the view 1.13 ms. The limits of 40 draw calls and 40 000 triangles are for Low.
- **R7 and R10: the traffic on the web** (`docs/web/load.md`, PT-85 on Ba Cu at 17:00 with `look=data`, a ride of 300 m). With the traffic: 3.9 frames each second, and the traffic takes 5.6 % of the time of the frames (60 vehicles at most). Without it: 4.3 frames each second. The first measure gave 15.7 %: the rule `follow` looked at all of the lane of a vehicle and all of its next lane at each step. Now it looks at the next 50 m (`Traffic.FOLLOW_M`). The heaps at the end of the ride are more than the limit of plan 0031 (R16: 1 000 MB): 1 376 MB with the traffic and 1 546 MB without it. The traffic is not the cause; I did not find the cause (the houses of the data come in on this ride).
- **R8: the walkers (D10, PT-93).** The walkers of the showcase (`scenes/world/showcase_people.gd`) are boids in a `TownSim` of their own, with these rules: `follow` along their way (at a side of the way, the lane of the walker), `cruise`, `separation`, `dodge`, and `avoid` for me and for the things on the sidewalk (the plants of the park and the lamps, `add_keep_out()`). I am a boid with a blocked body in that simulation (`Main` gives my place and my radius, on foot or on the scooter). The old rule of the walkers (stop, then step aside) goes. A walker turns back at the end of its way, and when it does not go on for 3 s (`HOLD_S`). A walker that is less than 3 m in front of me goes to the side of its way that is away from me (`YIELD_M`). After each step, the walker stays in the band of its way.
  - PT-93 found a defect of the port: far from the origin of the world (about 180 m), the point of a contact came back into the circle, because a `Vector2` has numbers of 32 bits. Two walkers in contact then stood for more than 100 s. Now the point of a contact is at least 4 steps of such a number out of the circle (`BoidsBody.out_gap()`, with its unit test). The list for boids has it (item 13).
  - PT-93 (workspace, 17:00, Low): runs 1 to 4 are the openings of PT-77 with the walkers there; runs 5 and 6 are the two parts of the walk of PT-74 (160 m each). The longest hold of me is 0.0 to 0.3 s (the limit is 3 s; a hold counts only while I push the joystick). The first measure of run 5 was 3.9 s: a walker in front of me went to the same side as me. All the meetings of two walkers passed (80, 79, 75, 20, 121, and 111). A walker stood for 1.5 s at most. No walker was in a wall, a bench, or a tree (a query of the shapes of physics at each frame), or in my body. The nearest walker was 0.57 m from me, from center to center (the two bodies touch at 0.53 m). In run 4 no walker came near me (35 m at the nearest).
- **Defects that I found and did not correct here.**
  - `GeoData.road_at()` looks only at the parts of the roads in the chunk of the point. Near the edge of a chunk it misses a wide road whose middle line is in the next chunk. The trees, the names of the roads, and the ride use it; PT-90 looks in the chunks around the point.
  - The lots of the data that go into a road (above). At the stop of PT-91 on Ba Cu, the wall of a house covers the right part of the road. The houses of the data are report 0009; the correction of `lots.py` is for that work.
  - The demand of 17:00 near Ba Cu is 110 vehicles within 250 m; Low and the web keep 60 (D4). The numbers of `data/traffic.json` have the status Check (Q1).
