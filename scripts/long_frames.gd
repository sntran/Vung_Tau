class_name LongFrames
extends RefCounted
## Plan 0037, step 3 (open finding D-0036-01): the record of the long frames of a play test. Some rides had one frame of 2 s to
## 12 s, and nothing said what the game did in it. Playtest calls frame() at the start of each frame. A frame longer than
## LONG_MS gives one line: the time of its parts, and what was new after it.

const LONG_MS := 900.0
const MOST_LINES := 20
const PIPELINES := {
	"2D": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	"new meshes": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	"new surfaces": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	"the draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	"special forms": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
}
const COUNTS := {
	"nodes": Performance.OBJECT_NODE_COUNT,
	"resources": Performance.OBJECT_RESOURCE_COUNT,
}

## A frame longer than this gives a line (ms).
var long_ms := LONG_MS
## The lines of the long frames, and the times of the frame now (µs).
var lines := PackedStringArray()
var _start := 0
var _pre_draw := 0
var _post_draw := 0
var _before := {}


func _init() -> void:
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre_draw = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _post_draw = Time.get_ticks_usec())


## At the start of a frame. Returns the line of the frame before when it was long, or "".
func frame(where := Callable()) -> String:
	var now := Time.get_ticks_usec()
	var values := _values()
	var line := ""
	if _start > 0 and (now - _start) / 1000.0 > long_ms and lines.size() < MOST_LINES:
		var parts := PackedStringArray()
		if _pre_draw >= _start:
			parts.append("%d ms the scripts" % ((_pre_draw - _start) / 1000))
			if _post_draw >= _pre_draw:
				parts.append("%d ms the draw" % ((_post_draw - _pre_draw) / 1000))
				parts.append("%d ms after the draw and the physics" % ((now - _post_draw) / 1000))
		var fresh := PackedStringArray()
		for key: String in values:
			var more: int = int(values[key]) - int(_before.get(key, 0))
			if more != 0:
				fresh.append("%+d %s" % [more, key])
		line = "a frame of %d ms at %d ms of the run%s: %s; new: %s" % [(now - _start) / 1000, _start / 1000, where.call() if where.is_valid() else "",
				", ".join(parts), ", ".join(fresh) if not fresh.is_empty() else "nothing"]
		lines.append(line)
	_start = now
	_before = values
	return line


func _values() -> Dictionary:
	var out := {}
	for key: String in PIPELINES:
		out["pipelines of " + key] = RenderingServer.get_rendering_info(PIPELINES[key])
	for key: String in COUNTS:
		out[key] = int(Performance.get_monitor(COUNTS[key]))
	return out
