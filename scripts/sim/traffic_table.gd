class_name TrafficTable
extends RefCounted
## The numbers of the traffic of data/traffic.json (plan 0032, D7): the level at
## a time of the day, the vehicles each minute on a lane, the speeds, and the
## kind of a new vehicle. Content checks the file (ContentChecker).

## Plan 0037, R12: the alpha of the paint of a taxi: white, or white and green.
const TAXI := 0.8
const TAXI_GREEN := 0.6


## The level of the traffic on a street at a minute of the day. On the streets
## of "coast", the hours of "coast" come first.
static func level_at(traffic: Dictionary, street: String, minute: float) -> String:
	var m := fposmod(minute, 1440.0)
	var coast: Dictionary = traffic.get("coast", {})
	if street != "" and street in coast.get("streets", []):
		var level := _level_in(coast.get("hours", []), m)
		if level != "":
			return level
	return _level_in(traffic.get("hours", []), m)


## The vehicles each minute in each direction of a lane of a road. A hẻm has
## the numbers of "alley". A kind that the table does not have has none.
static func rate(traffic: Dictionary, kind: String, hem: bool, street: String, minute: float) -> float:
	var level: Dictionary = traffic.get("levels", {}).get(level_at(traffic, street, minute), {})
	return float(level.get("alley" if hem else kind, 0.0))


## The range of the speeds in meters each second: x is the lowest, y the highest.
## A vehicle with its own "speed_kmh" in "vehicles" has that range, and in a hẻm at most the range of a hẻm.
static func speed_range(traffic: Dictionary, hem: bool, vehicle := "") -> Vector2:
	var kmh: Array = traffic.get("speed_kmh", {}).get("hem" if hem else "street", [0.0, 0.0])
	var own: Array = traffic.get("vehicles", {}).get(vehicle, {}).get("speed_kmh", [])
	if own.size() == 2:
		kmh = [minf(float(own[0]), float(kmh[0])), minf(float(own[1]), float(kmh[1]))] if hem else own
	return Vector2(float(kmh[0]), float(kmh[1])) / 3.6


## The kind of a vehicle for a random number r from 0 to 1, by the shares of "mix" for a place: "main"
## (the kinds of road of "main_kinds"), "street", "hem", or "coast" (the streets of "coast"). Near a market the
## shares of "market" come in too. A kind with "hours" comes only then, and "more" makes its share larger at some
## hours (plan 0037, R14). The two-wheelers of "mix.two_wheelers" have the rest of the shares.
static func pick_vehicle(traffic: Dictionary, r: float, place := "main", minute := 600.0, market := false) -> String:
	var total := 0.0
	for one: Array in shares(traffic, place, minute, market):
		total = one[1]
		if r < total:
			return one[0]
	return pick_two_wheeler(traffic, (r - total) / maxf(1.0 - total, 0.001))


## The vehicles of pick_vehicle() at a place and a minute, with the sum of the shares up to each one: [[vehicle, sum], …].
static func shares(traffic: Dictionary, place: String, minute: float, market: bool) -> Array:
	var mix: Dictionary = traffic.get("mix", {})
	var total := 0.0
	var m := fposmod(minute, 1440.0)
	var out: Array = []
	for part: Dictionary in [mix.get(place, {}), mix.get("market", {}) if market else {}]:
		for vehicle: String in part:
			total += float(part[vehicle]) * _part_at(traffic, vehicle, m)
			out.append([vehicle, total])
	return out


## A two-wheeler with an engine for a random number r from 0 to 1.
static func pick_two_wheeler(traffic: Dictionary, r: float) -> String:
	var some: Dictionary = traffic.get("mix", {}).get("two_wheelers", {})
	var total := 0.0
	var last := ""
	for vehicle: String in some:
		total += float(some[vehicle])
		last = vehicle
		if r < total:
			return vehicle
	return last


## How many times its share of "mix" a vehicle has at a minute of the day (0: it does not come).
static func _part_at(traffic: Dictionary, vehicle: String, minute: float) -> float:
	var kind: Dictionary = traffic.get("vehicles", {}).get(vehicle, {})
	var hours: Array = kind.get("hours", [])
	if hours.size() == 2 and (minute < float(hours[0]) or minute >= float(hours[1])):
		return 0.0
	var times := float(traffic.get("old_town", 1.0)) if kind.get("old", false) else 1.0
	for more: Dictionary in kind.get("more", []):
		if minute >= float(more.from) and minute < float(more.before):
			times *= float(more.times)
	return times


