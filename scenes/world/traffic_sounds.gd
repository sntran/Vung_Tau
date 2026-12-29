class_name TrafficSounds
extends Node3D
## Plan 0032, D12, R9: the sounds of the traffic. The engines of the NEAREST
## vehicles within RANGE m of the ear: the loop of the engine of plan 0018
## (Tones.scooter_engine()) in an AudioStreamPlayer3D at each of them, softer
## with the distance, its pitch by the speed of the vehicle. The horn
## (Tones.horn()) where a vehicle sounds it (D9). A player of an engine stays
## with its vehicle while the vehicle is one of the nearest, so that its sound
## does not jump.

const NEAREST := 4
const RANGE := 40.0
## The pitch of the loop at rest and at Traffic.MAX_SPEED (as the scooter that
## I ride: Riding.ENGINE_PITCH).
const PITCH := Vector2(1.0, 2.6)
const ENGINE_DB := -8.0
const HORN_DB := -2.0
## The distance at which a sound has its full volume (m).
const UNIT_SIZE := 4.0
## The engine and the horn are at this height over the ground (m).
const LIFT := 0.5

var engines: Array[AudioStreamPlayer3D] = []
var horn: AudioStreamPlayer3D
var car_horn: AudioStreamPlayer3D
## The id of the vehicle of each engine, or -1.
var heard: Array[int] = []
## The distance from the ear to the nearest engine that sounds (m), or INF.
var nearest_m := INF


func _init() -> void:
	name = "TrafficSounds"
	var loop := Tones.scooter_engine()
	for i in NEAREST:
		engines.append(_player("Engine%d" % i, loop, ENGINE_DB))
		heard.append(-1)
	horn = _player("Horn", Tones.horn(), HORN_DB)
	car_horn = _player("CarHorn", Tones.car_horn(), HORN_DB)


func _player(node_name: String, stream: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.name = node_name
	sound.stream = stream
	sound.volume_db = volume_db
	sound.unit_size = UNIT_SIZE
	sound.max_distance = RANGE
	add_child(sound)
	return sound


## One frame: the vehicles ([id, ground point (Vector3), speed (m/s)] each)
## and the ear.
func update(vehicles: Array, ear: Vector3) -> void:
	# PT-94: only the NEAREST ones in their order, with no sort of all.
	var near: Array = []
	for v: Array in vehicles:
		var d := ear.distance_to(v[1])
		if d > RANGE or near.size() == NEAREST and d >= near[NEAREST - 1][0]:
			continue
		var k := near.size()
		while k > 0 and near[k - 1][0] > d:
			k -= 1
		near.insert(k, [d, v])
		if near.size() > NEAREST:
			near.resize(NEAREST)
	nearest_m = near[0][0] if not near.is_empty() else INF
	var wanted := {}
	for entry: Array in near:
		wanted[entry[1][0]] = entry[1]
	# An engine stops when its vehicle is not one of the nearest.
	for i in NEAREST:
		if heard[i] >= 0 and not wanted.has(heard[i]):
			heard[i] = -1
			engines[i].stop()
	for id: int in wanted:
		var i := heard.find(id)
		if i < 0:
			i = heard.find(-1)
			heard[i] = id
			engines[i].play(fmod(0.27 * i, 1.0))
		var v: Array = wanted[id]
		engines[i].global_position = (v[1] as Vector3) + Vector3(0.0, LIFT, 0.0)
		engines[i].pitch_scale = lerpf(PITCH.x, PITCH.y, clampf(float(v[2]) / Traffic.MAX_SPEED, 0.0, 1.0))


## D9: a horn at the point: the horn of a scooter, or the horn of a car (plan 0037, R15).
func honk(at: Vector3, car := false) -> void:
	var sound := car_horn if car else horn
	sound.global_position = at + Vector3(0.0, LIFT, 0.0)
	sound.play()


## No sound (no traffic).
func silence() -> void:
	for i in NEAREST:
		heard[i] = -1
		engines[i].stop()
	nearest_m = INF
