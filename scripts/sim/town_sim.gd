class_name TownSim
extends RefCounted
## Plan 0032, D3: the simulation of the town, with the words of boids: a
## world, boids with a group and rules, a snapshot. The game talks to it
## through this class only.
##
## Two backends (D2 took way B, the port; R1, docs/sim/test.md):
## - with_boids(): the port of the library in scripts/boids/. Each boid makes
##   a step each "tick" (100 ms: 10 steps each second, D4) of the game time,
##   on its own clock, as a process of gen_boid.
## - fixed(): no boid moves; the game puts each one (a play test).
##
## The positions are on the ground: x and z of the game in a Vector2.
##
## The thread of the simulation (D11: the main thread of the game gives at
## most 2 ms of a frame to the traffic): where the platform has threads, the
## game calls begin_advance(dt) at the end of a frame and finish() at the
## start of the next; the steps are in a thread between the two. A call of
## another function between the two waits for the steps first. The web
## build has no threads: there begin_advance() makes the steps at once.
## The thread keeps the simulation (a method cannot run on an object that
## goes): the node that has the simulation calls close() before it lets
## the simulation go.
##
## Things that the library has in its world, and that this class makes for
## the port: the clock of each boid (gen_boid), the search of the neighbors
## (boids_space:near/3), the obstacles of the world (set_obstacle/4).

## D4: 10 steps each second.
const TICK_MS := 100
## The size of a cell of the search of the neighbors, in meters: two times the
## perception of a vehicle (12 m), so that a search looks in 2 x 2 cells
## (D-0035-14: with 10 m it looked in up to 4 x 4). A boid goes to its new cell
## after each step and each update of its position.
const CELL := 24.0
## The numbers of each boid in packed_snapshot(): pos (x, y), vel (x, y),
## last_pos (x, y), step_time, and step_dt.
const PACKED := 8


## The clock and the place of a boid.
class Record:
	var boid: BoidsBoid
	var order := 0
	var manual := false
	var tick := 0.1
	var max_dt := 0.4
	var due := 0.0
	var last := 0.0
	var steps := 0
	var last_pos := Vector2.ZERO
	var step_time := 0.0
	## The time of the last step (s): a tick, or all of a frame that is
	## longer than a tick (at most max_dt). Plan 0033, D2: the speed of the
	## last step is its length over this time.
	var step_dt := 0.1
	var cell := 0
	## The boid as a neighbor of the others: its id, pos, vel, group, data
	## and body (_sync()). A search sets its offset and its distance for the
	## boid of the step.
	var view := BoidsNeighbor.new()


## False for the fixed backend.
var moves := true
## The part of the game in a step (PT-94, D11): a function (id, boid) that
## runs after each step of each boid that moves, in the thread of the
## simulation (on the web, in begin_advance()). It can change the place, the
## velocity, and the options of the boid (BoidsBoid.set_option(), with no
## update()): the walls that the port does not have, and the things of the
## game that change at a step. It must not change the game: the main thread
## reads the game while the thread steps.
var after_step := Callable()
## The part of the game before the steps of one frame (PT-94): a function with no numbers, in the same thread as after_step. It gives the
## boids that came in this frame the options that take a long time. It must not change the game.
var before_steps := Callable()
## The time of the step that calls after_step (s).
var step_dt := 0.0
## True: begin_advance() makes the steps in a thread. False (the web build
## has no threads; a unit test can set it): at once, on the main thread.
var use_thread := OS.has_feature("threads")
## The game time of the simulation, in seconds.
var time := 0.0
## The steps of all the boids.
var steps := 0
var rng := RandomNumberGenerator.new()

var _records := {}
## The records in the order in which the boids came.
var _list: Array[Record] = []
var _next_order := 0
var _next_id := 0
var _obstacles := {}
## The records in each cell, by the key of the cell (_key()).
var _cells := {}
var _lookup: Callable
## The neighbors of the boid of a step, and their distances: the arrays
## come again at each step (no boid keeps its neighbors after its step).
var _near_buf: Array = []
var _near_d := PackedFloat64Array()
var _seen := {}

