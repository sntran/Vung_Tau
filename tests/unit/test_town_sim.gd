extends GutTest
## Plan 0032, R2: TownSim (D3) with the words of boids: a world, boids with a
## group and rules, a snapshot. The fixed backend keeps each boid where the
## game puts it (for a play test); the backend of the port moves each boid
## with BoidsBoid, 10 steps each second (D4).


func _fixed_world() -> TownSim:
	var sim := TownSim.fixed()
	sim.add({"id": &"a", "pos": Vector2(0, 0), "group": &"vehicle"})
	sim.add({"id": &"b", "pos": Vector2(3, 4), "vel": Vector2(1, 0), "group": &"walker", "data": "scooter_tay_ga_1"})
	sim.add({"id": &"c", "pos": Vector2(-1, 0), "group": &"vehicle"})
	return sim


func test_the_snapshot_has_the_boids_in_the_order_in_which_they_came() -> void:
	var sim := _fixed_world()
	var ids: Array = []
	for e: Dictionary in sim.snapshot():
		ids.append(e.id)
	assert_eq(ids, [&"a", &"b", &"c"])
	assert_eq(sim.count(), 3)
	var b: Dictionary = sim.lookup(&"b")
	assert_eq(b.pos, Vector2(3, 4))
	assert_eq(b.vel, Vector2(1, 0))
	assert_eq(b.group, &"walker")
	assert_eq(b.data, "scooter_tay_ga_1")
	assert_null(sim.lookup(&"x"), "no boid x")


## R7 reads the snapshot packed (docs/sim/test.md, 3.2: most of the time of
## the main thread was the snapshot of dictionaries).
func test_the_packed_snapshot_has_the_numbers_of_the_snapshot() -> void:
	var sim := TownSim.with_boids(3)
	for i in 4:
		sim.add({"id": i, "pos": Vector2(i * 5.0, 0.0), "vel": Vector2(2.0, 0.0), "group": &"vehicle",
				"rules": [[&"cruise", 1.0, {"speed": 3.0}]]})
	sim.advance(0.35)
	var entries := sim.snapshot()
	var ids: Array = []
	var values := PackedFloat64Array()
	sim.packed_snapshot(ids, values)
	assert_eq(ids, [0, 1, 2, 3])
	assert_eq(values.size(), 4 * TownSim.PACKED)
	for k in entries.size():
		var e: Dictionary = entries[k]
		var v := values.slice(k * TownSim.PACKED, (k + 1) * TownSim.PACKED)
		assert_almost_eq(Vector2(v[0], v[1]).distance_to(e.pos), 0.0, 0.0001)
		assert_almost_eq(Vector2(v[2], v[3]).distance_to(e.vel), 0.0, 0.0001)
		assert_almost_eq(Vector2(v[4], v[5]).distance_to(e.last_pos), 0.0, 0.0001)
		assert_almost_eq(v[6], float(e.step_time), 0.0001)
		assert_almost_eq(v[7], float(e.step_dt), 0.0001)
	sim.close()


## Plan 0033, D2: the time of the last step of a boid (step_dt): one tick, or
## all of a frame that is longer than a tick (at most max_dt).
func test_the_snapshot_has_the_time_of_the_last_step() -> void:
	var sim := TownSim.with_boids(1)
	sim.add({"id": 1, "pos": Vector2.ZERO, "vel": Vector2(1.0, 0.0), "group": &"walker",
			"rules": [[&"cruise", 1.0, {"speed": 1.0}]]})
	for i in 20:
		sim.advance(0.02)
	var tick := TownSim.TICK_MS / 1000.0
	assert_almost_eq(float(sim.lookup(1).step_dt), tick, 0.021, "in short frames, a step is a tick")
	sim.advance(0.25)
	var dt := float(sim.lookup(1).step_dt)
	assert_true(dt >= 0.25 - 0.001 and dt <= 0.25 + tick + 0.001, "in a frame of 0.25 s, a step is all of the frame: %.3f s" % dt)
	sim.close()


func test_the_fixed_backend_keeps_each_boid_where_the_game_puts_it() -> void:
	var sim := _fixed_world()
	assert_eq(sim.advance(2.0), 0, "the fixed backend makes no step")
	assert_eq(sim.lookup(&"b").pos, Vector2(3, 4), "the boid with a velocity does not move")
	assert_true(sim.update(&"b", {"pos": Vector2(10, 0)}))
	assert_eq(sim.lookup(&"b").pos, Vector2(10, 0))
	assert_false(sim.update(&"x", {"pos": Vector2.ZERO}), "no update of a boid that is not there")
	assert_true(sim.remove(&"a"))
	assert_false(sim.remove(&"a"), "a boid goes one time")
	assert_eq(sim.count(), 2)


