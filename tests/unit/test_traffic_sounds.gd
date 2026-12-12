extends GutTest
## Tests for the sounds of the traffic (plan 0032, D12, R9): the engines of
## the four nearest vehicles and the horn (TrafficSounds).

const DT := 1.0 / 30.0


func _road() -> TrafficRoutes:
	var record := {"nodes": [{"pos": [-300.0, 0.0], "exit": true}, {"pos": [300.0, 0.0], "exit": true}], "edges": []}
	for forward: bool in [true, false]:
		var z := 2.0 if forward else -2.0
		var xs := [-300.0, -100.0, 100.0, 300.0]
		if not forward:
			xs.reverse()
		var points := []
		for x: float in xs:
			points.append([x, 0.0, z])
		record.edges.append({"name": "A", "type": "secondary", "hem": false, "oneway": false, "half": 2.0,
				"from": 0 if forward else 1, "to": 1 if forward else 0, "points": points, "next": []})
	return TrafficRoutes.from_record(record)


func _traffic() -> Traffic:
	var t := Traffic.new()
	add_child_autofree(t)
	var table := {"levels": {"busy": {"secondary": 20.0}}, "hours": [{"from": 0, "before": 1440, "level": "busy"}],
			"mix": {"scooter_tay_ga_1": 1.0}, "speed_kmh": {"street": [25.0, 40.0], "hem": [10.0, 15.0]}}
	assert_true(t.setup(_road(), table, {"seed": 7, "view": false}))
	t.minute = 600.0
	t.preset = "low"
	return t


func test_the_engines_of_the_four_nearest_vehicles_sound() -> void:
	# D12: the engines of the four nearest vehicles within RANGE sound, each at
	# its vehicle, with a pitch by its speed; the others do not.
	var t := _traffic()
	var ear := Vector3(0.0, 1.6, 6.0)
	var frames := 0
	var wrong_count := []
	var far := []
	var pitches := []
	for f in int(20.0 / DT):
		t.update(ear, Vector3.FORWARD, DT)
		if f < 30:
			continue
		frames += 1
		var distances: Array = []
		for v: Dictionary in t.vehicles():
			var d := ear.distance_to(v.pos)
			if d <= TrafficSounds.RANGE:
				distances.append(d)
		distances.sort()
		var playing := t.sounds.engines.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing)
		if playing.size() != mini(TrafficSounds.NEAREST, distances.size()):
			wrong_count.append("%d engines, %d vehicles within the range" % [playing.size(), distances.size()])
		for p: AudioStreamPlayer3D in playing:
			pitches.append(p.pitch_scale)
			# Each engine is at one of the four nearest vehicles.
			var fourth: float = distances[mini(TrafficSounds.NEAREST, distances.size()) - 1]
			if ear.distance_to(p.global_position) > fourth + TrafficSounds.LIFT + 0.01:
				far.append(ear.distance_to(p.global_position))
	assert_gt(frames, 0)
	assert_eq(wrong_count.size(), 0, "the count of the engines: %s" % [wrong_count.slice(0, 3)])
	assert_eq(far.size(), 0, "no engine is farther than the fourth nearest vehicle: %s" % [far.slice(0, 3)])
	assert_gt(pitches.size(), 0, "engines sound")
	var moving := pitches.filter(func(p: float) -> bool: return p > TrafficSounds.PITCH.x + 0.1)
	assert_gt(moving.size(), pitches.size() / 2, "the pitch goes up with the speed")
	assert_true(pitches.all(func(p: float) -> bool: return p >= TrafficSounds.PITCH.x and p <= TrafficSounds.PITCH.y),
			"the pitch is between the pitch at rest and at the top speed")
	t.close()


func test_a_horn_sounds_where_a_vehicle_sounds_it() -> void:
	# D9, D12: I stand in the lane of +x; a vehicle sounds its horn, and the
	# sound plays at that vehicle.
	var t := _traffic()
	var me := Vector3(0.0, 0.0, 2.0)
	t.set_player(me, Vector3.ZERO, false)
	var heard := []
	t.honked.connect(func(at: Vector3) -> void:
		heard.append([t.sounds.horn.playing, t.sounds.horn.global_position.distance_to(at)]))
	for f in int(30.0 / DT):
		t.update(me + Vector3(0, 1.6, 0), Vector3.FORWARD, DT)
	assert_gt(heard.size(), 0, "a horn")
	for h: Array in heard:
		assert_true(h[0], "the horn plays")
		assert_almost_eq(float(h[1]), TrafficSounds.LIFT, 0.01, "the horn plays at the vehicle")
	t.close()


func test_no_engine_sounds_with_no_traffic() -> void:
	# R11: with the switch on "off", no vehicle and no engine.
	var t := _traffic()
	var ear := Vector3(0.0, 1.6, 6.0)
	for f in 60:
		t.update(ear, Vector3.FORWARD, DT)
	t.level = "off"
	for f in 5:
		t.update(ear, Vector3.FORWARD, DT)
	assert_eq(t.sounds.engines.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing).size(), 0, "no engine sounds")
	t.close()
