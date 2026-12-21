# What boids lacks for a town

Plan 0032 moves the traffic of Vũng Tàu with the rules of boids (commit `e0f78a6`), through a port in GDScript (way B, `docs/sim/test.md`). The library did not have some things that the traffic needs. I made them in this repository for now (`scripts/sim/`, `scenes/world/traffic.gd`). This list tells each user of the library what is missing, why a user needs it, and what I made in its place. Each item is for all users, not only for this game.

## 1. Walls of any shape, with the slide

**What is missing.** The walls of boids are the cells of a grid (`boids_grid`), and an obstacle is a circle. A wall on a slant, or the edge of a box, is a line of steps in a grid.

**Why a user needs it.** A street has a curb along it, and a building is a box. A boid that goes along a curb on a slant hits each step of the grid. A user with roads, rooms, fences, or the outline of a building needs walls as lines (segments) and as polygons. The movement must slide along them, as it slides along the cells now (`blocked`).

**What I made.** After each step, `Traffic._stepped()` moves a vehicle back to the nearest point of the band of its lane (`TrafficRoutes.road_point()`) and out of the outline of a house (`DataLots.outside_point()`), and takes away the part of its velocity that goes out.

**Request.** Walls as segments and polygons (`set_obstacle` with a shape, or a new kind of wall), used by `walls`, `avoid`, and the contacts of the movement.

## 2. A path with an offset and a width

**What is missing.** `follow` takes one line. All the boids that follow it go to the same line.

**Why a user needs it.** Many boids share one road, one corridor, or one river, but each keeps its own place across it: the vehicles of a lane spread over its width, and the walkers of a sidewalk do not walk in one file. Each boid needs a line parallel to the path, at its own distance to the right of the path, and a band that it does not leave.

**What I made.** `TrafficRoutes.line()` makes the parallel line of each vehicle (its "spread" in the lane). Where a path turns, the two parallel parts meet at the point where they cross (`TrafficRoutes.join()`); with no join, the line cuts the corner or makes a loop.

**Request.** `follow` with the options `offset` (the distance to the right of the path) and `width` (the band), with the correct corners of the parallel line.

## 3. A path in parts

**What is missing.** A boid has one path. When it comes to the end of a road and goes onto the next road, the user gives it a new path.

**Why a user needs it.** Routes in a graph: roads, the corridors of a building, the ways of a park. When the new path starts at the end of the old one, the boid sees no turn ahead and turns too late; it goes past the corner.

**What I made.** Near the end of its lane (`Traffic.CORNER`, 15 m), a vehicle follows its lane joined with its next lane, and goes to the next lane when it is nearer to it (`Traffic._on_next()`).

**Request.** `follow` with the next part of the path (or a way to add a part to the end of a path while the boid follows it).

## 4. Slow down before a turn

**What is missing.** `cruise` keeps one speed. `follow` does not look at the bend of the path ahead.

**Why a user needs it.** A boid that comes to a sharp turn at its full speed cannot make the turn with its `max_force`: it goes wide, out of the road or into a wall.

**What I made.** A vehicle slows to `Traffic.TURN_SPEED` (4.5 m/s) near a turn of more than 30°, and follows a point nearer to it in the turn (`TURN_AHEAD`).

**Request.** `follow` (or `cruise`) that looks at the bend of the path ahead and gives the speed that the turn permits (the speed squared divided by the radius of the turn at most `max_force`).

## 5. Stop behind a body that the boid cannot pass

**What is missing.** `arrive` stops at a point. `dodge` with `brake` slows a boid, but it does not stop it at a gap behind a body in its way.

**Why a user needs it.** Queues: vehicles behind a stopped vehicle in a narrow street, people at a door. The boid must look ahead along its path. When a body is in its line and the band has no room at its side, it slows down with a braking and stops a gap behind the body. When the body goes, it goes on.

**What I made.** `Traffic._react()` gives the boid a highest speed (`max_speed`) of the square root of (2 × the braking × the distance to its stop point).

