# The load of the web build (plan 0031)

Each step of plan 0031 is measured before and after (D2), with `tools/web/check.js --measure` (R1, D3): Chromium of the workspace as a phone (a touch screen, a mobile user agent, the processor four times slower, the screen 720 × 1280 and 2400 × 1080), with a limit on the network of 25 Mbit/s and of 100 Mbit/s (a latency of 40 ms), first with an empty cache and then again with the cache (a profile on the disk).

```sh
node tools/web/check.js "https://BRANCH-vung-tau.fifo.workers.dev/?start=bai_truoc&ride" OUT --measure --md=docs/web/load.md --step="NAME"
node tools/web/check.js "https://BRANCH-vung-tau.fifo.workers.dev/" OUT --pt85     # PT-85, after each deploy
```

The columns:

- **Over the network before the first frame**: the bytes of all the files of the page (compressed as they come) until the first frame of the world.
- **First frame**: from the start of the navigation to the first frame of the world (`window.vungTau.firstFrameMs`).
- **Can move**: until the player can move: the clock runs (the ground of the start is ready) and the scooter does not wait for the showcase (`window.vungTau.canMoveMs`, report 0018, D-0018-03).
- **Heap of the engine**: the memory of WebAssembly of Godot at the first frame. An iPhone gives a page about 300 MB to 500 MB only (plan 0031, D10).
- **JavaScript heap**: the heap of the page at the first frame (the files of the loader are there).
- **Page (renderer + GPU)**: the resident memory of the processes of Chromium for the page at the first frame (the renderer and the GPU process).

The targets of D10 (at 25 Mbit/s): at most 40 MB over the network before the first frame; the first frame at most 20 s after the page opens; the player can move at most 40 s after it (with the cache at most 15 s); the page at most 700 MB at the first frame.

The workspace draws WebGL 2 with SwiftShader (on the processor), and the throttle of the processor slows only the page, not SwiftShader: a phone with a graphics chip draws faster, and its processor can be slower than four times the workspace. The numbers are for the comparison of the steps; my look on the phone gives the real times.

## The test of D5: a second pack that the game downloads while it runs (2026-11-26)

`node tools/web/check.js URL OUT --packtest` opens the page with `?packtest`: after the first frame, the game downloads `packtest.pck` of its build (1.6 MB, made by `tools/web/make_pack.gd`), puts it in `user://`, loads it with `ProjectSettings.load_resource_pack()`, and makes the near level of the building `nha_mai_ngoi_cam` from it. The main pack of step 1 does not have that file (`scripts/web/pack_test.gd`).

| Build | Server | The way | Bytes that HTTPRequest counts | The file in `user://` | `load_resource_pack()` | The scene from the pack |
|---|---|---|---|---|---|---|
| Step 1 (`32feaeec2693`) | the Worker (Brotli) | HTTPRequest writes the file (`download_file`) | — (not given by that test) | 0 bytes | false | no |
| Step 1 (`32feaeec2693`) | a local server (no compression) | HTTPRequest writes the file (`download_file`) | — | 0 bytes | false | no |
| Step 2 code (local export) | a local server (no compression) | HTTPRequest writes the file (`download_file`) | 1 592 168 | 0 bytes | false | no |
| Step 2 code (local export) | a local server (no compression) | the body in memory, then FileAccess writes the file | 1 592 168 | 1 592 168 bytes | true (63 ms with the load of the scene) | yes, 1 mesh |
| Step 2 (`e2430eaea126`) | the Worker (Brotli) | HTTPRequest writes the file (`download_file`) | 1 592 168 | 0 bytes | false | no |
| Step 2 (`e2430eaea126`) | the Worker (Brotli) | the body in memory, then FileAccess writes the file | 1 592 168 | 1 592 168 bytes | true (66 ms with the load of the scene) | yes, 1 mesh |

The result: **it works in Chromium** (HeadlessChrome 157 of the workspace), with the body in memory and FileAccess. On the web, `HTTPRequest.download_file` of Godot 4.7.2 writes a file of 0 bytes, although the request counts all the bytes; the compression is not the cause (the same with a local server and no compression). `scripts/web/web_packs.gd` uses the way that works. The workspace has no Firefox and no Safari (a download of Firefox was not permitted in the workspace): the test in those browsers is not done. Chrome on a Pixel 10 is the reference (Q3).

## What the game does when a pack comes late or does not come (report 0035, D-0035-06; 2026-12-22)

I read this in the code (`scripts/web/web_packs.gd`, `tools/web/page.js`, `scenes/world/showcase.gd`, `scenes/world/morning_exercise.gd`, and `scripts/world/world_model.gd`). I did not change the game.

**How the game asks for a pack.**
- One time each second, the game looks at the packs of `data/web/packs.json`, in their order. It asks the page for the first pack that is not there and whose area (with `near_m` around it) has the player. `models` has no area, thus the game asks for it at once. `people` has the area of the showcase of Bãi Trước and 300 m around it: a player who does not come there never gets it, and that is correct.
- The game asks for one pack at a time. While `models` downloads (about 112 MB over the network), the game does not ask for `people`.
- The page gets the parts of the pack one after another, from the Cache Storage of the browser or from the network. When all the parts are there, the page writes the pack in the file system of the engine. The game looks at the state each 0.25 s, and then it loads the pack.

**Until the pack is there.** The game does not stop, and no box and no loading screen shows.
- `models`: each model of World that is in the pack shows its far level from 0 m. When the pack comes, the models and the rows get their better levels, the nearest first, with 8 ms of work in each frame. The vehicles and the riders of the traffic are not in a pack: they are in the start pack.
- `people`: the people of the showcase and the groups of the morning exercise are not there. When the pack comes, they come, also in front of the player.

**When the pack does not come.**
| Case | What the game does |
|---|---|
| The page gets an error (HTTP 404 or 503, or the network breaks the download) | The game writes a warning in the console, waits 5 s, and asks again. It does this with no limit of tries. A part that came before the error stays in the cache of the browser; the part that broke starts again from 0. |
| The pack is there, but the engine cannot load it | The game writes a warning, waits 5 s, and asks again. The page then says at once that the pack is there, thus the game tries the same file again and again. |
| The network gives no byte and no error | The game waits with no end: there is no limit of time. It also asks for no other pack: with `models` in this state, `people` never comes. |
| The player goes away while the pack downloads | The download goes on, and the game loads the pack. |

In the three first cases the game goes on with the far levels and without the people. The player gets no message. `window.vungTau.waiting` gives the number of the packs that the game waits for, and PT-85 now writes the state of each pack.

**What I propose for later** (not done): a limit of time for a part with no new byte (for example 30 s, then the page asks again), and the next pack while one pack waits.

**PT-85.** Each page writes the state of each pack at the first frame, when the player can move, at the end of the ride, and at the end: `not asked for`, `asked for` (no byte is there), `in download`, `loaded`, or `failed`, with the times in seconds from the start of the page (`packStates` in `pt85.json`, and one line for each step). At the end of a page, PT-85 waits 120 s at most for the packs that this page must get: `models` on each page, and `people` when the player came within its area. A page that does not get them, or that has no measured frame of them, is a failure.

## Base line: the build of part A, with the measures of R1 (98ff3d71277c) (2026-11-26)

`https://d7325705-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) |
|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **331 MB** | **192 s** | **326 s** | 344 MB | 636 MB | **1923 MB** |
| 720 × 1280 | 25 Mbit/s | with the cache | 321.4 MB | **182 s** | **313 s** | 344 MB | 634 MB | **1913 MB** |
| 720 × 1280 | 100 Mbit/s | empty | 331 MB | 108 s | 239 s | 344 MB | 636 MB | **1926 MB** |
| 720 × 1280 | 100 Mbit/s | with the cache | 321.4 MB | 103 s | 231 s | 344 MB | 635 MB | **1913 MB** |

## Base line at 2400 × 1080 (98ff3d71277c) (2026-11-26)

`https://d7325705-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) |
|---|---|---|---|---|---|---|---|---|
| 2400 × 1080 | 25 Mbit/s | empty | **331 MB** | **197 s** | **537 s** | 344 MB | 637 MB | **2012 MB** |
| 2400 × 1080 | 25 Mbit/s | with the cache | 321.4 MB | **193 s** | **513 s** | 344 MB | 634 MB | **1998 MB** |
| 2400 × 1080 | 100 Mbit/s | empty | 331 MB | 110 s | 432 s | 344 MB | 636 MB | **2011 MB** |
| 2400 × 1080 | 100 Mbit/s | with the cache | 321.4 MB | 108 s | 433 s | 344 MB | 634 MB | **2002 MB** |

## Step 1: the cuts and the compression (32feaeec2693) (2026-11-26)

`https://8d365a1b-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) |
|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **199.5 MB** | **144 s** | **271 s** | 344 MB | 434 MB | **1711 MB** |
| 720 × 1280 | 25 Mbit/s | with the cache | 191.5 MB | **135 s** | **256 s** | 344 MB | 432 MB | **1715 MB** |
| 720 × 1280 | 100 Mbit/s | empty | 199.5 MB | 89 s | 210 s | 344 MB | 434 MB | **1712 MB** |
| 720 × 1280 | 100 Mbit/s | with the cache | 191.5 MB | 82 s | 208 s | 344 MB | 432 MB | **1698 MB** |
| 2400 × 1080 | 25 Mbit/s | empty | **199.5 MB** | **151 s** | **476 s** | 344 MB | 434 MB | **1800 MB** |
| 2400 × 1080 | 25 Mbit/s | with the cache | 191.5 MB | **146 s** | **477 s** | 344 MB | 432 MB | **1786 MB** |
| 2400 × 1080 | 100 Mbit/s | empty | 199.5 MB | 97 s | 446 s | 344 MB | 434 MB | **1797 MB** |
| 2400 × 1080 | 100 Mbit/s | with the cache | 191.5 MB | 103 s | 455 s | 344 MB | 432 MB | **1787 MB** |

## Step 2: the start pack and the pack of the people (e2430eaea126) (2026-11-26)

`https://f69165a5-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) |
|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **122.4 MB** | **115 s** | **255 s** | 344 MB | 255 MB | **1407 MB** |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **63 s** | **195 s** | 344 MB | 254 MB | **1395 MB** |
| 720 × 1280 | 100 Mbit/s | empty | 122.4 MB | 80 s | 218 s | 344 MB | 255 MB | **1407 MB** |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 62 s | 203 s | 344 MB | 254 MB | **1399 MB** |
| 2400 × 1080 | 25 Mbit/s | empty | **122.4 MB** | **126 s** | **478 s** | 344 MB | 255 MB | **1498 MB** |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **73 s** | **398 s** | 344 MB | 254 MB | **1485 MB** |
| 2400 × 1080 | 100 Mbit/s | empty | 122.4 MB | 87 s | 439 s | 344 MB | 255 MB | **1498 MB** |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 74 s | 431 s | 344 MB | 254 MB | **1488 MB** |

## PT-85 after each deploy (2026-11-26)

`node tools/web/check.js URL OUT --pt85`: Chromium as a computer (1280 × 720), 50 Mbit/s, an empty cache. SwiftShader of the workspace draws 0.4 to 0.6 frames a second here, so the ride of 300 m does not end in the time of the test.

| Build | Start | First frame | Can move | First move | Ride | The pack people | Errors |
|---|---|---|---|---|---|---|---|
| Step 1 (`32feaeec2693`) | `bai_truoc&ride` | 59 s | 179 s | 1.26 m | 85 m in 600 s | — | none |
| Step 1 (`32feaeec2693`) | `hem` | 61 s | 125 s | 1.16 m | — | — | none |
| Step 2 (`f416161ee448`) | `bai_truoc&ride` | 44 s | 171 s | 1.26 m | 258 m in 1500 s | there at the end (`waiting` 0) | none |
| Step 2 (`f416161ee448`) | `hem` | 44 s | 109 s | 1.16 m | — | — | none |

## Item 1 (D11): the line of the times and the parts of the start (e1e8ded33e6e). No old Godot process (2026-11-26)

`https://9809ba89-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move |
|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **122.4 MB** | **102 s** | **196 s** | 344 MB | 255 MB | **1409 MB** | 47.3 / 5.4 / 5.1 / 46.5 / 95.3 s |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **59 s** | **155 s** | 344 MB | 254 MB | **1395 MB** | 4.6 / 2.7 / 5.2 / 45.7 / 97.2 s |
| 720 × 1280 | 100 Mbit/s | empty | 122.4 MB | 73 s | 169 s | 344 MB | 255 MB | **1411 MB** | 18.9 / 1.9 / 5.4 / 45.9 / 97.5 s |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 61 s | 169 s | 344 MB | 254 MB | **1397 MB** | 4.7 / 1.9 / 5.4 / 47.6 / 109.5 s |
| 2400 × 1080 | 25 Mbit/s | empty | **122.4 MB** | **115 s** | **358 s** | 344 MB | 255 MB | **1495 MB** | 49.3 / 5.5 / 5.8 / 51.3 / 246.4 s |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **72 s** | **314 s** | 344 MB | 254 MB | **1484 MB** | 8.5 / 2.4 / 6 / 50.2 / 245.1 s |
| 2400 × 1080 | 100 Mbit/s | empty | 122.4 MB | 80 s | 317 s | 344 MB | 255 MB | **1497 MB** | 19 / 1.7 / 5.1 / 48 / 236.1 s |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 71 s | 311 s | 344 MB | 254 MB | **1487 MB** | 8.2 / 1.2 / 5.5 / 48.9 / 243 s |

## The measure of D13: the pictures of the people (2026-11-26)

`tools/web/people_forms.gd` (the renderer of the web build, Compatibility, in the workspace) with the 40 scenes of the pack `people` (the mid and far levels of 20 people), for each form of `gltf/embedded_image_handling`. The pack is made with `tools/web/make_pack.gd` and compressed with `tools/web/compress.js`.

| Form | The pack | The pack with Brotli | The imported scenes | The load of the 40 scenes | The memory of their textures |
|---|---|---|---|---|---|
| Now: no compression (3) | 93.4 MB | 81.3 MB | 93.3 MB | 0.7 s | 262.8 MB |
| Basis Universal (2) | 56.8 MB | **16.7 MB** | 56.7 MB | 1.2 s | **79.2 MB** |
| Small lossy pictures (1: the pictures out of the scenes, WebP, quality 0.7, with mipmaps) | 17.1 MB | 9.3 MB | 9.7 MB (and 100 picture files) | 1.1 s | 256.2 MB |

walker_1 at 5 m, in the light of noon (the mid level, then the far level), in each form: I see no loss in Basis Universal or in the lossy form.

![walker_1 at 5 m in each form](d13_walker_1_5m.png)

**My choice: Basis Universal**, on the web and on a computer (one import for all platforms; the look at 5 m is the same). The lossy form is 7.4 MB smaller over the network (about 2.4 s at 25 Mbit/s), but the engine keeps its pictures with no compression in the memory of the graphics (256 MB against 79 MB): the memory is the target of D16. It also puts 100 picture files of Godot in `assets/world/` (plan 0023 keeps only the files of World there). `tools/world/fetch.py` writes the import of a person with Basis Universal (`import_params()`); the other models keep their import.

## Item 1 again, with the people (before item 2; e1e8ded33e6e). No old Godot process (2026-11-26)

`https://9809ba89-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **122.4 MB** | **105 s** | **206 s** | 344 MB | 255 MB | **1412 MB** | 46.9 / 5.3 / 5.4 / 49.7 / 101 s | 316 s, 2288 MB, 713 MB |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **59 s** | **160 s** | 344 MB | 254 MB | **1394 MB** | 5.1 / 2.2 / 4.9 / 45.5 / 100.9 s | 392 s, 2302 MB, 713 MB |

## Item 2 (D13): the pictures of the people with Basis Universal (d548ae950ce8). No old Godot process (2026-11-26)

`https://51a0d3af-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **122.4 MB** | **114 s** | **211 s** | 344 MB | 255 MB | **1409 MB** | 52.7 / 5.8 / 6.7 / 50.9 / 97.8 s | 230 s, 2013 MB, 594 MB |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **53 s** | **145 s** | 344 MB | 253 MB | **1400 MB** | 4.6 / 1.4 / 3.2 / 42.3 / 91.6 s | 169 s, 2004 MB, 495 MB |
| 720 × 1280 | 100 Mbit/s | empty | 122.4 MB | 78 s | 170 s | 344 MB | 255 MB | **1412 MB** | 19.2 / 1.7 / 5.6 / 49.6 / 92.7 s | 186 s, 2010 MB, 594 MB |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 53 s | 143 s | 344 MB | 251 MB | **1412 MB** | 4.1 / 1.9 / 3 / 43 / 90.1 s | 158 s, 1990 MB, 495 MB |
| 2400 × 1080 | 25 Mbit/s | empty | **122.4 MB** | **107 s** | **347 s** | 344 MB | 255 MB | **1501 MB** | 47.4 / 5.2 / 5.4 / 46.8 / 238.4 s | 404 s, 2100 MB, 594 MB |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **66 s** | **317 s** | 344 MB | 253 MB | **1493 MB** | 8 / 2.2 / 3.7 / 46 / 247.5 s | 349 s, 2067 MB, 495 MB |
| 2400 × 1080 | 100 Mbit/s | empty | 122.4 MB | 81 s | 330 s | 344 MB | 255 MB | **1502 MB** | 18.8 / 1.7 / 5.5 / 48.9 / 247 s | 379 s, 2099 MB, 594 MB |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 60 s | 289 s | 344 MB | 251 MB | **1497 MB** | 7.3 / 1.7 / 3 / 42.4 / 231.4 s | 320 s, 2104 MB, 594 MB |

## Item 3 (D14): the far levels first (09cf5f9c3445). No old Godot process (2026-11-26)

`https://1e202e10-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94 MB** | **93 s** | **187 s** | 344 MB | 198 MB | **1300 MB** | 37.2 / 5.3 / 5.1 / 47.2 / 96.1 s | 401 s, 2295 MB, 608 MB |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **51 s** | **143 s** | 344 MB | 561 MB | **2267 MB** | 4.1 / 1.8 / 3.6 / 40.7 / 91.3 s | 344 s, 2318 MB, 713 MB |
| 720 × 1280 | 100 Mbit/s | empty | 94 MB | 69 s | 158 s | 344 MB | 198 MB | **1299 MB** | 14.7 / 1.7 / 5.1 / 45.7 / 90 s | 431 s, 2432 MB, 713 MB |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 52 s | 141 s | 344 MB | 563 MB | **2275 MB** | 4 / 1.7 / 3.6 / 41.5 / 88.8 s | 369 s, 2323 MB, 713 MB |
| 2400 × 1080 | 25 Mbit/s | empty | **94 MB** | **98 s** | **329 s** | 344 MB | 198 MB | **1394 MB** | 36.9 / 5.4 / 5.5 / 48 / 233.7 s | — |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **62 s** | **283 s** | 344 MB | 196 MB | **1374 MB** | 7.2 / 1.2 / 4.9 / 42.4 / 219.9 s | — |
| 2400 × 1080 | 100 Mbit/s | empty | 94 MB | 70 s | 302 s | 344 MB | 198 MB | **1393 MB** | 14.5 / 1.7 / 5 / 43.9 / 233.6 s | — |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 65 s | 286 s | 344 MB | 197 MB | **1380 MB** | 7 / 1.3 / 4.8 / 45.8 / 220.4 s | — |

## R15 before item 4: the build of item 3 (09cf5f9c3445) (2026-11-26)

R15: `https://1e202e10-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, 720 × 1280, 100 Mbit/s, a disk cache of 50 MB, two visits (each a new browser on the same profile; the second with no HTTP cache, as a phone). **Fail**: the second visit gets 204.5 MB of packs over the network.

| Visit | Packs over the network | All over the network | First frame | Can move | The pack people there |
|---|---|---|---|---|---|
| first | 204.5 MB | 212.5 MB | 63 s | 147 s | 374 s |
| second | 204.5 MB | 212.5 MB | 66 s | 152 s | 382 s |

## R15 after item 4 (df663736c421) (2026-11-26)

R15: `https://3e18add5-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, 720 × 1280, 100 Mbit/s, a disk cache of 50 MB, two visits (each a new browser on the same profile; the second with no HTTP cache, as a phone). Pass: the second visit gets 0 MB of packs over the network.

| Visit | Packs over the network | All over the network | First frame | Can move | The pack people there |
|---|---|---|---|---|---|
| first | 207.7 MB | 215.7 MB | 65 s | 144 s | 197 s |
| second | 0 MB | 8 MB | 50 s | 131 s | 160 s |

## Item 4 (D15): the page keeps the packs (df663736c421). No old Godot process (2026-11-26)

`https://3e18add5-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94 MB** | **86 s** | **168 s** | 344 MB | 206 MB | **1332 MB** | 38 / 5.3 / 4.2 / 40.7 / 83.8 s | 223 s, 1899 MB, 412 MB |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **50 s** | **146 s** | 344 MB | 294 MB | **1283 MB** | 3.9 / 0.9 / 3.9 / 39.3 / 97.4 s | 152 s, 1949 MB, 412 MB |
| 720 × 1280 | 100 Mbit/s | empty | 94 MB | 65 s | 152 s | 344 MB | 206 MB | **1329 MB** | 16.1 / 1.6 / 4.2 / 41.9 / 86.6 s | 199 s, 1913 MB, 412 MB |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 49 s | 141 s | 344 MB | 301 MB | **1286 MB** | 4.1 / 1 / 2.3 / 39.5 / 92.9 s | 148 s, 1941 MB, 412 MB |
| 2400 × 1080 | 25 Mbit/s | empty | **94 MB** | **89 s** | **295 s** | 344 MB | 206 MB | **1428 MB** | 37.9 / 5.3 / 4.2 / 40.5 / 208.4 s | 447 s, 2088 MB, 412 MB |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **57 s** | **283 s** | 344 MB | 294 MB | **1379 MB** | 6.5 / 0.9 / 4.1 / 40 / 215.6 s | 304 s, 2201 MB, 412 MB |
| 2400 × 1080 | 100 Mbit/s | empty | 94 MB | 68 s | 280 s | 344 MB | 206 MB | **1424 MB** | 16.1 / 1.6 / 4.1 / 41.5 / 210.3 s | 415 s, 1990 MB, 412 MB |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 57 s | 268 s | 344 MB | 294 MB | **1371 MB** | 6.3 / 1.2 / 4.3 / 39.5 / 214.2 s | 288 s, 2098 MB, 412 MB |

## Item 5 (D7, D12): the loading screen and the load by time (a0d368c1d8d8). No old Godot process (2026-11-26)

`https://14385bf5-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **86 s** | **140 s** | 344 MB | 206 MB | **1349 MB** | 37.8 / 5.1 / 4.2 / 41.2 / 54.7 s | 239 s, 1903 MB, 412 MB |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **55 s** | **106 s** | 344 MB | 295 MB | **1293 MB** | 4.1 / 1 / 4.6 / 43.1 / 52.8 s | 173 s, 1843 MB, 412 MB |
| 720 × 1280 | 100 Mbit/s | empty | 94.1 MB | 66 s | 117 s | 344 MB | 206 MB | **1340 MB** | 16.3 / 1.5 / 4.5 / 41.9 / 53.1 s | 209 s, 1943 MB, 412 MB |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 52 s | 106 s | 344 MB | 295 MB | **1295 MB** | 3.8 / 1 / 4.5 / 41.3 / 54.3 s | 172 s, 1875 MB, 412 MB |
| 2400 × 1080 | 25 Mbit/s | empty | **94.1 MB** | **94 s** | **211 s** | 344 MB | 206 MB | **1437 MB** | 38.7 / 5.1 / 4.7 / 43.3 / 120.5 s | 488 s, 2023 MB, 412 MB |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **56 s** | **176 s** | 344 MB | 294 MB | **1386 MB** | 6.8 / 0.9 / 4 / 38.9 / 118 s | 294 s, 1925 MB, 412 MB |
| 2400 × 1080 | 100 Mbit/s | empty | 94.1 MB | 67 s | 183 s | 344 MB | 206 MB | **1429 MB** | 16.3 / 1.5 / 4.4 / 39.9 / 114.3 s | 451 s, 2008 MB, 412 MB |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 63 s | 187 s | 344 MB | 294 MB | **1381 MB** | 7.3 / 1.2 / 4.3 / 44.3 / 122.3 s | 278 s, 1916 MB, 412 MB |

