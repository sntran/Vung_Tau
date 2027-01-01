class_name Traffic
extends Node3D
## The traffic of the first streets (plan 0032, D4, D5, D9, R7): the
## vehicles of data/traffic.json on the lanes of data/geo/build/routes.json,
## moved by the rules of boids (TownSim, the port of the library), and shown
## by TrafficView.
##
## D4: the simulation is near me only. The vehicles are within RADIUS of the
## eye, at most MOST of the preset. When the vehicles of the hour within
## RADIUS are more than that, they are within reach(): the smaller circle
## that has MOST of them, so that the lanes near me have the density of the
## hour (PT-90). A new vehicle comes where I cannot see it, at the flow of
## its lane (D7: the vehicles each minute): where a lane comes into the
## circle (SOURCE_BAND at the edge of reach(), past SPAWN_MIN), and at the
## start of a lane that starts at an exit in the circle (SPAWN_MIN and
## farther, or behind the eye and SPAWN_HIDDEN and farther). Then it drives
## to me. A vehicle goes LEAVE - RADIUS past reach(), and at the end of a
## lane that is an exit. When
## the eye jumps (a start, a play test that flies), the lanes near the new
## place fill at once, with the vehicles of the hour.
##
## D5: each vehicle follows a line of its lane: its own part of the half of
## the road ("spread", the same on each lane), along its lane and the next
## one. It has its own speed in the range of data/traffic.json, and the
## rules follow, cruise, separation (not with the vehicles that come from
## the front), and dodge. Dodge brakes near a junction and near me, and does
## not brake on the road.
##
## D9: I am a boid too (set_player()), with a body that blocks: the vehicles
## go around me, and a vehicle that slows down behind me sounds its horn one
## time (honked). Each vehicle within BODY_RANGE has a solid body, so that my
## scooter bumps on it as on a wall.
##
## Plan 0037, R15: a wide vehicle (a car, a truck, a van, a three-wheeler) goes along
## the ways of WideWays, on the rails of WideVehicle, with its own box. The two-wheelers
## go around it (_round_wide()), and no box comes into another one (_off_wide()).
##
## The game calls update() at each frame. On a computer the steps of the
## simulation are in its thread between two frames (TownSim.begin_advance()).

## A vehicle sounds its horn (D9).
signal honked(at: Vector3)
## Plan 0037, R15: a wide vehicle sounds the horn of a car.
signal car_honked(at: Vector3)
## Plan 0038, R4: I came to the other side of a street on foot, at an even speed.
signal i_crossed

## D4: the vehicles are within this distance of the eye (m).
const RADIUS := 250.0
## A vehicle goes when it is farther than this (m), with reach() at RADIUS.
const LEAVE := 265.0
## Plan 0036 (R11): the lanes this far past RADIUS get their cells before I come
## there, one tile of the graph in a frame (TrafficRoutes.warm()).
const WARM := 150.0
## D4, PT-90: reach() is never less than this (m): past SPAWN_MIN, so that a
## vehicle comes and goes where I cannot see it.
const REACH_MIN := 150.0
## reach() is a multiple of this (m).
const REACH_STEP := 10.0
## reach() holds the vehicles of the hour (by the density of their lanes) for
## this part of most(). The vehicles that come in at the flow of their lanes
## are more than that (they also turn in from the side streets): with all of
## most(), the cap stopped 16 % of them on Ba Cu at 17:00 (PT-90).
const REACH_SHARE := 0.8
## D-0035-07: with the line of sight (sees), the vehicles that I see past
## reach() stay to the end of the cards, and they take places of most(). At the
## spot of PT-90 they were 8 of 60, and 34 vehicles passed me in a minute, not
## 40 (the mean of 4 runs). The circle is for the lanes that I do not see: it gets the places that
## are left, and it is smaller. A vehicle comes and goes out of my sight at each
## distance, thus reach() can be less than SPAWN_MIN.
const REACH_MIN_SEEN := 110.0
const REACH_SHARE_SEEN := 0.5
## D-0035-07: the count of the vehicles past reach() is a mean over this time
## (s), and reach() follows when it changes by this many vehicles.
const PAST_S := 4.0
const PAST_STEP := 1.5
## _fill(): with the target at most(), the fill chooses this many times the
## places, because some are too near to a vehicle or to me.
const FILL_MORE := 1.25
## PT-90: a new vehicle comes in this band at the edge of reach() (m), on a
## lane that comes into the circle. A vehicle that came anywhere in the ring
## gave the lanes near me 70 % of the vehicles of the hour.
const SOURCE_BAND := 30.0
## A new vehicle comes this far from the eye, or farther (m) ...
const SPAWN_MIN := 120.0
## ... or behind the eye and this far, or farther (m).
const SPAWN_HIDDEN := 45.0
## D-0035-05: where I see the place of a new vehicle (sees), the vehicle comes up
## its lanes from there, at most this far (m; _source()), each SOURCE_STEP m, at
## the end of the cards (TrafficView.CARD_END) or past a corner.
const SOURCE_REACH := 200.0
const SOURCE_STEP := 10.0
## PT-94: _source() keeps the parts of the lanes (SEEN_M each) that I see, while my eye stays within SEEN_EYE_M and my look within
## the angle with the cosine SEEN_LOOK. A vehicle does not come there, so an old answer puts no vehicle in my view.
const SEEN_M := 4.0
const SEEN_PARTS := 4096
const SEEN_EYE_M := 1.5
const SEEN_LOOK := 0.995
## _stand_aside(): my body and PASS_GAP beside the asphalt (m), with a margin, and the speed under which I stand (m/s).
const ASIDE_M := 0.7
const ASIDE_SPEED := 0.2
## The first part of the way of a new vehicle, which I must not see (m).
const SOURCE_AHEAD := 3.0
## D-0035-05: my eye looks at the middle and at the two ends of a vehicle, this
## far over the ground (m; _in_sight()). A vehicle past reach() that I see stays
## SIGHT_S seconds of the clock, and then my eye looks again: a line of 250 m
## costs 0.3 ms (D11, PT-94).
const SIGHT_HEIGHT := 0.9
const SIGHT_S := 2.0
## PT-94 (D11): my eye looks at most at this many vehicles past reach() in one
## frame. The next one stays until its turn.
const SIGHT_LOOKS := 1
## The eye looks this far to each side: a point out of this angle is behind it (degrees).
const VIEW_HALF_DEG := 75.0
## The view has the vehicles to this angle at each side of the eye (degrees). The camera sees at most 45, and the rest is for the
## shadows. It was VIEW_HALF_DEG until 2026-12-30 (PT-94: some vehicles fewer to draw in each frame).
const SHOW_HALF_DEG := 60.0
## An eye that moves this far in one frame jumps: the lanes fill again (m).
const JUMP := 100.0
## D4: the most vehicles of each preset (and 60 on the web). High had 100, and then 90. With 84 the farthest vehicles do not come, and the
## lanes near me are as full as before (PT-94 on slow computers of CI, with a limit of 2 ms: 2.09 ms on 2026-12-29 and 2.05 ms on
## 2026-12-30).
const MOST := {"low": 60, "medium": 80, "high": 84, "ultra": 84}
const WEB_MOST := 60
## R11: the traffic of each value of the switch, as a part of the traffic of the town.
const LEVELS := {"off": 0.0, "some": 0.5, "town": 1.0}
## Dodge brakes this near a junction (m).
const NEAR_JUNCTION := 15.0
## A vehicle that comes to a junction goes at most this far over the middle of the road (m; _on_my_side()).
const OVER_MIDDLE_M := 0.3
## Dodge brakes this near me (m).
const NEAR_PLAYER := 20.0
## The part of the half of the road on each side of the lane where the line
## of a vehicle can be.
const SPREAD := 0.6
## The gaps of the rules (m), from the edge of a body: separation keeps a
## vehicle this far from the next one of its stream, and dodge from one that
## comes. The library gives dodge perception / 4 (3 m) when the rule has no
## radius: on a narrow street, that pushes the vehicles onto the sidewalk.
const SEPARATION_GAP := 0.4
## Plan 0038, R8: the kind of the taxi of a group, and how long its way to the group is (m).
const TAXI_KIND := "xe_con_sedan"
const CALL_M := Vector2(70.0, 220.0)
## A called vehicle starts at least this far from the place (m), in a straight line.
const CALL_NEAR_M := 50.0
## Half of the length of the longest vehicle that comes so, with its load (m): no part of it is in my view when it comes.
const CALL_HALF_M := 3.6
const DODGE_GAP := 0.3
const DODGE_HORIZON := 1.5
## PT-91: my way is along the lane of a vehicle when it is at most this far
## (°) from its lane or from the direction against it (_comes_toward_me(),
## _side_from_me()).
const ALONG_DEG := 30.0
## PT-91: a vehicle dodges me to the side of its path when its path is more
## than this far (m) from me (_side_from_me()).
const ON_MY_LINE := 0.05
## D5: a vehicle slows down to this speed for a turn of more than TURN_DEG
## (m/s), from NEAR_JUNCTION before the junction to NEAR_JUNCTION after it.
## With the force of a boid (max_force 6 m/s^2), the radius of the turn at
## this speed is 3.4 m.
const TURN_SPEED := 4.5
## The point of the line that a vehicle follows is this far ahead of it (m);
## in a turn, nearer, so that it does not cut the corner.
const AHEAD := 6.0
const TURN_AHEAD := 3.0
## D11: the path of the rule follow is the part of the lanes of a vehicle
## ahead of it, at most FOLLOW_M long, and a new part comes FOLLOW_AGAIN m
## before its end. The rule looks for the nearest point on each part of its
## path at each step: with the whole lane and its next lane (42 points on
## average) it took half of the time of a step (the web build makes the steps
## on the main thread).
const FOLLOW_M := 50.0
const FOLLOW_AGAIN := 20.0
const TURN_DEG := 30.0
## A vehicle can go to its next lane this far before the end of its lane (m).
const CORNER := 15.0
## PT-92: a vehicle that a curb holds more than this past the half of the road
## of its lane goes along the curb toward its lane (_along_curb_to_lane(); m),
## when the direction to its lane is at most about 60° from the curb
## (CURB_TO_LANE: the cosine of that angle).
const OFF_LANE := 1.0
## PT-99 (CI run 51802021720): a vehicle that is more than this past the half of the road of its lane (m) takes the lane at its
## place. Near me, one went along with the others for 23 m away from its lane. Then I was between it and its lane, and it stood
## in front of me for ever.
const LOST_M := 6.0
## A rider who is so far past the line of its next lane, and so far from the start of that lane (m), missed the turn.
const MISSED_M := 1.0
const MISSED_FAR_M := 2.5
const CURB_TO_LANE := 0.5
## PT-92: slower than this along the curb (m/s), a vehicle stands, as PT-92
## counts it.
const CURB_STAND := 0.5
## D-0035-05: the steps along the curb (m) to the corner where the road to its
## lane is free, and how many of them a vehicle looks (_along_curb_to_lane()).
const CURB_CORNER_M := 0.5
const CURB_CORNER_STEPS := 6
## PT-90: 45 km/h is the highest speed.
const MAX_SPEED := 44.0 / 3.6
## The bodies of the boids (m).
const VEHICLE_RADIUS := 0.45
const PLAYER_RADIUS := 0.35
const RIDING_RADIUS := 0.6
## Along the line of a vehicle, a body reaches this far from its middle (m):
## my scooter (its capsule), and the box of a vehicle (BODY_SIZE). A vehicle
## that stops keeps STOP_GAP between the two bodies (PT-91).
const RIDING_REACH := Player.RIDE_LENGTH / 2.0
## D9: the solid bodies (the nearest vehicles within BODY_RANGE m, BODIES at most).
const BODY_RANGE := 30.0
const BODIES := 16
const BODY_SIZE := Vector3(0.7, 1.3, 1.9)
const VEHICLE_REACH := BODY_SIZE.z / 2.0
## D-0035-05: the parts of the turn to its velocity that a vehicle at the edge
## of the road tries, from all to none (_body_on_road()).
const BODY_TURNS: Array[float] = [1.0, 0.7, 0.4, 0.2, 0.0]
## D-0035-05: the least part of its step that a vehicle keeps when its box goes
## around the corner of a block (_body_on_road()).
const TURN_LEAST := 0.3
## Plan 0036 (R11): the gap between a box and the wall of a house in a turn (m; _off_corners()).
const CORNER_GAP := 0.2
## The parts of a step where _goes_through_a_wall() looks at the box.
const WALL_PARTS: Array[float] = [1.0, 0.8, 0.6, 0.4, 0.2]
## Near a house, the box turns at most this far in one step (radians).
const CORNER_TURN := PI / 6.0
## PT-91: a body that is not in use waits here, far under the world. The
## layer of a body changes at once, but the physics gets the new place of a
## body one physics frame later. A body that the traffic used again was for
## that frame at its last place, with its new layer: where I was, it pushed my
## scooter under the ground, up on its roof, or away with it (CI run
## 48905468068; tests/unit/test_traffic_body_push.gd).
const BODY_PARK := Vector3(0.0, -10000.0, 0.0)
## PT-91: between two frames, each body moves in each physics step with the
## velocity of its vehicle, for at most this time after the frame (s). CI run
## 48921767587: frames of 333 ms, and about 20 physics steps in each frame. A
## vehicle crossed in front of me and went 2.9 m to my left in a frame, but
## its body stayed, and my scooter hit it (_physics_process()).
## PT-98, CI run 52169614184 (2026-12-27): with only the velocity, the body of a scooter that turned at 10 m/s went straight on for
## 2.7 m, and stopped before me. A body now goes to the place and the heading that the game shows next (_aim_bodies()).
const BODY_LEAD_MAX := 0.5
## A body does not move to within this distance of my body (m), and not
## nearer to me than it was at the frame: it does not push into me.
const BODY_HOLD := 0.05
## PT-91: near me, the box of a vehicle (BODY_SIZE along its heading) keeps
## the gap from my body that it has at the edge of my band, less this (m)
## (_off_my_body()).
const BODY_GAP_MARGIN := 0.02
## R6: the wheels of a vehicle nearer than this turn (m).
const WHEEL_RANGE := 15.0
## The count of the turns of a wheel starts again after this many: the pedals then have whole turns too (WideModel.GEAR).
const WHEEL_TURNS := 5.0
## The most new vehicles in a frame (not in a fill).
const SPAWN_EACH_FRAME := 2
## D9: a vehicle sounds its horn one time when I am in its way for HORN_WAIT
## s within HORN_RANGE m ahead: in its line (its line comes nearer to me than
## the two bodies and PASS_GAP), or in its lane while I go slower than
## HORN_SLOW along it (I stand, walk, ride slowly, or ride against it; PT-91).
const HORN_RANGE := 12.0
const HORN_WAIT := 0.6
const HORN_SLOW := 2.0
## Plan 0032, Q7 (my answer of 2026-12-10; report 0032, D-0032-07: 66 horns in
## 60 s in the middle of a junction): at most one horn in HORN_GAP s within
## HORN_NEAR m of me. A vehicle that would sound its horn sooner does not; it
## sounds it later if I am still in its way.
const HORN_GAP := 3.0
const HORN_NEAR := 40.0
## D9: a vehicle looks this far ahead along its lane for me, and for a vehicle
## that waits in its line (m).
const LOOK := 20.0
## Plan 0037, R15: a two-wheeler looks this far ahead for a wide vehicle (m, and its way in
## WIDE_LOOK_S), and goes around it with this gap between the two bodies (m). Its body keeps
## WIDE_KEEP. It stays this far behind one that it cannot pass (m).
const WIDE_LOOK := 8.0
const WIDE_LOOK_S := 2.5
## It looks at a row of vehicles that stand up to this far (m): the gap at their side can end behind the last one.
const WIDE_ROW_M := 20.0
const WIDE_GAP := 0.35
## Plan 0038, R2: a rider looks for the people on the road this long before its place is there (s), and thinks that it
## comes near at least at this speed (m/s). I start to cross from this far outside the asphalt (m).
const PERSON_LOOK_S := 3.5
## A rider who can no longer stop before a person, or only in this time (s), and who is past before the person comes, goes on.
const PAST_LOOK_S := 0.3
const SLOW_CLOSING := 1.5
const PERSON_STEER_M := 6.0
const PERSON_KEEP := 0.35
## _passes_before(): it looks at this many steps of this time (s), keeps this gap (m), and looks when it goes slower than this (m/s).
const PASSES_STEPS := 6
const PASSES_S := 0.2
const PASSES_GAP := 0.06
const PASSES_LEAST_MS := 1.0
## With no good way, it goes on when that keeps so much more of a gap than to stand (m).
const PASSES_BETTER := 0.05
## The way of a person who crosses is closed for so long (s) for a rider who cannot be past before the person comes.
const PERSON_WAY_S := 1.8
## A step longer than this (s): the frame is slow, and a person goes on while the step shows.
const EASY_STEP_S := 0.12
## In the way of a person, a rider goes to the side at TURN_OUT_SPEED (m/s) after TURN_OUT_S, and stops PERSON_STOP_M before the person.
const PERSON_STOP_M := 0.8
const WALKS_ACROSS := 0.3
const TURN_OUT_SPEED := 1.3
const TURN_OUT_S := 0.35
const CROSS_FROM_M := 2.0
const WAY_LOOK_M := 14.0
## I look for the street that I cross again after this way (m).
const STREET_AGAIN_M := 0.1
## Plan 0038, R4: I am at the curb of a busy street when the asphalt is at most CURB_NEAR_M away, and BUSY vehicles
## that move are nearer than BUSY_M.
const CURB_NEAR_M := 3.0
const BUSY := 3
const BUSY_M := 35.0
## A rider who stands this long (s) near a wide vehicle goes this much nearer to the other riders (m; test_wide_traffic,
## 2026-12-25: 15 riders and two cars stood face to face at a small junction for 232 s).
const KNOT_S := 5.0
const KNOT_M := 0.2
## No new wide vehicle comes while this many of them stand for more than JAM_S (s): see _in_a_jam().
const JAM_MOST := 3
const JAM_S := 1.0
const WIDE_KEEP := 0.2
const WIDE_STEER_M := 5.0
const WIDE_TURN_RADIUS := 1.6
const WIDE_AHEAD_S := 0.8
const CLOSE_AHEAD := 6.0
const CLOSE_SPEED := 5.0
const WIDE_BACK_S := 1.5
## Before a knot of vehicles, a rider waits outside (_waits_before_a_knot()): FULL_MANY vehicles or more stand in FULL_R of the point
## FULL_AHEAD_M before it (m), and FULL_ACROSS of them or more do not go its way. It stops FULL_STOP_M before the first one (m). After
## FULL_WAIT_S (s) it turns round, or goes on where the road has one lane only. It goes in after FULL_MOST_S (s).
const FULL_MANY := 6
const FULL_ACROSS := 2
const FULL_AHEAD_M := 9.0
const FULL_R := 7.0
const FULL_STOP_M := 5.0
const FULL_WAIT_S := 9.0
const FULL_MOST_S := 40.0
const FULL_STANDS_MS := 0.5
## A rider who stands in a knot for this time (s; each one its own part of the way between the two; LEAVES_WRONG_S on the half of the
## others), or who waited FULL_WAIT_S before it, and who has room behind (nothing nearer to its middle than ROUND_FREE_M), turns the
## scooter round on its place by ROUND_DEG in a second, and takes another way (_leaves_a_knot()). It takes the other side for the turn
## when nothing moved for ROUND_STOPS_S. After ROUND_MOST_S it goes on in the direction that it faces more.
const LEAVES_S := Vector2(4.0, 9.0)
const LEAVES_WRONG_S := 3.0
const ROUND_FREE_M := 1.35
const ROUND_DEG := 90.0
const ROUND_MOST_S := 9.0
const ROUND_STOPS_S := 1.0
## It takes the short way round when it has less than ROUND_SHORT_DEG to turn, and changes the side only before ROUND_SWING_DEG.
const ROUND_SHORT_DEG := 150.0
const ROUND_SWING_DEG := 30.0
## A rider who stands nose to nose with me looks for a way after this time (s).
const AT_ME_S := 1.0
## It stands when it is slower than this (m/s). Ride on Thùy Vân, 2026-12-28: the riders beside it pushed one to the side at 0.16 m/s, and it
## stood nose to nose with me for 10 s.
const AT_ME_MS := 0.35
## A rider near a wide vehicle looks for others that wait within this distance (m).
const WAITS_M := 3.5
## It looks at its way to them in parts of this length (m).
const SWEEP_M := 1.0
## Plan 0038, R11: a scooter that goes up to the sidewalk turns, and its rear wheel goes out to the left, the most after this part of its
## way (m). The riders behind it look at this place of its box too.
const TAIL_M := 0.9
## Two riders nearer than this (m) are in one place: the one behind goes at this part of the speed of the other, when that one goes
## faster than APART_FROM (m/s).
const IN_ONE_M := 0.7
const APART := 0.6
const APART_FROM := 0.5
## How fast each of the two goes to its side then (m/s).
const APART_SIDE_MS := 0.4
## Only under this speed (m/s), and only so far from a wide vehicle that moves (m).
const APART_UNDER_MS := 2.0
const APART_WIDE_M := 1.2
## How hard the one behind brakes (m/s2).
const APART_BRAKE := 5.0
## Before that: a rider goes at most at the speed of the one before them in the same line (IN_LINE_M to the side), and slower the nearer
## they are (at IN_ONE_M / 2 from it at APART of the speed).
const IN_LINE_M := 0.5
const IN_LINE_AHEAD_M := 1.9
## A rider goes no nearer to the side of a rider beside them than this (m, from middle to middle). PT-90, CI run 52236032617
## (2026-12-28): two scooters were in one place for 1.07 s. In 24 runs of the unit test, 5 of 6 pairs came from this: both went to the
## right curb, and the one on the left went into the other one at 2 m/s to the side.
const PAIR_SIDE_M := 0.75
const PAIR_ALONG_M := 1.7
## The half length of the middle of a two-wheeler, for one that is in it (m).
const PAIR_CORE_M := 0.45
## This near to me, the rule does not move a rider toward me (m).
const PAIR_FREE_M := 3.0
## A rider that a wide vehicle blocks for this time (s) can go round it on the edge of the sidewalk, at most
## CURB_M m from the asphalt, as on a real narrow street. PT-90 permits less than 0.5 m (CI run 51990668545, 2026-12-26: with
## 0.7 m here, a scooter stood 0.56 m over the edge on Ba Cu for 3 s).
const CURB_S := 8.0
const CURB_M := 0.45
## The same when it only goes to and fro in this distance (m) for that time (my probe of 2026-12-26: a rider between a truck and the
## curb of a street that becomes narrow went 0.5 m on and back for 119 s, and the truck waited for it).
const TO_AND_FRO_M := 2.0
## The middle of a two-wheeler beside a wide vehicle is at most this far from the asphalt (m).
const NEAR_ROAD := 0.1
## A vehicle that cannot go on for this time (s) goes away when I do not see it, at least STUCK_M m from me.
const STUCK_S := 25.0
const STUCK_M := 25.0
## With no eye (a test), it goes away at this distance (m).
const STUCK_BLIND_M := 60.0
const WIDE_ASIDE_S := 2.0
## The free place before a car that stands in a junction (m), and how long it stands before (s): _keeps_front_free().
const FRONT_FREE_M := 2.4
const FRONT_STANDS_S := 1.0
const WIDE_BEHIND := 1.2
## The free way that it needs on the other half of the road to pass there (s).
const WIDE_FREE_S := 3.0
## The gap to one that comes on the other half (m).
const MEET_GAP_M := 0.45
## A rider stays on its own half of the road while one that faces it is there, at most this far ahead (m).
const HALF_AHEAD_M := 14.0
const HALF_JUNCTION_M := 30.0
## Slower than this, I wait on my scooter, or go through a crowd at the speed of a walker (m/s).
const MY_WAIT_MS := 2.0
## A rider this near to me (m) can go over the middle also while I wait: it has to come past me.
const BESIDE_ME_M := 4.0
## A rider this near to a person who crosses can go over the middle too (m).
const PERSON_ROOM_M := 10.0
## With this gap or less (m), a scooter is in a wide vehicle, and its rider lifts it to the side.
const IN_WIDE_M := -0.02
## Plan 0038, R11: a scooter waits when it is slower than this (m/s) within this distance of a wide vehicle that is
## slow or stands (m). Its rider can take the sidewalk after the time of data/traffic.json ("sidewalk"), and the riders behind
## the first one after SIDE_AFTER_S. At most SIDE_MOST go at the same time past the same vehicle.
const BEHIND_SPEED := 1.3
const BEHIND_M := 7.5
const SIDE_AFTER_S := 1.2
const SIDE_MOST := 3
const SIDE_AGAIN_S := 0.7
const SIDE_KEPT_S := 40.0
## On the road, a rider that cannot start gives up after this time (s).
const SIDE_GIVE_UP_S := 6.0
const SIDE_BACK_S := 0.8
const SIDE_NEAR_M := 7.0
## The next one starts when the one before it is this far on the sidewalk (m), and looks again after this time (s).
const SIDE_ROW_M := 1.5
const SIDE_ROW_S := 0.2
## How far it looks back for one who comes past: this long (s), and from this place to this place at its side (m, to the right).
const LOOK_BACK_S := 2.0
const LOOK_BACK_SIDE := Vector2(-1.4, 4.0)
## A road of 12 m has room beside a taxi at the curb, and each rider went around it with no wait (my probe of eight streets,
## 2026-12-26). In the real street, some riders do not go out into the other stream: they stop this far behind the taxi (m), so
## that the scooter has the room to turn to the curb, and wait at most this time (s). Their part is "waits" of data/traffic.json.
## When one is on the sidewalk, this part of the riders follows it.
const SIDE_STAY_M := 3.2
const SIDE_STAY_S := 8.0
const SIDE_FOLLOW := 0.7
## The riders who wait behind the same taxi stand one behind the other: this far from the middle of the one before (m), when it
## is nearer to the side than SIDE_ROW_WIDE. With no such place, two of them stood in each other (PT-90, 2026-12-26).
const SIDE_NEXT_M := 2.3
const SIDE_ROW_WIDE := 0.95
## One that goes up to the sidewalk stands across the lane: it needs more room (m). PT-112, 2026-12-31 (day 2114): one that came from
## behind rode 0.5 m into it.
const SIDE_UP_WIDE := 1.6
const SIDE_UP_M := 3.0
## A wide vehicle knows the bodies within this distance (m).
const WIDE_SEES := 80.0
## Plan 0037, step 5: the vehicles that stand still show to this distance (m), at most this many. They are looked for again
## after this way of the eye (m). A row of xích lô goes to its next place when I do not see it, or from this distance (m).
const STILL_M := 160.0
const STILL_MOST := 64
const STILL_STEP_M := 8.0
const STILL_CHANGE_M := 110.0
## The number of the first of them.
const STILL_ID := WideVehicle.STILL_ID
const LEFT_ID := STILL_ID + 500000
## Plan 0037, R21: goods that make a vehicle longer than this (m) take the ways of the class "long".
const LONG_GOODS_M := 0.1
## Plan 0038, R12: with pipes of 6 m, a vehicle is longer than this (m), and takes the ways of the class "very_long".
const VERY_LONG_M := 5.0
## D9: the room to pass at the side of a body is the width of a vehicle and
## this gap (m), in the half of the road of its lane (all the road when it is
## one-way). With less room, the vehicle stops STOP_GAP m behind the body.
const PASS_GAP := 0.3
## PT-91: a vehicle that has me in its line slows down (BRAKING) to this speed
## faster than me at my body, and goes around me at it (m/s). At full speed
## the steps of a slow frame were too long for dodge, and a vehicle touched me
## when I crossed the street on foot.
const PASS_SPEED := 3.0
## PT-91: a vehicle looks for my body in its line until it gets to me (at most
## PASS_HORIZON s), and PASS_BESIDE s more: the time its body is at my side.
const PASS_HORIZON := 3.0
const PASS_BESIDE := 1.0
## PT-91: the line of a vehicle that goes around me is this far past the band
## of the two bodies and PASS_GAP (m), and it changes when I move more than
## PASS_LINE_STEP across its lane. It goes back to its own line when its back
## is PASS_PAST m past the front of my body; when its own line goes across my
## line, also my speed for CUT_S s more (_line_past_me()).
const PASS_LINE_GAP := 0.4
const PASS_LINE_STEP := 0.3
## D-0035-07: two vehicles that come toward me are beside each other when they
## are less than this apart along their lane (m; _room_beside()).
const BESIDE_M := 3.0
const PASS_PAST := 1.0
const CUT_S := 1.0
## PT-91: a vehicle in front of me that is slower than me keeps out of my band
## while I come to it in less than this (s) (_clear_past()).
const CATCH_S := 4.0
## PT-91: a vehicle is in my band (I came to it, and it does not move) when it
## is this far in (m) (_out_of_my_band()). The rule puts a vehicle on the edge
## of the band: that vehicle is not in it. In my test of the rides of PT-91,
## a vehicle that went around me stayed on the edge of my band for two frames,
## and then came back to my line 3 m in front of me.
const IN_BAND := 0.05
## PT-91: a vehicle gives way to me when its lane is at more than 11.5° to my
## way (_give_way()). Along my way, the other rules keep it out of my way.
const GIVE_WAY_SIN := 0.2
## PT-91: a vehicle that turns at the end of its lane, or goes straight on
## across my way (D-0035-01), looks for me this far (m) from the end of its
## lane, and to that end (_give_way()). At MAX_SPEED, it stops
## in 19 m (BRAKING), and my way can go across its lane 8 m before its end.
const GIVE_WAY_LOOK := 40.0
## A lane goes over the half of the road of the other way in its first GIVE_WAY_OVER m (_gives_way_in()).
const GIVE_WAY_OVER := 10.0
## PT-91: a vehicle gives way to me only while I move at this speed (m/s) or
## more (_give_way()). When I stand, the other rules keep it out of my body.
const GIVE_WAY_SPEED := 1.0
## D-0035-01: a vehicle that gives way to me goes faster from rest by at least
## this (m/s^2) (_time_to()). The force of a boid is 6 m/s^2 (max_force), and
## the other rules (separation, dodge) take a part of it.
const GO_ACCEL := 2.0
const STOP_GAP := 0.8
## The braking of a vehicle that stops (m/s^2).
const BRAKING := 4.0
## The slowing of a two-wheeler before a turn, and its hard brake (m/s²): _max_speed().
const TURN_BRAKE := 6.0
const HARD_BRAKE := 8.0
## The most that a two-wheeler turns (degrees each second) up to TURN_SLOW_MS, and from TURN_FAST_MS (m/s): _turns_as_a_rider(). Before
## 2026-12-29 it was 210 at 2 m/s, and more at a curb: 10 of them turned round on the spot in 64 rides, and none now.
const TURN_SLOW_DEG_S := 100.0
const TURN_MOST_DEG_S := 360.0
const TURN_SLOW_MS := 2.0
const TURN_FAST_MS := 4.5
## A two-wheeler that is pushed back against its lane slower than PUSHED_MS rolls back, at most at ROLL_BACK_MS (m/s).
const PUSHED_MS := 2.5
const ROLL_BACK_MS := 1.2
## A scooter turns round at once only when it would be nearer to me than this (m).
const ROLL_GAP := 0.1
## A turn that is slower than its rider wants keeps this gap from a wide vehicle (m).
const TURN_WIDE_GAP := 0.03
## The box of a scooter that turns slowly can be this far over the curb (m).
const OVER_CURB_M := 0.1
## Plan 0036 (R11): on a narrow road (a half of BACK_HALF m or less: a hẻm), a vehicle
## that stands less than BACK_M m from me for BACK_S s (it goes less than BACK_STILL_M m),
## with me at rest, turns around (_turn_back()): it has no room to pass, or its box is
## between me and the corner of a house. Its box turns by BACK_DEG in a second, at the
## speed BACK_SPEED (m/s). A vehicle that stands in the line behind it, to BACK_LINE_M
## from me, turns around too. A vehicle that leaves does not wait for the others in the
## line: they waited for each other for ever (CI run 51568192921).
const BACK_HALF := 1.5
const BACK_M := 6.0
const BACK_LINE_M := 25.0
const BACK_STILL_M := 1.0
const BACK_S := 4.0
const BACK_DEG := 120.0
const BACK_SPEED := 1.0
## D-0035-05: a vehicle in my band that turns across my line goes to its side
## by this (m/s^2) (_out_of_my_band()): the force of a boid is 6 m/s^2, and a
## part of it slows the vehicle down for the turn.
const CUT_ACCEL := 4.0
## D-0035-05: a vehicle in front of me goes out of my band this long (s) before
## I come to it, at this speed across its lane or slower (m/s).
const LEAVE_S := 0.3
const LEAVE_SPEED := 3.0
## Plan 0032, Q9: a vehicle in my band in front of me, slower than I am, goes to
## its side when I come to its back in less than this time (s).
const LEAVE_LOOK_S := 3.0
## D-0035-05: a vehicle in front of me turns only as far as its box stays this
## far from the path of my body (m), from the time that I come to it in TURN_S
## seconds or less (_turn_beside_my_way()).
const TURN_GAP := 0.2
const TURN_S := 1.5
## Higher than this above the ground, I am not in the street (m).
const ABOVE_GROUND := 2.5
## PT-94 (D11): a vehicle looks for its place along its lane this far around
## its last place (m), and the distance that it can go in one step (at most
## MOST_STEP_S s at MAX_SPEED: the longest step of a boid of TownSim).
const STEP_REACH := 5.0
const MOST_STEP_S := 0.4
## D11 on the web, which has no thread for the steps: a vehicle nearer than FULL_STEPS_M makes a step each TICK, and one farther than
## FEW_STEPS_M each MOST_STEP_S (between them, in proportion, so that a vehicle that comes near does not hop). The steps took 11 ms
## of a frame of 200 ms on Ba Cu at 17:00, and 48 of the 57 vehicles were farther than 60 m (PT-85, 2026-12-26).
const FULL_STEPS_M := 60.0
const FEW_STEPS_M := 100.0
## D11, PT-69: on Low a frame has at most LOW_TRIANGLES triangles. The
## traffic takes for its meshes only what the last frame left of that budget,
## less BUDGET_MARGIN (the rest of a frame can change from one frame to the
## next), and the other vehicles are cards. The meshes come back one at a
## time, one each MESH_RISE_S s, so that a vehicle does not change from a
## mesh to a card and back at each frame. With the meshes of the five nearest
## vehicles (about 31 000 triangles), a frame of the ride of
## old_center_streets had 300 406 triangles in CI; the streets alone had
## 286 872 at most.
const LOW_TRIANGLES := 300000
const BUDGET_MARGIN := 10000
const MESH_RISE_S := 0.5
## The id of my boid.
const PLAYER_ID := -1
const TICK := TownSim.TICK_MS / 1000.0


