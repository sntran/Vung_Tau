# Plan 0039: leaves, shop fronts, and the things near me

| Field | Value |
|---|---|
| Status | Draft (2026-12-27). It is approved when I send it to the builder. |
| Depends on | Plans 0037, 0038, and 0040. They go into `main` first. |
| Branch | `feat/0039-leaves-and-shops`, one step after the other |
| Changes | Plan 0036, R3 and R4 (the parts and the signs). Plan 0020, R4 (the leaf cards). Plan 0004, D3 (the quality of the web). |

## 1. Goal

The street looks right from far now. This plan makes it look right from near. The trees have small leaves in layers, with sky between them. A grocery is full of goods, a clinic is not, and a food cart is a food cart. The road and the walls get relief and shine.

## 2. Out of scope

- The rain, the puddles, and what they mirror. They need the weather first.
- The moving light under shallow water. A person in a street does not see it.
- The true shop at each address.
- The insides of the shops that I can walk into.

## 3. What I found (2026-12-27)

### 3a. The twelve techniques

A video said that a game needs twelve techniques to look real. This is what the game has at `023e0a70`:

| State | Techniques |
|---|---|
| It has them | Noise on the surfaces, soft shadows, the sun through the leaves, the glow of the lamps, the color of a film (AgX) |
| Only on a computer, or only on the sea | Dark corners (Medium and higher), fog in the light (Ultra), relief from a normal map (sea), light on the edges (sea) |
| It does not have them | Different shine on one surface, mirror pictures, light patterns under water |

I added relief, shine, dark corners, and clouds to the web version, on the branch `spike/0039-surface-detail`. The road looks better, and the street almost does not change. So these techniques come last in this plan.

![A photo, the game, and the trial](0039/surfaces.jpg)

*Photo: DriveWithHoang, Mapillary, CC BY-SA 4.0.*

### 3b. The leaves

![The leaves](0039/leaves.jpg)

*Photo: DriveWithHoang, Mapillary, CC BY-SA 4.0.*

- A leaf card is one picture of 256 pixels for a branch of 1.15 m. Its leaves are triangles that touch, so a card looks like one large leaf.
- The branches of the real tree lie flat, in layers. The top of a layer is light, and the shade under it is dark. The branches of our tree point up and out, as a brush.
- The trial has more and smaller leaves (a card of 512 pixels). It is better at the edge of a crown, and it costs no more triangles. But the crown became flatter: the contrast of the small details went from 19 to 23 down to 17 to 21. The photos have 19 to 31. (The number is the spread of the light after a blur of 3 pixels is taken away, in a picture of 512 pixels.) So small leaves alone are not enough. The layers must make light and shade.

### 3c. The shop fronts

![A shop front](0039/shop_front.jpg)

*Photo: DriveWithHoang, Mapillary, CC BY-SA 4.0.*

- **An error: the goods do not agree with the sign.** The game has four sets of things for the front of a shop. All shops of the kinds "shop" and "glass" have the same three boxes of groceries. So a clinic (PHÒNG KHÁM) and a beauty shop (LÀM ĐẸP) sell groceries on the sidewalk.
- 30 014 open fronts have a sign, and 24 445 of them have room for things outside. So each better set shows in many places.
- The other 5 569 show nothing, because they have less than 1.6 m of free ground. In the photos, such a shop hangs its goods under the awning.
- A front in the game has one sign. In the photos, a front has two to four: a large board, a banner on the edge of the awning, a small light box across the sidewalk, and papers on the glass.
- The food cart is three plain boxes.
- The trial has bags on strings, crates, and a cart with wheels, pots, and an umbrella. It adds at most 2 020 triangles to a view, and no time that I can measure.

### 3d. The cost of the trials

The renderer of the web, Low, 14:00, no traffic, 2 processors with no graphics card. The time of one view can change by about 17 % from run to run, so these numbers show only that no trial is much slower.

| Trial | Before | After |
|---|---|---|
| Surfaces, Trương Công Định | 174 ms, 87 512 triangles | 203 ms, 87 474 |
| Surfaces, Lê Lợi | 277 ms, 153 974 | 241 ms, 152 482 |
| Surfaces, Ba Cu | 331 ms, 187 650 | 281 ms, 189 530 |
| Leaves, Ba Cu | 276 ms, 190 696 | 292 ms, 189 301 |
| Shop fronts, a hẻm | 204 ms, 112 955 | 206 ms, 113 151 |

