class_name Grading
extends RefCounted
## The beauty pass of the Vũng Tàu world (plan 0026, R13): the exposure, the
## color adjustment, the warmth of the sun, the sky, the ambient light, the
## bloom, and the haze for each hour, from data/look/grading.json. The values
## between two hours are a mix of the two. The part of the renderer adds its
## values. The ambient light is for the presets with no SDFGI (Low, Medium, and
## the Mobile renderer): SDFGI does not use it.

const PATH := "res://data/look/grading.json"
## far_saturation (report 0026, D-0026-23, audit 6): the saturation of the far
## forest and its haze is 1 + this value (the shaders terrain and canopy).
## tint: the part of the color tint (tint_shadows and tint_highlights) in the frame.
## Plan 0037, R3: sun and ambient are the energy of the sun and of the light in the
## shade, sky_light is the part of the shade that comes from the sky, and day_mix mixes
## the sky and the haze to the colors of a clear day.
const NUMBERS: Array[String] = ["exposure", "saturation", "contrast", "sun_warmth", "sky_mix", "ambient_mix", "glow", "haze",
		"sea_mix", "far_saturation", "tint", "sun", "ambient", "sky_light", "day_mix"]
const COLORS: Array[String] = ["sun_color", "sky_top", "sky_horizon", "ambient_color", "haze_color", "sea_deep", "sea_shallow",
		"tint_highlights", "sun_day", "shade_day", "day_sky_top", "day_sky_horizon", "day_bounce", "day_haze"]

## The gloss of shaders/water.gdshader before the grading.
const SEA_ROUGHNESS := 0.06
const SEA_SPECULAR := 0.6

## The renderer of the web, and the renderer that has the same picture (see "web" in the data).
const WEB := "gl_compatibility"
const LIKE_WEB := "mobile"
## The light of the frame with no correction: the values of Environment.
const BRIGHTNESS := 1.0
const AGX_CONTRAST := 1.25
const AGX_WHITE := 16.29

static var _data: Dictionary = {}
static var _tints: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {"hours": []}
	return _data


## The values at the clock time (minutes after midnight) for the renderer
## ("mobile", "forward_plus", or "gl_compatibility"). Empty with no data. "shade" is
## true when the sun makes shade: only the web needs it (_for_web()).
static func at(minutes: float, renderer := "", shade := true) -> Dictionary:
	var hours: Array = data().get("hours", [])
	if hours.is_empty():
		return {}
	var hour := fposmod(minutes / 60.0, 24.0)
	var result := _mix(hours, hour)
	# The part of the renderer: values for all hours, and values for some hours
	# (its own "hours", 0 out of them).
	var extra: Dictionary = data().get("renderers", {}).get(LIKE_WEB if renderer == WEB else renderer, {})
	var extra_hours: Dictionary = _mix(extra.get("hours", []), hour)
	for key in NUMBERS:
		result[key] = float(result[key]) + float(extra.get(key, 0.0)) + float(extra_hours.get(key, 0.0))
	for key in COLORS:
		result[key] = Color(str(data().get(key, "#FFFFFF")))
	result["tint_shadows"] = Color(str(data().get("tint_shadows", "#000000")))
	# The gloss of the sea (report 0026, D-0026-06), with the part sea_mix of the hour.
	result["sea_roughness"] = float(data().get("sea_roughness", SEA_ROUGHNESS))
	result["sea_specular"] = float(data().get("sea_specular", SEA_SPECULAR))
	result["brightness"] = BRIGHTNESS
	result["agx_contrast"] = AGX_CONTRAST
	result["agx_white"] = AGX_WHITE
	# The energy of the sun that shows in the sky (VungTau.sun_in_sky): with and without shade, the same sky.
	result["sun_in_sky"] = result.sun
	if renderer == WEB:
		_for_web(result, shade)
	return result


## Plan 0037, step 1: the Compatibility renderer draws a sun with shade in a second pass, and it adds the two
## finished pictures, not their light. With no correction, each surface in the sun is almost white. These values
## give the picture of the other renderers. tools/look/web_light.py finds them.
static func _for_web(grade: Dictionary, shade: bool) -> void:
	var web: Dictionary = data().get("web", {})
	grade.sun_in_sky *= float(web.get("sun", 1.0))
	grade.sun *= float(web.get("sun_with_shade" if shade else "sun", 1.0))
	for key: String in ["exposure", "ambient", "contrast", "saturation"]:
		grade[key] *= float(web.get(key, 1.0))
	for key: String in ["brightness", "agx_contrast", "agx_white"]:
		grade[key] = float(web.get(key, grade[key]))


## The color correction of a tint (the environment: adjustment_color_correction):
## each channel goes from tint_shadows (black) to tint_highlights (white), with
## the part tint. Null when the tint is 0. The texture of a part (in steps of
## 0.05) is made one time.
static func tint_texture(grade: Dictionary) -> Texture2D:
	var part := snappedf(clampf(float(grade.get("tint", 0.0)), 0.0, 1.0), 0.05)
	if part <= 0.0:
		return null
	var key := "%s %s %.2f" % [grade.tint_shadows.to_html(false), grade.tint_highlights.to_html(false), part]
	if _tints.has(key):
		return _tints[key]
	var gradient := Gradient.new()
	gradient.set_color(0, Color.BLACK.lerp(grade.tint_shadows, part))
	gradient.set_color(1, Color.WHITE.lerp(grade.tint_highlights, part))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.use_hdr = false
	_tints[key] = texture
	return texture


## The values of a table of hours at an hour: a mix of the two hours around it.
## A value that an hour does not give is 0. Empty with no hours.
static func _mix(hours: Array, hour: float) -> Dictionary:
	if hours.is_empty():
		return {}
	var before: Dictionary = hours[0]
	var after: Dictionary = hours[hours.size() - 1]
	if hour <= float(before.hour):
		after = before
	elif hour >= float(after.hour):
		before = after
	else:
		for i in hours.size() - 1:
			if float(hours[i].hour) <= hour and hour <= float(hours[i + 1].hour):
				before = hours[i]
				after = hours[i + 1]
				break
	var span := float(after.hour) - float(before.hour)
	var t := (hour - float(before.hour)) / span if span > 0.0 else 0.0
	var result := {}
	for key in NUMBERS:
		result[key] = lerpf(float(before.get(key, 0.0)), float(after.get(key, 0.0)), t)
	return result