## PT-94: the first fields (to "s") are those that _upkeep() and _show() read for each vehicle in each frame. They are in one place of the
## memory there: that made the two functions 0.2 ms faster for 100 vehicles. A new field goes after them.
class _Vehicle:
	var id := 0
	var kind := 0
	## Half of the length of its box (size, m).
	var reach := VEHICLE_REACH
	## Plan 0037, R15: a wide vehicle has its rails.
	var wide: WideVehicle
	var vel := Vector2.ZERO
	## The velocity at the start of the frame, for vehicles().
	var vel_show := Vector2.ZERO
	## It went (at an exit) in a step: the main thread takes it away.
	var gone := false
	## How long a wide vehicle blocks it (s; _steer_near_wide()).
	var blocked := 0.0
	## The time since it last went on near a wide vehicle (s; fro_at).
	var fro := 0.0
	## Plan 0038, R11: its way over the sidewalk (null: none), and how long it waits behind a wide vehicle (s; behind_id).
	var ride: SidewalkRide
	var behind := 0.0
	## D9: the highest speed to stop behind what it cannot pass (INF: none), and how long it waits there.
	var stop_speed := INF
	var wait := 0.0
	## PT-91: the highest speed to go around me (PASS_SPEED, INF: none). Not
	## in stop_speed: a vehicle that goes around me does not wait.
	var pass_speed := INF
	## PT-91: its line across its lane while it goes around me (m from the
	## middle of its lane), or INF: its own line (spread).
	var pass_line := INF
	## D-0035-05: past reach(), I see it until this clock (s; _stays()).
	var seen_until := 0.0
	var render := Vector3.INF
	var h_last := Vector2.RIGHT
	var h_now := Vector2.RIGHT
	## Its heading as it shows (between its last two steps, with render).
	var h_show := Vector2.RIGHT
	var y_last := 0.0
	var y_now := 0.0
	## The slope of the road along its heading at its last two steps.
	var slope_last := 0.0
	var slope_now := 0.0
	## It slid on the curb or on a house in its last step.
	var slid := false
	var wheel := 0.0
	## True after _remove(): it is not in the traffic any more, and _show() does not show it.
	var removed := false
	## PT-94: its entry in the list of TrafficView.show_vehicles(), made one
	## time and changed at each frame.
	var shown: TrafficView.Shown
	## Its box (m).
	var size := BODY_SIZE
	var edge := 0
	var s := 0.0
	## The end of the path of its rule follow on its lane (s, m), or INF when
	## the path goes on into its next lane (FOLLOW_M).
	var follow_end := INF
	var rider := 0
	## Plan 0037, R13: the persons with the rider of a motorbike (WideModel.people_of()), or -1.
	var with := -1
	## Plan 0037, R20: the number of its goods (WideModel.goods_of()), or -1.
	var goods := -1
	var paint := Color.WHITE
	var next := -1
	## The lane before its lane (-1: none). In a junction, before the start of
	## its lane, my band is still along that lane (_band_frame()).
	var prev := -1
	## True when it turns from its lane into its next lane (_turns(); _give_way()).
	var turns_next := false
	var spread := 0.0
	var pace := 0.5
	var speed := 8.0
	var brake := false
	## Slower for a turn (D5): near the end of a lane that turns into its next
	## lane, and near the start of a lane after a turn.
	var slow := false
	var turned := false
	var honked := false
	## How long it stands near me on a narrow road (s), its place then, and true
	## while it turns around (_turn_back()).
	var stands := 0.0
	var stands_at := Vector2.INF
	var turns_back := false
	var leaves := false
	## The highest speed of its boid now.
	var limit := INF
	## Its place across its lane after its last step (m from the middle of
	## the lane; INF: none yet): the side of my band where it is (_out_of_my_band()).
	var place := INF
	## D-0035-05: it turns across my line in front of me, with the time to be
	## out of my band before I come (_out_of_my_band()).
	var cuts := false
	## Its place after its last step (Vector2.INF: none yet) (_off_my_body()).
	var at := Vector2.INF
	## Its heading after its last step when the edge of the road is at its box,
	## or Vector2.ZERO: along its velocity (_body_on_road()).
	var held := Vector2.ZERO
	## Its line around a wide vehicle (m from the middle of its lane), or INF, and its most
	## speed behind one that it cannot pass (_round_wide()).
	var wide_line := INF
	## The time of its last step (TownSim.time).
	var stepped := -INF
	## The most speed of the one behind of two riders in one place (m/s), or INF.
	var behind_ms := INF
	## It goes around a thing on its lane, on a line that is not beside me.
	var goes_round := false
	var wide_speed := INF
	## The most speed before a knot of vehicles, and how long it waits there (m/s and s; _waits_before_a_knot()).
	var knot_speed := INF
	var knot_s := 0.0
	## Where it stands in a knot, for how long (s), and how long it turns round there (s; 0: it does not) (_leaves_a_knot()).
	var stood_at := Vector2.INF
	var stood_s := 0.0
	var round_s := 0.0
	## True while the other half of the road is not free: it stays on its own half (_half_is_free()).
	var keeps_half := false
	## The side of that turn (1: to the right, -1: to the left), how long nothing moved in it (s), and how far it is (rad).
	var round_way := -1.0
	var round_stops := 0.0
	var round_turned := 0.0
	## How long it stands before me, and its rules take it to me (s; _off_my_body()).
	var at_me := 0.0
	## Where it was when it last went on near a wide vehicle (fro).
	var fro_at := Vector2.INF
	## True while it goes round a wide vehicle on the edge of the sidewalk.
	var curb := false
	## True while a wide vehicle is near it.
	var near_wide := false
	## Its rider looks for a way between vehicles now.
	var close := false
	## Plan 0038, R12: the next lanes of its way, when it comes past me (call_past()).
	var plan := PackedInt32Array()
	## The wide vehicle that it waits behind (behind).
	var behind_id := -1
	## The vehicle that stands before its rider who does not go around it, and how long it waited there (s; _stays_behind()).
	var stays_id := -1
	var stays := 0.0
	## The clock when its rider looks again for a way over the sidewalk (s).
	var looks_at := 0.0


var routes: TrafficRoutes
var table: Dictionary
var sim: TownSim
var view: TrafficView
## R9, D12: the engines of the nearest vehicles and the horn (null: no sound).
var sounds: TrafficSounds
## The minute of the day (GameState).
var minute := 600.0
## R11: "off", "some", or "town".
var level := "town"
## PT-94: the time of each part of the last update() (µs): "finish" (the wait
## for the thread of the simulation), "snapshot", "upkeep" (the steps and the
## reactions of the vehicles), "spawn", "show" (the view and the bodies), and
## "begin".
var cost_usec := {}
## D11, PT-94: the time of the last update() on the main thread (µs): the wait
## for the step of the simulation, the vehicles, the bodies, and the view.
var update_usec := 0
## The game time of the traffic: the sum of the frames of update() (s).
var clock := 0.0
## Q7: the time of the last horn within HORN_NEAR of me (clock).
var _last_horn := -INF
## The quality preset (low, medium, high, ultra).
var preset := "low"
## The triangles of the last frame that the renderer drew (all the frame). A
## unit test gives its own.
var frame_triangles := func() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
## The budget of the triangles of the traffic in the last frame (-1: none).
var triangle_budget := -1
var _mesh_most := -1
var _mesh_rise_left := 0.0
var web := false
## The start of the web build, also in a play test with --web-start: before the first vehicle comes, each kind of material draws one
## time in its own frame (TrafficView.draw_new()). PT-87 run 4, CI run 52621383948 (2026-12-29): the play test did not do this, and
## its first frame with the vehicles was 321 ms longer than the median frame.
var draws_first := false
## The vehicles that went (at an exit or far from me).
var removed := 0
## The times that a vehicle came back to the road at the curb.
var curbed := 0
## The place out of the solid things on the roads (Vector2 -> Vector2): the
## houses of the data (DataLots.outside_point), or none.
var keep_out := Callable()
## D-0032-04, D-0035-05: true when no house and no hill is on the line from my
## eye to a point (Vector3, Vector3; VungTau sets it). Not set: a vehicle comes
## and goes by its distance only.
var sees := Callable()
var rng := RandomNumberGenerator.new()

var _cars := {}
## The ways of the wide vehicles, or null: no wide vehicles.
var ways: WideWays
## The wide vehicles of _cars.
var _wide: Array[_Vehicle] = []
var _rails: Array[WideVehicle] = []
## Plan 0037, step 5: the places of the vehicles that stand still (null: none), the ones near the eye now
## (the number of the row -> _Vehicle), and those of each lane.
var standing: Standing
var _still := {}
var _still_on := {}
## The scooters that I left on a road, and the changes that wait for the end of the steps of the simulation: [place, true or false].
var _left: Array[_Vehicle] = []
var _left_next: Array = []
var _left_id := 0
var _still_eye := Vector2.INF
var _still_minute := -1
## The kinds of data/traffic.json ("vehicles") in the order of TrafficView.VEHICLES, and the count of each now.
var _rows: Array[Dictionary] = []
var _of_kind := PackedInt32Array()
## _waiting_near() of this frame (empty before its first call).
var _waiting_list: Array = []
## The vehicles that came in this frame, with their boids: _give_new_rules() has them.
var _new_ones: Array = []
## The place, the velocity, and the radius of my boid.
var _boid_pos := Vector2.INF
var _boid_vel := Vector2.INF
var _boid_radius := 0.0
var _ids: Array = []
var _values := PackedFloat64Array()
var _next_id := 0
## The kind of the next vehicle, for put(), or -1.
var _forced := -1
var _forced_goods := -2
## The stop place and the lanes of the taxi that comes now (call_taxi()), or [].
var _forced_way := []
## The persons behind the rider of the next motorbike that put() makes (-1: none, -2: by data/traffic.json).
var _forced_with := -2
## True while a vehicle has only its far picture (a pack of the web build).
var _files_wait := false
var _eye := Vector3.INF
## The numbers of each class of lanes (_refresh_density()): the vehicles on each
## meter, and the vehicles each second.
var _density := PackedFloat32Array()
var _flow := PackedFloat32Array()
var _density_key := ""
var _ring: Array = []
var _ring_weights := PackedFloat32Array()
var _ring_center := Vector2.INF
var _ring_key := ""
var _target := 0.0
var _reach := RADIUS
## D-0035-07: the vehicles past the end of reach() that stay (_stays()): a mean
## over PAST_S, and its value at the last reach().
var _past := 0.0
var _ring_past := 0.0
## PT-94: the sums of the rings round _ring_center (sums_by_ring()): when only
## _past changes, they stay.
var _rings := PackedFloat32Array()
## The looks of _stays() that are left in this frame (SIGHT_LOOKS).
var _looks := 0
## The parts of the lanes that I see (_source()), and the eye and the look of these answers.
var _seen_parts := {}
var _seen_eye := Vector3.INF
var _seen_look := Vector2.ZERO
## The shares of the vehicles at each place, and the minute of them (_pick_vehicle()).
var _shares := {}
var _shares_minute := -1
## After a jump: the samples of the lanes that I see (_look_along_lanes()).
var _seen: Array = []
## The vehicles of the hour within reach() (by the density of their lanes).
var _reach_demand := 0.0
var _player := Vector3.INF
var _player_vel := Vector3.ZERO
var _riding := false
## The forward of my scooter on the ground (Vector2.ZERO: not known).
var _player_forward := Vector2.ZERO
## My place for the steps in the thread (Vector2.INF: none), from the last frame.
var _step_player := Vector2.INF
## My place at the start of the steps, and _step_player is my place when the game shows the end of them.
var _step_from := Vector2.INF
## True when the riders trust me in these steps: I am one of _step_people then, and _step_player is Vector2.INF.
var _step_trusts := false
## The time between these two places (s).
var _step_ahead_s := 0.0
## Plan 0038, R1 to R3: gives the people who cross a street near a place: [the place, the velocity] each.
var people_on_road := Callable()
## The people on foot in the street for the steps of a frame: [the place, the velocity, the id] each. I am one of them
## while I cross evenly (crosses_evenly()).
var _step_people: Array = []
## Plan 0038, R11: finds the free way on the sidewalk beside a place at the curb (TownPeople.ride_way()), gives the people
## near a place (TownPeople.near()), and gives the height of the ground at a point.
var sidewalk := Callable()
var walkers := Callable()
var ground := Callable()
## The free ways beside the wide vehicles that stand: the number of the vehicle -> {"clock", "ready", "way", "went"}.
var _ways_beside := {}
## The scooters on the sidewalk now, and those that came back to the road since the start.
var _on_sidewalk: Array[_Vehicle] = []
var sidewalk_rides := 0
## The people near the scooters on the sidewalk, for the steps of a frame: [the place, the velocity] each.
var _step_walkers: Array = []
var _crossing := Crossing.new()
var _crosses := false
var _goes_over := false
## The direction of the street that I cross.
var _my_street := Vector2.ZERO
## Where I was when I looked for it, or INF.
var _my_street_at := Vector2.INF
## The body of each two-wheeler in the simulation, and its rules for the others (_rules()). They are the same for all.
var _boid_body := BoidsBody.make({"radius": VEHICLE_RADIUS})
var _dodge_brakes := BoidsBoid.ready_rule([Traffic._dodge.bind(true), 3.0])
var _dodge_goes := BoidsBoid.ready_rule([Traffic._dodge.bind(false), 3.0])
var _apart := BoidsBoid.ready_rule([&"separation", 1.5, {"radius": 2.0 * VEHICLE_RADIUS + SEPARATION_GAP, "oncoming": false}])
## _road_by_me(): the place of the last look, and its result.
var _my_road_at := Vector2.INF
var _my_road := Vector2.ZERO
## My velocity, my radius, and my reach along a line for the steps in the
## thread, from the last frame (_out_of_my_band()).
var _step_vel := Vector2.ZERO
var _step_radius := PLAYER_RADIUS
var _step_reach := PLAYER_RADIUS
## If I ride, and the forward of my scooter, for the steps (_off_my_body()).
var _step_riding := false
var _step_room_m := 0.0
var _step_forward := Vector2.ZERO
var _bodies: Array[AnimatableBody3D] = []
## The place and the velocity of the vehicle of each body at the last frame,
## and the time since that frame (s).
var _body_base: Array[Transform3D] = []
var _body_vel: Array[Vector3] = []
var _body_time := 0.0
## True until the first physics step after a frame gives the bodies their next places.
var _bodies_wait := false
var _show_delta := 0.0
## The time of _aim_bodies() after the last frame (µs). It is a part of update_usec.
var aim_usec := 0
## The vehicle of each body (its id), or NOBODY for a body that waits at BODY_PARK.
const NOBODY := -1
var _body_of: PackedInt32Array = []
## The step of the physics at which the body went to BODY_PARK.
var _body_left: PackedInt64Array = []
## For each body: its heading at the next step, and the time (s) to that step (0: only the velocity).
var _body_turn: PackedVector2Array = []
var _body_until: PackedFloat32Array = []
## The size of the box of each body.
var _body_sizes: PackedVector3Array = []
## My place now, in each physics step (the middle of my scooter, or my feet):
## a Callable that gives a Vector3. With none, my place of the frame, moved
## with my velocity.
var my_place := Callable()
## The vehicles that stand, [the place, the heading, the number] each, and the time of the step (_waits_before_a_knot()).
var _standing: Array = []
var _standing_at := -1.0
var _body_count := 0
## True when the view has all its parts for the first time.
var _view_shown := false
var _list: Array = []
## PT-94: the vehicles of this frame and the place of each one in the numbers of the snapshot, from _upkeep() for _show().
var _there: Array[_Vehicle] = []
var _there_at := PackedInt32Array()
## The vehicles that I can hear in this frame: [id, place, speed] each (R9).
var _heard: Array = []


## The routes, the table of data/traffic.json, and the options: "seed",
## "view" (false: no TrafficView, for a unit test), "sounds" (false: no
## TrafficSounds), "web", and "draws_first".
func setup(r: TrafficRoutes, numbers: Dictionary, options := {}) -> bool:
	if r == null or r.count == 0:
		return false
	routes = r
	table = numbers
	routes.mark_names(table.get("coast", {}).get("streets", []))
	rng.seed = int(options.get("seed", 0))
	web = bool(options.get("web", OS.has_feature("web")))
	draws_first = bool(options.get("draws_first", web or GameState.web_start()))
	ways = options.get("ways")
	standing = options.get("standing")
	for id: String in TrafficView.VEHICLES:
		_rows.append(table.get("vehicles", {}).get(id, {}))
	_of_kind.resize(_rows.size())
	sim = TownSim.with_boids(rng.randi())
	sim.after_step = _after_step
	sim.before_steps = _give_new_rules
	if bool(options.get("view", true)):
		view = TrafficView.new()
		view.name = "TrafficView"
		add_child(view)
	if bool(options.get("sounds", true)):
		sounds = TrafficSounds.new()
		add_child(sounds)
		honked.connect(sounds.honk)
		car_honked.connect(sounds.honk.bind(true))
	return true


## R11: the level of the switch of the Settings app ("" or a bad value: "some"
## on the web, "town" on a computer).
static func level_for(setting: String, on_web: bool) -> String:
	if LEVELS.has(setting):
		return setting
	return "some" if on_web else "town"


## The most vehicles now.
func most() -> int:
	return WEB_MOST if web else int(MOST.get(preset, MOST.low))


## The vehicles of the hour within "radius" of the eye (D7, with the switch).
func demand(eye: Vector3, radius := RADIUS) -> float:
	_refresh_density()
	var total := 0.0
	for sample: Array in routes.samples_in(Vector2(eye.x, eye.z), 0.0, radius):
		total += density_of(int(sample[0])) * TrafficRoutes.SAMPLE_M
	return total


## demand(), at most most() (D4).
func target(eye: Vector3) -> float:
	return minf(demand(eye), float(most()))


## The vehicles are within this distance of the eye now (m): RADIUS, or less
## when the vehicles of the hour within RADIUS are more than most() (D4).
func reach() -> float:
	return _reach


## No player in the street (a play test flies the camera).
func clear_player() -> void:
	_player = Vector3.INF
	if sim != null and sim.lookup(PLAYER_ID) != null:
		sim.remove(PLAYER_ID)


## My place, my velocity, if I ride (D9), and the forward of my scooter. At
## rest the scooter has no velocity: with no forward, the traffic keeps the
## direction of my last velocity faster than 0.3 m/s.
func set_player(pos: Vector3, vel: Vector3, riding: bool, forward := Vector3.ZERO) -> void:
	_player = pos
	_player_vel = vel
	_riding = riding
	var f := Vector2(forward.x, forward.z)
	if f.length_squared() < 0.01:
		var flat := Vector2(vel.x, vel.z)
		f = flat if flat.length_squared() > 0.09 else _player_forward
	_player_forward = f.normalized()


## One frame: the eye (the camera), the direction in which it looks, and the
## time of the frame (s).
func update(eye: Vector3, forward: Vector3, delta: float) -> void:
	var started := Time.get_ticks_usec()
	_update(eye, forward, delta)
	update_usec = Time.get_ticks_usec() - started + aim_usec
	aim_usec = 0


func _update(eye: Vector3, forward: Vector3, delta: float) -> void:
	var c := Time.get_ticks_usec()
	clock += delta
	sim.finish()
	cost_usec["aim"] = aim_usec
	if not _left_next.is_empty():
		_change_left()
	c = _cost("finish", c)
	if float(LEVELS.get(level, 1.0)) <= 0.0 or (view != null and not _view_ready()):
		_clear()
		_clear_still()
		# PT-90, R11: the next frame with the traffic is a jump: the lanes fill
		# at once, and the vehicles do not all come from the edge of reach().
		_eye = Vector3.INF
		_show(eye, Vector3.ZERO, delta)
		if draws_first and view != null:
			view.draw_new(eye + forward * 3.0)
		if sounds:
			sounds.silence()
		return
	var center := Vector2(eye.x, eye.z)
	sim.packed_snapshot(_ids, _values)
	_look_at_my_way(delta)
	_update_player_boid()
	var jumped := _eye == Vector3.INF or Vector2(_eye.x, _eye.z).distance_to(center) > JUMP
	c = _cost("snapshot", c)
	var look := Vector2(forward.x, forward.z).normalized()
	_upkeep(eye, look, delta)
	c = _cost("upkeep", c)
	routes.warm(center, RADIUS + WARM)
	if jumped:
		_look_along_lanes(eye, look)
	_update_still(eye, look, jumped)
	_refresh_ring(center)
	if jumped:
		_fill(eye)
	else:
		for i in SPAWN_EACH_FRAME:
			if float(_cars.size()) + 0.5 > _target:
				break
			_spawn(eye, look)
	_eye = eye
	# PT-94: no new snapshot for the new vehicles: they come where I cannot see
	# them, and show from the next frame. A vehicle that went is not in _cars,
	# and _show() does not show it.
	c = _cost("spawn", c)
	_show(eye, forward, delta)
	if sounds:
		sounds.update(_heard, eye)
	c = _cost("show", c)
	_step_people = people_on_road.call(center, RADIUS) if people_on_road.is_valid() else []
	_step_player = Vector2(_player.x, _player.z) if _player != Vector3.INF and not _crosses else Vector2.INF
	if _crosses:
		_step_people.append([Vector2(_player.x, _player.z), Vector2(_player_vel.x, _player_vel.z), WideVehicle.ME])
	_step_vel = Vector2(_player_vel.x, _player_vel.z)
	# The game shows the end of these steps in the next frame (or after TICK), and I go on in that time. PT-91, 2026-12-25: at 3
	# frames each second, 3 of 64 rides on Ba Cu touched a vehicle that stood, because the steps held me at the old place. PT-98,
	# 2026-12-27: a scooter went past me, came back into my line too early, and I rode into it (tests/unit/test_traffic_bodies.gd).
	_step_from = Vector2(_player.x, _player.z) if _player != Vector3.INF else Vector2.INF
	_step_trusts = _crosses
	_step_ahead_s = maxf(delta, TICK)
	if _step_player != Vector2.INF:
		_step_player += _step_vel * _step_ahead_s
	_step_radius = RIDING_RADIUS if _riding else PLAYER_RADIUS
	_step_reach = RIDING_REACH if _riding else PLAYER_RADIUS
	_step_riding = _riding
	_step_room_m = _my_room_m()
	_step_forward = _player_forward
	_step_walkers.clear()
	if not _on_sidewalk.is_empty():
		_on_sidewalk = _on_sidewalk.filter(func(v: _Vehicle) -> bool: return v.ride != null and _cars.has(v.id))
		for v in _on_sidewalk:
			if walkers.is_valid():
				_step_walkers.append_array(walkers.call(v.at, SIDE_NEAR_M))
	sim.begin_advance(delta)
	_cost("begin", c)


## How near to me a rider can go over the middle of the road to make room for me (m). While I wait on my scooter in the crowd, only those
## beside me. When I stand on the sidewalk, nobody: PT-92, 2026-12-31: I stood at the corner of Lê Lợi and Ba Cu, and the riders of the two
## directions met on one half there, two times for more than 70 s in 100 runs.
func _my_room_m() -> float:
	if _riding:
		return NEAR_PLAYER if _step_vel.length_squared() >= MY_WAIT_MS * MY_WAIT_MS else BESIDE_ME_M
	var me := Vector2(_player.x, _player.z)
	return NEAR_PLAYER if _player != Vector3.INF and _road_by_me(me).distance_squared_to(me) < CROSS_FROM_M * CROSS_FROM_M else 0.0


## Plan 0038, R3: the riders trust me while I walk across the street at an even speed: then I am one of the people on
## the road (_round_wide()), and the other rules for me are not in use.
func _look_at_my_way(delta: float) -> void:
	var me := Vector2(_player.x, _player.z)
	var on := _player != Vector3.INF and not _riding and _road_by_me(me).distance_squared_to(me) < CROSS_FROM_M * CROSS_FROM_M
	if _player == Vector3.INF or _riding:
		_crossing.forget()
		_crosses = false
		_goes_over = false
		_my_street_at = Vector2.INF
		return
	_crossing.add(Vector2(_player_vel.x, _player_vel.z), delta, on)
	# On my way over it stays the street that I cross. Before, a side street at the end of Lê Hồng Phong was nearer there, and a
	# scooter behind me sounded its horn (PT-109, 2026-12-27).
	# PT-94: to look for the street takes 0.05 ms, so I do not look again at the same place, and not where there is no street.
	if not on:
		_my_street_at = Vector2.INF
	elif _my_street_at == Vector2.INF or _my_street_at.distance_squared_to(me) > STREET_AGAIN_M * STREET_AGAIN_M and not _crossing.goes_over(_my_street):
		_my_street = _way_of_road(me)
		_my_street_at = me
	_crosses = on and _crossing.is_even(_my_street)
	_goes_over = on and _crossing.goes_over(_my_street)
	# The card looks at my walk, and not at the time until the riders trust me: with 2 pictures in a second that time was a quarter
	# of the way over Thùy Vân (PT-109, 2026-12-26).
	if _crossing.is_done(on and routes.on_road(me), me, _goes_over, delta):
		i_crossed.emit()


## True while the riders trust my way across the street (R3).
func crosses_evenly() -> bool:
	return _crosses


## For the record of a play test: my way across the street.
func my_crossing() -> String:
	return ("trusted, " if _crosses else "") + _crossing.text()


## Plan 0038, R4: true when I stand on foot at the curb of a busy street.
func at_a_busy_curb() -> bool:
	if _player == Vector3.INF or _riding or _player_vel.length() > 0.3:
		return false
	var me := Vector2(_player.x, _player.z)
	var far := _road_by_me(me).distance_to(me)
	if far <= 0.0 or far > CURB_NEAR_M:
		return false
	return near(me, BUSY_M).filter(func(v: Array) -> bool: return (v[1] as Vector2).length() > 1.0).size() >= BUSY


## The direction of the lane that is the nearest to a place, or Vector2.ZERO.
func _way_of_road(at: Vector2) -> Vector2:
	var best := INF
	var way := Vector2.ZERO
	for sample: Array in routes.samples_in(at, 0.0, WAY_LOOK_M):
		var far := routes.point_at(sample[0], sample[1]).distance_squared_to(at)
		if far < best:
			best = far
			way = routes.tangent_at(sample[0], sample[1])
	return way


