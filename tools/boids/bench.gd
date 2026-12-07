extends SceneTree
# Plan 0032, R1, way B: the scene of the test of way A (150 vehicles on Ba Cu
# and the 13 roads that cross it, both directions, the rules of town_vehicle
# of the test) with TownSim and the port, 60 frames each second.
# Run: .tools/godot/godot --headless --path . -s tools/boids/bench.gd
# BENCH_THREAD=1: the steps in the thread of the simulation; the time is the
# time of the main thread. BENCH_COUNT: the number of vehicles.
var _frames_left := 30


func _process(_delta: float) -> bool:
	_frames_left -= 1
	return _frames_left <= 0


func _initialize() -> void:
	var paths: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/boids/bacu_paths.json"))
	var groups: Array = []
	for p: Dictionary in paths:
		groups.append(StringName(p.group))
	var count := int(OS.get_environment("BENCH_COUNT")) if OS.get_environment("BENCH_COUNT") != "" else 150
	var sim := TownSim.with_boids(11)
	var ends := {}
	for i in count:
		var entry: Dictionary = paths[i % paths.size()]
		var path: Array = []
		for p: Array in entry.path:
			path.append(Vector2(p[0], p[1]))
		var group := StringName(entry.group)
		var others := groups.duplicate()
		others.erase(group)
		var at: Vector2 = path[(i * 7) % path.size()]
		var speed := 7.0 + (i % 5) * 1.0
		var direction: Vector2 = (path[1] - path[0]).normalized()
		sim.add({"id": i, "pos": at, "vel": direction * speed, "group": group, "max_speed": speed * 1.2,
				"max_force": 6.0, "perception": 12.0,
				"rules": [[&"follow", 1.0, {"path": path, "ahead": 6.0}], [&"cruise", 0.5, {"speed": speed}],
					[&"separation", 1.5, {"radius": 2.0, "oncoming": false}],
					[&"dodge", 3.0, {"groups": others, "brake": false}]]})
		ends[i] = [path[0], path[path.size() - 1]]
	var threaded := OS.get_environment("BENCH_THREAD") == "1"
	var frames := int(OS.get_environment("BENCH_FRAMES")) if OS.get_environment("BENCH_FRAMES") != "" else 1200
	var times: Array[float] = []
	var total := 0.0
	var start_steps := 0
	for frame in frames:
		var a := Time.get_ticks_usec()
		if threaded:
			sim.finish()
			sim.snapshot()
			sim.begin_advance(1.0 / 60.0)
		else:
			sim.advance(1.0 / 60.0)
		var t := (Time.get_ticks_usec() - a) / 1000.0
		times.append(t)
		total += t
		if t > 3.0:
			print("BENCH long frame %d: %.2f ms" % [frame, t])
		if threaded:
			OS.delay_usec(14000)
		# handle_act of the test: at the end of its path a vehicle starts again.
		if frame % 6 == 0:
			sim.finish()
			for e: Dictionary in sim.snapshot():
				if (e.pos as Vector2).distance_to(ends[e.id][1]) < 8.0:
					sim.update(e.id, {"pos": ends[e.id][0]})
	sim.close()
	times.sort()
	print("BENCH %d vehicles, %s: %d steps in %.1f s of game time (%.2f each boid each second)" % [count, "thread" if threaded else "main thread", sim.steps, frames / 60.0, sim.steps * 60.0 / frames / count])
	print("BENCH ms of the main thread each frame: mean %.3f, median %.3f, p95 %.3f, max %.3f%s" % [total / frames, times[frames / 2], times[frames * 95 / 100], times[frames - 1],
			"" if threaded else "; each step %.1f us" % [total * 1000.0 / sim.steps]])
