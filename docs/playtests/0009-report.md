# Report 0009: Houses on the lots (interim)

| Field | Value |
|---|---|
| Plan | [0009 Houses on the lots](../plans/0009-houses-on-the-lots.md) |
| Branch | `feat/0009-houses-on-the-lots` at commit `a36c84e` (the last data run of the workflow "Buildings and lidar"; the last commit of the builder is `7d32458`) |
| Date | 2026-11-19 |
| Scope | Phase 1a: R1, R5, R5a, R5c, and R5d (the fetches and the reports). Nothing in the game changes. |

The pictures of this report are in [`0009/audit-2026-11-19/`](0009/audit-2026-11-19/).

## 1. Runs

| Check | Result |
|---|---|
| CI of `7d32458` | Pass: Test (8 parts), and the job "Get the buildings and the lidar". |
| `python -m pytest -q tools/geo/tests/test_buildings_tool.py` | Pass: 7 tests. |
| The data at the head (`a36c84e`) | Read here with Python: `buildings_2019.json`, `temporal.json`, `overture.json`, the four files of the lidar, and the map `temporal_2019_unmatched.tif`. |

## 2. What is correct

- The tools find the data of each source with no account: Overture Maps (56 359 outlines), the manifests and the tiles of Open Buildings 2.5D Temporal (cells `31` and `37`, 4 tiles for each year from 2016 to 2023), OpenStreetMap on 2019-01-22 (1 119 buildings), and SlideRule.
- The 2.5D rasters lie a few meters off the outlines, and the tool finds the shift of each year from the overlap and moves the outlines by it. This is a good find.
- `buildings_2019.json` has 52 379 buildings: 42 242 first show in 2016, 2 523 in 2017, 1 603 in 2018, 1 341 in 2019, and 4 670 have no year. 3 980 are out (their first year is after 2019). The median height is 6 m, and 90 % are under 10.5 m. These numbers are plausible for the town.
- R5c: ATL24 keeps only the photons of the sea floor (class 40), and `ortho_h` is no longer turned over the geoid two times (`7d32458`).
- R5: `data/geo/LICENSE` has a note for each new source, and it says which license of Open Buildings the game uses.

## 3. Defects

### D-0009-01: The data at the head is from a run that lost data (high)

The workflow ran again on the push of `7d32458` (its trigger is a push that changes a tool) and committed `a36c84e`. That run gave less data than the run before it, and it replaced the files:

| File | `86f606a` and `7d32458` | `a36c84e` (the head) |
|---|---|---|
| ATL03, ground photons | 896 655, the years 2018 to 2026 | 383 425: 0 rows for 2021, 2022, 2023, and 2025, and no time for 2026 |
| GEDI L2A | 1 122 shots | 188 shots |
| ATL08 | 4 745 segments | 10 680 segments |
| ATL24 | 32 929 photons | not fetched ("no time"); the file of `7d32458` stays |

The report of the builder and the notes in the plan give the numbers of the first run, not the data at the head.

- A year that fails or that gets no time must keep the data of that year from the last good run. Keep the data of each product by year, and fetch only the years that are not there.
- A year that gives 0 rows where the last run had rows is an error. The report says so, and the job does not commit.
- A product with fewer points than its file fails the job, unless a person starts the run with an input that allows it.
- A unit test: a fetch with one year that fails keeps the rows of that year.

### D-0009-02: ATL03 has only the ground photons (medium)

`parms_for("atl03_ground")` asks only for `atl08_ground`. D10 and R2 need the photons on the roofs: the lidar is the check of the heights of the buildings ("Where a lidar photon of R5a falls on a roof"). Also fetch the photons of the classes `atl08_canopy` and `atl08_top_of_canopy` and the photons with no class, and keep only those over an outline of `overture.json` (to keep the file small). Then the report compares the height of each roof photon over the ground with the 2.5D height of its outline.

### D-0009-03: The reports of R1 and R5d are not complete (medium)

The builder notes say that some parts come later. Before phase 1a is done:

- **R1, the maps**: all the buildings, the ones of 2019, the ones that are out, and the places with a building in the raster of 2019 and no outline. The report has only a GeoTIFF of the last one. Make PNG maps that a person can look at, as in `data/geo/build/report.md`.
- **R1, the checks of the heights**: 3D-GloBFP, GHS-BUILT-H, `building:levels` of OpenStreetMap, and the roof photons of D-0009-02. None of them is in the report yet.
- **R5d, the lists**: the buildings that OpenStreetMap had on 2019-01-22 and the 2.5D data does not have in 2019, and the other way; and the buildings with a `start_date` after 2019. The report gives only the counts.

### D-0009-04: The 3.3 km² of "building with no outline" (medium)

This answers question 5 of the builder. I drew the map of 2019 (`no_outline_center.png`, `no_outline_bai_truoc.png`): gray is an outline of 2019, red is an outline that is out, and orange is a cell of 5 m that is more than half building in the raster of 2019 with no outline. There are two kinds of orange:

- **Thin bands along the sides of outlines.** These come from the shift: the raster and the outline do not agree to the last meter. They are not buildings.
- **Whole blocks with no outline**, mostly in the dense town east of Quang Trung. Overture Maps has no outlines for many small houses there. These are real buildings of 2019, and phase 2 (the far level of the whole town) will show holes there.

So the number 130 632 cells mixes the two. Measure only groups of cells that are 3 m or more from an outline, and at least 4 cells (100 m²) in one group. Give their count, their area, and a map. Then I decide how the town gets houses there (R1 says that a building of the raster with no outline is "Check").

### D-0009-05: The values of the presence and the heights (low)

This answers question 5 of the builder too.

- **The presence of 0.5** can stay for now.
- **8 pixels (2 m²) for a year** is too few for an outline of 50 m² to 100 m²: with a shift that is wrong by 1 m or 2 m, the pixels of the next house count. Use a part of the area of the outline (for example 30 %), with 8 pixels as the least.
- **The height of a building** is its value of 2019 only. The heights of one outline change by about 1 m from year to year (for example 5.5, 4.0, 4.5, 5.0, 6.0, 5.0, 3.5, 4.0 m): this is noise. Use the median of all the years from its first year on.

### D-0009-06: Large files in the repository (medium)

This answers question 4 of the builder. The branch adds about 64 MB of JSON (`atl03_ground.json` 26 MB, `overture.json` and `temporal.json` 20 MB, `buildings_2019.json` 16 MB), and its history also has the ATL03 file of the first run. If the branch goes to `main` as it is, each clone of the repository gets all of them, for all time.

- Keep the large raw files out of Git: a release asset of the repository (as `people-packs-1` of the people packs), with the SHA-256 of each file in a small manifest in Git. The tools and CI get them from the release. The workspace can download a release asset (AGENTS.md).
- Keep in Git only the small files that the build or a person reads: the reports, the maps, and a short form of the lidar (for example, for each 20 m of a track: the date, the median ground, the median roof, and the count).
- Make the history of the branch again before the merge to `main`, so that no large file goes into the history of `main`.

### D-0009-07: The sea floor of ATL24 and the mean sea level (a check for me)

R5c: ATL24 is 0.91 m over the intertidal heights (RMSE 2.06 m). The two sources do not use the same zero. ATL24 is over EGM2008 (the geoid), and the intertidal heights of plan 0005 are over the mean sea level of the tide model EOT20. In the South China Sea, the mean sea level is not at the geoid: the ocean models give a mean dynamic topography there. So much of the 0.91 m can be that offset, and not an error of either source. If that is so, the land of the game (Copernicus, over EGM2008) and its sea (over the mean sea level) have the same offset at the beach.

Before any change of the ground or the sea (R5b, phase 1b), compare the 0.91 m with a model of the mean dynamic topography (for example DTU22MDT or CNES-CLS22) at Bãi Trước, and write the result in the report.

## 4. The street photos (R5e, made on the branch of plan 0026)

See report 0026, section 9.4.

## 5. Status

Phase 1a is not done: D-0009-01 to D-0009-06. R5b (phase 1b) waits for plan 0026, as the plan says.

## 6. Audit 2: branch at `0038ab6` (2026-11-20)

The pictures of this audit are in [`0009/audit-2026-11-20/`](0009/audit-2026-11-20/).

### 6.1 Runs

| Check | Result |
|---|---|
| CI of `0038ab6` | Pass: run 302, 12 of 12 jobs. |
| The release `geodata-0009-1` | Each of the 48 files of the two manifests downloads in the workspace with `tools/geo/geostore.py`, and its SHA-256 agrees with the manifest. |
| The history of the branch | No file of more than 2.3 MB (`lidar_tracks.json`). |
| The data at the head | Read here with Python: the buildings of 2019, the 2.5D data of each outline, and the lidar of each product and year. |

### 6.2 What is correct

- **D-0009-01.** The lidar is kept by product and year, the guard is in the tool and its test, and the store has the data of the good run again (ATL03 ground photons 896 655, GEDI 1 122 shots). The report gives the numbers of the head.
- **D-0009-02.** 60 434 roof photons, and their check against the 2.5D heights.
- **D-0009-03.** The four maps, the four checks of the heights, and the lists of R5d.
- **D-0009-04.** The groups of at least 4 cells, 3 m or more from an outline: 2 714 groups, 98.5 ha. The map now shows whole blocks with no outline, not bands along the outlines.
- **D-0009-06.** The large files are assets of the release, with a manifest in Git, and the history of the branch has none of them.
- **D-0009-07.** ATL24 minus the intertidal heights is 1.02 m at Bãi Trước (0.88 m for all the points), and the mean dynamic topography of DTU22 is 1.16 m. So most of the offset is the height of the mean sea level over the geoid, not an error of a source. This is a good piece of work.

### 6.3 Defects

#### D-0009-08: 7 904 buildings of 2019 have no first year and no height (medium)

`buildings_2019.json` has 7 904 buildings with `first_year` null, and 7 902 of them have `height` null. Before D-0009-05 there were 4 670. The report does not say so: its median height leaves them out. My rule of D-0009-05 (30 % of the outline) did not say what to do when no year reaches it. In the 2.5D data, these buildings are of three kinds (`no_first_year.png`):