## Writes the time of a part of update() since "since" (µs) in cost_usec.
func _cost(part: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	cost_usec[part] = now - since
	return now


## The count of the vehicles now (with no list).
func vehicle_count() -> int:
	return _cars.size()


## A place at most "most" m beside the road.
func _near_the_road(p: Vector2, most: float) -> Vector2:
	var on := routes.road_point(p)
	return on + (p - on).limit_length(most)


## The vehicles now: id, pos (Vector3, as shown), vel (Vector2, at that place:
## the thread of the simulation can be one step farther), heading
## (Vector2: the front of its body as it shows, also at rest), edge, name, side (the
## distance to the right of the line of its lane), half, kind, rider, and
## speed (the speed it wants, m/s), size (its box: width, height, length, m), wide, and
## sidewalk (true while it goes past a wide vehicle on the sidewalk).
func vehicles() -> Array:
	var out: Array = []
	for id: int in _cars:
		var v: _Vehicle = _cars[id]
		if v.render == Vector3.INF:
			continue
		var at := Vector2(v.render.x, v.render.z)
		out.append({"id": id, "pos": v.render, "vel": v.vel_show, "heading": v.h_show, "edge": v.edge, "name": routes.name_of(v.edge),
				"side": routes.side(v.edge, at), "half": routes.half_of(v.edge), "kind": v.kind, "rider": v.rider, "with": v.with,
				"speed": v.speed, "size": v.size, "wide": v.wide != null, "sidewalk": v.ride != null and v.ride.is_on_walk()})
	return out


## The wide vehicle with this number, or null when it went away.
func wide_of(id: int) -> WideVehicle:
	var v: _Vehicle = _cars.get(id)
	return v.wide if v != null else null


## The vehicles nearer than "radius" to "at": [the place (Vector2), the velocity (Vector2)]
## each. It has no search for the lane, as vehicles(): the people of the town ask for it
## while they wait at a road.
func near(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for v: _Vehicle in _cars.values():
		if v.render == Vector3.INF:
			continue
		var place := Vector2(v.render.x, v.render.z)
		if place.distance_squared_to(at) < radius * radius:
			out.append([place, v.vel_show, v.h_show, v.size])
	return out


## Me on my scooter for the people who cross a street, as near() gives a vehicle; [] when I am on foot.
func my_ride() -> Array:
	if not _riding:
		return []
	return [Vector2(_player.x, _player.z), Vector2(_player_vel.x, _player_vel.z), _player_forward,
			Vector3(2.0 * Player.RIDE_RADIUS, 1.7, Player.RIDE_LENGTH)]


## Plan 0038, R1: the cars, the trucks, the vans, and the three-wheelers nearer than "radius" to "at" that move:
## [the place, the velocity, the size] each. A person waits at the curb for them.
func wide_near(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for v: _Vehicle in _cars.values():
		if v.wide == null or v.render == Vector3.INF:
			continue
		var place := Vector2(v.render.x, v.render.z)
		if place.distance_squared_to(at) < radius * radius:
			out.append([place, v.vel_show, v.size])
	return out


## The solid bodies now (D9).
func bodies() -> int:
	return _body_count


## Ends the thread of the simulation (before the node goes).
func close() -> void:
	if sim != null:
		sim.close()


func _exit_tree() -> void:
	close()


func _view_ready() -> bool:
	# The game sets the preset after the start of the world (Quality): the view
	# begins with the levels of the preset of the first frame with the traffic.
	if view.vehicle_ids.is_empty():
		view.begin(TrafficView.VEHICLES, TrafficView.RIDERS, (WEB_MOST if web else int(MOST.ultra)) + STILL_MOST, preset)
	# Plan 0037, R16: the near files of the wide vehicles are in the pack "models" of the web build.
	if view.built and _files_wait and not WebPacks.waiting("models"):
		_files_wait = false
		view.has_new_files()
	if not view.built or not view.has_levels_of(preset):
		view.build_step()
		if view.built:
			_files_wait = view.waits_for_files()
	# In the start of the web build, each part draws one time first (D-0035-19).
	_view_shown = _view_shown or (view.built and not (draws_first and view.has_new_parts()))
	return _view_shown


# --- The vehicles ----------------------------------------------------------

func _upkeep(eye: Vector3, look_to: Vector2, delta: float) -> void:
	var center := Vector2(eye.x, eye.z)
	var player := Vector2(_player.x, _player.z)
	var has_player := _player != Vector3.INF and not _crosses
	var past := 0
	_looks = SIGHT_LOOKS
	var leave := _reach + LEAVE - RADIUS
	var leave_sq := leave * leave
	# _look() is at most this far (m).
	var far_look := LOOK + Vector2(_player_vel.x, _player_vel.z).length() * PASS_HORIZON
	# PT-94: a vehicle looks for me to give way only while I move (_give_way()).
	var give_way_sq := GIVE_WAY_LOOK * GIVE_WAY_LOOK if Vector2(_player_vel.x, _player_vel.z).length() >= GIVE_WAY_SPEED else -1.0
	_waiting_list.clear()
	_there.clear()
	_there_at.clear()
	var aside := has_player and _stand_aside(player)
	for k in _ids.size():
		var id: int = _ids[k]
		if id == PLAYER_ID:
			continue
		var v: _Vehicle = _cars.get(id)
		if v == null:
			continue
		var i := k * TownSim.PACKED
		var pos := Vector2(_values[i], _values[i + 1])
		v.vel = Vector2(_values[i + 2], _values[i + 3])
		v.vel_show = v.vel
		if v.vel.length_squared() < 0.04:
			# My body, or a thing beside it, takes its velocity, and it still goes on slowly to the side. PT-98, 2026-12-29: a scooter went across
			# before my wheel at 0.6 m/s and gave the velocity 0, and I started to go and touched it.
			v.vel_show = (pos - Vector2(_values[i + 4], _values[i + 5])) / maxf(_values[i + 7], TICK)
		var is_past := pos.distance_squared_to(center) > leave_sq
		if (v.gone and not _ends_in_sight(v, eye, look_to)) or (is_past and not _stays(v, eye, look_to)):
			_remove(v)
			continue
		if (v.blocked > STUCK_S or v.fro > STUCK_S or (v.wide != null and v.wide.no_way > STUCK_S)) and _goes_away(v, eye, look_to):
			_remove(v)
			continue
		_there.append(v)
		_there_at.append(i)
		past += 1 if is_past else 0
		if v.wide != null:
			_sound_at_me(v, pos, player, delta)
			continue
		if web:
			var far := clampf((sqrt(pos.distance_squared_to(center)) - FULL_STEPS_M) / (FEW_STEPS_M - FULL_STEPS_M), 0.0, 1.0)
			sim.set_tick(id, lerpf(TICK, MOST_STEP_S, far))
		if v.ride != null:
			v.wait = 0.0
			v.stop_speed = INF
			continue
		if v.behind > 0.0 and clock >= v.looks_at and sidewalk.is_valid():
			_look_at_sidewalk(v)
		var look := LOOK
		var to_me := pos.distance_squared_to(player) if has_player else INF
		var near := not aside and to_me < far_look * far_look
		if near:
			look = _look(v)
		if (near and to_me < look * look) or (to_me < give_way_sq and _gives_way_in(v, v.s)):
			_react(v, pos, player, delta, look)
		elif v.stop_speed != INF or v.wait > 0.0 or v.pass_speed != INF or v.pass_line != INF:
			v.wait = 0.0
			v.stop_speed = INF
			v.pass_speed = INF
			_set_limit(v)
			_set_pass_line(v, INF)
	_past = lerpf(_past, past, minf(delta / PAST_S, 1.0))


## PT-94: true while I stand on foot beside the road, so far from the asphalt that I am in the band of no vehicle. Then no vehicle
## has to look at me (_react() is a third of the time of _upkeep()).
func _stand_aside(player: Vector2) -> bool:
	if _riding or Vector2(_player_vel.x, _player_vel.z).length_squared() > ASIDE_SPEED * ASIDE_SPEED:
		return false
	return _road_by_me(player).distance_squared_to(player) > ASIDE_M * ASIDE_M


## The nearest point of the road to me. PT-94: some m beside the road it takes 0.05 ms, and more than one part of a frame asks for it.
## While I stand, it stays the same.
func _road_by_me(me: Vector2) -> Vector2:
	if me != _my_road_at:
		_my_road_at = me
		_my_road = routes.road_point(me)
	return _my_road


## D-0032-04, D-0035-05: true when a vehicle past the end of reach() stays: it
## comes toward me (from a place of _source()), or I see it where it shows now,
## to the end of the cards. On the 12 m of Ba Cu I see the street to 250 m.
func _stays(v: _Vehicle, eye: Vector3, look: Vector2) -> bool:
	if not sees.is_valid() or v.render == Vector3.INF:
		return false
	var to := Vector2(v.render.x - eye.x, v.render.z - eye.z)
	if to.length_squared() > LEAVE * LEAVE:
		return false
	if clock < v.seen_until or to.dot(v.vel) < 0.0:
		return true
	if _looks <= 0:
		return true
	_looks -= 1
	if not _in_sight(eye, look, v.render, v.h_show):
		return false
	v.seen_until = clock + SIGHT_S
	return true


## Plan 0036 (R11): in the graph of the whole town, a vehicle goes out at the end of
## a dead end, where I can stand. True when I see it there: it then stands at that
## place, as at its house, and goes when I do not see it.
func _ends_in_sight(v: _Vehicle, eye: Vector3, look: Vector2) -> bool:
	if not sees.is_valid() or v.render == Vector3.INF:
		return false
	if clock < v.seen_until or _looks <= 0:
		return true
	_looks -= 1
	if not _in_sight(eye, look, v.render, v.h_show):
		return false
	v.seen_until = clock + SIGHT_S
	return true


## Plan 0037, R15: true when a vehicle that cannot go on can go away: I do not see it, and it is not near me.
func _goes_away(v: _Vehicle, eye: Vector3, look: Vector2) -> bool:
	if v.render == Vector3.INF:
		return false
	var far := Vector2(v.render.x - eye.x, v.render.z - eye.z).length_squared()
	if not sees.is_valid():
		return far > STUCK_BLIND_M * STUCK_BLIND_M
	if far < STUCK_M * STUCK_M or _looks <= 0:
		return false
	_looks -= 1
	return not _in_sight(eye, look, v.render, v.h_show)


## D-0035-05: true when I see a vehicle at a place along a heading: it is in
## front of my eye (VIEW_HALF_DEG), nearer than the end of the cards, and
## nothing is on the line to its middle or to one of its ends (sees).
func _in_sight(eye: Vector3, look: Vector2, at: Vector3, heading: Vector2, half_long := VEHICLE_REACH) -> bool:
	var to := Vector2(at.x - eye.x, at.z - eye.z)
	var d := to.length()
	if d > TrafficView.CARD_END or (look != Vector2.ZERO and to.dot(look) < cos(deg_to_rad(VIEW_HALF_DEG)) * d):
		return false
	var middle := at + Vector3(0.0, SIGHT_HEIGHT, 0.0)
	var reach := Vector3(heading.x, 0.0, heading.y) * half_long
	return sees.call(eye, middle) or sees.call(eye, middle + reach) or sees.call(eye, middle - reach)


## Plan 0038, R11: a rider who waits behind a wide vehicle at the busy hour looks for a free way on the sidewalk, and takes it.
## The next riders behind the same vehicle do not wait so long.
func _look_at_sidewalk(v: _Vehicle) -> void:
	var rules: Dictionary = table.get("sidewalk", {})
	if rules.is_empty() or clock < v.looks_at or v.near_wide and v.behind < SIDE_AFTER_S:
		return
	var beside: Dictionary = _ways_beside.get(v.behind_id, {})
	if v.behind < (SIDE_AFTER_S if int(beside.get("went", 0)) > 0 else float(rules.after_s)):
		return
	v.looks_at = clock + SIDE_AGAIN_S
	if TrafficTable.level_at(table, routes.name_of(v.edge), minute) != str(rules.level) or routes.is_hem(v.edge) or v.place < -0.5:
		return
	if beside.is_empty():
		for id: int in _ways_beside.keys():
			if clock - float(_ways_beside[id].clock) > SIDE_KEPT_S:
				_ways_beside.erase(id)
		_find_way_beside(v.behind_id, v.edge, v.s)
		return
	if not bool(beside.ready) or (beside.way as Dictionary).is_empty() or int(beside.edge) != v.edge:
		return
	# One after the other: a rider starts when the one before it is on the sidewalk. Two who started side by side met on the slope
	# of the curb, and each one waited for the other (test_sidewalk_ride, 2026-12-26).
	var before := _on_sidewalk.filter(func(other: _Vehicle) -> bool: return other.behind_id == v.behind_id and other.ride != null)
	# Nobody stops at once for the way up: one behind it had no time to brake (test_sidewalk_ride, 2026-12-28).
	if v.vel.length() > SidewalkRide.SPEED or before.size() >= SIDE_MOST or _comes_past(v) \
			or before.any(func(other: _Vehicle) -> bool: return other.ride.at < other.ride.up + SIDE_ROW_M):
		v.looks_at = clock + SIDE_ROW_S
		return
	var row: Array = []
	for w: _Vehicle in _wide + _still.values():
		if w.at != Vector2.INF and w.at.distance_squared_to(v.at) < 1600.0 and w.vel.length() < BEHIND_SPEED:
			row.append([w.at, w.h_now, Vector2(w.size.x, w.size.z)])
	var ride := SidewalkRide.make(routes, v.edge, v.s, v.at, v.h_now, beside.way, row, ground)
	if ride == null:
		return
	# A person who crosses just in front of it goes on first.
	var people: Array = _step_people + (walkers.call(v.at, SIDE_NEAR_M) if walkers.is_valid() else [])
	if ride.starts_into(v.at, v.h_now, _others_beside(v, people)):
		v.looks_at = clock + SIDE_ROW_S
		return
	v.ride = ride
	beside.went = int(beside.went) + 1
	_on_sidewalk.append(v)


## True when a two-wheeler comes past in the next LOOK_BACK_S, between its line on the left and the curb: a rider looks back before it goes
## up, and its rear wheel goes out to the left. 2026-12-31 (my unit test with 36 crowds): 24 touches for 194 rides, the most of them by
## a scooter that came from behind at 5 to 11 m/s.
func _comes_past(v: _Vehicle) -> bool:
	var way := routes.tangent_at(v.edge, v.s)
	var right := Vector2(-way.y, way.x)
	for other: _Vehicle in _cars.values():
		if other == v or other.wide != null or other.ride != null or other.at == Vector2.INF:
			continue
		var to := other.at - v.at
		var side := to.dot(right)
		var behind := -to.dot(way) - 2.0 * VEHICLE_REACH
		if side > LOOK_BACK_SIDE.x and side < LOOK_BACK_SIDE.y and behind > -3.0 * VEHICLE_REACH and behind < (other.vel - v.vel).dot(way) * LOOK_BACK_S:
			return true
	return false


func _find_way_beside(id: int, edge: int, s: float) -> void:
	var beside := {"clock": clock, "ready": false, "way": {}, "went": 0, "edge": edge}
	_ways_beside[id] = beside
	var way := routes.tangent_at(edge, s)
	var out := Vector2(-way.y, way.x)
	beside.way = await sidewalk.call(routes.point_at(edge, s) + out * routes.half_of(edge), out)
	beside.ready = true


## The scooters on the sidewalk, for the people who walk there: SidewalkRide.poses_ahead() of each.
func sidewalk_riders() -> Array:
	return _on_sidewalk.filter(func(v: _Vehicle) -> bool: return v.ride != null and v.at != Vector2.INF).map(
			func(v: _Vehicle) -> Array: return v.ride.poses_ahead())


## D9, R15: a wide vehicle that waits for me sounds the horn of a car, by the rules of the two-wheelers.
func _sound_at_me(v: _Vehicle, pos: Vector2, player: Vector2, delta: float) -> void:
	if not v.wide.waits_for_me or v.wide.speed > HORN_SLOW or _goes_over:
		v.wait = 0.0
		return
	v.wait += delta
	var near := pos.distance_to(player) <= HORN_NEAR
	if v.wait >= HORN_WAIT and not v.honked and (not near or clock - _last_horn >= HORN_GAP):
		v.honked = true
		if near:
			_last_horn = clock
		car_honked.emit(Vector3(pos.x, v.y_now, pos.y))


## PT-94 (D11): the part of a step of a vehicle that the rules of boids do not
## have, in the thread of the simulation (TownSim.after_step; on the web, in
## begin_advance()). The main thread does not change the vehicles while the
## thread steps.
func _after_step(id: Variant, b: BoidsBoid) -> void:
	var v: _Vehicle = _cars.get(id)
	if v == null:
		return
	v.stepped = sim.time
	if v.gone:
		# It stands at the end of its lane while I see it (_ends_in_sight()).
		b.pos = v.at
		b.vel = Vector2.ZERO
		v.vel = Vector2.ZERO
		v.y_last = v.y_now
		v.h_last = v.h_now
		v.slope_last = v.slope_now
	elif v.wide != null:
		_drive(v, b, sim.step_dt)
	else:
		_stepped(v, b)


## Plan 0037, R15: a step of a wide vehicle on its rails.
func _drive(v: _Vehicle, b: BoidsBoid, dt: float) -> void:
	v.y_last = v.y_now
	v.h_last = v.h_now
	v.slope_last = v.slope_now
	var wide := v.wide
	var here := wide.pos
	var some: Array = []
	for other: _Vehicle in _cars.values():
		if other != v and other.at.distance_squared_to(here) < WIDE_SEES * WIDE_SEES:
			some.append([other.at, other.h_now, Vector2(other.size.x, other.size.z), other.vel, other.id, other.wide != null,
					clampf(sim.time - other.stepped, 0.0, dt)])
	for things: Array in [_still.values(), _left]:
		for other: _Vehicle in things:
			if other.at.distance_squared_to(here) < WIDE_SEES * WIDE_SEES:
				some.append([other.at, other.h_now, Vector2(other.size.x, other.size.z), Vector2.ZERO, other.id, true])
	if _step_player != Vector2.INF and _step_player.distance_squared_to(here) < WIDE_SEES * WIDE_SEES:
		var forward := _step_forward if _step_riding and _step_forward != Vector2.ZERO else wide.heading
		var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH) if _step_riding else Vector2.ONE * Player.RADIUS * 2.0
		some.append([_step_player, forward, mine, _step_vel, WideVehicle.ME, false])
	for person: Array in _step_people:
		if (person[0] as Vector2).distance_squared_to(here) < WIDE_SEES * WIDE_SEES:
			# My step until the next picture is in its way too. The people of the town stop before a vehicle, and I do not.
			var there: Vector2 = person[0] + person[1] * _step_ahead_s if person[2] == WideVehicle.ME else person[0]
			some.append([there, wide.heading, Vector2.ONE * Crossing.HALF * 2.0, person[1], person[2], false, 0.0, true])
	wide.drive(dt, some)
	b.pos = wide.pos
	b.vel = wide.heading * wide.moves
	v.at = wide.pos
	v.vel = b.vel
	v.h_now = wide.heading
	v.edge = wide.edge
	v.next = wide.next
	v.s = wide.s
	v.gone = wide.ends()
	_set_slope(v)


## The height of a wide vehicle and the slope of the road, from the road under its two axles.
func _set_slope(v: _Vehicle) -> void:
	var half := v.wide.base / 2.0
	var front := routes.height_at(v.edge, v.s + half)
	var rear := routes.height_at(v.edge, v.s - half)
	v.y_now = (front + rear) / 2.0
	v.slope_now = (front - rear) / v.wide.base


## The corners of the box of a vehicle at a place along a heading ("size": its width and its length).
static func body_corners(at: Vector2, heading: Vector2, size := Vector2(BODY_SIZE.x, BODY_SIZE.z)) -> PackedVector2Array:
	var forward := heading.normalized() * size.y / 2.0
	var side := Vector2(-heading.y, heading.x).normalized() * size.x / 2.0
	return PackedVector2Array([at + forward + side, at + forward - side, at - forward - side, at - forward + side])


## After a step of a vehicle: its curb, its lane, its height, its heading,
## and its brake. At the end of a lane that is an exit, it goes (gone).
func _stepped(v: _Vehicle, b: BoidsBoid) -> void:
	v.y_last = v.y_now
	v.h_last = v.h_now
	v.slope_last = v.slope_now
	if v.ride != null:
		_ride_past(v, b)
		return
	v.slope_now = 0.0
	var pos := b.pos
	var near_player := _step_player != Vector2.INF and pos.distance_squared_to(_step_player) < NEAR_PLAYER * NEAR_PLAYER
	# The curb (PT-90: no vehicle on a sidewalk or in a house): a vehicle off
	# the road goes back to its edge, and a vehicle in a lot of the data
	# (keep_out) to the edge of the lot, with no velocity out of the road, as
	# a boid slides on a blocked body. The port of boids has no walls.
	# PT-94: in the band of its own lane (the most), the vehicle is on the road
	# (road_point() looks at all the lanes near the point).
	var s := routes.along_near(v.edge, pos, v.s, STEP_REACH + MAX_SPEED * MOST_STEP_S)
	var half := routes.half_of(v.edge)
	var on := pos
	# D-0035-14 (D11): the point of the lane, its direction, the side of the
	# vehicle, and the height, one time for the step.
	var frame := routes.frame_at(v.edge, pos, s)
	# Past a junction, a scooter on the other side of a median takes the lane there. PT-99 (my probe, 2026-12-28): one that turned round
	# came out of a junction 6.5 m from its lane, and the median held it. It crept along at the speed of a turn for 100 m, and I waited
	# behind it.
	var off_m := half + (OFF_LANE if v.wide == null and s > NEAR_JUNCTION and s < routes.length(v.edge) - NEAR_JUNCTION else LOST_M)
	# A rider who turns round on its place keeps its lane until the end of the turn. My picture of the knot on Thùy Vân, 2026-12-31: one far
	# on the wrong side got the other lane in the middle of its turn, and turned a full circle.
	if v.round_s > 0.0:
		pass
	elif pos.distance_squared_to(frame[0]) > off_m * off_m:
		var here := routes.lane_at(pos, v.h_now)
		if here >= 0 and here != v.edge:
			_enter(v, b, here, pos, near_player)
			s = v.s
			half = routes.half_of(here)
			frame = routes.frame_at(here, pos, s)
	elif s <= 0.0 and v.turned and v.prev >= 0 and v.wide == null and pos.distance_squared_to(frame[0]) > MISSED_FAR_M * MISSED_FAR_M:
		var goes_on := _missed_turn(v, frame[2])
		if goes_on >= 0:
			_enter(v, b, goes_on, pos, near_player)
			s = v.s
			half = routes.half_of(goes_on)
			frame = routes.frame_at(goes_on, pos, s)
	if pos.distance_squared_to(frame[0]) > half * half:
		on = routes.road_point(pos)
	if keep_out.is_valid():
		on = keep_out.call(on)
	v.slid = on != pos
	if v.slid:
		var out := (pos - on).normalized()
		var wanted := b.vel.length()
		b.vel -= out * maxf(0.0, b.vel.dot(out))
		b.pos = on
		pos = on
		curbed += 1
		s = routes.along_near(v.edge, pos, s, STEP_REACH)
		var curbed_vel := b.vel
		_along_curb_to_lane(v, b, pos, s, out, wanted)
		if near_player and _comes_near_me(pos, b.vel):
			b.vel = curbed_vel
		frame = routes.frame_at(v.edge, pos, s)
	var before := pos
	pos = _body_on_road(v, b, pos, s, half, frame[1], absf(frame[2]))
	pos = _off_corners(v, b, pos)
	v.keeps_half = _keeps_its_half(v, pos, frame[1], frame[2], half)
	if v.keeps_half or v.place != INF and v.next >= 0 and s > routes.length(v.edge) - NEAR_JUNCTION and routes.ends_at_junction(v.edge) \
			and not routes.is_oneway(v.edge):
		pos = _on_my_side(v, b, pos, routes.side_at(v.edge, pos, s), half, frame[1])
	if near_player and v.place != INF:
		pos = _out_of_my_band(v, b, pos, s)
	if v.at != Vector2.INF and not v.turns_back:
		pos = _keep_beside(v, b, pos)
	v.behind_ms = _behind_in_a_pair(v) if v.at != Vector2.INF and not v.turns_back else INF
	if v.behind_ms != INF and pos.distance_to(v.at) > v.behind_ms * sim.step_dt:
		pos = v.at + (pos - v.at).limit_length(v.behind_ms * sim.step_dt)
		b.pos = pos
		b.vel = b.vel.limit_length(v.behind_ms)
	# Also with no other car there: a parked one alone stands in the way too (my unit test, 2026-12-27: scooters rode through it).
	if v.round_s > 0.0:
		pos = _turns_round(v, b)
	elif not _wide.is_empty() or _still_on.has(v.edge) or not _step_people.is_empty() or v.wide_line != INF or v.wide_speed != INF:
		_round_wide(v, b, pos, s, half, frame[1], frame[2])
		pos = _steer_near_wide(v, b, pos)
	if v.at != Vector2.INF and not v.turns_back and v.round_s == 0.0 and pos.distance_to(v.at) < APART_UNDER_MS * sim.step_dt:
		pos = _out_of_a_pair(v, b, pos, s)
	if not _wide.is_empty() or v.behind > 0.0:
		_wait_behind(v, frame[1])
	if near_player:
		pos = _turn_beside_my_way(v, b, pos, s)
		pos = _off_my_step(v, b, _off_my_body(v, b, pos, frame[1]))
	elif _step_trusts and pos.distance_squared_to(_step_from) < NEAR_PLAYER * NEAR_PLAYER:
		pos = _off_my_step(v, b, _off_my_body(v, b, pos, frame[1]))
	if v.at != Vector2.INF:
		# The rules near me moved it after _off_corners(), or two walls are at its sides: it does not make this step (PT-91, CI
		# run 51885200583: a vehicle that gave way to me at the corner of Lê Văn Tám went 0.1 m into the house there; my probe
		# of 168 rides: 0.28 m).
		var heading := v.held if v.held != Vector2.ZERO else (b.vel.normalized() if b.vel.length_squared() > 0.09 else v.h_now)
		if _goes_through_a_wall(v, pos, heading):
			pos = v.at
			b.pos = pos
			b.vel = Vector2.ZERO
			v.held = v.h_now
	v.at = pos
	v.vel = b.vel
	var edge := v.edge
	var length := routes.length(edge)
	# _on_next() looks only at the last CORNER m of a lane. One that turns round on its place stays on its lane.
	if v.round_s == 0.0 and (s >= length - 1.0 or (s >= length - CORNER and _on_next(v, pos, s))):
		if v.next < 0:
			v.gone = true
			return
		_enter(v, b, v.next, pos, near_player)
	else:
		v.s = s
		var end := s > length - NEAR_JUNCTION
		var brake := near_player or (end and routes.ends_at_junction(edge)) \
				or (s < NEAR_JUNCTION and routes.starts_at_junction(edge))
		var slow := (end and v.turns_next) or (v.turned and s < NEAR_JUNCTION)
		if brake != v.brake or slow != v.slow or s > v.follow_end - FOLLOW_AGAIN:
			v.brake = brake
			v.slow = slow
			v.limit = _max_speed(v)
			b.set_option("rules", _rules(v))
			b.set_option("max_speed", v.limit)
	if v.edge != edge or pos != before:
		frame = routes.frame_at(v.edge, pos, v.s)
	v.y_now = frame[3]
	v.place = frame[2]
	if v.turns_back:
		var turn := v.h_now.angle_to(v.vel) if v.vel.length_squared() > 0.09 else 0.0
		var most := deg_to_rad(BACK_DEG) * TownSim.TICK_MS / 1000.0
		var heading := _turned_back(v, pos, turn, most)
		var turned := heading != v.h_now or turn == 0.0
		v.h_now = heading
		if turned and v.vel.length_squared() > 0.09 and absf(turn) <= most and absf(v.place) <= half:
			v.turns_back = false
			v.limit = _max_speed(v)
			b.set_option("rules", _rules(v))
			b.set_option("max_speed", v.limit)
	elif v.held != Vector2.ZERO:
		v.h_now = v.held
	elif v.vel.length_squared() > 0.09:
		v.h_now = v.vel.normalized()
	_turns_as_a_rider(v, b, frame[1])
	_waits_before_a_knot(v, pos)
	_slows_down(v, b)


## D-0035-05 (PT-90): the box of a vehicle (BODY_SIZE) stays on the road, not
## only its middle: in an alley, the walls of the houses are at the edge of the
## road. A vehicle with a corner of its box off the road goes back by the most
## that a corner is off, with no velocity out of the road, as on the curb. Then
## its velocity can turn 40 degrees in one step, and its back would go into the
## wall: it turns to the new heading only as far as its box stays on the road
## ("held": its heading after this step).
## "way": the direction of the lane there; "side": the distance of the vehicle
## from its line.
func _body_on_road(v: _Vehicle, b: BoidsBoid, pos: Vector2, s: float, half: float, way: Vector2, side: float) -> Vector2:
	v.held = Vector2.ZERO
	var wanted := b.vel.normalized() if b.vel.length_squared() > 0.09 else v.h_now
	if side + _box_across(wanted, way) <= half:
		return pos
	var least := Vector2.INF
	for part: float in BODY_TURNS:
		var heading := wanted.slerp(v.h_now, 1.0 - part)
		var most := Vector2.ZERO
		var points := body_corners(pos, heading)
		# The corner of a block can go into the side of the box.
		points.append((points[0] + points[3]) / 2.0)
		points.append((points[1] + points[2]) / 2.0)
		for point: Vector2 in points:
			# The most points are on the road of its own lane.
			if routes.in_band(v.edge, point, s):
				continue
			var back := routes.road_point(point) - point
			if back.length_squared() > most.length_squared():
				most = back
		if most.length_squared() < least.length_squared():
			least = most
			v.held = heading
		if most == Vector2.ZERO:
			break
	if least == Vector2.ZERO:
		return pos
	# In a turn, the corner of a block is between a vehicle and its next lane.
	# Its box goes around the corner and its velocity stays: with no velocity
	# into the corner, it stood there 72 s (my probe of eight places). It keeps
	# a part of its step (TURN_LEAST): there its box can go over the curb.
	if side > half:
		for part: float in [1.0, 0.5, 0.25]:
			if v.at != Vector2.INF and (pos + least * part - v.at).length() >= (pos - v.at).length() * TURN_LEAST:
				b.pos = pos + least * part
				return b.pos
		return pos
	var across := Vector2(-way.y, way.x)
	least = across * across.dot(least)
	var out := -least.normalized()
	b.vel -= out * maxf(0.0, b.vel.dot(out))
	b.pos = pos + least
	return b.pos


## Plan 0036 (R11): in a turn, the box of a vehicle can go over the curb (_body_on_road()).
## Where a house stands at the corner, the box goes to the side until the wall of the house
## is CORNER_GAP out of it, or it stops before the wall (PT-90, CI run 51568192921: a box
## was 0.2 m in a house). In my probe with twelve times the vehicles of the alleys, 31 of a
## million boxes were in a house before, at most 0.2 m2 of them, and 2 now (0.02 m2).
func _off_corners(v: _Vehicle, b: BoidsBoid, pos: Vector2) -> Vector2:
	var corners := routes.corners_near(pos)
	if corners.is_empty():
		return pos
	var heading := v.held
	if heading == Vector2.ZERO:
		heading = b.vel.normalized() if b.vel.length_squared() > 0.09 else v.h_now
	# The view shows the box between two steps: a large turn in one step puts it into the wall there.
	var turn := v.h_now.angle_to(heading)
	if absf(turn) > CORNER_TURN:
		heading = v.h_now.rotated(clampf(turn, -CORNER_TURN, CORNER_TURN))
		v.held = heading
	var side := Vector2(-heading.y, heading.x)
	for corner in corners:
		var across := (corner - pos).dot(side)
		var along := (corner - pos).dot(heading)
		var deep := BODY_SIZE.x / 2.0 + CORNER_GAP - absf(across)
		var end := BODY_SIZE.z / 2.0 + CORNER_GAP - absf(along)
		if deep <= 0.0 or end <= 0.0:
			continue
		var away := -side if across > 0.0 else side
		if end < deep:
			# A wall in front of it (or behind it).
			deep = end
			away = -heading if along > 0.0 else heading
		pos += away * deep
		b.vel -= away * minf(0.0, b.vel.dot(away))
		b.pos = pos
		v.held = heading
	return pos


## A vehicle that comes to a junction stays on its side of the road, at most OVER_MIDDLE_M over the middle: the vehicles come
## out of the junction on the other side. PT-98 (CI run 51906386784, and my probe of 780 rides through the turn from Quang Trung into
## Nguyễn Trãi, 4 with a touch): a vehicle at the end of Nguyễn Trãi made room for one that cut the corner. It went 2.5 m over the
## middle, and stood there in my way when I turned in. "place" is its place across its lane, + to the right.
func _on_my_side(v: _Vehicle, b: BoidsBoid, pos: Vector2, place: float, half: float, way: Vector2) -> Vector2:
	var least := minf(-half - OVER_MIDDLE_M, v.place)
	if place >= least:
		return pos
	var right := Vector2(-way.y, way.x)
	b.vel += right * maxf(0.0, -b.vel.dot(right))
	b.pos = pos + right * (least - place)
	return b.pos


## True when a step to this place and heading goes into a wall that the vehicle is not in now. The view shows the box between the two
## steps too: a step round the corner of a wall went 0.06 m through it. The middle of the step alone is not enough: at two thirds of a
## step of 1.6 m with a turn of 30 degrees, the front of a scooter was 0.15 m in a house (Test 52442716869, 2026-12-29).
func _goes_through_a_wall(v: _Vehicle, pos: Vector2, heading: Vector2) -> bool:
	if routes.corners_near(pos).is_empty() and routes.corners_near(v.at).is_empty():
		return false
	for part: float in WALL_PARTS:
		var there := v.h_now.slerp(heading, part) if v.h_now.dot(heading) > -0.99 else heading
		if _in_wall(v.at.lerp(pos, part), there):
			return not _in_wall(v.at, v.h_now)
	return false


## True when a wall of a house (TrafficRoutes.corners_near()) is in the box of a vehicle.
func _in_wall(pos: Vector2, heading: Vector2) -> bool:
	var side := Vector2(-heading.y, heading.x)
	for corner in routes.corners_near(pos):
		if absf((corner - pos).dot(side)) < BODY_SIZE.x / 2.0 and absf((corner - pos).dot(heading)) < BODY_SIZE.z / 2.0:
			return true
	return false


## PT-92 (CI of plan 0033, 2026-12-14): a vehicle that a curb holds almost
## still (slower than CURB_STAND after the curb) out of the half of the road of
## its lane (more than OFF_LANE m past it) goes along the curb toward the
## nearest point of its lane, at the speed of its step ("wanted": before the
## curb took the speed into the curb). A vehicle of Lê Lợi went through the
## junction of Ba Cu 6 m to the left of its lane, on the asphalt of Ba Cu. On
## its next lane the north curb of Ba Cu held it: the point that it follows
## was across the corner of the block between the two roads, and the curb took
## it away from its lane to a place where that point was straight across the
## curb. There it stood 19.1 s (my probe: the curb took it from (16.7, -484.0)
## to (9.2, -479.3); test_traffic.gd). A vehicle that goes along a curb faster
## than CURB_STAND does not change: in a turn on Trần Hưng Đạo a vehicle went
## along the curb at 3 m/s 1.3 m past the half of its lane, away from the
## nearest point of its lane, and a first form of this rule turned it back.
## When the curb goes along the lane, its lane is not along the curb, and
## nothing changes. When the way along the curb comes near me (NEAR_PLAYER),
## this rule does not act: the rules of my band and of my body keep the vehicle
## out of my way.
## D-0035-05 (the 12 m of Ba Cu): the curb of Ba Cu now comes to Lê Lợi 0.7 m
## from the band of its lane. A vehicle stood 4.7 s there: its lane was
## straight across the curb. Such a vehicle looks along the curb to each side
## (CURB_CORNER_STEPS steps of CURB_CORNER_M) for the first place from which it
## can go 1 m to its lane on the road, and goes there.
func _along_curb_to_lane(v: _Vehicle, b: BoidsBoid, pos: Vector2, s: float, out: Vector2, wanted: float) -> void:
	var off := absf(routes.side_at(v.edge, pos, s)) - routes.half_of(v.edge)
	if b.vel.length() >= CURB_STAND or off <= 0.0:
		return
	var to_lane := (routes.point_at(v.edge, s) - pos).normalized()
	var along := Vector2(-out.y, out.x)
	var toward := along.dot(to_lane)
	if off > OFF_LANE and absf(toward) >= CURB_TO_LANE:
		b.vel = along * signf(toward) * wanted
		return
	for n in range(1, CURB_CORNER_STEPS + 1):
		for way: float in [1.0, -1.0]:
			var at := pos + along * way * n * CURB_CORNER_M
			if routes.road_point(at).distance_to(at) < CURB_CORNER_M / 2.0 and routes.road_point(at + to_lane) == at + to_lane:
				b.vel = along * way * maxf(wanted, CURB_STAND)
				return


## True when a vehicle that goes on along its velocity comes into my band.
func _comes_near_me(pos: Vector2, vel: Vector2) -> bool:
	var to := _step_player - pos
	return to.dot(vel) > 0.0 and absf(to.cross(vel.normalized())) < VEHICLE_RADIUS + _step_radius + PASS_GAP


## D9, PT-91: a vehicle beside me, or in front of me with its back less than
## _clear_past() past my front, does not come into my band (the two bodies and
## PASS_GAP across its lane) from its side. When its step
## takes it into the band, it goes back to the edge of the band, with no
## velocity into the band, as on the curb. The rules of boids can take a
## vehicle across my line in front of me (dodge, a line on my other side): in
## my test of 40 rides on Ba Cu at 17:00, a vehicle went 28° to the left
## across my line 2.7 m in front of my scooter, and I rode into it. A vehicle
## that is in the band (I came to it) is not moved out of it, but it does not
## come nearer to my line from its side. D-0035-01 (my probe of 500 rides of
## PT-91): my way went 0.1 m into the band of a vehicle 1 m in front of me.
## Then the rule did not hold it, and the dodge from a vehicle on its other
## side took it 1.1 m to my line in 1 s. The rule also holds a vehicle in
## front of me whose lane comes toward me (_comes_toward_me()), from where I
## see it (NEAR_PLAYER). In the band it does not go across my line, but from
## my line (ON_MY_LINE) it goes to the side of its line to go around me. CI
## run 50698328995 (report 0035): against the stream on Ba Cu, the box of a
## vehicle in front of me went across my line, and I rode into it (-0.57 m).
## D-0035-05 (the half of Ba Cu is 6 m wide, my probes of 1 000 rides): a
## vehicle in the band 15 m in front of me turned to the left at the end of
## Ba Cu, across my line. The rule held it at my line, it lost its speed there,
## and I rode into it. Such a vehicle now turns across my line when it is out
## of the band before I come ("cuts", CUT_ACCEL); else it goes out of the band
## on its side, and I pass it. Two vehicles side by side that came toward me
## went to the same line at my side, and the second kept the first in the band
## until I was at it. A vehicle in the band that comes toward me now goes out
## of the band before I come to it (LEAVE_S, LEAVE_SPEED).
## The result: its place.
func _out_of_my_band(v: _Vehicle, b: BoidsBoid, pos: Vector2, s: float) -> Vector2:
	var frame := _band_frame(v, pos, s)
	var edge: int = frame[0]
	var s_v: float = frame[1]
	var s_on := clampf(s_v, 0.0, routes.length(edge))
	var s_me := _along_past_ends(edge, _step_player, routes.along_near(edge, _step_player, s_on, NEAR_PLAYER + STEP_REACH))
	var past := (s_v - VEHICLE_REACH) - (s_me + _step_reach)
	var coming := _comes_toward_me(edge, s_on, pos, _step_player, _step_vel, _step_forward if _step_riding else Vector2.ZERO)
	# Around a parked car it goes on: out of my band there is only the car.
	if (s_v + VEHICLE_REACH < s_me - _step_reach and not coming) or past >= _clear_past(v, _step_vel) or (v.goes_round and not coming):
		v.cuts = false
		return pos
	var side := routes.side_at(edge, _step_player, s_me)
	var band := VEHICLE_RADIUS + _step_radius + PASS_GAP
	var was := (v.place if edge == v.edge else routes.side_at(edge, v.at, s_on)) - side
	var now := routes.side_at(edge, pos, s_on) - side
	var in_band := absf(was) < band - IN_BAND
	if not in_band or signf(now) != signf(was):
		v.cuts = false
	var d := routes.tangent_at(edge, s_on)
	var out := Vector2(-d.y, d.x) * signf(was)
	var blocked := not (signf(now) == signf(was) and absf(now) >= (absf(was) if in_band else band)) \
			and not (in_band and signf(now) != signf(was) and (not coming or absf(was) <= ON_MY_LINE))
	var same_side := signf(now) == signf(was)
	if in_band and absf(was) > ON_MY_LINE and not v.cuts and (coming or (blocked and v.slow and same_side)):
		var time := _time_to_me(pos, b.vel)
		if not coming and time - CUT_S / 2.0 > sqrt(2.0 * (absf(was) + band + VEHICLE_REACH) / CUT_ACCEL):
			v.cuts = true
		elif time > 0.0:
			# From its place after this step: the rule holds a vehicle whose
			# step takes it across my line at its place before the step.
			var place := absf(now) if same_side else absf(was)
			var side_speed := minf((band - place) / maxf(time - LEAVE_S, TICK), LEAVE_SPEED)
			b.vel += out * maxf(0.0, side_speed - b.vel.dot(out))
	if v.cuts or not blocked:
		return pos
	b.pos = pos + out * ((absf(was) if in_band else band) - now * signf(was))
	b.vel += out * maxf(0.0, -b.vel.dot(out))
	return b.pos


## D-0035-05 (my probes of 960 rides on the 12 m of Ba Cu): the box of a vehicle
## in front of me, at the side of the path of my body, does not turn into that
## path. The velocity of a vehicle at rest or at a low speed can turn 80
## degrees in one step, and its heading is along its velocity. A vehicle that
## stood 2 m in front of me went to its side at 3 m/s, with its box across my
## way; a vehicle that waited 1.2 m to the side of my line turned from 31 to 57
## degrees when I was at it; a vehicle that turned into Ba Cu 4 m in front of
## me turned out again. I rode into the three boxes. Such a vehicle goes to its
## side with the most of the turn that keeps its box TURN_GAP from the path, or
## as far from it as before the step ("held"). Plan 0032, Q9 (my probe of 360
## rides on the new line of Ba Cu): a vehicle that waited at the side of my way
## with its box at an angle came 0.13 m nearer with the same angle, and I touched
## it (-0.01 m). Its step now stops at the same gap. My way is not straight
## there: it bends after Trần Hưng Đạo, and a gap of 0.1 m was too small
## (TURN_GAP). A vehicle that goes across my way does not stop there
## (_goes_along()): in my first form of this rule, vehicles on Lý Thường Kiệt
## stopped at my way with the time to pass in front of me, and I touched 7 of
## them. The result: its place.
func _turn_beside_my_way(v: _Vehicle, b: BoidsBoid, pos: Vector2, s: float) -> Vector2:
	var speed := _step_vel.length()
	var way := _step_vel / speed if speed >= GIVE_WAY_SPEED else (_step_forward if _step_riding else Vector2.ZERO)
	if way == Vector2.ZERO:
		return pos
	var rel := pos - _step_player
	var ahead := rel.dot(way)
	var closing := maxf(speed - b.vel.dot(way), GIVE_WAY_SPEED)
	if ahead < -(_step_reach + VEHICLE_REACH) or ahead - _step_reach - VEHICLE_REACH > closing * TURN_S:
		return pos
	var radius := Player.RIDE_RADIUS if _step_riding else Player.RADIUS
	var across := absf(rel.cross(way)) - radius
	var wanted := v.held if v.held != Vector2.ZERO else (b.vel.normalized() if b.vel.length_squared() > 0.09 else v.h_now)
	var before := across - _box_across(v.h_now, way)
	if v.at != Vector2.INF and not v.cuts:
		# Its step takes its box, at its angle, nearer to the path: it goes back.
		var gap_at := absf((v.at - _step_player).cross(way)) - radius - _box_across(v.h_now, way)
		var keep := minf(gap_at, TURN_GAP)
		if gap_at >= 0.0 and before < keep and signf(rel.cross(way)) == signf((v.at - _step_player).cross(way)) \
				and _goes_along(v, pos, s, way):
			var out := Vector2(way.y, -way.x) * signf(rel.cross(way))
			pos += out * (keep - before)
			b.pos = pos
			b.vel += out * maxf(0.0, -b.vel.dot(out))
			across += keep - before
			before = keep
	if before < 0.0 or across - _box_across(wanted, way) >= minf(before, TURN_GAP):
		return pos
	v.held = v.h_now
	for part: float in BODY_TURNS:
		var heading := v.h_now.slerp(wanted, part)
		if across - _box_across(heading, way) >= minf(before, TURN_GAP):
			v.held = heading
			return pos
	return pos


## True when the lane of the rule of my band (_band_frame()) goes along my way
## (at most ALONG_DEG from it, in the one direction or the other). A vehicle
## that goes across my way gives way to me, or goes on (_give_way()).
func _goes_along(v: _Vehicle, pos: Vector2, s: float, way: Vector2) -> bool:
	var frame := _band_frame(v, pos, s)
	var edge: int = frame[0]
	return absf(routes.tangent_at(edge, clampf(frame[1], 0.0, routes.length(edge))).dot(way)) > cos(deg_to_rad(ALONG_DEG))


## How far the box of a vehicle along a heading goes to each side of its
## middle, across a way (m).
static func _box_across(heading: Vector2, way: Vector2) -> float:
	return BODY_SIZE.x / 2.0 * absf(heading.dot(way)) + VEHICLE_REACH * absf(heading.cross(way))


## The time (s) until my body comes to the box of a vehicle at "pos" with the
## velocity "vel", along my way, or INF when I do not come nearer to it. A
## vehicle that turns out of my way does not go away from me: only its
## velocity toward me counts.
func _time_to_me(pos: Vector2, vel: Vector2) -> float:
	var speed := _step_vel.length()
	if speed < GIVE_WAY_SPEED:
		return INF
	var f := _step_vel / speed
	return maxf((pos - _step_player).dot(f) - VEHICLE_REACH - _step_reach, 0.0) / (speed + maxf(-vel.dot(f), 0.0))


## PT-91: true when the vehicle at "pos" ("s" along its lane "edge") is in
## front of me ("me", with my velocity "mine") and its lane comes toward me
## (at most ALONG_DEG from the direction against my way). My way is the
## direction of my velocity when I move at GIVE_WAY_SPEED or more; else the
## forward of my scooter ("forward"; Vector2.ZERO: no way). In my probes of
## PT-91, a vehicle went across my line 2 m in front of me while I stood on my
## scooter, and I rode into it when I started.
func _comes_toward_me(edge: int, s: float, pos: Vector2, me: Vector2, mine: Vector2, forward := Vector2.ZERO) -> bool:
	var speed := mine.length()
	var f := mine / speed if speed >= GIVE_WAY_SPEED else forward
	if f == Vector2.ZERO:
		return false
	return (pos - me).dot(f) > 0.0 and routes.tangent_at(edge, s).dot(f) < -cos(deg_to_rad(ALONG_DEG))


## PT-91: the lane of the rule of my band, and the place of the vehicle along
## it (m; before its start and past its end, along the tangents of its ends):
## [lane, place]. A vehicle goes onto its next lane 1 m before the end of its
## lane, and in a junction the start of the next lane can be 8 m farther.
## Until the vehicle comes to that start, while I move, the rule looks along
## the one of the two lanes (the lane before, past its end, or its lane) that
## goes more along my way. PT-91 (my runs of 2026-12-11): a vehicle in front of
## me on Ba Cu went onto its lane of Trần Hưng Đạo (77° to Ba Cu, 7.8 m before
## its start). Across that lane is almost along Ba Cu, so the rule did not keep
## the vehicle out of my line. It went across my line at 1 m/s, and I rode into
## it at 25 km/h.
## Plan 0032, Q9 (the new line of Ba Cu, my probe of 180 rides): the lanes of a
## side street start in the middle of Ba Cu, so a vehicle that turned to the
## right went onto its next lane 5 m past the start of that lane, still at the
## side of my line. The rule looked along the side street, other vehicles
## pushed the vehicle across my line, and I rode into it (-0.29 m). The rule now
## looks along the lane before also while the vehicle is in the half of the road
## of that lane.
func _band_frame(v: _Vehicle, pos: Vector2, s: float) -> Array:
	if v.prev < 0 or v.at == Vector2.INF or _step_vel.length() <= 1.0:
		return [v.edge, _along_past_ends(v.edge, pos, s)]
	var length := routes.length(v.prev)
	var on_prev := s < NEAR_JUNCTION and absf(routes.side_at(v.prev, pos, length)) <= routes.half_of(v.prev)
	if on_prev or _along_past_ends(v.edge, pos, s) < 0.0:
		var f := _step_vel.normalized()
		if absf(routes.tangent_at(v.prev, length).dot(f)) > absf(routes.tangent_at(v.edge, 0.0).dot(f)):
			return [v.prev, _along_past_ends(v.prev, pos, routes.along_near(v.prev, pos, length, STEP_REACH))]
	return [v.edge, _along_past_ends(v.edge, pos, s)]


## The place of "pos" along the lane (m), from its place "s" on the lane
## (along_near()): before the start of the lane, or past its end, along the
## tangent of that end.
func _along_past_ends(edge: int, pos: Vector2, s: float) -> float:
	var length := routes.length(edge)
	if s <= 0.01:
		return s + minf((pos - routes.point_at(edge, 0.0)).dot(routes.tangent_at(edge, 0.0)), 0.0)
	if s >= length - 0.01:
		return s + maxf((pos - routes.point_at(edge, length)).dot(routes.tangent_at(edge, length)), 0.0)
	return s


## PT-91: near me, the box of a vehicle (BODY_SIZE along its heading) keeps
## in each direction the gap from my body (the capsule of my scooter, or my
## body on foot) that it has at the edge of my band (_out_of_my_band():
## across its lane only), less BODY_GAP_MARGIN. When its step takes its box
## nearer to me than that and nearer than before the step, it keeps its
## heading, brakes along it, and goes back to that gap (or to its gap before
## the step), as on the curb. A vehicle that I come to does not move. The
## rules see my body as a circle (RIDING_REACH is longer), and they see me
## along the lanes. CI on af1f3c32: I stopped my scooter on Ba Cu 5 m after
## the junction of Lý Thường Kiệt. A vehicle that turned into Ba Cu there
## still turned when it came to me, and the end of its box went 0.01 m into
## my scooter. In my test of 72 such stops, 19 had a touch, to 0.47 m. With a
## gap of 0.15 m, a vehicle that stopped at that gap with its box at an angle
## to my lane was still a touch in the check of PT-91 (it puts the box of a
## vehicle at rest along +Z). The result: its place.
func _off_my_body(v: _Vehicle, b: BoidsBoid, pos: Vector2, way: Vector2) -> Vector2:
	var near := VEHICLE_REACH + RIDING_REACH + 1.0
	var me := _step_from + _step_vel * _step_ahead_s
	if pos.distance_squared_to(me) > near * near:
		v.at_me = 0.0
		return pos
	if v.turns_back and v.at != Vector2.INF and (v.at - me).dot(way) > 0.0:
		# It turns around beside me: its rider pushes it back along the road until its
		# box has room to turn. The rules of the boid keep it at its place there.
		b.vel = way * BACK_SPEED
		b.pos = v.at + b.vel * TownSim.TICK_MS / 1000.0
		v.held = v.h_now
		return b.pos
	var body := _my_body()
	var reach := body.x
	var radius := body.y
	var keep := _gap_to_keep(radius)
	var along := _step_forward
	if _step_trusts:
		# The rider knows my way, and it keeps off my place now and my next place. When I stop, the riders do not trust me any more.
		reach = _step_from.distance_to(me) / 2.0
		along = (me - _step_from).normalized()
		me = (_step_from + me) / 2.0
	elif not _step_riding:
		# On foot I can stop, start, or turn at once: it keeps off each place where I can be in the next picture. At 60 pictures in
		# a second that is 0.14 m more, and at 3 pictures 0.46 m (PT-109, 2026-12-26: I stopped, and a scooter came 0.02 m into me,
		# because it kept off the place 0.4 m farther. 2026-12-27: I went back, and one that passed beside me was 0.43 m in me).
		me = _step_from
		keep += maxf(Player.WALK_SPEED, _step_vel.length()) * _step_ahead_s
	var heading := v.held if v.held != Vector2.ZERO else (b.vel.normalized() if b.vel.length_squared() > 0.09 else v.h_now)
	var now := float(gap_to_box(pos, heading, me, along, reach, radius)[0])
	if now >= keep:
		return pos
	var before := float(gap_to_box(v.at, v.h_now, me, along, reach, radius)[0]) if v.at != Vector2.INF else INF
	if now >= before:
		return pos
	keep = minf(keep, before)
	# It does not turn near my body: it brakes along its heading of the last
	# step. A velocity to the side turned its box at once, and the end of the
	# box went into my scooter (the view shows the place between two steps).
	b.vel = v.h_now * maxf(b.vel.dot(v.h_now), 0.0)
	v.held = v.h_now
	for i in 3:
		var least := gap_to_box(pos, v.h_now, me, along, reach, radius)
		if float(least[0]) >= keep - 0.001:
			break
		var away: Vector2 = least[1]
		if away == Vector2.ZERO:
			away = (pos - me).normalized() if pos != me else -v.h_now
		pos += away * (keep - float(least[0]))
		if b.vel.dot(away) < 0.0:
			# While I walk over, a scooter that goes past close before me loses only the part of its speed toward me. Before, it stood
			# at once on my way, and I walked into it (test_traffic, 2026-12-28: from 25 km/h to 0 in one step).
			b.vel = b.vel * (1.0 - pow(v.h_now.dot(away), 2.0)) if _step_trusts else Vector2.ZERO
	b.pos = pos
	v.at_me = v.at_me + sim.step_dt if _step_vel.length_squared() < 1.0 and pos.distance_to(v.at) < AT_ME_MS * sim.step_dt else 0.0
	return pos


## Plan 0038, R3: on foot, a vehicle does not go through the line from my place now to my next place. When I walk to a vehicle, I come
## nearer than its gap, and then _off_my_body() lets it pass at each place that is not nearer to my place now: a scooter went past
## in front of me, and I walked 0.07 m into it (PT-109, 2026-12-27). It stands until I am past.
func _off_my_step(v: _Vehicle, b: BoidsBoid, pos: Vector2) -> Vector2:
	if _step_riding or v.turns_back or v.at == Vector2.INF or pos == v.at:
		return pos
	var step := _step_vel * _step_ahead_s
	var near := VEHICLE_REACH + 2.0
	if pos.distance_squared_to(_step_from + step / 2.0) > near * near:
		return pos
	var heading := v.held if v.held != Vector2.ZERO else (b.vel.normalized() if b.vel.length_squared() > 0.09 else v.h_now)
	var gap := func(at: Vector2, h: Vector2) -> float:
		return gap_to_box(at, h, _step_from + step / 2.0, step.normalized(), step.length() / 2.0, Player.RADIUS)[0]
	var now: float = gap.call(pos, heading)
	if now >= _gap_to_keep(Player.RADIUS) - 0.001 or now >= float(gap.call(v.at, v.h_now)) - 0.001:
		return pos
	b.vel = Vector2.ZERO
	b.pos = v.at
	v.held = v.h_now
	return v.at


## I am past a scooter that waits behind a parked car when my back is so far before its front (m).
const PAST_ME_M := 1.0

## A scooter before me that goes around a parked car comes into my way only when its back is more than CUT_IN_M before my front,
## and CUT_IN_S of the difference of our speeds when it is slower than me. The game shows it at its place one step before.
const CUT_IN_M := 2.0
const CUT_IN_S := 3.0

## The speed to the side of a two-wheeler that goes around a thing that stands (m/s; at most, and as a part of its speed), its
## acceleration (m/s²), and the mean that the rider reckons with. Slower than WIDE_TURN_MS, the near steering turns it.
const WIDE_SIDE_MOST := 1.3
const WIDE_SIDE_PART := 0.17
const WIDE_SIDE_ACCEL := 3.0
const WIDE_SIDE_MS := 0.8
const WIDE_TURN_MS := 2.0

## Its speed past a thing with a small gap (m/s).
const PAST_NEAR_MS := 2.5


## Plan 0037, R15: a two-wheeler goes around the wide vehicles that are slower, or that come
## toward it. Each of them closes a part of the road across the lane. The two-wheeler takes the
## open line that is the nearest to its place: on its own half of the road, else on the other half when
## nothing comes there. With no open line it stays behind the nearest one. "way" is the direction of the
## lane at the vehicle, and "place" its distance to the right of the line of the lane.
## While it goes past me, on its line beside me (pass_line), my side of that line is closed too: with no open line before a parked
## car, it stays behind the car until I am past. PT-91, 2026-12-27, day 7 of the traffic: a scooter went past me on the right, came to
## a parked car 5 m ahead, went across in front of me, and I rode into its back.
func _round_wide(v: _Vehicle, b: BoidsBoid, pos: Vector2, s: float, half: float, way: Vector2, place: float) -> void:
	var own := clampf(v.spread * half, -half + CURB_CORNER_M, half - CURB_CORNER_M)
	var far := maxf(WIDE_LOOK + v.speed * WIDE_LOOK_S, WIDE_ROW_M)
	var room := BODY_SIZE.x / 2.0 + WIDE_GAP
	# The gap to a taxi that stands, when its rider waits behind it.
	var stay := INF
	# [gap, from, to, its speed along the lane, the end of it] each.
	var some: Array = []
	var row: Array = []
	var nearest := INF
	for w in _wide_near(v) + _across_near(v):
		var to := w.at - pos
		var reach_most := far + w.reach
		if w.at == Vector2.INF or to.length_squared() > reach_most * reach_most:
			continue
		var dir := way
		var ahead := to.dot(way)
		var side := place + to.dot(Vector2(-way.y, way.x))
		var s_at := routes.along_near(v.edge, w.at, s, reach_most)
		if s_at > 0.5 and s_at < routes.length(v.edge) - 0.5:
			dir = routes.tangent_at(v.edge, s_at)
			ahead = s_at - s
			side = routes.side_at(v.edge, w.at, s_at)
		var cos_a := absf(w.h_now.dot(dir))
		var sin_a := absf(w.h_now.cross(dir))
		var across := w.size.x / 2.0 * cos_a + w.size.z / 2.0 * sin_a
		var reach := w.size.x / 2.0 * sin_a + w.size.z / 2.0 * cos_a
		if ahead < -(reach + VEHICLE_REACH):
			continue
		var gap := ahead - reach - VEHICLE_REACH
		var its := w.vel.dot(dir)
		# A thing that stands: the rider looks for the line around it from far, and does not stop behind it.
		if gap > WIDE_BEHIND and gap > (v.speed - its) * WIDE_LOOK_S and (w.vel.length_squared() > 0.01 or gap > WIDE_LOOK):
			row.append([gap, side - across - room, side + across + room, its, ahead + reach])
			continue
		some.append([gap, side - across - room, side + across + room, its, ahead + reach])
		nearest = minf(nearest, gap)
		if w.wide != null and w.wide.halted and gap > 0.0 and own > side - across - room and own < side + across + room and _stays_behind(v, w):
			stay = minf(stay, minf(gap, _row_behind(v, w, way) + SIDE_STAY_M))
	# Plan 0038, R2: a person who crosses closes the part of the road where the person will be: the rider goes behind.
	var slower := INF
	for person: Array in _step_people:
		var to: Vector2 = (person[0] as Vector2) - pos
		if to.length_squared() > far * far * 1.7:
			continue
		var s_at := routes.along_near(v.edge, person[0], s, far * 1.3)
		var on_lane := s_at > 0.5 and s_at < routes.length(v.edge) - 0.5
		var dir := routes.tangent_at(v.edge, s_at) if on_lane else way
		var right := Vector2(-dir.y, dir.x)
		var ahead := s_at - s if on_lane else to.dot(way)
		var side := routes.side_at(v.edge, person[0], s_at) if on_lane else place + to.dot(right)
		if ahead < -(VEHICLE_REACH + Crossing.HALF):
			continue
		var gap := ahead - VEHICLE_REACH - Crossing.HALF - v.speed * maxf(sim.step_dt - EASY_STEP_S, 0.0)
		var its: Vector2 = person[1]
		var closing := v.vel.dot(dir) - its.dot(dir)
		if gap > maxf(closing, v.speed * Crossing.SLOW) * PERSON_LOOK_S:
			continue
		if gap < closing * closing / (2.0 * BRAKING) + closing * PAST_LOOK_S \
				and Crossing.is_past_before(side - place, its.dot(right), gap, closing, BODY_SIZE.z, BODY_SIZE.x / 2.0):
			continue
		var closed := Crossing.band(side, its.dot(right), gap, maxf(closing, SLOW_CLOSING), BODY_SIZE.z, BODY_SIZE.x / 2.0)
		# The way in front of the person is for a rider who is there already: the others go behind.
		var across := its.dot(right)
		if across > WALKS_ACROSS and place < closed.y:
			closed.y = INF
		elif across < -WALKS_ACROSS and place > closed.x:
			closed.x = -INF
		some.append([gap, closed.x, closed.y, its.dot(dir), -INF, across, side])
		nearest = minf(nearest, gap)
		if own > closed.x and own < closed.y:
			slower = maxf(v.speed * Crossing.SLOW, Crossing.SLOW_LEAST)
	var line := INF
	var most := INF
	v.goes_round = false
	if not some.is_empty():
		var edge_line := half - CURB_CORNER_M
		# In the way of a person now, also when the own line is open: slower, so that the person is past the line when the rider
		# comes, and so that the rider has the time to turn to it.
		for x: Array in some:
			if x.size() > 5 and place > float(x[1]) and place < float(x[2]) and float(x[0]) > -VEHICLE_REACH:
				var across: float = x[5]
				# A person who walks toward the rider makes the room smaller while the rider brakes.
				var room_m := maxf(float(x[0]) - PERSON_STOP_M - maxf(-float(x[3]), 0.0) * v.speed / BRAKING, 0.0)
				var to_line := own
				if own > float(x[1]) and own < float(x[2]):
					to_line = clampf(float(x[2]) if across < 0.0 else float(x[1]), -edge_line, edge_line)
				var time := absf(to_line - place) / TURN_OUT_SPEED + TURN_OUT_S
				if absf(across) > WALKS_ACROSS:
					time = maxf(time, (signf(across) * (to_line - float(x[6])) + Crossing.HALF + Crossing.BEHIND + BODY_SIZE.x / 2.0) / absf(across))
				most = minf(most, maxf(float(x[3]), 0.0) + room_m / time)
		var closed: Array = some.filter(func(x: Array) -> bool: return x[0] < maxf(nearest, 0.0) + WIDE_LOOK)
		# The ones that stand before those: a rider does not go into a gap that ends behind the next one.
		row.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for x: Array in row:
			if closed.any(func(y: Array) -> bool: return float(y[3]) < 1.0 and float(x[0]) < float(y[4]) + WIDE_LOOK):
				closed.append(x)
		var beside := _step_player != Vector2.INF and _step_vel.length_squared() > 1.0 and pos.distance_squared_to(_step_player) < far * far \
				and (v.pass_line != INF or absf(_step_vel.normalized().dot(way)) > 0.7)
		var coming := _step_vel.dot(way) < 0.0
		if beside:
			var me := (_step_player - pos).dot(way)
			beside = me > -(VEHICLE_REACH + RIDING_REACH) if coming else me < VEHICLE_REACH + RIDING_REACH + PAST_ME_M \
					and -me < VEHICLE_REACH + RIDING_REACH + CUT_IN_M + v.vel.length() * sim.step_dt \
					+ maxf(_step_vel.dot(way) - v.vel.dot(way), 0.0) * CUT_IN_S
		# One that is in my way already goes on around the car: when it stopped there, I rode into it (my probe, 2026-12-27: 14 of
		# 120 rides). One that comes toward me keeps its line beside me: with the line around the car alone, it went past me with a gap
		# of 0.02 m (PT-91, 2026-12-27, day 1).
		if beside and not coming and absf((_step_player - pos).dot(Vector2(-way.y, way.x))) < VEHICLE_RADIUS + RIDING_RADIUS:
			beside = false
		if beside:
			var my_side := place + (_step_player - pos).dot(Vector2(-way.y, way.x))
			own = v.pass_line if v.pass_line != INF else my_side + signf(place - my_side) * (VEHICLE_RADIUS + _step_radius + PASS_GAP)
		# When I stand there, I close a part of the road too (PT-91, 2026-12-27, day 1 of the traffic: a car and I stood nose to nose,
		# and the line of a scooter around the car went through my place: it and I waited 60 s).
		if _step_player != Vector2.INF and _step_vel.length_squared() <= 1.0:
			var before := (_step_player - pos).dot(way)
			var mine := place + (_step_player - pos).dot(Vector2(-way.y, way.x))
			var from_me := VEHICLE_RADIUS + _step_radius + PASS_GAP
			if before > -(VEHICLE_REACH + _step_reach) and before < maxf(nearest, 0.0) + WIDE_LOOK and absf(mine) < half + from_me:
				closed.append([before - VEHICLE_REACH - _step_reach, mine - from_me, mine + from_me, 0.0, before + _step_reach])
		var crossed := closed.filter(func(x: Array) -> bool: return own > x[1] and own < x[2])
		if not crossed.is_empty():
			if stay != INF:
				most = minf(most, sqrt(2.0 * BRAKING * maxf(stay - SIDE_STAY_M, 0.0)))
			elif beside:
				var right_of_me := place + (_step_player - pos).dot(Vector2(-way.y, way.x)) < own
				line = _open_line(closed, place, own, own if right_of_me else -edge_line, edge_line if right_of_me else own)
			else:
				line = _open_line(closed, place, own, -edge_line, edge_line)
			if line == INF and stay == INF and not beside and not routes.is_oneway(v.edge):
				line = _open_line(closed, place, own, -half - edge_line, edge_line)
				if line != INF and not _other_half_free(v, pos, way, maxf(nearest, 0.0) + 8.0 + v.speed * WIDE_FREE_S, line - place):
					line = INF
			v.goes_round = line != INF and not beside and not coming
			for x: Array in closed:
				if x.size() > 5 and line != INF:
					continue
				# Behind it, until the way beside it is open: slower, so that it can turn out before it.
				if place > float(x[1]) + WIDE_GAP * 0.6 and place < float(x[2]) - WIDE_GAP * 0.6 and float(x[0]) > -VEHICLE_REACH:
					var its := maxf(float(x[3]), 0.0)
					# With its box just free of the other box it goes past, not at the speed of a walker.
					var creep := 0.0 if line == INF else (0.9 if place > float(x[1]) + WIDE_GAP * 0.9 else PAST_NEAR_MS)
					var its_most := sqrt(its * its + 2.0 * BRAKING * maxf(float(x[0]) - WIDE_BEHIND, 0.0)) + creep
					if line != INF and line < place and its < 1.0:
						# It goes to its left beside a thing that stands, in the time until it is there: with no brake when the time is
						# enough. Before, each scooter braked to 0.9 m/s behind a parked car, 0.15 m from its open line, in my way.
						its_most = maxf(its_most, maxf(float(x[0]), 0.0) / ((place - float(x[1]) - WIDE_GAP * 0.6) / WIDE_SIDE_MS + 0.1))
					most = minf(most, its_most)
			if line == INF:
				line = own
			elif v.vel.length() > WIDE_TURN_MS and nearest > -VEHICLE_REACH:
				# To that line at once, as a rider does: the rule of its line alone was slow, and it braked behind the parked car.
				var right := Vector2(-way.y, way.x)
				var most_side := minf(WIDE_SIDE_MOST, v.vel.length() * WIDE_SIDE_PART)
				var side_ms := clampf((line - place) * 1.5, -most_side, most_side)
				var now_ms := b.vel.dot(right)
				if absf(line - place) > 0.1 and now_ms * signf(side_ms) < absf(side_ms):
					b.vel += right * clampf(side_ms - now_ms, -WIDE_SIDE_ACCEL * sim.step_dt, WIDE_SIDE_ACCEL * sim.step_dt)
	most = minf(most, slower)
	var changes := (line == INF) != (v.wide_line == INF) or (line != INF and absf(line - v.wide_line) > PASS_LINE_STEP)
	if changes:
		v.wide_line = line
	if changes or absf(minf(most, 99.0) - minf(v.wide_speed, 99.0)) > 0.2 or (most == 0.0) != (v.wide_speed == 0.0):
		v.wide_speed = most
		v.limit = _max_speed(v)
		b.set_option("rules", _rules(v))
		b.set_option("max_speed", v.limit)


## The open line between two limits that is the nearest to a place, and then to the own line, or INF: no
## line of "closed" ([gap, from, to, speed] each) is over it.
static func _open_line(closed: Array, place: float, own: float, least: float, most: float) -> float:
	var best := INF
	var out := INF
	var looks: Array[float] = [own, least, most]
	for x: Array in closed:
		looks.append(float(x[1]))
		looks.append(float(x[2]))
	for line in looks:
		if line < least - 0.001 or line > most + 0.001:
			continue
		var open := true
		for x: Array in closed:
			if line > float(x[1]) + 0.001 and line < float(x[2]) - 0.001:
				open = false
				break
		var cost := absf(line - place) + 0.3 * absf(line - own)
		if open and cost < best:
			best = cost
			out = line
	return out


## True when a rider must stay on its own half of the road. Not in a hẻm: it has no halves. Not near a person who crosses, and not near me
## (_step_room_m): the rider can go over the middle to make room (the unit tests of the rides on Ba Cu, of the crossing, and of the hẻm).
## Not near a junction (HALF_JUNCTION_M): there it must be able to go round one that stands. PT-92, 100 runs without pictures, 2026-12-31:
## 30 of 99 runs fail with the rule everywhere, 21 of 99 with no rule, and 16 of 99 with this one.
func _keeps_its_half(v: _Vehicle, pos: Vector2, way: Vector2, place: float, half: float) -> bool:
	if v.wide != null or v.place == INF or routes.is_oneway(v.edge) or routes.is_hem(v.edge):
		return false
	if _step_player != Vector2.INF and pos.distance_squared_to(_step_player) < _step_room_m * _step_room_m:
		return false
	if (routes.ends_at_junction(v.edge) and v.s > routes.length(v.edge) - HALF_JUNCTION_M) \
			or (routes.starts_at_junction(v.edge) and v.s < HALF_JUNCTION_M):
		return false
	for person: Array in _step_people:
		if pos.distance_squared_to(person[0]) < PERSON_ROOM_M * PERSON_ROOM_M:
			return false
	return not _half_is_free(v, pos, way, place, half)


## True when nobody who faces the rider is on the other half of the road near it: nobody comes there, and nobody stands there. PT-108,
## 2026-12-31 (day 878): the riders of the two directions went around the cars in front of them on the half of the others, until two
## groups stood face to face from curb to curb, and I stood for more than 100 s.
func _half_is_free(v: _Vehicle, pos: Vector2, way: Vector2, place: float, half: float) -> bool:
	var right := Vector2(-way.y, way.x)
	for other: _Vehicle in _cars.values():
		if other == v or other.at == Vector2.INF or other.h_now.dot(way) > -0.5:
			continue
		var to := other.at - pos
		var ahead := to.dot(way)
		var side := place + to.dot(right)
		if ahead > -1.0 and ahead < HALF_AHEAD_M and side < -half + OVER_MIDDLE_M and side > -3.0 * half:
			return false
	return true


## True when no vehicle comes within "far" m on the line over the middle of the road, "aside" m to the right of the place of
## the rider. One that comes farther to its curb is not in the way: they go past each other, as on a street of the town.
func _other_half_free(v: _Vehicle, pos: Vector2, way: Vector2, far: float, aside: float) -> bool:
	for other: _Vehicle in _cars.values():
		if other == v or other.at == Vector2.INF:
			continue
		var to := other.at - pos
		if to.length_squared() > far * far or to.dot(way) < 0.0:
			continue
		# One that stands there and faces the rider also closes it: at a parked car, riders from the two sides went out one after the other,
		# and stood nose to nose (CI run 52749528261, 2026-12-30: I stood for 90 s where Lê Hồng Phong meets Thùy Vân).
		if other.vel.dot(way) > -0.3 and (other.wide != null or other.h_now.dot(way) > -0.5):
			continue
		if absf(to.dot(Vector2(-way.y, way.x)) - aside) < other.size.x / 2.0 + BODY_SIZE.x / 2.0 + MEET_GAP_M:
			return false
	return true


## Two riders who came into one place, for example behind a parked car, or in a turn: the one behind goes slower until they are apart.
## With no such rule, two scooters rode on in each other (PT-90, CI run 52112163484, 2026-12-27: 14.9 s at the corner of Đồ Chiểu).
## The result: the most speed of the one behind, or INF.
func _behind_in_a_pair(v: _Vehicle) -> float:
	var most := INF
	for id in sim.near_in_step(IN_LINE_AHEAD_M + MAX_SPEED * sim.step_dt):
		var other: _Vehicle = _cars.get(id)
		if other == null or other == v or other.wide != null:
			continue
		var its := other.vel.length()
		var to := _place_at(other, sim.time - sim.step_dt) - v.at
		var ahead := to.dot(v.h_now)
		if its <= APART_FROM or not (ahead > 0.05 or (ahead > -0.05 and id > v.id)):
			continue
		var far := to.length()
		if far < IN_ONE_M:
			most = minf(most, its * APART)
		elif absf(to.cross(v.h_now)) < IN_LINE_M and other.h_now.dot(v.h_now) > 0.7:
			most = minf(most, its * remap(far, IN_ONE_M / 2.0, IN_LINE_AHEAD_M, APART, 1.0))
	# It brakes softly: a minibus behind it did not have the room to stop (test_wide_traffic.gd).
	return maxf(most, v.vel.length() - APART_BRAKE * sim.step_dt)


## The place of another rider at a time near its last step. The riders step one after the other: one that made its step already is up to
## 3 m farther than one that did not, in a long frame.
func _place_at(other: _Vehicle, time: float) -> Vector2:
	return other.at + other.vel * clampf(time - other.stepped, -sim.step_dt, sim.step_dt)


## Beside another rider in the same direction: this step takes the rider no nearer to their side than PAIR_SIDE_M, or than they were.
## The side is that of the direction between the two headings: a rider who goes obliquely toward the other one makes no step to the
## side of their own heading.
func _keep_beside(v: _Vehicle, b: BoidsBoid, pos: Vector2) -> Vector2:
	for id in sim.near_in_step(PAIR_ALONG_M + PAIR_SIDE_M + MAX_SPEED * sim.step_dt):
		var other: _Vehicle = _cars.get(id)
		if other == null or other == v or other.wide != null or other.h_now.dot(v.h_now) < 0.7:
			continue
		var way := (other.h_now + v.h_now).normalized()
		var there := _place_at(other, sim.time)
		if absf((there - pos).dot(way)) > PAIR_ALONG_M:
			continue
		var right := way.orthogonal() * -1.0
		var was := (_place_at(other, sim.time - sim.step_dt) - v.at).dot(right)
		var side := signf(was)
		var short := minf(minf(PAIR_SIDE_M, absf(was)) - (there - pos).dot(right) * side, PAIR_SIDE_M)
		if short > 0.0:
			var to := pos - right * side * short
			# Not nearer to me: a rider who makes room for me goes first (test_traffic_ride_ba_cu, seed 87).
			if _step_player != Vector2.INF and to.distance_to(_step_player) < minf(pos.distance_to(_step_player), PAIR_FREE_M):
				continue
			pos = to
			b.pos = pos
			b.vel -= right * side * maxf(0.0, b.vel.dot(right) * side)
	return pos


## Two riders in one place also go to their sides, as people who push a scooter with the feet: where both waited behind a parked car,
## none of them was the one behind that goes slower. Not off the road, and not nearer to a wide vehicle or to me. Behind a taxi, riders wait
## for a long time: there, no box stays in another one.
func _out_of_a_pair(v: _Vehicle, b: BoidsBoid, pos: Vector2, s: float) -> Vector2:
	var waits := v.stays > 0.0
	for id in sim.near_in_step(2.0 * VEHICLE_REACH if waits else IN_ONE_M):
		var other: _Vehicle = _cars.get(id)
		if other == null or other == v or other.wide != null or other.ride != null:
			continue
		var in_one := other.at.distance_squared_to(pos) <= IN_ONE_M * IN_ONE_M
		if not in_one and not (waits and WideVehicle.box_gap(pos, v.h_now, SidewalkRide.BOX, other.at, other.h_now, SidewalkRide.BOX) < 0.0):
			continue
		var right := Vector2(-v.h_now.y, v.h_now.x)
		var side := (pos - other.at).dot(right)
		var along := (pos - other.at).dot(v.h_now)
		var to := pos + right * (signf(side) if absf(side) > 0.02 else (1.0 if v.id > id else -1.0)) * APART_SIDE_MS * sim.step_dt
		# One with its front wheel in the one before it goes back.
		if not in_one and SidewalkRide.BOX.y - absf(along) < SidewalkRide.BOX.x - absf(side):
			if along > 0.0:
				continue
			to = pos - v.h_now * APART_SIDE_MS * sim.step_dt
		if not routes.in_band(v.edge, to, s) or _step_player != Vector2.INF and to.distance_to(_step_player) < minf(pos.distance_to(_step_player), 3.0):
			continue
		var box := Vector2(BODY_SIZE.x, BODY_SIZE.z)
		var free := true
		for w in _wide_near(v):
			if w.at.distance_to(to) < w.reach + 2.0 and WideVehicle.box_gap(to, v.h_now, box, w.at, w.h_now, Vector2(w.size.x, w.size.z)) \
					< (WIDE_KEEP if w.vel.length_squared() < 0.01 else APART_WIDE_M):
				free = false
				break
		if free:
			b.pos = to
			return to
	return pos


## Plan 0037, R15: near a wide vehicle, the rules of boids do not steer a two-wheeler well enough: its box can touch the
## large box, and it stops where it could go around it. When its next step, or its way of the next WIDE_AHEAD_S, comes too
## near to the box of a wide vehicle, or when one waits for it, its rider looks for a way (CloseSteering). In
## each case its box does not touch another box, and it turns only as fast as a scooter turns.
func _steer_near_wide(v: _Vehicle, b: BoidsBoid, pos: Vector2) -> Vector2:
	if v.at == Vector2.INF:
		return pos
	var some: Array[_Vehicle] = []
	var waits: _Vehicle = null
	for w in _wide_near(v):
		var near := w.reach + WIDE_STEER_M
		if w.at != Vector2.INF and w.at.distance_squared_to(v.at) < near * near:
			some.append(w)
			if w.wide.blocker == v.id and w.wide.stands > WIDE_ASIDE_S:
				waits = w
	v.near_wide = not some.is_empty()
	# Plan 0038, R11: those that go up to the sidewalk, or come down from it. They can be farther behind the taxi than its near riders:
	# with the look at the taxi alone, a rider came into one of them (PT-112, CI run 53045107201, 2027-01-01: 0.24 m).
	var turning: Array[_Vehicle] = []
	for other in _across_near(v):
		var near := WIDE_STEER_M + 2.0 * VEHICLE_REACH + v.vel.length() * WIDE_AHEAD_S
		if other.at.distance_squared_to(v.at) < near * near:
			turning.append(other)
	# Plan 0038, R2: the people who cross are small boxes for the same steering.
	var people: Array = []
	for person: Array in _step_people:
		if (person[0] as Vector2).distance_squared_to(v.at) < PERSON_STEER_M * PERSON_STEER_M:
			people.append(person)
	# Nose to nose with me: it goes back and finds a way past me, as past a car (PT-91 against the stream, 2026-12-28).
	var at_me := v.at_me > AT_ME_S
	if some.is_empty() and turning.is_empty() and people.is_empty() and not at_me:
		v.close = false
		v.fro = 0.0
		return pos
	var dt := sim.step_dt
	# A rider who waits behind a taxi (plan 0038, R11) does not go to and fro.
	if v.fro == 0.0 or v.stays > 0.0 or v.fro_at.distance_squared_to(v.at) > TO_AND_FRO_M * TO_AND_FRO_M:
		v.fro_at = v.at
		v.fro = 0.0
	v.fro += dt
	var want := (pos - v.at) / dt
	var box := Vector2(BODY_SIZE.x, BODY_SIZE.z)
	var fast := want.length()
	var turn := v.h_now.angle_to(want) if fast > 0.3 else 0.0
	var most := maxf(fast * dt / WIDE_TURN_RADIUS, 0.02)
	var easy := waits == null and not v.close and not at_me and absf(turn) <= most
	if easy:
		var heading := v.h_now.rotated(turn)
		for w in some:
			var its := Vector2(w.size.x, w.size.z)
			if WideVehicle.box_gap(pos, heading, box, w.at, w.h_now, its) < WIDE_KEEP \
					or WideVehicle.box_gap(pos + want * WIDE_AHEAD_S, heading, box, w.at + w.vel * WIDE_AHEAD_S, w.h_now, its) < WIDE_KEEP \
					or _keeps_front_free(v, w) and WideVehicle.box_gap(pos + want * WIDE_AHEAD_S, heading, box, _front_of(w), w.h_now, Vector2(its.x, FRONT_FREE_M)) < WIDE_KEEP:
				easy = false
				break
		for person: Array in people:
			var there := _person_box(person, dt, heading)
			var person_box := Vector2(there[2], there[3]) * 2.0
			if WideVehicle.box_gap(pos, heading, box, there[0], there[1], person_box) < PERSON_KEEP or WideVehicle.box_gap(
					pos + want * WIDE_AHEAD_S, heading, box, (there[0] as Vector2) + (person[1] as Vector2) * WIDE_AHEAD_S, there[1], person_box) < PERSON_KEEP:
				easy = false
				break
	# Riders who wait there: the rules of boids let two boxes come into each other when both are slow.
	if easy and fast > 0.2:
		var heading := v.h_now.rotated(turn)
		var far := pos + want * WIDE_AHEAD_S - v.at
		for other in turning:
			var next := other.ride.pose(other.ride.at + TAIL_M)
			if _sweeps_into(v.at, far, heading, other.at, other.h_now) or _sweeps_into(v.at, far, heading, next[0], next[1]):
				easy = false
				break
		# Behind a taxi, in a long frame, one step is longer than a scooter: the places between its two ends count too.
		var from := v.at if v.stays_id >= 0 else pos + want * 0.3
		var on := pos + want * 0.3 - from
		for other: _Vehicle in _cars.values():
			if other == v or other.wide != null or other.vel.length_squared() > 1.0 or other.at.distance_squared_to(pos) > WAITS_M * WAITS_M:
				continue
			if WideVehicle.box_gap(v.at, v.h_now, box, other.at, other.h_now, box) > 0.0 and _sweeps_into(from, on, heading, other.at, other.h_now):
				easy = false
				break
	if easy:
		v.held = v.h_now.rotated(turn)
		return pos
	var boxes: Array = []
	var speed_now := v.vel.dot(v.h_now)
	# In a knot of riders, it goes between them, as a rider who pushes the scooter with the feet.
	var push := KNOT_M if v.blocked > KNOT_S else 0.0
	var near_reach := WIDE_STEER_M + VEHICLE_REACH
	var cores: Array = []
	for other: _Vehicle in _cars.values():
		var far := near_reach + other.reach
		if other != v and other.at.distance_squared_to(v.at) < far * far:
			# Two two-wheelers that are in each other (the rules of boids have no boxes) go apart.
			if other.wide != null or WideVehicle.box_gap(v.at, v.h_now, box, other.at, other.h_now, box) > 0.0:
				var less := push if other.wide == null else 0.0
				boxes.append([other.at, other.h_now, other.size.x / 2.0 - less, other.size.z / 2.0 - less, other.vel,
						other.h_last.angle_to(other.h_now) / dt if other.wide != null else 0.0])
			elif (other.at - v.at).dot(v.h_now) > 0.0:
				cores.append([other.at, other.h_now, 0.0, PAIR_CORE_M, other.vel, 0.0])
	for other in some:
		if other.id >= STILL_ID:
			boxes.append([other.at, other.h_now, other.size.x / 2.0, other.size.z / 2.0, Vector2.ZERO])
		elif _keeps_front_free(v, other):
			boxes.append([_front_of(other), other.h_now, other.size.x / 2.0, FRONT_FREE_M / 2.0, Vector2.ZERO])
	var stuck := v.blocked > CURB_S or v.fro > CURB_S
	var past := CURB_M * CURB_M if stuck or v.curb else NEAR_ROAD * NEAR_ROAD
	# Over the edge already: its ways are the ones that do not go farther out (it stood there for 16 s in PT-90, 2026-12-26).
	past = maxf(past, routes.road_point(v.at).distance_squared_to(v.at))
	var least := minf(-routes.half_of(v.edge) - OVER_MIDDLE_M, v.place) if v.keeps_half else -INF
	var road := func(p: Vector2) -> bool: return (least == -INF or routes.side_at(v.edge, p, v.s) > least - 0.01) \
			and (routes.in_band(v.edge, p, v.s) or routes.road_point(p).distance_squared_to(p) < past)
	var people_from := boxes.size()
	for person: Array in people:
		var there := _person_box(person, dt, v.h_now)
		var its: Vector2 = person[1]
		if its.length() > WALKS_ACROSS and not _clears(v, [person], [], 0, box, maxf(speed_now, 0.0), CloseSteering.SPEED_UP, minf(v.limit, CLOSE_SPEED), road):
			# The rider cannot be past before the person: the way of the person is closed, and the rider stops before it or goes behind.
			var half_way := its * PERSON_WAY_S / 2.0
			boxes.append([(person[0] as Vector2) + half_way, its.normalized(), Player.RADIUS + PERSON_KEEP / 2.0, half_way.length() + Player.RADIUS + PERSON_KEEP / 2.0, its])
		else:
			boxes.append([there[0], there[1], there[2] + PERSON_KEEP / 2.0, there[3] + PERSON_KEEP / 2.0, its])
	if _step_player != Vector2.INF and _step_player.distance_squared_to(v.at) < 64.0:
		if _step_riding and _step_forward != Vector2.ZERO:
			boxes.append(_my_riding_box(v, speed_now))
		else:
			boxes.append([_step_player, v.h_now, Player.RADIUS + 0.2, Player.RADIUS + 0.2, _step_vel])
	# The points on the walls of the houses: with no look at them, a scooter between a car and the corner of a house took a way into
	# the wall in each step, the rule of the walls took each step back, and the car waited 103 s (test_wide_traffic, 2026-12-26).
	for corner in routes.corners_near(v.at):
		if corner.distance_squared_to(v.at) < near_reach * near_reach:
			boxes.append([corner, v.h_now, 0.0, 0.0, Vector2.ZERO])
	var goal := _close_goal(v, waits)
	var to := CloseSteering.step(v.at, v.h_now, speed_now, goal, minf(minf(v.limit, CLOSE_SPEED), v.behind_ms), boxes, road, v.blocked > WIDE_BACK_S, dt, box)
	if boxes.any(func(other: Array) -> bool: return CloseSteering.comes_into(v.at, v.h_now, box, to, other, dt)):
		# In a turn, the rear wheel can come to the one beside it: then straight on (my probe of 2026-12-26: a rider and a person who
		# crossed waited 48 s for each other).
		var straight: Array = [v.at + v.h_now * to[2] * dt, v.h_now, to[2]]
		if to[2] > 0.0 and road.call(straight[0] + v.h_now * CloseSteering.ALONG) and not boxes.any(
				func(other: Array) -> bool: return CloseSteering.comes_into(v.at, v.h_now, box, straight, other, dt)):
			to = straight
		else:
			# A shorter step on the same way, when that one is free: a scooter that went past a parked car at 32 km/h stood in one step.
			var short: Array = [v.at, v.h_now, 0.0]
			if to[2] > 1.0:
				for part: float in [0.75, 0.5, 0.25]:
					var less := [v.at.lerp(to[0], part), v.h_now.slerp(to[1], part), to[2] * part]
					if not boxes.any(func(other: Array) -> bool: return CloseSteering.comes_into(v.at, v.h_now, box, less, other, dt)):
						short = less
						break
			to = short
	if float(to[2]) < maxf(speed_now, PASSES_LEAST_MS) and not people.is_empty():
		var on := _passes_before(v, people, boxes, people_from, box, speed_now, road)
		to = on if not on.is_empty() else to
	# The middle of one before it that it is in stays a body: the one behind does not go farther into it (test_crossing.gd, 2026-12-29: a
	# scooter went on into one that a car blocked, and the two were in one place for 1.3 s).
	if cores.any(func(other: Array) -> bool: return CloseSteering.comes_into(v.at, v.h_now, box, to, other, dt)):
		to = [v.at, v.h_now, 0.0]
	if absf(to[2]) < 0.15 or to[2] < 0.0:
		to = _out_of_wide(v, some, boxes, road, to)
	v.blocked = v.blocked + dt if absf(to[2]) < 0.15 or (to[2] < 0.0 and v.blocked < WIDE_BACK_S * 2.0) else 0.0
	# On the edge of the sidewalk it goes on, until it is on the asphalt again.
	v.curb = (v.curb or stuck) and routes.road_point(to[0]).distance_squared_to(to[0]) > 0.01
	# It goes on so until its way is clear and it goes along its lane.
	v.close = absf(v.h_now.angle_to(want)) > 0.3 or fast < 0.5 or not easy and to[2] < 1.0
	b.vel = (to[1] as Vector2) * to[2]
	b.pos = to[0]
	v.held = to[1]
	return to[0]


## True when a scooter that goes from a place by "on" comes too near to another one ("place", and "its" heading).
static func _sweeps_into(from: Vector2, on: Vector2, heading: Vector2, place: Vector2, its: Vector2) -> bool:
	var box := Vector2(BODY_SIZE.x, BODY_SIZE.z)
	var parts := maxi(ceili(on.length() / SWEEP_M), 1)
	for i in parts:
		if WideVehicle.box_gap(from + on * float(i + 1) / parts, heading, box, place, its, box) < CloseSteering.LEAST:
			return true
	return false


## The rider lifts the scooter to the side, out of the box of a wide vehicle that it came into in a long frame. PT-108, 2026-12-31 (day 1004,
## 3 frames in a second): a scooter came 0.2 m into a truck that turned, the two held each other for 46 s, and I stood behind them.
## "to" is the step that it wants. The result: the step to the side, or "to".
func _out_of_wide(v: _Vehicle, some: Array[_Vehicle], boxes: Array, road: Callable, to: Array) -> Array:
	var box := Vector2(BODY_SIZE.x, BODY_SIZE.z)
	var right := Vector2(-v.h_now.y, v.h_now.x)
	for w in some:
		if WideVehicle.box_gap(v.at, v.h_now, box, w.at, w.h_now, Vector2(w.size.x, w.size.z)) > IN_WIDE_M:
			continue
		var side := signf((v.at - w.at).dot(right))
		var there := v.at + right * side * APART_SIDE_MS * sim.step_dt
		if not road.call(there):
			continue
		var free := true
		for other: Array in boxes:
			var its := Vector2(other[2], other[3]) * 2.0
			var gap := WideVehicle.box_gap(there, v.h_now, box, other[0], other[1], its)
			if gap < CloseSteering.LEAST and gap < WideVehicle.box_gap(v.at, v.h_now, box, other[0], other[1], its) - 0.0001:
				free = false
				break
		if free:
			return [there, v.h_now, 0.0]
	return to


## My scooter for CloseSteering. When I come from behind, the rider goes on: a scooter stopped in my way, because no way was free of me
## (my probe, 2026-12-27). Also when I am very near: one stopped dead just before my front wheel, because each step forward came into
## me (Test 52442716869, 2026-12-29: 0.75 m into me).
func _my_riding_box(v: _Vehicle, speed_now: float) -> Array:
	var from_behind := (_step_player - v.at).dot(v.h_now) < -VEHICLE_REACH and _step_vel.dot(v.h_now) > maxf(speed_now, 0.0)
	return [_step_player, _step_forward, Player.RIDE_RADIUS + 0.2, Player.RIDE_LENGTH / 2.0 + 0.2, v.vel if from_behind else _step_vel]


## Plan 0038, R3: a rider who is just before a person who crosses does not stop there: the person walks on and comes into the side of
## the scooter (test_traffic, 2026-12-27: in 11 of 336 crossings, a scooter stood in front of me). The rider goes on straight, when
## the scooter is past before the person comes. "boxes" from "people_from" on are the people. The result: the step, or [].
func _passes_before(v: _Vehicle, people: Array, boxes: Array, people_from: int, box: Vector2, speed_now: float, road: Callable) -> Array:
	var body := Vector2.ONE * 2.0 * Player.RADIUS
	var comes := false
	for person: Array in people:
		for k in PASSES_STEPS:
			var there: Vector2 = (person[0] as Vector2) + (person[1] as Vector2) * (k + 1) * PASSES_S
			comes = comes or WideVehicle.box_gap(v.at, v.h_now, box, there, v.h_now, body) < CloseSteering.LEAST
	if not comes:
		return []
	var most := minf(v.limit, CLOSE_SPEED)
	var go := maxf(speed_now, 0.0)
	var goes_on := _clears(v, people, boxes, people_from, box, go, CloseSteering.SPEED_UP, most, road)
	if not goes_on and speed_now >= PASSES_LEAST_MS:
		# Too late to stop before the person, and not quite in time to be past: it does what keeps the larger gap. It stopped with its
		# front wheel on my way (2026-12-28: two of 1 512 crossings).
		goes_on = _clears(v, people, boxes, people_from, box, go, CloseSteering.SPEED_UP, most, road, _gap_to(v, people, box, 0.0, 0.0, 0.0) + PASSES_BETTER)
	if goes_on:
		var next := minf(go + CloseSteering.SPEED_UP * sim.step_dt, most)
		return [v.at + v.h_now * next * sim.step_dt, v.h_now, next]
	# The front of the scooter is on the way of the person, and the scooter cannot go past: the rider pushes it back with the feet
	# (test_traffic, 2026-12-28: in 3 of 504 crossings I walked into the front wheel of a scooter that stood).
	if speed_now < PASSES_LEAST_MS and _clears(v, people, boxes, people_from, box, -CloseSteering.BACK_SPEED, 0.0, 0.0, road):
		return [v.at - v.h_now * CloseSteering.BACK_SPEED * sim.step_dt, v.h_now, -CloseSteering.BACK_SPEED]
	return []


## The least gap to the people in the next PASSES_STEPS steps, when the rider goes straight on from the speed "ms" (0: stands).
func _gap_to(v: _Vehicle, people: Array, box: Vector2, ms: float, faster: float, most: float) -> float:
	var body := Vector2.ONE * 2.0 * Player.RADIUS
	var at := v.at
	var least := INF
	for k in PASSES_STEPS:
		ms = minf(ms + faster * PASSES_S, most)
		at += v.h_now * ms * PASSES_S
		for person: Array in people:
			least = minf(least, WideVehicle.box_gap(at, v.h_now, box, (person[0] as Vector2) + (person[1] as Vector2) * (k + 1) * PASSES_S, v.h_now, body))
	return least


## True when a rider who goes straight on from the speed "ms", or back when it is less than 0, comes to no person and to no other
## vehicle in the next PASSES_STEPS steps.
func _clears(v: _Vehicle, people: Array, boxes: Array, people_from: int, box: Vector2, ms: float, faster: float, most: float,
		road: Callable, least := PASSES_GAP) -> bool:
	var body := Vector2.ONE * 2.0 * Player.RADIUS
	var at := v.at
	for k in PASSES_STEPS:
		var before := at
		if ms >= 0.0:
			ms = minf(ms + faster * PASSES_S, most)
		at += v.h_now * ms * PASSES_S
		var time := (k + 1) * PASSES_S
		if not road.call(at + v.h_now * CloseSteering.ALONG * (1.0 if ms >= 0.0 else -1.0)):
			return false
		for person: Array in people:
			var there: Vector2 = (person[0] as Vector2) + (person[1] as Vector2) * time
			var gap := WideVehicle.box_gap(at, v.h_now, box, there, v.h_now, body)
			# Back: each step away from the person is good, also when the way is not all free in time.
			if gap < least and (ms >= 0.0 or gap <= WideVehicle.box_gap(before, v.h_now, box, there, v.h_now, body)):
				return false
		for i in boxes.size():
			if i >= people_from and i < people_from + people.size():
				continue
			var other: Array = boxes[i]
			var its := Vector2(other[2], other[3]) * 2.0
			var gap := WideVehicle.box_gap(at, v.h_now, box, (other[0] as Vector2) + (other[4] as Vector2) * time, other[1], its)
			if gap < CloseSteering.LEAST and gap < WideVehicle.box_gap(before, v.h_now, box, (other[0] as Vector2) + (other[4] as Vector2) * (time - PASSES_S), other[1], its):
				return false
	return true


## PT-92 (my probe of 12 busy times, 2026-12-26): a car stood in the middle of the junction of Lê Lợi and Ba Cu for 8 s, because one
## scooter after another one went past its front, and the car behind it waited 14.5 s. When a car stands in a junction for
## FRONT_STANDS_S, no other rider comes into the FRONT_FREE_M m before it: they go behind it, or wait until it goes on. A rider who is
## there now goes on.
static func _keeps_front_free(v: _Vehicle, w: _Vehicle) -> bool:
	return w.wide != null and w.wide.stands > FRONT_STANDS_S and w.wide.has_junction() and WideVehicle.box_gap(v.at, v.h_now,
			Vector2(BODY_SIZE.x, BODY_SIZE.z), _front_of(w), w.h_now, Vector2(w.size.x, FRONT_FREE_M)) > CloseSteering.LEAST


## The middle of the place before a wide vehicle.
static func _front_of(w: _Vehicle) -> Vector2:
	return w.at + w.h_now * (w.size.z + FRONT_FREE_M) / 2.0


## Plan 0038, R11: true for a rider who does not go out into the other stream around a taxi that stands, at the busy hours, on a
## street with a name. The rider waits for the taxi or takes the sidewalk (_look_at_sidewalk()), and goes around it after SIDE_STAY_S.
func _stays_behind(v: _Vehicle, w: _Vehicle) -> bool:
	var rules: Dictionary = table.get("sidewalk", {})
	if v.stays_id != w.id:
		v.stays_id = w.id
		v.stays = 0.0
	if not rules.has("waits") or not sidewalk.is_valid() or v.stays > SIDE_STAY_S or routes.is_hem(v.edge):
		return false
	var beside: Dictionary = _ways_beside.get(w.id, {})
	if bool(beside.get("ready", false)) and (beside.way as Dictionary).is_empty():
		return false
	var part := SIDE_FOLLOW if int(beside.get("went", 0)) > 0 else float(rules.waits)
	return is_of_part(v.id, part) and TrafficTable.level_at(table, routes.name_of(v.edge), minute) == str(rules.level)


## True for this part of the vehicles. The golden part of the number: the riders one after the other are not all of the same kind.
static func is_of_part(id: int, part: float) -> bool:
	return fposmod(id * 0.618034, 1.0) < part


## Plan 0038, R11: the other scooters that go up to the sidewalk or come down from it: they stand across a part of the lane, as a car does.
func _across_near(v: _Vehicle) -> Array[_Vehicle]:
	var out: Array[_Vehicle] = []
	for other: _Vehicle in _on_sidewalk:
		if other != v and other.ride != null and other.at != Vector2.INF and _is_across(other.ride):
			out.append(other)
	return out


static func _is_across(ride: SidewalkRide) -> bool:
	return ride.at < ride.up + SIDE_ROW_M or ride.at > ride.down - SidewalkRide.AXLE


## Plan 0038, R11: how far a rider can go before it comes to the last one who waits behind the same taxi (m; INF: nobody there).
func _row_behind(v: _Vehicle, w: _Vehicle, way: Vector2) -> float:
	var free := INF
	for other: _Vehicle in _cars.values():
		# One that goes up to the sidewalk stands across the lane until it is there.
		var goes_up := other.ride != null and _is_across(other.ride)
		if other == v or other.stays_id != w.id or other.ride != null and not goes_up or other.at == Vector2.INF \
				or not goes_up and other.vel.length_squared() > BEHIND_SPEED * BEHIND_SPEED:
			continue
		var to := other.at - v.at
		var ahead := to.dot(way)
		# Two at the same place: the one with the higher number waits for the other one.
		if absf(to.cross(way)) < (SIDE_UP_WIDE if goes_up else SIDE_ROW_WIDE) and ahead < WIDE_ROW_M and (ahead > 0.3 or ahead > -0.3 and other.id < v.id):
			free = minf(free, ahead - (SIDE_UP_M if goes_up else SIDE_NEXT_M))
	return free


## Plan 0038, R11: how long a two-wheeler waits behind a wide vehicle that is slow or stands. "way": the direction of its lane.
func _wait_behind(v: _Vehicle, way: Vector2) -> void:
	var nearest := INF
	if v.vel.length_squared() < BEHIND_SPEED * BEHIND_SPEED and v.at != Vector2.INF:
		for w in _wide:
			if w.at == Vector2.INF or w.vel.length_squared() > BEHIND_SPEED * BEHIND_SPEED:
				continue
			var to := w.at - v.at
			var gap := to.dot(way) - w.reach - VEHICLE_REACH
			if gap > -0.5 and gap < minf(BEHIND_M, nearest) and absf(to.cross(way)) < w.size.x / 2.0 + 1.5:
				nearest = gap
				v.behind_id = w.id
	v.behind = v.behind + sim.step_dt if nearest != INF else maxf(v.behind - sim.step_dt, 0.0)
	if nearest != INF and v.behind_id == v.stays_id:
		v.stays += sim.step_dt


## The bodies near a scooter on its way over the sidewalk, for SidewalkRide.step(). "people": [the place, the velocity] each.
func _others_beside(v: _Vehicle, people: Array) -> Array:
	var others: Array = []
	var near := SIDE_NEAR_M * SIDE_NEAR_M
	for other: _Vehicle in _cars.values():
		if other != v and other.at.distance_squared_to(v.at) < near:
			# A rider who follows on the same way does not stop the one in front of it.
			var follows := other.ride != null and v.s > other.s
			others.append([other.at, other.h_now, Vector2(other.size.x, other.size.z), Vector2.ZERO if follows else other.vel,
					SidewalkRide.FOLLOW_GAP if follows else SidewalkRide.VEHICLE_GAP])
	for person: Array in people:
		if (person[0] as Vector2).distance_squared_to(v.at) < near:
			others.append(SidewalkRide.person(person[0], person[1]))
	if _step_player != Vector2.INF and _step_player.distance_squared_to(v.at) < near:
		var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH) if _step_riding else Vector2.ONE * Player.RADIUS * 2.0
		var forward := Vector2.ZERO
		if _step_riding:
			forward = _step_forward if _step_forward != Vector2.ZERO else v.h_now
		others.append([_step_player, forward, mine, _step_vel, SidewalkRide.PERSON_GAP])
	return others


## Plan 0038, R11: a step of a scooter on its way over the sidewalk (SidewalkRide). It stops for each person there, and for me.
func _ride_past(v: _Vehicle, b: BoidsBoid) -> void:
	var ride := v.ride
	var pose := ride.step(sim.step_dt, _others_beside(v, _step_walkers + _step_people))
	var y := ride.height_and_slope()
	b.pos = pose[0]
	b.vel = (pose[1] as Vector2) * ride.speed
	v.at = b.pos
	v.vel = b.vel
	v.h_now = pose[1]
	v.held = pose[1]
	v.y_now = y.x
	v.slope_now = y.y
	v.slid = false
	v.s = routes.along_near(v.edge, v.at, v.s, STEP_REACH)
	v.place = routes.side_at(v.edge, v.at, v.s)
	# PT-112, 2026-12-31 (day 2114): one with only its front wheel at the curb did not give up, and stood in the way of the others for 70 s.
	var gives_up := ride.waits > SIDE_GIVE_UP_S and ride.at <= ride.up
	# Back on the asphalt with a vehicle in its way: the rules of the road go on, or the two wait for each other.
	var is_back := ride.waits > SIDE_BACK_S and not ride.is_on_walk() and ride.at > ride.down
	if ride.is_done() or is_back or gives_up:
		sidewalk_rides += 1 if not gives_up else 0
		v.looks_at = clock + SIDE_GIVE_UP_S
		v.ride = null
		v.behind = 0.0
		v.blocked = 0.0
		v.close = false


## The box of a person who crosses ([the middle, the heading, half its width, half its length]) for a step of this length: in a
## slow frame, the person goes on while the step of the vehicle shows.
static func _person_box(person: Array, dt: float, heading: Vector2) -> Array:
	var its: Vector2 = person[1]
	var speed := its.length()
	var late := maxf(dt - EASY_STEP_S, 0.0)
	if speed < 0.1 or late <= 0.0:
		return [person[0], heading, Crossing.HALF, Crossing.HALF]
	return [(person[0] as Vector2) + its * late, its / speed, Crossing.HALF, Crossing.HALF + speed * late]


## The place that a rider wants to come to near a wide vehicle: on its line CLOSE_AHEAD m ahead, or out of the way of a wide
## vehicle that waits for it.
func _close_goal(v: _Vehicle, waits: _Vehicle) -> Vector2:
	if waits != null:
		var way := waits.wide.way_at(v.at)
		var right := Vector2(-way.y, way.x)
		var side := signf((v.at - waits.at).dot(right))
		side = side if side != 0.0 else 1.0
		# Beside it, with no room to the side: along it, and past its end (my probe of 2026-12-26: a rider between a car and the
		# curb went to and fro for 100 s, and the car waited for it).
		if absf((v.at - waits.at).dot(right)) > (waits.size.x + BODY_SIZE.x) / 2.0:
			return v.at + (way * (1.0 if v.h_now.dot(way) >= 0.0 else -1.0) + right * side * 0.2) * CLOSE_AHEAD
		# With no room for it between that vehicle and the curb, it goes to the other side (test_wide_traffic, 2026-12-26: a
		# rider on the wrong side of Hoàng Hoa Thám stood at the curb before a row of cars for 230 s).
		var beside := waits.at + way * (v.at - waits.at).dot(way) + right * side * ((waits.size.x + BODY_SIZE.x) / 2.0 + CloseSteering.ROOM)
		if routes.road_point(beside).distance_squared_to(beside) > NEAR_ROAD * NEAR_ROAD:
			side = -side
		return v.at + (right * side + v.h_now * 0.5) * CLOSE_AHEAD
	var edge := v.edge
	var at := v.s + CLOSE_AHEAD
	var line := v.wide_line if v.wide_line != INF else v.pass_line
	if at > routes.length(edge) and v.next >= 0:
		at -= routes.length(edge)
		edge = v.next
		line = INF
	at = minf(at, routes.length(edge))
	var half := routes.half_of(edge)
	if line == INF:
		line = clampf(v.spread * half, -half + CURB_CORNER_M, half - CURB_CORNER_M)
	var way := routes.tangent_at(edge, at)
	return routes.point_at(edge, at) + Vector2(-way.y, way.x) * line


## My body for gap_to_box(): (its reach along my way, the radius around that line).
func _my_body() -> Vector2:
	if not _step_riding:
		return Vector2(0.0, Player.RADIUS)
	if _step_forward == Vector2.ZERO:
		return Vector2(0.0, RIDING_REACH)
	return Vector2(Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS, Player.RIDE_RADIUS)


## The gap that a box keeps to my body of this radius (m).
func _gap_to_keep(radius: float) -> float:
	return VEHICLE_RADIUS + _step_radius + PASS_GAP - BODY_SIZE.x / 2.0 - radius - BODY_GAP_MARGIN


## The heading of a vehicle that turns around, one step later: at most "most" (rad)
## nearer to its velocity. It stays when the end of the box would come too near to me.
func _turned_back(v: _Vehicle, pos: Vector2, turn: float, most: float) -> Vector2:
	var heading := v.h_now.rotated(clampf(turn, -most, most))
	return heading if _is_off_me(pos, heading, v.h_now) else v.h_now


## The least gap between a body (the points of the line from "me" - "along"
## * reach to "me" + "along" * reach, with "radius" around them) and the box of
## a vehicle at "center" along "heading" (BODY_SIZE), less than 0 when they
## touch, and the direction in which the box goes away from the body at that
## point: [gap, direction].
static func gap_to_box(center: Vector2, heading: Vector2, me: Vector2, along: Vector2, reach: float, radius: float,
		size := BODY_SIZE) -> Array:
	var side := Vector2(-heading.y, heading.x)
	var best := [INF, Vector2.ZERO]
	var count := 9 if reach > 0.0 else 1
	for n in count:
		var k := -1.0 + 2.0 * n / (count - 1.0) if count > 1 else 0.0
		var rel := me + along * reach * k - center
		var x := rel.dot(side)
		var z := rel.dot(heading)
		var q := Vector2(absf(x) - size.x / 2.0, absf(z) - size.z / 2.0)
		var outside := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0))
		var gap := outside.length() + minf(maxf(q.x, q.y), 0.0) - radius
		if gap >= float(best[0]):
			continue
		var away: Vector2
		if outside != Vector2.ZERO:
			away = -(side * signf(x) * outside.x + heading * signf(z) * outside.y).normalized()
		elif q.x > q.y:
			away = -side * signf(x)
		else:
			away = -heading * signf(z)
		best = [gap, away]
	return best


