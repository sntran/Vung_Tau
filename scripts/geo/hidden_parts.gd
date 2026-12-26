class_name HiddenParts
extends RefCounted
## Plan 0037, R1: the parts of the world that an eye in a street does not see
## (data/geo/build/hidden.json, made by tools/geo/hidden.py). The houses of a
## street hide most of the far ground and of the far town: the world does not
## draw these parts while the eye is in the cell. It is a table, so it costs
## nothing on a phone. A cell with no table, and an eye higher than eye_m above
## the ground (a roof, a hill), show all.

const FILE := "hidden.json"

## Off with --hidden=off, and in the play test that compares the pictures.
var on := true
## The number of the table of the eye now (0: no table, so all parts show).
var cell := 0
var _cell_m := 32.0
var _patch_m := 64.0
var _reach := 6
var _eye_m := 2.2
var _first := Vector2i.ZERO  # the first chunk
var _columns := 0
var _rows := 0
var _cell_columns := 0
var _cell_rows := 0
var _chunk_m := 256.0
var _mask_bytes := 0
var _index := PackedByteArray()
var _masks := PackedByteArray()
var _patch := Vector2i.ZERO  # the patch of the middle of the table of the patches


## The table of the folder of the geodata, or null when the file is not there.
static func open(folder: String, chunk_m: float) -> HiddenParts:
	var path := folder.path_join(FILE)
	if not GeoData.has_file(path):
		return null
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	return from_dictionary(parsed, chunk_m) if parsed is Dictionary else null


static func from_dictionary(d: Dictionary, chunk_m: float) -> HiddenParts:
	var result := HiddenParts.new()
	result._chunk_m = chunk_m
	result._cell_m = float(d.cell_m)
	result._patch_m = float(d.patch_m)
	result._reach = int(d.reach)
	result._eye_m = float(d.eye_m)
	result._first = Vector2i(int(d.x), int(d.z))
	result._columns = int(d.columns)
	result._rows = int(d.rows)
	result._cell_columns = int(d.cell_columns)
	result._cell_rows = int(d.cell_rows)
	result._mask_bytes = int(d.mask_bytes)
	result._index = Marshalls.base64_to_raw(str(d.index)).decompress(result._cell_columns * result._cell_rows * 2,
			FileAccess.COMPRESSION_DEFLATE)
	result._masks = Marshalls.base64_to_raw(str(d.masks)).decompress(int(d.cells) * result._mask_bytes,
			FileAccess.COMPRESSION_DEFLATE)
	result.on = GameState.arg_value("hidden") != "off"
	return result


## Takes the table of the cell of the eye. "ground" is the height of the ground
## under it. True when the parts that show can change.
func look(eye: Vector3, ground: float) -> bool:
	var next := _cell_at(eye, ground) if on else 0
	if next == cell:
		return false
	cell = next
	_patch = Vector2i(floori(floorf(eye.x / _cell_m) * _cell_m / _patch_m), floori(floorf(eye.z / _cell_m) * _cell_m / _patch_m))
	return true


func _cell_at(eye: Vector3, ground: float) -> int:
	if eye.y > ground + _eye_m:
		return 0
	var c := floori((eye.x - _first.x * _chunk_m) / _cell_m)
	var r := floori((eye.z - _first.y * _chunk_m) / _cell_m)
	if c < 0 or r < 0 or c >= _cell_columns or r >= _cell_rows:
		return 0
	return _index.decode_u16((r * _cell_columns + c) * 2)


## True when the eye does not see the chunk.
func chunk_hidden(key: Vector2i) -> bool:
	if cell == 0:
		return false
	var c := key.x - _first.x
	var r := key.y - _first.y
	if c < 0 or r < 0 or c >= _columns or r >= _rows:
		return false
	return not _bit(r * _columns + c)


## True when the eye sees none of the chunks from "first" to "last".
func chunks_hidden(first: Vector2i, last: Vector2i) -> bool:
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if not chunk_hidden(Vector2i(x, z)):
				return false
	return true


## True when the eye does not see the patch of the ground with this corner (m).
func patch_hidden(x: float, z: float) -> bool:
	if cell == 0:
		return false
	var c := roundi(x / _patch_m) - _patch.x + _reach
	var r := roundi(z / _patch_m) - _patch.y + _reach
	var size := _reach * 2 + 1
	if c < 0 or r < 0 or c >= size or r >= size:
		return false
	return not _bit((_columns * _rows + 7) / 8 * 8 + r * size + c)


## True when the eye does not see the ground at this point (m), and nothing up to 2 m above it (OVER_M of tools/geo/geodata/hidden.py).
func place_hidden(x: float, z: float) -> bool:
	return chunk_hidden(Vector2i(floori(x / _chunk_m), floori(z / _chunk_m))) \
			or patch_hidden(floorf(x / _patch_m) * _patch_m, floorf(z / _patch_m) * _patch_m)


func _bit(i: int) -> bool:
	return (_masks[(cell - 1) * _mask_bytes + (i >> 3)] >> (i & 7)) & 1 == 1