R6 (`check.js --loading`, the build `a0d368c1d8d8`): the loading screen at 1280 × 720, 2400 × 1080, and 720 × 1280 while the start pack downloads. At each size the screen goes at the first frame.

![The loading screen at 1280 × 720](r6_loading_1280x720.jpg)
![The loading screen at 2400 × 1080](r6_loading_2400x1080.jpg)
![The loading screen at 720 × 1280](r6_loading_720x1280.jpg)

## Item 6 (D16): the memory of the packs (3959b420ef61). No old Godot process (2026-11-26)

`https://11c7715a-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **94 s** | **155 s** | 344 MB | 206 MB | **1346 MB** | 39.3 / 5.4 / 4.7 / 46.3 / 63.3 s | 1564 MB | 202 s, 1752 MB, 344 MB | 252 s, 1928 MB, 412 MB |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **49 s** | **101 s** | 344 MB | 294 MB | **1310 MB** | 4 / 1.3 / 2.5 / 40.1 / 53.2 s | 1505 MB | 108 s, 1579 MB, 344 MB | 148 s, 1834 MB, 412 MB |
| 720 × 1280 | 100 Mbit/s | empty | 94.1 MB | 67 s | 119 s | 344 MB | 295 MB | **1339 MB** | 17 / 1.7 / 4.4 / 42.8 / 53.3 s | 1536 MB | 165 s, 1699 MB, 344 MB | 212 s, 1906 MB, 412 MB |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 53 s | 110 s | 344 MB | 295 MB | **1302 MB** | 4 / 1.3 / 4.4 / 41.8 / 58.1 s | 1488 MB | 124 s, 1662 MB, 344 MB | 148 s, 1808 MB, 412 MB |
| 2400 × 1080 | 25 Mbit/s | empty | **94.1 MB** | **92 s** | **214 s** | 344 MB | 206 MB | **1435 MB** | 38.2 / 5.2 / 4.3 / 42.6 / 121.3 s | 1661 MB | 359 s, 1846 MB, 344 MB | 500 s, 2031 MB, 412 MB |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **53 s** | **161 s** | 344 MB | 562 MB | **2050 MB** | 6.7 / 1.1 / 2.5 / 37.5 / 110.6 s | 2410 MB | 182 s, 2359 MB, 344 MB | 293 s, 2656 MB, 412 MB |
| 2400 × 1080 | 100 Mbit/s | empty | 94.1 MB | 69 s | 183 s | 344 MB | 206 MB | **1427 MB** | 16.3 / 1.6 / 4.5 / 41.2 / 117 s | 1654 MB | 322 s, 1845 MB, 344 MB | 454 s, 2028 MB, 412 MB |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 52 s | 161 s | 344 MB | 294 MB | **1385 MB** | 6.7 / 1 / 2.4 / 36.7 / 108 s | 1577 MB | 214 s, 1717 MB, 344 MB | 307 s, 1925 MB, 412 MB |

## Item 6 again (D16): the longest frame of each pack (a7ae6d138072). No old Godot process (2026-11-26)

`https://743a0648-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **86 s** | **137 s** | 344 MB | 206 MB | **1346 MB** | 37.9 / 5.3 / 4.2 / 41 / 52.4 s | 1540 MB | 182 s, 1772 MB, 344 MB, longest frame 283 ms (325 upgrades wait after 0 s) | 230 s, 1973 MB, 412 MB, longest frame 283 ms (215 upgrades wait after 61 s) |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **49 s** | **100 s** | 344 MB | 295 MB | **1306 MB** | 4.1 / 1.1 / 4 / 38.7 / 51 s | 1533 MB | 111 s, 1622 MB, 344 MB, longest frame 283 ms (325 upgrades wait after 0 s) | 137 s, 1818 MB, 412 MB, longest frame 283 ms (261 upgrades wait after 61 s) |

## Item 6, last (D16 measure, D12 wait in the frame): 03a7bbc736ac. No old Godot process (2026-11-26)

`https://61988614-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **85 s** | **135 s** | 344 MB | 206 MB | **1349 MB** | 38 / 5.4 / 4.1 / 39.7 / 52 s | 1544 MB | 179 s, 1734 MB, 344 MB, longest frame 8691 ms (373 upgrades wait after 60 s) | 227 s, 1954 MB, 412 MB, longest frame 8691 ms (197 upgrades wait after 61 s) |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **49 s** | **97 s** | 344 MB | 295 MB | **1314 MB** | 3.9 / 1 / 3.9 / 38.5 / 49.4 s | 1500 MB | 104 s, 1657 MB, 344 MB, longest frame 8796 ms (359 upgrades wait after 60 s) | 134 s, 1817 MB, 412 MB, longest frame 8796 ms (253 upgrades wait after 60 s) |
| 720 × 1280 | 100 Mbit/s | empty | 94.1 MB | 63 s | 113 s | 344 MB | 206 MB | **1341 MB** | 15.9 / 1.5 / 4.2 / 40.2 / 51.4 s | 1543 MB | 155 s, 1731 MB, 344 MB, longest frame 8308 ms (373 upgrades wait after 60 s) | 200 s, 1927 MB, 412 MB, longest frame 8308 ms (215 upgrades wait after 61 s) |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 45 s | 92 s | 344 MB | 294 MB | **1302 MB** | 3.8 / 0.9 / 2.3 / 36 / 48.6 s | 1478 MB | 98 s, 1602 MB, 344 MB, longest frame 8418 ms (345 upgrades wait after 61 s) | 124 s, 1771 MB, 412 MB, longest frame 8418 ms (257 upgrades wait after 61 s) |
| 2400 × 1080 | 25 Mbit/s | empty | **94.1 MB** | **90 s** | **198 s** | 344 MB | 206 MB | **1435 MB** | 37.7 / 5.1 / 4.4 / 41.5 / 107.2 s | 1647 MB | 336 s, 1801 MB, 344 MB, longest frame 8279 ms (275 upgrades wait after 61 s) | 466 s, 2051 MB, 412 MB, longest frame 10875 ms (309 upgrades wait after 63 s) |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **50 s** | **151 s** | 344 MB | 301 MB | **1389 MB** | 6.8 / 0.9 / 2.3 / 34.7 / 103.9 s | 1588 MB | 207 s, 1749 MB, 344 MB, longest frame 7634 ms (275 upgrades wait after 63 s) | 287 s, 1925 MB, 412 MB, longest frame 10359 ms (409 upgrades wait after 62 s) |
| 2400 × 1080 | 100 Mbit/s | empty | 94.1 MB | 63 s | 164 s | 344 MB | 206 MB | **1430 MB** | 15.6 / 1.4 / 3.8 / 37.1 / 103.7 s | 1642 MB | 297 s, 1749 MB, 344 MB, longest frame 7411 ms (275 upgrades wait after 63 s) | 411 s, 1998 MB, 412 MB, longest frame 10335 ms (345 upgrades wait after 62 s) |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 51 s | 150 s | 344 MB | 295 MB | **1381 MB** | 6.1 / 1 / 3.8 / 34.8 / 98.5 s | 1738 MB | 169 s, 1688 MB, 344 MB, longest frame 7256 ms (275 upgrades wait after 62 s) | 255 s, 1967 MB, 412 MB, longest frame 9992 ms (359 upgrades wait after 62 s) |

## Round 3, D18 and R18: the longest frame while a pack loads (2026-11-27)

The measure of each build: 720 × 1280, 25 Mbit/s, the processor 4 times slower, `check.js --measure`. Before each measure I looked for old Godot processes (`pgrep -fa godot`): there was none. The time of a frame is the real time between two frames of the game (the delta of the engine stops at about 283 ms). The measure counts a frame only after the player can move (`WebPacks.playing`). In the cells: the longest frame of the pack, then what the game did in that frame: the upgrades of the rows of models, the poll of the loads, all the scripts of the frame (`TIME_PROCESS`), and the physics; then the time of the copy of the pack into the files of the page (`page.js`).

| Build (version) | What changed | Cache | The pack models | The pack people |
|---|---|---|---|---|
| Before (`03a7bbc736ac`, `https://61988614-vung-tau.fifo.workers.dev`) | — | empty | 8 691 ms | 8 691 ms |
| `f14ca9ee2a18` (`https://4af664b0-vung-tau.fifo.workers.dev`) | The measure of the parts of the frame | empty | 10 134 ms (upgrades 175, load 8 694, scripts 8 949, physics 4 ms; copy 404 ms) | the same frame |
| | | with the cache | 10 808 ms (upgrades 151, load 9 063, scripts 9 302, physics 4 ms; copy 297 ms) | the same frame |
| `91573e261c2e` (`https://9ff114f9-vung-tau.fifo.workers.dev`) | The loads of the models wait for the end of their load in a thread (`WorldModel.request()`), and the people load one scene in each frame | empty | 4 634 ms (scripts 1 799 ms; copy 332 ms) | 5 977 ms (scripts 66 ms; copy 157 ms) |
| | | with the cache | 4 785 ms (scripts 233 ms; copy 302 ms) | 6 233 ms (upgrades 271, scripts 344 ms; copy 137 ms) |
| `c0206c596dae` (`https://56385e79-vung-tau.fifo.workers.dev`) | The measure starts when the player can move; the build of the people is measured alone | empty | 1 968 ms (upgrades 217, scripts 286 ms; copy 317 ms) | 5 903 ms (scripts 218 ms; the build of the people 4 407 ms) |
| | | with the cache | 1 733 ms (upgrades 260, scripts 454 ms) | 5 981 ms (upgrades 749, scripts 807 ms; the build of the people 4 018 ms) |
| `ff898944bf89` (`https://f3db7acc-vung-tau.fifo.workers.dev`) | The people build in steps of 60 ms, one step in each frame | empty | 2 179 ms (upgrades 242, load 361, scripts 672 ms) | 2 333 ms (upgrades 846, scripts 1 257 ms; the longest load of a scene 226 ms) |
| | | with the cache | 2 048 ms (load 526, scripts 573 ms) | the same frame |
| `8d4d0526b1af` (`https://4b19624a-vung-tau.fifo.workers.dev`) | A row loads the files of the models of a cell before the cell changes, one model in a call; the things of a pack come in the frame after its load | empty | **1 775 ms** (upgrades 0.1, load 0.9, scripts 72, physics 5 ms; copy 290 ms) | **1 891 ms** (upgrades 252, scripts 615 ms; the longest load of a scene 307 ms) |
| | | with the cache | **2 155 ms** (upgrades 586, scripts 714, physics 13 ms; copy 295 ms) | the same frame |

The steps that took the long frame, in order: (1) a row of models upgraded a cell and loaded the files of its models on the main thread (the load of the frame: 8.7 s to 9.1 s); (2) the showcase made all the people in one frame (4.0 s to 4.4 s); (3) a cell upgraded with a model that was not loaded yet. I spread each of these over frames. The longest frame went from 10.1 s to 1.8 s to 2.2 s.

R18 (at most 500 ms) is still out of reach. In the longest frame of the last build, the scripts of the game take 72 ms (models, empty cache) to 714 ms (with the cache). The other 1.1 s to 1.7 s are not in the scripts, the physics, or the copy of the page: they are the draw of the frame and the work of the browser. My reading (not measured): WebGL compiles the shader of a material when it draws it for the first time, and the new models of a pack bring new materials. What is left: measure the draw of the frame of a new model (the time of each first draw of a material), and show the new materials one in each frame, or compile them before the player can move.

## Round 3, D17: the profile of the start before the cuts (8d4d0526b1af) (2026-11-27)

Each part of the start marks its end (`StartProfile`); a part is the time from the mark before, and the first mark counts from the start of the engine. On a computer the argument `--start-profile` prints the parts; on the web `check.js` reads them from the page (`window.vungTau.profile`).

- Computer: the workspace (no graphics card: lavapipe, 4 processors), PT-87 run 1 (`--world=vung_tau --start=bai_truoc --start-time=09:00 --quality=low --ride`, 1280 × 720, Mobile renderer), two runs. No old Godot process.
- Web: `https://4b19624a-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, 720 × 1280, 25 Mbit/s, the processor 4 times slower. No old Godot process. On the web the engine starts after the download and the compile of the engine (41.2 s and 5.6 s with an empty cache).

| Part of the start | Computer, run 1 (ms) | Computer, run 2 (ms) | Web, empty cache (ms) | Web, with the cache (ms) |
|---|---|---|---|---|
| the engine, the autoloads, and the main scene | 1 445 | 1 524 | 7 742 | 3 952 |
| the test street (the hẻm) | 520 | 724 | 2 232 | 1 732 |
| the start of the main scene | 25 | 29 | 258 | 171 |
| the scene of the world | 0 | 0 | 2 | 2 |
| setup(): the data of the build | 230 | 301 | 1 605 | 1 622 |
| setup(): the environment, the cover, the materials, the sea, the far ground, the markers | 747 | 858 | 4 404 | 4 377 |
| setup(): the canopy of the hills | 463 | 410 | 2 535 | 2 297 |
| setup(): the tree field | 1 | 1 | 8 | 7 |
| setup(): the street trees | 392 | 506 | 2 021 | 1 884 |
| setup(): the sea objects | 324 | 322 | 874 | 712 |
| setup(): the roadworks | 0 | 0 | 2 | 1 |
| setup(): the known places | 839 | 845 | 5 386 | 4 563 |
| setup(): the parked rows | 95 | 97 | 613 | 554 |
| setup(): the morning exercise | 0 | 0 | 1 | 1 |
| setup(): the showcase | 172 | 148 | 510 | 479 |
| setup(): the street houses | 135 | 440 | 464 | 401 |
| setup(): the town | 1 | 2 | 8 | 8 |
| setup(): the water of the land | 36 | 38 | 104 | 78 |
| setup(): the mainland | 45 | 47 | 325 | 260 |
| the removal of the test street, its sun, and its environment | 0 | 0 | 0 | 0 |
| prepare_at(): the chunks | 331 | 328 | 1 915 | 1 554 |
| prepare_at(): the patches | 1 | 1 | 6 | 5 |
| prepare_at(): the far tiles | 0 | 0 | 0 | 0 |
| prepare_at(): the town | 2 732 | 2 564 | 17 410 | 16 348 |
| the rest of the main scene | 67 | 77 | 483 | 392 |
| the first frame (the scripts of the frame and the draw) | 8 063 | 8 050 | 5 652 | 3 756 |
| until the player can move | 9 982 | 9 481 | 62 574 | 68 812 |
| **To the first frame** | **16 664** | **17 312** | **54 559** | **45 154** |
| **In all** | 26 646 | 26 793 | 117 133 | 113 966 |

What the profile shows:

- The test street takes 0.5 s to 0.7 s on a computer and 1.7 s to 2.2 s on the web, and the game removes it before the first frame.
- `prepare_at()` makes all the boxes of the town in the range of the preset (400 chunks to 1 500 m on Low): 2.6 s to 2.7 s on a computer and 16.3 s to 17.4 s on the web. The first frame shows only a part of them.
- On a computer the first frame takes 8.1 s. In it the scripts take 0.4 s to 0.7 s and the draw takes 7.2 s to 8.2 s (I split the part in two after this measure). The renderer compiles 84 pipelines for the first draw: 68 for new surfaces, 13 specializations, and 3 for the 2D. With gdb I sampled the threads in the draw: the main thread waits, and the worker threads compile the pipelines in the Vulkan driver (lavapipe). Godot makes a pipeline cache ("Startup PSO cache (0.0 MiB)"), but in the workspace it does not write it to `user://vulkan/`, so each start compiles the pipelines again.
- On the web the largest parts after the town are the known places (4.6 s to 5.4 s), the environment and the materials (4.4 s), the first frame (3.8 s to 5.7 s), the canopy (2.3 s to 2.5 s), and the street trees (1.9 s to 2.0 s).

## Round 3, after the cuts of D17 (8fb1775d8979). No old Godot process (2026-11-27)

`https://36c79031-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **80 s** | **167 s** | 286 MB | 206 MB | **1236 MB** | 42.4 / 5.6 / 5.9 / 28 / 89.6 s | 1490 MB | 198 s, 1651 MB, 286 MB, longest frame **1823 ms** (upgrades 0, load 0.1, scripts 50.6, physics 8 ms; copy of the page 395 ms) | 248 s, 1665 MB, 286 MB, longest frame **1989 ms** (upgrades 412.2, load 0, scripts 469.9, physics 7.4 ms; copy of the page 201 ms) (343 upgrades wait after 61 s) |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **36 s** | **117 s** | 286 MB | 206 MB | **1190 MB** | 4.9 / 1.6 / 5.2 / 22.6 / 81.3 s | 1411 MB | 131 s, 1567 MB, 286 MB, longest frame **1723 ms** (upgrades 0, load 1.1, scripts 47.5, physics 4.4 ms; copy of the page 294 ms) | 166 s, 1541 MB, 286 MB, longest frame **1956 ms** (upgrades 19.7, load 0, scripts 95.3, physics 5.5 ms; copy of the page 156 ms) (393 upgrades wait after 60 s) |
| 720 × 1280 | 100 Mbit/s | empty | 94.1 MB | 53 s | 139 s | 286 MB | 206 MB | **1234 MB** | 18.1 / 1.8 / 5.5 / 26.2 / 88.2 s | 1483 MB | 171 s, 1612 MB, 286 MB, longest frame **1756 ms** (upgrades 0.2, load 0.2, scripts 72.7, physics 5.6 ms; copy of the page 290 ms) | 217 s, 1643 MB, 286 MB, longest frame **2605 ms** (upgrades 45.8, load 1.8, scripts 467.5, physics 7.3 ms; copy of the page 163 ms) (393 upgrades wait after 61 s) |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 36 s | 127 s | 286 MB | 205 MB | **1196 MB** | 5.1 / 1.3 / 3 / 24.2 / 90.7 s | 1704 MB | 140 s, 1666 MB, 344 MB, longest frame **5101 ms** (upgrades 37.5, load 0.1, scripts 1903.1, physics 4 ms; copy of the page 324 ms) (51 upgrades wait after 61 s) | 146 s, 1768 MB, 344 MB, longest frame **5101 ms** (upgrades 37.5, load 0.1, scripts 1903.1, physics 4 ms; copy of the page 178 ms) |
| 2400 × 1080 | 25 Mbit/s | empty | **94.1 MB** | **84 s** | **274 s** | 286 MB | 206 MB | **1242 MB** | 42.2 / 5.4 / 6.4 / 27.6 / 193.2 s | 1587 MB | 367 s, 1715 MB, 286 MB, longest frame **5159 ms** (upgrades 0, load 0.1, scripts 102, physics 8.5 ms; copy of the page 349 ms) | 519 s, 1710 MB, 286 MB, longest frame **5606 ms** (upgrades 29.2, load 0.1, scripts 107.1, physics 7.9 ms; copy of the page 154 ms) (485 upgrades wait after 62 s) |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **46 s** | **227 s** | 286 MB | 205 MB | **1203 MB** | 8 / 1.1 / 3.6 / 25.9 / 180.7 s | 1504 MB | 288 s, 1643 MB, 286 MB, longest frame **4831 ms** (upgrades 0, load 0.1, scripts 45.4, physics 3.7 ms; copy of the page 308 ms) | 366 s, 1675 MB, 286 MB, longest frame **5174 ms** (upgrades 18.3, load 0, scripts 176.4, physics 3.9 ms; copy of the page 182 ms) (554 upgrades wait after 64 s) |
| 2400 × 1080 | 100 Mbit/s | empty | 94.1 MB | 59 s | 240 s | 286 MB | 206 MB | **1234 MB** | 18.3 / 1.8 / 5.8 / 27.3 / 183.7 s | 1577 MB | 343 s, 1772 MB, 286 MB, longest frame **5043 ms** (upgrades 0, load 0.8, scripts 64.2, physics 6.1 ms; copy of the page 299 ms) | 474 s, 1715 MB, 286 MB, longest frame **5219 ms** (upgrades 14.3, load 0, scripts 237.6, physics 4.5 ms; copy of the page 200 ms) (517 upgrades wait after 63 s) |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 45 s | 222 s | 286 MB | 206 MB | **1194 MB** | 7.6 / 1.4 / 5.4 / 24.2 / 180.3 s | 1775 MB | 257 s, 1841 MB, 344 MB, longest frame **4762 ms** (upgrades 310.9, load 0.7, scripts 439.6, physics 4.5 ms; copy of the page 292 ms) (72 upgrades wait after 73 s) | 303 s, 1868 MB, 344 MB, longest frame **4762 ms** (upgrades 310.9, load 0.7, scripts 439.6, physics 4.5 ms; copy of the page 145 ms) |

## Round 3, D17: the cuts and the profile after them (8fb1775d8979) (2026-11-27)

The cuts, each with a step of PT-37 that failed first: (1) the Vũng Tàu world does not build the test street; (2) before the first frame `prepare_at()` makes only the boxes of the town within 64 m of the start (400 chunks before, at most 16 now), and the tasks of the town make the others after it; (3) the known places build their stairs near the start before the first frame (the stairs show nearer than 450 m), and the others after it, one in each pass of the start (`is_settled()` waits for them). The same measures as the profile before; no old Godot process.

| Measure | Before (8d4d0526b1af) | After cuts 1 and 2 (0640657b2cff) | After cut 3 (8fb1775d8979) | Target |
|---|---|---|---|---|
| Computer: the first frame after the start of the engine, PT-87 run 1 | 16.7 s, 17.3 s | 19.2 s; 21.5 s (`tools/playtest.sh`) | 18.9 s, 18.3 s | 11.9 s |
| Computer: the first frame, PT-37 run 1 | 16.6 s, 17.5 s | 18.7 s; 19.8 s to 22.3 s (4 runs) | 19.6 s, 20.3 s | 11.9 s |
| Computer: the work of the scripts before the first frame (the sum of the parts before "the first frame") | 8.6 s | 5.8 s | 5.1 s | — |
| Web, 720 × 1280, 25 Mbit/s, empty cache: the part "world" / the first frame / can move | 48.7 s / 99.4 s / 159.9 s | 29.3 s / 79.3 s / 158.3 s | 28.0 s / 80.1 s / 167.2 s | 20 s (the part "world") |
| Web, 720 × 1280, 25 Mbit/s, with the cache: the part "world" / the first frame / can move | 42.5 s / 52.9 s / 120.0 s | 26.6 s / 39.1 s / 110.5 s | 22.6 s / 36.2 s / 116.7 s | 20 s (the part "world") |

The version of `0640657b2cff`: `https://8e79fcd1-vung-tau.fifo.workers.dev`; of `8fb1775d8979`: `https://36c79031-vung-tau.fifo.workers.dev` (the table of all sizes and networks is above, "Round 3, after the cuts of D17").

The profile after the cuts (the part "environment" now has its six steps):