## True when the vehicle is on its next lane before the end of its lane: it
## cut the corner (follow looks ahead), or it turns back at a dead end. It is
## on the next lane when it is nearer to that lane than to its lane.
func _on_next(v: _Vehicle, pos: Vector2, s: float) -> bool:
	if v.next < 0 or s < routes.length(v.edge) - CORNER:
		return false
	var s_next := routes.along_near(v.next, pos, 0.0, CORNER + STEP_REACH)
	if s_next <= 0.0:
		return false
	return pos.distance_squared_to(routes.point_at(v.next, s_next)) < pos.distance_squared_to(routes.point_at(v.edge, s))


## A vehicle comes to the lane "edge": its next lane, its speed, its line.
## D-0035-01 (my probe of 500 rides of PT-91): near me, a vehicle that goes
## around me keeps its line around me on the next lane, at the same distance
## from its body. The middle of the next lane of Ba Cu can be 0.9 m to the side
## of the middle of the lane before it: with no line, the place of the vehicle
## on the next lane was in my band, so the rules did not give it a line again.
## It went to its own line, which was my line, 0.1 m to 2 m in front of me.
func _enter(v: _Vehicle, b: BoidsBoid, edge: int, pos: Vector2, near_player: bool) -> void:
	var from_body := INF
	if near_player and v.pass_line != INF:
		from_body = v.pass_line - routes.side_at(v.edge, pos, minf(v.s, routes.length(v.edge)))
	v.turned = _turns(v.edge, edge)
	v.prev = v.edge
	v.edge = edge
	v.pass_line = INF
	v.next = _pick_next(v)
	v.turns_next = v.next >= 0 and _turns(edge, v.next)
	v.s = routes.along(edge, pos)
	if from_body != INF and not v.turned:
		var half := routes.half_of(edge)
		v.pass_line = clampf(routes.side_at(edge, pos, v.s) + from_body, -half + VEHICLE_RADIUS, half - VEHICLE_RADIUS)
	v.speed = _speed_of(v)
	v.brake = near_player or routes.starts_at_junction(edge)
	v.slow = v.turned and v.s < NEAR_JUNCTION
	v.limit = _max_speed(v)
	b.set_option("rules", _rules(v))
	b.set_option("max_speed", v.limit)