| Kind | Buildings | What it means |
|---|---|---|
| 8 pixels or more in a year up to 2019, but under 30 % of the outline | 2 116 | Most likely a building of 2019 (the old rule gave it a year). |
| 8 pixels or more only in a year after 2019 | 1 118 | Most likely a building after 2019: the old rule took it out, and now it is in 2019. |
| Fewer than 8 pixels in each year | 4 670 | The 2.5D data does not see it. The median area is 31 m² (70 m² for all the buildings). |

- The first year is the first year with 30 % of the outline. If no year has 30 %, it is the first year with 8 pixels or more. Its height is the median of its years from that year on.
- A building with fewer than 8 pixels in each year is not in `buildings_2019.json`. Write it in a list of its own with a map, with the status Check. A guess is not in the game.
- The report gives the count of each kind, and the heights with no null.
- A unit test for each kind.

#### D-0009-09: The guard keeps the ATL08 of a year that lost passes (medium)

ATL08 has 17 of the 30 passes of ATL03 of the same years. The years that the last run fetched (2018, 2021, 2025, 2026) have all their passes. The years that came from the earlier runs (2019 from `a36c84e`; 2020 and 2022 from `7d32458`; 2023 and 2024 from `a36c84e`) have one or two passes of four or five: 2020 has 3 segments for 48 543 ground photons of ATL03. The ATL03 ground photons get their class from ATL08, so ATL08 has these passes.

- A year is complete only when each product has the passes (the date and the track) that the other products of the same year have. The report gives the passes of each product and year, and the next run fetches each year that is not complete again.
- Fetch ATL08 of 2019, 2020, 2022, 2023, and 2024 again.
- A unit test: a year with fewer passes than ATL03 of the same year is fetched again.

#### D-0009-10: The new maps have no import file (low)

`buildings_2019.png`, `buildings_all.png`, `buildings_no_outline.png`, `buildings_out.png`, and `lidar_seafloor.png` in `data/geo/build/` have no `.import` file. The other maps there have one with `importer="keep"`. Without it, Godot imports each map as a texture and writes a new import file in the working copy. Add the import files.

### 6.4 Notes for the next phases

- **The zero of the heights (R5b).** The land of the game (Copernicus, over EGM2008) and its sea (the tide model, over the mean sea level) do not have the same zero: the mean sea level is about 1.0 m to 1.2 m over EGM2008 here (D-0009-07). So now the land is about 1.1 m too high against the sea. R5b uses one zero: the mean sea level. The heights over EGM2008 (the ground, the bare earth, ATL24, the lidar) take away the mean dynamic topography of DTU22 (1.16 m), and the report shows the beach of Bãi Trước before and after.
- **The banks next to the hall of report 0026.** In PT-71 the hall with the orange roof still has a slope of bare ground 3 m to 5 m high at each side. Copernicus is a model of the surface, with the buildings and the trees in it. The bare earth of D9 (phase 1b) is the correction for that; check the hall in PT-71 after it.
- **The heights of the buildings.** The checks do not agree: against the 2.5D heights, 3D-GloBFP is 3.70 m higher (median), GHS-BUILT-H is 3.95 m lower, and the roof photons are 1.22 m lower (RMSE 6.37 m). The roof photons are the only direct measure. I decide the heights of phase 2 from them.

### 6.5 Status

Phase 1a is not done: D-0009-08 to D-0009-10.

## 7. Audit 3: branch at `a6ffd2c` (2026-11-21)

### 7.1 Runs

| Check | Result |
|---|---|
| CI of `a6ffd2c` | Pass. |
| The data at the head | Read here with Python from the release `geodata-0009-1`. |

### 7.2 What is correct

- **D-0009-08.** 45 324 buildings of 2019 and 6 365 out, each with a first year and a height. The 4 670 buildings that the 2.5D data does not see are in the list `buildings_unseen`, with the status Check, and the build stops on a building of 2019 with no height.
- **D-0009-09.** ATL08 has the 30 passes of ATL03, and a year that loses a pass is fetched again.
- **D-0009-10.** The maps have their import files.

### 7.3 Defects

#### D-0009-11: Photons of clouds in the check of the roofs (low)

The RMSE of the roof photons went from 6.37 m to 17.55 m. The cause is one building: 5 photons of 2025-08-30 at 758 m over a roof of 6 m (clouds). Without the 10 differences of more than 50 m, the RMSE is 4.66 m. The other large differences are towers (a 2.5D height of 60 m to 90 m), where the photons fall on lower parts.

- Keep only the photons of a high signal confidence, and at most 150 m over the ground.
- Give the median and the median absolute difference with the RMSE, and give the towers (2.5D over 40 m) in a row of their own.

#### D-0009-12: A commit with another author (high, before the merge to `main`)

See report 0026, D-0026-43: the merge commit `8990b37`.

### 7.4 Status

Phase 1a is done when D-0009-11 and D-0009-12 are corrected. Phase 1b waits for plan 0026 to go to `main`.

## 8. Audit 4: phases 1b and 2, branch at `e3c983a` (2026-11-21)

The pictures of this audit are in [`0009/audit-2026-11-21/`](0009/audit-2026-11-21/). The sheets of PT-68 are on the branch in `docs/town/`.

### 8.1 Runs

| Check | Result |
|---|---|
| The merge of plan 0026 | `909901b` on `main`, a merge commit with my identity. The CI of `main` passes. Plan 0026 is "Built" and its status line names D-0026-46 to D-0026-48, Q29, and R19. |
| CI of `0184ded` | 15 of 18 jobs pass. Parts 5, 7, and 10 fail: PT-72 S1 (the box `hill`), PT-63 run 2, PT-33 run 2. |
| CI of `e3c983a` | The same three parts fail. Part 5 also fails PT-62 `cau_da_jetty` run 4: "the scenario takes more than 180 seconds", then "2 resources still in use at exit". The report of the builder does not have this (D-0009-21). |
| PT-68 `town_views` runs 1 and 2 (here) | Pass. The frames are the frames of the sheets. |
| PT-69 `town_budget` run 1 (here) | Low: 175 to 266 draw calls, 139 853 to 160 697 triangles, 730 MB to 737 MB of video memory. The same numbers as the builder. The report does not give the video memory. |
| PT-63 run 2 (here) | miếu Hòn Bà from 50 m: 44 %, as in CI. |
| PT-33 run 2 (here) | The same three values as in CI: 36 %, 0.61, 0.38. |
| PT-71 run 2 and PT-72 run 2 (here) | PT-71 passes. PT-72 S1 at 12:00 on Low: the saturation 0.06 from the photo, as in CI. |
| A walk of my own (here, Low, 10:00) | From the corner of S3 to the east along Trương Công Định and Phan Bội Châu to chợ Xóm Lưới: 80 m with the joystick, then five stops with a look ahead, to the left, and to the right ([`walk_s3_to_market.jpg`](0009/audit-2026-11-21/walk_s3_to_market.jpg)). |

### 8.2 What is correct

- **One zero for the land and the sea.** Each height over EGM2008 (Copernicus, GEDTM30, DeltaDTM, the lidar, ATL24) takes away the 1.16 m of DTU22 (`data/geo/ground.json`).
- **The half pixel.** The builder found that the ground of plans 0005 to 0026 was about 15 m west and north of its place: `rasterio.merge()` put the pixels of Copernicus on the edges of the box, and their centers are on whole arc seconds. At the correct place, the RMSE against the lidar ground goes from 4.50 m to 3.78 m. This is a good find.
- **The rule of the bare earth.** The choice of a model for each group by the RMSE against the lidar, the report with its maps, and DeltaDTM over 30 m as no data (not the value 30).
- **The boxes.** 45 324 boxes of `buildings_2019`, with the unseen buildings out, the walls that a neighbor hides, the roofs by the shares of the palette, and the colors read as sRGB. At the views of PT-69 on Low, a frame has at most 160 697 of 300 000 triangles. The range of 1 500 m comes from a measure (S5 had 299 733 triangles with 2 000 m).
- **The banks next to the hall** (section 6.4) are lower. 5 m behind the front of the hall, the ground at 25 m to 40 m to its sides was 4.5 m to 6.1 m over its level, and now it is 2.0 m to 4.1 m ([`hall_after_1b.jpg`](0009/audit-2026-11-21/hall_after_1b.jpg)). The rest is the slope of Núi Nhỏ, with no level for the lots at the sides of the hall: phase 3 (the lots) does it.
- **The photos of the views** have open licenses and credits, and the bus view says that it has no photo.
- The builder did not change a limit to make a check pass, and named each check that fails.

### 8.3 Defects

#### D-0009-13: The area of the showcase leaves out each building, also the buildings that nothing draws (high)

92 buildings of 2019 have their middle in the area of the showcase. The showcase draws 25 of them (16 under a model of World, 9 under a stand-in). The other 67 have no box and no stand-in ([`showcase_area_buildings.png`](0009/audit-2026-11-21/showcase_area_buildings.png), red). Commit `299621d` made this: "The area of the showcase draws its own buildings".

Among the 67 is the street of S3 to chợ Xóm Lưới. On my walk from the corner of S3, the first 80 m of Trương Công Định are empty ground, with Cảng vụ on one side (the walk, top row). This is the empty corner of my decision of report 0026, section 12.5, and phase 2 must correct it.

- Leave out a box only where a model, a stand-in, or a part of the showcase that a player walks on covers it (for example, more than 30 % of its outline). Else the box stays.
- A unit test: a building in the area with no model and no stand-in has a box. PT-72 S3 shows the boxes behind Cảng vụ.

#### D-0009-14: From Núi Nhỏ, the town stops at 1 500 m (high)

On Low the boxes stop at 1 500 m. Behind that line the ground pattern is a plain of pink brown, and the line shows (`docs/town/sheet_nui_nho_top.jpg`). The photo from the lighthouse shows the town to the coast of Bãi Sau, with its towers.

- In the direction of the frame of the lighthouse are 55 buildings of 45 m or more. 53 of them are farther than 1 500 m. Two of them are side by side in the middle of the frame, 90 m and 91 m high, 2.4 km away: the two towers of the photo.
- The towers are what make this view Vũng Tàu, and the lighthouse is on the hill of the homestay.

Correction:

- Each tall building (for example, 25 m or more: 191 in the whole area) shows to the end of the far range on each preset. Give the cost in PT-69.
- The far pattern of the town has the mean color of the boxes at its edge, so that no line shows. (Or a far level of the boxes, by blocks.)

#### D-0009-15: The boxes are too bright (medium)

The walls of the boxes have the colors of the paint of the palette: a mean value of 0.81, and 54 % are over 0.8. In the frame of the lighthouse at 12:00 the pixels of the town have a mean value of 0.73, against 0.60 in the photo, and 45 % are near white, against 18 % in the photo.

From far, a front is not its paint only: it has windows, balconies, shade, and the open ground floor of the shops. The photo also has many trees between the houses.

This is also a part of PT-33 run 2. In the view to the north from Núi Nhỏ, the boxes have a mean value of 0.78 and the far pattern 0.64 (the limit of the land is 0.40 to 0.55). So the report is not correct that the boxes do not cause these values.

- The far color of a wall is the mean of its front (with a share of dark for the windows and the ground floor).
- PT-68 compares the town of `nui_nho_top` with its photo: the mean value and the share of near white.

#### D-0009-16: Bàu Sen is not in the game (medium)

The photo from the lighthouse has the lake of Bàu Sen in the middle of the town. The game has no water on the land, and no plan has it (Bàu Sen, Bàu Trũng). The water areas of OpenStreetMap (`natural=water`) can be flat water at their level. Q9 asks where it goes.

#### D-0009-17: Núi Nhỏ keeps the model of the surface (medium)

ICESat-2 has 3 bins of ground on Núi Nhỏ, so each group of Núi Nhỏ keeps Copernicus, with the tops of its trees. On Núi Nhỏ (the cells over 20 m, in 700 m of its point), GEDTM30 is 3.1 m lower than Copernicus on average, and 10 % of the cells are 7.1 m lower or more. On Núi Lớn it is 3.9 m lower, and there the lidar chose GEDTM30.

The homestay, its hẻm, and the villas of phase 3 are on Núi Nhỏ, and the game puts its own trees on it. So the trees are two times in the hill.

- A group with fewer than 30 points takes the choice of the same land cover on the nearest zone with enough points (here Núi Lớn), and the report says so.

#### D-0009-18: Three views of PT-68 do not have the camera of their photo (medium)

- **Núi Lớn.** The photo is from the cable car over Bạch Dinh, to the south-east. The eye of the game is on the flat top, in a clearing, and the trees of its edge hide the town. The check counts 612 boxes "in the frame", because it counts the boxes in the frustum, also the boxes that do not show.
- **The Hải Đăng road.** The heading is 10°. From the eye, Núi Lớn is at 341°, so it is on the left of the frame. The photo does not have Núi Lớn, and it has the water of Bãi Sau on the right: its heading is about 30° to 45°.
- **The bus view** has no photo. The workflow "Street photos" (Mapillary, CC BY-SA 4.0) runs in CI and can make a contact sheet for this point.

Correction:

- The eye and the direction of each view come from its photo, as in the shots of plan 0026.
- The check counts the boxes that show (a ray or a depth test), not the boxes in the frustum.

#### D-0009-19: A crest of ground hides miếu Hòn Bà (medium)

The islet of Hòn Bà has an area of about 5 450 m² (about 80 m across). That is less than three cells of the 30 m DEM, so its shape is not data. From 50 m on the stairs, the stairs go up to a crest of ground and rocks, and the temple is behind it: the crest hides its lower half ([`mieu_hon_ba_50m.jpg`](0009/audit-2026-11-21/mieu_hon_ba_50m.jpg)). The ground of the islet moved 15 m with the half pixel, so the crest is now between the stairs and the temple.

- Keep the limit of 50 %.
- The ground from the top of the stairs to the temple is not higher than the base of the temple (as `level_places()` and `cut_stairs()` do for the other places).
- The sand at the sides of the stairs has the edge of a saw. Make it smooth.

#### D-0009-20: Square terraces in the ground of the town (low)

`terrain.remove_buildings()` (an opening with a square window, plan 0005) still runs after the bare earth. GEDTM30 has no buildings, so the opening only cuts each hump into a flat square.

On a profile of 1 km through the town north of chợ Xóm Lưới, 45 % of the cells are flat to 5 mm, with slopes of 1 m to 3 m between the squares ([`town_ground_squares.png`](0009/audit-2026-11-21/town_ground_squares.png)). Phase 3 puts the lots and the hẻm on this ground.

- No opening where the bare earth is used, or a round window that keeps the slope.

#### D-0009-21: A red part that the report does not have (low)

On the CI of `e3c983a`, part 5 also failed PT-62 (`cau_da_jetty` run 4, more than 180 s). The report said "I expect the same result". On `main` the same test took 838 s and passed; on the branch it took 851 s. So run 4 is near its limit.

- Split run 4 in two runs.
- The report names each part that fails.

### 8.4 The question of the builder: the limits

The builder asks if the limits of PT-33, PT-63, and the box `hill` of S1 stay, or if new limits come for the new ground. What I recommend:

- **PT-33: the limits stay.** They come from my photos (D-0005-09). D-0009-14 and D-0009-15 are the look of the town from the hills, and that look is the review of phase 2. Run PT-33 again after them.
- **PT-63: the limit stays.** D-0009-19 is in the ground of phase 1b.
- **PT-72, the box `hill` of S1:** this is the look of the hill, and it waits for the later pass of the look (report 0026, section 12.5). The values change near the limits from run to run (6 of 8 runs pass). Q8 asks what to do until then.

### 8.5 Questions for me

- **Q8.** Until the later pass of the look, does PT-72 stop the check of the box `hill` of S1 (it writes its values in the log, and the plan names it as open)? I recommend yes: the box is noisy, the photo of S1 is from 2014, and the villa of 2019 in the old box may be newer.
- **Q9.** Does the water of the land (Bàu Sen, Bàu Trũng, D-0009-16) come in phase 2 now? I recommend yes: it is small, and the view from the lighthouse needs it.
- **Q10.** The builder proposes the limits of the draw calls of PT-69: Low 600, High 2 000, as PT-73. R10 says that I approve them. Phase 3 adds the near houses, with up to 6 materials each (R7a).

### 8.5a Answers (2026-11-21)

- **Q8: yes.** Until the later pass of the look, PT-72 does not fail on the box `hill` of S1. It writes its values in the log, and the plan names the check as open.
- **Q9: yes.** The water of the land (D-0009-16) comes in phase 2 now.
- **Q10: yes.** The limits of the draw calls of PT-69 are Low 600 and High 2 000.

### 8.6 Notes for phase 3

- In phase 2 the boxes show from 0 m, with no collision, so on my walk I went through them. This is not a defect of phase 2: the near and mid levels come in phase 3 (R6), and then the far level starts after the mid range.
- With the town, S5 of PT-73 has 281 874 of 300 000 triangles on Low. Phase 3 has little room there.
- On the walk, the hẻm near chợ Xóm Lưới (Nguyễn Công Trứ, 3.5 m) has no road surface, and the ground between the boxes is bare earth. The hẻm and the lots of phase 3 give the floors.

### 8.7 Status

Phases 1b and 2 are not done: D-0009-13 to D-0009-21. Phase 3 waits for my look at the views of PT-68 after the corrections.

## 9. Audit 5: the corrections of audit 4, branch at `f521f15` (2026-11-22)

The pictures of this audit are in [`0009/audit-2026-11-22/`](0009/audit-2026-11-22/). The sheets of PT-68 are on the branch in `docs/town/`.

### 9.1 Runs

| Check | Result |
|---|---|
| Commits | `e137aac` to `f521f15`, 23 commits, all with my identity. |
| CI of `f521f15` | 16 of 18 jobs pass. Part 10 fails PT-33 run 2. The job "Models of World" fails: the factory of World answers HTTP 422 for the near level of `scooter_tay_ga_1` (D-0009-25). |
| CI of `main` at `d610863` (my report, no code) | Part 11 failed `soak` run 2 at 2400×1080: "the player left the floor or is in a wall", in the solid of the cart `Cart_mia` of the test hẻm (D-0009-26). The run of `c88908f` before it passed. |
| PT-68 run 1 (here) | Passes. 1 334 of 1 776 boxes in the frustum show from the top of Núi Nhỏ; 28 boxes are left out in the whole area. Bàu Sen shows. The town 0.59 and 3 % near white, the photo 0.61 and 16 %. No line at the end of the boxes (0.62 and 0.62). |
| PT-33 run 2 (here) | The same values as CI: `nui_lon_south_east` 39 % (40 % or more), `nui_nho_north` 0.58 (0.40 to 0.55). |
| PT-63 run 2 (here) | Passes: 56 % at 50 m. The stairs go up to the temple, and their sides are smooth. |
| My walk from S3 to chợ Xóm Lưới (here) | The boxes are along Trương Công Định now ([`walk_after.jpg`](0009/audit-2026-11-22/walk_after.jpg)). |

### 9.2 What is correct

- **D-0009-13.** 28 boxes are left out in the whole area of the showcase, not 92. S3 shows 7 boxes behind Cảng vụ, and my walk has houses along the street.
- **D-0009-14.** The buildings of 25 m or more show to 6 000 m on each preset, for 29 meshes and 2 434 triangles. The two towers of the photo of the lighthouse are in the view. My count of 191 was wrong: I measured the box from its base on the lowest ground, so a box on a slope was too high. The builder counts 166 buildings of 25 m or more, and that is correct.
- **D-0009-15.** In the frame of the lighthouse the town is 0.59, against 0.61 in the photo.
- **D-0009-16.** Bàu Sen, Bàu Trũng, and the other water of the land are in the game, flat at their level.
- **D-0009-17.** Núi Nhỏ takes the choices of Núi Lớn: on 91.9 ha the ground is 3.08 m lower on average. The builder also found pits of up to 90 m from DeltaDTM at the edge of its clip of 30 m. In audit 4 (section 8.2) I wrote that DeltaDTM over 30 m was correct; that was wrong, and this is a good find.
- **D-0009-18.** Each view has the eye and the direction of its photo. The view from Núi Lớn now has Bạch Dinh, the bay, and Núi Nhỏ as in the photo. The check counts the boxes that show (a ray test).
- **D-0009-19.** See 9.1.
- **D-0009-20.** On a profile of 1 km in the town, 27 % of the cells are flat (53 % before). The area of the showcase keeps the ground of phase 1b, because its parts, models, and checks were made on it. I accept this until the later pass of the look of plan 0026, and that pass brings the area to the new filter.
- **D-0009-21.** Run 4 of PT-62 is two runs.
- **PT-69:** Low 189 to 257 draw calls, 113 930 to 137 285 triangles, 738 MB to 745 MB; High 327 to 388 draw calls, up to 871 188 triangles, about 1 900 MB.

