# Plan 0037: the look of the streets, and more vehicles

| Field | Value |
|---|---|
| Status | Done (2027-01-02): steps 1 to 6 (report 0037), with the audit in report 0038, section 6, and its corrections in section 7. Approved (2026-12-24) |
| Depends on | Plan 0036 (the whole town). Its step 5 goes into `main` first. |
| Branch | `feat/0037-look-and-vehicles`, one step after the other |
| Changes | AGENTS.md, section 5 (the sun shadow of the web build) and section 5j (the three two-wheelers). Plan 0004, R5. Plan 0032, section 2 and D8. |

## 1. Goal

I ride through the town, and it feels like the Vũng Tàu that I know. The sun is strong and the shade is dark. The road is grey, the sidewalk is dusty red brick, and the walls are old. Trees stand along the street. A small truck, a car, or a xích lô is in the traffic, not only scooters.

![Lê Lợi in the trial](0037/le_loi_trial.jpg)

## 2. Out of scope

- The true front of each house, and the true color of each shop.
- The rain, Tết, and people to talk to.
- To drive or to ride in a new vehicle. They are part of the street.
- The coach and the bus. They come with the arrival (plan 0010).

## 3. What I measured (2026-12-24)

### 3a. The colors

The photos are five of the eight on `docs/reference/mapillary/sheet_park_truong_cong_dinh_nga_nam_1.jpg` (Trương Công Định, 2025-01-05, 14:00). L is the lightness of CIELAB, from 0 (black) to 100 (white).

| What | Photos | Trial |
|---|---|---|
| Part of the picture that is darker than L 20 | 14 % | 7 % at this place, 23 % and 33 % on Lê Lợi |
| Middle of the picture (median L) | 52 | 68 at this place: it has no large trees and no cars. 32 and 29 on Lê Lợi |
| Road in the sun | L 53 to 65, almost no color | L 52 to 66 |
| Road in the shade | L 33 to 43, a little blue | **L 15: too dark** |
| Red brick in the sun | L 61 to 66, about `#B29C8C` | L 53 to 55, about `#A27B62` |
| Leaves: in the sun, in the shade | `#698656`, `#1B302E` | not measured |
| Sky, high | `#7BBDF6` | `#6AACDD` |

`main` has no sun shadow in the real town, on any computer: `VungTau` sets `sun.shadow_enabled = false`. The first trial had too much haze and too much light in the shade, and it looked washed out. Only 2 % to 4 % of its picture was darker than L 20.

![The first and the second trial](0037/first_and_second_trial.jpg)

### 3b. The trees

I compared the tree map of 2019 (`canopy.png`, 4 m for each pixel) with the crowns of the trees of the game (`trees.json`), with the same rule for the two. The number is the part of the two curbs, 2 m out from the asphalt, that is under a crown.

| Street | Map of 2019 | Game |
|---|---|---|
| All the streets with a name (336 km) | 32 % | 12 % |
| **Only the small ones of them (159 km)** | **37 %** | **1 %** |
| Lý Thường Kiệt | 70 % | 2 % |
| Thống Nhất | 63 % | 19 % |
| Hoàng Hoa Thám | 58 % | 31 % |
| Nguyễn An Ninh | 32 % | 18 % |
| Trương Công Định | 27 % | 16 % |
| Lê Lợi | 61 % | 55 % |
| Trần Hưng Đạo | 75 % | 70 % |
| Ba Cu | 41 % | 72 % |
| Thùy Vân | 19 % | 49 % |

The build puts street trees only on the large roads, so the small streets have none.

The map does not see each tree. On Ba Cu it says 41 %, but the photos of 2025 show full rows on the two sides. A crown of the map can also be a tree in a yard. So the map can add a tree, and only a photo can take one away.

On Trương Công Định, the game shows trees with large yellow-green leaves. The photos show medium trees with an open crown and small, dark leaves.

![The same place, real and in the trial](0037/real_photo_and_trial.jpg)

