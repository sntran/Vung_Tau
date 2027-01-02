# Plan 0040: models with a finished surface

| Field | Value |
|---|---|
| Status | In progress (2027-01-02): steps 1 and 2 (report 0040). Approved (2027-01-02) |
| Depends on | Plans 0036, 0037, and 0038, with the corrections of audit 1 in report 0038 |
| Branch | `feat/0040-finished-models`, one step after the other |
| Changes | Plan 0026, D5 (who makes the models). Plan 0037, R16 and R20 (the forms of the vehicles and the goods). Plan 0039, step 3 (R12 and R13) moves to step 4 of this plan. |

## 1. Goal

The things near me look real and used. I see a xích lô, and I know it: the canvas, the spokes, the worn seat. A taxi has doors, handles, and dust. When I ride past, nothing changes its color or its shape.

## 2. Out of scope

- New rules for the traffic and for the people. The street lives now. This plan changes how it looks.
- The faces and the clothes of the people.
- The trees, the shop fronts, and the surfaces of the street: plan 0039, after this plan.
- The plain walls of the tall houses at Thùy Vân.
- Another game engine.

## 3. What I found (2026-12-30)

I compared our models with models that artists made, and I tried two corrections (branch `spike/0040-finished-models`).

- **No finish.** Our Super Cub has 23 688 triangles. That is enough. But each part has one flat color. The models of artists have four pictures: the color with dust and wear, the relief, the shine, and the dark corners.
- **Not enough shape.** The body of the xích lô in the traffic has 1 536 triangles.
- **No photo.** 29 of our 61 drawings have no photo in `sources`. All the vehicles that are not motorbikes, and all the goods, are in this list.

![The trial, on the web renderer with the preset Low](0040/before_after.jpg)

The first and the third picture show the game of today. The second one has a new xích lô. The last one has the same Cub, with a finished surface.

![The new xích lô, not in the game](0040/xich_lo_studio.jpg)

| The trial | Value |
|---|---|
| The finishing step for the Cub, 2 processors, no graphics card | 5 minutes |
| The new xích lô | 28 742 triangles (the body of today: 1 536) |
| The file of one model, with three pictures of 1 024 pixels (JPEG) | 2.2 MB to 2.4 MB |

**The faults of the trial. They must not be in the game:**

- I had no photo of a xích lô. I drew it from what I know.
- The glass of the headlight of the Cub is black.
- The metal is light blue, as the sky. The models of today have this fault too.
- The wheels and the pedals do not turn, because each model is one piece.
- There is only one form, and it is too heavy for a street with many vehicles.

## 4. Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | The order of the work on a model is: the photos, the shape, the finish, and then a look in the street beside the photo. | The models with photos (the hotels, the walls) look better than those with none. |
| D2 | The finish is one tool for all the models, with one recipe for each material. | I do not want to paint 61 models by hand. |
| D3 | The game can use ready-made models that do not come from World. The license must be CC0 or CC BY. | The repository is public, so a license that does not let me give the file to others is not possible. Renderpeople and most paid models are out for this reason. |
| D4 | World and this game make the things that nobody else has: the xích lô, the xe lam, the xe ba gác, the carts. | I do not expect a good ready-made model for most of them. I did not look for each one. |
| D5 | The light forms for far away come from the near form, with its colors. | So I see no change when I come near. |
| D6 | The rules of the traffic do not change in this plan. When a test of the traffic fails, and the new models are not the cause, write it in the report and go on. | The last two plans needed many days for the traffic. This plan is for the look. |
| D7 | The builder stops after step 2 and shows me the pictures. | I can judge a look only from a picture. If the first two models are wrong, the others would be wrong too. |

## 5. Requirements

**Step 1: the tool**

- **R1.** `tools/finish/` makes the finished form of a model. Start from `tools/finish/finish.py` of the trial branch. The recipes are data (`data/look/finish.json`): paint, chrome, steel, rubber, vinyl, canvas, wood, plastic, and glass. Each recipe has an age, from new to old.
- **R2.** The tool takes a GLB of World, of this game, or of another source. It gives three forms:

  | Form | For | Triangles | Pictures |
  |---|---|---|---|
  | near | The nearest things, at most 12 m from me on Low | At most 12 000 on Low, 30 000 on Medium and higher | Color, relief, and one picture for shine, metal, and dark corners. At most 1 024 pixels |
  | low | The level of the traffic today | As today (at most 2 750) | One picture with the colors of the near form, at most 256 pixels |
  | far | The card of today | – | Made from the near form |

  The fine shape of the heavy form goes into the relief picture of the near form.
- **R3.** The wheels, the pedals, the front wheel of a motorbike, and the drivers move as today. A wheel has its place in the picture too. Today `vehicle.gdshader` gives a wheel no picture.
- **R4.** The metal in the shade is grey, and not blue: in CIELAB, its b* is between -8 and 8 at 14:00 (status Check). Glass is not black, and a lamp looks like a lamp.
- **R5.** The same input gives the same files. CI does not bake the models again. It compares the hash of the sources with the files, as for `assets/town/fronts.json`.

**Step 2: the first two models, and then a stop**