### 9.3 Defects

#### D-0009-22: The data has no buildings on a large part of the street fronts (high)

In the bus view, 11 boxes show: the boxes stand 20 m to 40 m back from Bình Giã, with open ground between. The photo has a row of shops at the sidewalk. Overture has 8 outlines in 40 m of the eye, so this comes from the data and not from the build ([`bus_view_outlines.png`](0009/audit-2026-11-22/bus_view_outlines.png)).

I measured each main street near chợ Xóm Lưới: each 5 m, on each side, is there a building from 2 m to 14 m past the edge of the road?

| Street | A box of 2019 | No box, but the 2.5D raster of 2019 has a building | Neither |
|---|---|---|---|
| Ba Cu | 63 % | 14 % | 23 % |
| Lê Lai | 59 % | 20 % | 21 % |
| Xô Viết Nghệ Tĩnh | 54 % | 17 % | 29 % |
| Phan Chu Trinh | 51 % | 16 % | 32 % |
| Trương Công Định | 48 % | 21 % | 31 % |
| Nam Kỳ Khởi Nghĩa | 47 % | 17 % | 36 % |
| Bình Giã | 44 % | 28 % | 28 % |

A shop street of Vũng Tàu has a house on almost all of its front. Part of the gap is in the data: the groups of cells with a building and no outline (D-0009-04, 98.5 ha) are on the street fronts. The rest has nothing in the data, perhaps under the trees of the street (the photo of the bus view has large trees on each side).

- Phase 2: a box for each group of cells of the 2.5D raster of 2019 with a building and no outline that touches a street, with the height of the raster (`unmatched_2019` keeps only the part of each cell, so the build reads the heights again).
- The rest of the gap: Q12.

#### D-0009-23: The far town is one flat color (medium)

Past the range of the boxes, the ground shader draws the far town with the mean color of the boxes and no pattern. From the hills it is a grey plain with dark green patches, and the tall boxes stand alone on it ([`far_town_flat.jpg`](0009/audit-2026-11-22/far_town_flat.jpg)).

The two values of PT-33 run 2 come from it. In the view to the north from Núi Nhỏ, the plain has a mean value of 0.66, the brightest part of the land (the boxes 0.63). Its saturation is 0.04, so the town from Núi Lớn has 39 % of its points with a saturation over 0.2.

- The far town keeps a pattern of roofs and shade (the pattern of D-0005-09), with its mean at the mean of the boxes at the edge, so that no line shows.
- The limits of PT-33 stay.

#### D-0009-24: The towers have the colors of the tube houses (medium)

92 of the 166 tall buildings have a wall with a saturation over 0.15: teal (`#1894A5`), green, blue, and brown. These are the bold colors of the house kit. The towers in the photos are white, cream, grey, or glass. Each tower takes a color of a palette of towers from the photos.

#### D-0009-25: The job "Models of World" fails because of a change in World (medium)