| Part of the start | Computer, run 1 (ms) | Computer, run 2 (ms) | Web, empty cache (ms) | Web, with the cache (ms) |
|---|---|---|---|---|
| the engine, the autoloads, and the main scene | 1 520 | 1 407 | 7 862 | 6 504 |
| the start of the main scene | 28 | 25 | 482 | 374 |
| the scene of the world | 0 | 0 | 4 | 2 |
| setup(): the data of the build | 250 | 239 | 2 160 | 1 434 |
| setup(): the environment | 0 | 0 | 3 | 2 |
| setup(): the cover | 139 | 169 | 1 071 | 915 |
| setup(): the materials | 260 | 306 | 1 580 | 1 302 |
| setup(): the sea | 0 | 1 | 22 | 12 |
| setup(): the far ground | 338 | 367 | 2 166 | 2 054 |
| setup(): the markers | 1 | 1 | 16 | 7 |
| setup(): the canopy of the hills | 348 | 340 | 2 799 | 2 484 |
| setup(): the tree field | 1 | 1 | 10 | 5 |
| setup(): the street trees | 414 | 395 | 2 060 | 1 922 |
| setup(): the sea objects | 310 | 320 | 756 | 720 |
| setup(): the roadworks | 0 | 0 | 2 | 2 |
| setup(): the known places | 83 | 76 | 274 | 297 |
| setup(): the parked rows | 323 | 184 | 1 358 | 1 182 |
| setup(): the morning exercise | 0 | 0 | 1 | 1 |
| setup(): the showcase | 188 | 215 | 655 | 540 |
| setup(): the street houses | 401 | 244 | 470 | 457 |
| setup(): the town | 1 | 2 | 8 | 5 |
| setup(): the water of the land | 77 | 36 | 109 | 96 |
| setup(): the mainland | 64 | 105 | 353 | 445 |
| the removal of the test street, its sun, and its environment | 0 | 0 | 1 | 0 |
| prepare_at(): the stairs near the point | 7 | 24 | 37 | 30 |
| prepare_at(): the chunks | 275 | 403 | 1 721 | 1 560 |
| prepare_at(): the patches | 1 | 1 | 5 | 5 |
| prepare_at(): the far tiles | 0 | 0 | 1 | 0 |
| prepare_at(): the town | 24 | 25 | 164 | 163 |
| the rest of the main scene | 65 | 79 | 468 | 408 |
| the first frame: the scripts and the physics | 6 138 | 6 070 | 2 566 | 2 144 |
| the first frame: the draw | 7 626 | 7 224 | 4 333 | 2 362 |
| until the player can move | 15 710 | 15 746 | 89 637 | 81 340 |
| **To the first frame** | **18 882** | **18 259** | **33 516** | **27 434** |
| **In all** | 34 593 | 34 008 | 123 153 | 108 774 |

What I could not cut, and what is left:

- **Computer.** The target (11.9 s) is out of reach: the first frame came later, not earlier. The work of the scripts before the first frame went from 8.6 s to 5.1 s, but the first frame now waits about 6 s in its scripts and 7 s to 8 s in its draw. Both waits are the compile of the pipelines of the renderer in lavapipe (the section "Round 3, D17: the profile of the start before the cuts"). With no test street before the world, 43 pipelines of new meshes compile before the first draw (17 with it), and the new tree nodes of the first frame wait for them (about 400 ms each, 14 nodes). I bisected the test street: each of its four parts alone gives 17 pipelines; one box with the same material, one light, or a wait of 700 ms gives 43. I did not find the cause. The workspace keeps no pipeline cache, so I cannot measure a second start with its pipelines. A computer with a graphics card compiles pipelines much faster; I have none to measure.
- **Web.** The part "world" is 28.0 s with an empty cache and 22.6 s with the cache (the target is 20 s). The largest parts before the first frame now are the first frame (4.5 s to 6.9 s), the engine, the autoloads, and the main scene (6.5 s to 7.9 s from the start of the engine), the canopy of the hills (2.5 s to 2.8 s), the far ground (2.1 s to 2.2 s), the street trees (1.9 s to 2.1 s), the data of the build (1.4 s to 2.2 s), the chunks of the ground (1.6 s to 1.7 s), and the materials (1.3 s to 1.6 s). The first frame shows the canopy, the far ground, and the ground; a cut there must keep what the first frame shows.
- **Can move.** The cuts move work from before the first frame to the frames after it, while the player cannot move yet: with an empty cache the player can move 7 s later than before (167.2 s against 159.9 s), with the cache 3 s earlier (116.7 s against 120.0 s). The stairs of the known places are about 4 s of this work on the web. The target of D17 is the first frame; I did not change the targets of D10.

## PT-85 after the deploy of round 3 (8fb1775d8979). No old Godot process (2026-11-27)

`node tools/web/check.js https://36c79031-vung-tau.fifo.workers.dev OUT --pt85` (the window of 640 × 360 of item 7, 50 Mbit/s, an empty cache, the processor at full speed). R16 now counts the heap of the engine and the JavaScript heap (my decision of 2026-11-27); the memory of the page is only shown.

| Start | First frame | Can move | First move | Ride | The longest frame of the pack models / people (R18: at most 500 ms) | R16: heaps at the end of the ride (page) | Errors | Result |
|---|---|---|---|---|---|---|---|---|
| `bai_truoc&ride` | 31.8 s | 54.5 s | 1.26 m | 303 m | **813 ms** / **1 297 ms** | 693 MB (1 938 MB) | none | FAIL (R18 only) |
| `hem` | 32.1 s | 51.1 s | 1.16 m | — | — | 573 MB (1 466 MB) | none | pass |

## Round 3, D17 on a computer after the corrections of CI (1dd12a0) (2026-11-27)

After CI runs 486 and 487 (`docs/plans/0031-web-load.md`, round 3), a computer builds the test street and the town of the start before the first frame again; only the web build has cuts 1 and 2. Cut 3 (the far stairs after the first frame) is on both. PT-87 run 1 in the workspace (the same arguments as the profile before the cuts), no old Godot process. Run 1 of this series had a cold start of the engine (10.2 s for the engine, the autoloads, and the main scene, against 1.4 s to 1.5 s in the other runs; the first frame at 32.8 s), so I do not use it. Between the cuts and these corrections (`dc2da33`: the test street, but the town after the first frame) two runs gave the first frame at 14.2 s and 16.0 s.

| Part of the start | Before the cuts, run 1 (ms) | Before the cuts, run 2 (ms) | Now, run 2 (ms) | Now, run 3 (ms) |
|---|---|---|---|---|
| the engine, the autoloads, and the main scene | 1 445 | 1 524 | 1 398 | 1 481 |
| the test street (the hẻm) | 520 | 724 | 523 | 577 |
| the start of the main scene | 25 | 29 | 26 | 24 |
| the scene of the world | 0 | 0 | 0 | 0 |
| setup(): the data of the build | 230 | 301 | 264 | 256 |
| setup(): the environment | — | — | 0 | 0 |
| setup(): the cover | — | — | 144 | 133 |
| setup(): the materials | — | — | 293 | 287 |
| setup(): the sea | — | — | 0 | 0 |
| setup(): the far ground | — | — | 375 | 354 |
| setup(): the markers | — | — | 1 | 1 |
| setup(): the canopy of the hills | 463 | 410 | 344 | 332 |
| setup(): the tree field | 1 | 1 | 1 | 1 |
| setup(): the street trees | 392 | 506 | 407 | 410 |
| setup(): the sea objects | 324 | 322 | 310 | 324 |
| setup(): the roadworks | 0 | 0 | 0 | 0 |
| setup(): the known places | 839 | 845 | 44 | 52 |
| setup(): the parked rows | 95 | 97 | 96 | 94 |
| setup(): the morning exercise | 0 | 0 | 0 | 0 |
| setup(): the showcase | 172 | 148 | 166 | 165 |
| setup(): the street houses | 135 | 440 | 425 | 334 |
| setup(): the town | 1 | 2 | 2 | 2 |
| setup(): the water of the land | 36 | 38 | 50 | 64 |
| setup(): the mainland | 45 | 47 | 41 | 46 |
| the removal of the test street, its sun, and its environment | 0 | 0 | 0 | 0 |
| prepare_at(): the stairs near the point | — | — | 8 | 12 |
| prepare_at(): the chunks | 331 | 328 | 282 | 303 |
| prepare_at(): the patches | 1 | 1 | 4 | 1 |
| prepare_at(): the far tiles | 0 | 0 | 0 | 0 |
| prepare_at(): the town | 2 732 | 2 564 | 2 605 | 2 579 |
| the rest of the main scene | 67 | 77 | 73 | 77 |
| the first frame: the scripts and the physics | — | — | 466 | 448 |
| the first frame: the draw | — | — | 6 992 | 7 375 |
| until the player can move | 9 982 | 9 481 | 10 106 | 10 196 |
| the first frame (the scripts of the frame and the draw) | 8 063 | 8 050 | — | — |
| **To the first frame** | **16 664** | **17 312** | **15 340** | **15 732** |
| **In all** | 26 646 | 26 793 | 25 448 | 25 929 |

The first frame comes at 15.3 s and 15.7 s, against 16.7 s and 17.3 s before the cuts: about 9 %, less than the 15 % that a row of the workspace needs to be a result (audit 3). The known places take 0.05 s to 0.07 s before the first frame (0.84 s before). My decision of 2026-11-27: a computer needs no target of D17 (report 0031, D-0031-13); R17 stays as a guard in PT-37 (at most 26.4 s).

## Round 4, item 2 (D19): the player moves when the start within 150 m is ready (baff72803066). No old Godot process (2026-11-27)