*Photo: DriveWithHoang, Mapillary, CC BY-SA 4.0.*

### 3c. The cost

These are the numbers of Low with the renderer of the web, on 2 processors with no graphics card (`playtests/shadow_cost.gd` of the trial branch, no traffic):

| Place | No shadow | With the shadow of the trial | More |
|---|---|---|---|
| Bãi Trước | 369 draw calls, 211 058 triangles, 269 ms | 411, 237 788, 311 ms | +42, +26 730 |
| Trương Công Định | 310, 134 104, 192 ms | 364, 175 713, 224 ms | +54, +41 609 |
| Lê Lợi | 357, 180 331, 259 ms | 407, 206 862, 317 ms | +50, +26 531 |
| Ba Cu | 349, 191 529, 213 ms | 395, 221 354, 291 ms | +46, +29 825 |

On Trương Công Định, 19 414 of the 41 609 triangles come from small things (parked motorbikes, poles, and others). The trees have few triangles, but they take the most time.

There is almost no room. Step 4 of plan 0036 has at most 292 624 triangles on the web, near Bãi Trước, and the limit is 300 000. So this plan must make room before it adds something. This is where the triangles are now:

| Part | Bãi Trước | Ba Cu | Trương Công Định |
|---|---|---|---|
| The ground and the roads (`VungTau`) | 68 084 | 62 808 | 58 276 |
| The trees (`TreeField`) | 86 186 | 53 732 | 5 802 |
| The boxes of the town | not measured | not measured | 26 554 |

In a street I see little of the far ground and few of the hill trees, because the houses hide them. The web has no occlusion culling, so the game draws them all.

I did not test the trial on a phone, at night, on the beach, or on the hills.

### 3d. The vehicles

The traffic has three two-wheelers and nothing else. The photos of two streets show cars, small trucks, and vans on the road and along the curb:

![Vehicles in the photos](0037/vehicles_in_photos.jpg)

*Photos: DriveWithHoang and sg_front_1, Mapillary, CC BY-SA 4.0 (the sheets `sheet_park_truong_cong_dinh_nga_nam_1` and `sheet_town_bus_le_hong_phong_1`; the links are in `CREDITS.md`).*

These photos are from 2025. I know first-hand that the small truck and the xích lô were very common before that. I also remember the xe ba gác and the xe lam, and the large loads that all of them carried.

By 2019 there were fewer three-wheelers. The province stopped the xe ba gác years before, and paid support for 2 269 of them in Vũng Tàu City, but some still carried fish in 2016. The xe lam went away step by step after a rule of 2004 on the age of vehicles, and old ones became decoration at cafés (section 10).

The xích lô wait in the shade of a large tree, near a junction, on a popular street. I looked for such places on 18 popular streets: a curb 10 m to 35 m from a junction, under a crown of 5 m or more on the tree map of 2019. There are 239 of them, at least 40 m apart on the same street. Lê Lợi has 26, Lý Thường Kiệt 17, Trần Hưng Đạo 15, and Ba Cu 14.

