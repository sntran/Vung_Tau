# The test of D2: the library or a port (plan 0032, R1)

Plan 0032, D2 asks how the game uses the library boids: way A, the library itself in a second program (`town.com` of BEAM.com), or way B, a port in GDScript. I made the test of way A first. Way A passes only if each number of R1 passes. Two numbers fail, so I took way B (2026-12-07).

## 1. The scene of the test

150 vehicles on Ba Cu (1 542 m) and the 13 roads that cross it, in the two directions of each road: 31 paths from `data/geo/build/roads.json`, each direction a group. Each vehicle has the rules of D5 that a straight road needs: `follow` along its path (`ahead` 6 m), `cruise` (0.5, at 7 to 11 m/s), `separation` (1.5, radius 2 m, `oncoming` false), and `dodge` for the other groups (3.0, no brake). The perception is 12 m, `max_force` 6. At the end of its path a vehicle starts again at the start. Each boid makes a step each 100 ms (D4).

The program of way A is in `docs/sim/way_a/` (`town_scene.erl`, `town_vehicle.erl`, the paths in `town_data.erl`). The same scene for way B is `tools/boids/bench.gd` (the paths in `tools/boids/bacu_paths.json`).

## 2. Way A: the library in `town.com`

The program: an Erlang application with boids (commit `e0f78a6`) as its only dependency, a world of boids, a `gen_boid` process for each vehicle, and a small HTTP server for the game (`GET /stats`, `GET /snapshot`: 4 floats of 32 bits for each boid). `npx beam.com@0.1.0-rc.8` builds `town.com` from the Mix project. On a computer `town.com` runs as a process; on the web the page runs it in the WebAssembly runtime of BEAM.com in a Web Worker. The test page (`docs/sim/way_a/page/index.html`, `run.js`, `serve.js`) counts the steps, the time of a snapshot, the bytes over the network (gzip, as a CDN), and the heaps, in Chromium as a phone (`Emulation.setCPUThrottlingRate`, 4).

| Number of R1 | Limit | Way A | Result |
|---|---|---|---|
| The build of `town.com` | at most 3 minutes, no secret | 4.5 s in the workspace from a clean build (boids comes from GitHub with git, no secret). Not tried in CI. | pass in the workspace |
| The start of the second process on a computer | at most 2 s | 0.30 s to the first answer of `/stats` | pass |
| The stop of the process when the game ends | no process stays | With SIGTERM, no process stays (`pgrep`). Not measured: a game that stops with an error (SIGKILL of the parent). | pass for SIGTERM |
| The steps of each boid on the web, the processor 4 times slower | at least 10 each second | **7.53, 7.96, 7.99** (3 runs: 1 129 to 1 199 steps each second for the 150 boids) | **fail** |
| The time of a snapshot on the web, 4 times slower | at most 150 ms | median 9 to 10 ms, longest 58 to 87 ms | pass |
| The main thread of the game on the web | at most 2 ms of a frame | Not measured: the test page had no game. | — |
| More bytes over the network after "can move" | at most 8 MB (compressed) | **8.69 MB**: `town.com` 6.52 MB, `beam.wasm` 2.50 MB, the scripts of the runtime 0.09 MB (gzip) | **fail** |
| The growth of the heaps of the page | at most 150 MB | 75 MB (the memory of the VM 39 MB, JavaScript 36 MB) | pass |
| The simulation is ready | at most 5 s after "can move" | 0.73 to 1.11 s after the start of the VM | pass |
| The play tests in CI | they run | Not tried: two numbers failed first. | — |

Notes on the steps:

- At the full speed of the processor, the same page gave 9.85 steps of each boid each second: `gen_boid` waits its tick (100 ms) after each step, so a boid makes a little less than 10 steps each second.
- With a tick of 90 ms, a boid made 10.99 steps each second on the computer and 10.68 in the browser at full speed. I did not run the processor 4 times slower with that tick. Way A fails on the bytes over the network in each case.

## 3. Way B: the port

`scripts/boids/` has the rules of `boids_vec`, `boids_steer`, and the step of `boids_boid` in GDScript, with the names, the options, and the results of the library, for boids on the ground (two numbers). `scripts/sim/town_sim.gd` (`TownSim`, D3) has the world: the clock of each boid, the search of the neighbors, the obstacles, and the snapshot.

### 3.1 The numbers of the library (R3)