**Request.** A rule for a queue, with the options `braking`, `gap`, and the width of the band.

## 6. Long bodies

**What is missing.** A body is a circle.

**Why a user needs it.** A scooter is 1.9 m long and 0.7 m wide. A circle with a radius of 0.95 m keeps two scooters side by side 1.9 m apart: a stream of scooters is much denser than that. A circle with a radius of 0.45 m lets two scooters in one line go into each other. Cars, boats, and animals are long too.

**What I made.** The circle of a vehicle is 0.45 m. A vehicle that stops behind a body adds the half length of the two bodies (`Traffic.VEHICLE_REACH`, `Traffic.RIDING_REACH`). Near me, the box of a vehicle along its heading keeps a gap from the capsule of my scooter in each direction: a step that takes it nearer brakes it along its heading and puts it back at the gap (`Traffic._off_my_body()`). A vehicle that turned into Ba Cu 5 m behind my scooter still turned when it came to me, and the end of its box went into my scooter (plan 0032, section 9, PT-91).

**Request.** A body with a length along the heading of the boid (a capsule), used by `separation`, `dodge`, and the contacts of the movement.

## 7. The clock of a boid

**What is missing.** `gen_boid` waits its tick after each step. The time of the step adds to the tick.

**Why a user needs it.** With a tick of 100 ms a boid makes 9.85 steps each second at the full speed of a processor, and fewer on a slow one. A user who asks for 10 steps each second does not get them.

**What I made.** In `TownSim` each boid makes a step at each tick of 100 ms of the time of the game, counted from its last tick: the time of a step does not add.

**Request.** A tick from the start of a step to the start of the next step.

## 8. All the boids of a world in one step

**What is missing.** Each boid is a process with its own timer and messages.

**Why a user needs it.** In a runtime with one processor and no JIT (the WebAssembly runtime of BEAM.com), the cost of the processes is the limit. With the processor 4 times slower, 150 boids made 7.5 to 8 steps each second (`docs/sim/test.md`). A user on the web or on a small device needs more boids at the same rate.

**What I made.** The port: one call steps all the boids (`TownSim.advance()`; on a computer in a thread, `begin_advance()`).

**Request.** A mode of the world that steps all its boids in one call (one process), with the same rules and results.

## 9. The default radius of `dodge` with bodies

**What is missing.** With no `radius`, `dodge` takes a quarter of `perception`.

**Why a user needs it.** With bodies, the radius of `dodge` is the gap between the edges. A boid that must see 10 m ahead (`perception` 10) gets a gap of 2.5 m, too large for a street or a crowd: the boids push each other out of a narrow way.

**What I made.** Each vehicle gives `dodge` a radius of 0.3 m (`Traffic.DODGE_GAP`).

**Request.** With bodies, a default radius that does not come from `perception` (for example 0).

## 10. The part of the user in a step

**What is missing.** The step of a boid is the steering and the movement. A user who must change the boid after its movement (a wall of its own, a counter, the place of the boid on its route) does it after the step, from another process, with `boids:update/3`.

**Why a user needs it.** The change must be at each step, before the other boids see the boid. From another process it comes late, and it costs a message for each boid at each step. In a game the main loop then does the work of each step of each boid: in this game that took 5 ms of a frame of the main thread for 60 vehicles (the limit is 2 ms).

**What I made.** `TownSim.after_step`: a function that gets the boid after its movement, in the thread of the simulation, and can change its place, its velocity, and its rules (`Traffic._after_step()`).

**Request.** An option of a boid or of a world: a function that runs after the movement of each step, in the process of the boid, and gives the new state of the boid.


## 11. Walk to the end of a path and back

**What is missing.** `follow` with `loop` goes around a closed path. With no `loop`, the boid stops at the end of the path (`arrive`).

**Why a user needs it.** The walkers of a park, the guards of a wall, and the animals of a pen go along their way to its end, turn, and come back. The user must give the boid a new path at each end.

**What I made.** A walker of the showcase turns back `ShowcasePeople.END_M` (1 m) before the end of its way, and gets the path of its lane in the other direction (`ShowcasePeople._after_step()`).