## 4. Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | The branch `spike/0037-light-and-worn-walls` is the target of the look. The builder takes its values and its shaders, but does not merge it. | It has test code: a static dictionary, a corner made by hand, and shaders with the name "trial". |
| D2 | The sun makes real shade in the real town, on all presets and on the web. | It is the largest difference between the game and the photos. |
| D3 | On Low, simple shapes make the shade: the box of a house and its awning, a few cards for a tree, a box for a vehicle. Small things make no shade. | The detail of the shade costs more than it shows. |
| D4 | The game chooses for itself if the device is too slow for the shade. I do not have to measure it. | A phone is not a computer. I did not test one. |
| D5 | First make room, then add. No step ends with more than 300 000 triangles. | See 3c. |
| D6 | The numbers of the light are data for each hour, in `data/look/grading.json`. | Content is data. |
| D7 | A photo gives the target for each color, as a number with a limit. | "It looks better" is not a test. The first trial looked better too, and it was washed out. |
| D8 | The tree map of 2019 adds street trees, also on the small streets. It does not take a tree away. | The small streets have no trees now. The map misses some trees that the photos show. |
| D9 | No vehicle has a brand, a logo, or a real company name. The shape is the type, not the copy of one model. | AGENTS.md, section 4. |
| D10 | This game makes the vehicles with the tools of World (`docs/world-models.md`). The builder does not change World. | World has a car, a van, and a bicycle to start from. It has no small truck and no xích lô. |
| D11 | A wide vehicle has its own size and its own rules. It keeps its lane and it does not go between the others. | One box size for all vehicles (`BODY_SIZE`) is correct for scooters only. |
| D12 | The town keeps some of the time that I remember. The xe ba gác and the xe lam are there in 2019, but they are rare. One number in `data/traffic.json` (`old_town`) makes them more or less common: 1 is the town of 2019, and 5 is the older town that I remember. | It is a memory, not a museum. I can change the number after I see it. |
| D13 | Each step goes into `main` when CI is green two times on its head, and then to the web. The builder does not wait for my look between the steps. | We correct it later. |

## 5. Requirements

Do them in this order. Each step is one merge.

**Step 1: room, light, and shade**

- **R1.** Make room on Low: the far ground, the far roads, and the hill trees that I cannot see from a street. After this, and before the shade, each ride of PT-99 and each page of PT-85 has at most 240 000 triangles. The views from the hills and from the beach stay as they are. Show them before and after.
- **R2.** The sun makes shade in the real town, with the simple shapes of D3. On Low it goes to 45 m, with one split. It adds at most 30 000 triangles and 45 draw calls.
- **R3.** The light of the trial goes into `data/look/grading.json`, for each hour. Two things change from the trial: the shade on the road is lighter (R5), and each hour gets its own values. Look at 06:00, 09:00, 14:00, 17:10, and 20:00, in a street, on the beach, and on a hill. The photo tests of the showcase (PT-72) keep their targets.
- **R4.** Settings gets "Sun shade": automatic, on, off. Automatic is the first value. It turns the shade off when the middle frame time of 5 s is more than 40 ms, and it does not turn it on again in the same session. It does not count the first 10 s after I can move. The play tests set the shade themselves, because the workspace has no graphics card. With the shade off, a soft dark spot stays under each vehicle, person, and street tree. The page also has `shade=on` and `shade=off` in its address, and the line of the times (`times`) shows which one is on.

**Step 2: the ground and the walls**

- **R5.** The colors agree with the photos, at the places of PT-104, at 14:00. The first two lines must hold after step 3, because the trees and the cars make a part of the shade:

  | What | Limit |
  |---|---|
  | Part of the picture that is darker than L 20 | 7 % to 25 % |
  | Median L of the picture on Trương Công Định | 45 to 60 |
  | Road in the sun | L 50 to 68, chroma at most 6 |
  | Road in the shade | L 28 to 45, chroma at most 8 |
  | Red brick in the sun | L 55 to 68 |
  | Leaves in the sun, 10 trees | within 12 (ΔE) of `#698656` |

- **R6.** The road: neutral grey, few cracks, and old patches. A pale concrete gutter and curb take the place of the green strip. There are no white lines along the edges of a small road.
- **R7.** The sidewalk: dusty red brick of 20 × 10 cm, with dry leaves. In front of a house, the ground is old concrete or tiles, and it changes from house to house. Ba Cu, Trương Công Định, and Lê Lợi get red brick (Q1). A photo point of 2017 to 2021 decides for another street. With no photo, use old concrete.
- **R8.** The walls: stains from the top, small peeled spots, and moss at the foot, as in the trial. The shops on Trương Công Định and Ba Cu also get strong colors: yellow, red, and deep blue on about one front in five (status Check).
- **R9.** The far pictures of the fronts are made again (`tools/town/bake_fronts.sh`). No line shows where the near parts end.

**Step 3: the trees**

