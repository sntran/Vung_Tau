# Plan 0038: how people use the street

| Field | Value |
|---|---|
| Status | Draft (2026-12-24) |
| Depends on | Plan 0037 (the new vehicles, their sizes, and the loads) |
| Branch | `feat/0038-how-people-use-the-street`, one step after the other |
| Changes | Plan 0032, D5 and D9 (the traffic and me). Plan 0036, R12 (the people of the town). |

## 1. Goal

A street of Vietnam is alive because of what people do on it. A whole family sits on one scooter. A family bargains with a taxi driver, so that all of them fit in one car. Scooters go up on the sidewalk to pass the traffic. People walk across a busy street as if it has no vehicles, and the traffic goes around them. I learn to cross the street as they do.

I remember all of this first-hand.

## 2. Out of scope

- To ride in a taxi or in a xích lô as a guest.
- Accidents. Nobody falls, and nobody is hit.
- Traffic lights, and the police.

## 3. What is there now

- A scooter has one rider. Plan 0037 (R13) adds a second person.
- The people of the town (`TownPeople`) wait at a small street until no vehicle comes. They do not go onto a street that is wider than 9 m (`CROSS_M`).
- When I walk into the way of a vehicle, it stops and sounds its horn (plan 0032, D9). So the game teaches me the wrong thing: that I must wait for an empty street.
- Each vehicle stays on the asphalt (`_body_on_road()`).

## 4. Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | The common habits are always there. The rare ones come one at a time, near me, with some minutes between them. | A family of six on one scooter is a sight because it is rare. With one on each street, it is a joke. |
| D2 | The game shows these habits with respect. Nobody laughs at them. | AGENTS.md, section 4. People carry much with little, and they do it well. |
| D3 | To cross the street is a custom that I learn. It has a card in the notebook. | Each traveler remembers the first street that they crossed in Vietnam. |
| D4 | The traffic trusts a person who walks at the same speed. It does not trust a person who runs or stops. | This is why it works in real life. |
| D5 | A scooter on the sidewalk gives way to each person there. | It must feel busy, not dangerous. |

## 5. Requirements

**Step 1: across the street**

- **R1.** People of the town cross each street, also a wide and busy one, and also between the junctions. They look, and they go at a slow and even speed of 0.8 to 1.1 m/s. Some hold a hand out, low, to the side of the traffic. They do not wait for an empty street. Before a truck, a car, or a van that is near, they do wait.
- **R2.** The two-wheelers go around a person who crosses. They slow down a little and pass behind the person, with at least 0.6 m between them. Most of them do not stop, and they do not sound the horn. A wide vehicle slows down and stops.
- **R3.** The same rule is for me. When I walk across at an even speed, the traffic goes around me. When I run, stop, or go back, the vehicles near me brake, and they can sound the horn. Then they go around me again.
- **R4.** The first time that I stand at a busy street, a person near me crosses first, so that I can see it. After my first crossing at an even speed, I get the card "Qua đường · Crossing the street" (section 6).

**Step 2: one scooter, the whole family**

- **R5.** The number of people on a scooter: one 70 %, two 22 %, three 5 %, four 3 % (status Check). Three is two adults with a child between them, or one adult with two children. Four is two adults and two children, one of them in front of the rider. A school child sits behind a parent from 06:30 to 07:30 and from 16:30 to 17:30.
- **R6.** Five or six people on one scooter is a rare sight (R12).
- **R7.** Some scooters and bicycles carry a large load behind the rider: a foam box, a stack of trays with eggs, baskets, sacks, a bundle of balloons, or a sheet of glass that the person behind holds. This is about one in fifteen (status Check).

**Step 3: the taxi**

- **R8.** A group waits at the curb with its bags and holds out a hand for a taxi: at bến xe, the hotels, Bãi Sau, and the large restaurants. A taxi stops, they go in, and it drives away. Sometimes the taxi has guests and does not stop. Sometimes two groups go to the same taxi, and one of them gets it.
- **R9.** A family of six stands at the window of a small taxi and talks with the driver (section 6). Then all six go in, with the children on the laps, and the car drives away a little lower than before. This is a rare sight (R12). I can stand near them and listen.
- **R10.** Behind a taxi that stops, the traffic waits or goes around it.

