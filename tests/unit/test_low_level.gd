extends GutTest
## Report 0035, D-0035-12: the level of a vehicle that Low shows near me has the
## parts of the mid level: the fork, the handlebar, the mirrors with their
## stems, the two tires, and a helmet with no hole. The tests compare the
## surfaces of the two levels, not the count of the triangles.

## On Low, a vehicle with meshes shows this level from my feet to 40 m.
const DISTANCES: Array[float] = [3.0, 14.0]
## A place of a part of the mid level has a surface of the level of Low at
## most this far away (m).
const PART_M := 0.025
## The outer line of a tire is at most this far from its circle (m): 5 mm in, and the steps of the mid level.
const TIRE_M := 0.012
## The surface of a helmet is at most this far from the mid level (m).
const HELMET_M := 0.02
## A place of a part counts when it shows from LOOKS_LEAST of these directions (from the
## side of the ground up): the fork goes into the body, and nobody sees it there.
const LOOKS := 24
const LOOKS_LEAST := 2
const BEHIND_M := 0.004
## Two places are in one group nearer than this, and a group smaller than CORNER_M is a corner (m).
const NEAR_M := 0.045
const CORNER_M := 0.05
## A place of a helmet nearer than this to its edge does not count (m).
const EDGE_M := 0.015
## The size of a cell of the places of a surface (m).
const CELL_M := 0.03

var view: TrafficView


func before_all() -> void:
	WorldModel.set_ranges("low")
	view = TrafficView.new()
	add_child(view)
	assert_true(view.setup(TrafficView.VEHICLES, TrafficView.RIDERS, 8))


func after_all() -> void:
	view.free()


# --- what the game shows ---------------------------------------------------------------------