- **R10.** The tree map of 2019 adds trees on each street with a name. With the rule of 3b, each street of that table is at most 8 points under the map, and the small streets together have at least 20 %. A tree stands on the sidewalk, on the free ground in front of a house, or in a yard behind a wall. Where there is no room, there is no tree. No tree stands on the asphalt, in a house, in front of a hẻm, or on a pole. The trees that the game has now stay.
- **R11.** A new tree type for the streets: 6 m to 9 m high, a clear trunk of 2.5 m to 4 m, an open crown, and small dark leaves. Trương Công Định and Lê Hồng Phong use it. Take the shape from the photos. I do not know the kind of tree (status Check).

**Step 4: vehicles in the traffic**

- **R12.** The new vehicles. The sizes are length × width × height.

  | Vehicle | What it is | Where | Speed | Status |
  |---|---|---|---|---|
  | Xe tải nhỏ (mini truck) | A cab over the front wheels, a short flat bed with low sides, some with a rack or a cover. White, or blue. 3.24 × 1.40 × 1.75 m, wheelbase 1.84 m. Some carry goods: crates, water bottles, furniture, plants. | All streets of 5 m or more, and each hẻm of 3.5 m or more | 20 to 35 km/h | Confirmed that it is common. Size: Source |
  | Xích lô | The driver sits high at the back and pedals. In front there are one or two guests under a roof that folds, or goods (R20). **Plain:** worn bare metal, a faded canvas roof, and an old seat, with no paint and no decoration. Only in the row for tourists at Bãi Sau, about one in three has colors. | All streets, more on the popular ones, on the coast, and near the markets | 8 to 12 km/h | Confirmed that it is common, with guests and with goods, and that it is plain. The colors for tourists came later: my guess, Check. Size: Check |
  | Xe ba gác | A motorbike in front, and a flat cargo bed on two wheels behind it. The driver sits in the open. Almost always with goods. | Near the markets and the fishing ports, and each hẻm of 3 m or more. More in the morning. | 15 to 25 km/h | Confirmed that it was there. Rare in 2019 (D12). Size, about 3.0 × 1.2 m: Check |
  | Xe lam | A small three-wheeler with a round cab for the driver and a box with a roof behind it. The box is open at the back, with two benches, or with goods. Faded green, blue, or grey. 2.92 × 1.38 × 1.67 m, wheelbase 1.97 m. | Between the markets, from 04:30 to 08:00. One stands at a café as a decoration. | 15 to 30 km/h | Confirmed that it was there. Very rare in 2019 (D12). Size: Source. The box: Check |
  | Car | A sedan, a small hatchback, and a 7-seat car. White, silver, black, grey, red. | Streets of 5 m or more | 25 to 40 km/h | Source (photos) |
  | Taxi | The sedan and the 7-seat car with a roof sign "TAXI". White, or white and green. No company name. | As the car, more on the coast and at bến xe | 25 to 40 km/h | Check: the colors |
  | 16-seat van | High roof, white, or black. The sides have no name. | Streets of 7 m or more | 25 to 40 km/h | Source (photos) |
  | Xe đạp (bicycle) | A city bicycle with a basket in front and a rack at the back. | All roads, more in the morning | 8 to 14 km/h | Source |
  | Tourist car | A long open car with 3 or 4 rows of seats and a roof. | Hạ Long, Thùy Vân, and Quang Trung only | 15 to 25 km/h | Source. The look: Check |

