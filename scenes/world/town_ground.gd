class_name TownGround
extends RefCounted
## The paved ground of the town near the camera (plan 0036, step 3, R10): no bare
## soil between a sidewalk and a house. The tool tools/geo/geodata/paving.py puts a
## picture of the paved ground into each chunk file of the town ("paved": one byte
## for each square meter, zlib in base64). This class keeps the pictures of the
## chunks around the camera in one texture that repeats: a chunk always has the
## same place in it, so that a move of the camera writes only the new chunks.
## shaders/terrain.gdshader reads it. The red channel is the paved ground, and the
## green channel is the grass of the medians ("green" of the chunk file).
##
## A second texture has the ground of each house (plan 0037, R7; "yards" of the chunk
## file: a WebP picture with no loss, red and green): the look of the house, and the direction
## of its front. The sidewalks read it too (shaders/street.gdshader).

## The side of a chunk (m), the same as the pixels of its picture.
const SIDE := 256
## The texture has this many chunks on each side: the camera is at least 384 m from its edge.
const CHUNKS := 4

var texture: ImageTexture
var yards: ImageTexture
## The count of the uploads, and the longest update (microseconds), for the tests.
var uploads := 0
var most_us := 0
var _image: Image
var _yard_image: Image
## Slot -> [the chunk that the slot is for, true when its picture is in].
var _slots: Dictionary = {}


func _init() -> void:
	_image = Image.create_empty(SIDE * CHUNKS, SIDE * CHUNKS, false, Image.FORMAT_RG8)
	texture = ImageTexture.create_from_image(_image)
	_yard_image = Image.create_empty(SIDE * CHUNKS, SIDE * CHUNKS, false, Image.FORMAT_RG8)
	yards = ImageTexture.create_from_image(_yard_image)


## The bytes of a chunk file ("paved", "green", or "yards") as they stay in memory (compressed).
static func bytes_of(chunk: Dictionary, key := "paved") -> PackedByteArray:
	return Marshalls.base64_to_raw(str(chunk[key])) if chunk.has(key) else PackedByteArray()


## [the paved ground, the grass, the ground of the houses] of a chunk file, for paved_of of update().
static func parts_of(chunk: Dictionary) -> Array[PackedByteArray]:
	return [bytes_of(chunk), bytes_of(chunk, "green"), bytes_of(chunk, "yards")]


## The picture of a chunk, or an empty array.
static func values_of(bytes: PackedByteArray) -> PackedByteArray:
	return bytes.decompress(SIDE * SIDE, FileAccess.COMPRESSION_DEFLATE) if not bytes.is_empty() else PackedByteArray()


## The chunks of the texture for a camera at this place.
static func chunks_at(focus: Vector3) -> Array[Vector2i]:
	var first := Vector2i(roundi(focus.x / SIDE), roundi(focus.z / SIDE)) - Vector2i(CHUNKS, CHUNKS) / 2
	var out: Array[Vector2i] = []
	for i in CHUNKS * CHUNKS:
		out.append(first + Vector2i(i % CHUNKS, i / CHUNKS))
	return out


## The picture of a chunk with the two channels, or null for a chunk with neither.
static func picture_of(parts: Array) -> Image:
	var paved := values_of(parts[0])
	var green := values_of(parts[1])
	if paved.size() != SIDE * SIDE and green.size() != SIDE * SIDE:
		return null
	if green.size() != SIDE * SIDE:
		# The common case, with no loop over the pixels: a conversion fills the green channel with 0.
		var one := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, paved)
		one.convert(Image.FORMAT_RG8)
		return one
	if paved.size() != SIDE * SIDE:
		paved.resize(SIDE * SIDE)
		paved.fill(0)
	var values := PackedByteArray()
	values.resize(SIDE * SIDE * 2)
	for i in SIDE * SIDE:
		values[i * 2] = paved[i]
		values[i * 2 + 1] = green[i]
	return Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RG8, values)


## The picture of the ground of the houses of a chunk, or null.
static func yards_of(parts: Array) -> Image:
	var out := Image.new()
	if parts[2].is_empty() or out.load_webp_from_buffer(parts[2]) != OK or out.get_size() != Vector2i(SIDE, SIDE):
		return null
	out.convert(Image.FORMAT_RG8)
	return out


## Writes the chunks that are new. paved_of(chunk) gives parts_of() its file, or null when the chunk is not loaded yet.
func update(focus: Vector3, paved_of: Callable) -> void:
	var start := Time.get_ticks_usec()
	var changed := false
	for key in chunks_at(focus):
		var slot := Vector2i(posmod(key.x, CHUNKS), posmod(key.y, CHUNKS))
		var now: Array = _slots.get(slot, [null, true])
		if now[0] == key and now[1]:
			continue
		var parts: Variant = paved_of.call(key)
		if now[0] == key and parts == null:
			continue
		var picture := picture_of(parts) if parts != null else null
		var rect := Rect2i(slot * SIDE, Vector2i(SIDE, SIDE))
		if picture:
			_image.blit_rect(picture, Rect2i(0, 0, SIDE, SIDE), rect.position)
		else:
			_image.fill_rect(rect, Color.BLACK)
		var yard := yards_of(parts) if parts != null else null
		if yard:
			_yard_image.blit_rect(yard, Rect2i(0, 0, SIDE, SIDE), rect.position)
		_slots[slot] = [key, parts != null]
		changed = true
	if changed:
		texture.update(_image)
		yards.update(_yard_image)
		uploads += 1
		most_us = maxi(most_us, Time.get_ticks_usec() - start)


## The part of the square meter at (x, z) that is paved, 0 to 1 (for the tests).
func at(x: float, z: float) -> float:
	return color_at(x, z).r


func color_at(x: float, z: float) -> Color:
	return _image.get_pixel(posmod(floori(x), SIDE * CHUNKS), posmod(floori(z), SIDE * CHUNKS))


## [the look of the ground of the house at (x, z), the direction of its front], 0 to 1 (for the tests).
func yard_at(x: float, z: float) -> Vector2:
	var c := _yard_image.get_pixel(posmod(floori(x), SIDE * CHUNKS), posmod(floori(z), SIDE * CHUNKS))
	return Vector2(c.r, c.g)