I did not test a phone.

## 4. Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | The order is: the shop fronts, the leaves, the near things, the surfaces, and the quality. | The first ones are the largest differences from the photos. The surfaces are the smallest. |
| D2 | The sign decides what stands and hangs in front of a shop, and what is behind its glass. | A wrong thing is worse than no thing. |
| D3 | A real photo of the kind of shop decides its set. With no photo, the set has the status Check. | I must not invent what a shop sells. |
| D4 | The branch `spike/0039-surface-detail` is an example. The builder takes ideas from it, but does not merge it. | It is test code. Section 5 names its faults. |
| D5 | The web version makes itself better on a fast phone, and it asks nothing. | A new phone can do more than Low, and I do not want a question at the start. |
| D6 | No real brand on goods, bags, crates, or banners. | AGENTS.md, section 4. |

## 5. Requirements

Do them in this order. Each step is one merge.

**Step 1: the shop fronts**

- **R1.** Each of the 54 signs of `data/world/town_signs.json` names a set of things (`front`) and a room (`room`). A unit test fails when a sign has none. The sets are data: `data/world/shop_sets.json`.
- **R2.** The first sets:

  | Set | Signs | Things |
  |---|---|---|
  | Grocery | tạp hóa | Bags on strings, steps with boxes, crates of bottles, a fridge for drinks, tubs, brooms |
  | Noodles and rice | phở, bún bò, quán ăn, cơm tấm, bánh khọt | A cart or a counter with pots and steam, low steel tables with sauces and chopsticks, stools |
  | Bánh mì | bánh mì | A glass cart with bread, a small umbrella |
  | Seafood and beer | hải sản, quán nhậu, lẩu - nướng, bia | Tanks and tubs with water, plastic tables and chairs in stacks, crates of beer |
  | Drinks | cà phê, trà sữa, sinh tố, nước mía | Low chairs that look at the street, a counter with glasses, fruit, or the press for sugarcane |
  | Clothes and shoes | thời trang, giày dép | Racks with clothes, two or three figures, a basket with low prices |
  | Repairs and building | sửa xe, rửa xe, vật liệu, điện máy | Tires, an air pump, a motorbike on a stand, pipes, buckets, tins of paint |
  | Flowers and gifts | hoa tươi, quà tặng, đồ chơi | Buckets with flowers, stands with cards, large balls and toys in nets |
  | Quiet shops | phòng khám, nha khoa, nhà thuốc, ngân hàng, văn phòng, nhà đất, vàng bạc, trường học, and all the others | No goods. A board with hours, plants, a mat, and chairs behind the glass |

- **R3.** The room behind an open front or a glass front agrees with the set: a clinic has a desk and chairs, not shelves with goods.
- **R4.** A shop with less than 1.6 m of free ground has things too: they hang under the awning or stand in its opening. Nothing is in the way of a person on the sidewalk.
- **R5.** Shops with the same set are not the same: each one leaves some things out, turns some, and has its own colors. Two neighbors with the same set never look the same.
- **R6.** On a street with shops, a front has two to four signs: the board, a banner with the kind of the shop on the edge of the awning, a light box across the sidewalk, and price boards with things that a shop of that kind sells. The words are data. I correct them (Q1).
- **R7.** At the closed hours, the things are inside, and the shutter is down.

**Step 2: the leaves**

- **R8.** The leaves of the trees of the town have the size of the photos: about 4 cm to 9 cm for the street tree and the shade trees (status Check). No picture of a card looks like one large leaf. The types of the hills do not change.
- **R9.** The street tree grows in flat layers, as in the photo of 3b: light on the top of a layer, dark under it, and holes with sky. The contrast of the small details in a crown is 20 to 32, measured as in 3b, at 14:00 and at 10 m to 30 m.
- **R10.** The far form of a tree has the same color, light, and holes as the near form. I see no change of form when I ride.
- **R11.** The pictures of the cards of all the types of the town together are at most 2 MB larger.

**Step 3: the things near me**

Plan 0040, step 4, has R12 and R13 now. Only R14 stays in this plan.