- **R13.** Two people ride on some of the scooters: an adult behind the rider, or a child. This is about one scooter in four (status Check).
- **R14.** `data/traffic.json` gives the share of each vehicle for each kind of road, and other shares for the coast. The first values for a main street: two-wheelers 82 %, cars and taxis 8 %, mini trucks 4 %, bicycles 3 %, vans 2 %, xích lô 1 %. On the coast, 3 % are xích lô and 1 % are tourist cars. Near the markets, 2 % are xe ba gác. They take the place of two-wheelers. In all the town, at most two xe lam drive at the same time, with `old_town` at 1. All of them have the status Check. The most vehicles of each preset stay the same.
- **R15.** Each kind of vehicle has its own box, its own turn, and its own line from the curb. A wide vehicle:
  - uses only a road where it fits, with 0.5 m of free room on each side;
  - never has a wheel on a sidewalk, also at a corner, and never turns around in the street;
  - stays behind a slower one until the other half of the road is free;
  - stops behind me, and sounds a car horn by the rules of PT-91.

  Scooters go around a slow or a wide vehicle. I can ride behind one and pass it.
- **R16.** At most 2 500 triangles for a car, a truck, or a van near me on Low, and 3 000 for a three-wheeler with its people. A load has at most 800. Far away, each one is a card. The wheels turn, and the feet of the driver of a xích lô move with the pedals. The windows are dark, and a driver shows behind the front window when I am near.

**Step 5: things that stand still**

- **R17.** Cars, mini trucks, and vans stand along the curb of the streets of 8 m or more: on a main street one each 25 m to 40 m, and fewer on the others. They do not stand at a corner, in front of a hẻm, a gate, or a crossing. The traffic and I have room to pass.
- **R18.** Xích lô wait at the curb in the shade of a large tree, near a junction, on the popular streets. Choose 40 to 60 of the 239 places of 3d, with one to three xích lô at each. Three to six also wait in a row at Bãi Sau, from 06:00. A driver sleeps in his own front seat, or talks with another driver, or looks for a guest. When the sun moves, the row stands on the side with shade. A tree of R10 must stand there: if it does not, take another place.
- **R19.** A quán cóc, as in the trial, stands at 30 to 50 corners and shady places: an umbrella, low plastic stools, iced tea, and coffee. Some have guests at the correct hours. It never blocks the way. The names on the signs are the kind, not a real name.

**Step 6: the loads**

- **R20.** The xích lô, the xe ba gác, the xe lam, and the mini truck carry large loads. Make a set of shared loads, and put them together in different ways: a wardrobe, a mattress, a refrigerator, long pipes, sacks of rice, crates of bottles, gas bottles, baskets of fish with ice, bundles of vegetables, foam boxes, plastic chairs in a high stack, and cages with chickens. Rubber straps or ropes hold them.
- **R21.** About one xích lô in three carries goods, and near a market two in three. Almost each xe ba gác carries goods. Some loads are higher than the driver, or 1 m longer than the vehicle. The box of the vehicle (R15) has the size of its load, so that nobody goes through it. A vehicle with a large load goes slower.

## 6. Budgets

They hold after each step. If one does not hold, make the ranges or the parts smaller. Do not change the limit.

| What | Limit |
|---|---|
| Low, each view of PT-69, PT-99, and PT-102, and each page of PT-85 | 600 draw calls, 300 000 triangles |
| Web, the middle frame time with the shade, against `shade=off` in the same page | At most 35 % longer, in the workspace |
| Web, first moment that I can move | At most 10 % later than `main` before this plan, on the same day |
| Web, heaps (R16 of plan 0009) | 1 000 MB, also at the end of the ride of PT-99 |
| Web, the traffic (D11 of plan 0032) | 10 % of the time of the frames |
| The start pack of the web | At most 3 MB larger. The near levels of the vehicles go in the pack `models` |

## 7. Play tests

The builder checks that these numbers are free, and takes the next ones if not. (2026-12-24: PT-102 was in use, so the numbers are two higher. PT-103 `hidden_parts` tests R1: the picture with the table of the hidden parts is the same as the picture with all the parts.)