**Request.** `follow` with a mode "back" (the boid turns at each end of the path) next to `loop`.

## 12. Turn back when the boid does not go on

**What is missing.** A boid that cannot pass (a narrow way, a body that does not move) pushes against it with its rules, and stands there.

**Why a user needs it.** People do not wait for ever in front of a person in a narrow way: they go around, or they turn back. A boid that stands in a door or an opening blocks the other boids and the player. The user must count the progress of each boid along its path.

**What I made.** A walker that goes less than `ShowcasePeople.PROGRESS_M` (0.5 m) along its way in `HOLD_S` (3 s) turns back. A walker that has me in front of it, nearer than `YIELD_M` (3 m), walks on the side of its way away from me (PT-93: the longest hold of me went from 3.9 s to 0.9 s).

**Request.** An option of `follow`: the least progress along the path in a time, and what the boid does when it does not make it (turn back, or a function of the user).

## 13. A contact far from the origin

**What is missing.** Nothing in the library: it has numbers of 64 bits. A port with numbers of 32 bits (the `Vector2` of Godot) has a problem that a user of the library will not see. I write it here for the users who port the library.

**Why a user needs it.** After a contact, a boid is a distance of `GAP` (one millionth of the radius) out of the body. At 200 m from the origin a number of 32 bits has a step of about 1.5e-5 m, so the point came back into the body, the next contact found the boid in it, and the slide used all its contacts with no movement. In PT-93 pairs of walkers in contact stood for more than 100 s.

**What I made.** `BoidsBody.out_gap()`: at least four steps of a number of 32 bits at the place of the body (the unit test `test_a_boid_that_touches_a_body_slides_along_it_far_from_the_origin`).

**Request.** A note in the documentation of the contacts: the gap must be more than the step of the numbers at the place.

## 14. A side for `avoid`

**What is missing.** `avoid` turns a boid away from an obstacle to the side of the middle of the obstacle where the boid is now. The user cannot give it the side.

**Why a user needs it.** A boid often must go around on a given side: the side with room between the obstacle and a wall, or the side of its lane (keep right). When the boid is a little on the other side of the middle of the obstacle, `avoid` pushes it to the wrong side, `follow` pulls it to the right side, and the two forces hold it there. A walker of the showcase stood behind me at the edge of its way (0.05 m to the side of my middle, no room for its body there) until it turned back.

**What I made.** When the side of a walker around me is not the side of my middle where it is, `ShowcasePeople._after_step()` turns its velocity to the point of its lane at my side; then `avoid` pushes it to that side (the unit test `test_a_walker_goes_around_me_on_the_side_with_room`).

**Request.** An option of `avoid`: the side to go around (`:left`, `:right`, or a function of the boid and the obstacle).

## 15. Give way in a narrow place

**What is missing.** Two boids that come toward each other where there is room for one only (at the side of a body that stands) both go into that place, and they stand there.

**Why a user needs it.** People and vehicles give way: the one that has the obstacle on its side of the way waits until the other passes. Without it, two walkers of the showcase met at a bench at the side of a narrow way (the spot S2) and both turned back (PT-93 in CI), and in a unit test with frames of 1 s two walkers met at my side and both turned back.

**What I made.** A walker whose way around me (or around a bench, a plant, or a lamp in its lane: `ShowcasePeople._obstacle()`) is on its left (the side of the walkers that come toward it) waits behind me while a walker that does not wait comes at my side or within 4 m past me (`ShowcasePeople._coming()`), at most 2.5 s in all while I am in front of it: a walker of the showcase stands at most 3 s (plan 0032, D10). The unit tests: `test_a_walker_that_goes_around_me_on_its_left_waits_for_one_that_comes`, `test_a_walker_that_goes_around_a_bench_on_its_left_waits_for_one_that_comes`, and `test_a_walker_that_waits_behind_me_stands_at_most_the_time_of_a_hold`.