func test_near_gives_the_boids_in_the_radius_the_nearest_first() -> void:
	var sim := _fixed_world()
	var near := sim.near(Vector2(0.5, 0), 5.0)
	var ids: Array = []
	for n: BoidsNeighbor in near:
		ids.append(n.id)
	assert_eq(ids, [&"a", &"c", &"b"])
	assert_eq(near[1].offset, Vector2(-1.5, 0))
	assert_almost_eq(near[2].dist, Vector2(2.5, 4).length(), 0.0001)
	assert_eq(sim.near(Vector2(100, 0), 5.0).size(), 0)
	# PT-94: has_near() is near() with no copies.
	assert_true(sim.has_near(Vector2(0.5, 0), 1.0), "a is 0.5 m from the point")
	assert_false(sim.has_near(Vector2(0.5, 0), 0.4))
	assert_false(sim.has_near(Vector2(100, 0), 5.0))


func test_a_bad_boid_does_not_come() -> void:
	var sim := TownSim.fixed()
	assert_null(sim.add({"id": 1}), "a boid needs a position")
	assert_null(sim.add({"id": 2, "pos": Vector2.ZERO, "rules": [[&"arrive", 1.0, {}]]}), "arrive needs a target")
	sim.add({"id": 3, "pos": Vector2.ZERO})
	assert_null(sim.add({"id": 3, "pos": Vector2.ONE}), "an id comes one time")
	assert_eq(sim.count(), 1)
	assert_push_error("the option pos is necessary")
	assert_push_error("bad option rules")
	assert_push_error("the boid 3 is there")


func test_a_ready_boid_moves_as_a_boid_with_the_same_options() -> void:
	# PT-94: add_boid() and the ready rules do not check the options again.
	var path := PackedVector2Array([Vector2.ZERO, Vector2(20.0, 0.0), Vector2(20.0, 30.0)])
	var apart := [&"separation", 1.5, {"radius": 1.3, "oncoming": false}]
	var places := []
	for ready: bool in [false, true]:
		var sim := TownSim.with_boids(5)
		sim.use_thread = false
		for i in 3:
			var at := Vector2(i * 0.8, 0.4)
			if not ready:
				sim.add({"id": i, "pos": at, "vel": Vector2(3.0, 0.0), "group": &"vehicle", "max_speed": 5.0, "max_force": 6.0,
						"perception": 12.0, "body": {"radius": 0.45},
						"rules": [[&"follow", 1.0, {"path": path, "ahead": 2.0}], [&"cruise", 0.5, {"speed": 4.0}], apart]})
				continue
			var b := BoidsBoid.new()
			b.id = i
			b.pos = at
			b.vel = Vector2(3.0, 0.0)
			b.group = &"vehicle"
			b.max_speed = 5.0
			b.max_force = 6.0
			b.perception = 12.0
			b.body = BoidsBody.make({"radius": 0.45})
			assert_true(b.set_option("rules", [BoidsBoid.follow_rule(path, 1.0, 2.0), [&"cruise", 0.5, {"speed": 4.0}],
					BoidsBoid.ready_rule(apart)]))
			assert_eq(sim.add_boid(b), i)
		for k in 40:
			sim.advance(0.1)
		places.append(sim.snapshot())
	assert_eq(places[0], places[1])
	assert_gt((places[0][2].pos as Vector2).length(), 5.0, "they moved")
	assert_eq(BoidsBoid.ready_rule([&"separation", 1.0, {"radius": -1.0}]), {}, "a bad rule is not ready")


func test_the_obstacles_of_the_world() -> void:
	var sim := TownSim.fixed()
	sim.set_obstacle(&"stall", Vector2(5, 0), 1.5)
	sim.set_obstacle(&"stall", Vector2(6, 0), 1.0)
	sim.set_obstacle(&"tree", Vector2(0, 9), 0.5)
	assert_eq(sim.obstacles().size(), 2)
	assert_eq(sim.obstacles()[&"stall"], {"pos": Vector2(6, 0), "radius": 1.0})
	sim.remove_obstacle(&"tree")
	assert_eq(sim.obstacles().keys(), [&"stall"])


## D4: each boid makes 10 steps each second of the game, on its own clock.
func test_each_boid_of_the_port_makes_10_steps_each_second() -> void:
	var sim := TownSim.with_boids(7)
	for i in 30:
		sim.add({"id": i, "pos": Vector2(i * 4.0, 0), "vel": Vector2(5, 0), "group": &"vehicle", "max_speed": 8.0,
				"rules": [[&"cruise", 1.0, {"speed": 6.0}], [&"separation", 1.0, {"radius": 2.0, "oncoming": false}]]})
	var steps := 0
	for frame in 180:
		steps += sim.advance(1.0 / 60.0)
	assert_between(steps, 30 * 29, 30 * 31, "30 boids in 3 s make about 900 steps")
	for e: Dictionary in sim.snapshot():
		assert_between(int(sim.steps_of(e.id)), 29, 31, "boid %s" % e.id)
	# A step of a boid starts from its last place: the game moves the model
	# between the two (D4).
	var e: Dictionary = sim.snapshot()[0]
	assert_true(e.has("last_pos") and e.has("step_time"), "an entry has the place before the step")