On 2026-11-22 World put a guard of 60 MB on the memory of the factory (World #76). The test `test_the_two_sources_give_the_same_bytes` (R4 of plan 0023) now gets HTTP 422 for the near level of `scooter_tay_ga_1`: "needs more memory than the factory has (60 MB): order its parts list". This model is in the catalog of World, so its files are in `priv/models/` of World, but the factory builds it again. Q13.

#### D-0009-26: The player can be in the solid of the cart of the test hẻm (low)

On `main` (`d610863`), `soak` run 2 at 2400×1080 put the player in the solid of `Cart_mia` (action 36). The run of `c88908f` passed, so it is not each time. A player can be stuck there. Find the action that puts the player there, and add the step to the soak.

### 9.4 Notes

- **The sand bank in the bay** (the view from Núi Lớn). The builder saw a pale bank of sand in the bay that the photo does not have. Check the sea level of the tide at 12:00 on 22 January 2019, and the intertidal heights there against an image of Sentinel-2 at the same tide. The later pass of the look corrects it.
- **The mainland on the horizon.** The photos from the lighthouse and from the Hải Đăng road have the hills of the mainland on the horizon (Long Hải, Núi Dinh). The game has none. Q14.
- **The trees of the hills.** From the north of Núi Nhỏ, the ground under the trees is bright grass with the trunks in view, where the photos have a dark canopy. This is the look of the hill of Q8, and it waits for the later pass of the look.

### 9.5 Questions for me

- **Q11.** The limits of PT-33 stay (they come from my photos, D-0005-09), and D-0009-23 is the correction. If a value is still out after it only because of the trees of the hills, does PT-33 run 2 write the value and not fail until the later pass of the look, as Q8? I recommend yes.
- **Q12.** Where the data has no building on the front of a shop street (21 % to 36 % of the main streets near chợ Xóm Lưới), does phase 3 put a row of tube houses there, with the status Check, and the street photos of Mapillary as the source where they exist? I recommend yes: the streets of the market are the center of the game.
- **Q13.** For D-0009-25: I ask World for the files of its catalog at a commit with no build (the files of `priv/models/`). Until World does it, does the test of R4 compare only the levels that the factory gives, and write each level that it refuses in the log? I recommend yes.
- **Q14.** Do the hills of the mainland on the horizon come in phase 2 (a far mesh of the Copernicus DEM, to about 30 km)? I recommend yes: each view from the hills of Vũng Tàu has them.

### 9.5a Answers (2026-11-22)

- **Q11: yes.** The limits of PT-33 stay, and D-0009-23 is the correction. If a value is still out after it only because of the trees of the hills, PT-33 run 2 writes the value and does not fail until the later pass of the look.
- **Q12: yes.** Where the data has no building on the front of a shop street, phase 3 puts a row of tube houses there, with the status Check, and the street photos of Mapillary as the source where they exist.
- **Q13: yes.** I ask World for the files of its catalog at a commit with no build. Until World does it, the test of R4 compares only the levels that the factory gives, and writes each level that it refuses in the log.
- **Q14: yes.** The hills of the mainland on the horizon come in phase 2: a far mesh of the Copernicus DEM, to about 30 km.

### 9.6 Status

Phases 1b and 2 are not done: D-0009-22 to D-0009-26, and the work of Q13 and Q14. Phase 3 waits for my look at the views of PT-68 after the corrections.

## 10. Audit 6: the corrections of audit 5, branch at `e4b7ebe` (2026-11-22)

### 10.1 Runs

| Check | Result |
|---|---|
| Commits | `cdc3aec` to `e4b7ebe`, all with my identity. |
| CI of `e4b7ebe` | Test and Export pass. On the way, PT-73 S5 and `parked_rows` went over 300 000 triangles with the mainland at 400 m on Low (now 800 m: S5 has 292 533). |
| PT-68 run 1 (here) | Passes. From the top of Núi Nhỏ: 1 488 boxes show; Bàu Sen shows; the town 0.60 and 4 % near white (the photo 0.61 and 16 %); 32 towers with a saturation of 0.11 (the photo 0.05); the hills of Long Hải show at 21.6 km; no line at the end of the boxes (0.63 and 0.64). The bus view: 2 boxes nearer than 40 m. |
| PT-33 run 2 (here) | `nui_lon_south_east` 47 % (passes). `nui_nho_north` 0.59: open under Q11, because with the trees of the hills at the value of the canopy of the photo it is 0.53. The trees of the hills are 0.49 in the game and 0.16 in the photo. |
| PT-69 run 1 (here) | Low: 228 to 258 draw calls, 123 734 to 156 472 triangles, 728 MB to 736 MB. The tall boxes: 29 meshes, 2 590 triangles. |
| My stops on Bình Giã and from S3 to chợ Xóm Lưới (here) | Boxes along both streets. At the eye they are the far level, with no shadow and no floor of a street: phase 3 gives these. |

### 10.2 What is correct

- **D-0009-22.** 1 304 boxes from the raster (58.0 ha, a median height of 7.0 m) at the streets, with the source `raster`. The street fronts with a box go up 1 to 13 points on each street; the "neither" column stays, and the rule of Q12 for phase 3 is in plan 0009.
- **D-0009-23.** The far town has its pattern of roofs and shade again, with no line at the end of the boxes. From the lighthouse the town now has the look of the photo: the lake, the towers along the coast, and the hills of the mainland on the horizon (`docs/town/sheet_nui_nho_top.jpg` on the branch).
- **D-0009-24.** The towers have the colors of the photos; 4 of 32 in the frame are over a saturation of 0.15.
- **D-0009-25.** World now gives the files of its catalog with no build (World #83), and the test of R4 writes a level that the factory refuses in the log. It refused none.
- **D-0009-26.** A cart waits while the player stands in its place, and the soak checks it.
- **Q14.** The mainland is one mesh with no shadow: 3 840 triangles on Low, 14 572 on High.

### 10.3 Defects

#### D-0009-27: Some boxes of the raster are on roads (low)

953 of the 1 304 outlines of the raster are not valid polygons (an edge goes out and back on itself), and the town makes 472 of them rectangles. With the widths of `roads.json`, 20 boxes of the raster in the town have more than 10 % of their outline on the surface of a road (the most: `raster-745-1537`, 671 m² of 2 703 m²).

- Make each outline a valid polygon before the town simplifies it, and cut the surfaces of the roads after the simplification.
- A unit test: no box of the raster has more than 10 % of its outline on a road.

#### D-0009-28: A soak run that fails one time and that nobody can repeat (low)

Soak run 8 at 2400×1080 failed one time: the player was 0.25 m over the floor of the hẻm, with no solid near. The builder could not make it again, and the soak now writes the clock and the height 10 frames later. Keep it open until a run gives these facts.

#### D-0009-29: Bands of ground show over the road (medium; added 2026-11-25)

On Quang Trung at the junctions south of the start `bai_truoc`, and on Hạ Long near the junction at Cầu Đá, a band of light brown ground shows across the asphalt, and the edge of a road ends in bare ground where a sidewalk stops. The screenshots of PT-80 and PT-81 of plan 0018 show it (`0018/audit-2026-11-25/slow_down_caption.jpg`, the left picture; `0018/audit-2026-11-23/get_off_button.jpg`). In my ride of 2026-11-25 the roads looked not finished, and with the boxes of the town I did not know the place, though the layout of the roads is right.

The correction, in phase 3: no ground shows on the surface of a road or of a junction (a check along each road of the streets of phase 3, as PT-74 run 5 does between the two roads of Quang Trung), and a sidewalk that stops at a junction ends with a curb, not with bare ground.

Corrected on the streets of `routes.json` (2026-12-22, report 0035, D-0035-08; the numbers are in the notes of plan 0032, section 9): a step of the build lowers the ground under these streets and their junctions (`tools/geo/geodata/road_ground.py`), and no ground is over their asphalt now (24 371 points of 0.25 m before, at most 1.52 m). The other roads of the town are not checked. Also, many bands were not ground: the concrete of a hẻm, the earth of a path, and the tiles of a park went to the middle line of the asphalt road. They stop at the asphalt now, on all the roads of the town (`tests/unit/test_road_ends.gd`: 665 m² to 1 996 m² on the asphalt at each of five places before, at most 0.6 m² after).

### 10.4 Notes for phase 3 and the later pass of the look

- **The trees of the hills** are three times as bright as the canopy of the photos (0.49 against 0.16). This is the one cause of the open value of PT-33 and of the box `hill` of S1 (Q8, Q11).
- **The town is a little dull**: 4 % near white against 16 % in the photo, with the same mean value. The near level of phase 3 has its own colors, so look at it again then.
- **At the eye**, the boxes are walls with no windows, no shade, and no floor of a street between them, and the player goes through them (section 8.6). Phase 3 replaces them near the eye.
- **Big boxes of the raster**: 123 boxes of the raster are 1 000 m² or more (one of 5 300 m²), each with one height: a row of houses as one block. Phase 3 cuts them into lots.
- **World plan 0020** (a tint for each copy, a finish with no image, and the surfaces of windows, panels, and corrugated sheets) is for the houses of phase 3. It waits for my approval in World.

### 10.5 Status

Phase 1b and phase 2 are ready for my look at the views of PT-68. D-0009-27 and D-0009-28 are low, and the builder can correct them at the start of phase 3.

### 10.5a My decisions (2026-11-22)

- **Phase 3 starts now.** First D-0009-27 and D-0009-28. Then the houses of World, near and mid (R7 to R9), on the streets between Bãi Trước and chợ Xóm Lưới, with the rule of Q12 for the street fronts.
- **I approve World plan 0020**, with two additions that World writes in the plan when it sets its status:
  - **The profile of `corrugated` (D10).** A sheet has `round` ribs or `square` ribs. Most metal roofs in Vietnam have square ribs (sheets of 5, 9, or 11 ribs on a width of 1 070 mm), not only the round ribs of 76 mm and 18 mm ([Tôn thép Hoàng Phúc](https://www.tonthephoangphuc.com/cac-loai-song-ton-pho-bien), status Source). The profile, the pitch, and the depth of each roof come from its photos.
  - **`_FINISH` in Godot (D6).** Godot 4.7.2 reads `COLOR_0` with its alpha, but no attribute whose name starts with an underscore: its glTF import reads only `POSITION`, `NORMAL`, `TANGENT`, `TEXCOORD_0` to `TEXCOORD_7`, `COLOR_0`, `JOINTS_0`, `JOINTS_1`, `WEIGHTS_0`, and `WEIGHTS_1` (`modules/gltf/gltf_document.cpp` at `4.7.2-stable`). So a new open question with its answer: World writes `_FINISH` as the glTF format says, and Vũng Tàu reads it in its import, as it reads `_COLOR_0` (Q3).
- **What Vũng Tàu does for plan 0020, in phase 3:**
  - The plugin `addons/gpu_instancing/` reads `_COLOR_0` (the tint of each copy) when step 1 of World plan 0020 is on `main` of World.
    - Changed (2026-11-23): step 1 is on `main` of World (#92, `ecdab33`). A copy has its tint in one of two forms (World `docs/format.md`, "The copies" and "The instances"). A copy that is a node of its own has `extras.tint` (`#rrggbb`, sRGB). Godot 4.7.2 puts the extras of a glTF node in the metadata `extras` of its node in the scene (`merge_meta_from()` in `modules/gltf/gltf_document.cpp`). 16 copies or more of one mesh are one node with instances, with `_COLOR_0` (linear values) and `SCALE` for each copy. The plugin already reads `SCALE`.
    - World applies the tint to all the parts of a copy (plan 0020, D1), and its review page shows that. In this game, the tint is the paint of the walls only: the plaster of `house_walls`. Brick (`brick_ong`), glass, metal, the roof, and the tiles keep their colors. A test: a street of ten copies with ten tints, and the glass and the roof of each copy have the same color.
  - The import gives `_FINISH` to Godot, and the materials of `data/world/materials.json` read the roughness, the metal, and the glow from it, and the occlusion from the alpha of `COLOR_0`. No material uses the alpha of `COLOR_0` for transparency.
  - Note: the import of Godot makes each mesh again (`SurfaceTool.index()`), so the order of the points changes. A plugin cannot add the values of `_FINISH` after the import. It must give them to Godot in `_import_preflight` (after the accessors, before the meshes), for example as `TEXCOORD_2` and `TEXCOORD_3`, which Godot puts in `CUSTOM0`.
    - Changed (2026-11-23): step 2 is on `main` of World (#94, `b2eeab9`; the fast clock #95, `acbca48`). `_FINISH` is a `VEC3` of the component type `UNSIGNED_BYTE`, `normalized`, with a `byteStride` of 4 (the roughness, the metal, the glow; a byte of 255 is 1.0). The import divides each byte by 255. `COLOR_0` has four floats (linear), and the alpha is how open the point is.
    - Only a level with a `budget` and no `bake` has these values. At `acbca48` no model of the catalog has `_FINISH`. A house of phase 3 gets a far level with no image when its order of `street_house` has `"bake": {"near": 1024, "mid": 512}` (World `docs/format.md`). The far GLB of the test house of World is then 38 664 bytes in place of 92 412 bytes, but the windows of its upper storey are gone at far until step 3 (D11). The pictures of World (2026-11-23) show it: at the size of a far house on the screen (about 30 pixels high), the house with its image shows its windows and its door by day, and the house with no image is a white box with one point of light. So until step 3, the houses of phase 3 keep the image at each level (the default of the rules). After step 3, phase 3 measures both forms again (the size of the pack, and the look at 40 m to 150 m) before it chooses.
    - The version of a rule of World comes from the source of its modules: this step gives a new hash to most orders, one time. The update of the lock after this step gets new files for most models.
    - My audit of step 2 (2026-11-23) found that the cut of a level with a bake changed too: the far level of `house_edits` lost its chimney and its step (95 % of its surface within 18.2 cm of the near level, before 3.7 cm), and the far level of `hai_dang_vung_tau_edits` became worse. Vũng Tàu uses neither model. The far levels of the three rows of Quang Trung changed by a small amount. The outline check of PT-56 (`tools/world/outlines.py`, report 0026, D-0026-32) runs on each new lock.
    - Changed (2026-11-25): World corrected the cut (#96, `e1ddbef`): a level with a bake has the cut of before step 2 again (85 of the 88 files are the same bytes as before step 2), the far level of the lighthouse has its lamp room on its tower, and a check of the shape of each changed model runs in the CI of World (`scripts/shape.mjs`). My measure agrees.
    - Step 3 is on `main` of World (#97, `d2c1ac9`): the surfaces `windows`, `panels`, and `corrugated`. The house rules use them, so the three rows of Quang Trung, `day_pho_vung_tau`, and `nha_pho_2_tang_vung_tau` have new files: the windows have panes and frames at each level, and some windows are lit (about half of the glass leaves of an upper storey, by the seed). The shape of each level did not change (at most 3.3 cm at the near level, from the panes).
    - Open (2026-11-25): a lit window has the color of its light in its base color, so it is cream by day too. In daylight a window with a light on behind it looks dark, as its neighbors. Vũng Tàu has a day and a night, so the update of the lock to step 3 waits for this correction. My decision (2026-11-25): World corrects it before step 4 (the color of the glass by day, and the color of the light only in the glow), together with the light of a level with no image (below). Then World builds step 4, which I approve. I do not send the Workers Logs of World: the 16 entries of the history of the edits of 2026-11-18 to 2026-11-21 stay in its quarantine, and no model needs them.
    - The pictures of World of step 3 (2026-11-25): with an image, the far level of a tube house keeps its windows and its lit window, and the far level of a tower of 40 storeys shows its lit windows at night. With no image, the far level of the tower is one gray by day and has no light at night: a point has the mean color times the mean glow, and that is much less than the mean of the light. So the far houses of phase 3 keep their image (the default of the rules) after step 3 too, until World corrects this.
    - Changed (2026-11-25, World #98 `9488485` and #99 `681f909`; my audit): World corrected both points. A lit pane has the color and the finish of glass, and its light is only in the glow image (a level with a bake) or in a new attribute `_LIGHT` (a level with no bake): a `VEC3` of normalized unsigned bytes, the light of the point in linear light. `_FINISH` is now a `VEC2` (the roughness, the metal). So the import of Vũng Tàu reads `COLOR_0`, `_FINISH` (two values), and `_LIGHT` (World `docs/format.md`); the note of 2026-11-23 on three values of `_FINISH` is no longer correct. The three rows of Quang Trung and `day_pho_vung_tau` have new files; their shapes did not change (the shape check of World, and my pictures of `quang_trung_12_18` by day and at night).
    - For Vũng Tàu, with the update of the lock to `681f909`: the game makes the light of the models of World follow the hour (the glow image and `_LIGHT`: weak by day, full at night; the review page of World uses 0.1 by day). Without that, a lit window shines at noon. The far houses of phase 3 keep their image until I see the tube house with no image at far in the game.
    - Step 4 of World (the atlas and KTX2): an order or a set with `"atlas": true` has one material and one set of images (a set of four tube houses: 12 draw calls to 4, and to 1 in one batch). The GLB of a variant of a set refers to the images of the set by a relative URL, so `tools/world/fetch.py` must get those images and keep their place next to the GLB. The images in PNG take 60 % more memory of the graphics card than before (the atlas is three quarters full, and each square has a glow image); in KTX2 they take 40 % of before, but the files are about two times larger. Godot makes its own compressed textures at the import, so Vũng Tàu takes the PNG images. Phase 3 measures a street with and with no atlas (the draw calls, the video memory, the size of the pack) before it chooses.
    - Changed (2026-11-26, World #100 `7fbb283` and #101 `b6d594a`; my audit): the far level of the terrace roofs of the three rows of Quang Trung has its stair hut and its water tank as plain solids with straight edges, the dark marks on the far roof of a tube house are gone, and the 33 models with a bake have new files (the shape check of World: 0 levels worse). The far level of a tube house with no image now shows its windows as gray areas with streaks from near, and it is like the level with an image at about 30 pixels high.
    - The people of World (its plan 0021): the walk, a stroll, and a clip to stand (`idle`), with the feet on the ground. Each walk gives its numbers in the extras of its animation and in `parts.json`: `speed` (m/s), `stride` (m), `cadence`, and `contacts` (the times of the heel and the toe-off of each foot); a routine gives `beats` and `bpm`. The game must move a walker at the speed of its clip, or play the clip faster or slower by the ratio of the speeds, and use `idle` for a person who stands. In my audit the new walk still has three faults of the look (the feet 36 cm apart, the arms that swing only to the front with open hands, the trunk 7° to the front), so the update of the people waits for their correction in World. My decision (2026-11-26): World corrects the three faults, and makes its three changes of the size (one list of times for a clip, the clip to stand at 12 keys each second, and people as a set with one atlas).
    - The size of a person (World, R7 of its plan 0021): the pictures are 74 % of a person at mid (1 000 KB of 1 350 KB). A set of 6 people with one atlas is 58 % smaller at mid (8.2 MB to 3.5 MB) and 13 % smaller at far. This is the measure for D9 of plan 0031.
    - Changed (2026-11-26, World #102 `e22e001`; my audit): World corrected the walk. I measured the clip `walk` of `traveler.mid.glb`: the ankles 9.7 cm apart (before 36 cm), the arm from 10.8° to the back to 17.8° to the front (before 5° and 26°), the trunk 2.5° to the front (before 7.3°), and the hands relaxed. The dark pieces on the trousers are gone. The shape check of World: 46 models, 0 levels worse. The traveler of the catalog has only the clip `walk`; an order of a person asks for `stroll` and `idle`. A clip can have one key for a channel that does not move. World `docs/requests.md` ("Many people") says how to order people as a set with one atlas: a set of 12 people is 16.6 MB alone and 6.4 MB with the atlas at mid, and 3.5 MB and 3.0 MB at far. The people of World are ready for the game: the update of the lock, the speed of each walker from its clip, the clip `idle`, and the order as a set are work for a plan of Vũng Tàu.

## 11. The branch `feat/0009-lots-from-data` at `73d0a24` (2026-12-06)

I looked at the branch before it goes into `main`. It has all the work that `main` does not have: the houses on the lots (plan 0009), the scooter (plan 0018), the web load (plan 0031), and 25 new commits: the reference data of the town (`data/city/`), the houses of 12 streets of the old center from the data of 2019 (`look=data`), the rain trees of Lê Lợi, the electric poles, the wires, and the street lamps, the old motorbikes in the parked rows, and the warm colors of the day.

![Ba Cu and Nguyễn Văn Trỗi](0009/audit-2026-12-06/old_center.jpg)

With `look=data` the streets look like a town of Vietnam: rows of tube houses with their signs, poles and wires, parked motorbikes, trees. This is the largest step of the look so far.

### 11.1 Runs

- The unit tests and the import pass in my workspace. `old_center_streets` passes (4 runs).
- **CI is red.** The last five test runs of the branch failed (506 to 510). Run 510 has 11 play tests that fail. The head of `feat/0031-web-load` (`56deb01`, run 496) is green, so the 25 new commits made them.

| Play test | What CI says | Kind |
|---|---|---|
| `street_houses` (two sizes) | 698 to 801 draw calls on Low (the limit is 600) | The budget |
| `showcase_budget` | S3 on Low: 578 draw calls (at most 560) | The budget |
| `geo_chunks` | The first frame at 36.5 s (at most 26 s) | The time of the start |
| `parked_motorbikes` | A run takes more than 300 s | The time of a run |
| `world_models` | The phases have no room for the 57 models | The test did not grow with the models |
| `look_review` | High: 21 % of the building pixels from above are colorful (25 % to 40 %) | The new colors |
| `showcase_shots` | S5: 30 % of the raised lawn is green (at least 80 %) | The new colors |
| `tree_gallery` | flame: 4 % of the crown has a leaf color (at least 5 %) | The new trees |
| `tree_gallery_high` | coconut: the color changes by 8.7 % from near to middle (at most 8 %) | The new trees |
| `reply_modes` 2400 × 1080 | A person does not speak in 30 s of game time | The same failure as D-0031-06; it is back |

### 11.2 Findings

- **D-0009-30: The streets of the old center are over the budget of Low (high).** With the houses of the data, the poles, and the wires, a frame of the ride on Ba Cu has 461 to 516 draw calls and 261 000 to 358 000 triangles in my run (the limits: 600 and 300 000), and takes 334 ms in my workspace (3 frames each second; the showcase has about 15). The traffic of plan 0032 comes on top of this.
- **D-0009-31: The start is slower (medium).** The first frame came at 36.5 s in CI (26 s before). Plan 0031 worked to make the start shorter.
- **D-0009-32: Some checks follow the old look (medium).** I changed the colors and the trees on purpose. A check whose limit comes from a photo stays, and the game changes. A check whose limit came from the look of before changes to the new look, with the pictures before and after in the report of the builder. The builder says for each of the four checks which kind it is.
- **D-0009-33: `reply_modes` fails again at 2400 × 1080 (medium).** The correction of D-0031-06 did not hold.

### 11.3 What comes next

The branch goes into `main` when CI is green on it. Then plan 0032 (the traffic and the walkers) starts from `main`.

### 11.4 The corrections (2026-12-07)

I found the cause of each play test that failed in CI run 510, and of one more that failed in run 513. For each check of D-0009-32 I say where its limit comes from.

Three of the eleven failures did not come from the branch. On 2026-12-03 the image of CI changed from Mesa 26.0.8 to Mesa 26.2.4 (`mesa-vulkan-drivers`, the Vulkan driver lavapipe of the play tests). With 26.2.4 the indirect light of High (SDFGI and SSIL) is much darker. I ran CI again on the head of `feat/0031-web-load` (`56deb01`), which passed with 26.0.8: run 496, attempt 2, failed the same three checks with no change of the game. CI now installs the Vulkan driver of 26.0.8 with its checksum (`836b77c`).

![look_review High from above: CI with Mesa 26.2.4, and my workspace](0009/ci-510/look_review_high_mesa.jpg)

| Play test | Cause | Correction | Commit |
|---|---|---|---|
| `street_houses` (two sizes), `showcase_budget` S3 (D-0009-30) | The houses of the data and the parked motorbikes of the old center: each motorbike drew its mid level in its own draw calls, and the ranges of World (15, 40, 150 m) kept about 24 000 triangles for each near motorbike. | The mid level of the motorbikes of a row is merged by model and color; on Low the parked rows have the ranges 6, 25, 150 m and the houses of the data 55, 85, 30 m. `old_center_streets` checks the budget of Low on the streets with `look=data`. CI run 513: both sizes of `street_houses` and `old_center_streets` pass. | `9fd01bd`, `0f0c443` |
| `parked_motorbikes` | One run had all the views of the 57 models: more than 300 s. | Two runs. CI run 513: 491 s for both. | `6249620` |
| `world_models` | The phases had no room for the 57 models. | 29 phases for each preset. | `218cc96` |
| `look_review` High | Mesa 26.2.4 (above). The limit (25 % to 40 % of the building pixels from above are colorful) comes from the photos, and the game passes it with 26.0.8. | The driver of 26.0.8 in CI. | `836b77c` |
| `showcase_shots` S5 High | Mesa 26.2.4 (36 % of the lawn is green in run 496, attempt 2). The limit (at least 80 %) comes from D-0026-29 (no gray slab on the lawn), not from a photo, and not from the look of before. | The driver of 26.0.8 in CI. | `836b77c` |
| `tree_gallery` flame | The limit (at least 5 % of the crown area has a leaf color) is a rule of the gallery, not a limit from a photo. The box of the crown went down to the floor, and the old floor color passed the leaf rule: the flame tree at 120 m got its share from the floor. The warm floor of the new look does not pass it, so the share fell to 4 %. | The check changes to the new look: the box goes from the top of the tree to the horizon. The lowest share is now 7.5 % (the frangipani at 400 m), and the flame tree at 120 m has 9.7 % to 60.9 %. The picture before and after is below. | `4d0eb02` |
| `tree_gallery` rain tree | The rain trees of Lê Lợi changed their mean color by 8.3 % from near to middle (plan 0020, R6: at most 8 %). The limit is a rule of the game, not of the look of before. | The game changes: the middle cards of the rain tree are 0.85 of the size (2.0 % to 3.8 %). | `4d0eb02` |
| `tree_gallery_high` coconut | Mesa 26.2.4 (8.1 % in run 496, attempt 2). The limit is plan 0020, R6. | The driver of 26.0.8 in CI. | `836b77c` |
| `touch_controls` run 2 (new in run 513) | The test street parked the old motorbikes of plan 0009, R13 too. The scooter at the start of PT-81 was a dream_100 at another angle, and the ride went into the boxes of the next house. | The test street parks only the scooter of World, which a person rides (plan 0018); the play test checks it. | `5172db5` |
| `reply_modes` 2400 × 1080 (D-0009-33) | The game picks the first collider on the ray of a tap. The touch box of a person was 0.5 m deep, the same as the body that stops the player (radius 0.25 m). From in front of a person, a ray to the middle line of the figure hit the box and the body at the same distance, and the physics gave the body: the tap was a walk, not a talk. The player stands in front of Cô Sáu, so the driver tapped on or near that line. A unit test showed it: the ray from the front hit the body. A longer wait would not correct it. | The touch box is 0.1 m deeper than the body, with a unit test. The driver logs when the game picks another object than the driver. Three runs at 2400 × 1080 and one at 1280 × 720 pass, with no cover. | `24ca048` |
| `fp_tap_walk` 2400 × 1080 (new in run 514) | The test taps the floor 12 m ahead as its second goal. After `24ca048` the touch box of Bác Hà is deeper, and in run 514 her box covered that point of the floor: the tap was a talk, not a walk. The game did what a player sees: the person is at that point. | The test takes a point of the floor that is free, 9 m to 13 m ahead, and it logs each point that a thing covers. | (this commit) |
| `geo_chunks` (D-0009-31) | See below. | Not corrected. | — |

![tree_gallery, the flame tree at 120 m: before and after, and the pixels with a leaf color](0009/ci-510/tree_gallery_flame_120m.jpg)

**D-0009-31, the first frame of PT-37.** The game is not much slower: the order of the play tests in the shard of CI changed. The limit (26.4 s) holds for a start with the shader cache of the world, as when it was set. Each shard of CI starts with no shader cache, and a play test fills it for the play tests after it. Plan 0031 had `far_first` (the same world) before `geo_chunks` in its shard: 13.2 s. This branch adds `frame_walk`, so `geo_chunks` moved to a shard where only the test street runs before it (`fp_collision`, `fp_settings`): 32.7 s to 47.0 s in runs 506 to 513. My measures of the start of the world on this computer:

| Start | Head of plan 0031 (`56deb01`) | This branch (`24ca048`) |
|---|---|---|
| With the caches | about 11 s | about 11 s |
| No shader cache of Godot (the cache of Mesa stays) | 16.7 s | 17.8 s |
| No cache of Godot and no cache of Mesa (as a shard of CI) | 49 s | 52 s |

So with no caches the first frame of plan 0031 was also two times over the limit; CI did not see it. The branch adds about 2 s (4 %): 2 more pipelines, and the parked rows load five models in place of one (0.7 s). The cold start compiles 38 shaders of the scene and 123 pipelines before the first frame. To get under 26.4 s with no cache, the start must compile about half of that. I did not change the check or the limit: what to do waits for me (section 11.5).

**CI run 514** (`24ca048`): all jobs pass but two play tests: `fp_tap_walk` (above, corrected in the next commit) and `geo_chunks` (the first frame at 45.1 s; section 11.5). All the other play tests pass, also `look_review`, `showcase_budget`, `showcase_shots`, `tree_gallery`, `tree_gallery_high`, `world_models`, `reply_modes`, `street_houses`, and `parked_motorbikes`.

### 11.5 What waits for me

**PT-37, the first frame with no caches.** The limit of plan 0031, R17 (26.4 s) is 1.5 times the first frame in the workspace with no shader cache of Godot and with the cache of the Vulkan driver (17.6 s then). This branch passes in that condition: 17.8 s. A part of CI starts with no cache of the driver, and the first play test of the world in the part compiles each pipeline with LLVM (lavapipe): 45 s to 52 s, for plan 0031 too. I see three ways, and I did not take one:

- a. The check measures in the condition of its limit: CI keeps the cache of the driver between runs, or the check of the first frame is in a run after another start of the world.
- b. The game compiles fewer pipelines before the first frame (about half of 123). Then the first frame shows fewer kinds of things, a change of the start that plan 0031, D17 does not have, and work of some days.
- c. A limit for a start with no caches (52 s measured).

Until then CI is red on `geo_chunks` run 1 only, and part A4 (the merge into `main`, which needs CI green two times) waits.

**My decision (2026-12-10, report 0032, D-0032-01): way a, in its form that does not depend on CI.** The check of the first frame is the second start of the world in its part of CI. The limit of 26.4 s does not change.

## 12. The memory of the houses of the data (report 0032, D-0032-02, 2026-12-11)

Report 0032 found that with `look=data` at Ba Cu (17:00, Low, no traffic) the game used 645 MB more heap and 21 500 more nodes than with the houses of today, and that the first frame came 10 s later. The limits are in report 0032, section 5.1. The new play test PT-95 (`playtests/data_memory.gd`) measures them: phases 1 and 3 with the houses of today, phase 2 with `look=data`. It compares phase 2 with phase 3, because phase 3 also starts with full caches of the files (PT-37).

### 12.1 What the nodes and the heap were

I measured with a probe in my workspace (Ba Cu, 17:00, Low, `--traffic=off`), 20 s after the ground was ready. The probe freed each part of the houses of the data and measured the heap that came back. "After" is the same probe on the change of 12.2.

| Part | Nodes before | Heap before (MB) | Nodes after | Heap after (MB) |
|---|---:|---:|---:|---:|
| A copy of all the vertices of each house (the `SurfaceTool` of each material in the `MeshBatch` of the house), with the node of the house and its groups | 2 225 | 484.7 | 140 | 0.5 |
| The small meshes of each house: the shutter, the sign board, the lamps, the room of a shop | 5 969 | 28.2 | 380 | 1.8 |
| The solid bodies of the houses and their collision shapes | 6 209 (1 076 bodies) | 22.3 | 409 (74 bodies) | 1.5 |
| The models of World at the houses | 4 680 (468 models) | 15.2 | 300 (30 models) | 1.0 |
| The signs (`Label3D`) | 320 | 4.4 | 13 | 0.2 |
| The occluders | 538 (one for each house) | 2.1 | 27 (one for each side) | 0.3 |
| The repeated small parts of each side (`HouseParts`: the rail bars, the balusters, the pots, the AC units) | 545 | 19.1 | 545 | 19.1 |
| The merged meshes (one for each material and 40 m of a side) | 806 | 5.5 | 806 | 5.5 |
| The groups of the 27 sides, and `DataLots` | 28 | – | 28 | – |
| The far boxes and the sidewalks | 44 | 0.5 | 44 | not measured again |
| The data of the 1 440 lots | – | 9.7 | – | not measured again |
| The caches of `HouseMerge` and `HouseMaterials` | – | 1.8 | – | not measured again |
| **`DataLots` in all** | **21 364** | | **2 692** | |
| The poles and the wires of the streets (`StreetPoles`) | 112 | 0.8 | 112 | not measured again |

The parts of the table give back 594 MB of the 645 MB. I did not find the other 51 MB part by part; after the change the other part is about 7 MB.

The 538 houses were all the lots of the 27 sides near me: a side builds when the nearest part of its piece is nearer than 170 m (`BUILD_RANGE`). Only 222 lots are within 170 m of the start. On Low a house shows to 85 m, and its small parts to 30 m (`DataLots.ranges_for()`).

The first frame came later for two causes. The game built all 27 sides before the first frame (about 10 s). Also the town tested each of its boxes against each of the 1 440 lots: the town of the start took 4.8 s, not 2.3 s.

### 12.2 The change

- `MeshBatch.commit()` keeps no shape after the commit (`tests/unit/test_mesh_batch.gd`, which failed before the change). This was 485 MB. The houses of today (the hẻm) use `MeshBatch` too.
- A house of the data keeps its own nodes only nearer than the end of its small parts and 15 m (`DataLots.detail_range()`: 45 m on Low, 60 m on the other presets), and loses them 10 m farther. Farther, the house is only in the merged meshes, the parts, and the occluder of its side. When I come near, the game builds the house again with only its own nodes (`TubeHouse.merged`, `MeshBatch.skip`).
- One occluder (`ArrayOccluder3D`) for the houses of a side, not one for each house.
- No house builds before the first frame. The build takes `VungTau.START_FRAME_MS` (100 ms) of a frame while the world builds its start (`VungTau.builds_start()`), and else 4 ms. "Can move" waits for the sides within the range of the merged houses and for the near houses with their small parts (`DataLots.pending_near()`). `is_settled()` waits for all the sides within 170 m (`DataLots.pending()`). After a jump of a play test (`prepare_at()` after the start), the houses near the point build at once.
- The town finds the lots near a box on a grid of 32 m (`TownField.keep_out_grid()`), with the same result as the list (the unit test `test_the_grid_of_the_kept_parts_gives_the_same_parts_as_the_list`, which failed before the change). The town of the start now takes 2.2 s with `look=data` and 2.2 s without it.

### 12.3 The limits (PT-95)

| Check (`look=data` less the houses of today) | Limit | Before (`4eb497d8`) | After |
|---|---|---|---|
| The heap at the start of the scenario (6 frames after the first frame) | +100 MB | +720 MB | +19 MB |
| The heap 20 s after the ground is ready | +250 MB | +645 MB | +50 MB |
| The nodes | +5 000 | +21 432 at the start, +21 483 after 20 s | +589 at the start, +2 811 after 20 s |
| The first frame | +10 % | +86 % (25.7 s and 13.8 s) | +5 % (14.7 s and 13.9 s) |

The other play tests with `look=data` pass on the change in my workspace: `le_loi_look`, `old_center_streets` (the ride: at most 289 657 triangles, the limit of Low is 300 000), PT-90, PT-91, PT-92, and PT-94; also `hem_walk` (the houses of today) and the 309 unit tests. The memory of the web (R16) is in the measure of PT-85 with the deploy (report 0032, D-0032-02).

### 12.4 The first frame in CI

CI on `2eec53dc` (run 48740362327, part 8) failed PT-95: the first frame with `look=data` came 41 % later (20.9 s and 14.8 s). PT-95 was the first play test of the part: phase 1 filled the caches of the driver with the pipelines of the houses of today, and phase 2 compiled the pipelines that only the look of the data has, before its first frame. I did the same in my workspace: I moved the shader cache of Godot and the cache of the driver aside, and ran the three phases one after the other. Phase 2 compiled 6 more shaders of Godot and 51 more pipelines of the driver than phase 1, and its first frame came 44 % later (19.6 s and 13.6 s). The materials of the far boxes of the data (their fade) and of the wires of the streets are not in the look of today; the sidewalks and the poles have the same flags as the merged far models of today.

The change: the far boxes, the sidewalks, the poles, and the wires show after the first frame, as the houses of the data (`DataLots`, `StreetPoles`, `RenderingServer.frame_post_draw`). Their pipelines compile in the frames after the first frame, before "can move": the start and `is_settled()` wait for them (`DataLots.pending_near()`, `StreetPoles.pending()`). The limit and the check do not change.

| PT-95 in my workspace | Phase 1, today (no caches) | Phase 2, `look=data` | Phase 3, today | The first frame of `look=data` |
|---|---|---|---|---|
| Before the change | 39.9 s | 19.6 s | 13.6 s | +44 % |
| After the change | 39.7 s | 15.2 s | 14.9 s | +2 % |
| After the change, with the caches | 14.3 s | 13.7 s | 14.5 s | −5 % |

With the caches PT-95 passes all its checks after the change: the heap at the start −40 MB, the heap 20 s after the ground +50 MB, +905 nodes at the start and +2 810 after 20 s.

### 12.5 The memory on the web (R16 of plan 0031)

PT-85 on the web build of `ead2da5a` (https://fix-0032-report-1-vung-tau.fifo.workers.dev), two runs of the ride on Ba Cu with `look=data`, with the traffic and without it (`docs/web/load.md`): the heaps at the end of the ride are 785 MB to 846 MB. R16 (at most 1 000 MB) passes in the four pages. Before the change they were 1 449 MB and 1 465 MB (`800efc57`). R18 (the longest frame of the pack models) still fails, as before the change.

## 13. No house of the data in a road (report 0032, D-0032-05, 2026-12-11)

Report 0032 found 57 lots of `data/geo/build/lots.json` that go more than 0.3 m into the asphalt of a road (the limit of report 0032, section 5.1). The cause: `tools/city/lots.py` cuts the lots along the line of their street and drops a lot on the asphalt of that street, but it did not look at the other roads. A lot went into a hẻm at its side (for example 0.80 m into Hẻm 60 Lê Lợi), into a cross street (0.47 m into Bà Triệu), or into the other carriageway of a divided street. The asphalt of a road is its half width on each side of its middle line, as the game draws it.

The change: a lot stays at least 0.1 m out of the asphalt of each road (`ROAD_GAP_M`). A lot that goes in is cut along the street and in depth, in steps of 0.25 m, to the largest part that stays out and is at least 3.6 m wide and 8 m deep (`LOT_MIN_M`, `DEPTH_MIN_M`); else the tool drops it. The test `tools/city/tests/test_lots.py` checks `lots.json` against `roads.json` (at most 0.3 m into a road). It failed on the file before the change (57 lots), and CI runs it with the tests of the geodata.

| | Before | After |
|---|---:|---:|
| Lots | 1 440 | 1 412 |
| Lots more than 0.3 m into a road | 57 | 0 |
| Lots more than 1 m into a road | 31 | 0 |
| Lots in a road (more than 0 m) | 67 | 0 |
| The most into a road | 5.5 m | none (each lot is 0.1 m or more out) |
| Lots that the tool cut to stay out | – | 42 |
| Lots that the tool dropped on a road | 84 | 133 |

## 14. The street at the busy hour (report 0032, D-0032-04, 2026-12-11)

Report 0032 found 2 to 4 scooters in the view "along" of PT-90 (Ba Cu at 17:00 on Low, from the sidewalk). The limit of report 0032, section 5.1: at least 8 vehicles in the view on average over 60 s, with the cap of 60 as it is, and no vehicle comes or goes where I can see it.

### 14.1 The measure

A new step of PT-90 counts in the 60 s of its count, with the camera in the view "along": each 0.25 s, the vehicles in the view; at each frame, the vehicles that came and the vehicles that went. A vehicle is in the view when one of three points of it (its middle, and 0.9 m to its front and to its back, at 0.9 m over the road) is in the frame of the camera, not farther than the end of the cards of the traffic (250 m), and nothing hides that point: a lot of the data, a box of the town or the ground (`TownField.clear_line()`), or a trunk of a tree (nearer than 0.3 m to the line). The step also adds the vehicles of the hour on the lanes in the view: the density of the lane on each sample of 10 m of a lane in the view.

First I counted without the boxes of the town and without the trunks: 16.2 vehicles in the view. In the picture, the vehicles at 90 m to 140 m were behind the trunks of the trees of my sidewalk and behind the houses at the bend of Ba Cu. With the boxes and the trunks, the count agrees with the picture: at the time of the picture, the step counted 8 vehicles, and I see 7 or 8 in it. The picture of a run at 17:00 is [`ba_cu_1700_along.jpg`](0009/report-0032/ba_cu_1700_along.jpg) (5 vehicles in the view at that time: at 38 m, 47 m, 84 m, 87 m, and 132 m).

### 14.2 What I measured

Branch `fix/0032-report-1` (the code of `4eb497d8` with sections 12 and 13), my workspace, PT-90 phase 1. The two probes changed one number for one run, and I put the number back after the run.

| | Cap 60 (run 1) | Cap 60 (run 2) | Probe: cap 100 | Probe: 30 vehicles each minute |
|---|---:|---:|---:|---:|
| Vehicles in the view, on average | 5.1 | 4.9 | 5.5 | 8.7 |
| In the view and within 100 m of my eye | 4.0 | 4.1 | 4.3 | 7.5 |
| Out of the view (behind me or to a side) | 39.0 | 40.0 | 66.5 | 37.9 |
| Behind a house | 11.3 | 10.0 | 21.6 | 5.6 |
| Behind a tree | 4.6 | 5.0 | 6.4 | 7.8 |
| The vehicles of the hour on the lanes in the view | – | 4.2 | 4.2 | 8.0 |
| Vehicles that came in the view / went in the view | 0 / 0 | 0 / 0 | 0 / 0 | 2 / 0 |
| Vehicles that passed me in 60 s | 36 | 40 | 44 | 69 |
| The reach | 180 m | 180 m | 220 m | 150 m |

"30 vehicles each minute": the number of `data/traffic.json` for a secondary street at the busy hour, 30 in place of 15 in each direction. Three more runs with the cap of 60 before the trunks were in the measure also had no vehicle that came or went in the view.

### 14.3 Findings

- The cap is not the cause. With a cap of 100 in place of 60, the view has 5.5 vehicles in place of 4.9 to 5.1. The 40 more vehicles are out of the view and behind the houses.
- The lanes in the view already have the density of the hour. At the density of the hour they hold 4.2 vehicles, and the view has 4.9 to 5.1 (the fill and the vehicles that turn in from the side streets give a little more). Of the 60 vehicles, 39 to 40 are behind me or to a side, and 15 to 16 behind a house or a tree. They are on the lanes near me with the density of the hour (D4). They do not take vehicles from the view.
- The view along Ba Cu ends at the bend at about 100 m to 140 m, and the trunks of the trees of my sidewalk hide the far part of the street.
- 8 vehicles in the view need about two times the numbers of today: with 30 vehicles each minute in each direction of a secondary street at the busy hour (now 15), the view has 8.7 on average. These numbers wait for Q1.
- With 30 vehicles each minute, the reach is 150 m, and 2 vehicles came in the view, on Lê Lai at 127 m. A new vehicle comes at 120 m or farther, or behind me at 45 m or farther; this rule does not look at the houses. At Ba Cu with the numbers of today the reach is 180 m, and the houses at the bend hide the edge of the reach.

### 14.4 What is left

- The limit of 8 vehicles in the view is out of reach with the numbers of `data/traffic.json` (Q1). I did not change the traffic: more vehicles in the view than the density of the hour is against D4 ("the lanes near me have the density of the hour"), and the numbers wait for Q1.
- The step of PT-90 that checks the limit fails with the numbers of today (4.9 to 5.1). It is not in the repository, because CI must be green; it waits for my decision.
- When the numbers of Q1 go up, the reach becomes smaller, and a new vehicle can come in the view: then a new vehicle must come, and a vehicle must go, only where a house, the distance, or my back hides it.

### 14.5 The width of Ba Cu (Q5)

I did not change the width of Ba Cu. What the data says:

- OpenStreetMap: three ways (35923590, 270015994, 975192899), `highway=secondary`, `width=26` (the source of the width in the data is this tag), `lanes=2`, 1 542 m in all.
- The buildings of 2019 (`buildings_2019.tif`; a cell is a building when it is 50 % or more): the distance between the fronts of the buildings on the two sides of Ba Cu, each 2 m along the street, not within 15 m of another road:

| Part of Ba Cu (from Lê Lợi) | Points | 25 % | Median | 75 % |
|---|---:|---:|---:|---:|
| 0 m to 300 m | 92 | 19.0 m | 19.75 m | 23.6 m |
| 300 m to 800 m | 132 | 20.0 m | 23.0 m | 25.0 m |
| 800 m to 1 600 m | 84 | 22.0 m | 24.0 m | 25.0 m |
| All | 308 | 19.5 m | 22.5 m | 25.0 m |

- The outlines of today at the same points give about the same: medians 22.7 m, 22.7 m, and 24.6 m. `data/geo/build/street_widths.json` gives 17.1 m, 17.9 m, and 18.3 m (the lower quartile).
- The street photos (Mapillary, 2025-06-22, 14 photos: `docs/reference/mapillary/sheet_park_ba_cu_le_lai_1.jpg` and `sheet_park_ba_cu_cho_phuong_1_1.jpg`): two lanes with a dashed yellow middle line and no median; cars parked along the curb on the two sides; sidewalks of red tiles with a row of trees near the curb, and scooters parked on them. From the middle line to the curb, the asphalt is about three widths of a car. The photos are of 2025, at 10:38, with little traffic.
- My proposal for the asphalt: 12 m from curb to curb (two lanes of about 3.5 m, and a strip of about 2.5 m for the parked cars on each side). Then the sidewalks are about 4 m wide near Lê Lợi (20 m from front to front) and about 5.5 m from 300 m to 800 m (23 m). Now the asphalt is 26 m, and the lots stand at 14.5 m from the middle line.
