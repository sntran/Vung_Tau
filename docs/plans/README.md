# Plans

A plan describes one block of work. The builder builds only what an approved plan describes.

## Status values

| Status | Meaning |
|---|---|
| Draft | The architect writes it. Do not build it. |
| Approved | I approved it. The builder can start. |
| In progress | The builder works on it. |
| Built | All unit tests and play tests pass. The architect audits it. |
| Done | The architect audited it, and the builder corrected all defects. |

## Plan file format

Each plan has these sections:

1. Status, branch, and dependencies.
2. Goal: what the game has at the end.
3. Out of scope.
4. Decisions, with the reason for each decision.
5. Requirements, numbered `R1`, `R2`, and so on.
6. Play-test scenarios, numbered `PT-01`, `PT-02`, and so on.
7. Acceptance criteria.
8. Open questions.

The builder writes questions and answers under "Open questions". The builder does not change the requirements. To change a requirement, the architect writes the change and I approve it.

## List of plans

| Number | Name | Status |
|---|---|---|
| 0001 | [Foundation and the walkable hẻm](0001-foundation.md) | Built |
| 0002 | [First-person walking](0002-first-person.md) | Built |
| 0003 | [Voices and the phone](0003-voices-and-phone.md) | Done |
| 0004 | [Desktop and the house detail kit](0004-desktop-and-house-detail.md) | Built |
| 0005 | [Real geography of Vũng Tàu](0005-real-geography.md) | Done |
| 0006 | [People](0006-people.md) | Approved |
| 0007 | [Who you are: the passport and the forms of address](0007-who-you-are.md) | Approved |
| 0020 | [Real trees](0020-real-trees.md) | Built |
| 0008 | [Known structures](0008-known-structures.md) | In progress |
| 0009 | [Houses on the lots](0009-houses-on-the-lots.md) | In progress. Phases 1a, 1b, and 2 are done, and phase 3 started (the status of the plan). The lots and the houses of the data (`look=data`, report 0009, section 11) are in `main` since 2026-12-12 (the merge `3adc0ac9`, with plan 0032). PT-37: way a (my decision, 2026-12-10, report 0009, section 11.5). The corrections of D-0032-02 and D-0032-05 of report 0032 are in `main` since 2026-12-13 (the merge `f4794c85` of `fix/0032-report-1`). D-0009-28 is corrected (2026-12-13): the body of the player is not in the air after a step up. |
| 0026 | [Showcase: Bãi Trước](0026-showcase-bai-truoc.md) | Built (2026-11-21). Open (report 0026, section 12.5): D-0026-46 to D-0026-48, my review of the sheets (Q29), and R19 (with plan 0021). |
| 0023 | [Models from World](0023-models-from-world.md) | In progress |
| 0027 | [The construction is in the game](0027-construction-in-the-game.md) | Approved |
| 0018 | [The scooter, part 1: ride, the real clock, and the controls on a touch screen](0018-scooter.md) | Built (report 0018). D10 to D13 (the stick gives the speed, the tight turn, the hint, the name of the road) are built, and audit 3 of 2026-11-26 found no defect. In `main` since 2026-12-12 (the merge `3adc0ac9`). It waits for my ride on my phone. The traffic of the later parts starts in plan 0032. |
| 0028 | [The weather of 2019](0028-weather-of-2019.md) | Approved |
| 0029 | [Small Vũng Tàu: the illustrated map](0029-small-vung-tau.md) | Draft |
| 0030 | [The phone looks and works like a real phone](0030-the-phone.md) | Approved |
| 0031 | [The web build loads in steps](0031-web-load.md) | In progress. Steps 1, 2, and 4, D11 to D16, and D19 are built (report 0031); D17 and D18 are in progress. In `main` since 2026-12-12 (the merge `3adc0ac9`); CI was green two times on the head of the branch before the merge (D-0031-06). On the web R18 and R19 are out of reach (section 9, round 4); R16 passes on Ba Cu with `look=data` (`docs/web/load.md`, the build of `fix/0032-report-1`, in `main` since 2026-12-13). Q6, the threads, and the start of the game wait for my decisions. |
| 0032 | [The streets are alive: traffic and walkers with boids](0032-streets-alive.md) | In progress (2026-12-07). Approved (2026-12-06). R1 took way B, the port of boids in GDScript (`docs/sim/test.md`). R1 to R12 are built (report 0032, audit 1 of 2026-12-08). In `main` since 2026-12-12 (the merge `3adc0ac9`), with the corrections of PT-37 (way a, D-0032-01), the walkers (D-0032-03), and the horns (Q7). The corrections of D-0032-02 and D-0032-05, and the measures of D-0032-04 (its limit of 8 vehicles in view is out of reach), are in `main` since 2026-12-13 (the merge `f4794c85` of `fix/0032-report-1`). The new count of PT-93 (Q8) and the count of the vehicles in the view of PT-90 (D-0032-09, with no failure until Q1) are in `main` since 2026-12-13. D-0032-08: SlideRule 5.8.1 also refuses the lidar requests with no account. Q2, Q5 (Ba Cu has 12 m of asphalt), Q6, Q7, Q8, and Q9 to Q14 (the middle lines and the widths of the streets, report 0035, D-0035-05) and Q3 (the houses of the data are the default look) have my answers; Q1 and Q4 wait for them. The corrections of D-0035-05 to D-0035-10 are in `main` since 2026-12-22 (the merge `f0a423a7` of `fix/0035-report-3`). The branch `fix/0032-street-lines` has Q3, Q9 to Q14, and the corrections of D-0035-11 to D-0035-14 (report 0035, audit 5). They are in `main` with the merge of this branch (2026-12-23). |
| 0033 | [The game takes the new World: people who walk, and light that follows the hour](0033-new-world.md) | In progress (2026-12-13). Approved (2026-12-12). Q1 has my answer: the new file, and a request to World. R1 to R6 are built (section 9, 2026-12-14): the lock of World `e22e001`, the clips at the speed of the boid (PT-96), the sets of people with one atlas, the light of the hour (PT-97), and the budgets. Report 0033, D-0033-01: the corrections of the slide of PT-96 (section 9, 2026-12-15). In `main` since 2026-12-15 (the merge `525f2f89`); CI was green two times on the head of the branch before the merge. Five requests to World (W1 to W5, `docs/world/new-world.md`). Acceptance 2 (the walkers on my phone) waits for me. |
| 0034 | [The game moves to Godot 4.8](0034-godot-4-8.md) | Done (2026-12-19), but for D-0034-04 (report 0034, audit 2: one frame of PT-37 with no ground under the eye in one CI run; the cause is not known). In `main` since 2026-12-19, with the correction of D-0034-01: the merge `82f797e6` of `chore/0034-godot-4-8`; CI was green two times on the head of the branch before the merge. Approved (2026-12-14). R1 to R4 are built, with the corrections F1, F2, and F3 (`docs/engine/godot-4-8.md`). Two numbers of D2 are worse by more than 15 % (PT-96 and R16 on Bãi Trước). My decision (2026-12-18): I accept the two numbers (report 0034, D-0034-02 and D-0034-03). |
| 0035 | [The game takes World plan 0022](0035-world-plan-0022.md) | Done (2026-12-20). In `main` since 2026-12-20: the merge `014939e7` of `feat/0035-world-plan-0022`, after my look at the pictures of R4 (report 0035, audit 1). Approved (2026-12-19): the lock to World `82a4a77` (the colors of the clothes, `mix world.set`, one file for each photo of a set) |
| 0036 | [The whole town has streets](0036-whole-town.md) | Done (2027-01-02): steps 1 to 5 (report 0036), with the audit in report 0038, section 6, and its corrections in section 7. Approved (2026-12-23) |
| 0037 | [The look of the streets, and more vehicles](0037-the-look-and-the-vehicles.md) | Done (2027-01-02): steps 1 to 6 (report 0037), with the audit in report 0038, section 6, and its corrections in section 7. Approved (2026-12-24) |
| 0038 | [How people use the street](0038-how-people-use-the-street.md) | Done (2027-01-02): steps 1 to 5 (report 0038), with audit 1 and its corrections D-0038-01 to D-0038-07. Approved (2026-12-24) |
| 0039 | [Leaves, shop fronts, and the things near me](0039-leaves-shop-fronts-and-near-things.md) | Draft (2026-12-27). It comes after plan 0040, and its step 3 is in plan 0040 |
| 0040 | [Models with a finished surface](0040-models-with-a-finished-surface.md) | Draft (2027-01-01) |

