extends GutTest
## Report 0035, D-0035-09: the wires from a pole to a house end on the front of
## the house, HOUSE_WIRE_HEIGHT over the ground there. The game read the height of
## the ground at another point: 216 of 371 ends were more than 1 m wrong.

## An end is at most this far from its height (m).
const WRONG_M := 0.05


func test_each_wire_to_a_house_ends_at_its_height_over_the_ground() -> void:
	var w := VungTau.new()
	w.data = GeoData.open()
	var poles := StreetPoles.new()
	poles._world = w
	var file: Dictionary = JSON.parse_string(GeoData.read_text(w.data.root.path_join(StreetPoles.FILE)))
	var ends := 0
	var wrong := 0
	var low := 0
	var most := 0.0
	for street: Dictionary in file.streets:
		for wire: Array in (street.get("across", []) as Array) + (street.get("drops", []) as Array):
			var front := Vector2(float(wire[1]), float(wire[2]))
			var over := poles.drop_end(front).y - w.data.height_at(front.x, front.y, true)
			ends += 1
			wrong += 1 if absf(over - StreetPoles.HOUSE_WIRE_HEIGHT) > WRONG_M else 0
			low += 1 if over < 1.0 else 0
			most = maxf(most, absf(over - StreetPoles.HOUSE_WIRE_HEIGHT))
	assert_gt(ends, 300, "the file has the wires to the houses")
	assert_eq(wrong, 0, "%d of %d ends are more than %.2f m from %.1f m over the ground (the most %.1f m; %d ends lower than 1 m)" % [
			wrong, ends, WRONG_M, StreetPoles.HOUSE_WIRE_HEIGHT, most, low])
	poles.free()
	w.free()