## A rider who went over the line of its next lane, "place" m to the right of it, before the start of that lane: it missed the
## turn. The result: the lane that goes on from its last lane, or -1. PT-98 (CI run 52272449977, 2026-12-28; my probe: 1 touch
## in 240 rides): a rider on the right side of Quang Trung turned to the left into Trương Công Định. It came 5 m past that lane,
## stood in the stream of Hạ Long, and turned round there on one place. I rode into it.
func _missed_turn(v: _Vehicle, place: float) -> int:
	var from := routes.tangent_at(v.prev, routes.length(v.prev))
	if place * -signf(from.angle_to(routes.tangent_at(v.edge, 0.0))) < MISSED_M:
		return -1
	for lane: int in routes.next_of(v.prev):
		if lane != v.edge and not _turns(v.prev, lane):
			return lane
	return -1


## True when the lane "to" turns from the lane "from" by more than TURN_DEG.
func _turns(from: int, to: int) -> bool:
	var a := routes.tangent_at(from, routes.length(from))
	var b := routes.tangent_at(to, 0.0)
	return absf(rad_to_deg(a.angle_to(b))) > TURN_DEG


## Plan 0036 (R11): the vehicle turns around and goes away on the other lane of its road.
## In a hẻm, a vehicle that came toward me had no room to pass, and stopped. When I
## waited for it too, we stood in front of each other for ever: in a probe of 80 rides
## through the hẻm of PT-99, 14 did not come to their end. With no other lane it stays.
func _turn_back(v: _Vehicle, pos: Vector2) -> void:
	v.stands = 0.0
	var back := routes.back_of(v.edge)
	# One that turns round on its place already goes on with it (_turns_round()).
	if back < 0 or v.round_s > 0.0:
		return
	_takes_lane(v, back, pos)
	v.turns_back = true
	v.leaves = true
	v.limit = _max_speed(v)
	sim.update(v.id, {"rules": _rules(v), "max_speed": v.limit})