- **R12.** Nothing within 5 m of my way is a plain box that is larger than 30 cm. The food cart, the tables, the stools, the crates, and the counters have the shape of the real thing. Use the goods of plan 0037 (`hang_*`) and models of World where they exist, and parts where I need many.
- **R13.** The carts are of four kinds: hủ tiếu, bánh mì, nước mía, and fruit. Each one has its seller at its hours.
- **R14.** The windows, the gates, and the wires near me have clean lines. In the pictures of 3a, a wire is a row of steps, and a gate far away is a cloud of dots.

**Step 4: the surfaces**

- **R15.** The road has the bands that the tires polish, and a dark line of oil between them. It shines a little when the sun is low. The brick, the concrete, and the plaster have relief. Tiles, glass, and metal shine more than plaster.
- **R16.** On the web too, a corner is darker: under a ledge, in a window, at the foot of a wall, and under an awning. The sun comes through the cloth of an awning.
- **R17.** Thin clouds of the dry season are in the sky. They move slowly, and they take the color of the sun in the evening.
- **R18.** Three faults of the trial must not be in the game: the dots on the wooden shutters (use the known slope of a slat, not the change from pixel to pixel), the clouds that are too strong and too large near the horizon, and a road that looks wet at noon.

**Step 5: the quality on a fast phone**

- **R19.** The web version starts on Low. When the middle frame time of 10 s is under 14 ms, it makes one thing better, in this order: the picture at full size (scale 1.0), then the near parts of the houses and the near leaves to the distances of Medium. When it goes over 25 ms, it goes back one step and stays there in this session.
- **R20.** A change does not stop the picture for more than 100 ms. The line of the times (`times`) shows the step. The setting "Quality" of the player comes first: then nothing changes by itself.

## 6. Budgets

| What | Limit |
|---|---|
| Low, each view of PT-69, PT-99, PT-104, and the new play tests | 600 draw calls, 300 000 triangles |
| Steps 1 to 3 together, in one view on Low | At most 15 000 triangles and 25 draw calls more |
| Web, the middle frame time of the ride of PT-99 | At most 8 % longer than before this plan |
| Web, the first moment that I can move | At most 5 % later |
| Web, the start pack | At most 4 MB larger |

## 7. Play tests

The builder takes the next free numbers.

- **`shop_fronts`.** I walk past 40 shops on five streets, at 09:00, 14:00, 19:00, and 23:00. At each one, the things agree with the sign, and I can pass on the sidewalk. A picture of each set stands next to its photo.
- **`leaves`.** Four streets with trees, at 14:00 and at 17:00. The test measures R9 and puts each crown next to its photo. I ride 200 m toward a tree, and the test finds no jump of its form.
- **`near_things`.** I walk to each kind of cart, table, and counter, and I look at it from 1 m, 2 m, and 5 m.
- **`auto_quality`.** The test gives false frame times: fast, slow, and changing. The steps of R19 go up and down as they must, and never back and forth.
- PT-104 (`street_look`) and PT-108 (`ride_home`) at 07:00, 14:00, 17:00, and 20:00, with the pictures before and after each step.
- PT-85, PT-94, PT-99, PT-100, PT-101, and the play tests of plans 0037 and 0038 pass.

## 8. Acceptance

1. The play tests pass, and the budgets hold.
2. I can say what each shop sells before I read its sign.
3. In the picture of a crown next to its photo, I look at the tree first, and not at the leaves.

## 9. Open questions

The builder uses the last column until I answer. My approval of this plan is also my approval of its values with the status Check.

| # | Question | Until I answer |
|---|---|---|
| Q1 | Which words were on the banners and the price boards of a tạp hóa, a quán ăn, and a cà phê? | Only the kind of the shop, and the names of common dishes and drinks |
| Q2 | Which shops of my street do I remember best, and what stood in front of them? | The sets of R2 |
| Q3 | Is the ride smooth on my phone with "Quality: High"? | The steps of R19 stay as they are |

## 10. Sources

- The photos: `docs/reference/mapillary/sheet_park_truong_cong_dinh_nga_nam_1.jpg` (`1024021789789684` for the leaves, `824656189749041` for the shop front) and `CREDITS.md` there.
- The numbers of the shops: `data/geo/build/town/lots.png` at `023e0a70`.
- The trials: the branch `spike/0039-surface-detail` (`dcb9c86b` the surfaces, `afe2746c` the leaves, the shop front, and the cart).
- The video about the twelve techniques: a file that I got on 2026-12-27. It is not in the repository.