var _thread: Thread
var _go: Semaphore
var _done: Semaphore
## True from begin_advance() until the steps are done and the game knows it.
var _busy := false
## The simulation itself from begin_advance() until the steps are done:
## the thread can start after the game lets the simulation go.
var _keep: TownSim
var _quit := false
var _pending_dt := 0.0
## The steps since the last finish().
var _made := 0
## PT-94: the packed snapshot that the thread makes after its steps, good
## until a change on the main thread.
var _snap_ids: Array = []
var _snap_values := PackedFloat64Array()
var _snap_valid := false


static func with_boids(seed_value := 0) -> TownSim:
	var sim := TownSim.new()
	sim.rng.seed = seed_value
	return sim


static func fixed() -> TownSim:
	var sim := TownSim.new()
	sim.moves = false
	return sim


func _init() -> void:
	# A Callable of a method does not keep the object: no cycle (a lambda
	# keeps it, and the simulation then stays after the game quits).
	_lookup = _entry_of
	_seen["lookup"] = _lookup


## boids:add/2: a boid with the options of BoidsBoid.make(), and the options
## of its process: "tick" (milliseconds, or &"manual" for a boid that the
## game moves: the player) and "max_dt" (seconds). The result is the id, or
## null for a bad option or an id that is there.
func add(opts: Dictionary) -> Variant:
	var boid_opts := opts.duplicate()
	var tick: Variant = boid_opts.get("tick", TICK_MS)
	boid_opts.erase("tick")
	var max_dt: Variant = boid_opts.get("max_dt")
	boid_opts.erase("max_dt")
	if not boid_opts.has("id"):
		_next_id += 1
		boid_opts["id"] = _next_id
	if has(boid_opts.id):
		push_error("TownSim: the boid %s is there" % [boid_opts.id])
		return null
	var manual := tick is StringName or tick is String
	if manual and StringName(tick) != &"manual" or not manual and not (tick is int or tick is float) :
		push_error("TownSim: bad tick %s" % [tick])
		return null
	var boid := BoidsBoid.make(boid_opts)
	if boid == null:
		return null
	return add_boid(boid, 0.0 if manual else float(tick) / 1000.0, float(max_dt) if max_dt != null else -1.0)


## True when a boid with this id is there.
func has(id: Variant) -> bool:
	_settle()
	return _records.has(id)


## add() for a boid that the game made itself, with an id that is not there and good values (PT-94: the traffic adds a vehicle in most
## of the slow frames, and the checks of the options took 0.05 ms). "tick" is in seconds, 0 for a boid that the game moves. "max_dt" of
## less than 0 is the value of add().
func add_boid(boid: BoidsBoid, tick := TICK_MS / 1000.0, max_dt := -1.0) -> Variant:
	_settle()
	_snap_valid = false
	boid.rng.seed = rng.randi()
	var r := Record.new()
	r.boid = boid
	r.manual = tick <= 0.0
	if not r.manual:
		r.tick = tick
		r.max_dt = max_dt if max_dt >= 0.0 else maxf(0.25, 4.0 * tick)
		# Each boid has its own clock: the first steps are not at one time.
		r.due = time + rng.randf() * r.tick
	r.last = time
	r.last_pos = boid.pos
	r.step_time = time
	r.step_dt = r.tick
	r.order = _next_order
	_next_order += 1
	_sync(r)
	_records[boid.id] = r
	_list.append(r)
	r.cell = _cell_of(boid.pos)
	_put_in_cell(r)
	return boid.id


## boids:remove/2. False when the boid is not there.
func remove(id: Variant) -> bool:
	_settle()
	_snap_valid = false
	if not _records.has(id):
		return false
	var r: Record = _records[id]
	_take_from_cell(r)
	_records.erase(id)
	_list.erase(r)
	return true