## The vehicle is on the other lane of its road from now on.
func _takes_lane(v: _Vehicle, back: int, pos: Vector2) -> void:
	v.prev = -1
	v.edge = back
	v.s = routes.along(back, pos)
	v.plan = PackedInt32Array()
	v.next = routes.pick_next(back, rng.randf())
	v.turns_next = v.next >= 0 and _turns(back, v.next)
	v.turned = false
	v.slow = false
	v.pass_line = INF
	v.pass_speed = INF
	v.stop_speed = INF
	v.speed = _speed_of(v)
	v.place = routes.side_at(back, pos, v.s)


func _cruise_speed(v: _Vehicle) -> float:
	if v.turns_back:
		return BACK_SPEED
	return minf(v.speed, TURN_SPEED) if v.slow else v.speed


## The most speed of a two-wheeler in its next step. It goes slower as fast as its rider brakes: soft before a turn, hard behind a
## wide vehicle. A boid takes a new most speed at once. PT-99, 2026-12-28: a scooter before me went from 34 to 6 km/h in 0.5 s,
## and each scooter that turned at a junction from 36 to 20 km/h in 0.1 s. I rode into them. One that gives way to me stops at once:
## with these brakes too, it touched me in 18 of 180 rides over the junctions of Ba Cu, and in none now. With 4 m/s² before a turn, 3 of them had a touch.
func _max_speed(v: _Vehicle) -> float:
	var speed := v.vel.length()
	return minf(minf(maxf(minf(_cruise_speed(v) * 1.15, MAX_SPEED), speed - TURN_BRAKE * sim.step_dt),
			maxf(minf(v.wide_speed, v.knot_speed), speed - HARD_BRAKE * sim.step_dt)), minf(v.stop_speed, v.pass_speed))


## A scooter that went too far in a sharp corner comes back along the curb with its old heading, and then takes the new one. My count of
## 2026-12-28: 10 to 45 of them in 5 minutes at each of three junctions turned by more than 60 degrees in one step. Now it turns on.
## A slow one that my rules or a curb push back against its lane ("way") rolls back, and its rider goes on looking forward. Before, its
## heading followed its velocity, and it turned round on the spot in 1 s, 31 times in 24 rides less than 20 m from me.
func _turns_as_a_rider(v: _Vehicle, b: BoidsBoid, way: Vector2) -> void:
	if v.h_last == Vector2.ZERO or v.turns_back or v.round_s > 0.0:
		return
	var fast := deg_to_rad(TURN_MOST_DEG_S) * sim.step_dt
	if v.wide == null:
		var speed := v.vel.length()
		var most := deg_to_rad(remap(clampf(speed, TURN_SLOW_MS, TURN_FAST_MS), TURN_SLOW_MS, TURN_FAST_MS, TURN_SLOW_DEG_S, TURN_MOST_DEG_S)) * sim.step_dt
		var goal := v.h_now
		if speed < PUSHED_MS and goal.dot(way) < 0.0 and v.h_last.dot(way) > 0.0:
			goal = v.h_last
		var turn := v.h_last.angle_to(goal)
		if goal == v.h_now and absf(turn) <= most:
			return
		# In a narrow turn, its rear would go over the curb, or into a house: a slow one turns less then, and a faster one turns faster.
		# When it is farther out now, it comes back at the slow speed too: in a mouth on Thùy Vân, one turned 360 degrees in a second there
		# (test_rider_steps.gd, 2027-01-01).
		var curb := maxf(maxf(_off_road(v, v.h_now), _off_road(v, v.h_last)), OVER_CURB_M)
		for part: float in ([1.0, 0.5, 0.0] if speed < TURN_SLOW_MS else [1.0]):
			var to := v.h_last.rotated(clampf(turn, -most, most) * part)
			if not _in_wall(v.at, to) and _is_off_me(v.at, to, v.h_now, ROLL_GAP) and _off_road(v, to) <= curb and _is_off_wide(v, to):
				v.h_now = to
				if goal == v.h_last:
					b.vel = b.vel.limit_length(ROLL_BACK_MS)
					v.vel = b.vel
				return
	var turn := v.h_last.angle_to(v.h_now)
	if absf(turn) <= fast:
		return
	var heading := v.h_last.rotated(signf(turn) * fast)
	if _in_wall(v.at, heading):
		heading = v.h_last.rotated(-signf(turn) * fast)
		if _in_wall(v.at, heading):
			return
	if _is_off_me(v.at, heading, v.h_now, ROLL_GAP):
		v.h_now = heading


## How far a corner of the box of a vehicle along this heading is off the road (m).
func _off_road(v: _Vehicle, heading: Vector2) -> float:
	var most := 0.0
	for corner in body_corners(v.at, heading):
		if not routes.in_band(v.edge, corner, v.s):
			most = maxf(most, routes.road_point(corner).distance_to(corner))
	return most


## True when the box of a two-wheeler along a heading does not touch a wide vehicle, or is not nearer to it than along its heading now.
func _is_off_wide(v: _Vehicle, heading: Vector2) -> bool:
	var size := Vector2(v.size.x, v.size.z)
	for w in _wide_near(v):
		var far := v.reach + w.reach + TURN_WIDE_GAP
		if w.at.distance_squared_to(v.at) > far * far:
			continue
		var its := Vector2(w.size.x, w.size.z)
		var gap := WideVehicle.box_gap(v.at, heading, size, w.at, w.h_now, its)
		if gap < TURN_WIDE_GAP and gap < WideVehicle.box_gap(v.at, v.h_now, size, w.at, w.h_now, its):
			return false
	return true


## True when the box of a vehicle at a place along a heading keeps its gap from my body ("keep": this gap, m), or is not nearer to it
## than along the heading "other".
func _is_off_me(pos: Vector2, heading: Vector2, other: Vector2, keep := -1.0) -> bool:
	var near := VEHICLE_REACH + RIDING_REACH + 1.0
	if _step_player == Vector2.INF or pos.distance_squared_to(_step_player) > near * near:
		return true
	var body := _my_body()
	var gap := float(gap_to_box(pos, heading, _step_player, _step_forward, body.x, body.y)[0])
	return gap >= (keep if keep >= 0.0 else _gap_to_keep(body.y)) \
			or gap >= float(gap_to_box(pos, other, _step_player, _step_forward, body.x, body.y)[0])


## Ride on Thùy Vân, 2026-12-28 (day 14 of the traffic, 17:00): where Lê Hồng Phong meets Thùy Vân, riders went on into the full
## junction from three streets, until 40 vehicles stood in each other for 50 s, and I stood in the middle of them. Now a rider waits
## outside until some of them are out.
func _waits_before_a_knot(v: _Vehicle, pos: Vector2) -> void:
	if sim.time != _standing_at:
		_standing_at = sim.time
		_standing.clear()
		for other: _Vehicle in _cars.values():
			if other.vel.length_squared() < FULL_STANDS_MS * FULL_STANDS_MS and (other.knot_s <= 0.0 or other.knot_s > FULL_WAIT_S) and other.at != Vector2.INF:
				_standing.append([other.at, other.h_now, other.id])
	var way := v.h_now
	var many := 0
	var across := 0
	var first := INF
	_leaves_a_knot(v, pos)
	if _standing.size() >= FULL_MANY:
		var middle := pos + way * FULL_AHEAD_M
		for one: Array in _standing:
			if one[2] != v.id and middle.distance_squared_to(one[0]) < FULL_R * FULL_R:
				many += 1
				across += int(way.dot(one[1]) < 0.5)
				first = minf(first, pos.distance_to(one[0]))
	if many < FULL_MANY or across < FULL_ACROSS:
		v.knot_s = 0.0
		v.knot_speed = INF
		return
	# In the knot already: it goes on.
	if first < FULL_STOP_M * 0.6 and v.knot_s == 0.0:
		return
	v.knot_s += sim.step_dt
	var most_s := FULL_WAIT_S if routes.back_of(v.edge) < 0 else FULL_MOST_S
	if v.knot_s > FULL_WAIT_S and v.knot_s <= most_s:
		_starts_round(v, pos)
	v.knot_speed = INF if v.knot_s > most_s and v.round_s == 0.0 else sqrt(2.0 * BRAKING * maxf(first - FULL_STOP_M, 0.0))


## Test 52887134770, 2026-12-31: on Thùy Vân, two groups of riders stood face to face from curb to curb, more came from the two ends, and
## I waited for more than 100 s. In such a knot, the riders at its back turn round.
func _leaves_a_knot(v: _Vehicle, pos: Vector2) -> void:
	if v.vel.length_squared() > 1.0 or v.stood_at == Vector2.INF or v.stood_at.distance_squared_to(pos) > TO_AND_FRO_M * TO_AND_FRO_M or v.stays > 0.0:
		v.stood_at = pos
		v.stood_s = 0.0
		return
	v.stood_s += sim.step_dt
	var wrong := v.place != INF and v.place < -routes.half_of(v.edge)
	if v.stood_s < (LEAVES_WRONG_S if wrong else lerpf(LEAVES_S.x, LEAVES_S.y, fposmod(v.id * 0.618034, 1.0))) or _standing.size() < FULL_MANY:
		return
	var many := 0
	var across := 0
	for one: Array in _standing:
		if one[2] != v.id and pos.distance_squared_to(one[0]) < FULL_R * FULL_R:
			many += 1
			across += int(v.h_now.dot(one[1]) < 0.5)
	if many >= FULL_MANY and across >= FULL_ACROSS:
		_starts_round(v, pos)


## The rider starts to turn round, when the road has another lane and nobody is behind the scooter.
func _starts_round(v: _Vehicle, pos: Vector2) -> void:
	if v.round_s > 0.0 or v.turns_back or v.stays > 0.0 or routes.back_of(v.edge) < 0:
		return
	for other: _Vehicle in _cars.values() + _still.values():
		if other == v or other.at == Vector2.INF:
			continue
		var to := other.at - pos
		if to.length_squared() < 25.0 and to.dot(v.h_now) < 0.3 \
				and WideVehicle.box_gap(pos, v.h_now, Vector2.ZERO, other.at, other.h_now, Vector2(other.size.x, other.size.z)) < ROUND_FREE_M:
			return
	if _step_player != Vector2.INF and _step_player.distance_to(pos) < ROUND_FREE_M + RIDING_REACH:
		return
	# To the left first, as the traffic of the other lane goes; the short way, when it faces that direction more or less.
	var back := routes.back_of(v.edge)
	var turn := v.h_now.angle_to(routes.tangent_at(back, routes.along(back, pos)))
	v.round_s = 0.001
	v.round_way = signf(turn) if absf(turn) < deg_to_rad(ROUND_SHORT_DEG) else -1.0
	v.round_stops = 0.0
	v.round_turned = 0.0


## One step of the turn on its place: around the rear wheel, the middle, or the front wheel, or a little back, where nothing is in the way.
func _turns_round(v: _Vehicle, b: BoidsBoid) -> Vector2:
	v.round_s += sim.step_dt
	b.vel = Vector2.ZERO
	b.pos = v.at
	v.held = v.h_now
	var back := routes.back_of(v.edge)
	var goal := routes.tangent_at(back, routes.along(back, v.at)) if back >= 0 else v.h_now
	var turn := v.h_now.angle_to(goal)
	var most := deg_to_rad(ROUND_DEG) * sim.step_dt
	var late := v.round_s > ROUND_MOST_S
	if back < 0 or late and absf(turn) > PI / 2.0:
		v.round_s = 0.0
		v.stood_s = 0.0
		return v.at
	if absf(turn) <= most or late:
		v.round_s = 0.0
		v.stood_s = 0.0
		v.knot_s = 0.0
		v.knot_speed = INF
		v.blocked = 0.0
		v.fro = 0.0
		v.close = false
		v.held = v.h_now if late else goal
		b.vel = v.held * 0.5
		_takes_lane(v, back, v.at)
		v.limit = _max_speed(v)
		b.set_option("rules", _rules(v))
		b.set_option("max_speed", v.limit)
		return v.at
	var box := Vector2(BODY_SIZE.x, BODY_SIZE.z)
	var boxes: Array = []
	for other: _Vehicle in _cars.values() + _still.values():
		if other != v and other.at != Vector2.INF and other.at.distance_squared_to(v.at) < 49.0:
			boxes.append([other.at, other.h_now, other.size.x / 2.0, other.size.z / 2.0, other.vel if other.id < STILL_ID else Vector2.ZERO])
	for person: Array in _step_people:
		if (person[0] as Vector2).distance_squared_to(v.at) < 16.0:
			boxes.append([person[0], v.h_now, Player.RADIUS + 0.1, Player.RADIUS + 0.1, person[1]])
	if _step_player != Vector2.INF and _step_player.distance_squared_to(v.at) < 25.0:
		boxes.append([_step_player, _step_forward if _step_riding and _step_forward != Vector2.ZERO else v.h_now, 0.55, RIDING_REACH + 0.2, _step_vel])
	var turned := v.h_now.rotated(v.round_way * most)
	var ways: Array = []
	for pivot: float in [-CloseSteering.REAR, 0.0, CloseSteering.REAR]:
		ways.append([v.at + (v.h_now - turned) * pivot, turned, 0.0])
	ways.append([v.at - v.h_now * CloseSteering.BACK_SPEED * sim.step_dt, v.h_now, 0.0])
	for to: Array in ways:
		var middle: Vector2 = to[0]
		if routes.road_point(middle).distance_squared_to(middle) < CURB_M * CURB_M and not _in_wall(middle, to[1]) \
				and not boxes.any(func(other: Array) -> bool: return CloseSteering.comes_into(v.at, v.h_now, box, to, other, sim.step_dt)):
			v.round_stops = 0.0 if to[1] == turned else v.round_stops + sim.step_dt
			v.round_turned += most if to[1] == turned else 0.0
			v.held = to[1]
			b.pos = middle
			return middle
	# The other way round, when this side stays closed from the start. Later it waits: a rider does not swing to and fro.
	v.round_stops += sim.step_dt
	if v.round_stops > ROUND_STOPS_S and v.round_turned < deg_to_rad(ROUND_SWING_DEG):
		v.round_way = -v.round_way
		v.round_stops = 0.0
		v.round_turned = PI
	return v.at


## The slowing goes on in this step (_max_speed()).
func _slows_down(v: _Vehicle, b: BoidsBoid) -> void:
	var limit := _max_speed(v)
	if limit < v.limit - 0.01:
		v.limit = limit
		b.set_option("max_speed", limit)


func _speed_of(v: _Vehicle) -> float:
	var hem := routes.is_hem(v.edge)
	var range_ms := TrafficTable.speed_range(table, hem, TrafficView.VEHICLES[v.kind])
	return lerpf(range_ms.x, range_ms.y, v.pace)


## The rules of D5, with the line of the vehicle from its place on its lane
## to the end of its next lane.
func _rules(v: _Vehicle) -> Array:
	var length := routes.length(v.edge)
	var to := v.s + FOLLOW_M
	# The line around a vehicle in its way comes first: _round_wide() knows its line beside me.
	var side := v.wide_line if v.wide_line != INF else (v.pass_line if v.pass_line != INF else v.spread * routes.half_of(v.edge))
	var line := routes.line(v.edge, side, v.s, to)
	v.follow_end = to if to < length else INF
	if v.next >= 0 and to > length:
		line = routes.join(line, routes.line(v.next, _side_on_next(v, length), 0.0, to - length))
	# PT-94: each rule is ready (BoidsBoid.ready_rule()): the check of the four rules took 0.04 ms for each change.
	return [BoidsBoid.follow_rule(line, 1.0, TURN_AHEAD if v.slow or v.wide_line != INF else AHEAD),
			{"name": &"cruise", "base": &"cruise", "weight": 0.5, "opts": {"speed": _cruise_speed(v)}},
			_apart,
			_dodge_brakes if v.brake else _dodge_goes]


## The line of a vehicle in its next lane (m, to the right). While it goes past me, its line beside me goes on there: a slow scooter
## 15 m in front of me had its line on my left, but 5 m before the junction it went back to its own line in the next lane. It stayed on my
## line, and I rode into its back (my unit test of the ride on Ba Cu, 2026-12-31: 0.247 s, seed 51).
func _side_on_next(v: _Vehicle, length: float) -> float:
	var half := routes.half_of(v.next)
	if v.pass_line == INF or v.wide_line != INF or _turns(v.edge, v.next):
		return v.spread * half
	var way := routes.tangent_at(v.edge, length)
	var there := routes.point_at(v.edge, length) + Vector2(-way.y, way.x) * v.pass_line
	return clampf(routes.side_at(v.next, there, 0.0), -half + VEHICLE_RADIUS, half - VEHICLE_RADIUS)


## The rule dodge of boids (a radius of DODGE_GAP, a horizon of
## DODGE_HORIZON), with one change for me (_side_from_me()). The library
## takes a function as a rule. PT-91 (CI run 50698328995 on 298a56b4: a box
## touched my scooter against the stream, -0.57 m): dodge turns a vehicle
## away from the place where a body is when the two are the nearest. That
## place comes from the velocity of the vehicle now. A vehicle that came
## toward me and moved across my line had me on its other side at that time,
## and dodge turned it farther across my line, in front of me: a vehicle at
## its side pushed it (separation), or it came out of a turn. This rule turns
## the vehicle to the side where its path goes past me. In my probe of 300
## rides against the stream, with the other changes (plan 0032, section 9),
## the dodge of the library had 1 ride with a touch (-0.16 m: a faster vehicle
## at its side pushed a vehicle to my line), and this rule had 0.
static func _dodge(b: BoidsBoid, ns: Array, _seen: Dictionary, brake: bool) -> Vector2:
	if ns.is_empty():
		return Vector2.ZERO
	var heights := BoidsBody.span(b.body)
	var own := BoidsBody.radius_of(b.body)
	var vel := b.vel
	var best_time := INF
	var best_away := Vector2.ZERO
	for n: BoidsNeighbor in ns:
		var r := DODGE_GAP + BoidsBody.radii(own, heights, n)
		var relative := n.vel - vel
		var speed2 := float(relative.x) * relative.x + float(relative.y) * relative.y
		if speed2 <= 0.0:
			continue
		var time := -(float(n.offset.x) * relative.x + float(n.offset.y) * relative.y) / speed2
		if time <= 0.0 or time >= DODGE_HORIZON:
			continue
		var gap := n.offset + relative * time
		var d := sqrt(float(gap.x) * gap.x + float(gap.y) * gap.y)
		if d >= r:
			continue
		var away := BoidsVec.orthogonal(relative) if d == 0.0 else gap * (-1.0 / d)
		if n.group == &"player":
			var side := _side_from_me(b, n)
			if side != Vector2.ZERO:
				away = side
		if time < best_time or (time == best_time and (away.x < best_away.x or (away.x == best_away.x and away.y < best_away.y))):
			best_time = time
			best_away = away
	if best_time == INF:
		return Vector2.ZERO
	var force := best_away * (b.max_speed * (1.0 - best_time / DODGE_HORIZON))
	var back := BoidsVec.dot(force, vel)
	if brake or back >= 0.0:
		return force
	return force - vel * (back / BoidsVec.norm2(vel))


## _dodge(): the vehicle "b" goes away from me to the side where its path
## (the rule follow: its own line, or its line to go around me) goes past me,
## while I stand, or move along its lane (ALONG_DEG). The result: that
## direction, or Vector2.ZERO when the rule of the library stays (I move
## across its lane, or its path goes within ON_MY_LINE of me).
static func _side_from_me(b: BoidsBoid, me: BoidsNeighbor) -> Vector2:
	var best := INF
	var to := Vector2.ZERO
	var along := Vector2.ZERO
	for r: Dictionary in b.rules:
		# Only the rule follow has the parts of a path.
		if not r.has("parts"):
			continue
		var parts: BoidsPath = r.parts
		for i in parts.lengths.size():
			var a := parts.starts[i]
			var length := parts.lengths[i]
			if length <= 0.0:
				continue
			var d := parts.spans[i] / length
			var p := a + d * clampf((me.pos - a).dot(d), 0.0, length)
			var dist := me.pos.distance_squared_to(p)
			if dist < best:
				best = dist
				to = p - me.pos
				along = d
	if best == INF:
		return Vector2.ZERO
	var speed := me.vel.length()
	if speed >= GIVE_WAY_SPEED and absf(along.cross(me.vel / speed)) > sin(deg_to_rad(ALONG_DEG)):
		return Vector2.ZERO
	var across := to - along * to.dot(along)
	if across.length() < ON_MY_LINE:
		return Vector2.ZERO
	return across.normalized()


## D9: a vehicle near me that has me, or a vehicle that waits, in its line.
## With room at the side in its half of the road, it goes around (dodge);
## with no room, it stops behind. It sounds its horn one time when I am in
## its way (HORN_RANGE).
func _react(v: _Vehicle, pos: Vector2, player: Vector2, delta: float, look := LOOK) -> void:
	var half := routes.half_of(v.edge)
	var line := v.spread * half
	var s := routes.along_near(v.edge, pos, v.s, STEP_REACH)
	var stop := INF
	var passing := INF
	var me_ahead := INF
	var pass_line := INF
	var my_radius := RIDING_RADIUS if _riding else PLAYER_RADIUS
	stop = _give_way(v, s, pos, player, my_radius, RIDING_REACH if _riding else PLAYER_RADIUS)
	for other: Array in _waiting_near(player, my_radius):
		var at: Vector2 = other[0]
		var radius: float = other[1]
		var reach: float = other[3]
		var far := look if other[2] == PLAYER_ID else LOOK
		if at.distance_squared_to(pos) > far * far or other[2] == v.id:
			continue
		if v.leaves and other[2] != PLAYER_ID:
			continue
		var s_at := routes.along_near(v.edge, at, s, far + STEP_REACH)
		var ahead := s_at - s
		if ahead <= -(VEHICLE_REACH + reach):
			if other[2] == PLAYER_ID:
				var keep := _line_past_me(v, routes.side_at(v.edge, at, s_at), radius, -ahead - VEHICLE_REACH - reach, routes.side_at(v.edge, pos, s))
				if keep != INF:
					pass_line = keep
			continue
		var side := routes.side_at(v.edge, at, s_at)
		var in_line := absf(side - line) <= VEHICLE_RADIUS + radius + PASS_GAP
		if other[2] == PLAYER_ID:
			var way := _my_way(v, pos, s, s_at, ahead - VEHICLE_REACH - reach, side, radius, delta)
			if not way[1]:
				passing = minf(passing, way[0])
				var toward := _comes_toward_me(v.edge, s, pos, player, Vector2(_player_vel.x, _player_vel.z), _player_forward if _riding else Vector2.ZERO)
				var place := routes.side_at(v.edge, pos, s)
				pass_line = _pass_line(v, side, radius, half, place, toward)
				if toward:
					pass_line = _room_beside(v, s, side, half, place, pass_line)
			elif ahead > 0.0 and (not _in_my_way(v, s, pos, at, radius, reach) if ahead - reach - VEHICLE_REACH > 0.0 \
					else _beside_my_way(v, pos, at, radius, reach)):
				# I go into its way: it stops behind me, and before the place
				# where my way goes across its body (way[2]). When its box is
				# at my body along the lane, or in my way (D-0035-01), it goes
				# on, out of my way; at the side of my way it stays
				# (_beside_my_way()).
				stop = minf(stop, ahead + minf(way[2], 0.0) - reach - VEHICLE_REACH - STOP_GAP)
		if ahead <= 0.0:
			continue
		if other[2] == PLAYER_ID and (in_line or (absf(side) <= half + radius and _slow_for(v))):
			me_ahead = ahead
		if not in_line:
			continue
		var room := maxf(side - radius + half, half - side - radius)
		if room < 2.0 * VEHICLE_RADIUS + PASS_GAP:
			stop = minf(stop, ahead - reach - VEHICLE_REACH - STOP_GAP)
	v.stop_speed = sqrt(2.0 * BRAKING * maxf(stop, 0.0)) if stop != INF else INF
	v.pass_speed = passing
	_set_limit(v)
	_set_pass_line(v, pass_line if stop == INF else INF)
	if v.leaves and pos.distance_to(player) > BACK_LINE_M:
		v.leaves = false
	if _player_vel.length() > 0.5 or pos.distance_to(v.stands_at) > BACK_STILL_M or half > BACK_HALF:
		v.stands = 0.0
		v.stands_at = pos
	elif pos.distance_to(player) < BACK_LINE_M:
		v.stands += delta
		# A vehicle that leaves does not turn toward me again.
		if v.stands >= BACK_S and (not v.leaves or (pos - player).dot(routes.frame_at(v.edge, pos, s)[1]) < 0.0):
			_turn_back(v, pos)
	if me_ahead < HORN_RANGE and not _goes_over:
		v.wait += delta
		var near := pos.distance_to(player) <= HORN_NEAR
		if v.wait >= HORN_WAIT and not v.honked and (not near or clock - _last_horn >= HORN_GAP):
			v.honked = true
			if near:
				_last_horn = clock
			honked.emit(Vector3(pos.x, v.y_now, pos.y))
	else:
		v.wait = 0.0


## PT-91: a vehicle that turns at the end of its lane, or goes straight on
## across my way (_gives_way_in()), and whose lane goes across my way before
## that end, gives way to me. When its back is not past
## my way CUT_S s before my body comes to its way, it stops before my way. My
## way is my line, and my body, its body, and PASS_GAP to each side. When its
## body is in my way, or when my body is past its way, it goes on. It looks at
## its speed in the turn (TURN_SPEED): it slows down for the turn. PT-91 (my run
## 5 of 2026-12-11, and my probe): Lý Thường Kiệt goes into Ba Cu at 77°, and
## the last 8 m of its lanes are on the asphalt of Ba Cu. A vehicle that
## turned from it into Ba Cu went across my line 7 m before the end of its
## lane, 4 m in front of me, and I rode into it. When it could stop before my
## way, it was 25 m from me, and the rules did not look at me (LOOK). The
## result: the distance to its stop along its lane (m), or INF.
func _give_way(v: _Vehicle, s: float, pos: Vector2, me: Vector2, radius: float, reach: float) -> float:
	if not _gives_way_in(v, s):
		return INF
	var x := _across_me(v, s, pos, me, radius, reach)
	if x.is_empty():
		return INF
	var to_me: float = x[0]
	var to_it: float = x[1]
	var band: float = x[2]
	var band_me: float = x[3]
	var speed: float = x[4]
	if to_it + reach + band_me < 0.0 or to_me - VEHICLE_REACH - band < 0.0:
		return INF
	if to_me - VEHICLE_REACH - band > routes.length(v.edge) - s + (0.0 if v.turns_next else GIVE_WAY_OVER):
		return INF
	if _time_to(v, to_me + VEHICLE_REACH + band) + CUT_S < (to_it - reach - band_me) / speed:
		return INF
	return maxf(to_me - VEHICLE_REACH - band - STOP_GAP, 0.0)


## The time (s) of the vehicle to go "distance" m along its lane: from its
## speed now, faster by GO_ACCEL to the speed of a turn (TURN_SPEED, at most
## 15 % more), or at its speed when it is faster. D-0035-01 (my probe of 500
## rides of PT-91): a vehicle that stood to give way to me started again when
## it could go past my way at the speed of a turn, but from rest it went
## slower, and its box was in my way when I came.
func _time_to(v: _Vehicle, distance: float) -> float:
	var now := v.vel.length()
	var top := clampf(now, TURN_SPEED, TURN_SPEED * 1.15)
	var t_up := (top - now) / GO_ACCEL
	var d_up := (now + top) / 2.0 * t_up
	if distance <= d_up:
		return (sqrt(now * now + 2.0 * GO_ACCEL * distance) - now) / GO_ACCEL
	return t_up + (distance - d_up) / top


## True when the vehicle gives way to me (_give_way()): the end of its lane is
## less than GIVE_WAY_LOOK m in front of it, and it turns at that end, or its
## lane goes across my way (GIVE_WAY_SIN) while I move. D-0035-01 (report 0035,
## PT-91, my probe of 500 rides): a vehicle that went straight on along Trần
## Hưng Đạo across Ba Cu did not give way to me. It went across my line 1 s
## before me, slower in the junction, and I rode into it.
## The start of a lane counts too (GIVE_WAY_OVER): the second half of Ba Cu is there for a vehicle that goes across it. PT-91 against
## the stream, 2026-12-28: at Trần Hưng Đạo a scooter went across in front of me at 28 km/h, and did not look at me (2 of 23 days
## of the traffic with the older rules, and 4 of 23 with these).
func _gives_way_in(v: _Vehicle, s: float) -> bool:
	var at_end := routes.length(v.edge) - s < GIVE_WAY_LOOK
	if not at_end and s > GIVE_WAY_OVER:
		return false
	if v.turns_next and at_end:
		return true
	var mine := Vector2(_player_vel.x, _player_vel.z)
	var speed := mine.length()
	return speed >= GIVE_WAY_SPEED and absf(routes.tangent_at(v.edge, s).cross(mine / speed)) >= GIVE_WAY_SIN