- **R6.** Before the shape, each model has three photos or more: the front, the side, and one from an angle. They are in `sources` of its drawing, with their licenses. The workflow "Reference photos" gets open photos from Wikimedia Commons. My own photos (Q1) come first.
- **R7.** The Super Cub, in the three places where it is: my scooter, the parked ones, and the traffic. Its colors stay as they are in the data.
- **R8.** The xích lô. It is plain, with no decoration and no bright color (`docs/content/culture-notes.md`). Start from `tools/finish/xich_lo.py`, and correct it with the photos. It works as it waits in the shade, as it rides, and with its goods, also with the hood folded.
- **R9.** A sheet for each model (`docs/playtests/0040/`): the photo, the model of today, and the new model, at 2 m, 5 m, 15 m, and 40 m, in the sun and in the shade, on the web renderer with Low, and on Medium. Then stop, give me the sheets, and wait for my answer.

**Step 3: the other vehicles and the goods**

- **R10.** In this order: the taxi (sedan and 7 seats), the mini truck, the xe lam, the xe ba gác, the Dream and the scooter, the van, the tourist car, the bicycle, and then the goods: the refrigerator, the wardrobe, the foam box, the trays of eggs, and the others.
- **R11.** A car has gaps between its doors, handles, wipers, lamps with glass, tires with a profile, and a number plate that no person can read as a real one. I can see through its windows.
- **R12.** The xe lam has the narrow front of a Lambro: one front wheel under a round cover, and one headlight on it. Now it looks like a camper van. The refrigerator comes in its box of cardboard, or it has a white door with a handle. Now it looks like a wardrobe.
- **R13.** No model shows a brand, a logo, or the name of a company. A ready-made model loses its logos before it comes into the repository.
- **R14.** Each ready-made model has its author, its license, and its link in `assets/CREDITS.md`, and in the credits of the game.

**Step 4: the things at the curb**

- **R15.** On 100 m of Lê Lợi at the start point `le_loi`, the things within 5 m of my way get the same work: the power pole with its boxes, the bundle of wires, the carts, the plastic tables and stools, the crates, the parasols, and the bins. Then the same models go to the other streets.
- **R16.** R12 and R13 of plan 0039 are in this step: no plain box that is larger than 30 cm within 5 m of my way, and four kinds of carts (hủ tiếu, bánh mì, nước mía, and fruit), each with its seller at its hours.

## 6. Budgets

| What | Limit |
|---|---|
| Low, each view of PT-69, PT-94, PT-99, PT-104, and the new play tests | 600 draw calls, 300 000 triangles |
| Near forms at the same time on Low | 3. The others show the low form |
| Low, one view, with the near forms | At most 36 000 triangles and 12 draw calls more than before this plan |
| The video memory on Low | At most 60 MB more, and at most 1 024 MB in all |
| The heaps on the web (PT-85) | At most 1 000 MB, as now. The last value was 948 MB, so the pictures of a near form load only when it comes near |
| Web, the start pack | At most 1 MB larger. The near forms go into the pack `models` |
| Web, the pack `models` | At most 20 MB larger, and at most 1.5 MB for each model |
| Web, the middle frame time of the ride of PT-99 | At most 5 % longer |
| The shade on the web | It does not change: on Low, the near forms cast the simple shapes of today |

If a limit and the look do not go together, stop and write it under "Open questions". Do not make the look worse in silence.

## 7. Play tests

The builder takes the next free numbers.

- **`finished_models`.** It makes the sheets of R9 for each model. It fails when a model has a surface with no picture, a black lamp, or blue metal (R4).
- **`near_forms`.** I ride and walk past ten vehicles on Ba Cu and on Lê Lợi at 17:00. No more than 3 near forms show on Low. When a form changes, the mean color of the vehicle in the picture changes by at most 6 in CIELAB, and its outline by at most 5 % (status Check). The wheels turn in each form.
- **`curb_things`.** I walk the 100 m of R15 and look at each thing from 1 m, 2 m, and 5 m.
- PT-56, PT-57, PT-85, PT-94, PT-95, PT-99, PT-104, PT-106, PT-107, PT-108, and PT-110 to PT-113 pass.

## 8. Acceptance

1. The play tests pass, and the budgets hold.
2. I see the sheet of a model, and I do not find the game at once.
3. I know each vehicle from its shape, before I see its color or its load.

## 9. Open questions

The builder uses the last column until I answer. My approval of this plan is also my approval of its values with the status Check.

| # | Question | Until I answer |
|---|---|---|
| Q1 | Which photo shows a xích lô as I remember it? | Open photos of plain xích lô of the South, with no tourists |
| Q2 | Which ready-made models do I want? | None. The builder can propose some, with the link and the license, and I get the files |
| Q3 | Are the words of the seven cards of the rare sights right (`data/street_sights.json`)? | They stay, with the correction of D-0038-02 |
| Q4 | How wide was Thùy Vân, and which trees stood there? | The photos of 2014 and 2015 (D-0038-01) |

## 10. Sources

- The trial: the branch `spike/0040-finished-models` (`c792ff3a`). Take ideas and code from it. Do not merge it.
- The counts of the drawings: `data/world/drawings/` at `84bce437`.
- The video of a street of Sài Gòn in another engine: a file that I got on 2026-12-30. It is not in the repository. Its credits name ready-made models and the map of OpenStreetMap.