**Request.** A rule "give way": a boid with an obstacle on its side of its path stops before the obstacle while a boid comes the other way near the obstacle. A tie must have an order (here: the boid that waits first keeps the wait, and a boid does not wait for one that waits), and the wait must have a limit.

## 16. Pass a person slowly, and stop for a person who crosses

**What is missing.** `dodge` looks at the velocity of the other body, but a boid at full speed goes past a body at a small distance. A boid does not see that a person who walks across its path will be in its way when it comes there.

**Why a user needs it.** Vehicles slow down near people, and they stop for a person who walks across the street. In a long frame of game time (0.3 s), a vehicle at 10 m/s goes 3 m in a step: too long for `dodge`. In PT-91 a vehicle touched me when I crossed the street on foot.

**What I made.** In `Traffic._my_way()`: the way of a vehicle across its lane is from its line to its place now, and the two bodies and a gap more. When I am in that way, or come into it before its body is past me (my velocity across the lane), it slows down (braking of 4 m/s²) to 3 m/s more than my speed along its lane at my body. The speed holds for all the frame, so it is the speed at the gap at the end of the frame. When I walk across its lane toward it, it stops behind me; when its box is already at my body along the lane, it goes on, out of my way (the unit tests `test_a_vehicle_that_goes_around_me_slows_down` and `test_i_cross_the_street_on_foot_and_no_vehicle_touches_me`).

**Request.** An option of `dodge` (or a rule "yield"): the highest speed near a body of a group (the player, the people), and a stop for a body whose path crosses the path of the boid within the horizon.

## 17. Go around a body early, parallel to it

**What is missing.** `dodge` turns a boid away from a body when the two come together within its horizon. The turn comes late and it is sharp. A long boid (item 6) then comes to the side of the body with its heading at an angle, and the corner of its box goes into the body.

**Why a user needs it.** A vehicle that has a person or a stopped vehicle in its line moves to the side of the lane far before it, and it is parallel to the body when it is at its side. In PT-91 (CI, frames of 0.27 s) I rode my scooter against the stream: the vehicles saw me 20 m ahead, we came together at about 10 m/s, and a vehicle turned out of my way at 39° when it was at my side. Its box touched my scooter (-0.29 m in CI; -0.24 m in the unit test `test_i_ride_against_the_stream_and_no_vehicle_touches_me`).

**What I made.** In `Traffic._pass_line()`: when I am in the line of a vehicle (the band of the two bodies and a gap) and it is not past me, the path of its rule `follow` moves to my side where it already is, 0.4 m past the band (or to my other side when that side has no room). It goes back to its own line when its back is 1 m past the front of my body; when its own line goes across my line, it goes back only when it is also my speed for 1 s more ahead of me (`Traffic._line_past_me()`). A vehicle that is beside me, with its own line on my other side, keeps a line on the side of its body in the same way, also when it did not go around me. In CI run 531 a vehicle went back to its line at once in front of my scooter, across my line at an angle, and I rode into it. A vehicle looks for me 20 m ahead, and more when I come toward it: my speed toward it for 3 s (`Traffic._look()`). In the unit tests the least gap between a box and my scooter is now 0.58 m against the stream, 0.65 m when I stop, and 1.14 m when I ride in the stream; a vehicle that went around me comes back to my line at least 9.87 m ahead of my scooter.

**Request.** An option of `follow` (or of `dodge`): a side offset of the path while a body is in the band of the path ahead, from a distance that grows with the speed at which the two come together, and back to the path a distance past the body. When the path goes across the way of a body that moves, that distance grows with the speed of the body.

## 18. Pass a boid that comes toward me on one side

**What is missing.** When two boids come toward each other in one band (less than their two bodies to the side), `separation` and `dodge` push each boid away from the other, and `follow` pulls each boid back to its path. These forces do not choose a side for the two. When the path of one boid goes across the line of the other, the two push each other from side to side and stand.