**Step 4: the sidewalk as a road**

- **R11.** When a scooter waits behind a wide vehicle for more than 4 s, and the sidewalk beside it has a free way of 1.2 m, it can go up on the sidewalk. It uses a ramp or a low part of the curb. It goes at most 10 km/h, passes the vehicles that wait, and comes back to the road. Others follow it. It happens at the busy hours, on the streets with shops. It does not go through goods, tables, trees, or parked motorbikes. It stops for each person on the sidewalk, and for me. People step aside, and nobody shouts.

**Step 5: the rare sights**

- **R12.** One list in data (`data/street_sights.json`) has the rare sights: six people on one scooter, the family of R9, a xích lô with a wardrobe that is higher than the driver, a xe ba gác with pipes of 6 m, a scooter with a refrigerator, a scooter with a dog that stands in front, and a xe lam that is full. One of them comes near me each 3 to 5 minutes of the clock, not the same one two times in 30 minutes. It comes from a place that I cannot see, and it goes past me.
- **R13.** The Lens app of the phone has a card for each sight, with the Vietnamese words.

## 6. The words

These are my first words for them. I correct them before the voices are made.

The talk with the taxi driver:

| Who | Vietnamese | English |
|---|---|---|
| The father | Chú ơi, sáu người đi một xe được hông chú? | Excuse me, can six of us go in one car? |
| The driver | Sáu người lận hả? Xe bốn chỗ mà anh. | Six? This car has four seats. |
| The mother | Có hai đứa nhỏ hà, ngồi trong lòng được mà. | Two of them are small. They can sit on our laps. |
| The driver | Công an thấy là phạt tui đó chị. | If the police see it, they fine me. |
| The father | Gần xịt hà chú, ra Bãi Sau thôi. | It is very near, only to Bãi Sau. |
| The driver | Thôi, lên đi. Mấy đứa nhỏ ngồi thấp thấp giùm tui nghen. | All right, get in. Kids, sit low for me, please. |

The card "Qua đường · Crossing the street": *Walk slowly, and keep the same speed. Do not run, do not stop, and do not go back. The riders look at you and choose their way around you. Wait for cars and trucks: they cannot go around you so easily.*

## 7. Budgets

The budgets of plan 0037 (section 6) stay. Also:

| What | Limit |
|---|---|
| A family on a scooter, near me on Low | 3 900 triangles for three, 4 800 for four, 6 500 for six, and at most one with six |
| Rare sights at the same time | 1 |
| The people of the town on Low (plan 0036) | At most 8 who walk and 6 who stand, also with the groups of R8 |

## 8. Play tests

The builder takes the next free numbers. The first is the one after the play tests of plan 0037.

- **`cross_the_street`.** At 17:00 I cross Ba Cu, Lê Hồng Phong, and Thùy Vân on foot with the joystick. At an even speed: nothing touches me, no horn sounds for me, and the traffic goes on. With a stop in the middle, and with a run: nothing touches me, and a vehicle brakes. I get the card one time only. For 5 minutes I look at the people who cross: at least 10 cross, and nothing touches them.
- **`families`.** On four streets at 07:00 and at 17:00, the test counts the people on the scooters, and takes a picture of each kind from near. No body goes through another body.
- **`taxi`.** I watch a group get a taxi, and I listen to the talk of R9 to its end. I also stand in their way, and I ride past the taxi.
- **`sidewalk_riders`.** A taxi stops on Ba Cu at 17:00. At least one scooter goes over the sidewalk and comes back. I stand on the sidewalk in its way: it stops. It touches nobody and no thing.
- **`sights`.** In 30 minutes of the clock at a fast time, 6 to 10 sights go past me, on different streets, and none appears where I see it.
- PT-90 to PT-94, PT-98, PT-99, PT-101, and the play tests of plan 0037 pass.

## 9. Open questions

| # | Question | Until I answer |
|---|---|---|
| Q1 | Are the words of section 6 how people in Vũng Tàu say it? | No voice is made. The subtitles show the words. |
| Q2 | How common were three or four people on one scooter in 2019? I remember an older time. | The numbers of R5 |
| Q3 | Which other rare sights do I remember? | The list of R12 |
