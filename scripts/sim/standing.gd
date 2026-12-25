class_name Standing
extends RefCounted
## Plan 0037, step 5: the vehicles that stand still at the curb: the parked cars, trucks, and vans
## (R17), and the xích lô that wait for guests in the shade (R18). tools/city/standing.py finds the
## places (data/geo/build/standing.json), and Traffic shows them.

const FILE := "res://data/geo/build/standing.json"
const CELL := 64.0
## The parts of the day of the rows of the xích lô: [from, to] (minutes). At night they are at home.
const PARTS := {"morning": [330.0, 600.0], "noon": [600.0, 840.0], "afternoon": [840.0, 1350.0], "day": [360.0, 1350.0]}


class Row:
	var kind := ""
	var at := Vector3.ZERO
	var heading := Vector2.RIGHT
	## Its lane, and its place on it (m).
	var edge := -1
	var s := 0.0
	## The group of xích lô, or -1, and the part of the day.
	var group := -1
	var part := ""


var rows: Array[Row] = []
## The quán cóc: [the place, the heading of its front, the street, its number] each.
var stalls: Array = []
var _cells: Dictionary = {}  # Vector2i -> PackedInt32Array


static func load_file(path := FILE) -> Standing:
	if not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return of(parsed) if parsed is Dictionary else null


static func of(data: Dictionary) -> Standing:
	var out := Standing.new()
	for kind: String in data.get("cars", {}):
		for p: Array in data.cars[kind]:
			out._add(kind, p, -1, "")
	var groups: Array = data.get("xich_lo", [])
	for g in groups.size():
		for part: String in groups[g].rows:
			for p: Array in groups[g].rows[part]:
				out._add("xich_lo", p, g, part)
	for stall: Dictionary in data.get("quan_coc", []):
		var p: Array = stall.at
		out.stalls.append([Vector3(p[0], p[1], p[2]), Vector2(p[3], p[4]), str(stall.street), int(stall.seed)])
	return out


func _add(kind: String, p: Array, group: int, part: String) -> void:
	var row := Row.new()
	row.kind = kind
	row.at = Vector3(p[0], p[1], p[2])
	row.heading = Vector2(p[3], p[4]).normalized()
	row.edge = int(p[5])
	row.s = float(p[6])
	row.group = group
	row.part = part
	var cell := Vector2i((Vector2(row.at.x, row.at.z) / CELL).floor())
	if not _cells.has(cell):
		_cells[cell] = PackedInt32Array()
	_cells[cell].append(rows.size())
	rows.append(row)


## True when a row is there at a minute of the day. A parked car is always there.
func is_there(i: int, minute: float) -> bool:
	var part := rows[i].part
	return part == "" or (minute >= PARTS[part][0] and minute < PARTS[part][1])


## The rows within "radius" of a point.
func near(at: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var lo := Vector2i(((at - Vector2.ONE * radius) / CELL).floor())
	var hi := Vector2i(((at + Vector2.ONE * radius) / CELL).floor())
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			for i: int in _cells.get(Vector2i(x, z), PackedInt32Array()):
				if at.distance_squared_to(Vector2(rows[i].at.x, rows[i].at.z)) < radius * radius:
					out.append(i)
	return out