**Why a user needs it.** People who meet pass each other on the side where they already are, and they keep that side until they are past. In CI run 531 (PT-93, frames of about 1.1 s of game time), 1 of 114 meetings of two walkers did not pass. In a probe of the walkers of the showcase with frames of 1.12 s, 6 of 2 241 meetings did not pass: the two walkers stood, and one turned back after 3 s (item 12). The places: the way of the spot S2 at its bench, where a footway of the map goes along the same line; two footways 0.5 m apart, where the lanes of the two ways are one line; and a sharp corner where two footways meet.

**What I made.** In `ShowcasePeople._obstacle()`: a walker that comes toward a walker nearer than 5 m along its way, with the two bodies and 0.2 m to the side (or between the walker and its lane), is an obstacle. The walker goes to the edge of its way on the side where it already is, and it does not wait. When the two are in one band (less than the two bodies and 0.2 m to the side), each goes to its right edge. Around a thing (a bench), a walker goes only its body and 0.2 m past the thing, and the lane at the edge of its way stays clear of a thing at that edge (`_clear_of_things()`). While a walker comes, a walker does not go past a walker of its direction in its band nearer than 2 m in front of it (`_leader()`). Before a corner of its way (a turn of more than 45°, or a point where another way goes across its way: `mark_crossings()`), a walker waits while a walker that comes to the point of the corner is nearer to that point, at most 2.5 s (`_waits_at_corner()`). Two ways of the map that meet at a point in their middles, where one turns more than 45°, go straight through the point (`_straight_through()`): at the point (85.8, 100.7) each turned there, and the walkers of the two came face to face and went across each other's lane. A footway of the map does not go along the line of a spot nearer than 1.5 m (`_off_spots()`). The unit tests: `test_walkers_on_a_narrow_way_with_a_bench_pass_each_other_in_long_frames`, `test_walkers_on_two_ways_side_by_side_pass_each_other_in_long_frames`, `test_walkers_on_two_ways_on_one_line_pass_each_other_in_long_frames`, `test_walkers_that_meet_at_a_bench_at_the_edge_of_their_way_pass_each_other`, `test_walkers_that_meet_at_the_bench_of_s2_pass_each_other`, `test_walkers_that_come_to_a_corner_from_the_two_sides_go_on`, `test_a_walker_does_not_wait_at_a_corner_for_a_walker_that_comes_round_it`, `test_two_lines_that_meet_in_their_middles_go_straight_through_the_point`, and `test_the_walkers_of_two_ways_that_meet_at_a_corner_pass_each_other`. In the probe, before these rules, 3 of 2 184 meetings did not pass (frames of 1.12 s). Now all meetings pass: 9 275 meetings in five runs, with frames of 0.5 s, 1.12 s, and 2 s (plan 0032, section 9).

**Request.** A rule "pass": two boids that come toward each other in one band take the side where each already is (the right side when they are on one line), with an offset of the path until they are past. And for two boids whose paths go across each other at an angle: the boid that comes to the crossing later slows down, so that the other goes first.

## 19. A side for `dodge`

**What is missing.** `dodge` turns a boid away from the place where a neighbor will be when the two are the nearest. That place comes from the two velocities now. The user cannot give the side.

**Why a user needs it.** A boid that goes around a body has a side: the side of its path past the body, or the side with room. A boid that moves across the line of the body, because another boid pushed it, has the body on its other side for a short time. Then `dodge` turns it farther across that line, in front of the body. In PT-91, against the stream on Ba Cu, a vehicle at the side of my line went across it in front of my scooter: a faster vehicle at its other side pushed it (separation), and `dodge` pushed it farther. My scooter touched its box.

**What I made.** The rule dodge of the traffic is a function (`Traffic._dodge()`), which the library takes as a rule. It has the arithmetic of `dodge`, but for me it turns the vehicle to the side where its path (the rule `follow`) goes past me (`Traffic._side_from_me()`). In my probe of 300 rides against the stream, the `dodge` of the library had 1 ride with a touch, and the function had 0 (plan 0032, section 9).

**Request.** An option of `dodge`: the side to go around (`:left`, `:right`, the side of the path of `follow`, or a function of the boid and the neighbor).
