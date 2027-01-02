# Plan 0036: the whole town has streets

| Field | Value |
|---|---|
| Status | Done (2027-01-02): steps 1 to 5 (report 0036), with the audit in report 0038, section 6, and its corrections in section 7. Approved (2026-12-23) |
| Depends on | Plan 0009 (the town and the houses), plan 0018 (the scooter), plan 0032 (the traffic). The branch `fix/0032-street-lines` goes into `main` first. |
| Branch | `feat/0036-whole-town`, one step after the other |
| Changes | Plan 0009, phase 3: the whole town gets fronts now, not one street at a time. Plan 0032: the traffic goes to all the streets. |

## 1. Goal

I ride a scooter through all of Vũng Tàu, and each street looks like a street. The houses have fronts, the shops are open, the ground is paved, and there is traffic. No building is a plain box, no building stands on a road, and I cannot ride through a house.

The town does not have to be exact now. I correct streets and places later, one at a time.

## 2. Out of scope

- The true front of each house. A front of this plan has the status "Check".
- New models of World. The builder uses the house kit of the game (plan 0004) and the models that the game has.
- People to talk to, food, the weather, and Tết.

## 3. What I measured (2026-12-23)

The town (`data/geo/build/town/`, on `261f096e`):

| What | Value |
|---|---|
| Buildings | 46 239. A front to a street or to a hẻm: 45 818 (99.1 %) |
| Lots of about 4.8 m on these fronts | 124 310, of these 46 994 on a street with a name |
| Short side of a building | 3 m to 7 m: 51 %. 7 m to 15 m: 35 %. More than 15 m: 12 % |
| Buildings within 60 m of a point of a road | Median 19, 95 % of the points have at most 50 |
| Buildings with more than 4 m² on the asphalt of a road | 2 742. More than half of the building: 78 |
| Roads for vehicles | 646 km. The traffic has 40.9 km of lanes, in the center and at Bãi Trước |
| Places with a kind (`data/city/places.json`) | 14 095 |

The town never frees a chunk: `TownField` makes the chunks near the camera and keeps them. Its boxes have no collision.

A trial is on the branch `spike/0036-town-fronts` (`d4fdd53d`): `tools/geo/spike_fronts.py`, `scenes/world/spike_facade.gd`, and two shaders. It gives a front to each building with 11 shared meshes of 20 to 200 triangles. On Low, at 1280 × 720, with `--look=old`:

| View | Draw calls: now, trial | Triangles: now, trial |
|---|---|---|
| Ba Cu | 264, 309 | 138 818, 172 418 |
| Nguyễn An Ninh | 181, 217 | 100 124, 129 810 |
| Trương Công Định | 240, 285 | 120 315, 150 677 |
| Nguyễn Hữu Cảnh | 121, 161 | 77 231, 106 223 |
| Hẻm 139 Huyền Trân Công Chúa | 185, 220 | 85 274, 115 622 |

In the 11 views, the trial adds at most 45 draw calls and 34 000 triangles. It put the parts of 2 774 lots in 62 ms, all together. A house of `DataLots` takes about 0.2 s in the phone measure of report 0035, audit 4.

![Four streets now and in the trial](0036/streets_now_and_trial.jpg)

The trial does not prove the web. I did not measure it in a browser, and it does not free the chunks.

## 4. Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | The whole town first, and exact later. | I want a town that I can ride through. |
| D2 | A house is made of shared parts: one ground floor, one part for each upper floor, and one roof. It is not one of a few whole houses. | The heights come from the data. A few whole houses give the same house again and again, as the three houses of World did on Trương Công Định. |
| D3 | The box of the town stays as the body of the house. The parts stand in front of it. | Nothing changes places when I come nearer. A building with a strange outline works too. |
| D4 | Far, a shader paints the front on the wall. Near, the parts come in front of it. The two use the same choice for each lot. | A house keeps its look. Far fronts cost no draw call. |
| D5 | The tools make the fronts, the lots, and the choices before the game runs. The game only reads and places them. | The web build has no threads. The start on Ba Cu became slow because the game builds each house itself. |
| D6 | The parts come from the house kit of the game, so that a new street looks as good as Lê Lợi. | The parts of the trial are simple boxes. They are only a proof. |
| D7 | Each step goes into `main` when CI is green two times on its head, and then to the web. The builder does not wait for my look between the steps. | We correct it later. |

## 5. Requirements

Do them in this order. Each step is one merge.

**Step 1: fronts on the whole town**

- **R1.** A tool of `tools/geo` finds the fronts and cuts them into lots of 3.6 m to 6.4 m. It writes the choices of each lot. At least 99 % of the buildings have a front. The wall that faces the street is never a plain wall, also at a corner.
- **R2.** The far level: the painted fronts of D4, to the range of the town. The side walls get stains and some small windows.
- **R3.** The near level: the shared parts, as MultiMeshes in cells. At least 8 ground floors, 8 upper floors, and 6 roofs. No two houses side by side have the same parts and the same paint.
- **R4.** The kind comes from the size, the height, and the places near it: tube house, low old house (nhà cấp 4) with a tile or metal roof, villa with a wall and a gate, hotel, office, school, and warehouse. A place of `places.json` gives a shop of its kind. A sign has the kind, never the real name (AGENTS.md, section 4).
- **R5.** The town frees the chunks that are far behind me.
- **R6.** The walls near me are solid, for me on foot and on the scooter.

**Step 2: one system**