- **PT-104 `street_look`.** Eight places, each with a photo: Trương Công Định, Ba Cu, Lê Lợi, Lê Hồng Phong, Thùy Vân, Hạ Long, a hẻm, and Bãi Trước. It takes a picture at 14:00 and measures R5. It takes pictures at the other hours of R3, and puts the photo and the game side by side on one sheet. It also takes each picture with `shade=off`.
- **PT-105 `street_trees`.** I walk 200 m on each of six streets of the table in 3b. I do not bump into a tree in the middle of the sidewalk, and the numbers of R10 hold.
- **PT-106 `wide_vehicles`.** I ride behind a mini truck and pass it. I pass a xích lô, and a xe ba gác with long pipes. I meet a van on a street of 7 m. I stand in front of a car, and it stops. I cross the street on foot. No box touches me, a house, a sidewalk, or another vehicle in 10 minutes of the clock, at three junctions.
- **PT-107 `parked_and_waiting`.** I ride past 20 parked cars and past the row of xích lô at Bãi Sau, and I walk to a quán cóc. Nothing blocks me. At six of the places of R18, at 09:00 and at 15:00, the xích lô stand in the shade.
- PT-90, PT-91, PT-92, PT-94, PT-98, PT-99, and PT-101 pass with the new vehicles.

## 8. Acceptance

1. PT-103 to PT-107 pass, and the budgets hold.
2. The sheet of PT-104 shows a street and its photo side by side, and I can say which street it is.
3. I ride on Trương Công Định, Lê Lợi, and Thùy Vân on my phone, and it feels like home.

## 9. Open questions

The builder uses the value in the last column until I answer. No question stops the work.
My approval of this plan is also my approval of the values of section 5 with the status Check. I correct them after I see them.

| # | Question | Until I answer |
|---|---|---|
| Q1 | What did the sidewalk of Lê Lợi look like in 2019? The red brick comes from photos of Ba Cu and Trương Công Định of 2025. | Red brick |
| Q2 | What color were the lines in the middle of the road in 2019? A photo of Hạ Long of 2018-07-29 shows white. The photos of 2025 show yellow. | White |

My answers of 2026-12-24 are in the plan: where the xích lô wait and that they carry goods (3d, R18, R21), that they are plain (R12), the xe ba gác, and the xe lam (R12, D12). How people use the street is plan 0038.

## 10. Sources

- Mini truck: the size is in the tables of [2010](https://bonbanh.com/thong-so-ky-thuat-xe-suzuki-super_carry_truck-nam-2010) and [2016](https://bonbanh.com/thong-so-ky-thuat-xe-suzuki-super_carry_truck-nam-2016) of the most common one. The model of [2019](https://bonbanh.com/thong-so-ky-thuat-xe-suzuki-super_carry_truck-nam-2019) is longer (4.195 m), but in January 2019 the old ones were on the street. Photos: Mapillary `3552164848422917` and `1312973226510239`.
- Xích lô: [Sài Gòn Giải Phóng, 2017-10-19](https://www.sggp.org.vn/xich-lo-du-lich-post453591.html) tells of the drivers at Bãi Sau, from about 06:00 until late in the evening, with more guests at weekends and on holidays.
- Tourist car: [Pháp Luật TP.HCM](https://plo.vn/tuyt-coi-doanh-nghiep-chua-duoc-phep-thi-diem-van-dua-xe-cho-khach-du-lich-o-vung-tau-post785138.html) says that the pilot in Vũng Tàu started in 2016.
- Xe ba gác: [RFA, 2016-06-18](https://www.rfa.org/vietnamese/in_depth/vav061816-06182016101630.html).
- Xe lam: the end after 2004 is in [VietNamNet](https://vietnamnet.vn/nho-xe-lam-sai-gon-xua-114183.html), and the decoration at cafés is in [VietNamNet](https://vietnamnet.vn/xe-30-cay-vang-thoi-di-vang-hoi-sinh-gia-tram-trieu-502251.html). The size is the one of the Lambro 550 of [1965](https://thelambro.com/information/Lambro450_550.html). Later ones are up to 3.48 m long.
- The trial: the branch `spike/0037-light-and-worn-walls`. Its views are in `playtests/look_trial.gd`, and the measures of 3c are in `playtests/shadow_cost.gd`.