## The rules move the boids: a boid on a path follows it.
func test_a_boid_of_the_port_follows_its_path() -> void:
	var sim := TownSim.with_boids(3)
	sim.add({"id": &"r", "pos": Vector2(0, 0), "vel": Vector2(1, 0), "max_speed": 8.0, "max_force": 12.0,
			"rules": [[&"follow", 1.0, {"path": [Vector2(0, 0), Vector2(100, 0)], "ahead": 4.0}], [&"cruise", 0.5, {"speed": 6.0}]]})
	for frame in 300:
		sim.advance(1.0 / 60.0)
	var pos: Vector2 = sim.lookup(&"r").pos
	assert_between(pos.x, 20.0, 40.0, "in 5 s at about 6 m/s: %s" % pos)
	assert_lt(absf(pos.y), 0.5, "on the path: %s" % pos)


## A boid of the game that the simulation does not move (the player): the
## game puts it at each frame, and the others see it.
func test_a_boid_that_the_game_moves_is_seen_by_the_others() -> void:
	var sim := TownSim.with_boids(5)
	sim.add({"id": &"me", "pos": Vector2(10, 0), "rules": [], "tick": &"manual", "body": {"radius": 0.4, "top": 1.7, "blocked": true}})
	sim.add({"id": &"v", "pos": Vector2(0, 0), "vel": Vector2(6, 0), "max_speed": 8.0, "body": {"radius": 0.6, "top": 1.5},
			"rules": [[&"cruise", 1.0, {"speed": 6.0}]]})
	for frame in 180:
		sim.advance(1.0 / 60.0)
	assert_eq(sim.lookup(&"me").pos, Vector2(10, 0), "the simulation does not move a boid of the game")
	assert_eq(sim.steps_of(&"me"), 0)
	assert_lt(sim.lookup(&"v").pos.x, 10.0 - 0.95, "the body of the player stops the vehicle: %s" % sim.lookup(&"v").pos)


## Nothing keeps the simulation after the game lets it go: no cycle (else
## Godot prints "resources still in use at exit", and a play test fails).
func test_the_simulation_goes_when_the_game_lets_it_go() -> void:
	var sim := TownSim.with_boids(2)
	sim.add({"id": &"v", "pos": Vector2.ZERO, "vel": Vector2(5, 0), "rules": [[&"cruise", 1.0, {"speed": 5.0}]]})
	sim.advance(0.5)
	var ref: WeakRef = weakref(sim)
	sim = null
	assert_null(ref.get_ref(), "the simulation is freed")


func _street(sim: TownSim) -> void:
	for i in 20:
		var east := i % 2 == 0
		var lane := 2.0 if east else -2.0
		var path: Array = [Vector2(-50, lane), Vector2(250, lane)] if east else [Vector2(250, lane), Vector2(-50, lane)]
		sim.add({"id": i, "pos": Vector2(i * 9.0, lane), "vel": Vector2(8 if east else -8, 0), "group": &"vehicle",
				"max_speed": 11.0, "max_force": 6.0, "body": {"radius": 0.6, "top": 1.5},
				"rules": [[&"follow", 1.0, {"path": path, "ahead": 5.0}], [&"cruise", 1.0, {"speed": 8.0}],
					[&"separation", 1.5, {"radius": 1.5, "oncoming": false}],
					[&"dodge", 2.0, {"radius": 1.0, "horizon": 1.5, "groups": [&"vehicle"], "brake": false}]]})


## D11: on a computer the steps are in a thread of the simulation, and the
## main thread does not wait for them. The steps are the same as on the
## main thread (the web has no threads).
func test_the_steps_in_the_thread_are_the_steps_on_the_main_thread() -> void:
	var here := TownSim.with_boids(9)
	var there := TownSim.with_boids(9)
	_street(here)
	_street(there)
	var made_here := 0
	var made_there := 0
	for frame in 120:
		made_here += here.advance(1.0 / 60.0)
		there.begin_advance(1.0 / 60.0)
		made_there += there.finish()
	assert_true(there.threaded(), "the simulation has its thread")
	assert_eq(made_there, made_here)
	assert_eq(there.time, here.time)
	var a := here.snapshot()
	var b := there.snapshot()
	for i in a.size():
		assert_eq(b[i].pos, a[i].pos, "boid %s" % a[i].id)
		assert_eq(b[i].vel, a[i].vel, "boid %s" % a[i].id)
	there.close()
	assert_false(there.threaded(), "close() ends the thread")
	here.close()