`https://12d89606-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine | At "can move" the world still builds | Frames after "can move": median / longest |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **78 s** | **161 s** | 286 MB | 206 MB | **1239 MB** | 42.8 / 5.5 / 5.9 / 26 / 84.8 s | 1483 MB | 194 s, 1673 MB, 286 MB, longest frame **5607 ms** (upgrades 0, load 0.4, scripts 2270.4, physics 5.7 ms; copy of the page 382 ms) | 242 s, 1666 MB, 286 MB, longest frame **1976 ms** (upgrades 253.2, load 0, scripts 419.8, physics 3.7 ms; copy of the page 212 ms) (329 upgrades wait after 61 s) | 7 chunks of the town | 1468 / 1976 ms (97 frames) |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **36 s** | **107 s** | 286 MB | 295 MB | **1186 MB** | 5.1 / 1.7 / 4.8 / 22.6 / 73.2 s | 1415 MB | 138 s, 1573 MB, 286 MB, longest frame **4402 ms** (upgrades 0, load 0.2, scripts 1646.3, physics 10.4 ms; copy of the page 362 ms) | 159 s, 1570 MB, 286 MB, longest frame **2053 ms** (upgrades 276.2, load 0, scripts 599.2, physics 4.3 ms; copy of the page 172 ms) (417 upgrades wait after 61 s) | 1 far tiles, 7 chunks of the town | 1455 / 2032 ms (81 frames) |
| 720 × 1280 | 100 Mbit/s | empty | 94.1 MB | 53 s | 139 s | 286 MB | 206 MB | **1144 MB** | 18.1 / 1.9 / 5 / 25.7 / 87.5 s | 1462 MB | 173 s, 1641 MB, 286 MB, longest frame **5467 ms** (upgrades 0, load 0, scripts 2104.2, physics 6 ms; copy of the page 312 ms) | 216 s, 1607 MB, 286 MB, longest frame **2023 ms** (upgrades 271.6, load 0, scripts 813.7, physics 4.4 ms; copy of the page 163 ms) (303 upgrades wait after 61 s) | 1 far tiles, 7 chunks of the town | 1461 / 2033 ms (95 frames) |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 31 s | 112 s | 286 MB | 294 MB | **1192 MB** | 5 / 1.6 / 3 / 20.4 / 81.9 s | 1689 MB | 126 s, 1664 MB, 344 MB, longest frame **4762 ms** (upgrades 21.4, load 0.8, scripts 1614.7, physics 7.3 ms; copy of the page 326 ms) | 132 s, 1782 MB, 344 MB, longest frame **4762 ms** (upgrades 21.4, load 0.8, scripts 1614.7, physics 7.3 ms; copy of the page 148 ms) | 7 chunks of the town | 1483 / 2195 ms (21 frames) |
| 2400 × 1080 | 25 Mbit/s | empty | **94.1 MB** | **77 s** | **235 s** | 286 MB | 206 MB | **1245 MB** | 40.9 / 5.3 / 4.8 / 24.3 / 160.3 s | 1567 MB | 339 s, 1766 MB, 286 MB, longest frame **8081 ms** (upgrades 0, load 0.8, scripts 2095.7, physics 6.1 ms; copy of the page 330 ms) | 476 s, 1722 MB, 286 MB, longest frame **4608 ms** (upgrades 54.2, load 0.5, scripts 121.8, physics 5.9 ms; copy of the page 159 ms) (453 upgrades wait after 62 s) | 1 far tiles, 7 chunks of the town | 4143 / 4656 ms (77 frames) |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **42 s** | **203 s** | 286 MB | 206 MB | **1194 MB** | 7.9 / 1.5 / 5 / 22.3 / 159.2 s | 1495 MB | 239 s, 1601 MB, 286 MB, longest frame **7063 ms** (upgrades 0, load 0.1, scripts 1503.9, physics 5 ms; copy of the page 348 ms) | 322 s, 1672 MB, 286 MB, longest frame **4733 ms** (upgrades 142.7, load 0, scripts 256.8, physics 4 ms; copy of the page 148 ms) (505 upgrades wait after 64 s) | 1 far tiles, 7 chunks of the town | 4142 / 4737 ms (49 frames) |
| 2400 × 1080 | 100 Mbit/s | empty | 94.1 MB | 55 s | 213 s | 286 MB | 206 MB | **1246 MB** | 18 / 1.7 / 4.9 / 24.7 / 157 s | 1565 MB | 314 s, 1745 MB, 286 MB, longest frame **7621 ms** (upgrades 0, load 0.2, scripts 1963.7, physics 5.1 ms; copy of the page 370 ms) | 439 s, 1753 MB, 286 MB, longest frame **4548 ms** (upgrades 58.9, load 0.9, scripts 121.1, physics 4.5 ms; copy of the page 160 ms) (497 upgrades wait after 62 s) | 1 far tiles, 7 chunks of the town | 4226 / 4809 ms (73 frames) |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 41 s | 192 s | 286 MB | 206 MB | **1196 MB** | 7.7 / 1.6 / 5 / 21.5 / 150.1 s | 1513 MB | 267 s, 1679 MB, 286 MB, longest frame **6993 ms** (upgrades 0, load 0.1, scripts 1582.2, physics 4.4 ms; copy of the page 284 ms) | 344 s, 1677 MB, 286 MB, longest frame **4659 ms** (upgrades 379.5, load 0, scripts 430.9, physics 5 ms; copy of the page 162 ms) (531 upgrades wait after 62 s) | 2 far tiles, 7 chunks of the town | 4012 / 4656 ms (57 frames) |

## Round 4, item 2, second version (D19): the start builds only the ground and the showcase (bdabc1e33d7b). No old Godot process (2026-11-27)

`https://f8cd3709-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s), and a longest frame of a pack in bold is over the limit of R18 (the median frame after "can move" plus 250 ms).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine | At "can move" the world still builds | Frames after "can move": median / longest |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **94.1 MB** | **74 s** | **108 s** | 239 MB | 207 MB | **1187 MB** | 41.3 / 5.5 / 4.8 / 23 / 37.1 s | 1316 MB | 179 s, 1606 MB, 286 MB, longest frame **1734 ms** (upgrades 0, load 0, scripts 89, physics 3.6 ms; copy of the page 291 ms) | 224 s, 1672 MB, 286 MB, longest frame **1908 ms** (upgrades 260, load 0, scripts 652.7, physics 2.8 ms; copy of the page 176 ms) (300 upgrades wait after 60 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 1388 / 1896 ms (127 frames) |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **34 s** | **70 s** | 239 MB | 296 MB | **1222 MB** | 4.2 / 1.2 / 4.7 / 21.4 / 36.3 s | 1312 MB | 111 s, 1533 MB, 286 MB, longest frame **1808 ms** (upgrades 0, load 0.1, scripts 99.1, physics 2.6 ms; copy of the page 332 ms) | 143 s, 1571 MB, 286 MB, longest frame **1769 ms** (upgrades 276.3, load 0, scripts 611.2, physics 3.4 ms; copy of the page 151 ms) (343 upgrades wait after 61 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 1409 / 1799 ms (99 frames) |
| 720 × 1280 | 100 Mbit/s | empty | 94.1 MB | 50 s | 86 s | 239 MB | 207 MB | **1272 MB** | 17.7 / 1.8 / 4.7 / 23 / 37.6 s | 1316 MB | 157 s, 1637 MB, 286 MB, longest frame **1776 ms** (upgrades 0, load 0.3, scripts 87.4, physics 2.8 ms; copy of the page 267 ms) | 198 s, 1605 MB, 286 MB, longest frame **2055 ms** (upgrades 252, load 0, scripts 441.8, physics 10.2 ms; copy of the page 149 ms) (333 upgrades wait after 61 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 1423 / 2038 ms (125 frames) |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 34 s | 68 s | 239 MB | 296 MB | **1219 MB** | 4.6 / 1.4 / 4.7 / 20.8 / 36 s | 1283 MB | 84 s, 1538 MB, 286 MB, longest frame 1785 ms (upgrades 0, load 0.1, scripts 93.4, physics 3.4 ms; copy of the page 292 ms) | 102 s, 1549 MB, 286 MB, longest frame **2040 ms** (upgrades 16.8, load 0, scripts 473.7, physics 3.2 ms; copy of the page 131 ms) (456 upgrades wait after 61 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 1599 / 2074 ms (63 frames) |
| 2400 × 1080 | 25 Mbit/s | empty | **94.1 MB** | **80 s** | **143 s** | 239 MB | 207 MB | **1368 MB** | 41.3 / 5.2 / 5.2 / 24.2 / 68.1 s | 1422 MB | 374 s, 1746 MB, 286 MB, longest frame **5065 ms** (upgrades 0, load 1, scripts 204.3, physics 3.7 ms; copy of the page 277 ms) | — | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 4427 / 5270 ms (83 frames) |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **44 s** | **112 s** | 239 MB | 295 MB | **1312 MB** | 7.6 / 1.3 / 5 / 22.7 / 67.9 s | 1363 MB | 248 s, 1660 MB, 286 MB, longest frame **4811 ms** (upgrades 0, load 0.1, scripts 146.5, physics 3.4 ms; copy of the page 312 ms) | 340 s, 1669 MB, 286 MB, longest frame **4703 ms** (upgrades 57.8, load 0.5, scripts 230.8, physics 5.5 ms; copy of the page 150 ms) (523 upgrades wait after 63 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 4265 / 4866 ms (72 frames) |
| 2400 × 1080 | 100 Mbit/s | empty | 94.1 MB | 57 s | 121 s | 239 MB | 207 MB | **1362 MB** | 18.1 / 1.6 / 5.2 / 24.6 / 64.7 s | 1419 MB | 329 s, 1733 MB, 286 MB, longest frame **4763 ms** (upgrades 0.7, load 0.2, scripts 177.7, physics 3.2 ms; copy of the page 338 ms) | 448 s, 1760 MB, 286 MB, longest frame **4572 ms** (upgrades 17.4, load 0.1, scripts 405.8, physics 3.1 ms; copy of the page 150 ms) (479 upgrades wait after 63 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 4202 / 4727 ms (98 frames) |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 44 s | 105 s | 239 MB | 296 MB | **1307 MB** | 9 / 1.5 / 4.8 / 22.4 / 64.2 s | 1360 MB | 240 s, 1662 MB, 286 MB, longest frame **4722 ms** (upgrades 0, load 0.8, scripts 268.2, physics 5.3 ms; copy of the page 303 ms) | 352 s, 1686 MB, 286 MB, longest frame **4610 ms** (upgrades 18.2, load 0, scripts 310.2, physics 4.4 ms; copy of the page 156 ms) (491 upgrades wait after 64 s) | 41 far tiles, 98 chunks of the town, 6 stairs of the known places | 4253 / 4781 ms (77 frames) |

What the second version changed (720 × 1280, 25 Mbit/s; the first version of item 2 and `853a515` of the same day before it). The parts are download / compile / engine / world / move:

| Build | Cache | Parts | Can move | At "can move" the world still builds |
|---|---|---|---|---|
| `853a515` (before item 2) | empty | 43 / 5.2 / 5.4 / 24.3 / 79.1 s | 153 s | — (not measured then) |
| `853a515` (before item 2) | with the cache | 5.1 / 1.5 / 5.4 / 22.2 / 84.2 s | 119 s | — |
| `baff72803066` (item 2, first version) | empty | 42.8 / 5.5 / 5.9 / 26 / 84.8 s | 161 s | 7 chunks of the town |
| `baff72803066` (item 2, first version) | with the cache | 5.1 / 1.7 / 4.8 / 22.6 / 73.2 s | 107 s | 1 far tile, 7 chunks of the town |
| `bdabc1e33d7b` (item 2, second version) | empty | 41.3 / 5.5 / 4.8 / 23 / 37.1 s | 108 s | 41 far tiles, 98 chunks of the town, 6 stairs |
| `bdabc1e33d7b` (item 2, second version) | with the cache | 4.2 / 1.2 / 4.7 / 21.4 / 36.3 s | 70 s | 41 far tiles, 98 chunks of the town, 6 stairs |

The first version changed less than 15 % (not a result). In the second version the part "move" is 53 % to 57 % shorter at 720 × 1280 (37.1 s and 36.3 s against 79.1 s and 84.2 s) and 55 % to 58 % shorter at 2400 × 1080 (64 s to 68 s against 150 s to 160 s in the first version): a result. The download, the compile, the engine, and the world changed less than 15 %.

R18 (the longest frame while a pack loads at most the median frame after "can move" plus 250 ms) passes in one row of eight (720 × 1280, 100 Mbit/s, the cache: the pack models, 1 785 ms against a limit of 1 849 ms). In the others the longest frame of a pack is 60 ms to 470 ms over the limit: at 720 × 1280 the median frame is 1 388 ms to 1 599 ms and the longest frame of a pack 1 734 ms to 2 055 ms; at 2400 × 1080 the median is 4 202 ms to 4 427 ms and the longest 4 572 ms to 5 065 ms. R19 on the web: the longest frame after "can move" is the frame of a pack in each row (1 799 ms to 5 270 ms), so it is over the limit by the same amount. What is left: the frame in which a pack shows its new models (the first draw of their materials), as in round 3.

## PT-85 after the deploy of round 4 (1baf43eff104). No old Godot process (2026-11-27)

`node tools/web/check.js https://feat-0031-web-load-vung-tau.fifo.workers.dev OUT --pt85` (the branch URL; the version is `https://7d20d669-vung-tau.fifo.workers.dev`). The window of 640 × 360 of item 7, 50 Mbit/s, an empty cache, the processor at full speed. R18 now has the limit of round 4: the median frame after "can move" plus 250 ms.

| Start | First frame | Can move | First move | Ride | Frames after "can move": median / longest | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Errors | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc&ride` | 32.2 s | 45.3 s | 1.8 m | 302 m | 598 ms / 1 046 ms | **966 ms** / **1 053 ms** (848 ms) | 757 MB (2 027 MB) | none | FAIL (R18 only) |
| `hem` | 32.8 s | 43.2 s | 1.16 m | — | 613 ms / 709 ms | — (no pack) | 607 MB (1 416 MB) | none | pass |

The line of the times on the page gives the longest frame after "can move" (`bai_truoc&ride`: "94.1 MB · first frame 28.3 s · ride 40.6 s · 2 fps · page 579 MB · longest frame 782 ms"; the page reads it at the first move). Against round 3 (`8fb1775d8979`): the player can move 9 s earlier at `bai_truoc&ride` (45.3 s against 54.5 s) and 8 s earlier in the hẻm (43.2 s against 51.1 s). The longest frame of a pack is 118 ms and 205 ms over the limit of R18.

## PT-85 after the correction of CI run 492 (d7809843cedb). No old Godot process (2026-11-27)

After CI run 492 a computer keeps the start budget and the whole stairs of before; the web build does not change (`GameState.web_start()`). I deployed `d7809843cedb` (`https://d49df278-vung-tau.fifo.workers.dev`, and the branch URL) and ran PT-85 on the branch URL again, with the same arguments as above.

| Start | First frame | Can move | First move | Ride | Frames after "can move": median / longest | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Errors | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc&ride` | 32.6 s | 45.7 s | 1.26 m | 305 m | 605 ms / 1 176 ms | **991 ms** / **1 209 ms** (855 ms) | 754 MB (2 010 MB) | none | FAIL (R18 only) |
| `hem` | 31.8 s | 41.9 s | 1.16 m | — | 576 ms / 688 ms | — (no pack) | 525 MB (1 337 MB) | none | pass |

The line of the times: "94.1 MB · first frame 28.7 s · ride 41.0 s · 1 fps · page 581 MB · longest frame 732 ms" (`bai_truoc&ride`). The values are within 15 % of the run on `1baf43eff104`, except the heaps of the hẻm (525 MB against 607 MB) and the longest frame of the pack people (1 209 ms against 1 053 ms), one run each.

## PT-85 on the last build of round 4 (ae0da6077b42). No old Godot process (2026-11-28)

After CI runs 493 and 494 a computer builds the rest of the world with the passes of the start until it is settled; the web build does not change. I deployed `ae0da6077b42` (`https://dc924870-vung-tau.fifo.workers.dev`, and the branch URL) and ran PT-85 on the branch URL again, with the same arguments as above.

| Start | First frame | Can move | First move | Ride | Frames after "can move": median / longest | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Errors | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc&ride` | 32.4 s | 44.9 s | 1.26 m | 305 m | 573 ms / 1 202 ms | **1 021 ms** / **1 210 ms** (823 ms) | 786 MB (2 051 MB) | none | FAIL (R18 only) |
| `hem` | 31.9 s | 41.8 s | 1.16 m | — | 562 ms / 666 ms | — (no pack) | 527 MB (1 332 MB) | none | pass |

The line of the times: "94.1 MB · first frame 28.7 s · ride 39.7 s · 2 fps · page 578 MB · longest frame 752 ms" (`bai_truoc&ride`). Against `d7809843cedb` each value changed less than 15 % (one run each).


## Report 0009, section 11: the branch feat/0009-lots-from-data before it goes into main (24ca048e1f48) (2026-12-07)

`https://feat-0009-lots-from-data-vung-tau.fifo.workers.dev/?start=bai_truoc&ride`, the processor 4 times slower. A value in bold is over its target of D10 (at 25 Mbit/s), and a longest frame of a pack in bold is over the limit of R18 (the median frame after "can move" plus 250 ms).

| Size | Network | Cache | Over the network before the first frame | First frame | Can move | Heap of the engine | JavaScript heap | Page (renderer + GPU) | Parts: download / compile / engine / world / move | Page when the player can move | The pack models there: time, page, heap of the engine | The people there: time, page, heap of the engine | At "can move" the world still builds | Frames after "can move": median / longest |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | **90.5 MB** | **74 s** | **101 s** | 286 MB | 203 MB | **1315 MB** | 38.4 / 5.3 / 5.8 / 26 / 30 s | 1357 MB | 140 s, 1624 MB, 344 MB, longest frame **1030 ms** (upgrades 0, load 0.7, scripts 119.5, physics 5.3 ms; copy of the page 277 ms) | 159 s, 1717 MB, 344 MB, longest frame **1099 ms** (upgrades 523, load 0, scripts 258.5, physics 6.5 ms; copy of the page 198 ms) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 523 / 1093 ms (209 frames) |
| 720 × 1280 | 25 Mbit/s | with the cache | 0 MB | **36 s** | **64 s** | 286 MB | 288 MB | **1263 MB** | 3.9 / 1.4 / 4.8 / 23.6 / 30.6 s | 1395 MB | 70 s, 1515 MB, 344 MB, longest frame **939 ms** (upgrades 0, load 0.8, scripts 250.4, physics 3.8 ms; copy of the page 270 ms) | 81 s, 1605 MB, 344 MB, longest frame **1161 ms** (upgrades 14, load 0.1, scripts 195.6, physics 2.7 ms; copy of the page 180 ms) (95 upgrades wait after 60 s) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 586 / 1156 ms (134 frames) |
| 720 × 1280 | 100 Mbit/s | empty | 90.5 MB | 51 s | 78 s | 286 MB | 203 MB | **1311 MB** | 15.5 / 1.8 / 5 / 25.9 / 30.1 s | 1355 MB | 105 s, 1633 MB, 344 MB, longest frame **983 ms** (upgrades 0, load 0.1, scripts 247.3, physics 2.7 ms; copy of the page 302 ms) | 121 s, 1693 MB, 344 MB, longest frame **1019 ms** (upgrades 459.4, load 0, scripts 569.5, physics 7.9 ms; copy of the page 159 ms) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 513 / 1025 ms (189 frames) |
| 720 × 1280 | 100 Mbit/s | with the cache | 0 MB | 34 s | 58 s | 286 MB | 288 MB | **1256 MB** | 3 / 0.8 / 4.1 / 24 / 26 s | 1430 MB | 65 s, 1524 MB, 344 MB, longest frame **839 ms** (upgrades 0, load 0.2, scripts 131, physics 3.5 ms; copy of the page 275 ms) | 74 s, 1604 MB, 344 MB, longest frame **1183 ms** (upgrades 339, load 0, scripts 429.2, physics 3.7 ms; copy of the page 161 ms) (45 upgrades wait after 60 s) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 554 / 1178 ms (135 frames) |
| 2400 × 1080 | 25 Mbit/s | empty | **90.5 MB** | **69 s** | **101 s** | 286 MB | 203 MB | **1413 MB** | 36.9 / 5.2 / 4.5 / 23.5 / 33.5 s | 1473 MB | 159 s, 1806 MB, 344 MB, longest frame **1607 ms** (upgrades 0, load 0.1, scripts 85.5, physics 5.7 ms; copy of the page 357 ms) | 196 s, 1806 MB, 344 MB, longest frame **1541 ms** (upgrades 180, load 0, scripts 350.4, physics 3.3 ms; copy of the page 192 ms) (271 upgrades wait after 61 s) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 1145 / 1626 ms (137 frames) |
| 2400 × 1080 | 25 Mbit/s | with the cache | 0 MB | **31 s** | **60 s** | 286 MB | 287 MB | **1377 MB** | 3.9 / 1.2 / 3 / 21 / 30 s | 1491 MB | 98 s, 1730 MB, 344 MB, longest frame **1418 ms** (upgrades 0, load 0.6, scripts 57.1, physics 3 ms; copy of the page 270 ms) | 119 s, 1722 MB, 344 MB, longest frame **1581 ms** (upgrades 207.2, load 0, scripts 657.3, physics 3.4 ms; copy of the page 123 ms) (293 upgrades wait after 60 s) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 1122 / 1688 ms (107 frames) |
| 2400 × 1080 | 100 Mbit/s | empty | 90.5 MB | 48 s | 79 s | 286 MB | 288 MB | **1408 MB** | 15.9 / 1.5 / 4.3 / 23.3 / 32.6 s | 1460 MB | 135 s, 1798 MB, 344 MB, longest frame **1489 ms** (upgrades 0, load 0.1, scripts 99.4, physics 3.2 ms; copy of the page 253 ms) | 167 s, 1807 MB, 344 MB, longest frame **1542 ms** (upgrades 426.9, load 0, scripts 516.6, physics 3.3 ms; copy of the page 144 ms) (258 upgrades wait after 61 s) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 1125 / 1558 ms (133 frames) |
| 2400 × 1080 | 100 Mbit/s | with the cache | 0 MB | 36 s | 69 s | 286 MB | 288 MB | **1363 MB** | 4 / 1.3 / 4.5 / 24.5 / 33 s | 1446 MB | 98 s, 1729 MB, 344 MB, longest frame **1534 ms** (upgrades 0, load 0.7, scripts 155.5, physics 7.3 ms; copy of the page 334 ms) | 117 s, 1719 MB, 344 MB, longest frame **1719 ms** (upgrades 221.5, load 0, scripts 292.9, physics 3.5 ms; copy of the page 121 ms) (328 upgrades wait after 61 s) | 73 far tiles, 51 chunks of the town, 6 stairs of the known places | 1177 / 1710 ms (96 frames) |

No old Godot process. Against the last measure of plan 0031 (`bdabc1e33d7b`, "Round 4, item 2, second version"), with the same arguments. Report 0009, section 11 asks that the start (the first frame and "can move") is not more than 15 % worse:

| Size | Network | Cache | First frame: 0031, this branch | Can move: 0031, this branch |
|---|---|---|---|---|
| 720 × 1280 | 25 Mbit/s | empty | 74 s, 74 s (0 %) | 108 s, 101 s (−6 %) |
| 720 × 1280 | 25 Mbit/s | with the cache | 34 s, 36 s (+6 %) | 70 s, 64 s (−9 %) |
| 720 × 1280 | 100 Mbit/s | empty | 50 s, 51 s (+2 %) | 86 s, 78 s (−9 %) |
| 720 × 1280 | 100 Mbit/s | with the cache | 34 s, 34 s (0 %) | 68 s, 58 s (−15 %) |
| 2400 × 1080 | 25 Mbit/s | empty | 80 s, 69 s (−14 %) | 143 s, 101 s (−29 %) |
| 2400 × 1080 | 25 Mbit/s | with the cache | 44 s, 31 s (−30 %) | 112 s, 60 s (−46 %) |
| 2400 × 1080 | 100 Mbit/s | empty | 57 s, 48 s (−16 %) | 121 s, 79 s (−35 %) |
| 2400 × 1080 | 100 Mbit/s | with the cache | 44 s, 36 s (−18 %) | 105 s, 69 s (−34 %) |

The worst row is +6 % (the first frame at 720 × 1280, 25 Mbit/s, with the cache): in the limit. The web build is 3.6 MB smaller before the first frame (90.5 MB against 94.1 MB). R18 still fails in each row, as in plan 0031: the longest frame of a pack is 839 ms to 1 719 ms, against the median frame after "can move" (513 ms to 1 177 ms) plus 250 ms.

## PT-85 on the branch feat/0009-lots-from-data (24ca048e1f48). No old Godot process (2026-12-07)

`node tools/web/check.js https://feat-0009-lots-from-data-vung-tau.fifo.workers.dev OUT --pt85` (the branch URL; the version is `https://dc5f6413-vung-tau.fifo.workers.dev`), with the arguments of plan 0031.

| Start | First frame | Can move | First move | Ride | Frames after "can move": median / longest | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Errors | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc&ride` | 31.8 s | 40.1 s | 1.35 m | 301 m | 206 ms / 665 ms | 429 ms / **516 ms** (456 ms) | 771 MB (2 030 MB) | none | FAIL (R18 only) |
| `hem` | 30.0 s | 36.0 s | 1.66 m | — | 185 ms / 251 ms | — (no pack) | 629 MB (1 441 MB) | none | pass |

The line of the times: "90.5 MB · first frame 28.3 s · ride 38.1 s · 3 fps · page 627 MB · longest frame 386 ms" (`bai_truoc&ride`). Against the last build of plan 0031 (`ae0da6077b42`: 32.4 s and 44.9 s at `bai_truoc&ride`, 31.9 s and 41.8 s in the hẻm), the first frame is 2 % to 6 % earlier and "can move" 11 % to 14 % earlier.

## Plan 0032, R7 and R10: the traffic on the web, on Ba Cu at 17:00 (e1fffe4d0188). No old Godot process (2026-12-07)

`node tools/web/check.js https://feat-0032-streets-alive-vung-tau.fifo.workers.dev OUT --pt85 --only=ba_cu_traffic,ba_cu_no_traffic`. The two pages start at the start `ba_cu` on the scooter of the start (`?start=ba_cu&ride&look=data&time=17:00`), with `traffic=some` and with `traffic=off`, and ride 300 m to the west along Ba Cu. After "can move", the game adds the time of `Traffic.update()` in each frame (`window.vungTau.traffic`). On the web the steps of the simulation run on the main thread.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `ba_cu_traffic` | 55.7 s | 62.3 s | 305 m | 255 ms / 1 479 ms | 219, 54.1 s, 3 048 ms, 60 | 5.6 % | **1 451 ms** / 407 ms (505 ms) | **1 376 MB** (2 849 MB) | FAIL (R16, R18) |
| `ba_cu_no_traffic` | 55.1 s | 60.1 s | 302 m | 233 ms / 895 ms | 210, 49.6 s, 7 ms, 0 | 0 % | **865 ms** / 426 ms (483 ms) | **1 546 MB** (2 876 MB) | FAIL (R16, R18) |

D11 on the web: the frames each second (1000 / the median frame) are 3.9 with the traffic and 4.3 without it: 91 % (PT-85 asks for at least 90 %). The line of the times with the traffic: "117.8 MB · first frame 49.9 s · ride 59.2 s · 3 fps · page 1198 MB · longest frame 820 ms · traffic 2 % · 4 fps without it" (the traffic and the frames of the last second).

The first measure (`0dec8282`) gave 15.7 % (1 264 ms in 31 frames, 8.1 s) and 3.3 against 3.8 frames each second (87 %). Two changes came after it, and the two measures are not of the same ride:

- The pages of the first measure did not ride: Ba Cu is 26 m wide in the data, and the scooter of the start was 12 m to the side of the start, out of the range of `ride`. Now `ride` takes the scooter of the start (PT-91 run 1 and PT-85 check it).
- The rule `follow` of a vehicle sees only the next 50 m of its lanes (`Traffic.FOLLOW_M`). In a probe of the web way on a computer, the rule took 0.034 ms of a step of 0.078 ms before, and 0.011 ms after.

What is left: the two pages fail R16 (the heaps at the end of the ride are more than 1 000 MB) and R18 (the longest frame of the pack models), with the traffic and without it. The page without the traffic has the larger heaps, so the traffic is not the cause. I did not find the cause. The houses of the data along Ba Cu (`look=data`) come in on this ride; the start page `bai_truoc&ride` of plan 0031 has no `look=data`, and it has 767 MB at the end of its ride (`0dec8282`). R18 fails there too, as in plan 0031.

## Plan 0032: the measure again on `93bc0754` (the walkers, the sounds, and the switch of R8 to R11). No old Godot process (2026-12-07)

`node tools/web/check.js https://feat-0032-streets-alive-vung-tau.fifo.workers.dev OUT --pt85` (all the pages of PT-85). The page `bai_truoc_ride` has no `look=data`, thus no traffic.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `ba_cu_traffic` | 52.2 s | 57.7 s | 312 m | 231 ms / 805 ms | 210, 49.0 s, 2 747 ms, 60 | 5.6 % | **808 ms** / 334 ms (481 ms) | **1 446 MB** (2 859 MB) | FAIL (R16, R18) |
| `ba_cu_no_traffic` | 50.8 s | 55.5 s | 305 m | 221 ms / 959 ms | 203, 45.6 s, 11 ms, 0 | 0 % | **938 ms** / 468 ms (471 ms) | **1 545 MB** (2 815 MB) | FAIL (R16, R18) |
| `bai_truoc_ride` | 39.5 s | 48.2 s | 303 m | 197 ms / 587 ms | (no traffic) | | **475 ms** / **592 ms** (447 ms) | 766 MB (2 025 MB) | FAIL (R18) |

D11 on the web: the frames each second are 4.3 with the traffic and 4.5 without it: 96 % (PT-85 asks for at least 90 %). The line of the times with the traffic: "117.8 MB · first frame 47.0 s · ride 55.0 s · 2 fps · page 1209 MB · longest frame 657 ms · traffic 3 % · 4 fps without it".

What is left is as in the measure before: R16 and R18 fail with the traffic and without it, and R18 fails on `bai_truoc_ride` too (516 ms in part A3 of this work, on `feat/0009-lots-from-data`).

## Plan 0032: the measure again on `24483d7b` (the level "low" of the traffic, after CI runs 527 and 528). No old Godot process (2026-12-07)

`node tools/web/check.js https://feat-0032-streets-alive-vung-tau.fifo.workers.dev OUT --pt85`. On Low the vehicles with meshes now have the level "low" (at most 1 900 triangles with the rider), and their meshes take only the triangles that the last frame left of the budget of Low.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `ba_cu_traffic` | 51.4 s | 57.2 s | 308 m | 240 ms / 855 ms | 207, 48.9 s, 2 765 ms, 60 | 5.7 % | **843 ms** / 410 ms (490 ms) | **1 470 MB** (2 933 MB) | FAIL (R16, R18) |
| `ba_cu_no_traffic` | 50.7 s | 55.3 s | 303 m | 233 ms / 852 ms | 217, 49.6 s, 9 ms, 0 | 0 % | **851 ms** / **499 ms** (483 ms) | **1 546 MB** (2 933 MB) | FAIL (R16, R18) |
| `bai_truoc_ride` | 37.1 s | 45.5 s | 305 m | 194 ms / 506 ms | (no traffic) | | 394 ms / **455 ms** (444 ms) | 767 MB (2 041 MB) | FAIL (R18) |

D11 on the web: the frames each second are 4.2 with the traffic and 4.3 without it: 98 % (PT-85 asks for at least 90 %). The line of the times with the traffic: "117.8 MB · first frame 46.2 s · ride 54.4 s · 3 fps · page 1213 MB · longest frame 637 ms · traffic 3 % · 4 fps without it".

What is left is as in the two measures before: R16 and R18 fail with the traffic and without it, and R18 fails on `bai_truoc_ride` too. The traffic is not the cause.


## Plan 0032: the measure again on `800efc57` (the corrections of PT-91 and PT-93 after CI run 531). No old Godot process (2026-12-08)

`node tools/web/check.js https://feat-0032-streets-alive-vung-tau.fifo.workers.dev OUT --pt85` (all the pages of PT-85).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `ba_cu_traffic` | 46.2 s | 51.7 s | 304 m | 223 ms / 729 ms | 203, 45.7 s, 2 726 ms, 60 | 6.0 % | **717 ms** / 359 ms (473 ms) | **1 449 MB** (2 894 MB) | FAIL (R16, R18) |
| `ba_cu_no_traffic` | 49.7 s | 54.2 s | 308 m | 217 ms / 926 ms | 207, 45.5 s, 10 ms, 0 | 0 % | **911 ms** / 427 ms (467 ms) | **1 465 MB** (2 794 MB) | FAIL (R16, R18) |
| `bai_truoc_ride` | 36.3 s | 44.7 s | 303 m | 185 ms / 609 ms | (no traffic) | | **559 ms** / **589 ms** (435 ms) | 800 MB (2 065 MB) | FAIL (R18) |
| `hem` | 35.5 s | 41.0 s | — | 174 ms / 287 ms | (no traffic) | | — (no pack) | 657 MB (1 457 MB) | pass |

D11 on the web: the frames each second are 4.5 with the traffic and 4.6 without it: 97 % (PT-85 asks for at least 90 %). The line of the times with the traffic: "117.8 MB · first frame 41.9 s · ride 48.6 s · 3 fps · page 1212 MB · longest frame 557 ms · traffic 3 % · 4 fps without it".

What is left is as in the three measures before: R16 and R18 fail with the traffic and without it, and R18 fails on `bai_truoc_ride` too. The traffic is not the cause.


## Report 0032, D-0032-02: Ba Cu with `look=data` on `ead2da5a` (the corrections of the memory of the houses of the data). No old Godot process (2026-12-11)

`node tools/web/check.js https://fix-0032-report-1-vung-tau.fifo.workers.dev OUT --pt85 --only=ba_cu_traffic,ba_cu_no_traffic`, two times. The pages and the ride are as in the measures of plan 0032 above (`?start=ba_cu&ride&look=data&time=17:00`).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `ba_cu_traffic`, run 1 | 36.6 s | 58.2 s | 301 m | 199 ms / 908 ms | 214, 43.2 s, 2 711 ms, 60 | 6.3 % | **487 ms** / 404 ms (449 ms) | 819 MB (2 231 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, run 1 | 34.9 s | 57.4 s | 307 m | 176 ms / 711 ms | 231, 42.2 s, 9 ms, 0 | 0 % | **491 ms** / 271 ms (426 ms) | 785 MB (2 162 MB) | FAIL (R18) |
| `ba_cu_traffic`, run 2 | 35.4 s | 58.0 s | 300 m | 190 ms / 840 ms | 216, 43.1 s, 2 646 ms, 60 | 6.1 % | **560 ms** / 368 ms (440 ms) | 826 MB (2 266 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, run 2 | 35.8 s | 54.6 s | 305 m | 189 ms / 823 ms | 231, 45.0 s, 10 ms, 0 | 0 % | **519 ms** / 334 ms (439 ms) | 846 MB (2 161 MB) | FAIL (R18) |

R16 of plan 0031 (at most 1 000 MB) passes on Ba Cu with `look=data` in the four pages: 785 MB to 846 MB. In the measure of `800efc57` the heaps were 1 449 MB and 1 465 MB. The first frame comes 10 s to 14 s earlier (46.2 s and 49.7 s before).

D11 on the web (from the median frames: the frames each second with the traffic at least 90 % of the frames each second without it): run 1 fails, 5.0 frames each second with the traffic against 5.7 without it (88 %); run 2 passes, 5.3 against 5.3 (100 %). In the two runs the traffic takes 6.1 % and 6.3 % of the time of the frames on the main thread. With the same build, the page without the traffic had a median frame of 176 ms in run 1 and 189 ms in run 2: the spread between two runs is as large as the margin of the check, so one run does not give a sure result. I did not change the check.

What is left: R18 fails in the four pages (the longest frame of the pack models, 487 ms to 560 ms), as in all the measures of plan 0032 and on `bai_truoc_ride` of plan 0031.

## Plan 0033, R5: the new World on the web, on Bãi Trước and on Ba Cu with `look=data` (16654b1ca4de). No old Godot process (2026-12-13)

The build of `feat/0033-new-world` at `16654b1ca4de`: the lock of World `e22e001`, the people in the sets of World with one atlas, the clips at the speed of the boid, and the light of the hour. I deployed it (`https://e492afe1-vung-tau.fifo.workers.dev`, and the branch URL `https://feat-0033-new-world-vung-tau.fifo.workers.dev`) and ran `node tools/web/check.js https://feat-0033-new-world-vung-tau.fifo.workers.dev OUT --pt85 --only=bai_truoc_ride,ba_cu_traffic,ba_cu_no_traffic` two times. The pages are as in the measures of plan 0032 above: `?start=bai_truoc&ride`, and `?start=ba_cu&ride&look=data&time=17:00` with `traffic=some` and `traffic=off`.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, run 1 | 31.8 s | 38.9 s | 303 m | 165 ms / 539 ms | – | – | **533 ms** / 380 ms (415 ms) | 730 MB (1 918 MB) | FAIL (R18) |
| `ba_cu_traffic`, run 1 | 32.5 s | 54.0 s | 302 m | 186 ms / 653 ms | 218, 42.8 s, 2 789 ms, 60 | 6.5 % | **647 ms** / 366 ms (436 ms) | 789 MB (2 261 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, run 1 | 32.0 s | 54.1 s | 304 m | 168 ms / 667 ms | 240, 42.4 s, 9 ms, 0 | 0 % | **478 ms** / 362 ms (418 ms) | 773 MB (2 109 MB) | FAIL (R18) |
| `bai_truoc_ride`, run 2 | 30.9 s | 37.6 s | 300 m | 163 ms / 587 ms | – | – | **593 ms** / 396 ms (413 ms) | 671 MB (1 875 MB) | FAIL (R18) |
| `ba_cu_traffic`, run 2 | 31.3 s | 52.5 s | 301 m | 186 ms / 727 ms | 215, 42.5 s, 2 758 ms, 60 | 6.5 % | **619 ms** / 371 ms (436 ms) | 782 MB (2 246 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, run 2 | 31.8 s | 47.8 s | 303 m | 179 ms / 726 ms | 235, 43.3 s, 10 ms, 0 | 0 % | **698 ms** / 338 ms (429 ms) | 772 MB (2 091 MB) | FAIL (R18) |

R16 of plan 0031 (at most 1 000 MB) passes in the six pages: 671 MB to 789 MB. On Ba Cu the heaps were 785 MB to 846 MB on `ead2da5a` (above). The main pack is 98.1 MB (the page gets 101.0 MB before the first frame; 117.8 MB on `ead2da5a`), and the pack `people` is 17.9 MB (about 93 MB before the sets). The first frame comes 3 s to 5 s earlier on Ba Cu (34.9 s to 36.6 s on `ead2da5a`).

D11 on the web: run 1 passes at its limit, 5.4 frames each second with the traffic against 6.0 without it (90 %); run 2 passes, 5.4 against 5.6 (96 %). The traffic takes 6.5 % of the time of the frames on the main thread.

The frames of the pack `people` (D3 of plan 0033: one atlas for each level) are in the limit of R18 in the six pages: 338 ms to 396 ms. What is left: R18 fails in the six pages on the pack `models` (478 ms to 698 ms), as in all the measures of plan 0032 and on `bai_truoc_ride` of plan 0031 (487 ms to 560 ms on `ead2da5a`). This pack has the new files of World too.

## Plan 0033, R5: the measure again on the head of the branch (`1d49b91766d5`, `a309b2289c41`, and `9b14070f66b9`). No old Godot process (2026-12-14)

I deployed three builds of `feat/0033-new-world` after `16654b1ca4de` and ran PT-85 two times on each, as above. `1d49b91766d5` has the corrections of PT-96 and of `_off_line()`; `a309b2289c41` has the walker that measures my side only when I am in front of it (`_walk_along()` with a binary search); `9b14070f66b9` has the vehicle that goes along a curb to its lane (PT-92) and the deck of the jetty in pieces (PT-74). On the same day I ran `bai_truoc_ride` two times on the old build `16654b1ca4de` (`https://e492afe1-vung-tau.fifo.workers.dev`), to compare the computer of this day with that of 2026-12-13.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, `1d49b917`, run 1 | 32.3 s | 39.7 s | 304 m | 166 ms / 547 ms | – | – | **553 ms** / **497 ms** (416 ms) | 672 MB (1 856 MB) | FAIL (R18) |
| `ba_cu_traffic`, `1d49b917`, run 1 | 33.5 s | 56.3 s | 308 m | 185 ms / 831 ms | 221, 43.6 s, 2 906 ms, 60 | 6.7 % | **633 ms** / 375 ms (435 ms) | 784 MB (2 254 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, `1d49b917`, run 1 | 33.5 s | 57.1 s | 308 m | 172 ms / 758 ms | 246, 44.5 s, 10 ms, 0 | 0 % | **515 ms** / 265 ms (422 ms) | 755 MB (2 096 MB) | FAIL (R18) |
| `bai_truoc_ride`, `1d49b917`, run 2 | 31.9 s | 39.5 s | 304 m | 168 ms / 592 ms | – | – | **549 ms** / **596 ms** (418 ms) | 672 MB (1 871 MB) | FAIL (R18) |
| `ba_cu_traffic`, `1d49b917`, run 2 | 33.5 s | 50.8 s | 308 m | 194 ms / 810 ms | 218, 43.9 s, 2 857 ms, 60 | 6.5 % | **668 ms** / 352 ms (444 ms) | 785 MB (2 220 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, `1d49b917`, run 2 | 33.8 s | 49.7 s | 306 m | 181 ms / 775 ms | 224, 42.1 s, 9 ms, 0 | 0 % | **762 ms** / 341 ms (431 ms) | 774 MB (2 071 MB) | FAIL (R18) |
| `bai_truoc_ride`, `a309b228`, run 1 | 32.5 s | 39.9 s | 302 m | 166 ms / 646 ms | – | – | **652 ms** / **582 ms** (416 ms) | 672 MB (1 870 MB) | FAIL (R18) |
| `ba_cu_traffic`, `a309b228`, run 1 | 32.8 s | 56.1 s | 304 m | 191 ms / 693 ms | 221, 44.6 s, 2 925 ms, 60 | 6.6 % | **631 ms** / 351 ms (441 ms) | 811 MB (2 294 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, `a309b228`, run 1 | 32.6 s | 56.1 s | 308 m | 171 ms / 696 ms | 235, 42.5 s, 9 ms, 0 | 0 % | **502 ms** / 364 ms (421 ms) | 808 MB (2 141 MB) | FAIL (R18) |
| `bai_truoc_ride`, `a309b228`, run 2 | 31.8 s | 39.8 s | 306 m | 167 ms / 574 ms | – | – | **567 ms** / **428 ms** (417 ms) | 672 MB (1 866 MB) | FAIL (R18) |
| `ba_cu_traffic`, `a309b228`, run 2 | 32.5 s | 52.8 s | 305 m | 195 ms / 794 ms | 213, 43.5 s, 2 842 ms, 60 | 6.5 % | **672 ms** / 357 ms (445 ms) | 763 MB (2 200 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, `a309b228`, run 2 | 34.0 s | 57.7 s | 305 m | 172 ms / 861 ms | 231, 42.0 s, 10 ms, 0 | 0 % | **510 ms** / 355 ms (422 ms) | 773 MB (2 091 MB) | FAIL (R18) |
| `bai_truoc_ride`, `9b14070f`, run 1 | 31.0 s | 38.1 s | 302 m | 162 ms / 593 ms | – | – | **599 ms** / **588 ms** (412 ms) | 672 MB (1 860 MB) | FAIL (R18) |
| `ba_cu_traffic`, `9b14070f`, run 1 | 31.5 s | 47.5 s | 307 m | 183 ms / 670 ms | 225, 42.7 s, 2 671 ms, 60 | 6.3 % | **625 ms** / 369 ms (433 ms) | 789 MB (2 231 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, `9b14070f`, run 1 | 32.3 s | 54.0 s | 300 m | 170 ms / 700 ms | 238, 42.2 s, 10 ms, 0 | 0 % | **536 ms** / 347 ms (420 ms) | 772 MB (2 097 MB) | FAIL (R18) |
| `bai_truoc_ride`, `9b14070f`, run 2 | 30.8 s | 38.2 s | 306 m | 162 ms / 563 ms | – | – | **557 ms** / **546 ms** (412 ms) | 673 MB (1 864 MB) | FAIL (R18) |
| `ba_cu_traffic`, `9b14070f`, run 2 | 31.5 s | 52.1 s | 302 m | 184 ms / 712 ms | 219, 43.0 s, 2 761 ms, 60 | 6.4 % | **603 ms** / 338 ms (434 ms) | 803 MB (2 273 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, `9b14070f`, run 2 | 33.1 s | 54.6 s | 301 m | 170 ms / 727 ms | 229, 41.1 s, 10 ms, 0 | 0 % | **483 ms** / 349 ms (420 ms) | 772 MB (2 104 MB) | FAIL (R18) |
| `bai_truoc_ride`, `16654b1c`, run 1 | 32.3 s | 39.9 s | 301 m | 170 ms / 483 ms | – | – | **488 ms** / 412 ms (420 ms) | 672 MB (1 880 MB) | FAIL (R18) |
| `bai_truoc_ride`, `16654b1c`, run 2 | 31.9 s | 39.7 s | 301 m | 166 ms / 618 ms | – | – | **623 ms** / **434 ms** (416 ms) | 672 MB (1 854 MB) | FAIL (R18) |

To know if the head is slower than `16654b1ca4de` on Bãi Trước, I ran `bai_truoc_ride` three more times on each of the two builds, one build after the other (`--only=bai_truoc_ride`). With runs 1 and 2 above, these are five runs of each build on the same day:

| Build | The longest frame of the pack `models`, five runs | The longest frame of the pack `people`, five runs | The R18 limit | `people` above the limit |
|---|---|---|---|---|
| `16654b1ca4de` | 488, 623, 559, 444, 589 ms | 412, 434, 379, 395, 376 ms | 406 ms to 420 ms | 1 of 5 |
| `9b14070f66b9` | 599, 557, 503, 612, 560 ms | 588, 546, 329, 389, 380 ms | 411 ms to 413 ms | 2 of 5 |

The frames of the pack `models` are above the limit in all ten runs, on the two builds. The frames of the pack `people` are near the limit on the two builds: 376 ms to 434 ms on the old build, and 329 ms to 588 ms on the head. The two runs of 588 ms and 546 ms are the first two runs of the head, and the three runs after them are 329 ms to 389 ms. On `1d49b91766d5` and `a309b2289c41`, the four runs of `bai_truoc_ride` were above the limit too (428 ms to 596 ms). Thus on the builds after `16654b1ca4de`, the pack `people` was above the limit in 6 of 9 runs on Bãi Trước, and on `16654b1ca4de` in 1 of 7 runs (with the two runs of 2026-12-13). On Ba Cu it was in the limit in all the runs of all the builds. I cannot say if the cause is a change in the code or the computer: the last three runs of the head are in the limit.

R16 of plan 0031 (at most 1 000 MB) passes in all the pages of this section: 663 MB to 811 MB.

D11 on the web passes on `1d49b91766d5` (5.4 frames each second with the traffic against 5.8 without it, and 5.2 against 5.5) and on `9b14070f66b9` (5.5 against 5.9, and 5.4 against 5.9): 92 % to 95 %. On `a309b2289c41` it failed two times, at 88 % (5.2 against 5.9, and 5.1 against 5.8). The head has the same code of the walkers as `a309b2289c41`, and it passes. The traffic takes 6.3 % to 6.7 % of the time of the frames on the main thread in all the runs. I do not know the cause of the two failures.

What is left: R18 fails on the pack `models` in all the pages (483 ms to 625 ms on `9b14070f66b9`), as before plan 0033. The frames of the pack `people` are at the limit of R18 on Bãi Trước, and above it in more runs after `16654b1ca4de` than before. D11 on the web is near its limit (88 % to 95 % in this section).

## Plan 0034: the build of `main` with Godot 4.8, on Bãi Trước and on Ba Cu with `look=data` (34512bd5e216). No old Godot process (2026-12-19)

The build of `main` at `34512bd5e216`: the merge `82f797e6` of plan 0034 (Godot 4.8, with the correction of report 0034, D-0034-01), and the status of the plan. I deployed it to the Worker, `https://vung-tau.fifo.workers.dev` (`BRANCH=main tools/web/deploy.sh` in a worktree at the head of `main`), and ran `node tools/web/check.js https://vung-tau.fifo.workers.dev OUT --pt85 --only=bai_truoc_ride,ba_cu_traffic,ba_cu_no_traffic` one time. The pages are as above.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, run 1 | 33.4 s | 41.7 s | 304 m | 190 ms / 665 ms | – | – | **659 ms** / **515 ms** (440 ms) | 932 MB (2 038 MB) | FAIL (R18; the line of the times) |
| `ba_cu_traffic`, run 1 | 34.4 s | 62.1 s | 302 m | 216 ms / 754 ms | 206, 45.6 s, 3 057 ms, 60 | 6.7 % | **742 ms** / 265 ms (466 ms) | 748 MB (2 168 MB) | FAIL (R18; the line of the times) |
| `ba_cu_no_traffic`, run 1 | 33.2 s | 59.0 s | 302 m | 202 ms / 852 ms | 216, 45.0 s, 10 ms, 0 | 0 % | **606 ms** / 404 ms (452 ms) | 746 MB (2 088 MB) | FAIL (R18; the line of the times) |

- **The console.** The check "no script error or engine error in the console" passes on the three pages. Each console has 52 warnings "invalid UID ... using text path instead" for the files of the people of World (`sitter_1.far.glb` and the other files of the pack `people`). The same 52 warnings were in all the runs of PT-85 of plan 0034 on 2026-12-15, with 4.7.2 and with 4.8. The pages of Ba Cu also have the occlusion warning of the web engine (AGENTS.md section 5).
- **The line of the times** fails on the three pages (two checks on each page). The build of `main` shows that line only with `?times` (plan 0031, D11), and `tools/web/pt85.js` removes the query of the address that it gets. Thus the two checks are only for a build of a branch. A correction (2026-12-19): also the game did not read `times` from the address, so the build of `main` did not show the line with `?times` (the next section).
- **R16** passes on the three pages: 746 MB to 932 MB. On Bãi Trước the memory of the engine was 495 MB and the JavaScript heap 437 MB at the end (report 0034, D-0034-03: the JavaScript heap depends on when the garbage collector ran).
- **D11** passes: 4.6 frames each second with the traffic against 5.0 with no traffic (92 %). The traffic takes 6.7 % of the time of the frames on the main thread.
- **R18** fails on the pack `models` on the three pages (606 ms to 742 ms), as in all the measures of plans 0032 to 0034, and on the pack `people` on Bãi Trước (515 ms against a limit of 440 ms).

## Report 0034, audit 2: the build of `main` with `times` in the addresses of PT-85 (8b647e8cfddc). No old Godot process (2026-12-19)

The build of `main` at `8b647e8cfddc`: the merge `8b647e8c` of `fix/0034-report-2`. `tools/web/pt85.js` now adds `times` to the address of each page, and the game reads `times` from the address. I deployed it to the Worker, `https://vung-tau.fifo.workers.dev` (`BRANCH=main tools/web/deploy.sh` in a worktree at the head of `main`), and ran `node tools/web/check.js https://vung-tau.fifo.workers.dev OUT --pt85 --only=bai_truoc_ride,ba_cu_traffic,ba_cu_no_traffic` one time.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, run 1 | 37.4 s | 47.7 s | 303 m | 241 ms / 794 ms | – | – | **587 ms** / **799 ms** (491 ms) | 935 MB (2 039 MB) | FAIL (R18) |
| `ba_cu_traffic`, run 1 | 37.5 s | 78.4 s | 301 m | 280 ms / 1 054 ms | 197, 50.1 s, 3 860 ms, 60 | 7.7 % | **957 ms** / 509 ms (530 ms) | 748 MB (2 189 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, run 1 | 40.2 s | 84.2 s | 307 m | 262 ms / 1 040 ms | 204, 50.7 s, 10 ms, 0 | 0 % | **638 ms** / **585 ms** (512 ms) | 939 MB (2 264 MB) | FAIL (R18) |

- **The line of the times.** Its two checks pass on the three pages. The lines:
  - `bai_truoc_ride`: "100.8 MB · first frame 32.5 s · ride 46.1 s · 4 fps · page 655 MB · longest frame 432 ms".
  - `ba_cu_traffic`: "100.8 MB · first frame 32.2 s · ride 78.0 s · 4 fps · page 864 MB · longest frame 920 ms · traffic 4 % · 4 fps without it".
  - `ba_cu_no_traffic`: "100.8 MB · first frame 35.0 s · ride 83.6 s · 4 fps · page 779 MB · longest frame 616 ms · traffic 0 % · 4 fps without it".
- **The correction in the game.** A change of `pt85.js` alone did not make the two checks pass. `GameState.args_of_query()` did not know the key `times`, so `?times` gave no argument, and the build of `main` did not show the line also with `?times`. On the build `34512bd5e216`, `?start=hem&times` gave an empty line after "can move". Now the key gives `--times` (`tests/unit/test_web_args.gd`). Thus I deployed the build of `main` again.
- **The console.** The check "no script error or engine error in the console" passes on the three pages. Each console has the 52 warnings "invalid UID ... using text path instead" for the files of the pack `people`, as before. The pages of Ba Cu also have the occlusion warning of the web engine.
- **R16** passes on the three pages: 748 MB to 939 MB. On Ba Cu with no traffic, 939 MB (the engine 495 MB and the JavaScript heap 444 MB) is the highest value of R16 until now (report 0034, D-0034-03: 938 MB).
- **D11** passes: 3.6 frames each second with the traffic against 3.8 with no traffic (95 %). The traffic takes 7.7 % of the time of the frames on the main thread.
- **R18** fails on the pack `models` on the three pages (587 ms to 957 ms), as in all the measures of plans 0032 to 0034. It also fails on the pack `people` on Bãi Trước (799 ms against 491 ms) and on Ba Cu with no traffic (585 ms against 512 ms).
- **The times of the start** are later than in the rows of `34512bd5e216`: the first frame by 3 s to 7 s, and "can move" by 6 s to 25 s. The two builds differ only in the record of a miss of PT-37 (one number in each change of a chunk) and in the key `times`. The line of the times shows only after "can move", so it does not change these times. The times of the workspace change from one measure to the next (plan 0031, item 1: by about 10 s). With one run, I cannot give a cause.

## Plan 0035: the new World (`82a4a77`) on the web, on Bãi Trước and on Ba Cu with `look=data` (6089e14407a1). No old Godot process (2026-12-20)

The build of the branch `feat/0035-world-plan-0022` at `6089e14407a1`: the lock at World `82a4a77` (plan 0035), with the new files of the 26 members of the sets `people` and `riders`. I deployed it to its preview URL, `https://feat-0035-world-plan-0022-vung-tau.fifo.workers.dev` (`BRANCH=feat/0035-world-plan-0022 tools/web/deploy.sh` in a worktree at the head of the branch), and ran `node tools/web/check.js https://feat-0035-world-plan-0022-vung-tau.fifo.workers.dev OUT --pt85 --only=bai_truoc_ride,ba_cu_traffic,ba_cu_no_traffic` one time.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, run 1 | 33.8 s | 41.4 s | 306 m | 181 ms / 666 ms | – | – | **671 ms** / 411 ms (431 ms) | 932 MB (2 041 MB) | FAIL (R18) |
| `ba_cu_traffic`, run 1 | 33.8 s | 58.5 s | 301 m | 188 ms / 746 ms | 222, 44.6 s, 2 997 ms, 60 | 6.7 % | **659 ms** / 320 ms (438 ms) | 748 MB (2 188 MB) | FAIL (R18) |
| `ba_cu_no_traffic`, run 1 | 32.1 s | 53.6 s | 308 m | 172 ms / 776 ms | 229, 41.5 s, 8 ms, 0 | 0 % | **503 ms** / 353 ms (422 ms) | 924 MB (2 242 MB) | FAIL (R18) |

- **The line of the times.** Its two checks pass on the three pages. The lines:
  - `bai_truoc_ride`: "100.8 MB · first frame 29.7 s · ride 39.8 s · 5 fps · page 615 MB · longest frame 259 ms".
  - `ba_cu_traffic`: "100.8 MB · first frame 29.7 s · ride 58.0 s · 3 fps · page 858 MB · longest frame 657 ms · traffic 3 % · 4 fps without it".
  - `ba_cu_no_traffic`: "100.8 MB · first frame 28.5 s · ride 53.2 s · 4 fps · page 681 MB · longest frame 493 ms · traffic 0 % · 5 fps without it".
- **The console.** The check "no script error or engine error in the console" passes on the three pages. Each console has the 52 warnings "invalid UID ... using text path instead" for the files of the pack `people`, as before. The pages of Ba Cu also have the occlusion warning of the web engine.
- **R16** passes on the three pages: 748 MB to 932 MB. On Bãi Trước the memory of the engine was 495 MB and the JavaScript heap 437 MB at the end. The highest value of R16 until now stays 939 MB (`8b647e8cfddc`).
- **D11** passes: 5.3 frames each second with the traffic against 5.8 with no traffic (91 %). The traffic takes 6.7 % of the time of the frames on the main thread.
- **R18** fails on the pack `models` on the three pages (503 ms to 671 ms), as in all the measures of plans 0032 to 0034. The pack `people` passes on the three pages (320 ms to 411 ms). On `8b647e8cfddc` it failed on two pages (799 ms and 585 ms). The new files make the pack `people` 5 kB smaller (17 948 644 bytes against 17 953 956). With one run, I cannot give a cause.
- **The times of the start** are earlier than in the rows of `8b647e8cfddc`: the first frame by 4 s to 8 s, and "can move" by 6 s to 31 s. The times of the workspace change from one measure to the next (plan 0031, item 1: by about 10 s).

## Report 0035, audit 2: the build of `main` at `7b9029dff968` (the corrections of D-0035-03 and D-0035-04) on Ba Cu, against `09a14d9169ff`. No old Godot process (2026-12-21)

The build of `main` at `7b9029dff968`: the merge `7b9029df` of `fix/0035-report-2`. Before the deploy, the Worker had the build `09a14d9169ff` (the status of plan 0035 after its merge). The section of plan 0035 above has no rows of this build, thus I ran PT-85 on it one time before the deploy. Then I deployed the build of `main` to the Worker, `https://vung-tau.fifo.workers.dev` (`BRANCH=main tools/web/deploy.sh` in a worktree at the head of `main`), and ran `node tools/web/check.js https://vung-tau.fifo.workers.dev OUT --pt85 --only=ba_cu_traffic,ba_cu_no_traffic` two times: in run 1 the page with the traffic got no pack (below).

| Build, page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `09a14d9169ff`, `ba_cu_traffic`, run 1 | 34.5 s | 61.1 s | 302 m | 222 ms / 896 ms | 201, 45.4 s, 3 054 ms, 60 | 6.7 % | **789 ms** / 353 ms (472 ms) | 765 MB (2 197 MB) | FAIL (R18) |
| `09a14d9169ff`, `ba_cu_no_traffic`, run 1 | 34.5 s | 64.5 s | 308 m | 198 ms / 769 ms | 219, 45.3 s, 10 ms, 0 | 0 % | 337 ms / 263 ms (448 ms) | 938 MB (2 249 MB) | PASS |
| `7b9029dff968`, `ba_cu_traffic`, run 1 | 36.2 s | 64.9 s | 304 m | 201 ms / 794 ms | 211, 44.1 s, 3 169 ms, 60 | 7.2 % | no pack in the ride (451 ms) | 650 MB (1 620 MB) | PASS (no pack) |
| `7b9029dff968`, `ba_cu_no_traffic`, run 1 | 97.8 s | 124.4 s | 304 m | 202 ms / 759 ms | 217, 45.5 s, 10 ms, 0 | 0 % | 260 ms / 309 ms (452 ms) | 747 MB (2 066 MB) | PASS |
| `7b9029dff968`, `ba_cu_traffic`, run 2 | 62.0 s | 88.3 s | 308 m | 210 ms / 832 ms | 205, 44.0 s, 3 274 ms, 60 | 7.4 % | **825 ms** / **529 ms** (460 ms) | 800 MB (2 243 MB) | FAIL (R18) |
| `7b9029dff968`, `ba_cu_no_traffic`, run 2 | 34.7 s | 61.6 s | 308 m | 213 ms / 886 ms | 213, 46.1 s, 10 ms, 0 | 0 % | **643 ms** / 370 ms (463 ms) | 938 MB (2 277 MB) | FAIL (R18) |

- **The line of the times.** Its two checks pass on the six pages. The lines:
  - `09a14d9169ff`, with the traffic: "100.8 MB · first frame 30.2 s · ride 60.6 s · 4 fps · page 779 MB · longest frame 769 ms · traffic 3 % · 4 fps without it"; with no traffic: "100.8 MB · first frame 30.0 s · ride 64.3 s · 3 fps · page 779 MB · longest frame 523 ms · traffic 0 % · 4 fps without it".
  - `7b9029dff968`, run 1, with the traffic: "100.8 MB · first frame 32.8 s · ride 64.3 s · 3 fps · page 656 MB · longest frame 794 ms · traffic 3 % · 4 fps without it"; with no traffic: "100.8 MB · first frame 93.1 s · ride 124.0 s · 3 fps · page 856 MB · longest frame 525 ms · traffic 0 % · 5 fps without it".
  - `7b9029dff968`, run 2, with the traffic: "100.8 MB · first frame 58.1 s · ride 87.9 s · 2 fps · page 856 MB · longest frame 832 ms · traffic 3 % · 5 fps without it"; with no traffic: "100.8 MB · first frame 30.5 s · ride 61.3 s · 4 fps · page 855 MB · longest frame 672 ms · traffic 0 % · 4 fps without it".
- **The console.** The check "no script error or engine error in the console" passes on the six pages. Each page that got the pack `people` has the 52 warnings "invalid UID ... using text path instead", as before. Each page has the occlusion warning of the web engine.
- **No pack in run 1 with the traffic.** The page downloaded only the 100.8 MB of the start (the other pages 230.6 MB), and the game gave no time of a pack. Thus the R18 check of this page had nothing to measure, and its R16 (650 MB) has no pack in it. The network to the Worker was slow at that time: on the next page, the download of the engine (`index.wasm`) ended at 82.7 s (on the other pages at 18.8 s to 21.8 s, and at 47.3 s on the page with the traffic of run 2). After run 1, a download of the part of the pack `people` (17 948 644 bytes) with `curl` took 38 s, and a part of 40 MB of the pack `models` 1.2 s. PT-85 does not write the state of a pack on the page, thus with one run I cannot say whether the page did not ask for the packs or did not get them in time. In run 2 the two pages got the two packs.
- **R16** passes on all pages: 747 MB to 938 MB with the two packs. With the traffic: 765 MB on `09a14d9169ff`, 800 MB on `7b9029dff968` (run 2). With no traffic: 938 MB on `09a14d9169ff`, 747 MB and 938 MB on `7b9029dff968`. The highest value of R16 until now stays 939 MB (`8b647e8cfddc`).
- **R18** fails on the pack `models` with the traffic on the two builds: 789 ms on `09a14d9169ff`, 825 ms on `7b9029dff968` (run 2). With no traffic, it passes on `09a14d9169ff` (337 ms) and on run 1 of `7b9029dff968` (260 ms), and fails on run 2 (643 ms). The pack `people` fails one time: 529 ms with the traffic on run 2 of `7b9029dff968` (limit 460 ms); on the other pages it passes (263 ms to 370 ms).
- **R19** (no frame after "can move" longer than the limit of R18) fails on all pages, as in all the measures since plan 0031: the longest frame is 759 ms to 896 ms against limits of 448 ms to 472 ms. On `09a14d9169ff`: 896 ms (limit 472 ms) with the traffic and 769 ms (448 ms) with no traffic. On `7b9029dff968`: 794 ms (451 ms) and 832 ms (460 ms) with the traffic, 759 ms (452 ms) and 886 ms (463 ms) with no traffic.
- **D11.** The traffic takes 6.7 % of the time of the frames on the main thread on `09a14d9169ff`, and 7.2 % and 7.4 % on `7b9029dff968`. The frames each second with the traffic against no traffic (the median frames): on `09a14d9169ff` 4.5 against 5.0 (89 %, FAIL: the limit is 90 %); on `7b9029dff968` 5.0 against 4.9, and 4.8 against 4.7 (PASS). The median frames of the two builds are almost the same (198 ms to 222 ms). The change of `TrafficView` makes the part "show" smaller in PT-94 (plan 0032, section 9), but on the web the traffic takes 15 ms to 16 ms in each frame on the two builds (3 054 ms in 201 frames, 3 169 ms in 211 frames, and 3 274 ms in 205 frames). Thus the difference of D11 between the two builds is in the change from one run to the next, not in the build.

## Report 0035, audit 3: the build of `fix/0035-report-3` at `4ff74fe7` (Ba Cu with 12 m of asphalt, and the state of the packs in PT-85). No old Godot process (2026-12-22)

I deployed the branch to its preview address, `https://fix-0035-report-3-vung-tau.fifo.workers.dev`, and ran `node tools/web/check.js https://fix-0035-report-3-vung-tau.fifo.workers.dev OUT --pt85 --only=ba_cu_traffic,ba_cu_no_traffic` one time. The commits after `4ff74fe7` on the branch change documents only.

| Build, page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `4ff74fe7`, `ba_cu_traffic` | 37.1 s | 62.8 s | 304 m | 265 ms / 879 ms | 203, 52.1 s, 3 656 ms, 60 | 7.0 % | **878 ms** / **521 ms** (515 ms) | 801 MB (2 188 MB) | FAIL (R18) |
| `4ff74fe7`, `ba_cu_no_traffic` | 36.0 s | 58.4 s | 300 m | 256 ms / 791 ms | 190, 47.5 s, 8 ms, 0 | 0 % | **781 ms** / 493 ms (506 ms) | 936 MB (2 211 MB) | FAIL (R18) |

**The packs.** The two pages must get `models` and `people`, and they got both. PT-85 did not wait at the end (0 s).

| Page | Pack | At the first frame | When the player can move | At the end of the ride |
|---|---|---|---|---|
| `ba_cu_traffic` | `models` | in download (asked for at 29.9 s, 2.1 MB of 127.1 MB) | in download (97.7 MB) | loaded (downloaded at 71.4 s, loaded at 71.5 s) |
| `ba_cu_traffic` | `people` | not asked for | not asked for | loaded (asked for at 100.7 s, downloaded at 105.2 s, loaded at 105.3 s) |
| `ba_cu_no_traffic` | `models` | in download (asked for at 29.0 s, 4.2 MB of 127.1 MB) | in download (82.1 MB) | loaded (downloaded at 68.9 s, loaded at 69.1 s) |
| `ba_cu_no_traffic` | `people` | not asked for | not asked for | loaded (asked for at 92.2 s, downloaded at 96.8 s, loaded at 96.8 s) |

- **R16** passes: 801 MB with the traffic and 936 MB with no traffic (800 MB and 938 MB on `7b9029dff968`).
- **R18** fails on the pack `models` on the two pages (878 ms and 781 ms), and on the pack `people` with the traffic (521 ms, the limit 515 ms). It fails also on the build of `main` (825 ms, 529 ms, and 643 ms on `7b9029dff968`).
- **R19** fails: the longest frame after "can move" is 879 ms and 791 ms, as on the builds of `main` (759 ms to 896 ms).
- **D11** passes: the traffic takes 7.0 % of the time of the frames, and the frames each second are 3.8 with the traffic and 3.9 without it (97 %).
- **The console.** No script error and no engine error on the two pages.

## Report 0035, audit 4: the build of `fix/0032-street-lines` with `look=data` as the default (the new lines of the streets). No old Godot process (2026-12-22)

I deployed the branch to its preview address, `https://fix-0032-street-lines-vung-tau.fifo.workers.dev`, three times: `c86791ec62f4`, `5b1bfefc92b8` with one correction of the start (below), and `0a711464999f` with one correction of the captions of the traffic (plan 0032, section 9). The commits after `0a711464` change documents only.

**The two looks as a computer** (`check.js URL/?start=ba_cu&look=old` and `look=data`, 1280 × 720, no limit on the network, two runs each; Bãi Trước one run each):

| Start, look | Build | First frame | Can move | The heap of the engine | JavaScript heap at the end | Draw calls, triangles (the most) |
|---|---|---|---|---|---|---|
| Ba Cu, `old` | `c86791ec` | 18.9 s, 18.1 s | 20.6 s, 20.3 s | 412 MB | 364 MB, 364 MB | 257, 129 685 (259, 167 489) |
| Ba Cu, `data` | `c86791ec` | 19.6 s, 19.8 s | **72.2 s, 73.6 s** | 495 MB | 238 MB, 238 MB | 383, 224 015 (395, 263 907) |
| Ba Cu, `data` | `5b1bfefc` | 23.9 s, 24.6 s | **47.8 s, 48.7 s** | 495 MB | 358 MB, 238 MB | 387, 225 936 (395, 263 907) |
| Bãi Trước, `old` | `c86791ec` | 19.3 s | 25.8 s | 495 MB | 436 MB | 237, 173 856 (245, 183 362) |
| Bãi Trước, `data` | `c86791ec` | 22.0 s | 28.8 s | 495 MB | 425 MB | 244, 177 501 (258, 188 886) |

**The two looks as a phone on Ba Cu** (`--measure --sizes=720x1280 --mbps=25`, the processor four times slower, one run each; the targets are D10 of plan 0031):

| Look, cache | Build | First frame (at most 20 s) | Can move (at most 40 s, 15 s with the cache) | The page when the player can move |
|---|---|---|---|---|
| `old`, empty | `c86791ec` | 86.5 s | 113.9 s | 1 299 MB |
| `old`, with the cache | `c86791ec` | 43.0 s | 68.5 s | 1 267 MB |
| `data`, empty | `c86791ec` | 94.4 s | **283.4 s** | 1 936 MB |
| `data`, with the cache | `c86791ec` | 50.9 s | **237.3 s** | 1 917 MB |
| `data`, empty | `5b1bfefc` | 106.4 s | **231.0 s** | 1 536 MB |
| `data`, with the cache | `5b1bfefc` | 62.3 s | **196.0 s** | 1 661 MB |

- **The draw calls and the triangles** stay under the budgets (600 and 300 000).
- **The targets of D10 fail** with the two looks, as in the measures before in this workspace, which has no graphics card. With `look=data` the time until the player can move on Ba Cu is much longer than with `look=old`. On Bãi Trước it is almost the same.
- **The cause.** The start waits for the houses of the data near the player. On the phone measure one house takes about 0.2 s. Also, the houses had only 100 ms of each frame of the start, but the other parts of the start have the time of the last frame (plan 0031, D12). A frame of 600 ms gave the houses 100 ms. In `5b1bfefc` the houses take the time that the other parts leave in the frame (`VungTau.lots_budget_ms()`, `tests/unit/test_start_budget.gd`). The build of audit 3 (`4ff74fe7`) has the same cause: 93.7 s until the player can move on Ba Cu with `look=data`.
- **The workspace was slower in the measures of `5b1bfefc`.** All the parts of the start took about 20 % more time, also the parts before the correction. Thus the first frame is later there.

**PT-85** (`node tools/web/check.js URL OUT --pt85 --only=ba_cu_traffic,ba_cu_no_traffic`), two times on the first two builds, and one time on the last build:

| Build, page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | The traffic in the time of the frames (D11: at most 10 %) | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end of the ride (page) | Result |
|---|---|---|---|---|---|---|---|---|---|
| `c86791ec`, `ba_cu_traffic`, run 1 | 39.5 s | 92.0 s | 304 m | 290 ms / 1 040 ms | 172, 45.5 s, 4 137 ms, 60 | 9.1 % | **1 056 ms** / 532 ms (540 ms) | 801 MB (2 252 MB) | FAIL (R18) |
| `c86791ec`, `ba_cu_no_traffic`, run 1 | 37.4 s | 76.9 s | 303 m | 250 ms / 722 ms | 191, 47.2 s, 8 ms, 0 | 0 % | 390 ms / **590 ms** (500 ms) | 764 MB (2 076 MB) | FAIL (R18) |
| `c86791ec`, `ba_cu_traffic`, run 2 | 35.3 s | 59.0 s | 305 m | 263 ms / 846 ms | 183, 45.7 s, 3 425 ms, 60 | 7.5 % | **840 ms** / **531 ms** (513 ms) | 766 MB (2 160 MB) | FAIL (R18) |
| `c86791ec`, `ba_cu_no_traffic`, run 2 | 37.6 s | 62.6 s | 300 m | 257 ms / 707 ms | 201, 50.2 s, 9 ms, 0 | 0 % | 364 ms / **550 ms** (507 ms) | 746 MB (2 061 MB) | FAIL (R18) |
| `5b1bfefc`, `ba_cu_traffic`, run 1 | 40.1 s | 69.6 s | 308 m | 373 ms / 1 114 ms | 195, 52.0 s, 5 576 ms, 60 | **10.7 %** | **1 245 ms** / **930 ms** (623 ms) | 750 MB (2 194 MB) | FAIL (R18, D11) |
| `5b1bfefc`, `ba_cu_no_traffic`, run 1 | 43.1 s | 74.1 s | 304 m | 344 ms / 890 ms | 174, 46.3 s, 10 ms, 0 | 0 % | **898 ms** / **724 ms** (594 ms) | 935 MB (2 230 MB) | FAIL (R18) |
| `5b1bfefc`, `ba_cu_traffic`, run 2 | 45.4 s | 76.4 s | 303 m | 360 ms / 1 323 ms | 171, 45.6 s, 5 017 ms, 60 | **11.0 %** | **1 275 ms** / **717 ms** (610 ms) | 749 MB (2 161 MB) | FAIL (R18, D11) |
| `5b1bfefc`, `ba_cu_no_traffic`, run 2 | 38.2 s | 64.9 s | 304 m | 337 ms / 862 ms | 184, 49.0 s, 10 ms, 0 | 0 % | **851 ms** / **626 ms** (587 ms) | 922 MB (2 256 MB) | FAIL (R18) |
| `0a711464`, `ba_cu_traffic` | 43.9 s | 70.3 s | 308 m | 345 ms / 1 283 ms | 173, 46.0 s, 5 122 ms, 60 | **11.1 %** | **1 384 ms** / **630 ms** (595 ms) | 749 MB (2 161 MB) | FAIL (R18, D11) |
| `0a711464`, `ba_cu_no_traffic` | 41.1 s | 68.6 s | 301 m | 313 ms / 928 ms | 187, 49.2 s, 12 ms, 0 | 0 % | **926 ms** / **624 ms** (563 ms) | 935 MB (2 272 MB) | FAIL (R18) |

**D11 fails on `5b1bfefc` and on `0a711464`.** There are two causes. The traffic takes more time: after the build of audit 3 (`4ff74fe7`), D-0035-07 and the decisions Q9 and Q14 changed the rules of the traffic. PT-94 run 1 has 1.31 ms to 1.46 ms now, and 1.12 ms to 1.28 ms on `main` before part A. Also, the speed of the workspace changed: the same fixed loop took 1.3 s to 2.3 s with nothing else in the workspace. To divide the two causes, I ran the page `ba_cu_traffic` on `4ff74fe7` (before D-0035-07) and on `5b1bfefc` in turns, three times each. I did not measure the build of `main` after part A on the web.

| Pair | `4ff74fe7`: ms of the traffic in a frame, share, can move | `5b1bfefc`: ms of the traffic in a frame, share, can move |
|---|---|---|
| 1 | 25.3 ms, 9.5 %, 89.7 s | 24.1 ms, 9.1 %, 67.3 s |
| 2 | 24.4 ms, 9.2 %, 86.6 s | 27.7 ms, **10.4 %**, 70.1 s |
| 3 | 25.5 ms, 9.6 %, 94.6 s | 28.4 ms, **10.7 %**, 69.0 s |

The mean is 25.1 ms on `4ff74fe7` and 26.7 ms on `5b1bfefc` (+7 %). In the pairs 2 and 3 the fixed loop was slower before the page of `5b1bfefc` (2.15 s) than before the page of `4ff74fe7` (1.61 s and 1.72 s), so a part of the 7 % can be the workspace. In audit 3, `4ff74fe7` had 18.0 ms and 7.0 % in this workspace. The traffic is thus at the limit of D11 when the workspace is slow, and it has less room than before. The limit does not change.

- **R16** passes on all pages: 746 MB to 935 MB (limit 1 000 MB).
- **R18** and **R19** fail on all pages, as on the builds of `main`. The longest frame after "can move" is 707 ms to 1 323 ms (879 ms and 791 ms in the audit before).
- **The frames each second with the traffic** against no traffic: 3.4 against 4.0 (85 %, FAIL: the limit is 90 %) and 3.8 against 3.9 (PASS) on `c86791ec`; 2.7 against 2.9 and 2.8 against 3.0 (PASS) on `5b1bfefc`; 2.9 against 3.2 (PASS) on `0a711464`.
- **The packs.** All pages got `models` and `people`. PT-85 did not wait at the end (0 s).
- **The console.** No script error and no engine error on the pages.
- **A hole in the pictures of the phone.** At the start on Ba Cu, 1 m in front of the eye, a strip of ground of about 0.1 m shows through the asphalt, with the two looks. Its edges are vertical on the screen. It is not in the game on a computer (the same place, size, and hour). The builds before have a hole of the same form at the same place in the white line across the road. I think that the software renderer of the browser in the workspace makes it in a triangle that goes behind the eye. I did not prove it. It needs a look on a real phone.

## Report 0035, audit 5: the build of `fix/0032-street-lines` at `4b55b0d8` (the start on Ba Cu, and the traffic). No old Godot process (2026-12-23)

I deployed the branch to its preview address, `https://fix-0032-street-lines-vung-tau.fifo.workers.dev`. The commits after `4b55b0d8` change documents only. A fixed loop took 1.0 s to 1.2 s before each measure (1.3 s to 2.3 s in the measures of audit 4), so the workspace was faster than on 2026-12-22.

**The two looks as a computer on Ba Cu** (`check.js URL/?start=ba_cu&look=old` and `look=data`, 1280 × 720, no limit on the network). I ran the two looks in turns, three pairs, and then two more pairs because of pair 1:

| Pair | `old`: first frame, can move | `data`: first frame, can move | `data` is later by |
|---|---|---|---|
| 1 | 21.0 s, 22.3 s | 23.1 s, 28.7 s | **6.4 s** |
| 2 | 19.9 s, 21.6 s | 22.2 s, 23.8 s | 2.2 s |
| 3 | 18.8 s, 20.8 s | 20.2 s, 23.7 s | 2.9 s |
| 4 | 23.1 s, 26.3 s | 22.6 s, 28.1 s | 1.8 s |
| 5 | 26.0 s, 28.2 s | 22.4 s, 30.0 s | 1.8 s |

The goal (D-0035-13) is at most 5 s later. The mean is 3.0 s, and pair 1 is over the goal. Before audit 5, `data` was 27 s to 28 s later (47.8 s and 48.7 s against 20.6 s and 20.3 s). The engine has a heap of 412 MB with the two looks (495 MB with `data` before). The most draw calls and triangles with `data`: 371 and 244 162.

**The two looks as a phone on Ba Cu** (720 × 1280, 25 Mbit/s, the processor four times slower, an empty cache, in turns). To save time, the last five measures did not wait for the packs:

| Pair | `old`: first frame, can move | `data`: first frame, can move | `data` is later by | The longest frame in the 25 s after "can move": `old`, `data` |
|---|---|---|---|---|
| 1 | 86.6 s, 113.7 s | 84.0 s, 113.0 s | −0.6 % | 1 002 ms, 1 204 ms |
| 2 | 80.2 s, 103.2 s | 81.3 s, 110.4 s | 7.0 % | 851 ms, 1 288 ms |
| 3 | 84.0 s, 110.4 s | 85.9 s, 117.3 s | 6.3 % | 898 ms, 1 598 ms |

The goal (at most 20 % later) holds in each pair. Before audit 5, `data` had 283.4 s and 231.0 s, and `old` had 113.9 s.

**PT-85 with the traffic** (`check.js URL OUT --pt85 --only=ba_cu_traffic`), three times:

| Run | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | The nearest place in the view with only its boxes | Result |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 37.5 s | 47.8 s | 308 m | 307 ms / 841 ms | 206, 53.3 s, 2 257 ms, 60 | 4.2 % | **840 ms** / 552 ms (557 ms) | 746 MB (2 060 MB) | 534, 289 975 | 161 m | FAIL (R18) |
| 2 | 37.5 s | 46.6 s | 301 m | 249 ms / 745 ms | 190, 46.5 s, 1 724 ms, 60 | 3.7 % | **731 ms** / **764 ms** (499 ms) | 745 MB (2 064 MB) | 538, 295 354 | 163 m | FAIL (R18) |
| 3 | 38.3 s | 47.8 s | 305 m | 281 ms / 847 ms | 195, 50.6 s, 1 973 ms, 60 | 3.9 % | **854 ms** / 494 ms (531 ms) | 746 MB (2 046 MB) | 535, 297 608 | 160 m | FAIL (R18) |

- **D11 passes** in the three runs. Before audit 5 it was 7.5 % to 11.1 %. The traffic takes 9.1 ms to 11.0 ms in a frame, against 24.1 ms to 28.4 ms on `5b1bfefc`. A part of the difference is the faster workspace: with no window, the same steps of the traffic took 30 % less time after the correction (plan 0032, section 9).
- **"Can move" with the traffic** comes at 46.6 s to 47.8 s, against 59.0 s to 92.0 s in audit 4.
- **The longest frame after "can move"** is 745 ms to 847 ms (846 ms to 1 323 ms with the traffic in audit 4). R18 and R19 are still out of reach on the web (plan 0031).
- **The houses in front of a rider (a new check).** On the 300 m of the ride, each place in the view that had only its boxes was at least 160 m away.
- **The triangles.** The most in the ride is 297 608, near the limit of 300 000. A vehicle on Low has 2 902 triangles now, 1 880 before (D-0035-12).
- **R16** passes. **The console** has no script error.
- **The strip of ground** (audit 4) is still in the pictures of the phone at the start on Ba Cu, with the two looks. The pictures of a computer do not have it. It needs a look on a real phone.

## Report 0035, audit 5: the build of `main` at `d47cd2b0e183` (the merge of `fix/0032-street-lines`). No old Godot process (2026-12-23)

CI on `main` was green first (Test 51441591817, 18 of 18 jobs). Then I deployed `main` to the Worker, `https://vung-tau.fifo.workers.dev`, and ran `node tools/web/check.js https://vung-tau.fifo.workers.dev OUT --pt85` one time, and the page `bai_truoc_ride` two more times.

**What is worse than before.** On Bãi Trước, one frame just after "can move" takes 1 244 ms to 1 394 ms (587 ms on `8b647e8c`, 671 ms on `6089e144`). The pack `models` is still in download in that frame, so the pack is not the cause. With `traffic=off` the same frame takes 452 ms, and with the traffic 1 554 ms: the first frames of the traffic are the cause (D-0035-19, corrected in step 1 of plan 0036: see the next section).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride`, run 1 | 35.1 s | 45.3 s | 301 m | 226 ms / 1 375 ms | 227, 48.0 s, 906 ms, 21 | 1.9 % | **1 394 ms** / 450 ms (476 ms) | 921 MB (2 115 MB) | 417, 281 648 | FAIL (R18) |
| `bai_truoc_ride`, run 2 | 33.9 s | 43.7 s | 305 m | 210 ms / 1 232 ms | 239, 48.7 s, 839 ms, 21 | 1.7 % | **1 244 ms** / 374 ms (460 ms) | 920 MB (2 101 MB) | 409, 282 521 | FAIL (R18) |
| `bai_truoc_ride`, run 3 | 34.6 s | 44.2 s | 304 m | 219 ms / 1 243 ms | 231, 48.1 s, 837 ms, 21 | 1.7 % | **1 252 ms** / 374 ms (469 ms) | 920 MB (2 109 MB) | 409, 282 521 | FAIL (R18) |
| `hem` | 33.9 s | 40.3 s | – | 205 ms / 731 ms | – | – | **723 ms** / 295 ms (455 ms) | 832 MB (1 986 MB) | 406, 270 204 | FAIL (R18) |
| `ba_cu_traffic` | 35.2 s | 43.1 s | 304 m | 218 ms / 692 ms | 203, 45.3 s, 1 503 ms, 60 | 3.3 % | **689 ms** / 424 ms (468 ms) | 745 MB (2 047 MB) | 536, 292 332 | FAIL (R18) |
| `ba_cu_no_traffic` | 35.0 s | 42.5 s | 301 m | 205 ms / 660 ms | 216, 45.0 s, 11 ms, 0 | 0 % | **667 ms** / 401 ms (455 ms) | 918 MB (2 171 MB) | 516, 281 862 | FAIL (R18) |

- **D11** passes: the traffic takes 3.3 % of the time of the frames on Ba Cu, and the frames each second with the traffic are 4.6 against 4.9 with no traffic.
- **"Can move" on Ba Cu** comes at 43.1 s with the traffic and 42.5 s with no traffic (78.4 s and 84.2 s on `8b647e8c`).
- **The houses in front of a rider.** On Ba Cu, each place in the view that had only its boxes was at least 160 m away.
- **R16** passes: at most 921 MB. **The console** has no script error. **R18** fails on the pack `models` on the four pages, as in all the measures since plan 0032; the pack `people` passes on all pages.

## Plan 0036, step 1: the build of `feat/0036-whole-town` at `bfaf80639de6` (the fronts of the whole town). No old Godot process (2026-12-24)

**What is worse than before.** "Can move" on Ba Cu comes 3.2 s later than on `main` (four pairs: 30.0 s → 33.2 s). One frame of the ride on Ba Cu had 317 043 triangles.

**"Can move" on Ba Cu, `look=old` against the new look**, a new browser for each start, 1280 × 720. One start can differ from the next by 8 s, so one or five pairs are not sufficient: the first five pairs gave +3.5 %.

| Where | Pairs: `look=old` / new, in s | Mean | Change |
|---|---|---|---|
| The preview, build `ec3305f7` | 26.9 / 30.6, 32.5 / 33.4, 33.0 / 35.3, 33.3 / 29.3, 27.7 / 30.1 | 30.7 → 31.7 | +3.5 % |
| The preview, build `bfaf8063` | 35.8 / 39.3, 31.0 / 36.7, 30.4 / 37.9, 30.6 / 32.9 | 32.0 → 36.7 | +14.9 % |
| A server on this computer, build `bfaf8063` | 26.7 / 30.7, 29.1 / 31.4, 32.6 / 35.2, 32.5 / 33.9, 34.5 / 36.0, 29.1 / 33.2, 27.4 / 36.7, 31.5 / 34.0 | 30.4 → 33.9 | +11.4 % |
| All 17 pairs | | 30.9 → 33.9 | **+9.9 %** (limit 10 %) |
| Step 2 (the next step), a server on this computer | 31.3 / 33.8, 29.7 / 28.9, 28.6 / 27.6, 26.5 / 28.7, 23.8 / 29.7, 24.3 / 25.8 | 27.4 → 29.1 | +6.3 % |

Where the time goes, from counters in a build for this measure: the old houses of the 12 streets (`DataLots`) take 1.0 s of the scripts and link 18 more programs (0.7 s to 1.0 s). The new houses take 0.06 s of the scripts, and the two looks have them.

**Other starts.** Nguyễn An Ninh, six pairs: 23.9 s → 24.5 s (+2.5 %), the longest frame after "can move" 928 ms to 1 000 ms. Bãi Trước: 26.4 s to 31.3 s, the longest frame 880 ms to 1 027 ms (1 244 ms to 1 394 ms on `main`).

**PT-85** (`check.js URL OUT --pt85`), one time:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 39.7 s | 53.7 s | 301 m | 262 ms / 837 ms | 203, 48.1 s, 926 ms, 21 | 1.9 % | **816 ms** / **649 ms** (512 ms) | 747 MB (2 183 MB) | 424, 286 176 | FAIL (R18) |
| `hem` | 38.4 s | 48.1 s | – | 267 ms / 1 000 ms | – | – | **947 ms** / 380 ms (517 ms) | 932 MB (2 077 MB) | 439, 284 045 | FAIL (R18) |
| `ba_cu_traffic` | 38.2 s | 51.2 s | 308 m | 296 ms / 813 ms | 221, 57.8 s, 2 143 ms, 60 | 3.7 % | **814 ms** / **582 ms** (546 ms) | 750 MB (2 106 MB) | 557, 317 043 | FAIL (R18) |
| `ba_cu_no_traffic` | 39.7 s | 50.8 s | 308 m | 266 ms / 874 ms | 191, 48.3 s, 11 ms, 0 | 0 % | **867 ms** / **686 ms** (516 ms) | 921 MB (2 243 MB) | 537, 286 201 | FAIL (R18) |

- **The frames each second with the traffic** are 3.4 against 3.8 without it (89 %; the check asks for 90 %). A second ride on the server of this computer had 92 %, and the build before had 3.7 against 4.0.
- **The triangles.** I put the parts of each count in the console and rode again two times: at most 292 259 with the traffic (8 781 of the traffic, 2 638 of the new parts) and 284 722 without it. The new parts have at most 15 168 in a frame. The rest at that place is the old houses of Ba Cu. Step 2 has at most 253 533 on the same ride.
- **R16** and **D11** pass. **The console** has no script error.

## Plan 0036, step 2: the 12 streets of the old center with the shared parts. No old Godot process (2026-12-24)

This build came from a server on this computer (no download over the network), 1280 × 720, a new browser for each start.

| Start | Pairs: `look=old` / new, in s | Mean | Change |
|---|---|---|---|
| Ba Cu | 31.3 / 33.8, 29.7 / 28.9, 28.6 / 27.6, 26.5 / 28.7, 23.8 / 29.7, 24.3 / 25.8 | 27.4 → 29.1 | **+6.3 %** (limit 10 %) |
| Nguyễn An Ninh | 18.8 / 19.4, 18.9 / 19.3 | 18.9 → 19.4 | +2.7 % |

**PT-85**, one time:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 41.0 s | 53.2 s | 301 m | 242 ms / 803 ms | 225, 50.9 s, 965 ms, 21 | 1.9 % | **782 ms** / **635 ms** (492 ms) | 923 MB (2 174 MB) | 424, 288 412 | FAIL (R18) |
| `hem` | 40.1 s | 49.2 s | – | 231 ms / 989 ms | – | – | **933 ms** / 409 ms (481 ms) | 918 MB (2 024 MB) | 438, 283 770 | FAIL (R18) |
| `ba_cu_traffic` | 42.0 s | 51.3 s | 306 m | 276 ms / 818 ms | 196, 49.8 s, 1 925 ms, 60 | 3.9 % | **824 ms** / 501 ms (526 ms) | 747 MB (1 974 MB) | 433, 253 533 | FAIL (R18) |
| `ba_cu_no_traffic` | 41.5 s | 50.3 s | 306 m | 247 ms / 881 ms | 193, 46.5 s, 12 ms, 0 | 0 % | **885 ms** / **543 ms** (497 ms) | 920 MB (2 102 MB) | 409, 250 827 | FAIL (R18) |

- **The frames each second with the traffic** are 3.6 against 4.1 without it (88 %; the check asks for 90 %). The traffic takes 9.8 ms of a frame on the main thread, as before, and about 20 ms in the software graphics of this computer. The rest of the frame is shorter now.
- **R16** and **D11** pass. **The console** has no script error.

## Plan 0036, step 3: the paved ground, and the level of the ground at the houses (2026-12-24)

This build came from a server on this computer (no download over the network), 1280 × 720, a new browser for each start.

| Start | Pairs: `look=old` / new, in s | Mean | Change |
|---|---|---|---|
| Ba Cu | 28.1 / 27.5, 31.4 / 31.0, 33.3 / 33.8, 34.9 / 32.5, 34.0 / 32.7, 30.4 / 31.0 | 32.0 → 31.4 | **−1.9 %** (limit 10 %) |
| Nguyễn An Ninh | 22.2 / 22.6, 21.5 / 23.0 | 21.9 → 22.8 | +4.3 % |

**PT-85**, one time all pages, and the two rides on Ba Cu two more times:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 43.0 s | 56.6 s | 303 m | 227 ms / 844 ms | 217, 46.7 s, 905 ms, 21 | 1.9 % | **856 ms** / 446 ms (477 ms) | 750 MB (2 194 MB) | 417, 286 807 | FAIL (R18) |
| `hem` | 40.9 s | 50.3 s | – | 244 ms / 996 ms | – | – | **938 ms** / 388 ms (494 ms) | 935 MB (2 084 MB) | 439, 283 717 | FAIL (R18) |
| `ba_cu_traffic` | 40.7 s | 49.5 s | 308 m | 248 ms / 769 ms | 217, 53.2 s, 1 900 ms, 60 | 3.6 % | **789 ms** / 464 ms (498 ms) | 751 MB (1 994 MB) | 444, 253 215 | FAIL (R18) |
| `ba_cu_no_traffic` | 42.4 s | 51.7 s | 306 m | 264 ms / 974 ms | 185, 47.0 s, 14 ms, 0 | 0 % | **983 ms** / 496 ms (514 ms) | 923 MB (2 113 MB) | 422, 254 985 | FAIL (R18) |

- **The frames each second with the traffic**, against the ride without it, in three pairs: 106 %, 92 %, and 87 % (the median frames 248, 291, and 267 ms with it, 264, 267, and 232 ms without it). The mean is 95 %. One pair has a spread of about 10 %, and the check asks for 90 % in each pair: one pair cannot show a small change.
- **R16** and **D11** pass (3.6 %, 4.1 %, and 3.7 %). **The console** has no script error.

## Plan 0036, step 4: the traffic on all roads, people, parked motorbikes, poles (2026-12-24)

This build came from a server on this computer (no download over the network), 1280 × 720, a new browser for each start.

| Start | Pairs: `look=old` / new, in s | Mean | Change |
|---|---|---|---|
| Ba Cu, the last build | 25.8 / 26.5, 24.9 / 27.7, 24.0 / 24.8, 23.1 / 24.4 | 24.5 → 25.9 | **+5.7 %** (limit 10 %) |
| Ba Cu, the build before it | 29.7 / 28.2, 30.2 / 32.4, 29.9 / 30.8, 26.7 / 30.4 | 29.1 → 30.5 | +4.5 % |
| Ba Cu, the first build of this step | 28.9 / 31.2, 28.0 / 30.7, 28.0 / 30.9, 29.6 / 26.9, 31.6 / 31.3, 28.2 / 31.9 | 29.1 → 30.5 | +4.9 % |
| Nguyễn An Ninh, the last build | 21.2 / 21.3, 19.7 / 21.5, 21.3 / 21.1 | 20.7 → 21.3 | +2.7 % |
| Nguyễn An Ninh, the first build | 19.6 / 21.0, 21.0 / 21.6 | 20.3 → 21.3 | +4.9 % |

**The longest frame in the 8 s after "can move"**, `look=old` / new: Ba Cu 585 ms / 927 ms, Nguyễn An Ninh 533 ms / 992 ms. The first build had 1 721 ms on Nguyễn An Ninh: three new kinds of material in one frame (`scripts/first_draw.gd` lets one draw in a frame now).

**PT-85**, one time all pages, the last build:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 40.6 s | 52.2 s | 305 m | 220 ms / 775 ms | 231, 48.8 s, 1 050 ms, 26 | 2.1 % | **748 ms** / 423 ms (470 ms) | 753 MB (2 027 MB) | 419, 292 624 | FAIL (R18) |
| `hem` | 40.9 s | 50.2 s | – | 224 ms / 939 ms | 37, 8.5 s, 388 ms, 21 | – | **893 ms** / **575 ms** (474 ms) | 751 MB (1 887 MB) | 432, 290 515 | FAIL (R18) |
| `ba_cu_traffic` | 42.9 s | 51.5 s | 307 m | 229 ms / 706 ms | 199, 46.2 s, 1 786 ms, 60 | 3.9 % | **706 ms** / 470 ms (479 ms) | 753 MB (2 019 MB) | 443, 263 947 | FAIL (R18) |
| `ba_cu_no_traffic` | 42.5 s | 51.8 s | 301 m | 253 ms / 776 ms | 189, 47.0 s, 12 ms, 0 | 0 % | **725 ms** / **701 ms** (503 ms) | 751 MB (1 972 MB) | 424, 269 948 | FAIL (R18) |

- **The frames each second with the traffic** are 4.4, and 4.0 without it.
- **R16** and **D11** pass. **The console** has no script error.
- **The first build of this step** had 304 018 triangles near Bãi Trước and 300 589 in the hẻm. The people of Low now need room in the frame, and each part of the traffic draws in one frame only before the first vehicle.

## Plan 0036, step 5: the known places (2026-12-24)

This build came from a server on this computer, 1280 × 720, a new browser for each start. The computer was slower than on the day of step 4: compare only the numbers of one row.

| Start | Pairs: `look=old` / new, in s | Mean | Change |
|---|---|---|---|
| Ba Cu | 32.4 / 36.4, 35.4 / 32.6, 33.7 / 36.5, 34.2 / 37.1 | 33.9 → 35.7 | **+5.1 %** (limit 10 %) |
| Nguyễn An Ninh | 26.6 / 28.6, 27.0 / 27.0 | 26.8 → 27.8 | +3.7 % |

**The builds of step 4 and step 5 in turns**, Ba Cu, "can move": 43.4 / 37.2, 34.8 / 36.0, 33.8 / 32.3 s, the mean 37.3 → 35.2 s. The first start of step 4 was the first one after a pause.

**PT-85**, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 50.5 s | 68.0 s | 302 m | 334 ms / 1 138 ms | 200, 50.1 s, 1 454 ms, 26 | 2.9 % | **1 143 ms** / **774 ms** (584 ms) | 755 MB (2 047 MB) | 429, 293 503 | FAIL (R18) |
| `hem` | 48.3 s | 63.4 s | – | 393 ms / 1 516 ms | 36, 9.6 s, 614 ms, 21 | – | **1 451 ms** / **710 ms** (643 ms) | 939 MB (2 120 MB) | 433, 290 511 | FAIL (R18) |
| `ba_cu_traffic` | 47.4 s | 61.6 s | 303 m | 319 ms / 2 551 ms | 214, 56.6 s, 2 742 ms, 60 | 4.8 % | **1 050 ms** / 564 ms (569 ms) | 761 MB (2 113 MB) | 446, 282 041 | FAIL (R18) |
| `ba_cu_no_traffic` | 48.2 s | 59.9 s | 303 m | 311 ms / 974 ms | 197, 51.9 s, 16 ms, 0 | 0 % | **975 ms** / **925 ms** (561 ms) | 929 MB (2 191 MB) | 425, 275 169 | FAIL (R18) |

- **The ride on Ba Cu with the traffic, the two builds in turns.** Step 5: the longest frame 928 ms and 938 ms, D11 4.4 % and 4.6 %. Step 4: 960 ms and **2 276 ms**, D11 5.0 % and 4.6 %. So the long frame of 2.3 s to 2.6 s is in the two builds (report 0036, D-0036-01).
- **The frames each second with the traffic** are 3.1, and 3.2 without it.
- **R16** and **D11** pass. **The console** has no script error.

## Plan 0037, step 1: room, light, and shade (2026-12-25)

**The live build** `419969600302`, a new browser, Ba Cu at 17:00: the first frame at 19.7 s, "can move" at 25.4 s, at most 350 draw calls and 189 963 triangles.

**PT-85** on the live build, one time all pages, with the shade:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 36.0 s | 47.0 s | 305 m | 224 ms / 826 ms | 241, 50.4 s, 1 042 ms, 26 | 2.1 % | **807 ms** / 350 ms (474 ms) | 755 MB (2 081 MB) | 418, 297 078 | FAIL (R18) |
| `hem` | 35.1 s | 43.9 s | – | 221 ms / 876 ms | – | – | **872 ms** / **555 ms** (471 ms) | 929 MB (2 157 MB) | 392, 200 008 | FAIL (R18) |
| `ba_cu_traffic` | 36.1 s | 44.9 s | 308 m | 252 ms / 878 ms | –, 47.0 s, 1 554 ms, 60 | 3.3 % | **862 ms** / 407 ms (502 ms) | 756 MB (2 121 MB) | 429, 245 017 | FAIL (R18) |
| `ba_cu_no_traffic` | 38.0 s | 46.2 s | 306 m | 238 ms / 886 ms | – | – | **885 ms** / 386 ms (488 ms) | 931 MB (2 261 MB) | 413, 226 950 | FAIL (R18) |

- **The frames each second with the traffic** are 4.0, and 4.2 without it.
- **R16** and **D11** pass. **The console** has no script error.
- **R1 of plan 0037 did not hold near Bãi Trước:** with the shade off, the ride `bai_truoc_ride` had 295 379 triangles, and the limit before the shade is 240 000. Only the rides of PT-99 had this check, and they do not go there. Step 3 corrects it, and PT-85 now has a check of 600 draw calls and 300 000 triangles on each page.

## Plan 0037, step 2: the ground and the walls (2026-12-26)

**The live build** `5ddce3811971`, a new browser, Ba Cu at 17:00: the first frame at 23.0 s, "can move" at 30.2 s, at most 350 draw calls and 190 737 triangles. This is 4.8 s later than the check of step 1 on another day. On one day and with a local server, "can move" of step 2 was 8.8 % later than `main` before the plan, and the limit is 10 %.

**PT-85** on the live build, one time all pages, with the shade:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 37.5 s | 48.8 s | 303 m | 192 ms / 808 ms | 295, 58.5 s, 1 247 ms, 26 | – | **789 ms** / 349 ms (442 ms) | 756 MB (2 089 MB) | 418, 294 239 | FAIL (R18) |
| `hem` | 36.3 s | 45.4 s | – | 220 ms / 881 ms | 38, 8.5 s, 330 ms, 21 | – | **868 ms** / 423 ms (470 ms) | 928 MB (2 114 MB) | 391, 200 487 | FAIL (R18) |
| `ba_cu_traffic` | 37.2 s | 46.1 s | 301 m | 211 ms / 911 ms | 264, 59.1 s, 2 041 ms, 60 | 3.5 % | **907 ms** / 393 ms (461 ms) | 758 MB (2 128 MB) | 402, 245 591 | FAIL (R18) |
| `ba_cu_no_traffic` | 38.3 s | 46.7 s | 300 m | 197 ms / 993 ms | 275, 58.5 s, 14 ms, 0 | – | **999 ms** / 389 ms (447 ms) | 932 MB (2 269 MB) | 378, 218 578 | FAIL (R18) |

- **The frames each second with the traffic** are 4.7, and 5.1 without it.
- **R16** and **D11** pass. **The console** has no script error.
- The ride near Bãi Trước is still at 294 239 triangles. Step 3 brings it to 213 041.

## Plan 0037, step 3: the trees (2026-12-26)

**PT-85** on the local build of the branch, one time all pages, with the shade, with nothing else on the computer. The start pack has 101 122 548 bytes.

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 44.6 s | 48.7 s | 301 m | 208 ms / 938 ms | 299, 58.4 s, 948 ms, 26 | 1.6 % | **944 ms** / 432 ms (458 ms) | 924 MB (2 295 MB) | 464, 213 041 | FAIL (R18) |
| `hem` | 41.2 s | 46.1 s | – | 201 ms / 924 ms | 38, 8.3 s, 304 ms, 21 | 3.7 % | **892 ms** / **592 ms** (451 ms) | 921 MB (2 096 MB) | 445, 162 033 | FAIL (R18) |
| `ba_cu_traffic` | 41.6 s | 46.5 s | 305 m | 217 ms / 948 ms | 265, 59.5 s, 1 614 ms, 60 | 2.7 % | **950 ms** / 305 ms (467 ms) | 752 MB (2 154 MB) | 434, 219 305 | FAIL (R18) |
| `ba_cu_no_traffic` | 42.3 s | 47.5 s | 302 m | 214 ms / 1 106 ms | 265, 58.9 s, 16 ms, 0 | – | **1 120 ms** / 447 ms (464 ms) | 924 MB (2 277 MB) | 414, 198 287 | FAIL (R18) |

- **The frames each second with the traffic** are 4.6, and 4.7 without it (at least 90 %). The first build of this day had 4.1 and 4.7 (87 %), a failure of D11. The new steering of the test rides in the stream, so more vehicles are near me than before. I measured the parts of a frame of 200 ms on Ba Cu at 17:00: the steps of the 57 vehicles took 11 ms, and their pictures 4 ms. 48 of the 57 were farther than 60 m from me. Now, on the web only, a vehicle farther than 60 m makes fewer steps: one each 0.1 s at 60 m, and one each 0.4 s from 100 m on. In five rides with the traffic and five without it, the median frames are 218 ms and 206 ms (94 %).
- **With the shade off**, the most triangles are 211 386 on `bai_truoc_ride` and 214 922 on `ba_cu_traffic`: R1 of plan 0037 (at most 240 000 before the shade) holds.
- **R16** and **D11** pass. **The console** has no script error. **R18** fails as before: the pack `models` still has one frame of 0.9 s to 1.1 s on this computer.
- **The start** (`ba_cu`, 14:00, three starts of each page): "can move" at 22.7 s, and at 23.4 s on `main` before plan 0037. The middle frame time of the first seconds is 531 ms with the shade and 423 ms without it (+26 %, limit +35 %).

**The live build** `dbfb5d6650e0`, a new browser, Ba Cu at 17:00: the first frame at 22.5 s, "can move" at 25.7 s, at most 383 draw calls and 170 601 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 43.7 s | 48.4 s | 302 m | 229 ms / 1 102 ms | 283, 61.3 s, 1 233 ms, 26 | 2.0 % | **1 092 ms** / **663 ms** (479 ms) | 848 MB (2 150 MB) | 462, 219 994 | FAIL (R18) |
| `hem` | 40.8 s | 45.8 s | – | 214 ms / 941 ms | 39, 8.9 s, 354 ms, 21 | 4.0 % | **925 ms** / 441 ms (464 ms) | 935 MB (2 137 MB) | 445, 162 035 | FAIL (R18) |
| `ba_cu_traffic` | 40.1 s | 45.9 s | 302 m | 231 ms / 1 012 ms | 255, 59.5 s, 1 728 ms, 60 | 2.9 % | **1 007 ms** / 451 ms (481 ms) | 753 MB (2 158 MB) | 442, 216 244 | FAIL (R18) |
| `ba_cu_no_traffic` | 39.1 s | 44.1 s | 303 m | 233 ms / 973 ms | 257, 59.8 s, 14 ms, 0 | – | **986 ms** / 398 ms (483 ms) | 924 MB (2 279 MB) | 416, 199 504 | FAIL (R18) |

The frames each second are 4.3 with the traffic and 4.3 without it. **R1**, **R16**, and **D11** pass. **R18** fails as before. The console has no script error.

## Plan 0037, step 4: the vehicles (2026-12-26)

**PT-85** on the local build of the branch, one time all pages, with the shade. The start pack has 105 791 244 bytes (the limit of plan 0037 is 109 626 844).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 47.9 s | 53.1 s | 302 m | 239 ms / 1 101 ms | 280, 59.3 s, 1 690 ms, 26 | – | **1 123 ms** / **861 ms** (489 ms) | 854 MB (2 192 MB) | 464, 211 460 | FAIL (R18) |
| `hem` | 46.1 s | 53.5 s | – | 319 ms / 1 324 ms | 37, 9.3 s, 804 ms, 21 | – | **1 316 ms** / **604 ms** (569 ms) | 946 MB (2 265 MB) | 443, 162 036 | FAIL (R18) |
| `ba_cu_traffic` | 45.3 s | 52.0 s | 304 m | 295 ms / 1 260 ms | 247, 63.1 s, 2 871 ms, 60 | 4.5 % | **1 265 ms** / 425 ms (545 ms) | 855 MB (2 245 MB) | 440, 209 799 | FAIL (R18) |
| `ba_cu_no_traffic` | 44.8 s | 51.5 s | 304 m | 230 ms / 1 007 ms | 258, 59.7 s, 16 ms, 0 | – | **1 027 ms** / 386 ms (480 ms) | 857 MB (2 166 MB) | 418, 199 349 | FAIL (R18) |

- **An error that this test found.** In the first build, the console had 29 errors: "vehicle has no model". The check of the data ran at the start, before the pack `models` with the near models was there. The far pictures are there from the start, and the check looks for them too now. The table is from the build with this correction, and its console has no script error.
- **The start pack** had 108.4 MB in the first build. The light pictures of the far vehicles were 4 MB of it. They have half the size now, and the pack is 2.6 MB smaller. I see no difference in the pictures.
- **D11, the time of the scripts**: the traffic takes 4.0 % to 4.5 % of the time of a frame (at most 10 %). In step 3 it was 2.7 %.
- **D11, the frames each second**: at least 90 % of those without the traffic. I measured five pairs of the page `ba_cu`: 3.7 and 3.6 (103 %), 3.4 and 4.3 (**79 %**), 3.8 and 3.9 (97 %), 3.4 and 4.4 (**77 %**), 3.9 and 3.9 (100 %). The mean is **91 %**. Two of the five pairs fail. The page without the traffic also changes between 3.6 and 4.4 from run to run, so one pair cannot show a difference of 10 %. In step 3, one pair had 4.6 and 4.7.
- **R16** passes. **R18** fails as before: the pack `models` has one frame of 1.0 s to 1.3 s on this computer.
- **The start** (`ba_cu`, 14:00, three starts of each page, one after the other): "can move" at 24.7 s, and at 24.1 s on `main` before plan 0037 (+2.5 %, limit +10 %). The middle frame time of the first seconds is 657 ms with the shade and 516 ms without it (+27 %, limit +35 %).

**The live build** `023e0a701e56`, a new browser, Ba Cu at 17:00 (2026-12-27): the first frame at 22.5 s, "can move" at 26.6 s, at most 376 draw calls and 170 601 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 42.9 s | 47.9 s | 301 m | 251 ms / 982 ms | 270, 59.6 s, 1 530 ms, 26 | – | **822 ms** / **730 ms** (501 ms) | 854 MB (2 223 MB) | 464, 211 688 | FAIL (R18) |
| `hem` | 40.8 s | 46.8 s | – | 263 ms / 1 114 ms | 38, 9.5 s, 642 ms, 21 | – | **1 102 ms** / 485 ms (513 ms) | 930 MB (2 185 MB) | 443, 162 036 | FAIL (R18) |
| `ba_cu_traffic` | 39.4 s | 45.5 s | 303 m | 288 ms / 1 127 ms | 237, 60.1 s, 2 425 ms, 60 | 4.0 % | **1 125 ms** / **676 ms** (538 ms) | 855 MB (2 220 MB) | 429, 214 486 | FAIL (R18) |
| `ba_cu_no_traffic` | 39.2 s | 44.5 s | 303 m | 257 ms / 1 071 ms | 245, 59.9 s, 20 ms, 0 | – | **1 074 ms** / **674 ms** (507 ms) | 852 MB (2 082 MB) | 415, 199 020 | FAIL (R18) |

The frames each second are 3.5 with the traffic and 3.9 without it (89.7 %, limit 90 %: the check **fails** by a little). **R1** and **R16** pass, and **R18** fails as before. The console has no script error.

## Plan 0037, step 5: the things that stand (2026-12-26)

**PT-85** on the local build of the branch, one time all pages, with the shade. The start pack has 105 816 932 bytes (the limit of plan 0037 is 109 626 844).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 48.0 s | 52.9 s | 302 m | 217 ms / 895 ms | 283, 58.6 s, 1 475 ms, 26 | – | **881 ms** / **650 ms** (467 ms) | 756 MB (2 220 MB) | 461, 217 193 | FAIL (R18) |
| `hem` | 42.6 s | 48.4 s | – | 227 ms / 1 170 ms | 37, 8.7 s, 627 ms, 21 | – | **1 144 ms** / **528 ms** (477 ms) | 930 MB (2 225 MB) | 443, 162 036 | FAIL (R18) |
| `ba_cu_traffic` | 43.4 s | 49.5 s | 302 m | 234 ms / 1 012 ms | 264, 62.1 s, 2 318 ms, 60 | 3.7 % | **1 018 ms** / **520 ms** (484 ms) | 856 MB (2 255 MB) | 431, 208 578 | FAIL (R18) |
| `ba_cu_no_traffic` | 43.4 s | 48.2 s | 300 m | 216 ms / 1 010 ms | 264, 59.1 s, 16 ms, 0 | – | **1 005 ms** / 409 ms (466 ms) | 852 MB (2 117 MB) | 415, 200 837 | FAIL (R18) |

- **D11, the time of the scripts**: the traffic takes 3.7 % to 4.2 % of the time of a frame (at most 10 %).
- **D11, the frames each second**: at least 90 % of those without the traffic. Three pairs of the page `ba_cu` have 93 %, **84 %**, and 110 %. The mean is **96 %**. One of the three pairs fails. One pair has a noise of about 20 % on this computer.
- **The console** has no script error. **R16** passes. **R18** fails as before: the pack `models` has one frame of 0.9 s to 1.1 s on this computer.
- **The start** (`ba_cu`, 14:00, three starts of each page): "can move" at 25.4 s, 23.7 s, and 23.9 s, and at 22.4 s, 23.2 s, and 23.0 s on `main` before plan 0037 (+6.4 %, limit +10 %). The middle frame time of the first seconds is 552 ms with the shade and 462 ms without it (+19.5 %, limit +35 %).

**These values are from a build in which nothing stood on the streets.** The web build did not find the file of the vehicles that stand. See "The web had no vehicles that stand" in `docs/playtests/0037-report.md`. The live build of step 5 has the same fault.

**The live build** `9bba7f0e1203`, a new browser, Ba Cu at 17:00 (2026-12-29): the first frame at 22.3 s, "can move" at 24.9 s, at most 376 draw calls and 170 593 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 41.3 s | 46.0 s | 301 m | 211 ms / 842 ms | 288, 58.7 s, 1 430 ms, 26 | – | **844 ms** / **598 ms** (461 ms) | 756 MB (2 180 MB) | 463, 214 707 | FAIL (R18) |
| `hem` | 37.5 s | 42.7 s | – | 230 ms / 990 ms | 37, 8.8 s, 587 ms, 21 | – | **969 ms** / **500 ms** (480 ms) | 930 MB (2 226 MB) | 443, 162 161 | FAIL (R18) |
| `ba_cu_traffic` | 37.4 s | 42.9 s | 301 m | 214 ms / 882 ms | 272, 62.0 s, 2 257 ms, 60 | 3.6 % | **889 ms** / 415 ms (464 ms) | 855 MB (2 228 MB) | 431, 207 582 | FAIL (R18) |
| `ba_cu_no_traffic` | 38.2 s | 43.0 s | 300 m | 202 ms / 877 ms | 270, 59.0 s, 15 ms, 0 | – | **876 ms** / 389 ms (452 ms) | 853 MB (2 097 MB) | 414, 201 522 | FAIL (R18) |

The frames each second are 4.7 with the traffic and 5.0 without it (94 %, limit 90 %). **R16** passes, and **R18** fails as before. The console has no script error.

## Plan 0037, step 6: the loads and the signs (2026-12-29)

**PT-85** on the local build of the branch, one time all pages, with the shade and with the vehicles that stand. The start pack has 105 872 420 bytes (the limit of plan 0037 is 109 626 844).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 46.4 s | 51.4 s | 300 m | 245 ms / 1 023 ms | 267, 59.2 s, 1 613 ms, 26 | – | **1 029 ms** / **687 ms** (495 ms) | 855 MB (2 178 MB) | 464, 213 320 | FAIL (R18) |
| `hem` | 42.9 s | 49.0 s | – | 276 ms / 1 168 ms | 38, 9.6 s, 739 ms, 19 | – | **1 138 ms** / **557 ms** (526 ms) | 930 MB (2 223 MB) | 442, 162 165 | FAIL (R18) |
| `ba_cu_traffic` | 43.7 s | 51.2 s | 303 m | 287 ms / 1 228 ms | 236, 60.1 s, 2 804 ms, 60 | 4.7 % | **1 203 ms** / 490 ms (537 ms) | 856 MB (2 224 MB) | 432, 210 590 | FAIL (R18) |
| `ba_cu_no_traffic` | 43.1 s | 48.5 s | 304 m | 235 ms / 1 085 ms | 253, 59.6 s, 15 ms, 0 | – | **1 096 ms** / 464 ms (485 ms) | 854 MB (2 095 MB) | 418, 199 097 | FAIL (R18) |

- **D11, the time of the scripts**: the traffic takes 4.5 % to 5.1 % of the time of a frame (at most 10 %).
- **D11, the frames each second**: at least 90 % of those without the traffic. Six pairs of the page `ba_cu` have **83 %**, 99.6 %, 99.1 %, 91.9 %, 95.8 %, and 96.7 %. The mean is **94 %**. One of the six pairs fails. One pair has a noise of about 20 % on this computer.
- **The console** has no script error. **R16** passes. **R18** fails as before: the pack `models` has one frame of 1.0 s to 1.2 s on this computer.
- **The start** (`ba_cu`, 14:00, three starts of each page): "can move" at 22.6 s, 22.4 s, and 23.2 s, and at 21.6 s, 22.2 s, and 21.8 s on `main` before plan 0037 (+4 %, limit +10 %). The middle frame time of the first seconds is 595 ms with the shade and 464 ms without it (+28 %, limit +35 %). At most 365 draw calls and 165 275 triangles.

**The live build** `1fea8c0daf3d`, a new browser each time, Ba Cu at 17:00 (2026-12-29). This computer was slow at that time: the build of `main` before plan 0037 had its middle frame at 551 ms to 656 ms. Six starts of the live build: the first frame at 27.3 s, 24.5 s, 24.8 s, 25.5 s, 23.7 s, and 24.9 s, and "can move" at 32.3 s, 28.1 s, 29.3 s, 30.0 s, 26.6 s, and 28.3 s. The last three starts were in turns with the local build of `main` before plan 0037, which has "can move" at 26.5 s, 26.6 s, and 24.9 s (+9 %, and the live build also comes over the network). At most 383 draw calls and 170 579 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 46.7 s | 53.0 s | 302 m | 299 ms / 1 170 ms | 247, 59.7 s, 1 927 ms, 26 | – | **930 ms** / **1 151 ms** (549 ms) | 855 MB (2 229 MB) | 464, 211 690 | FAIL (R18) |
| `hem` | 43.7 s | 50.3 s | – | 316 ms / 1 285 ms | 38, 9.9 s, 814 ms, 19 | – | **1 254 ms** / **647 ms** (566 ms) | 930 MB (2 223 MB) | 442, 162 165 | FAIL (R18) |
| `ba_cu_traffic` | 43.8 s | 53.0 s | 305 m | 319 ms / 1 248 ms | 233, 60.2 s, 3 133 ms, 60 | 5.2 % | **1 247 ms** / **685 ms** (569 ms) | 856 MB (2 227 MB) | 434, 207 554 | FAIL (R18) |
| `ba_cu_no_traffic` | 42.8 s | 50.3 s | 303 m | 298 ms / 1 320 ms | 234, 60.5 s, 15 ms, 0 | – | **1 322 ms** / **587 ms** (548 ms) | 854 MB (2 110 MB) | 412, 199 085 | FAIL (R18) |

The frames each second are 3.1 with the traffic and 3.4 without it (91 %, limit 90 %). **R16** passes, and **R18** fails as before. The console has no script error.

## Plan 0038, all five steps: how people use the street (2026-12-29)

**PT-85** on the local build of the whole plan (`feat/0038-sights`), one time all pages. The start pack has 107 821 040 bytes (the limit of plan 0037 is 109 626 844).

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 48.4 s | 54.2 s | 305 m | 279 ms / 1 236 ms | 251, 60.0 s, 2 080 ms, 26 | – | **949 ms** / **690 ms** (529 ms) | 860 MB (2 297 MB) | 462, 215 186 | FAIL (R18) |
| `hem` | 47.3 s | 54.8 s | – | 379 ms / 1 315 ms | 38, 10.1 s, 1 077 ms, 19 | – | **1 273 ms** / **685 ms** (629 ms) | 931 MB (2 261 MB) | 444, 161 733 | FAIL (R18) |
| `ba_cu_traffic` | 45.3 s | 53.5 s | 303 m | 338 ms / 1 525 ms | 237, 62.6 s, 3 631 ms, 61 | 5.8 % | **1 532 ms** / 476 ms (588 ms) | 859 MB (2 268 MB) | 443, 208 626 | FAIL (R18) |
| `ba_cu_no_traffic` | 44.9 s | 50.6 s | 303 m | 297 ms / 1 504 ms | 234, 60.0 s, 15 ms, 0 | – | **1 221 ms** / **783 ms** (547 ms) | 860 MB (2 154 MB) | 415, 197 784 | FAIL (R18) |

- **D11, the time of the scripts**: the traffic takes 5.2 % to 5.9 % of the time of a frame (at most 10 %).
- **D11, the frames each second**: at least 90 % of those without the traffic. Five pairs of the page `ba_cu` have **88 %**, 95.5 %, 95.3 %, **89.8 %**, and 94.1 %. The mean is **92.5 %**. Two of the five pairs fail. One pair has a noise of about 20 % on this computer.
- **The console** has no script error. **R16** passes. **R18** fails as before: the pack `models` has one frame of 0.9 s to 1.5 s on this computer.
- **The start** (`ba_cu`, 14:00, three starts of each page): "can move" at 24.6 s, 26.7 s, and 26.8 s, and at 24.8 s, 25.9 s, and 24.2 s on `main` before plan 0037 (+4 %, limit +10 %). At most 375 draw calls and 163 751 triangles.
- **The shade** (limit +35 %): in twelve pairs, the middle frame time of the first seconds is 687 ms with the shade and 520 ms without it (**+32 %**, single pairs from +16 % to +49 %; the medians give +37 %). Step 6 of plan 0037 has +25 % in nine pairs at the same time (+28 % in its three pairs before). So the shade is near its limit, and the next thing with a shade needs room first.

**The live build of step 1** (`24e3dbad0031`, 2026-12-30), a new browser, Ba Cu at 17:00: the first frame at 24.7 s and "can move" at 27.8 s. At most 383 draw calls and 170 579 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 43.8 s | 48.9 s | 306 m | 260 ms / 1 054 ms | 266, 59.8 s, 1 680 ms, 26 | – | **1 048 ms** / **769 ms** (510 ms) | 852 MB (2 240 MB) | 464, 213 266 | FAIL (R18) |
| `hem` | 41.7 s | 47.8 s | – | 260 ms / 1 184 ms | 39, 9.9 s, 732 ms, 19 | – | **1 165 ms** / **696 ms** (510 ms) | 930 MB (2 221 MB) | 442, 162 165 | FAIL (R18) |
| `ba_cu_traffic` | 41.5 s | 48.7 s | 305 m | 325 ms / 1 325 ms | 227, 60.0 s, 3 041 ms, 60 | 5.1 % | **1 320 ms** / **780 ms** (575 ms) | 856 MB (2 228 MB) | 441, 211 067 | FAIL (R18) |
| `ba_cu_no_traffic` | 43.8 s | 50.9 s | 303 m | 263 ms / 1 230 ms | 244, 60.1 s, 16 ms, 0 | – | **1 227 ms** / 498 ms (513 ms) | 852 MB (2 109 MB) | 428, 198 644 | FAIL (R18) |

- **D11, the frames each second**, in four pairs of the page `ba_cu`: **82 %**, 112 %, 94 %, and 97 % of those without the traffic (limit 90 %). The mean is 96 %. One pair fails.
- **D11, the time of the scripts**: the traffic takes 4.6 % to 5.8 % of the time of a frame (at most 10 %).
- **R16** passes, and **R18** fails as before. The console has no script error.

**The live build of step 2** (`dcfdf91c63ce`, 2026-12-31), a new browser, Ba Cu at 17:00, four starts: the first frame at 28.4, 21.0, 22.3, and 24.0 s, and "can move" at 32.3, 23.6, 25.8, and 27.0 s. The slow one is the first start after the deploy. At most 385 draw calls and 170 579 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 44.5 s | 50.2 s | 303 m | 262 ms / 1 024 ms | 259, 59.7 s, 1 878 ms, 26 | – | **992 ms** / **789 ms** (512 ms) | 855 MB (2 271 MB) | 461, 215 507 | FAIL (R18) |
| `hem` | 41.6 s | 47.5 s | – | 256 ms / 1 124 ms | 37, 9.3 s, 844 ms, 19 | – | **1 096 ms** / 505 ms (506 ms) | 948 MB (2 271 MB) | 443, 162 038 | FAIL (R18) |
| `ba_cu_traffic` | 41.1 s | 47.4 s | 303 m | 300 ms / 1 347 ms | 235, 59.7 s, 2 848 ms, 60 | 4.8 % | **1 352 ms** / 437 ms (550 ms) | 858 MB (2 265 MB) | 445, 210 242 | FAIL (R18) |
| `ba_cu_no_traffic` | 41.2 s | 46.5 s | 300 m | 217 ms / 946 ms | 261, 58.8 s, 14 ms, 0 | – | **945 ms** / 403 ms (467 ms) | 854 MB (2 096 MB) | 414, 200 265 | FAIL (R18) |

- **D11, the frames each second**, in five pairs of the page `ba_cu`: **72 %**, 98 %, **90 %**, 90 %, and 95 % of those without the traffic. The mean is **89 %**, just under the limit of 90 %, and it was 96 % with step 1. Two pairs fail (the second pair of 90 % is a little less than 90 %).
- **D11, the time of the scripts**: the traffic takes 4.5 % to 5.2 % of the time of a frame (at most 10 %).
- **R16** passes, and **R18** fails as before. The console has no script error.

**The live build of step 3** (`73b08e9a95b7`, 2027-01-01), a new browser, Ba Cu at 17:00, four starts: the first frame at 22.3, 22.5, 21.7, and 21.4 s, and "can move" at 24.8, 25.7, 25.2, and 24.7 s. At most 385 draw calls and 170 579 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 42.8 s | 47.5 s | 301 m | 224 ms / 995 ms | 275, 59.2 s, 1 684 ms, 26 | – | **1 000 ms** / **519 ms** (474 ms) | 857 MB (2 234 MB) | 460, 213 530 | FAIL (R18) |
| `hem` | 39.1 s | 44.7 s | – | 258 ms / 1 093 ms | 37, 9.1 s, 796 ms, 19 | – | **1 072 ms** / 443 ms (508 ms) | 931 MB (2 254 MB) | 443, 162 038 | FAIL (R18) |
| `ba_cu_traffic` | 37.9 s | 43.6 s | 303 m | 235 ms / 1 062 ms | 253, 60.0 s, 2 615 ms, 61 | 4.4 % | **1 034 ms** / 395 ms (485 ms) | 857 MB (2 260 MB) | 434, 209 290 | FAIL (R18) |
| `ba_cu_no_traffic` | 38.7 s | 43.5 s | 305 m | 217 ms / 1 388 ms | 276, 62.9 s, 16 ms, 0 | – | **930 ms** / 421 ms (467 ms) | 853 MB (2 149 MB) | 415, 202 407 | FAIL (R18) |

- **D11, the frames each second**, in nine pairs of the page `ba_cu`: 92 %, 91 %, 95 %, **79 %**, **71 %**, **90 %** (just under the limit), 92 %, 94 %, and **84 %** of those without the traffic. The mean is **87 %**, under the limit of 90 %. The middle value is 91 %. It was 96 % with step 1 and 89 % with step 2. In the pair with 71 %, the page with the traffic was also slower in the download, so the computer was slower at that time. Nevertheless, the traffic is at the limit now.
- **D11, the time of the scripts**: the traffic takes 4.3 % to 5.3 % of the time of a frame (at most 10 %).
- **R16** passes, and **R18** fails as before. The console has no script error.

**The live build of step 4** (`4491aaef1f39`, 2027-01-01), a new browser, Ba Cu at 17:00, four starts: the first frame at 25.5, 22.2, 23.6, and 22.7 s, and "can move" at 29.2, 25.0, 27.9, and 26.2 s. At most 385 draw calls and 169 055 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 43.8 s | 49.1 s | 302 m | 272 ms / 1 029 ms | 252, 59.7 s, 1 933 ms, 26 | – | **1 025 ms** / **859 ms** (522 ms) | 857 MB (2 285 MB) | 461, 212 020 | FAIL (R18) |
| `hem` | 43.2 s | 50.1 s | – | 337 ms / 1 245 ms | 37, 9.7 s, 990 ms, 19 | – | **1 210 ms** / **674 ms** (587 ms) | 948 MB (2 275 MB) | 443, 161 733 | FAIL (R18) |
| `ba_cu_traffic` | 42.2 s | 49.5 s | 304 m | 324 ms / 1 394 ms | 229, 60.2 s, 3 235 ms, 61 | 5.4 % | **1 111 ms** / 468 ms (574 ms) | 858 MB (2 263 MB) | 441, 210 513 | FAIL (R18) |
| `ba_cu_no_traffic` | 42.6 s | 48.6 s | 303 m | 254 ms / 1 086 ms | 247, 59.7 s, 17 ms, 0 | – | **1 087 ms** / 450 ms (504 ms) | 854 MB (2 103 MB) | 412, 199 897 | FAIL (R18) |

- **The frames are longer than with step 3, and the cause is the computer.** In three turns, one after the other, the local build of 2026-12-29 (all five steps) had 306 ms, 339 ms, and 342 ms with the traffic, and the live build 322 ms, 356 ms, and 362 ms. On the day of step 3, the live build had 215 ms to 310 ms.
- **D11, the frames each second**, in eight pairs of the page `ba_cu`: **78 %**, 96 %, **72 %**, 95 %, 90 %, 99 %, **86 %**, and 96 % of those without the traffic. The mean is **89 %**, just under the limit of 90 %. The middle value is 93 %. In the same three turns, the local build had 93 %, 95 %, and 95 %.
- **D11, the time of the scripts**: the traffic takes 4.8 % to 6.1 % of the time of a frame (at most 10 %).
- **R16** passes, and **R18** fails as before. The console has no script error.

**The live build of step 5, with the whole plan 0038** (`55aaff8472df`, 2027-01-01), a new browser, Ba Cu at 17:00, four starts: the first frame at 26.8, 23.6, 21.7, and 23.5 s, and "can move" at 30.1, 26.4, 24.5, and 26.5 s. At most 385 draw calls and 169 055 triangles. PT-85 on this build, one time all pages:

| Page | First frame | Can move | Ride | Frames after "can move": median / longest | The traffic: frames, seconds, ms, most vehicles | D11: at most 10 % | The longest frame of the pack models / people (R18 limit) | R16: heaps at the end (page) | The most draw calls, triangles | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `bai_truoc_ride` | 42.9 s | 48.0 s | 303 m | 246 ms / 1 103 ms | 264, 59.3 s, 1 834 ms, 26 | – | **1 088 ms** / **787 ms** (496 ms) | 857 MB (2 285 MB) | 461, 217 229 | FAIL (R18) |
| `hem` | 41.7 s | 47.8 s | – | 268 ms / 1 160 ms | 38, 9.6 s, 864 ms, 19 | – | **1 139 ms** / **656 ms** (518 ms) | 948 MB (2 284 MB) | 443, 161 606 | FAIL (R18) |
| `ba_cu_traffic` | 41.8 s | 48.7 s | 300 m | 287 ms / 1 246 ms | 234, 59.4 s, 3 167 ms, 61 | 5.3 % | **1 216 ms** / **622 ms** (537 ms) | 859 MB (2 273 MB) | 435, 209 361 | FAIL (R18) |
| `ba_cu_no_traffic` | 41.2 s | 46.4 s | 303 m | 213 ms / 942 ms | 264, 59.7 s, 14 ms, 0 | – | **955 ms** / 418 ms (463 ms) | 853 MB (2 106 MB) | 416, 197 621 | FAIL (R18) |

- **D11, the frames each second**, in five pairs of the page `ba_cu`: **74 %**, 96 %, 107 %, 95 %, and **85 %** of those without the traffic. The mean is 92 % (limit 90 %). One pair alone says little on this computer.
- **D11, the time of the scripts**: the traffic takes 4.7 % to 5.3 % of the time of a frame (at most 10 %).
- **R16** passes, and **R18** fails as before. The console has no script error.
