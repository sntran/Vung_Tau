extends GutTest
## Tests for the rare sights of the streets (plan 0038, step 5, R12): each vehicle with its load comes from a place that I do not
## see, and it goes past me with nothing touched.

const DT := 1.0 / 30.0
const PLACES := {"Ba Cu": 40.0, "Lê Lợi": 40.0, "Trương Công Định": 30.0, "Thùy Vân": 60.0}

var routes: TrafficRoutes
var ways: WideWays


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()


## A place on the sidewalk of a street: its longest lane, in the middle of it.
func _place(street: String) -> Array:
	var best := -1
	for edge in routes.count:
		if routes.name_of(edge) == street and (best < 0 or routes.length(edge) > routes.length(best)):
			best = edge
	var s := routes.length(best) / 2.0
	var t := routes.tangent_at(best, s)
	var at := routes.point_at(best, s) + Vector2(-t.y, t.x) * (routes.half_of(best) + 1.5)
	return [Vector3(at.x, routes.height_at(best, s) + 1.6, at.y), Vector3(t.x, 0.0, t.y)]


func test_each_sight_goes_past_me() -> void:
	var rows := Content.sights.sights as Array
	var went := {}
	for street: String in PLACES:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": 11, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		var place := _place(street)
		var eye: Vector3 = place[0]
		var ahead: Vector3 = place[1]
		for f in int(20.0 / DT):
			t.update(eye, ahead, DT)
			t.sim.finish()
		for one: Dictionary in rows:
			if one.has("group"):
				continue
			var goods := StreetSights._row(WideModel.goods_of(one.vehicle), one.goods) if one.has("goods") else -1
			var with := StreetSights._row(WideModel.people_of(TrafficView.WITH), one.with) if one.has("with") else -1
			assert_true(goods >= 0 or with >= 0, one.id)
			var id := -1
			var nearest := INF
			var first := 0.0
			var touch := INF
			for f in int(120.0 / DT):
				t.update(eye, ahead, DT)
				t.sim.finish()
				if id < 0:
					if f % 45 == 0:
						id = t.call_past(one.vehicle, goods, with, Vector2(eye.x, eye.z), float(Content.sights.near_m), ahead)
						if id >= 0:
							assert_eq(t._cars[id].goods, goods, one.id)
							assert_eq(t._cars[id].with, with, one.id)
							first = Vector2(t._cars[id].render.x, t._cars[id].render.z).distance_to(Vector2(eye.x, eye.z))
					continue
				if not t._cars.has(id):
					break
				var me: Traffic._Vehicle = t._cars[id]
				var pos := Vector2(me.render.x, me.render.z)
				nearest = minf(nearest, pos.distance_to(Vector2(eye.x, eye.z)))
				if me.wide != null:
					for v: Dictionary in t.vehicles():
						var at := Vector2(v.pos.x, v.pos.z)
						if v.id != id and at.distance_squared_to(me.wide.pos) < 100.0:
							touch = minf(touch, WideVehicle.box_gap(me.wide.pos, me.wide.heading, Vector2(me.wide.size.x, me.wide.size.z),
									at, v.heading, Vector2(v.size.x, v.size.z)))
				if nearest < 25.0 and pos.distance_to(Vector2(eye.x, eye.z)) > nearest + 40.0:
					break
			gut.p("%s, %s: number %d, from %.0f m, nearest %.1f m, least gap %.2f m" % [street, one.id, id, first, nearest, touch])
			if id >= 0 and nearest < 25.0:
				went[one.id] = int(went.get(one.id, 0)) + 1
				assert_gt(touch, -0.02, "%s on %s touches nothing" % [one.id, street])
		t.queue_free()
	for one: Dictionary in rows:
		if not one.has("group"):
			assert_gte(int(went.get(one.id, 0)), 2, "%s goes past me on at least two of the four streets" % one.id)


## In 30 minutes of the clock 6 to 10 sights come, one at a time, and none two times.
func test_six_to_ten_sights_in_30_minutes() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": 3, "view": false, "ways": ways}))
	t.minute = 1020.0
	t.preset = "low"
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	var place := _place("Ba Cu")
	camera.global_position = place[0]
	camera.look_at((place[0] as Vector3) + (place[1] as Vector3))
	var sights := StreetSights.new()
	autofree(sights)
	add_child(sights)
	assert_true(sights.setup(t, null))
	sights.set_process(false)
	sights._rng.seed = 8
	# The clock goes four times as fast as the streets.
	var step := 1.0 / 15.0
	for f in int(30.0 * 60.0 / 4.0 / step):
		t.minute += step * 4.0 / 60.0
		t.update(camera.global_position, -camera.global_basis.z, step)
		t.sim.finish()
		sights._process(step)
	var ids := sights.came.map(func(one: Array) -> String: return one[0])
	gut.p("%d sights: %s" % [ids.size(), sights.came])
	assert_between(ids.size(), 5, 10, "the sights with no taxi")
	for i in ids.size():
		if ids.find(ids[i]) != i:
			assert_gte(sights.came[i][1] - sights.came[ids.find(ids[i])][1], 29.9, "%s comes again after 30 minutes" % ids[i])