## The triangles that Low shows of a vehicle at a distance, in the frame of the
## model: {"vehicle", "front_wheel", "rear_wheel", "rider", "rider_colors"}.
func _shown(kind: int, rider: int, distance: float) -> Dictionary:
	view.show_vehicles([{"kind": kind, "rider": rider, "paint": Color.WHITE, "at": Transform3D(), "wheel": 0.0}],
			Vector3(0.0, 1.2, distance), "low")
	var out := {"vehicle": [], "front_wheel": [], "rear_wheel": [], "rider": [], "rider_colors": PackedColorArray()}
	for part: Variant in view._used:
		if part.group != "mesh":
			continue
		var name := "vehicle"
		var at := Transform3D()
		if part in view._rider_parts:
			name = "rider"
			at.origin.y = view.seat_lift(kind)
			out.rider_colors = _colors(part.multimesh.mesh)
		# UV2 has the axle of a wheel: its height with 10, and the front one has the larger z. In a finished form (plan 0040) it has
		# the number of the part.
		var arrays: Array = part.multimesh.mesh.surface_get_arrays(0)
		var axles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if name == "vehicle" else PackedVector2Array()
		var parts: Array = FinishedModel.facts_of(TrafficView.VEHICLES[kind]).get("parts", []) if name == "vehicle" else []
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			var its := name
			if not parts.is_empty():
				var own: Dictionary = parts[int(absf(axles[i].x) + 0.03)]
				if int(own.kind) == FinishedModel.WHEEL:
					its = own.node
			elif not axles.is_empty() and axles[i].y > 5.0:
				its = "front_wheel" if axles[i].x > 0.0 else "rear_wheel"
			(out[its] as Array).append(at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
	for its: String in ["vehicle", "front_wheel", "rear_wheel", "rider"]:
		out[its] = PackedVector3Array(out[its])
	return out


## The color of each triangle of a mesh.
static func _colors(mesh: Mesh) -> PackedColorArray:
	var out := PackedColorArray()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in index.size() / 3:
			out.append((arrays[Mesh.ARRAY_COLOR] as PackedColorArray)[index[3 * t]])
	return out


## The triangles of the mid level under a node (and not under a node of
## "without"), with the materials of "only" (empty: all), in the frame of the model.
static func _mid(model: WorldModel, node_name: String, without: Array = [], only: Array = []) -> PackedVector3Array:
	var out := PackedVector3Array()
	var level := model.level("mid")
	var top := level.find_child(node_name, true, false)
	for node in [top] + top.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or without.any(func(name: String) -> bool:
				var other := level.find_child(name, true, false)
				return other != null and (other == mi or other.is_ancestor_of(mi))):
			continue
		var at := TrafficView._in_model(model, mi)
		for s in mi.mesh.get_surface_count():
			var material := mi.get_active_material(s)
			if not only.is_empty() and not String(material.resource_name).get_file().begins_with(only[0]):
				continue
			var arrays := mi.mesh.surface_get_arrays(s)
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				out.append(at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
	return out


# --- the surfaces ----------------------------------------------------------------------------

## Places on the triangles, at most "step" m from each other.
static func _places(faces: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for t in range(0, faces.size(), 3):
		var a := faces[t]
		var u := faces[t + 1] - a
		var v := faces[t + 2] - a
		var n := maxi(1, ceili(maxf(maxf(u.length(), v.length()), (u - v).length()) / step))
		for i in n + 1:
			for j in n + 1 - i:
				out.append(a + u * (float(i) / n) + v * (float(j) / n))
	return out


static func _cells(places: PackedVector3Array) -> Dictionary:
	var out := {}
	for p in places:
		var key := Vector3i((p / CELL_M).floor())
		if not out.has(key):
			out[key] = PackedVector3Array()
		var list: PackedVector3Array = out[key]
		list.append(p)
		out[key] = list
	return out


## The places of "wanted" that have no place of "cells" within "most" m (most <= CELL_M).
static func _missing(wanted: PackedVector3Array, cells: Dictionary, most: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in wanted:
		var key := Vector3i((p / CELL_M).floor())
		var found := false
		for dx in [0, -1, 1]:
			for dy in [0, -1, 1]:
				for dz in [0, -1, 1]:
					for q: Vector3 in cells.get(key + Vector3i(dx, dy, dz), PackedVector3Array()):
						if p.distance_to(q) <= most:
							found = true
							break
					if found:
						break
				if found:
					break
			if found:
				break
		if not found:
			out.append(p)
	return out


## The places that show from LOOKS_LEAST of LOOKS directions, with the triangles of "all" in front of them.
static func _that_show(places: PackedVector3Array, all: PackedVector3Array) -> PackedVector3Array:
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(all)
	var out := PackedVector3Array()
	var ways: Array[Vector3] = []
	for i in LOOKS:
		var y := 0.9 * (i + 0.5) / LOOKS
		var turn := i * PI * (3.0 - sqrt(5.0))
		ways.append(Vector3(sqrt(1.0 - y * y) * cos(turn), y, sqrt(1.0 - y * y) * sin(turn)))
	for p in places:
		var shows := 0
		for way in ways:
			var hit := mesh.intersect_ray(p + way * 3.0, -way)
			if hit.is_empty() or (hit.position as Vector3).distance_to(p) < BEHIND_M or (hit.position - p).dot(way) < 0.0:
				shows += 1
				if shows == LOOKS_LEAST:
					out.append(p)
					break
	return out


## The sizes (m, the longest side) of the groups of places that are near each other.
static func _groups(places: PackedVector3Array) -> Array[Array]:
	var left := Array(places)
	var groups: Array[Array] = []
	while not left.is_empty():
		var group: Array[Vector3] = [left.pop_back()]
		var i := 0
		while i < group.size():
			for k in range(left.size() - 1, -1, -1):
				if (left[k] as Vector3).distance_to(group[i]) < NEAR_M:
					group.append(left[k])
					left.remove_at(k)
			i += 1
		var box := _box(PackedVector3Array(group))
		groups.append([snappedf(box.get_longest_axis_size(), 0.001), group.size(), box.get_center().snappedf(0.01)])
	return groups


static func _box(places: PackedVector3Array) -> AABB:
	var box := AABB(places[0], Vector3.ZERO)
	for p in places:
		box = box.expand(p)
	return box


# --- the tests -------------------------------------------------------------------------------

func test_a_near_vehicle_on_low_has_its_fork_its_handlebar_and_its_mirrors() -> void:
	for kind in TrafficView.VEHICLES.size():
		var id := TrafficView.VEHICLES[kind]
		# The other vehicles have the meshes of WideModel at each preset (plan 0037, R16; test_traffic_view.gd).
		if WideModel.has(id):
			continue
		var model := WorldModel.make(id, WorldMaterials.DEFAULT_PAINT, "", {}, ["mid", "far"])
		# All that turns with the fork, but not its wheel: the handlebar is in it.
		var root_name := String(model.level("mid").get_child(0).name)
		var fork := _that_show(_places(_mid(model, "fork", ["front_wheel"]), 0.03), _mid(model, root_name))
		assert_gt(_box(fork).size.x, 0.6, "%s: the fork of the mid level has its handlebar" % id)
		var glass := _mid(model, "fork", ["front_wheel"], ["glass"])
		if id != "scooter_tay_ga_1":
			# The scooter of World has no mirrors.
			assert_gt(glass.size(), 0, "%s: the mid level has mirrors" % id)
		for distance in DISTANCES:
			var shown := _shown(kind, 0, distance)
			var cells := _cells(_places(shown.vehicle, 0.012))
			var missing := _missing(fork, cells, PART_M)
			# A corner of a part can be rounder. A part is not away.
			var groups := _groups(missing.slice(0, 2000))
			groups.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			gut.p("%s at %d m: %d of %d places have no surface, groups [size, places, middle]: %s" % [
					id, distance, missing.size(), fork.size(), groups.slice(0, 6)])
			assert_true(groups.is_empty() or float(groups[0][0]) < CORNER_M,
					"%s at %d m: %d of %d places of the fork, the handlebar, and the mirrors have no surface, the largest group: %s" % [
					id, distance, missing.size(), fork.size(), [] if groups.is_empty() else groups[0]])
		model.free()


func test_a_near_vehicle_on_low_has_two_round_tires() -> void:
	for kind in TrafficView.VEHICLES.size():
		var id := TrafficView.VEHICLES[kind]
		# The other vehicles have the meshes of WideModel at each preset (plan 0037, R16; test_traffic_view.gd).
		if WideModel.has(id):
			continue
		var model := WorldModel.make(id, WorldMaterials.DEFAULT_PAINT, "", {}, ["mid", "far"])
		for wheel in TrafficView.WHEELS:
			var tire := _mid(model, wheel, [], ["tire"])
			var box := _box(tire)
			var middle := box.get_center()
			var radius := maxf(box.size.y, box.size.z) / 2.0
			for distance in DISTANCES:
				var places := _places(_shown(kind, 0, distance)[wheel], 0.01)
				# The farthest place from the axle in each of 36 directions.
				var reach := PackedFloat32Array()
				reach.resize(36)
				for p in places:
					var q := Vector2(p.z - middle.z, p.y - middle.y)
					var at := int(fposmod(q.angle(), TAU) / TAU * 36.0) % 36
					reach[at] = maxf(reach[at], q.length())
				var least := radius
				for r in reach:
					least = minf(least, r)
				assert_gt(least, radius - TIRE_M, "%s at %d m, %s: the tire goes to %.3f m of %.3f m in each direction" % [
						id, distance, wheel, least, radius])
		model.free()


func test_a_near_rider_on_low_has_a_helmet_with_no_hole() -> void:
	for rider in TrafficView.RIDERS.size():
		var id := TrafficView.RIDERS[rider]
		# The helmet of the mid level, in the pose of the rider.
		var part: Variant = view._riders[rider].parts.mid
		var mid_faces: PackedVector3Array = part.multimesh.mesh.get_faces()
		var mid_colors := _colors(part.multimesh.mesh)
		var lift := Vector3(0.0, view.seat_lift(0), 0.0)
		var mid_mesh := TriangleMesh.new()
		mid_mesh.create_from_faces(mid_faces)
		var top := _box(mid_faces).end.y
		var head := PackedVector3Array()
		for p in mid_faces:
			if p.y > top - 0.1:
				head.append(p)
		var middle := _box(head).get_center() - Vector3(0.0, 0.04, 0.0)
		var color := mid_colors[int(mid_mesh.intersect_ray(middle + Vector3(0.0, 0.5, 0.0), Vector3.DOWN).face_index)]
		for distance in DISTANCES:
			var shown := _shown(0, rider, distance)
			var low_mesh := TriangleMesh.new()
			low_mesh.create_from_faces(shown.rider)
			var rays := 0
			var holes := 0
			for i in 400:
				var y := (i + 0.5) / 400.0
				var turn := i * PI * (3.0 - sqrt(5.0))
				var d := Vector3(sqrt(1.0 - y * y) * cos(turn), y, sqrt(1.0 - y * y) * sin(turn))
				var from := middle + d * 0.6
				var hit := mid_mesh.intersect_ray(from, -d)
				# Only the places where the mid level shows its helmet, but not at its edge.
				if hit.is_empty() or not _same(mid_colors[int(hit.face_index)], color) or (hit.position as Vector3).y < top - 0.09 \
						or _at_the_edge(mid_mesh, mid_colors, color, from, d):
					continue
				rays += 1
				var low := low_mesh.intersect_ray(from + lift, -d)
				if low.is_empty() or not _same((shown.rider_colors as PackedColorArray)[int(low.face_index)], color) \
						or (low.position as Vector3).distance_to((hit.position as Vector3) + lift) > HELMET_M:
					holes += 1
			assert_gt(rays, 150, "%s: the mid level has a helmet" % id)
			assert_eq(holes, 0, "%s at %d m: %d of %d places of the helmet show no helmet" % [id, distance, holes, rays])


## True when a ray beside this one (EDGE_M) does not show the helmet.
static func _at_the_edge(mesh: TriangleMesh, colors: PackedColorArray, color: Color, from: Vector3, d: Vector3) -> bool:
	var side := d.cross(Vector3.UP).normalized() * EDGE_M
	for beside: Vector3 in [side, -side, side.cross(d), -side.cross(d)]:
		var hit := mesh.intersect_ray(from + beside, -d)
		if hit.is_empty() or not _same(colors[int(hit.face_index)], color):
			return true
	return false


static func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.12