- **R7.** The 12 streets of `lots.json` use the shared parts too. Their lots, heights, colors, and signs stay. `DataLots` does not build houses at run time any more. Take pictures of Lê Lợi and Ba Cu before and after, from the same places. If the street looks worse, the parts get better before the merge.
- **R8.** This step closes D-0035-13 (the slow start on the web).

**Step 3: the ground**

- **R9.** No building has more than 1 m² on the asphalt of a road. The tool cuts the outline back. It leaves out a building that is more than half on the road, and writes the list.
- **R10.** There is no bare soil between a sidewalk and a front, and each hẻm has a concrete surface. An empty lot can have soil and grass.

**Step 4: the life of the streets**

- **R11.** The traffic goes on all the roads for vehicles. The flow comes from the type of the road and the hour. The most vehicles of each preset stay the same.
- **R12.** Rows of parked scooters stand in front of the shops, the cafés, and the hotels. People walk on the streets with shops.
- **R13.** The streets with a name have electric poles, wires, and lamps.

**Step 5: the known places**

- **R14.** Each landmark with the status "Check" and no model gets a simple stand-in of the right size: chợ Vũng Tàu, chợ Xóm Lưới, chợ phường 1, nhà thờ Vũng Tàu, tượng Trần Hưng Đạo, ngã năm, vòng xoay lớn, bến xe, and chùa Tam Bảo. Use the notes in `data/city/landmarks/`. Do not copy protected photos.

## 6. Budgets

They hold after each step. If one does not hold, make the ranges or the parts smaller. Do not change the limit.

| What | Limit |
|---|---|
| Low, each view of PT-69 and of PT-99 | 600 draw calls, 300 000 triangles |
| Time to place the houses in a frame | 4 ms |
| Web, Ba Cu, first moment that I can move | At most 10 % later than `look=old` in the same workspace, on the same day |
| Web, heaps (R16 of plan 0009) | 1 000 MB, also at the end of the ride of PT-99 |
| Web, the traffic (D11 of plan 0032) | 10 % of the time of the frames |

## 7. Play tests

- **PT-99 `town_ride`.** A ride through the town, in parts that each fit in one phase: Bãi Trước, Ba Cu, Lê Hồng Phong, Nguyễn An Ninh, Bình Giã, Nguyễn Hữu Cảnh, Thùy Vân, Hạ Long, and Bãi Trước again, with the streets between them. One part goes through three hẻm. The scooter does not bump into a building on its lane. At each 100 m, the test counts the draw calls, the triangles, the memory, and the plain walls that face me within 60 m (at most 1 in 50). It saves a picture at each 500 m.
- **PT-100 `solid_town`.** I walk and I ride into the fronts of 20 buildings in different parts of the town. I do not go through one.

## 8. Acceptance

1. PT-99 and PT-100 pass, and the budgets hold.
2. I ride from Bãi Trước to Bãi Sau on my phone, through streets that I choose, and I see a town.

## 9. Open questions

- **Q1.** Which streets and places do I correct first? I answer after my first ride.

## Builder notes

The numbers and the pictures of each step are in `docs/playtests/0036-report.md`.

- **Step 1 (2026-12-24).** The near parts keep their tint in `CUSTOM0`, not in the color of the vertex: the renderer of the web showed them black and green. The web waits for the houses within 100 m before I can move. The start on Ba Cu was at its limit (+9.9 % of 10 %).
- **Step 2 (2026-12-24).** The lots of `lots.json` are lots of the town. `DataLots` has no houses any more. The start on Ba Cu is +6.3 %.
- **Step 3 (2026-12-24).** R9 was ready in step 1, because the fronts need the cut outlines. The paved ground is a picture in each chunk file. I added some things that R10 does not name: the steps of the ground on the roads are even, and no ground is over the asphalt of any road. PT-99 found them: a scooter stopped there. A third thing came from the pictures: the ground at the houses was up to 1.2 m over the street, and the sidewalk of Ba Cu had hollows. The build gives this ground the level of the street now (`roadside.py`).
- **Step 4 (2026-12-24).** The graph of the traffic has 15 668 lanes now (504 before). The file has its numbers in columns, and the game prepares the search for one tile at a time, when I come near. A dead end of a hẻm is an exit: a vehicle that ends there stands at its place while I see it. 377 streets have poles. 5 483 poles have their place from the street photos, and 6 845 are an estimate (one pole each 32 m). The parked motorbikes and the people are near me only: Low shows 8 people who walk, and 3 who stand. A person waits at the mouth of a small street until no vehicle comes, and does not go onto a wide one. On a narrow road, a vehicle that stands near me for 4 s while I stand too turns around and goes away: before, we waited for each other for ever. The graph also has points on the walls of the houses at the junctions: a vehicle that turns stays out of a house (PT-90 found a box 0.2 m² in one). On Low a new person comes only when the last frame has room for its triangles, as for the vehicles. With `--look=old` the town has no motorbikes and no people, as before.
- **Step 5 (2026-12-24).** Nine known places have a stand-in: chợ Vũng Tàu, chợ phường 1, chợ Xóm Lưới, nhà thờ Vũng Tàu, tượng Trần Hưng Đạo, ngã năm, vòng xoay lớn, bến xe, and chùa Tam Bảo. `data/city/stand_ins.json` has the kind, the sign, and the colors of each one. The map build takes the outline and the height from the box of the town, and takes that box out. The rest of the sizes are an estimate. The gate of chợ Vũng Tàu and the yard of the bus station had a box of the town before them: the build takes such a box out. When World makes a model of a place, I take its record out of the file, and the model takes its place. I need no new model of World for this step.