## The paint of a vehicle for two random numbers: a color of its "paints" ([color, share] each). A taxi (the
## share "taxi" of its kind) is white, and one in two of them is white and green: its alpha says it (TAXI).
static func pick_paint(kind: Dictionary, r: float, t: float) -> Color:
	var taxi := float(kind.get("taxi", 0.0))
	if t < taxi:
		return Color(1.0, 1.0, 1.0, TAXI if t < taxi / 2.0 else TAXI_GREEN)
	var last := Color.WHITE
	for paint: Array in kind.get("paints", []):
		last = Color(str(paint[0]))
		r -= float(paint[1])
		if r < 0.0:
			break
	return last


## Plan 0037, R21: the number of the goods of a new vehicle, or -1 for none. r and t are random numbers.
## "parts" has how often each arrangement of its goods comes (WideModel.goods_of()).
static func pick_goods(kind: Dictionary, parts: Array, near_market: bool, r: float, t: float) -> int:
	var share: Array = kind.get("goods", [])
	if share.size() != 2 or parts.is_empty() or r >= float(share[1 if near_market else 0]):
		return -1
	var total := 0.0
	for part: float in parts:
		total += part
	t *= total
	for i in parts.size():
		t -= parts[i]
		if t < 0.0:
			return i
	# t was the whole total: the first load that comes at all.
	for i in parts.size():
		if parts[i] > 0.0:
			return i
	return -1


## Plan 0037, R13, and plan 0038, R5 and R7: the row of the persons who ride with the rider of a motorbike, or of
## the load behind the rider ("load"), or -1 for a rider alone. "rows" is WideModel.people_of(): "count" is the number
## of the persons, and "part" is how often the row comes among the rows with the same number, or among the loads
## (0: only as a rare sight, R12). "riders.more" has the share of the motorbikes for each number of persons,
## "riders.load" the share with a load, and "riders.school" the hours when the school children ("school") come more
## often. r and t are random numbers.
static func pick_with(traffic: Dictionary, rows: Array, minute: float, r: float, t: float) -> int:
	var riders: Dictionary = traffic.get("riders", {})
	var count := 0
	r -= float(riders.get("load", 0.0))
	var load_there := r < 0.0
	for key: String in riders.get("more", {}):
		if load_there:
			break
		r -= float(riders.more[key])
		if r < 0.0:
			count = int(key)
			break
	if count == 0 and not load_there:
		return -1
	var school := 1.0
	for hours: Dictionary in riders.get("school", []):
		if minute >= float(hours.from) and minute < float(hours.before):
			school = float(hours.times)
	var parts: Array[float] = []
	var total := 0.0
	for row: Dictionary in rows:
		var part := float(row.get("part", 1.0)) * (school if row.get("school", false) else 1.0) if (row.get("load", false) if load_there else int(row.count) == count and not row.get("load", false)) else 0.0
		parts.append(part)
		total += part
	t *= total
	for i in parts.size():
		t -= parts[i]
		if t < 0.0:
			return i
	return -1


## The most vehicles of a kind that drive at the same time (-1: no limit).
static func most_of(traffic: Dictionary, vehicle: String) -> int:
	var kind: Dictionary = traffic.get("vehicles", {}).get(vehicle, {})
	if not kind.has("most"):
		return -1
	return roundi(float(kind.most) * (float(traffic.get("old_town", 1.0)) if kind.get("old", false) else 1.0))


## The place of a road in "mix".
static func place_of(traffic: Dictionary, kind: String, hem: bool, street: String) -> String:
	if hem:
		return "hem"
	if street != "" and street in traffic.get("coast", {}).get("streets", []):
		return "coast"
	return "main" if kind in traffic.get("main_kinds", []) else "street"


static func _level_in(hours: Array, minute: float) -> String:
	for part: Dictionary in hours:
		if minute >= float(part.from) and minute < float(part.before):
			return part.level
	return ""