`tools/boids/numbers.sh` builds the Mix project of `tools/boids/` (boids at the commit of the port is its only dependency) with `npx beam.com`, and its program writes `tests/data/boids/numbers.json`: 30 cases of each function with random inputs (a fixed seed), and the results of the library. The unit tests `tests/unit/test_boids_vec.gd`, `test_boids_steer.gd`, and `test_boids_boid.gd` compare the port with them; a difference of more than 0.001 fails. The largest differences now:

| Part | Largest difference |
|---|---|
| Each function of `boids_vec` | less than 0.00001 |
| Each rule of `boids_steer` (18 rules) | 0.00045 (`avoid`); the others less than 0.00003 |
| `boids_boid:force/3` (the rules together) | 0.00052 |
| `boids_boid:step/4` (the position and the velocity after a step) | 0.000004 |

A `Vector2` of Godot has floats of 32 bits, and the library has floats of 64 bits. The port computes each length and each product with 64 bits from the two numbers.

### 3.2 The time of the steps (the scene of section 1)

`tools/boids/bench.gd` in the workspace (4 processors), 60 frames each second, 15 s of game time. The workspace is noisy: the same run gives up to 30 % more or less.

| Vehicles | Where the steps are | The main thread each frame: mean, p95 | Each step |
|---|---|---|---|
| 150 | the main thread | 1.43 to 1.86 ms, 1.67 to 2.51 ms | 57 to 74 µs |
| 85 (D4: Low and the web) | the main thread | 0.74 ms, 0.91 ms | 52 µs |
| 150 | the thread of the simulation | 0.68 to 0.75 ms, 1.02 to 1.20 ms | — |

Each boid makes 10.00 steps each second. With the thread, the main thread waits for the steps of the frame before (`finish()`), reads the snapshot, and starts the steps of the frame (`begin_advance()`). Most of its time is the snapshot (150 dictionaries); R7 reads a packed snapshot. Some frames of the main thread are longer (3 to 8 ms, at random frames, also on the main thread with no thread): I think they come from the noise of the workspace, and PT-94 measures the frames of the game.

The first version took about 3.2 ms of a frame for 150 boids. Three changes made it faster with the same results (the unit tests of R3 give the same differences):

- The search of the neighbors: cells of 10 m (the perception of a vehicle; with 8 m a search looked in up to 4 × 4 cells), a key of one number for a cell, one neighbor object for each boid (its view: a search sets only its offset and its distance), and the sort of the neighbors on a packed array of the distances.
- The parts of a path of `follow` are made one time for the rule, not at each step. A rule keeps the options that do not change (`separation` with bodies, `dodge`).
- `force/3` adds the forces with no list, and the choice of the neighbors of a rule is one loop.

I found a defect too: the function that gives a rule the entry of a target boid was a lambda, and it kept the simulation, so the simulation stayed after the game let it go. A unit test now checks that it goes.

D11 allows the traffic at most 2 ms of the main thread of a frame on a computer. On the main thread the steps of 150 boids are at that limit, so on a computer the steps are in the thread of the simulation (`TownSim.begin_advance()`, `finish()`, `close()`). The web build of the game has no threads: there the steps of the 85 boids of D4 are on the main thread. D11 measures the web as frames each second with and without the traffic (R10).

## 4. The choice

Way A fails on two numbers: the steps of each boid on a slow phone (7.5 to 8 against 10) and the bytes over the network (8.69 MB against 8 MB). So the game takes way B, the port.

What way B costs:

- The rules of the library and the port can go apart. `tests/data/boids/numbers.json` pins the commit of the library; after a change of the library, `tools/boids/numbers.sh` makes the numbers again, and the unit tests show each rule that changed.
- The port has only what the traffic needs (the header of `scripts/boids/boids_boid.gd`): no grids, no named fields, no sight through obstacles and bodies, no three dimensions. `TownSim` makes the parts of the world of the library that the port has no process for: the clock of each boid, the search of the neighbors, and the obstacles.

## 5. Android and iOS (Q2)

Way B is GDScript, so the steps run in the game on each platform, with no second program. Android and iOS have threads, so the steps can be in the thread of the simulation there too. I did no work and no test on Android or iOS (Q2: the apps can have no traffic for now).

With way A, a phone would need the runtime of BEAM.com in the app: on Android a second process or the WebAssembly runtime in a WebView, on iOS only the WebAssembly runtime (iOS does not let an app start a second program). I did not try either.