## boids:update/3: change options of a boid (pos, vel, rules, ...). A boid
## that the game moves gets its pos and vel here at each frame.
func update(id: Variant, changes: Dictionary) -> bool:
	_settle()
	_snap_valid = false
	var r: Record = _records.get(id)
	if r == null:
		return false
	for key: String in changes:
		if key == "id" or not r.boid.set_option(key, changes[key]):
			return false
	_sync(r)
	if changes.has("pos"):
		_move_cell(r)
	return true


## boids:lookup/2: the entry of a boid, or null.
func lookup(id: Variant) -> Variant:
	_settle()
	return _entry_of(id)


## lookup() in a step (the rule with a target boid).
func _entry_of(id: Variant) -> Variant:
	var r: Record = _records.get(id)
	return null if r == null else _entry(r)


## boids:snapshot/1: the entries of all the boids, in the order in which
## they came. An entry has id, pos, vel, group, data, and the place before
## the last step (last_pos), the time of that step (step_time), and its
## length in time (step_dt).
func snapshot() -> Array:
	_settle()
	var out: Array = []
	for r: Record in _list:
		out.append(_entry(r))
	return out


## snapshot() with no dictionaries: the ids of the boids in "ids" and their
## numbers (PACKED for each boid, in the same order) in "values". Both are
## cleared first.
func packed_snapshot(ids: Array, values: PackedFloat64Array) -> void:
	_settle()
	if _snap_valid:
		ids.assign(_snap_ids)
		values.clear()
		values.append_array(_snap_values)
		return
	_fill_snapshot(ids, values)


## The record of a boid after the steps of begin_advance(), or null. Only to read, and only before the next steps.
func settled_record(id: Variant) -> Record:
	_settle()
	return _records.get(id)


## The time of the simulation after the steps of begin_advance().
func settled_time() -> float:
	_settle()
	return time


func _fill_snapshot(ids: Array, values: PackedFloat64Array) -> void:
	ids.clear()
	values.resize(_list.size() * PACKED)
	var k := 0
	for r: Record in _list:
		var b := r.boid
		ids.append(b.id)
		values[k] = b.pos.x
		values[k + 1] = b.pos.y
		values[k + 2] = b.vel.x
		values[k + 3] = b.vel.y
		values[k + 4] = r.last_pos.x
		values[k + 5] = r.last_pos.y
		values[k + 6] = r.step_time
		values[k + 7] = r.step_dt
		k += PACKED


func _entry(r: Record) -> Dictionary:
	var b := r.boid
	return {"id": b.id, "pos": b.pos, "vel": b.vel, "group": b.group, "data": b.data,
			"last_pos": r.last_pos, "step_time": r.step_time, "step_dt": r.step_dt}


## boids:count/1.
func count() -> int:
	_settle()
	return _list.size()


## The steps of one boid since it came.
func steps_of(id: Variant) -> int:
	_settle()
	var r: Record = _records.get(id)
	return 0 if r == null else r.steps


## The time between two steps of a boid from now on (s): a boid far from the
## player needs fewer steps. The time of one step stays at most its "max_dt".
func set_tick(id: Variant, seconds: float) -> void:
	var r: Record = _records.get(id)
	if r == null or r.manual or r.tick == seconds:
		return
	_settle()
	r.tick = seconds
	r.due = minf(r.due, time + seconds)


## The boid itself (for a test and for the game: its rules, its body). Change
## it with update() only: the others see it through its view (_sync()).
func boid(id: Variant) -> BoidsBoid:
	_settle()
	_snap_valid = false
	var r: Record = _records.get(id)
	return null if r == null else r.boid


## boids:set_obstacle/4: a circle that the rule avoid sees.
func set_obstacle(id: Variant, pos: Vector2, radius: float) -> void:
	_settle()
	_obstacles[id] = {"pos": pos, "radius": radius}


func remove_obstacle(id: Variant) -> void:
	_settle()
	_obstacles.erase(id)