## Proposed order of the next plans

The order can change. A number is only a name: plans 0020 to 0023 were added after 0019, and they come earlier in the order.

| Number | Name | Content |
|---|---|---|
| 0003 | [Voices and the phone](0003-voices-and-phone.md) | Done. People speak aloud in Vietnamese with subtitles. The traveler's phone has Listen (transcribe and translate), Lens, Messages, Sổ tay, Clock, and Settings. It replaces the talk panel and the 2D sheets. |
| 0004 | [Desktop and the house detail kit](0004-desktop-and-house-detail.md) | Built (all defects fixed; I try the macOS and Windows builds after plan 0008). Desktop becomes the main platform, with the Forward+ renderer and quality presets. Tube houses get depth, brick under plaster and paint, wear, and the clutter of a real street. |
| 0005 | [Real geography of Vũng Tàu](0005-real-geography.md) | Done. The real ground, hills, coast, beaches, sea, and roads, from OpenStreetMap and the Copernicus elevation data. |
| 0023 | [Models from World](0023-models-from-world.md) | Approved on 2026-11-06. The game gets its 3D models from [World](https://github.com/sntran/World), my one repository of models for all my projects, pinned to one version. The first models: scooters, AC units, ceiling fans, and the morning exercise at Bãi Trước. The catalog of every model that the game needs, with the details, and the list of requests to World. |
| 0006 | [People](0006-people.md) | Approved. The person models wait for the people of World (plan 0023, D6, Q4); the game part stays. People with real bodies, faces, hair, and clothes, made by code with MPFB 2. Library animations, head and eye movement, blinks, faces for each line, and lip sync from the voice audio. |
| 0007 | [Who you are](0007-who-you-are.md) | Approved. Cô Nga asks for a photo of the passport for the police registration. The player sets the age and the gender. People address the traveler with the correct kinship words (con, em, anh, chị, chú, cô…), and the traveler answers with the correct words. |
| 0020 | [Real trees](0020-real-trees.md) | Built. Trees made by code in Blender, with real leaves near the player and simpler forms far away: coconut palms at Bãi Trước, bàng, casuarina, phượng vĩ, hoa sứ, palms, the street shade trees, and the hill forest. They move in the wind and follow the season. |
| 0008 | [Known structures](0008-known-structures.md) | Approved on 2026-11-06. Tượng Chúa Kitô Vua, Hải đăng, Bạch Dinh, Tượng Đức Mẹ Bãi Dâu, Miếu Hòn Bà (with its gate and the old bunkers), Chùa Tam Bảo, the ferry pier near Bãi Trước, Cảng Cầu Đá (the old French stone jetty on Hạ Long), Nhà thờ lớn Vũng Tàu and Tượng đài Trần Hưng Đạo on Trần Hưng Đạo, the temples and pagodas on the slope above Hạ Long, the park of Bãi Trước, the main bus station, the old markets (with chợ Xóm Lưới), the big roundabout, Ngã Năm, and others that I name. Made by code from their real outlines and sizes. |
| 0009 | [Houses on the lots](0009-houses-on-the-lots.md) | Approved on 2026-11-16. Changed on 2026-11-21: the whole town first, then the hẻm and the streets near chợ Xóm Lưới; the details of plan 0026 wait for the town (report 0026, section 12.5). A house generator that uses the kit of plan 0004 and puts houses on the lots between the roads. Houses are not in line: they face in different directions, with different depths, back extensions, and roofs at many heights. The real homestay hẻm (Hẻm 2 Hải Đăng) replaces the test street: only homes, the slope of Núi Nhỏ on one side with some houses on it, one row of houses on the other. The homestay is on an empty lot on the slope side, with terraces behind it for the garden of plan 0022. The shops and the people of the test street (Cô Sáu, Bác Hà, Cô Út, the cà phê cóc, the bánh mì and hủ tiếu gõ carts) move to the streets near chợ Xóm Lưới. Bà Tư and cô Nga stay at the homestay. The street is lived in, as in the game Long Quan Returns: rows of parked scooters on the sidewalks and in front of each house at night, low stools, people who sit, eat, and talk on the sidewalk, hammocks, cờ tướng, laundry, plants, and bird cages (plan 0023, sections 9.3 and 9.4). The houses and their parts come from World (plan 0023, D8). The houses use public data of 2019: [Google Open Buildings 2.5D Temporal](https://sites.research.google/gr/open-buildings/temporal) gives where buildings stood and how tall they were each year from 2016 to 2023 (about 4 m, CC BY 4.0 or ODbL), so the town is as it was in 2019, with no newer towers. Section 3 of the plan lists all the sources of the data (2026-11-18): the models of the ground under the trees and the roofs (GEDTM30, DeltaDTM), the lidar points of ICESat-2 and GEDI from SlideRule (no account), the checks of the heights and of 2019, and the sources that the game does not use. |
| 0010 | Arrival | The game opens on a coach bus at about 17:00 on Tuesday 22 January 2019. A title card covers the trip from Tân Sơn Nhất airport. Then the player sits at a right window seat and can look around but not walk, for the last kilometer (about 60 to 90 s): Đường 2 Tháng 9, the Ngã Năm roundabout, and Núi Lớn at the end of Lê Hồng Phong in the low sun. The ride is the loading screen: the map loads in front of the bus. Cô Nga texts, and the bus helper calls out the stop, so the player meets the phone and the Listen app at once. At Bến xe Vũng Tàu the player stands up, walks down the aisle, and steps out. A second game can skip the ride. Then the player can walk anywhere, or take a taxi or a ride from a ride app (a fictional app, not a real brand) to the homestay. At the door, the traveler shows the passport, and cô Nga registers the stay. It needs the houses of 0009, the traffic of 0018, the Tết streets of 0021, and a bus from World, so I build it late. |
| 0011 | Phở shop | Sit at the table. Order with the cuts ("một tô phở tái nạm gầu bò viên"), the extras, the herb plate, the sauces, eating, and paying. Port the flow from `docs/prototype/hem-2d.html`. |
| 0012 | Cà phê cóc | Order "đen đá", "sữa đá" or "nâu đá", "bạc sỉu". Watch the phin drip. |
| 0013 | Homestay meal | Eat with the host family. Home dishes and strong-smelling sauces. I name the dishes. |
| 0014 | Street snacks | Bánh mì at dawn, bánh khọt, hột vịt lộn, hủ tiếu gõ at night. |
| 0021 | Tết | The two weeks before Tết and the first days of the year (day 1 to about day 22). The markets sell Tết items. Houses decorate. The flower market at Bãi Trước sells hoa mai, hoa đào, and other plants, and people carry them home. The family makes bánh tét (and a Northern neighbor bánh chưng): the old way over a wood fire through the night, or a new way, or they buy them. Ông Táo on day 7, the five-fruit tray, giao thừa on the night of day 14 (30 Tết), lì xì, and the quiet streets of Mùng 1. Facts in the culture notes, section Tết. |
| 0015 | Beach mornings and evenings | Morning exercise, the boats moored all over the bay, the fishermen near the rocks at the south end, the flat rocks at low tide, the fish, and the evening swim of the families at the main beach, with rented swim rings. The evening on the coast road. Two ideas from [Sand](https://github.com/av/safe-sand) (a sand simulator for a phone screen; no license, so we take the ideas only, not the code): (1) **sand that gives way**: a small grid of sand heights round the player, a few meters wide, where sand stays until it is too steep and then slides. It gives footprints that the waves fill, a name written in the wet sand with a finger, and a hole or a small sand castle that children make. (2) **sounds from movement**: the sound of the steps on dry sand, wet sand, and gravel comes from how much sand moves (many small clicks when it slides, silence when nothing moves), not from one recording that repeats. |
| 0016 | Hòn Bà at low tide | Check the tide, walk the rock path to Miếu Hòn Bà, and come back before the sea covers it. Locals warn the player about the time. |
| 0017 | Afternoon on the Vi Ba road | Jog or ride up Núi Lớn in the afternoon. Stop at Chùa Tam Bảo to watch the monkeys (and keep your bag closed). At the top, eat sữa chua and trứng lòng đào. |
| 0024 | The cable car to Hồ Mây | Ride the cable car from Trần Phú up Núi Lớn to Hồ Mây, the park and resort on the top, and see Bãi Trước and the town from above. The facts and the 2019 state are in the culture notes (section Vũng Tàu). |
| 0018 | [Scooter](0018-scooter.md) | Part 1 (Approved, 2026-11-23): ride any scooter that is parked in the street, the clock at the speed of real time, and the joystick that shows on a touch screen. Later parts: rent the scooter of the homestay from cô Nga, wear a helmet, pay for parking, and traffic. Ride along the coast in the evening, and up the Vi Ba road. |
| 0022 | The homestay garden | A small farming game on the terraces behind the homestay: small terraced rice fields (like ruộng bậc thang, but smaller), vegetables and herbs, five fruit trees (mãng cầu, đu đủ, chuối, xoài, dừa), a small fish pond, and a few animals (chickens and pigs). The player plants, waters, picks, and feeds the animals and the fish with Bà Tư, and the food goes to the family meals and the Tết tray. |
| 0019 | Release | Signed desktop builds (Windows, macOS, Linux), signed Android and iOS builds, store pages, privacy text. |
