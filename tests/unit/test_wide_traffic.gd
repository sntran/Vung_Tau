extends GutTest
## Tests for the wide vehicles of the traffic (plan 0037, R15): the ways of WideWays, the rails of
## WideVehicle, and the traffic of a street with cars, trucks, and three-wheelers among the scooters.

const DT := 1.0 / 30.0
## Three junctions: Ba Cu and Lê Lợi, Trương Công Định and Ba Cu, Thùy Vân and Hoàng Hoa Thám.
const PLACES := [Vector2(-39.0, -478.0), Vector2(262.0, -716.0), Vector2(2130.0, -120.0)]

var routes: TrafficRoutes
var ways: WideWays


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()


func _table(more := 1.0) -> Dictionary:
	var table: Dictionary = Content.traffic.duplicate(true)
	for place: String in ["main", "street", "hem", "coast", "market"]:
		for id: String in table.mix[place]:
			table.mix[place][id] = float(table.mix[place][id]) * more
	return table


func _near_lane(at: Vector2) -> Vector3:
	var best := INF
	var out := Vector3.ZERO
	for sample: Array in routes.samples_in(at, 0.0, 60.0):
		var p := routes.point_at(int(sample[0]), float(sample[1]))
		if p.distance_squared_to(at) < best and not routes.is_hem(int(sample[0])):
			best = p.distance_squared_to(at)
			out = Vector3(p.x, routes.height_at(int(sample[0]), float(sample[1])), p.y)
	return out


func _off_road(box: PackedVector2Array) -> float:
	var most := 0.0
	for c in box:
		most = maxf(most, c.distance_to(routes.road_point(c)))
	return most


## R15: 10 minutes of the clock at three junctions, with one and a half times the usual share of the wide vehicles: no box
## goes into another one, no wheel is on a sidewalk, and no vehicle stands for ever.
func test_ten_minutes_at_three_junctions() -> void:
	for place: Vector2 in PLACES:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, _table(1.5), {"seed": 11, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		var eye := _near_lane(place)
		var kinds := {}
		var stands := {}
		var longest := [0.0, ""]
		var least := [INF, ""]
		var off := [0.0, ""]
		var steps := 0
		for f in int(600.0 / DT):
			t.update(eye, Vector3.FORWARD, DT)
			t.sim.finish()
			if f % 6 != 0:
				continue
			steps += 1
			var all := t.vehicles()
			for i in all.size():
				var v: Dictionary = all[i]
				if not v.wide:
					continue
				kinds[TrafficView.VEHICLES[v.kind]] = kinds.get(TrafficView.VEHICLES[v.kind], 0) + 1
				var at := Vector2(v.pos.x, v.pos.z)
				var size := Vector2(v.size.x, v.size.z)
				if (v.vel as Vector2).length() < 0.2:
					stands[v.id] = stands.get(v.id, 0.0) + 6.0 * DT
					if stands[v.id] > float(longest[0]):
						longest = [stands[v.id], "%s %d at %s" % [TrafficView.VEHICLES[v.kind], v.id, at]]
				else:
					stands.erase(v.id)
				if f % 30 == 0:
					var out := _off_road(Traffic.body_corners(at, v.heading, size))
					if out > float(off[0]):
						off = [out, "%s %d at %s heading %s" % [TrafficView.VEHICLES[v.kind], v.id, at, v.heading]]
				for j in all.size():
					var u: Dictionary = all[j]
					if j == i or (u.wide and j < i):
						continue
					var there := Vector2(u.pos.x, u.pos.z)
					if there.distance_squared_to(at) > 49.0:
						continue
					var gap := WideVehicle.box_gap(at, v.heading, size, there, u.heading, Vector2(u.size.x, u.size.z))
					if gap < float(least[0]):
						least = [gap, "%s %d at %s and %s %d at %s, frame %d" % [TrafficView.VEHICLES[v.kind], v.id, at,
								TrafficView.VEHICLES[u.kind], u.id, there, f]]
		gut.p("%s: %s; the least gap %.2f m (%s); off the road %.2f m (%s); the longest stop %.0f s (%s)" % [
				place, kinds, least[0], least[1], off[0], off[1], longest[0], longest[1]])
		assert_gt(kinds.size(), 3, "the wide vehicles come")
		assert_gt(float(least[0]), 0.0, "no box goes into another one: %s" % least[1])
		assert_lt(float(off[0]), 0.12, "no wheel on a sidewalk: %s" % off[1])
		assert_lt(float(longest[0]), 60.0, "no vehicle stands for ever: %s" % longest[1])
		t.close()