## PT-91: where my way goes across the lane of the vehicle at "pos" ("s" along
## its lane), while I move at GIVE_WAY_SPEED or more and its lane is at
## GIVE_WAY_SIN or more to my way. My way is my line, and my body, its body,
## and PASS_GAP to each side. The result: [the distance along its lane from
## its place to my line, the distance along my way from me to its line, the
## half of my way along its lane, the half of its way along my way, my speed],
## or [] when my way does not go across its lane.
func _across_me(v: _Vehicle, s: float, pos: Vector2, me: Vector2, radius: float, reach: float) -> Array:
	var mine := Vector2(_player_vel.x, _player_vel.z)
	var speed := mine.length()
	if speed < GIVE_WAY_SPEED:
		return []
	var dir := mine / speed
	var d := routes.tangent_at(v.edge, s)
	var sin_a := d.cross(dir)
	if absf(sin_a) < GIVE_WAY_SIN:
		return []
	var cos_a := absf(d.dot(dir))
	var rel := me - pos
	var gap := VEHICLE_RADIUS + radius + PASS_GAP
	return [rel.cross(dir) / sin_a, rel.cross(d) / sin_a, (gap + reach * cos_a) / absf(sin_a),
			(gap + VEHICLE_REACH * cos_a) / absf(sin_a), speed]


## D-0035-01: true when the middle of the vehicle is in the path of my body
## (my body and its body to each side of my line), in front of me, while I
## move across its lane (_across_me()). Then it goes on, out of my way, and
## does not stop for me (_react()): a stop there keeps its box in front of me.
## A vehicle at the edge of the path stops there. Report 0035 (PT-91, CI run
## 50568212692, part 11): a vehicle that turned from Ba Cu into Trần Hưng Đạo
## in front of me, or went across Ba Cu on it, stopped for me with its box in
## my way. It started again slowly when I was 1 m from it, and I rode into it.
func _in_my_way(v: _Vehicle, s: float, pos: Vector2, me: Vector2, radius: float, reach: float) -> bool:
	if _across_me(v, s, pos, me, radius, reach).is_empty():
		return false
	var dir := Vector2(_player_vel.x, _player_vel.z).normalized()
	var rel := pos - me
	return absf(rel.cross(dir)) < radius + VEHICLE_RADIUS and rel.dot(dir) > -reach


## D-0035-05: true when the box of the vehicle at "pos", at its heading, is at
## the side of the path of my body, and not past me along my way. It waits
## there until I am past it. My probe of the rides on Ba Cu (6 m wide halves):
## a vehicle that turned into Trần Hưng Đạo (104° to Ba Cu) stopped 1.3 m to
## the side of my line. The point of its lane nearest to me came nearer to it
## with each step of mine, until its box was "at my body" along the lane while
## I was 2.7 m behind it. It started again, across my line, and I rode into it.
func _beside_my_way(v: _Vehicle, pos: Vector2, me: Vector2, radius: float, reach: float) -> bool:
	var mine := Vector2(_player_vel.x, _player_vel.z)
	if mine.length() < GIVE_WAY_SPEED:
		return false
	var dir := mine.normalized()
	var rel := pos - me
	return absf(rel.cross(dir)) > radius + _box_across(v.h_now, dir) and rel.dot(dir) > -(reach + VEHICLE_REACH)


## PT-91: how a vehicle at "pos" meets me when it comes to me. "gap" is the
## distance along its lane from its box to my body, "side" my place across
## its lane. Its way across the lane is from its line to its place now, and
## the two bodies and PASS_GAP more to each side. When I am in its way, or
## come into it before its body is past me (I walk or ride across its lane),
## it slows down (BRAKING) to PASS_SPEED faster than me at my body. The speed
## holds for all the frame (delta s): it is the speed at the gap at the end
## of the frame. When I go across its lane, my way goes across the place of
## its body at a distance along its lane from the point of the lane nearest
## to me: at an angle to its lane, that point is not the place where I go
## across. PT-91 (my runs of 2026-12-11): Trần Hưng Đạo goes across Ba Cu at
## 104°. While I rode along Ba Cu, the point of its lane nearest to me was 2 m
## past the place where I went across it. A vehicle on Trần Hưng Đạo stopped
## for me with its box in my way, and I rode into it. The result: [its
## highest speed (INF when it does not slow down), true when I go across its
## lane into its way (I am not past it), the distance along its lane from the
## point nearest to me to the place where I go across its body (0 when I do
## not go across it)].
func _my_way(v: _Vehicle, pos: Vector2, s: float, s_at: float, gap: float, side: float, radius: float, delta: float) -> Array:
	var d := routes.tangent_at(v.edge, s_at)
	var mine := Vector2(_player_vel.x, _player_vel.z)
	var along := mine.dot(d)
	var across := mine.dot(Vector2(-d.y, d.x))
	var closing := maxf(v.vel.length() - maxf(along, 0.0), 0.0)
	var time := minf(maxf(gap, 0.0) / maxf(closing, 1.0), PASS_HORIZON) + PASS_BESIDE
	var band := VEHICLE_RADIUS + radius + PASS_GAP
	var line := v.spread * routes.half_of(v.edge)
	var place := routes.side_at(v.edge, pos, s)
	var lo := minf(line, place) - band
	var hi := maxf(line, place) + band
	var then := side + across * time
	if maxf(side, then) < lo or minf(side, then) > hi:
		return [INF, false, 0.0]
	var into := absf(across) > absf(along) and ((across > 0.0 and side < hi) or (across < 0.0 and side > lo))
	var gap_then := gap - closing * delta
	var to_body := along * (place - side) / across if into else 0.0
	return [maxf(along, 0.0) + sqrt(PASS_SPEED * PASS_SPEED + 2.0 * BRAKING * maxf(gap_then, 0.0)), into, to_body]


## PT-91: the line of a vehicle that goes around me (m from the middle of
## its lane), or INF when it has its own line. When I am in its line (the
## band of the two bodies and PASS_GAP) and its back is not past me, its line goes
## to my side where it already is, PASS_LINE_GAP past the band, or to my
## other side when that side has no room. The rule follow then takes it to
## that line while it is still up to LOOK m from me, so that it is parallel
## to my body when it is at my side. A turn near me (dodge) took the corner
## of its box into my scooter (CI: -0.29 m against the stream).
## "My side where it already is" is the side of its body ("place", m from
## the middle of its lane) when its body is out of the band; in the band, the
## side of its line. PT-91 (my run of 2026-12-10): a vehicle that turned into
## Ba Cu from Lê Lợi came into the lane on my right, and its own line was on
## my left. Its line to go around me went to my left, and it went across my
## line 2 m in front of my scooter while I started from rest: a bump. Also
## when I am not in its line, a vehicle whose body is on my other side from
## its own line goes around me on the side of its body (it came straight
## through the junction on my left, and its own line was on my right).
## D-0035-01 (my probe of 500 rides of PT-91): a vehicle whose line to go
## around me is on my other side from its own line keeps it while it is
## beside me, also when the two lines are out of the band. Its body was in
## the band, at my side, and it went across my line to its own line.
## A vehicle that comes toward me ("toward", _comes_toward_me()) takes the
## side of its body also in the band, when its body is more than ON_MY_LINE
## from my line. When its own line is on my other side, it goes around me on
## the side of its body. It does not go across my line in front of me
## (_out_of_my_band()). In my probes of PT-91, such a vehicle came out of a
## turn into the band and went to its own line on my other side. The rule of
## my band held it on my line, and I rode into it.
func _pass_line(v: _Vehicle, side: float, radius: float, half: float, place: float, toward := false) -> float:
	var band := VEHICLE_RADIUS + radius + PASS_GAP
	var line := v.spread * half
	var now := line if v.pass_line == INF else v.pass_line
	var across := _goes_across(side, band, line, place) \
			or (toward and absf(place - side) > ON_MY_LINE and signf(line - side) != signf(place - side))
	if absf(side - line) > band and absf(side - now) > band and signf(line - side) == signf(now - side) and not across:
		return INF
	var need := 2.0 * VEHICLE_RADIUS + PASS_GAP
	var low_room := side - radius + half
	var high_room := half - side - radius
	var low := (place if absf(place - side) > band or (toward and absf(place - side) > ON_MY_LINE) else now) < side
	if (low and low_room < need) or (not low and high_room < need):
		low = not low
	if (low and low_room < need) or (not low and high_room < need):
		return INF
	var to := side - band - PASS_LINE_GAP if low else side + band + PASS_LINE_GAP
	return clampf(to, -half + VEHICLE_RADIUS, half - VEHICLE_RADIUS)


## D-0035-07 (PT-91 in CI run 51103396381: a box touched my scooter against
## the stream, -0.05 m): more vehicles come toward me side by side now. The two
## went around me on the same side, and the inner one had no room: the outer
## one stayed at the edge of my band, or it came back from the curb to the line
## of _pass_line(), and separation pushed the inner one back into my way (2 of
## 720 rides of my probe). "line" is the line of _pass_line() ("place", "side",
## and "half" as there; INF: its own line). A vehicle with another one beside
## it (BESIDE_M), nearer to my line and on the same side of me, goes to the edge
## of its half of the road. A vehicle farther from me than its line stays there.
func _room_beside(v: _Vehicle, s: float, side: float, half: float, place: float, line: float) -> float:
	var goes := v.spread * half if line == INF else line
	var out := signf(goes - side)
	if signf(place - side) != out:
		return line
	for w: _Vehicle in _cars.values():
		if w == v or w.edge != v.edge or w.place == INF or absf(w.s - s) > BESIDE_M:
			continue
		var its_line := w.place if w.pass_line == INF else w.pass_line
		if signf(its_line - side) == out and (w.place - side) * out < (place - side) * out:
			return out * (half - VEHICLE_RADIUS)
	if line != INF and absf(place - side) > absf(line - side):
		return clampf(place, -half + VEHICLE_RADIUS, half - VEHICLE_RADIUS)
	return line


## PT-91: the line that a vehicle past me keeps ("past": m from the front of
## my body to its back), or INF when it goes to its own line. A vehicle that
## went around me keeps its line to go around me. It goes back to its own
## line PASS_PAST m past my body; when its own line goes across my line (in
## the band of the two bodies and PASS_GAP, or on my other side), my speed
## for CUT_S s more. In CI run 531 a vehicle went back to its own line at once
## when its back was past the front of my scooter: it went across my line at
## an angle, slower than me along the lane, and I rode into it. A vehicle with
## no line to go around me, whose body is out of the band and whose own line
## goes across my line, keeps a line at the side of its body (PASS_LINE_GAP
## past the band) for the same time (PT-91, my run of 2026-12-10: a vehicle
## that came from a junction on my left went to its line on my right 2 m in
## front of my scooter).
## Plan 0032, Q9 (my probe of 360 rides on the new line of Ba Cu): while I
## started from rest, two vehicles that had gone around me came to my line from
## its two sides and stopped there side by side, 5 m in front of me. No rule
## took them away, and I rode into one (-0.06 m). A vehicle in my band that I
## come to in less than LEAVE_LOOK_S now takes a line at the side of its body.
func _line_past_me(v: _Vehicle, side: float, radius: float, past: float, place: float) -> float:
	var half := routes.half_of(v.edge)
	var line := v.spread * half
	var band := VEHICLE_RADIUS + radius + PASS_GAP
	var keep := v.pass_line
	if keep == INF:
		var mine := Vector2(_player_vel.x, _player_vel.z)
		var closing := mine.length() - v.vel.dot(mine.normalized())
		var caught := mine.length() >= GIVE_WAY_SPEED and absf(place - side) <= band and past < closing * LEAVE_LOOK_S
		if not caught and not _goes_across(side, band, line, place):
			return INF
		keep = clampf(side + signf(place - side) * (band + PASS_LINE_GAP), -half + VEHICLE_RADIUS, half - VEHICLE_RADIUS)
	var across := absf(side - line) <= band or signf(line - side) != signf(keep - side)
	var clear := _clear_past(v, Vector2(_player_vel.x, _player_vel.z)) if across else PASS_PAST
	return keep if past < clear else INF


## PT-91: how far the back of a vehicle in front of me must be past my front
## before it comes into my band (m): PASS_PAST, my speed for CUT_S s, and the
## speed with which I come nearer to it for CATCH_S s. A vehicle that turns at
## the end of its lane goes at TURN_SPEED in the turn. PT-91 (my runs of
## 2026-12-11): a vehicle went around me and came back to my line 10.5 m in
## front of me. Then it went slower for its turn into Lý Thường Kiệt (5.2 m/s,
## I rode at 6.9 m/s), and I rode into its back.
## Plan 0032, Q9 (my probe of 180 rides): its speed is its speed now, not the
## most that it can have. A vehicle 7 m in front of me at the side of my band had
## 9.3 m/s as its most, but it went at 5.8 m/s. The rule let it come in, the
## vehicle at its side pushed it to my line, and I rode into its back (-0.16 m).
func _clear_past(v: _Vehicle, mine: Vector2) -> float:
	var its := minf(v.limit, v.vel.length())
	if v.next >= 0 and routes.length(v.edge) - v.s < NEAR_JUNCTION + LOOK and _turns(v.edge, v.next):
		its = minf(its, TURN_SPEED * 1.15)
	var me := mine.length()
	return PASS_PAST + me * CUT_S + maxf(me - its, 0.0) * CATCH_S


## True when the body of a vehicle ("place") is out of my band and its way to
## its own line ("line") goes across my line ("side"): its line is in my band
## or on my other side.
static func _goes_across(side: float, band: float, line: float, place: float) -> bool:
	return absf(place - side) > band and (absf(line - side) <= band or signf(line - side) != signf(place - side))


## Gives the vehicle its line to go around me (or its own line again) when it
## changes by more than PASS_LINE_STEP.
func _set_pass_line(v: _Vehicle, line: float) -> void:
	if line == v.pass_line or (line != INF and v.pass_line != INF and absf(line - v.pass_line) < PASS_LINE_STEP):
		return
	v.pass_line = line
	sim.update(v.id, {"rules": _rules(v)})


## D9, PT-91: how far ahead a vehicle looks for me (m): LOOK, and more when
## I come toward it, by my speed toward it for PASS_HORIZON s. Against the
## stream we come together at about 10 m/s: with LOOK alone, a vehicle came
## to its line to go around me too late, and its box was still turning when
## it was at my side.
func _look(v: _Vehicle) -> float:
	var to := v.vel.normalized() if v.vel.length() > 0.1 else Vector2.ZERO
	return LOOK + maxf(-Vector2(_player_vel.x, _player_vel.z).dot(to), 0.0) * PASS_HORIZON


## True when I go slower than HORN_SLOW in the direction of the vehicle.
func _slow_for(v: _Vehicle) -> bool:
	var to := v.vel.normalized() if v.vel.length() > 0.1 else Vector2.ZERO
	return Vector2(_player_vel.x, _player_vel.z).dot(to) < HORN_SLOW


## Me and the vehicles near me that wait: [pos, radius, id, reach along a line] each.
func _waiting_near(player: Vector2, my_radius: float) -> Array:
	if _waiting_list.is_empty():
		_waiting_list = [[player, my_radius, PLAYER_ID, RIDING_REACH if _riding else PLAYER_RADIUS]]
		for k in _ids.size():
			var v: _Vehicle = _cars.get(_ids[k])
			if v != null and v.stop_speed != INF:
				var i := k * TownSim.PACKED
				_waiting_list.append([Vector2(_values[i], _values[i + 1]), VEHICLE_RADIUS, v.id, VEHICLE_REACH])
	return _waiting_list


## Gives the boid of the vehicle its highest speed when it changes.
func _set_limit(v: _Vehicle) -> void:
	var limit := _max_speed(v)
	if absf(limit - v.limit) > 0.2 or (limit == 0.0) != (v.limit == 0.0):
		v.limit = limit
		sim.update(v.id, {"max_speed": limit})


## A new vehicle at the distance s of a lane. False when another vehicle or
## I am near that point.
## "next": the lane that it takes after its lane, or -1 (it picks one).
func _add(edge: int, s: float, check_near := true, next := -1, spread := rng.randf_range(-SPREAD, SPREAD)) -> bool:
	var d := routes.tangent_at(edge, s)
	var at := routes.point_at(edge, s) + Vector2(-d.y, d.x) * spread * routes.half_of(edge)
	if check_near and sim.has_near(at, 4.0):
		return false
	# A van is 5.6 m long: a motorbike 4 m behind its middle was 0.2 m behind it, and touched it in the next steps.
	for wide: _Vehicle in _wide:
		var gap := wide.reach + VEHICLE_REACH + (3.0 if check_near else 1.0)
		if wide.at.distance_squared_to(at) < gap * gap:
			return false
	if keep_out.is_valid() and keep_out.call(at) != at:
		return false
	if not _free_of_still(at, VEHICLE_REACH + 1.5):
		return false
	if _player != Vector3.INF and at.distance_to(Vector2(_player.x, _player.z)) < 15.0:
		return false
	var v := _Vehicle.new()
	v.kind = _pick_kind(edge, s)
	v.pace = rng.randf()
	var row := _rows[v.kind]
	if row.has("class") and _forced < 0 and _in_a_jam():
		v.kind = _two_wheeler()
		row = {}
	if row.has("class"):
		if _add_wide(v, row, edge, s, check_near):
			return true
		# A vehicle that somebody asked for (put()) does not become a motorbike.
		if v.wide != null or _forced >= 0:
			return false
		v.kind = _two_wheeler()
		row = {}
	v.id = _next_id
	_next_id += 1
	v.rider = rng.randi() % TrafficView.RIDERS.size()
	if row.is_empty():
		v.with = TrafficTable.pick_with(table, WideModel.people_of(TrafficView.WITH), minute, rng.randf(), rng.randf()) \
				if _forced_with == -2 else _forced_with
	elif row.has("goods"):
		# Plan 0038, R7: a bicycle with a large load behind its rider.
		var parts := WideModel.goods_of(TrafficView.VEHICLES[v.kind]).map(func(one: Dictionary) -> float: return one.part)
		v.goods = TrafficTable.pick_goods(row, parts, _near_market(at), rng.randf(), rng.randf())
	v.paint = Parked.pick_color(rng, TrafficView.VEHICLES[v.kind]) if row.is_empty() \
			else TrafficTable.pick_paint(row, rng.randf(), rng.randf())
	# A bicycle is near the curb.
	v.spread = spread if row.is_empty() else absf(spread) * 0.5 + SPREAD * 0.5
	v.edge = edge
	if not _forced_way.is_empty():
		v.plan = (_forced_way[1] as PackedInt32Array).duplicate()
	v.next = next if next >= 0 else _pick_next(v)
	v.turns_next = v.next >= 0 and _turns(edge, v.next)
	v.s = s
	v.speed = _speed_of(v)
	v.brake = (routes.ends_at_junction(edge) and s > routes.length(edge) - NEAR_JUNCTION) \
			or (routes.starts_at_junction(edge) and s < NEAR_JUNCTION)
	v.y_now = routes.height_at(edge, s)
	v.y_last = v.y_now
	v.limit = _max_speed(v)
	v.h_now = d
	v.h_last = d
	v.h_show = d
	# Its place until it shows (the next frame).
	v.render = Vector3(at.x, v.y_now, at.y)
	# PT-94: with no checks of the options.
	var boid := BoidsBoid.new()
	boid.id = v.id
	boid.pos = at
	boid.vel = d * v.speed
	boid.group = &"vehicle"
	boid.max_speed = v.limit
	boid.max_force = 6.0
	boid.perception = 12.0
	boid.body = _boid_body
	sim.add_boid(boid)
	_new_ones.append([v, boid])
	_keep(v)
	return true


## PT-94: the rules of the vehicles that came in this frame, in the thread of the simulation before its steps. To make the line of one
## vehicle took 0.03 ms of the main thread, and at one frame in a second two vehicles come in each frame (2026-12-30).
func _give_new_rules() -> void:
	for one: Array in _new_ones:
		(one[1] as BoidsBoid).set_option("rules", _rules(one[0]))
	_new_ones.clear()


## The next lane of a two-wheeler: the one of its way (call_past()), or any one.
func _pick_next(v: _Vehicle) -> int:
	if not v.plan.is_empty():
		var lane := v.plan[0]
		v.plan = v.plan.slice(1)
		if lane in routes.next_of(v.edge):
			return lane
		v.plan = PackedInt32Array()
	return routes.pick_next(v.edge, rng.randf())


func _keep(v: _Vehicle) -> void:
	_cars[v.id] = v
	_of_kind[v.kind] += 1
	if v.wide != null:
		_wide.append(v)
		_rails.append(v.wide)
		v.wide.others = _rails


## The class of the ways of a vehicle with its goods: its own one, or that of a longer vehicle.
func _class_with(its_class: String, length: float, with_goods: float) -> String:
	if with_goods <= length + LONG_GOODS_M:
		return its_class
	return table["very_long"] if with_goods > VERY_LONG_M else table["long"]


## Puts one vehicle of a kind on a lane, for a play test (PT-106): its number, or -1 when it has no room there.
## goods: the number of its goods, -1 for none, or -2 for the shares of data/traffic.json. spread: its place from the middle of the
## lane (0) to the curb (1).
func put(vehicle: String, edge: int, s: float, goods := -2, spread := 0.0) -> int:
	_forced = TrafficView.VEHICLES.find(vehicle)
	_forced_goods = goods
	var ok := _forced >= 0 and _add(edge, s, true, -1, spread)
	_forced = -1
	_forced_goods = -2
	return _next_id - 1 if ok else -1


## Plan 0038, R8: a taxi comes to a place at the curb: the lane "edge", "s" m along it. It starts CALL_M away on a way to
## that place, where I do not see it. "stops" false: it has guests, and goes past. Returns its number, or -1 when none can come now.
func call_taxi(edge: int, s: float, stops := true, forward := Vector3.ZERO, vehicle := TAXI_KIND) -> int:
	if ways == null or not ways.allows("car", edge):
		return -1
	return _call("car", edge, s, forward, func(lane: int, at: float, plan: PackedInt32Array) -> int:
		_forced_way = [[edge, s] if stops else [], plan, true]
		var id := put(vehicle, lane, at)
		_forced_way = []
		return id)


## Plan 0038, R12: a vehicle with a load ("goods") or with the persons "with" behind its rider (-1: none) comes from a place
## that I do not see and goes past "me", on a lane at most "near" m from me. Returns its number, or -1 when none can come now.
func call_past(vehicle: String, goods: int, with: int, me: Vector2, near: float, forward := Vector3.ZERO) -> int:
	var kind := TrafficView.VEHICLES.find(vehicle)
	if kind < 0:
		return -1
	var row := _rows[kind]
	var its_class: String = row.get("class", "")
	if goods >= 0 and its_class != "":
		var size := Vector3(row.size[0], row.size[1], row.size[2])
		its_class = _class_with(its_class, size.z, WideModel.size_with(vehicle, size, goods).z)
	# The nearest place of each lane beside me, the nearest lane first.
	var beside := {}
	for sample: Array in routes.samples_in(me, 0.0, near):
		var lane := int(sample[0])
		var far := routes.point_at(lane, sample[1]).distance_to(me)
		if not routes.is_hem(lane) and (its_class == "" or (ways != null and ways.allows(its_class, lane))) \
				and (not beside.has(lane) or far < float(beside[lane][0])):
			beside[lane] = [far, lane, sample[1]]
	var lanes: Array = beside.values()
	lanes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for one: Array in lanes.slice(0, 4):
		var id := _call(its_class, one[1], one[2], forward, func(lane: int, at: float, plan: PackedInt32Array) -> int:
			_forced_way = [[], plan, false]
			_forced_with = with
			var number := put(vehicle, lane, at, goods)
			_forced_way = []
			_forced_with = -2
			return number)
		if id >= 0:
			return id
	return -1


## The ways to a place (the lane "edge", "s" m along it) for a class of wide vehicle, or for a two-wheeler (""). It tries the places
## CALL_M before that place where I do not see a vehicle come, the nearest one first: "start" gets the lane, the distance along
## it, and the lanes after it, and it gives the number of the new vehicle, or -1.
func _call(its_class: String, edge: int, s: float, forward: Vector3, start: Callable) -> int:
	# The ways to the place, from their end to their start: [the lane, its first m on the way, the lanes after it].
	var before := {}
	for sample: Array in routes.samples_in(routes.point_at(edge, s), 0.0, CALL_M.y):
		var lane := int(sample[0])
		if not before.has(lane) and (its_class == "" or ways.allows(its_class, lane)):
			before[lane] = PackedInt32Array()
	for lane: int in before.keys():
		for to in (routes.next_of(lane) if its_class == "" else ways.next_of(its_class, lane)):
			if before.has(to):
				before[to] = before[to] + PackedInt32Array([lane])
	var look := Vector2(forward.x, forward.z)
	var open := [[edge, 0.0, PackedInt32Array()]]
	var end := s
	while not open.is_empty():
		var one: Array = open.pop_front()
		var lane: int = one[0]
		var long := routes.length(lane) if lane != edge or not (one[2] as PackedInt32Array).is_empty() else end
		var way := maxf(float(one[1]) + 8.0, CALL_M.x) - 12.0
		while way + 12.0 <= CALL_M.y:
			way += 12.0
			var at := long - (way - float(one[1]))
			if at < 6.0:
				break
			var from := Vector3(routes.point_at(lane, at).x, routes.height_at(lane, at), routes.point_at(lane, at).y)
			# A way that turns back starts beside its end.
			if routes.point_at(lane, at).distance_to(routes.point_at(edge, s)) < CALL_NEAR_M:
				continue
			if sees.is_valid() and _eye != Vector3.INF \
					and _in_sight(_eye, look, from, routes.tangent_at(lane, at), VEHICLE_REACH if its_class == "" else CALL_HALF_M):
				continue
			var id: int = start.call(lane, at, one[2])
			if id >= 0:
				return id
		if float(one[1]) + long < CALL_M.y and (one[2] as PackedInt32Array).size() < 6:
			for lane_before: int in before.get(lane, PackedInt32Array()):
				if lane_before != edge:
					open.append([lane_before, float(one[1]) + long, PackedInt32Array([lane]) + (one[2] as PackedInt32Array)])
	return -1


## The street where a vehicle is now ("": none).
func street_of(id: int) -> String:
	var v: _Vehicle = _cars.get(id)
	return routes.name_of(v.edge) if v != null else ""


## The place where a vehicle shows now: its Transform3D, or an empty one.
func shown_at(id: int) -> Transform3D:
	var v: _Vehicle = _cars.get(id)
	if v == null:
		return Transform3D()
	# A new vehicle does not show before the next step: its place is known.
	return v.shown.at if v.shown != null else Transform3D(Basis(), v.render if v.render != Vector3.INF else Vector3(v.at.x, v.y_now, v.at.y))


## The kind of a new vehicle on a lane (R14).
func _pick_kind(edge: int, s: float) -> int:
	if _forced >= 0:
		return _forced
	var street := routes.name_of(edge)
	var place := TrafficTable.place_of(table, routes.type_of(edge), routes.is_hem(edge), street)
	var id := _pick_vehicle(place, _near_market(routes.point_at(edge, s)))
	var kind := maxi(0, TrafficView.VEHICLES.find(id))
	var row := _rows[kind]
	if row.is_empty():
		return kind
	if row.has("streets") and street not in row.streets:
		return _two_wheeler()
	var limit := TrafficTable.most_of(table, id)
	if limit >= 0 and _of_kind[kind] >= limit:
		return _two_wheeler()
	if row.has("class") and (ways == null or not ways.allows(row["class"], edge) \
			or _across(edge) < float(table.wide[row["class"]].get("start_m", 0.0))):
		return _two_wheeler()
	return kind


## TrafficTable.pick_vehicle() with the shares of this minute, which it makes one time (PT-94).
func _pick_vehicle(place: String, market: bool) -> String:
	if int(minute) != _shares_minute:
		_shares_minute = int(minute)
		_shares.clear()
	var key := place + ("+" if market else "")
	if not _shares.has(key):
		_shares[key] = TrafficTable.shares(table, place, minute, market)
	var r := rng.randf()
	var total := 0.0
	for one: Array in _shares[key]:
		total = one[1]
		if r < total:
			return one[0]
	return TrafficTable.pick_two_wheeler(table, (r - total) / maxf(1.0 - total, 0.001))


## The width of the road of a lane (m).
func _across(edge: int) -> float:
	return routes.half_of(edge) * (2.0 if routes.is_oneway(edge) else 4.0)


func _two_wheeler() -> int:
	return maxi(0, TrafficView.VEHICLES.find(TrafficTable.pick_two_wheeler(table, rng.randf())))


func _near_market(at: Vector2) -> bool:
	var markets: Dictionary = table.get("markets", {})
	var near := float(markets.get("near_m", 0.0))
	for m: Array in markets.get("at", []):
		if at.distance_squared_to(Vector2(m[0], m[1])) < near * near:
			return true
	return false


## True when JAM_MOST of the wide vehicles stand (PT-92: at 17:00 ten cars and trucks each minute came to one small junction,
## where they go through one after the other). Then no other one comes until they go on.
func _in_a_jam() -> bool:
	var stand := 0
	for wide: _Vehicle in _wide:
		if wide.wide != null and wide.wide.stands > JAM_S:
			stand += 1
	return stand >= JAM_MOST


## R15: a new wide vehicle. False with no "wide" in the vehicle when it has no way from there, and false
## with "wide" when another body is there.
func _add_wide(v: _Vehicle, row: Dictionary, edge: int, s: float, check_near: bool) -> bool:
	var size := Vector3(row.size[0], row.size[1], row.size[2])
	var wide := WideVehicle.new()
	wide.kind_class = row["class"]
	wide.size = size
	wide.base = float(table.wide[wide.kind_class].wheelbase)
	wide.chance = rng.randf
	var id := TrafficView.VEHICLES[v.kind]
	# Plan 0037, R21: the box has the size of the goods, and the vehicle goes slower with them.
	var parts := WideModel.goods_of(id).map(func(one: Dictionary) -> float: return one.part)
	v.goods = TrafficTable.pick_goods(row, parts, _near_market(routes.point_at(edge, s)), rng.randf(), rng.randf())
	if _forced_goods > -2:
		v.goods = _forced_goods
	if v.goods >= 0:
		var with_goods := WideModel.size_with(id, size, v.goods)
		var its_class := _class_with(wide.kind_class, size.z, with_goods.z)
		if its_class != wide.kind_class and not ways.allows(its_class, edge):
			v.goods = -1
		else:
			size = with_goods
			wide.size = size
			if its_class != wide.kind_class:
				wide.kind_class = its_class
				wide.base = float(table.wide[wide.kind_class].wheelbase)
	var slower := float(table.get("goods_speed", 1.0)) if v.goods >= 0 else 1.0
	for hem in 2:
		var speeds := TrafficTable.speed_range(table, hem == 1, id) * slower
		if hem == 1:
			wide.cruise_hem = lerpf(speeds.x, speeds.y, v.pace)
		else:
			wide.cruise = lerpf(speeds.x, speeds.y, v.pace)
	if not _forced_way.is_empty():
		# [its place to stop, or [], the lanes of its way, true for a taxi].
		wide.halt = _forced_way[0]
		# Its own list: a vehicle takes lanes off it at its start, and the next try of _call() has to have them all (a taxi did not
		# come, test_sidewalk_ride, 2026-12-26).
		wide.plan = (_forced_way[1] as PackedInt32Array).duplicate()
	if not wide.start(routes, ways, edge, s):
		return false
	v.wide = wide
	v.size = size
	v.reach = size.z / 2.0
	for other: _Vehicle in _cars.values():
		var at := other.at if other.at != Vector2.INF else Vector2(other.render.x, other.render.z)
		var gap := v.reach + other.reach + 3.0
		if check_near and at.distance_squared_to(wide.pos) < gap * gap:
			return false
	if _player != Vector3.INF and wide.pos.distance_to(Vector2(_player.x, _player.z)) < 18.0:
		return false
	# Not so near behind a parked vehicle that it cannot turn out (PT-92: a van that came there stood for 60 s).
	if not _free_of_still(wide.pos, v.reach + 1.0) \
			or _forced < 0 and not _free_of_still(wide.pos + wide.heading * WideVehicle.STOP_PARKED, v.reach + 1.0):
		return false
	v.id = _next_id
	_next_id += 1
	wide.id = v.id
	v.rider = rng.randi() % 1000
	v.paint = TrafficTable.pick_paint(row, rng.randf(), rng.randf())
	if not _forced_way.is_empty() and _forced_way[2]:
		v.paint = Color(1.0, 1.0, 1.0, TrafficTable.TAXI if rng.randf() < 0.5 else TrafficTable.TAXI_GREEN)
	v.edge = wide.edge
	v.next = wide.next
	v.s = wide.s
	v.speed = wide.cruise_hem if routes.is_hem(edge) else wide.cruise
	wide.speed = v.speed
	v.limit = v.speed
	v.at = wide.pos
	v.h_now = wide.heading
	v.h_last = v.h_now
	v.h_show = v.h_now
	_set_slope(v)
	v.y_last = v.y_now
	v.slope_last = v.slope_now
	v.render = Vector3(wide.pos.x, v.y_now, wide.pos.y)
	v.vel = wide.heading * wide.speed
	var boid := BoidsBoid.new()
	boid.id = v.id
	boid.pos = wide.pos
	boid.vel = v.vel
	boid.group = &"wide"
	boid.max_speed = MAX_SPEED
	boid.max_force = 6.0
	boid.perception = 1.0
	sim.add_boid(boid)
	_keep(v)
	return true