func obstacles() -> Dictionary:
	_settle()
	return _obstacles


## boids:near/3: the boids at the distance radius or less from pos, the
## nearest first, as neighbors (offset from pos, and the distance).
func near(pos: Vector2, radius: float) -> Array:
	_settle()
	var out: Array = []
	for n: BoidsNeighbor in _gather(pos, radius):
		var copy := BoidsNeighbor.new()
		copy.id = n.id
		copy.pos = n.pos
		copy.vel = n.vel
		copy.group = n.group
		copy.data = n.data
		copy.offset = n.offset
		copy.dist = n.dist
		copy.body = n.body
		out.append(copy)
	return out


## True when a boid is at the distance radius or less from pos (near() with
## no copies; PT-94).
func has_near(pos: Vector2, radius: float) -> bool:
	_settle()
	# As _gather(), but with no list: the first one is enough (0.02 ms for each new vehicle before, 2026-12-30).
	var r2 := radius * radius
	for cx in range(floori((pos.x - radius) / CELL), floori((pos.x + radius) / CELL) + 1):
		for cy in range(floori((pos.y - radius) / CELL), floori((pos.y + radius) / CELL) + 1):
			var cell: Variant = _cells.get((cx << 20) | (cy & 0xFFFFF))
			if cell == null:
				continue
			for rec: Record in cell:
				var bp := rec.boid.pos
				var dx := float(bp.x) - pos.x
				var dy := float(bp.y) - pos.y
				if dx * dx + dy * dy <= r2:
					return true
	return false


## In after_step only: the boids that were at the distance radius or less from the boid at the start of its step, the nearest first.
func near_in_step(radius: float) -> Array[int]:
	var out: Array[int] = []
	for i in _near_buf.size():
		if _near_d[i] > radius:
			break
		out.append((_near_buf[i] as BoidsNeighbor).id)
	return out


## The neighbors of near(), in _near_buf: the objects are the views of the
## boids (Record.view), good until the next call. "but" is left out: the boid
## of a step does not see itself.
func _gather(pos: Vector2, radius: float, but: Record = null) -> Array:
	var out := _near_buf
	out.clear()
	_near_d.clear()
	var r2 := radius * radius
	var x0 := floori((pos.x - radius) / CELL)
	var x1 := floori((pos.x + radius) / CELL)
	var y0 := floori((pos.y - radius) / CELL)
	var y1 := floori((pos.y + radius) / CELL)
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			var cell: Variant = _cells.get((cx << 20) | (cy & 0xFFFFF))
			if cell == null:
				continue
			for rec: Record in cell:
				var b := rec.boid
				var bp := b.pos
				var dx := float(bp.x) - pos.x
				var dy := float(bp.y) - pos.y
				var d2 := dx * dx + dy * dy
				if d2 > r2 or rec == but:
					continue
				var n := rec.view
				var d := sqrt(d2)
				var off := bp - pos
				n.offset = off
				n.dist = d
				# The nearest first (an insertion: a list of a few neighbors).
				# The order of two at one distance: the offset, x then y.
				var i := out.size()
				out.append(n)
				_near_d.append(d)
				while i > 0:
					var md := _near_d[i - 1]
					if md < d:
						break
					if md == d:
						var mo: Vector2 = (out[i - 1] as BoidsNeighbor).offset
						if mo.x < off.x or (mo.x == off.x and mo.y <= off.y):
							break
					out[i] = out[i - 1]
					_near_d[i] = md
					i -= 1
				out[i] = n
				_near_d[i] = d
	return out


## Move the time on by dt seconds of the game. Each boid whose tick came
## makes a step. The result is the number of steps.
func advance(dt: float) -> int:
	_settle()
	_snap_valid = false
	return _advance(dt)


## Start the steps of dt seconds (advance()) in the thread of the
## simulation; at once on the web.
func begin_advance(dt: float) -> void:
	_settle()
	_snap_valid = false
	if not use_thread:
		_made += _advance(dt)
		return
	if _thread == null:
		_go = Semaphore.new()
		_done = Semaphore.new()
		_quit = false
		_thread = Thread.new()
		_thread.start(_loop)
	_pending_dt = dt
	_busy = true
	_keep = self
	_go.post()