## The game reads the simulation only between finish() and begin_advance():
## a call while the thread steps waits for the steps first.
func test_a_call_while_the_thread_steps_waits_for_the_steps() -> void:
	var sim := TownSim.with_boids(4)
	_street(sim)
	sim.begin_advance(0.5)
	var e: Dictionary = sim.lookup(0)
	assert_eq(sim.time, 0.5)
	assert_gt(sim.steps, 0, "the steps of the 0.5 s are done")
	assert_ne(e.pos, Vector2(0, 2.0), "the boid moved")
	sim.close()


## The thread keeps the simulation until close(): then it goes.
func test_close_lets_the_simulation_go() -> void:
	var sim := TownSim.with_boids(6)
	_street(sim)
	sim.begin_advance(0.2)
	var ref: WeakRef = weakref(sim)
	sim.close()
	assert_eq(sim.time, 0.2, "close() waits for the steps")
	sim = null
	assert_null(ref.get_ref(), "the simulation is freed")


class _Walls:
	## The boids stay at y >= 1 (a wall along the x axis); the calls of each boid.
	var calls := {}
	var main_thread := 0
	var off_main := 0

	func after_step(id: Variant, boid: BoidsBoid) -> void:
		calls[id] = int(calls.get(id, 0)) + 1
		if OS.get_thread_caller_id() != main_thread:
			off_main += 1
		if boid.pos.y < 1.0:
			boid.pos = Vector2(boid.pos.x, 1.0)
			boid.vel = Vector2(boid.vel.x, maxf(0.0, boid.vel.y))


## PT-94 (D11): the part of the game in a step (its lane, its curb) runs after
## each step of each boid that moves, in the thread of the simulation. It can
## change the place and the velocity of the boid; the others and the snapshot
## see the change.
func test_the_part_of_the_game_runs_after_each_step_in_the_thread() -> void:
	var walls := _Walls.new()
	walls.main_thread = OS.get_thread_caller_id()
	var sim := TownSim.with_boids(5)
	sim.after_step = walls.after_step
	for i in 3:
		sim.add({"id": i, "pos": Vector2(i * 5.0, 3.0), "vel": Vector2(0.0, -4.0), "group": &"vehicle",
				"rules": [[&"seek", 1.0, {"target": Vector2(i * 5.0, -20.0)}]]})
	sim.add({"id": &"me", "pos": Vector2(0.0, -5.0), "group": &"player", "tick": &"manual"})
	for frame in 60:
		sim.begin_advance(1.0 / 30.0)
		sim.finish()
	for i in 3:
		assert_eq(walls.calls.get(i, 0), sim.steps_of(i), "one call after each step of boid %d" % i)
		var e: Dictionary = sim.lookup(i)
		assert_gte(e.pos.y, 1.0, "boid %d stays out of the wall" % i)
		assert_gte(e.vel.y, 0.0, "boid %d has no velocity into the wall" % i)
		assert_eq((sim.near(e.pos, 0.01)[0] as BoidsNeighbor).pos, e.pos, "the others see boid %d where it is" % i)
	assert_false(walls.calls.has(&"me"), "no call for a boid that the game moves")
	assert_eq(walls.off_main, sim.steps - 0, "the calls are in the thread")
	sim.close()


## PT-94: the thread makes the packed snapshot after its steps; the game gets
## the numbers of now (also after a change on the main thread).
func test_the_packed_snapshot_after_the_steps_has_the_numbers_of_now() -> void:
	var sim := TownSim.with_boids(8)
	_street(sim)
	var ids: Array = []
	var values := PackedFloat64Array()
	for frame in 30:
		sim.begin_advance(1.0 / 20.0)
		sim.finish()
		if frame == 20:
			sim.update(3, {"pos": Vector2(100.0, 7.0)})
			sim.remove(5)
		sim.packed_snapshot(ids, values)
		var entries := sim.snapshot()
		assert_eq(ids.size(), entries.size(), "frame %d" % frame)
		assert_eq(values.size(), entries.size() * TownSim.PACKED)
		for k in entries.size():
			var e: Dictionary = entries[k]
			var i := k * TownSim.PACKED
			assert_eq(ids[k], e.id)
			assert_eq(Vector2(values[i], values[i + 1]), e.pos, "frame %d, boid %s" % [frame, e.id])
			assert_eq(Vector2(values[i + 4], values[i + 5]), e.last_pos)
			assert_eq(values[i + 6], e.step_time)
	sim.close()