func _remove(v: _Vehicle) -> void:
	v.removed = true
	sim.remove(v.id)
	_cars.erase(v.id)
	_of_kind[v.kind] -= 1
	if v.wide != null:
		_wide.erase(v)
		_rails.erase(v.wide)
	removed += 1


func _clear() -> void:
	for id: int in _cars.keys():
		_remove(_cars[id])
	_there.clear()
	_there_at.clear()


# --- The vehicles that stand still (plan 0037, step 5) ---------------------------

## Takes the parked vehicles and the waiting xích lô near the eye. A row of xích lô changes its place with the
## sun only when I cannot see it, or when it is far.
func _update_still(eye: Vector3, look: Vector2, jumped: bool) -> void:
	if standing == null:
		return
	var at := Vector2(eye.x, eye.z)
	for v in _left:
		if v.edge < 0 and at.distance_squared_to(v.at) < STILL_M * STILL_M:
			_put_on_lanes(v)
	var now := int(minute / 5.0)
	if not jumped and at.distance_squared_to(_still_eye) < STILL_STEP_M * STILL_STEP_M and now == _still_minute:
		return
	_still_eye = at
	_still_minute = now
	var stays := {}  # the group -> the part of the day of its row that stays
	for i: int in _still.keys():
		var v: _Vehicle = _still[i]
		var d := at.distance_to(v.at)
		var goes := d > STILL_M + STILL_STEP_M * 2.0
		if not goes and not standing.is_there(i, minute):
			goes = jumped or d > STILL_CHANGE_M or not sees.is_valid() or not _in_sight(eye, look, standing.rows[i].at, standing.rows[i].heading)
		if goes:
			_still.erase(i)
			(_still_on[standing.rows[i].edge] as Array).erase(v)
		elif standing.rows[i].group >= 0:
			stays[standing.rows[i].group] = standing.rows[i].part
	for i in standing.near(at, STILL_M):
		var row := standing.rows[i]
		if _still.has(i) or _still.size() >= STILL_MOST or not standing.is_there(i, minute) \
				or stays.get(row.group, row.part) != row.part or row.edge >= routes.count:
			continue
		var v := _new_still(i, row)
		if v == null or not jumped and _touches_a_car(v):
			continue
		_still[i] = v
		if not _still_on.has(row.edge):
			_still_on[row.edge] = [] as Array[_Vehicle]
		(_still_on[row.edge] as Array).append(v)


func _new_still(i: int, row: Standing.Row) -> _Vehicle:
	var v := _Vehicle.new()
	v.kind = TrafficView.VEHICLES.find(row.kind)
	if v.kind < 0 or not _rows[v.kind].has("size"):
		return null
	var numbers := RandomNumberGenerator.new()
	numbers.seed = hash([row.kind, i])
	var some: Array = _rows[v.kind].size
	v.id = STILL_ID + i
	v.size = Vector3(some[0], some[1], some[2])
	v.reach = v.size.z / 2.0
	v.edge = row.edge
	v.s = row.s
	v.at = Vector2(row.at.x, row.at.z)
	v.h_now = row.heading
	v.h_last = row.heading
	v.h_show = row.heading
	v.render = Vector3(row.at.x, routes.height_at(row.edge, row.s), row.at.z)
	for tries in 8:
		v.paint = TrafficTable.pick_paint(_rows[v.kind], numbers.randf(), numbers.randf())
		# A taxi waits at its own places (plan 0038).
		if v.paint.a > 0.9:
			break
	# Plan 0037, R20: some of the mini trucks along the curb have goods that are not longer than the truck.
	if row.group < 0:
		var facts := WideModel.goods_of(row.kind)
		var goods := TrafficTable.pick_goods(_rows[v.kind], facts.map(func(one: Dictionary) -> float: return one.part), false,
				numbers.randf(), numbers.randf())
		if goods >= 0 and WideModel.size_with(row.kind, v.size, goods).z <= v.size.z + LONG_GOODS_M:
			v.goods = goods
	v.wide = WideVehicle.new()
	v.wide.size = v.size
	v.wide.pos = v.at
	v.wide.heading = v.h_now
	var h := v.h_now
	var ahead := minf(row.s + 1.0, routes.length(row.edge))
	var front := Vector3(h.x, (routes.height_at(row.edge, ahead) - routes.height_at(row.edge, maxf(ahead - 2.0, 0.0))) / 2.0, h.y).normalized()
	var right := Vector3(h.y, 0.0, -h.x)
	v.rider = numbers.randi() % 1000
	v.shown = _entry_of(v)
	v.shown.at = Transform3D(Basis(right, front.cross(right), front), v.render)
	v.shown.wheel = numbers.randf() * 360.0
	v.shown.still = numbers.randi() % 1000
	return v


func _touches_a_car(v: _Vehicle) -> bool:
	for other: _Vehicle in _cars.values():
		if other.at != Vector2.INF and other.at.distance_to(v.at) < v.reach + other.reach + 0.5:
			return true
	return false


func _free_of_still(at: Vector2, reach_m: float) -> bool:
	for id: int in _still:
		var other: _Vehicle = _still[id]
		var gap := other.reach + reach_m
		if other.at.distance_squared_to(at) < gap * gap:
			return false
	for other in _left:
		if other.at.distance_to(at) < other.reach + reach_m:
			return false
	return true


## The wide vehicles that a two-wheeler can come near: the moving ones, and those that stand at its lane.
func _wide_near(v: _Vehicle) -> Array[_Vehicle]:
	return _wide + (_still_on[v.edge] as Array[_Vehicle]) if _still_on.has(v.edge) else _wide


func _clear_still() -> void:
	_still.clear()
	_still_on.clear()
	_still_eye = Vector2.INF
	for v in _left:
		v.edge = -1


## A scooter that I leave on its stand. When it is on a road, the traffic goes around it. PT-108, CI run 52112166395, 2026-12-27: my
## scooter stood in the middle of Ba Cu, and the vehicles rode through it.
func leave(at: Transform3D) -> void:
	_left_next.append([at, true])


## I get on a scooter that I left.
func take(at: Transform3D) -> void:
	_left_next.append([at, false])


func _change_left() -> void:
	for change: Array in _left_next:
		var at: Transform3D = change[0]
		var place := Vector2(at.origin.x, at.origin.z)
		if change[1]:
			var v := _Vehicle.new()
			_left_id += 1
			v.id = LEFT_ID + _left_id
			v.size = BODY_SIZE
			v.at = place
			v.h_now = Vector2(at.basis.z.x, at.basis.z.z).normalized()
			v.h_last = v.h_now
			v.render = at.origin
			v.wide = WideVehicle.new()
			v.wide.size = v.size
			v.wide.pos = v.at
			v.wide.heading = v.h_now
			v.edge = -1
			_left.append(v)
		else:
			for v: _Vehicle in _left.filter(func(one: _Vehicle) -> bool: return one.at.distance_to(place) < 0.3):
				_left.erase(v)
				for edge: int in _still_on:
					(_still_on[edge] as Array).erase(v)
	_left_next.clear()


## A scooter that I left stands in the way of each lane whose half of the road it touches. When the lanes of its place are not
## loaded, it waits for them.
func _put_on_lanes(v: _Vehicle) -> void:
	var lanes := routes.lanes_near(v.at)
	if lanes.is_empty():
		return
	v.edge = lanes[0]
	for edge in lanes:
		if routes.point_at(edge, routes.along(edge, v.at)).distance_to(v.at) < routes.half_of(edge) + v.reach:
			if not _still_on.has(edge):
				_still_on[edge] = [] as Array[_Vehicle]
			(_still_on[edge] as Array).append(v)


## The vehicles that stand still near the eye now: "id", "pos", "heading", "kind", "size", "group", "part", "edge" (a play test).
func still_vehicles() -> Array:
	var out: Array = []
	for i: int in _still:
		var v: _Vehicle = _still[i]
		out.append({"id": v.id, "pos": v.render, "heading": v.h_now, "kind": v.kind, "size": v.size, "group": standing.rows[i].group,
				"part": standing.rows[i].part, "edge": v.edge, "s": v.s})
	return out


## The lanes near the eye fill with the vehicles of the hour: each sample of
## a lane has a vehicle with the chance of its density. Past most(), the
## farthest go. PT-90: when reach() holds less than the target (REACH_SHARE),
## the chance is more, so that the fill gives the target. Some places are too
## near to a vehicle or to me (_add()): the fill chooses FILL_MORE times the
## places, and the nearest go in first. D-0035-07: the lanes that I see past
## reach() fill too, and they go in first. With no vehicle there, the end of the
## street was empty after a jump, and for 27 s no vehicle came from it.
func _fill(eye: Vector3) -> void:
	var center := Vector2(eye.x, eye.z)
	for id: int in _cars.keys():
		var v: _Vehicle = _cars[id]
		if v.render != Vector3.INF and Vector2(v.render.x, v.render.z).distance_to(center) > _reach:
			_remove(v)
	var room := most() - _cars.size()
	var chosen: Array = []
	var more := maxf(1.0, _target / _reach_demand) if _reach_demand > 0.0 else 1.0
	for sample: Array in _seen:
		var e := int(sample[0])
		if float(sample[2]) > _reach and rng.randf() < density_of(e) * TrafficRoutes.SAMPLE_M * more:
			chosen.append([-1.0, e, float(sample[1])])
	_seen = []
	if _target >= float(most()):
		more *= FILL_MORE
	for sample: Array in routes.samples_in(center, 0.0, _reach):
		var e := int(sample[0])
		if rng.randf() < density_of(e) * TrafficRoutes.SAMPLE_M * more:
			chosen.append([routes.point_at(e, float(sample[1])).distance_squared_to(center), e, float(sample[1])])
	chosen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for c: Array in chosen:
		if room <= 0:
			break
		if _add(int(c[1]), float(c[2])):
			room -= 1


## D-0035-07: after a jump, the samples of the lanes that I see from the least
## reach() to the end of the cards: [lane, s, distance]. The first reach() and the
## first fill count them; later, the vehicles past reach() count (_past).
func _look_along_lanes(eye: Vector3, look: Vector2) -> void:
	_seen = []
	if not sees.is_valid():
		return
	_refresh_density()
	var center := Vector2(eye.x, eye.z)
	for sample: Array in routes.samples_in(center, REACH_MIN_SEEN, TrafficView.CARD_END):
		var e := int(sample[0])
		var s := float(sample[1])
		if density_of(e) <= 0.0:
			continue
		var p := routes.point_at(e, s)
		if _in_sight(eye, look, Vector3(p.x, routes.height_at(e, s), p.y), routes.tangent_at(e, s)):
			_seen.append([e, s, p.distance_to(center)])
	_ring_center = Vector2.INF


## One new vehicle out of my sight (D4).
func _spawn(eye: Vector3, look: Vector2) -> void:
	var center := Vector2(eye.x, eye.z)
	if _ring.is_empty():
		return
	var total := _ring_weights[_ring_weights.size() - 1]
	if total <= 0.0:
		return
	var cos_half := cos(deg_to_rad(VIEW_HALF_DEG))
	for attempt in 6:
		var k := _ring_weights.bsearch(rng.randf() * total, false)
		k = clampi(k, 0, _ring.size() - 1)
		var e := int(_ring[k][0])
		var s := float(_ring[k][1])
		var to := routes.point_at(e, s) - center
		var d := to.length()
		# With the line of sight, _source() looks for a place that I do not see.
		if not sees.is_valid() and d < SPAWN_MIN and (look == Vector2.ZERO or to.dot(look) >= cos_half * d):
			continue
		var next := -1
		var spread := rng.randf_range(-SPREAD, SPREAD)
		if sees.is_valid():
			var source := _source(e, s, spread, eye, look)
			if source.x < 0.0:
				continue
			e = int(source.x)
			s = source.y
			next = int(source.z)
		if _add(e, s, true, next, spread):
			return


## D-0035-05: the place where a vehicle comes that goes to a place of a lane:
## the place itself when I do not see it there, else the first place up its
## lanes past the end of the cards, or on the other side of a corner that I do
## not see (lane, s, the lane after it or -1). D-0035-07: "spread" is its side in
## the lane, and I also do not see it SOURCE_AHEAD farther on its way: beside my
## line of sight, a new vehicle came in my view with its side in the lane or in
## its first step. x is -1 when there is no place within SOURCE_REACH. sees() is
## slow (a step for each 1 m of the line): on a straight street, only the
## distance counts.
func _source(edge: int, s: float, spread: float, eye: Vector3, look: Vector2) -> Vector3:
	var next := -1
	var look_again := true
	var went := 0.0
	if _seen_eye.distance_squared_to(eye) > SEEN_EYE_M * SEEN_EYE_M or _seen_look.dot(look) < SEEN_LOOK:
		_seen_parts.clear()
		_seen_eye = eye
		_seen_look = look
	while went <= SOURCE_REACH:
		var heading := routes.tangent_at(edge, s)
		var p := routes.point_at(edge, s) + Vector2(-heading.y, heading.x) * spread * routes.half_of(edge)
		var at := Vector3(p.x, routes.height_at(edge, s), p.y)
		if Vector2(at.x - eye.x, at.z - eye.z).length() > TrafficView.CARD_END:
			return Vector3(edge, s, next)
		if look_again:
			var part := edge * SEEN_PARTS + int(s / SEEN_M)
			if _seen_parts.has(part) or _in_sight(eye, look, at, heading):
				look_again = false
				_seen_parts[part] = true
			elif not _in_sight(eye, look, at + Vector3(heading.x, 0.0, heading.y) * SOURCE_AHEAD, heading):
				return Vector3(edge, s, next)
		went += SOURCE_STEP
		s -= SOURCE_STEP
		if s < 0.0:
			var before := _pick_before(edge)
			if before < 0:
				break
			look_again = _turns(before, edge)
			next = edge
			edge = before
			s = maxf(0.0, routes.length(edge) + s)
	return Vector3(-1.0, 0.0, -1.0)


## A lane that goes into a lane, by the flow that comes from it, or -1.
func _pick_before(edge: int) -> int:
	var before := routes.before_of(edge)
	var total := 0.0
	for pair: Vector2 in before:
		total += flow_of(int(pair.x)) * pair.y
	var r := rng.randf() * total
	for pair: Vector2 in before:
		r -= flow_of(int(pair.x)) * pair.y
		if r <= 0.0 and total > 0.0:
			return int(pair.x)
	return -1


## The samples where a vehicle can come, with the flow of their lanes (or,
## with no lane that comes in, the density of their lanes).
func _refresh_ring(center: Vector2) -> void:
	_refresh_density()
	# PT-94: with a new _past only, the rings are the same, and the lanes too when
	# reach() stays: to make the circle again took 4 ms.
	var same := _ring_center != Vector2.INF and _ring_center.distance_to(center) < 20.0 and _ring_key == _density_key
	if same and (not sees.is_valid() or absf(_past - _ring_past) < PAST_STEP):
		return
	var old_reach := _reach
	if not same:
		_ring_center = center
		_ring_key = _density_key
		_rings = routes.sums_by_ring(center, RADIUS, REACH_STEP, _density)
	_reach = RADIUS
	var total := 0.0
	var rings := _rings
	# D-0035-07: the places of the vehicles that I see past reach().
	var share := REACH_SHARE_SEEN if sees.is_valid() else REACH_SHARE
	var places := share * (most() - (_past if sees.is_valid() and _seen.is_empty() else 0.0))
	for k in rings.size():
		total += rings[k]
		var end := (k + 1) * REACH_STEP
		if total + _seen_past(end) >= places:
			_reach = clampf(end, REACH_MIN_SEEN if sees.is_valid() else REACH_MIN, RADIUS)
			break
	_reach_demand = _seen_past(_reach)
	if not _seen.is_empty():
		_past = _reach_demand / share
	_ring_past = _past
	for k in mini(rings.size(), roundi(_reach / REACH_STEP)):
		_reach_demand += rings[k]
	if same and _reach == old_reach:
		return
	center = _ring_center
	_ring = []
	_ring_weights.resize(0)
	var sum := 0.0
	# The flow of a lane goes in through the band: on each sample of the band,
	# the part of the flow for its length across the band.
	for sample: Array in routes.samples_in(center, maxf(_reach - SOURCE_BAND, SPAWN_HIDDEN), _reach):
		var e := int(sample[0])
		var out := routes.point_at(e, float(sample[1])) - center
		var inward := -routes.tangent_at(e, float(sample[1])).dot(out.normalized())
		var flow := flow_of(e)
		if inward > 0.0 and flow > 0.0:
			sum += flow * inward * TrafficRoutes.SAMPLE_M / SOURCE_BAND
			_ring.append(sample)
			_ring_weights.append(sum)
	for e in routes.exits_in(center, SPAWN_HIDDEN, _reach):
		if flow_of(e) > 0.0 and routes.length(e) > TrafficRoutes.SAMPLE_M:
			sum += flow_of(e)
			_ring.append([e, TrafficRoutes.SAMPLE_M / 2.0])
			_ring_weights.append(sum)
	if _ring.is_empty():
		_ring = routes.samples_in(center, SPAWN_HIDDEN, _reach)
		_ring_weights.resize(_ring.size())
		for k in _ring.size():
			sum += density_of(int(_ring[k][0]))
			_ring_weights[k] = sum
	_target = target(Vector3(center.x, 0.0, center.y))


## The vehicles of the hour on the lanes that I see past a distance, after a
## jump (_look_along_lanes()).
func _seen_past(distance: float) -> float:
	var total := 0.0
	for sample: Array in _seen:
		if float(sample[2]) > distance:
			total += density_of(int(sample[0])) * TrafficRoutes.SAMPLE_M
	return total


## The vehicles on each meter of a lane at this minute, with the switch.
func density_of(edge: int) -> float:
	return _density[routes.class_of(edge)]


## The vehicles each second that go into a lane at this minute, with the switch.
func flow_of(edge: int) -> float:
	return _flow[routes.class_of(edge)]


## The numbers of each class of lanes (TrafficRoutes.classes()) at this minute.
func _refresh_density() -> void:
	var key := "%d/%s/%s" % [int(minute), level, preset]
	if key == _density_key:
		return
	_density_key = key
	var scale: float = LEVELS.get(level, 1.0)
	var coast: Array = table.get("coast", {}).get("streets", [])
	var classes := routes.classes()
	_density.resize(classes.size())
	_flow.resize(classes.size())
	for i in classes.size():
		var of_class: Array = classes[i]
		var per_minute := TrafficTable.rate(table, of_class[0], of_class[1], str(coast[0]) if of_class[2] and not coast.is_empty() else "", minute)
		var speeds := TrafficTable.speed_range(table, of_class[1])
		var mean := (speeds.x + speeds.y) / 2.0
		_density[i] = per_minute / 60.0 / mean * scale if mean > 0.0 else 0.0
		_flow[i] = per_minute / 60.0 * scale


func _update_player_boid() -> void:
	if _player == Vector3.INF:
		return
	if _crosses:
		if sim.lookup(PLAYER_ID) != null:
			sim.remove(PLAYER_ID)
		return
	var pos := Vector2(_player.x, _player.z)
	var vel := Vector2(_player_vel.x, _player_vel.z)
	var radius := RIDING_RADIUS if _riding else PLAYER_RADIUS
	if sim.lookup(PLAYER_ID) == null:
		sim.add({"id": PLAYER_ID, "pos": pos, "vel": vel, "group": &"player", "tick": &"manual",
				"body": {"radius": radius, "blocked": true}})
	elif pos != _boid_pos or vel != _boid_vel or radius != _boid_radius:
		# PT-94: with no change there is nothing to give: the check of the options took 0.05 ms in each frame (2026-12-30).
		sim.update(PLAYER_ID, {"pos": pos, "vel": vel, "body": {"radius": radius, "blocked": true}})
	_boid_pos = pos
	_boid_vel = vel
	_boid_radius = radius


# --- The view and the bodies -------------------------------------------------

func _show(eye: Vector3, forward := Vector3.ZERO, delta := 0.0) -> void:
	_list.clear()
	_heard.clear()
	var near: Array = []
	# The steps have the time of the last frame, and this frame is "delta" later. Without it, a vehicle was one step late: at 3 frames in
	# a second it showed at its place of 0.67 s before, and a scooter that kept 0.6 m off me came into me (PT-109, 2026-12-27).
	var now := sim.time + delta
	_show_delta = delta
	var look := Vector2(forward.x, forward.z)
	look = look.normalized() if look.length_squared() > 0.0001 else Vector2.ZERO
	# PT-94 (D11): a vehicle past BODY_RANGE and out of SHOW_HALF_DEG to each
	# side of the eye is not in the view. The camera sees at most 45 degrees to
	# each side (Settings: 90 degrees), and I cannot see the vehicle nor its
	# shadow.
	var cos_half := cos(deg_to_rad(SHOW_HALF_DEG))
	var turns_wheels := view != null and view.built
	for k in _there.size():
		var v := _there[k]
		if v.removed:
			continue
		var i := _there_at[k]
		# On the web a step has its own length (FEW_STEPS_M): it shows in that time.
		var alpha := clampf((now - _values[i + 6]) / (maxf(_values[i + 7], TICK) if web else TICK), 0.0, 1.0)
		# PT-94: in a slow frame each vehicle is at the end of its step, and there is nothing to mix.
		var at_end := alpha == 1.0
		var p := Vector2(_values[i], _values[i + 1])
		if not at_end:
			p = Vector2(_values[i + 4], _values[i + 5]).lerp(p, alpha)
		if v.slid:
			# The line from the last place to the new one can cut the corner of
			# the curb or of a house. PT-94: in the band of its lane, it is on
			# the road.
			var half := routes.half_of(v.edge)
			if p.distance_squared_to(routes.point_at(v.edge, routes.along_near(v.edge, p, v.s, STEP_REACH))) > half * half:
				# Beside a wide vehicle (_steer_near_wide()) its middle can be a little off the road. The
				# nearest point of the road was 0.07 m nearer to that vehicle, and its box went into it.
				# It goes back only to that limit, and not from a place where the simulation has it: a step to the road itself was a
				# jump of 0.12 m into a xích lô (2026-12-25). The same near me: with less than 1 m between my scooter and the curb,
				# _out_of_my_band() has it 0.7 m on the sidewalk, and it showed on the road, 0.05 m in my scooter (PT-91 against the
				# stream, 2026-12-30: 1 of 60 days).
				var most := 0.0
				if v.curb or v.near_wide or p.distance_squared_to(Vector2(_player.x, _player.z)) < NEAR_PLAYER * NEAR_PLAYER:
					most = CURB_M if v.curb else NEAR_ROAD * 1.22
					for q: Vector2 in [Vector2(_values[i], _values[i + 1]), Vector2(_values[i + 4], _values[i + 5])]:
						most = maxf(most, q.distance_to(routes.road_point(q)))
				p = _near_the_road(p, most)
			if keep_out.is_valid():
				p = keep_out.call(p)
		var origin := Vector3(p.x, v.y_now if at_end else lerpf(v.y_last, v.y_now, alpha), p.y)
		var d := eye.distance_to(origin)
		if d <= TrafficSounds.RANGE:
			_heard.append([v.id, origin, v.vel.length()])
		var to := Vector2(p.x - eye.x, p.y - eye.z)
		# Also behind me: the heading goes with the place (a jump of 26 degrees at the start of a step put a scooter 0.18 m into
		# a car in the check of the boxes, 2026-12-25).
		var h := v.h_now if at_end or v.h_last.dot(v.h_now) <= -0.99 else v.h_last.slerp(v.h_now, alpha)
		v.h_show = h
		if d > BODY_RANGE and look != Vector2.ZERO and to.dot(look) < cos_half * to.length() - v.reach:
			v.render = origin
			continue
		# +Z of the model along the heading, +Y up (as Basis.looking_at() to -heading).
		var at := Transform3D(Basis(Vector3(h.y, 0.0, -h.x), Vector3.UP, Vector3(h.x, 0.0, h.y)), origin)
		if v.wide != null or v.slope_last != 0.0 or v.slope_now != 0.0:
			# A long vehicle stands on the slope of the road, and a scooter on the slope of a curb.
			var front := Vector3(h.x, lerpf(v.slope_last, v.slope_now, alpha), h.y).normalized()
			var right := at.basis.x
			at.basis = Basis(right, front.cross(right), front)
		if d < WHEEL_RANGE and turns_wheels and v.render != Vector3.INF:
			v.wheel = fmod(v.wheel + rad_to_deg(v.render.distance_to(at.origin) / view.wheel_radius(v.kind)), WHEEL_TURNS * 360.0)
		v.render = at.origin
		var shown := v.shown
		if shown == null:
			shown = _entry_of(v)
			v.shown = shown
		shown.at = at
		shown.wheel = v.wheel
		if v.wide != null and v.wide.low > 0.0:
			shown.low = v.wide.low
		_list.append(shown)
		if d < BODY_RANGE:
			near.append([d - v.reach, at, Vector3(v.vel.x, 0.0, v.vel.y), v.size, Vector2.ZERO, 0.0, v.id])
	for v: _Vehicle in _still.values():
		var d := eye.distance_to(v.render)
		var to := Vector2(v.render.x - eye.x, v.render.z - eye.z)
		if d > BODY_RANGE and look != Vector2.ZERO and to.dot(look) < cos_half * to.length() - v.reach:
			continue
		_list.append(v.shown)
		if d < BODY_RANGE:
			near.append([d - v.reach, v.shown.at, Vector3.ZERO, v.size, Vector2.ZERO, 0.0, v.id])
	if view != null and view.built:
		var meshes := _meshes_now(eye, delta)
		view.lights_on = DayLight.lamps_on(int(minute))
		view.show_vehicles(_list, eye, preset, triangle_budget, meshes)
	_set_bodies(near)


## The entry of a vehicle in the list of the view, with all that does not change.
func _entry_of(v: _Vehicle) -> TrafficView.Shown:
	var out := TrafficView.Shown.new()
	out.kind = v.kind
	out.rider = v.rider
	out.paint = v.paint
	out.with = v.with
	out.goods = v.goods
	out.longer = maxf(v.reach - VEHICLE_REACH, 0.0)
	return out


## D11, PT-69: the budget of the triangles of the traffic (triangle_budget),
## and the most vehicles with meshes in this frame.
func _meshes_now(eye: Vector3, delta: float) -> int:
	triangle_budget = -1
	if preset == "low":
		var rest := int(frame_triangles.call()) - int(view.cost().triangles)
		triangle_budget = maxi(0, LOW_TRIANGLES - BUDGET_MARGIN - rest)
	var most := view.meshes_within(preset, triangle_budget, _list, eye)
	if triangle_budget < 0 or _mesh_most < 0 or most < _mesh_most:
		_mesh_most = most
		_mesh_rise_left = MESH_RISE_S
	elif most > _mesh_most:
		_mesh_rise_left -= delta
		if _mesh_rise_left <= 0.0:
			_mesh_most += 1
			_mesh_rise_left = MESH_RISE_S
	else:
		_mesh_rise_left = MESH_RISE_S
	return _mesh_most


## Gives a body to each of the nearest vehicles. A vehicle keeps its body while it is near me. A body takes a new size and a new layer
## at once, and a new place one step of the physics later. So a body goes to another vehicle only after a step at BODY_PARK. Before, the
## bodies went by distance: for one step, the box of a car was at the place of a scooter beside me (PT-98, 2026-12-28, day 42).
func _set_bodies(near: Array) -> void:
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_body_count = mini(near.size(), BODIES)
	_body_time = 0.0
	_bodies_wait = true
	var rows := {}
	for k in _body_count:
		rows[int(near[k][6]) if near[k].size() > 6 else k] = near[k]
	var tick := Engine.get_physics_frames()
	for k in _bodies.size():
		var id := _body_of[k]
		if id == NOBODY:
			continue
		if rows.has(id) and _body_size(k) == _row_size(rows[id]):
			_put_body(k, id, rows[id])
			rows.erase(id)
		else:
			_body_of[k] = NOBODY
			_body_left[k] = tick
			_bodies[k].collision_layer = 0
			_bodies[k].global_transform = Transform3D(Basis.IDENTITY, BODY_PARK)
	for id: int in rows:
		_put_body(_free_body(tick), id, rows[id])


func _row_size(row: Array) -> Vector3:
	return row[3] if row.size() > 3 else BODY_SIZE


## A body that waits at BODY_PARK since the last step of the physics or longer, or a new one.
func _free_body(tick: int) -> int:
	for k in _bodies.size():
		if _body_of[k] == NOBODY and _body_left[k] < tick:
			return k
	var body := AnimatableBody3D.new()
	body.name = "Body%d" % _bodies.size()
	body.sync_to_physics = false
	body.collision_layer = 0
	body.collision_mask = 0
	# A new body starts at BODY_PARK, not at the origin of the world.
	body.top_level = true
	body.transform = Transform3D(Basis.IDENTITY, BODY_PARK)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = BODY_SIZE
	shape.shape = box
	shape.position = Vector3(0.0, BODY_SIZE.y / 2.0, 0.0)
	body.add_child(shape)
	add_child(body)
	_bodies.append(body)
	var most := _bodies.size()
	_body_base.resize(most)
	_body_vel.resize(most)
	_body_turn.resize(most)
	_body_until.resize(most)
	_body_sizes.append(BODY_SIZE)
	_body_of.append(NOBODY)
	_body_left.append(0)
	return most - 1


func _put_body(k: int, id: int, row: Array) -> void:
	var body := _bodies[k]
	_body_of[k] = id
	# PT-94: a call to the body for its layer and its size only when they change.
	if body.collision_layer != Layers.MOVING:
		body.collision_layer = Layers.MOVING
	body.global_transform = row[1]
	var size := _row_size(row)
	if _body_size(k) != size:
		_body_sizes[k] = size
		var shape := body.get_child(0) as CollisionShape3D
		(shape.shape as BoxShape3D).size = size
		shape.position = Vector3(0.0, size.y / 2.0, 0.0)
	_body_base[k] = row[1]
	_body_vel[k] = row[2] if row.size() > 2 else Vector3.ZERO
	_body_turn[k] = row[4] if row.size() > 5 else Vector2.ZERO
	_body_until[k] = row[5] if row.size() > 5 else 0.0


func _body_size(k: int) -> Vector3:
	return _body_sizes[k]


## PT-91: between two frames, each body moves to the next place of its
## vehicle (BODY_LEAD_MAX, _aim_bodies()). A body that would come to within BODY_HOLD of my
## body (my_place), and nearer to me than at the frame, stays where it is.
func _physics_process(delta: float) -> void:
	if _body_count == 0:
		return
	if _bodies_wait:
		_aim_bodies()
	_body_time += delta
	var time := minf(_body_time, BODY_LEAD_MAX)
	var me := Vector2.INF
	var reach := 0.0
	var radius := Player.RADIUS
	if _player != Vector3.INF:
		var place: Vector3 = my_place.call() if my_place.is_valid() else _player + _player_vel * time
		me = Vector2(place.x, place.z)
		if _riding:
			radius = Player.RIDE_RADIUS
			if _player_forward == Vector2.ZERO:
				radius = Player.RIDE_LENGTH / 2.0
			else:
				reach = Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS
	for k in _bodies.size():
		if _body_of[k] == NOBODY:
			continue
		var until := _body_until[k]
		var at := _body_base[k]
		if until > 0.0:
			# It does not go past the place that the game shows next.
			at.origin += _body_vel[k] * minf(time, until)
			at.basis = _turned(at.basis, _body_turn[k], minf(time / until, 1.0))
		elif _body_vel[k] != Vector3.ZERO:
			at.origin += _body_vel[k] * time
		if at == _body_base[k]:
			continue
		if me != Vector2.INF:
			var heading := Vector2(at.basis.z.x, at.basis.z.z).normalized()
			var size := _body_size(k)
			var gap := float(gap_to_box(Vector2(at.origin.x, at.origin.z), heading, me, _player_forward, reach, radius, size)[0])
			if gap < BODY_HOLD:
				var base := _body_base[k]
				var was := Vector2(base.basis.z.x, base.basis.z.z).normalized()
				if gap < float(gap_to_box(Vector2(base.origin.x, base.origin.z), was, me, _player_forward, reach, radius, size)[0]):
					continue
		_bodies[k].global_transform = at


## The bodies go to the places that the next frame shows: the steps for it are ready at the first physics step (sim.finish() in the
## next frame waits for the same steps). PT-98, CI run 52169614184, 2026-12-27: in the junction at Bãi Trước a scooter turned at
## 10 m/s, and its body went straight on for 2.7 m, before my scooter.
func _aim_bodies() -> void:
	var started := Time.get_ticks_usec()
	_bodies_wait = false
	if _show_delta <= 0.0:
		return
	var now: float = sim.settled_time() + _show_delta
	for k in _bodies.size():
		var v: _Vehicle = _cars.get(_body_of[k])
		var r: TownSim.Record = sim.settled_record(_body_of[k]) if v != null else null
		if r == null:
			continue
		var alpha := clampf((now - r.step_time) / (maxf(r.step_dt, TICK) if web else TICK), 0.0, 1.0)
		var next := r.last_pos.lerp(r.boid.pos, alpha)
		var base := _body_base[k].origin
		_body_vel[k] = Vector3(next.x - base.x, lerpf(v.y_last, v.y_now, alpha) - base.y, next.y - base.z) / _show_delta
		_body_turn[k] = v.h_last.slerp(v.h_now, alpha) if v.h_last.dot(v.h_now) > -0.99 else v.h_now
		_body_until[k] = _show_delta
	aim_usec = Time.get_ticks_usec() - started


## A turn of less than this angle (radians) between two steps does not turn the body.
const BODY_TURN_LEAST := 0.01


## The basis of a vehicle that turned a part of the way to its next heading.
static func _turned(basis: Basis, to: Vector2, part: float) -> Basis:
	var now := Vector2(basis.z.x, basis.z.z)
	if to == Vector2.ZERO or now == Vector2.ZERO:
		return basis
	var angle := now.angle_to(to)
	return basis if absf(angle) < BODY_TURN_LEAST else Basis(Vector3.UP, -angle * part) * basis