## Wait for the steps of begin_advance(). The result is the number of steps
## since the last finish().
func finish() -> int:
	_settle()
	var made := _made
	_made = 0
	return made


## True when the simulation has its thread.
func threaded() -> bool:
	return _thread != null


## End the thread of the simulation (it starts again at the next
## begin_advance()).
func close() -> void:
	_settle()
	if _thread == null:
		return
	_quit = true
	_go.post()
	_thread.wait_to_finish()
	_thread = null


func _settle() -> void:
	if _busy:
		_done.wait()
		_busy = false
		_keep = null


func _loop() -> void:
	while true:
		_go.wait()
		if _quit:
			return
		_made += _advance(_pending_dt)
		_fill_snapshot(_snap_ids, _snap_values)
		_snap_valid = true
		_done.post()


func _advance(dt: float) -> int:
	time += dt
	if not moves:
		return 0
	if before_steps.is_valid():
		before_steps.call()
	var made := 0
	for r: Record in _list:
		if r.manual or r.due > time:
			continue
		_step(r, minf(time - r.last, r.max_dt))
		r.last = time
		r.due += r.tick
		if r.due <= time:
			r.due = time + r.tick
		made += 1
	steps += made
	return made


func _step(r: Record, dt: float) -> void:
	var b := r.boid
	var near_by := _gather(b.pos, b.perception, r)
	var seen := _seen
	var neighbors := near_by
	if near_by.is_empty():
		# D-0035-14: most vehicles have no neighbor at a step.
		seen["bodies"] = b.body != null
		seen["blockers"] = near_by
	else:
		neighbors = b.perceive(near_by)
		var bodies := b.bodies(near_by)
		seen["bodies"] = bodies
		seen["blockers"] = b.blockers(near_by) if bodies else []
	seen["dt"] = dt
	if _obstacles.is_empty():
		seen.erase("obstacles")
	else:
		var reach := b.reach()
		var found: Array = []
		for o: Dictionary in _obstacles.values():
			if BoidsVec.dist(o.pos, b.pos) <= reach + o.radius:
				found.append(o)
		seen["obstacles"] = found
	r.last_pos = b.pos
	b.step(neighbors, seen, dt)
	step_dt = dt
	if after_step.is_valid():
		after_step.call(b.id, b)
	r.view.pos = b.pos
	r.view.vel = b.vel
	r.step_time = time
	r.step_dt = dt
	r.steps += 1
	if ((floori(b.pos.x / CELL) << 20) | (floori(b.pos.y / CELL) & 0xFFFFF)) != r.cell:
		_move_cell(r)


## The view of a boid as a neighbor takes its options again.
func _sync(r: Record) -> void:
	var b := r.boid
	var v := r.view
	v.id = b.id
	v.pos = b.pos
	v.vel = b.vel
	v.group = b.group
	v.data = b.data
	v.body = b.body


func _cell_of(p: Vector2) -> int:
	return _key(floori(p.x / CELL), floori(p.y / CELL))


## One number for a cell: x and y in 20 bits each (a town of 8 km).
static func _key(cx: int, cy: int) -> int:
	return (cx << 20) | (cy & 0xFFFFF)


func _put_in_cell(r: Record) -> void:
	if not _cells.has(r.cell):
		_cells[r.cell] = []
	(_cells[r.cell] as Array).append(r)


func _take_from_cell(r: Record) -> void:
	var cell: Array = _cells.get(r.cell, [])
	cell.erase(r)
	if cell.is_empty():
		_cells.erase(r.cell)


func _move_cell(r: Record) -> void:
	var key := _cell_of(r.boid.pos)
	if key != r.cell:
		_take_from_cell(r)
		r.cell = key
		_put_in_cell(r)
