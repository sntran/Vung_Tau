class_name TrafficTable
extends RefCounted
## The numbers of the traffic of data/traffic.json (plan 0032, D7): the level at
## a time of the day, the vehicles each minute on a lane, the speeds, and the
## kind of a new vehicle. Content checks the file (ContentChecker).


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
static func speed_range(traffic: Dictionary, hem: bool) -> Vector2:
	var kmh: Array = traffic.get("speed_kmh", {}).get("hem" if hem else "street", [0.0, 0.0])
	return Vector2(float(kmh[0]), float(kmh[1])) / 3.6


## The kind of a vehicle for a random number r from 0 to 1, by the shares of "mix".
static func pick_vehicle(traffic: Dictionary, r: float) -> String:
	var mix: Dictionary = traffic.get("mix", {})
	var total := 0.0
	var last := ""
	for vehicle: String in mix:
		total += float(mix[vehicle])
		last = vehicle
		if r < total:
			return vehicle
	return last


static func _level_in(hours: Array, minute: float) -> String:
	for part: Dictionary in hours:
		if minute >= float(part.from) and minute < float(part.before):
			return part.level
	return ""
