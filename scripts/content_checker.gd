class_name ContentChecker
extends RefCounted
## Checks the content data (data/*.json) and returns a list of error texts.
##
## An empty list means that the data is correct. Each error text tells the
## file, the item, and the problem, so that the data is easy to correct.

const STATUS_VALUES := ["confirmed", "source", "check"]
const SPOT_KINDS := ["house", "shop", "stall", "cart", "place"]
const GROUND_TYPES := ["gate", "shop", "wall"]
const HOUSE_KINDS := ["tube", "villa", "hotel"]
const HOUSE_STYLES := ["old", "new"]
const ROOF_KINDS := ["flat", "metal", "tiles"]
const FRONT_TILES := ["none", "ground", "full"]
## The forms of address of plan 0003 (R20).
const ADDRESS_FORMS := ["bà", "cô", "chú", "bác", "anh", "chị", "em"]
## The events that start a message (data/messages.json).
const MESSAGE_EVENTS := ["start", "wake"]
const MINUTES_PER_DAY := 1440
const SUBTITLE_IDS := ["vi", "en", "both", "off"]

var errors: PackedStringArray = []


## Checks all content. "files" has the parsed JSON of each file: cards,
## spots, dialogue, layout, ui, messages, voices, sounds, manifest (the
## voice manifest), traffic, and sights. "audio_exists" tells if an audio file or a
## model exists (the tests replace it).
static func check_all(files: Dictionary, audio_exists := Callable()) -> PackedStringArray:
	var checker := ContentChecker.new()
	checker._check_all(files, audio_exists if audio_exists.is_valid() else ResourceLoader.exists)
	return checker.errors


func _check_all(files: Dictionary, audio_exists: Callable) -> void:
	var names := {"cards": "cards.json", "spots": "spots.json", "dialogue": "dialogue/hem.json",
			"layout": "world/hem_layout.json", "ui": "ui.json", "messages": "messages.json",
			"voices": "voices.json", "sounds": "sounds.json", "manifest": "assets/voices/manifest.json",
			"traffic": "traffic.json", "sights": "street_sights.json"}
	for key: String in names:
		if not _is_dict(files.get(key), names[key], "file"):
			return
	var card_ids := _check_cards(files.cards)
	var lines := _check_dialogue(files.dialogue, card_ids)
	var spot_ids := _check_spots(files.spots, files.dialogue, card_ids, lines)
	_check_layout(files.layout, spot_ids, files.spots)
	_check_ui(files.ui)
	_check_messages(files.messages, files.dialogue, card_ids)
	_check_voices(files.voices, files.dialogue)
	_check_sounds(files.sounds)
	_check_traffic(files.traffic, audio_exists)
	_check_sights(files.sights, files.traffic)
	_check_audio(files.dialogue, files.voices, files.manifest, audio_exists)
	for key: String in names:
		if key != "manifest":
			_check_text_nfc(files[key], names[key])


func _error(file: String, where: String, text: String) -> void:
	errors.append("%s: %s: %s" % [file, where, text])


func _is_dict(value: Variant, file: String, where: String) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		_error(file, where, "must be a JSON object")
		return false
	return true


## Records an error when a required field is missing or has the wrong type.
func _require(item: Dictionary, field: String, type: int, file: String, where: String) -> bool:
	if not item.has(field):
		_error(file, where, "required field \"%s\" is missing" % field)
		return false
	var value: Variant = item[field]
	var ok := typeof(value) == type
	# JSON numbers are floats. An integer field accepts a float with no fraction.
	if type == TYPE_INT and typeof(value) == TYPE_FLOAT:
		ok = is_equal_approx(value, roundf(value))
	if type == TYPE_FLOAT and typeof(value) == TYPE_INT:
		ok = true
	if ok and type == TYPE_STRING and String(value).strip_edges() == "":
		_error(file, where, "field \"%s\" is empty" % field)
		return false
	if not ok:
		_error(file, where, "field \"%s\" has the wrong type" % field)
	return ok


func _check_status(item: Dictionary, file: String, where: String) -> void:
	if _require(item, "status", TYPE_STRING, file, where):
		if not STATUS_VALUES.has(item.status):
			_error(file, where, "status \"%s\" must be one of %s" % [item.status, STATUS_VALUES])


func _check_minute(value: Variant, file: String, where: String, field: String) -> void:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		_error(file, where, "\"%s\" must be a number of minutes" % field)
		return
	if value < 0 or value > MINUTES_PER_DAY:
		_error(file, where, "\"%s\" is %s; it must be in the range 0 to 1440 minutes" % [field, value])


func _check_hours(item: Dictionary, file: String, where: String) -> void:
	if not item.has("hours"):
		_error(file, where, "required field \"hours\" is missing")
		return
	var hours: Variant = item.hours
	if hours == null:
		return
	if typeof(hours) != TYPE_DICTIONARY:
		_error(file, where, "\"hours\" must be null or an object with \"open\" and \"close\"")
		return
	for field: String in ["open", "close"]:
		if not hours.has(field):
			_error(file, where, "required field \"hours.%s\" is missing" % field)
			return
		_check_minute(hours[field], file, where, "hours.%s" % field)
	if hours.open >= hours.close:
		_error(file, where, "\"hours.open\" must be before \"hours.close\"")


## Checks "from" and "before" in a time rule.
func _check_time_rule(rule: Dictionary, file: String, where: String) -> void:
	for field: String in ["from", "before"]:
		if rule.has(field):
			_check_minute(rule[field], file, where, field)


func _check_vector3(value: Variant, file: String, where: String, field: String) -> void:
	if typeof(value) != TYPE_ARRAY or value.size() != 3:
		_error(file, where, "\"%s\" must be a list of 3 numbers (meters)" % field)
		return
	for number: Variant in value:
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT]:
			_error(file, where, "\"%s\" must be a list of 3 numbers (meters)" % field)
			return


func _check_card_refs(refs: Variant, card_ids: Dictionary, file: String, where: String) -> void:
	if typeof(refs) != TYPE_ARRAY:
		_error(file, where, "\"learn\" must be a list of card IDs")
		return
	for card_id: Variant in refs:
		if not card_ids.has(card_id):
			_error(file, where, "card ID \"%s\" does not exist" % card_id)


func _check_cards(cards: Dictionary) -> Dictionary:
	var file := "cards.json"
	var ids := {}
	if not _require(cards, "groups", TYPE_ARRAY, file, "file"):
		return ids
	if not _require(cards, "cards", TYPE_ARRAY, file, "file"):
		return ids
	for i in cards.cards.size():
		var card: Variant = cards.cards[i]
		var where := "card %d" % i
		if not _is_dict(card, file, where):
			continue
		if _require(card, "id", TYPE_STRING, file, where):
			where = "card \"%s\"" % card.id
			if ids.has(card.id):
				_error(file, where, "card ID is not unique")
			ids[card.id] = true
		for field: String in ["title", "vi", "body", "hint"]:
			_require(card, field, TYPE_STRING, file, where)
		if _require(card, "group", TYPE_STRING, file, where):
			if not cards.groups.has(card.group):
				_error(file, where, "group \"%s\" is not in \"groups\"" % card.group)
		_check_status(card, file, where)
	return ids


## Checks the dialogue file. Returns the lines: line ID -> "speech" or "text".
func _check_dialogue(dialogue: Dictionary, card_ids: Dictionary) -> Dictionary:
	var file := "dialogue/hem.json"
	var kinds := {}
	var speakers: Dictionary = {}
	if _require(dialogue, "speakers", TYPE_DICTIONARY, file, "file"):
		speakers = dialogue.speakers
	if _require(dialogue, "say_again", TYPE_DICTIONARY, file, "file"):
		if _require(dialogue.say_again, "vi", TYPE_STRING, file, "say_again") \
				and not "{address}" in dialogue.say_again.vi:
			_error(file, "say_again", "\"vi\" must have \"{address}\"")
		_require(dialogue.say_again, "en", TYPE_STRING, file, "say_again")
		_check_status(dialogue.say_again, file, "say_again")
	if _require(dialogue, "strings", TYPE_DICTIONARY, file, "file"):
		for field: String in ["status_open", "status_closed", "someone"]:
			_require(dialogue.strings, field, TYPE_STRING, file, "strings")
	if not _require(dialogue, "lines", TYPE_DICTIONARY, file, "file"):
		return kinds
	for line_id: String in dialogue.lines:
		var line: Variant = dialogue.lines[line_id]
		if typeof(line) == TYPE_DICTIONARY:
			kinds[line_id] = "speech" if line.has("speaker") else "text"
	for key: String in speakers:
		var where := "speaker \"%s\"" % key
		var speaker: Variant = speakers[key]
		if not _is_dict(speaker, file, where):
			continue
		_require(speaker, "name", TYPE_STRING, file, where)
		_require(speaker, "color", TYPE_STRING, file, where)
		if _require(speaker, "address", TYPE_STRING, file, where) and not ADDRESS_FORMS.has(speaker.address):
			_error(file, where, "address \"%s\" must be one of %s" % [speaker.address, ADDRESS_FORMS])
		if speaker.has("call_after"):
			_check_speech_ref(speaker.call_after, kinds, file, where, "call_after")
			var call: Variant = dialogue.lines.get(speaker.call_after)
			if typeof(call) == TYPE_DICTIONARY and call.get("speaker") != key:
				_error(file, where, "the line \"%s\" of \"call_after\" must have the speaker \"%s\"" % [speaker.call_after, key])
	for line_id: String in dialogue.lines:
		var line: Variant = dialogue.lines[line_id]
		var where := "line \"%s\"" % line_id
		if not _is_dict(line, file, where):
			continue
		_check_status(line, file, where)
		if not line.has("speaker"):
			_require(line, "text", TYPE_STRING, file, where)
			for field: String in ["replies", "actions", "then", "vi"]:
				if line.has(field):
					_error(file, where, "a line without a speaker is a description: it cannot have \"%s\"" % field)
			continue
		if not speakers.has(line.speaker):
			_error(file, where, "speaker \"%s\" does not exist" % line.speaker)
		_require(line, "vi", TYPE_STRING, file, where)
		_require(line, "en", TYPE_STRING, file, where)
		if line.has("text"):
			_error(file, where, "a spoken line has \"vi\" and \"en\", not \"text\"")
		if line.has("say"):
			_require(line, "say", TYPE_STRING, file, where)
		if line.has("voice_style") and (typeof(line.voice_style) != TYPE_STRING \
				or not String(line.voice_style).begins_with("[") or not String(line.voice_style).ends_with("]")):
			_error(file, where, "\"voice_style\" must be a tag like \"[cười]\"")
		if line.has("then"):
			_check_speech_ref(line.then, kinds, file, where, "then")
		if line.has("introduces") and line.introduces != line.speaker:
			_error(file, where, "\"introduces\" must be the speaker of the line, \"%s\"" % line.speaker)
		if line.has("learn"):
			_check_card_refs(line.learn, card_ids, file, where)
		_check_replies(line, kinds, card_ids, file, where)
	return kinds


## Checks that a field points to a spoken line.
func _check_speech_ref(value: Variant, kinds: Dictionary, file: String, where: String, field: String) -> void:
	if typeof(value) != TYPE_STRING or not kinds.has(value):
		_error(file, where, "\"%s\" points to line ID \"%s\" that does not exist" % [field, value])
	elif kinds[value] != "speech":
		_error(file, where, "\"%s\" points to line \"%s\" that has no speaker" % [field, value])


func _check_replies(line: Dictionary, kinds: Dictionary, card_ids: Dictionary, file: String, where: String) -> void:
	var ids := {}
	for field: String in ["replies", "actions"]:
		if not line.has(field):
			continue
		if typeof(line[field]) != TYPE_ARRAY:
			_error(file, where, "\"%s\" must be a list" % field)
			continue
		for i in line[field].size():
			var entry: Variant = line[field][i]
			var kind := "reply" if field == "replies" else "action"
			var ewhere := "%s %s %d" % [where, kind, i]
			if not _is_dict(entry, file, ewhere):
				continue
			if _require(entry, "id", TYPE_STRING, file, ewhere):
				ewhere = "%s %s \"%s\"" % [where, kind, entry.id]
				if ids.has(entry.id):
					_error(file, ewhere, "the ID is not unique in the line")
				ids[entry.id] = true
			if entry.has("learn"):
				_check_card_refs(entry.learn, card_ids, file, ewhere)
			for next_field: String in ["next", "next_said"]:
				if entry.has(next_field):
					_check_speech_ref(entry[next_field], kinds, file, ewhere, next_field)
			if field == "actions":
				_require(entry, "verb", TYPE_STRING, file, ewhere)
				_require(entry, "next", TYPE_STRING, file, ewhere)
				if _require(entry, "target", TYPE_STRING, file, ewhere) \
						and not (entry.target.begins_with("spot.") or entry.target.begins_with("npc.")):
					_error(file, ewhere, "\"target\" must be a test ID like \"spot.pho\" or \"npc.batu\"")
			elif entry.get("english", false):
				_require(entry, "en", TYPE_STRING, file, ewhere)
				if entry.has("vi"):
					_error(file, ewhere, "an English reply has \"en\" only")
			else:
				_require(entry, "vi", TYPE_STRING, file, ewhere)
				_require(entry, "en", TYPE_STRING, file, ewhere)


## Checks a list of time rules in "field". Each rule points to a line of
## the kind ("speech" or "text"). "speaker" (when it is not "") is the speaker
## that each spoken line must have.
func _check_line_rules(item: Dictionary, field: String, kind: String, card_ids: Dictionary,
		lines: Dictionary, dialogue: Dictionary, file: String, where: String, speaker := "") -> void:
	if not _require(item, field, TYPE_ARRAY, file, where):
		return
	var rules: Array = item[field]
	if rules.is_empty():
		_error(file, where, "\"%s\" must have one or more rules" % field)
		return
	for i in rules.size():
		var rule: Variant = rules[i]
		var rwhere := "%s %s rule %d" % [where, field, i]
		if not _is_dict(rule, file, rwhere):
			continue
		if _require(rule, "line", TYPE_STRING, file, rwhere):
			if not lines.has(rule.line):
				_error(file, rwhere, "line ID \"%s\" does not exist" % rule.line)
			elif lines[rule.line] != kind:
				_error(file, rwhere, "line \"%s\" must be %s" % [rule.line,
						"a spoken line" if kind == "speech" else "a description (no speaker)"])
			elif speaker != "" and dialogue.lines[rule.line].get("speaker") != speaker:
				_error(file, rwhere, "line \"%s\" must have the speaker \"%s\"" % [rule.line, speaker])
		_check_time_rule(rule, file, rwhere)
		if rule.has("learn"):
			_check_card_refs(rule.learn, card_ids, file, rwhere)
	var last: Variant = rules[rules.size() - 1]
	if typeof(last) == TYPE_DICTIONARY and (last.has("open") or last.has("from") or last.has("before")):
		_error(file, where, "the last rule in \"%s\" must have no condition" % field)


func _check_spots(spots: Dictionary, dialogue: Dictionary, card_ids: Dictionary, lines: Dictionary) -> Dictionary:
	var file := "spots.json"
	var ids := {}
	if _require(spots, "spots", TYPE_ARRAY, file, "file"):
		for i in spots.spots.size():
			var spot: Variant = spots.spots[i]
			var where := "spot %d" % i
			if not _is_dict(spot, file, where):
				continue
			if _require(spot, "id", TYPE_STRING, file, where):
				where = "spot \"%s\"" % spot.id
				if ids.has(spot.id):
					_error(file, where, "spot ID is not unique")
				ids[spot.id] = spot
			for field: String in ["name", "en"]:
				_require(spot, field, TYPE_STRING, file, where)
			if spot.has("verb"):
				_require(spot, "verb", TYPE_STRING, file, where)
			if spot.has("focus"):
				_check_vector3(spot.focus, file, where, "focus")
			if _require(spot, "kind", TYPE_STRING, file, where) and not SPOT_KINDS.has(spot.kind):
				_error(file, where, "kind \"%s\" must be one of %s" % [spot.kind, SPOT_KINDS])
			_check_hours(spot, file, where)
			if spot.get("kind", "") == "cart" and spot.get("hours") == null:
				_error(file, where, "a cart must have opening hours")
			_check_status(spot, file, where)
			if spot.has("shutter_half"):
				if typeof(spot.shutter_half) != TYPE_ARRAY:
					_error(file, where, "\"shutter_half\" must be a list of time rules")
				else:
					for rule: Variant in spot.shutter_half:
						if _is_dict(rule, file, where + " shutter_half"):
							_check_time_rule(rule, file, where + " shutter_half")
			_check_line_rules(spot, "lens", "text", card_ids, lines, dialogue, file, where)
	if _require(spots, "npcs", TYPE_ARRAY, file, "file"):
		var speakers: Dictionary = dialogue.get("speakers", {})
		for i in spots.npcs.size():
			var npc: Variant = spots.npcs[i]
			var where := "npc %d" % i
			if not _is_dict(npc, file, where):
				continue
			var npc_id := ""
			if _require(npc, "id", TYPE_STRING, file, where):
				npc_id = npc.id
				where = "npc \"%s\"" % npc.id
				if not speakers.has(npc.id):
					_error(file, where, "the person has no speaker \"%s\" in dialogue/hem.json" % npc.id)
			_require(npc, "name", TYPE_STRING, file, where)
			_check_hours(npc, file, where)
			_check_status(npc, file, where)
			if npc.get("talk", true):
				_require(npc, "verb", TYPE_STRING, file, where)
				_check_line_rules(npc, "lines", "speech", card_ids, lines, dialogue, file, where, npc_id)
				if npc.has("intro"):
					_check_speech_ref(npc.intro, lines, file, where, "intro")
					var intro: Variant = dialogue.lines.get(npc.intro)
					if typeof(intro) == TYPE_DICTIONARY and intro.get("introduces", "") != npc_id:
						_error(file, where, "the line \"%s\" of \"intro\" must have \"introduces\": \"%s\"" % [npc.intro, npc_id])
			elif npc.has("lines"):
				_error(file, where, "a person with \"talk\": false has no \"lines\"")
			for field: String in ["chat", "calls"]:
				if not npc.has(field):
					continue
				var fwhere := "%s %s" % [where, field]
				if not _is_dict(npc[field], file, fwhere):
					continue
				if field == "chat" and npc[field].has("lines"):
					if _require(npc[field], "lines", TYPE_ARRAY, file, fwhere):
						for line_id: Variant in npc[field].lines:
							_check_speech_ref(line_id, lines, file, fwhere, "lines")
				elif _require(npc[field], "line", TYPE_STRING, file, fwhere):
					_check_speech_ref(npc[field].line, lines, file, fwhere, "line")
				if _require(npc[field], "every_s", TYPE_FLOAT, file, fwhere) and npc[field].every_s <= 0:
					_error(file, fwhere, "\"every_s\" must be more than 0")
	if _require(spots, "boats_in", TYPE_DICTIONARY, file, "file"):
		_check_time_rule(spots.boats_in, file, "boats_in")
	return ids


func _check_messages(messages: Dictionary, dialogue: Dictionary, card_ids: Dictionary) -> void:
	var file := "messages.json"
	if _require(messages, "sender", TYPE_DICTIONARY, file, "file"):
		_require(messages.sender, "name", TYPE_STRING, file, "sender")
		_require(messages.sender, "color", TYPE_STRING, file, "sender")
		if _require(messages.sender, "speaker", TYPE_STRING, file, "sender") \
				and not dialogue.get("speakers", {}).has(messages.sender.speaker):
			_error(file, "sender", "speaker \"%s\" does not exist" % messages.sender.speaker)
	if not _require(messages, "messages", TYPE_ARRAY, file, "file"):
		return
	var ids := {}
	var lines: Dictionary = dialogue.get("lines", {})
	for i in messages.messages.size():
		var message: Variant = messages.messages[i]
		var where := "message %d" % i
		if not _is_dict(message, file, where):
			continue
		if _require(message, "id", TYPE_STRING, file, where):
			where = "message \"%s\"" % message.id
			if ids.has(message.id):
				_error(file, where, "message ID is not unique")
			ids[message.id] = true
		_require(message, "text", TYPE_STRING, file, where)
		_check_status(message, file, where)
		if not message.has("at") and not message.has("after"):
			_error(file, where, "a message must have \"at\" or \"after\"")
		for field: String in ["at", "before"]:
			if message.has(field):
				_check_minute(message[field], file, where, field)
		if message.has("day") and (typeof(message.day) not in [TYPE_INT, TYPE_FLOAT] or message.day < 1):
			_error(file, where, "\"day\" must be a day number (1 or more)")
		if message.has("after"):
			var after := str(message.after)
			if after.begins_with("heard:") or after.begins_with("lens:"):
				if not lines.has(after.get_slice(":", 1)):
					_error(file, where, "\"after\" points to line ID \"%s\" that does not exist" % after.get_slice(":", 1))
			elif not MESSAGE_EVENTS.has(after):
				_error(file, where, "\"after\" must be %s, \"heard:LINE\", or \"lens:LINE\"" % [MESSAGE_EVENTS])
		if message.has("unless_card") and not card_ids.has(message.unless_card):
			_error(file, where, "card ID \"%s\" does not exist" % message.unless_card)


func _check_voices(voices: Dictionary, dialogue: Dictionary) -> void:
	var file := "voices.json"
	for field: String in ["model", "package", "phone"]:
		_require(voices, field, TYPE_STRING, file, "file")
	if not _require(voices, "speakers", TYPE_DICTIONARY, file, "file"):
		return
	for speaker_id: String in dialogue.get("speakers", {}):
		if typeof(voices.speakers.get(speaker_id)) != TYPE_STRING:
			_error(file, "speakers", "the speaker \"%s\" has no voice" % speaker_id)


func _check_sounds(sounds: Dictionary) -> void:
	var file := "sounds.json"
	if not _require(sounds, "sounds", TYPE_DICTIONARY, file, "file"):
		return
	for sound_id: String in sounds.sounds:
		var where := "sound \"%s\"" % sound_id
		if not _is_dict(sounds.sounds[sound_id], file, where):
			continue
		var sound: Dictionary = sounds.sounds[sound_id]
		if not sound.has("caption") or typeof(sound.caption) != TYPE_STRING:
			_error(file, where, "required field \"caption\" is missing")
		_require(sound, "range_m", TYPE_FLOAT, file, where)
		_check_status(sound, file, where)


## Checks data/traffic.json (plan 0032, D7, R5): the levels, the hours of the
## whole day, the hours of the coast, the mix of the vehicles, and the speeds.
func _check_traffic(traffic: Dictionary, exists: Callable) -> void:
	var file := "traffic.json"
	_check_status(traffic, file, "file")
	if not _require(traffic, "levels", TYPE_DICTIONARY, file, "file"):
		return
	var kinds := {}
	for level: String in traffic.levels:
		if typeof(traffic.levels[level]) == TYPE_DICTIONARY:
			for kind: String in traffic.levels[level]:
				kinds[kind] = true
	for level: String in traffic.levels:
		var where := "level \"%s\"" % level
		if not _is_dict(traffic.levels[level], file, where):
			continue
		for kind: String in kinds:
			var value: Variant = traffic.levels[level].get(kind)
			if value == null:
				_error(file, where, "has no number for \"%s\"" % kind)
			elif (typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT) or value < 0:
				_error(file, where, "\"%s\" must be a number of vehicles each minute, 0 or more" % kind)
	if _require(traffic, "hours", TYPE_ARRAY, file, "file"):
		_check_traffic_hours(traffic.hours, traffic.levels, file, "hours", true)
	if _require(traffic, "coast", TYPE_DICTIONARY, file, "file"):
		_require(traffic.coast, "streets", TYPE_ARRAY, file, "coast")
		if _require(traffic.coast, "hours", TYPE_ARRAY, file, "coast"):
			_check_traffic_hours(traffic.coast.hours, traffic.levels, file, "coast.hours", false)
	if _require(traffic, "mix", TYPE_DICTIONARY, file, "file"):
		_check_traffic_mix(traffic, exists, file)
	if _require(traffic, "speed_kmh", TYPE_DICTIONARY, file, "file"):
		for road: String in ["street", "hem"]:
			var speeds: Variant = traffic.speed_kmh.get(road)
			var ok: bool = typeof(speeds) == TYPE_ARRAY and speeds.size() == 2
			if ok:
				for v: Variant in speeds:
					ok = ok and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and v > 0
				ok = ok and speeds[0] <= speeds[1]
			if not ok:
				_error(file, "speed_kmh", "\"speed_kmh.%s\" must be a list of 2 speeds in km/h, the lowest first" % road)
	_check_traffic_people(traffic, file)


## Plan 0037, R13 and R21, and plan 0038, R5, R7, and R11: the shares of the persons with the rider and of the large loads, the speed of
## a vehicle with goods, the classes of the long vehicles, and the time that a scooter waits before it takes the sidewalk.
func _check_traffic_people(traffic: Dictionary, file: String) -> void:
	if _is_dict(traffic.get("riders", {}), file, "riders"):
		var riders: Dictionary = traffic.get("riders", {})
		var total := 0.0
		if _is_dict(riders.get("more", {}), file, "riders"):
			for count: String in riders.get("more", {}):
				var share: Variant = riders.more[count]
				if count not in ["1", "2", "3"] or (typeof(share) != TYPE_FLOAT and typeof(share) != TYPE_INT) or share < 0:
					_error(file, "riders", "\"more.%s\" must be the share of the motorbikes with 1, 2, or 3 more persons" % count)
				else:
					total += share
		if total > 1.0:
			_error(file, "riders", "the shares of \"more\" must be 1 or less, not %s" % total)
		if typeof(riders.get("load", 0.0)) != TYPE_FLOAT or riders.get("load", 0.0) < 0.0 or riders.get("load", 0.0) + total > 1.0:
			_error(file, "riders", "\"load\" must be a share, and 1 or less with the shares of \"more\"")
	var slower: Variant = traffic.get("goods_speed", 1.0)
	if (typeof(slower) != TYPE_FLOAT and typeof(slower) != TYPE_INT) or slower <= 0.0 or slower > 1.0:
		_error(file, "goods_speed", "must be more than 0 and at most 1")
	for name: String in ["long", "very_long"]:
		if traffic.has(name) and not traffic.get("wide", {}).has(traffic[name]):
			_error(file, name, "the class \"%s\" is not in \"wide\"" % traffic[name])
	if traffic.has("sidewalk") and _is_dict(traffic.sidewalk, file, "sidewalk"):
		var after: Variant = traffic.sidewalk.get("after_s")
		if not traffic.get("levels", {}).has(traffic.sidewalk.get("level", "")):
			_error(file, "sidewalk", "the level \"%s\" is not in \"levels\"" % traffic.sidewalk.get("level", ""))
		if (typeof(after) != TYPE_FLOAT and typeof(after) != TYPE_INT) or after <= 0:
			_error(file, "sidewalk", "\"after_s\" must be a time in seconds")
		var waits: Variant = traffic.sidewalk.get("waits", 0.0)
		if (typeof(waits) != TYPE_FLOAT and typeof(waits) != TYPE_INT) or waits < 0 or waits > 1:
			_error(file, "sidewalk", "\"waits\" must be the share of the riders who wait behind a taxi that stands, 0 to 1")


## Plan 0037, R14: the shares of each place are vehicles of "vehicles" and are less than 1 with the shares near a
## market; the two-wheelers of "two_wheelers" have the rest. Each vehicle has its model, its size, and its class.
func _check_traffic_mix(traffic: Dictionary, exists: Callable, file: String) -> void:
	var mix: Dictionary = traffic.mix
	var vehicles: Dictionary = traffic.get("vehicles", {})
	for place: String in ["two_wheelers", "main", "street", "hem", "coast"]:
		if not mix.has(place):
			_error(file, "mix", "has no shares for \"%s\"" % place)
	for place: String in mix:
		var total := 0.0
		if not _is_dict(mix[place], file, "mix.%s" % place):
			continue
		for vehicle: String in mix[place]:
			var share: Variant = mix[place][vehicle]
			if (typeof(share) != TYPE_INT and typeof(share) != TYPE_FLOAT) or share <= 0:
				_error(file, "mix.%s" % place, "the share of \"%s\" must be more than 0" % vehicle)
				continue
			total += share
			# On the web, the near model comes later, in the pack "models": the picture of the far level is there from the start.
			if not ["%s.glb", "%s.low.glb", "%s_card.png"].any(func(one: String) -> bool:
					return exists.call("res://assets/world/" + one % vehicle)):
				_error(file, "mix.%s" % place, "vehicle \"%s\" has no model (assets/world/%s.glb)" % [vehicle, vehicle])
			if place != "two_wheelers" and not vehicles.has(vehicle):
				_error(file, "mix.%s" % place, "vehicle \"%s\" is not in \"vehicles\"" % vehicle)
		if place == "two_wheelers" and absf(total - 1.0) > 0.001:
			_error(file, "mix.two_wheelers", "the shares must make 1, not %s" % total)
		if place != "two_wheelers" and total > 0.5:
			_error(file, "mix.%s" % place, "the shares must be 0.5 or less, not %s: the two-wheelers have the rest" % total)
	for vehicle: String in vehicles:
		var where := "vehicle \"%s\"" % vehicle
		if not _is_dict(vehicles[vehicle], file, where):
			continue
		var row: Dictionary = vehicles[vehicle]
		if typeof(row.get("size")) != TYPE_ARRAY or row.size.size() != 3:
			_error(file, where, "\"size\" must be its width, its height, and its length in m")
		if row.has("class") and not traffic.get("wide", {}).has(row["class"]):
			_error(file, where, "the class \"%s\" is not in \"wide\"" % row["class"])
		var paints := 0.0
		for paint: Variant in row.get("paints", []):
			paints += float(paint[1]) if typeof(paint) == TYPE_ARRAY and paint.size() == 2 else INF
		if absf(paints - 1.0) > 0.001:
			_error(file, where, "the shares of \"paints\" must make 1")


## Checks data/street_sights.json (plan 0038, R12 and R13): the times, a vehicle of the traffic with a load or with persons that
## exist (or a group at a taxi), and a card for the Lens app.
func _check_sights(sights: Dictionary, traffic: Dictionary) -> void:
	var file := "street_sights.json"
	_check_status(sights, file, "file")
	var every: Variant = sights.get("every_min")
	if typeof(every) != TYPE_ARRAY or every.size() != 2 or float(every[0]) <= 0.0 or float(every[0]) > float(every[1]):
		_error(file, "file", "\"every_min\" must be a list of 2 times in minutes, the shortest first")
		return
	for key: String in ["again_min", "near_m"]:
		_require(sights, key, TYPE_FLOAT, file, "file")
	if not _require(sights, "sights", TYPE_ARRAY, file, "file"):
		return
	# So many sights must exist that one can come each time with none two times in "again_min".
	if (sights.sights as Array).size() * float(every[0]) + float(every[1]) < float(sights.get("again_min", 0.0)) * 0.7:
		_error(file, "file", "has too few sights for \"again_min\"")
	var ids := {}
	for i in (sights.sights as Array).size():
		if not _is_dict(sights.sights[i], file, "sights[%d]" % i):
			continue
		var one: Dictionary = sights.sights[i]
		var where := "sight \"%s\"" % one.get("id", i)
		if ids.has(one.get("id", "")) or not _require(one, "id", TYPE_STRING, file, where):
			_error(file, where, "each sight must have its own \"id\"")
		ids[one.get("id", "")] = true
		if one.has("group"):
			if one.group != "family":
				_error(file, where, "the group must be \"family\"")
		else:
			var vehicle: String = str(one.get("vehicle", ""))
			var is_wide: bool = traffic.get("vehicles", {}).has(vehicle)
			if not is_wide and not traffic.get("mix", {}).get("two_wheelers", {}).has(vehicle):
				_error(file, where, "\"%s\" is not a vehicle of the traffic" % vehicle)
				continue
			var rows: Array = WideModel.goods_of(vehicle) if is_wide else WideModel.people_of(TrafficView.WITH)
			var row: String = str(one.get("goods" if is_wide else "with", ""))
			if not rows.any(func(a: Dictionary) -> bool: return a.name == row):
				_error(file, where, "has no load and no persons with the name \"%s\"" % row)
		if _require(one, "lens", TYPE_DICTIONARY, file, where):
			for key: String in ["name", "name_en", "phrase_vi", "phrase_en", "text"]:
				if str(one.lens.get(key, "")).strip_edges() == "":
					_error(file, where, "the Lens card has no \"%s\"" % key)


func _check_traffic_hours(hours: Array, levels: Dictionary, file: String, field: String, whole_day: bool) -> void:
	var before := 0.0
	for i in hours.size():
		var where := "%s[%d]" % [field, i]
		if not _is_dict(hours[i], file, where):
			return
		var part: Dictionary = hours[i]
		if not (part.has("from") and part.has("before")):
			_error(file, where, "required fields \"from\" and \"before\" are missing")
			return
		_check_minute(part.from, file, where, "from")
		_check_minute(part.before, file, where, "before")
		if part.from >= part.before:
			_error(file, where, "\"from\" must be before \"before\"")
		if whole_day and not is_equal_approx(float(part.from), before):
			_error(file, where, "the hours must follow each other with no gap (from %s, not %s)" % [before, part.from])
		before = float(part.before)
		if _require(part, "level", TYPE_STRING, file, where) and not levels.has(part.level):
			_error(file, where, "level \"%s\" does not exist" % part.level)
	if whole_day and not is_equal_approx(before, float(MINUTES_PER_DAY)):
		_error(file, field, "the last hours must end at 1440, not %s" % before)


## Checks that each clip has an audio file with the correct hash (R4).
func _check_audio(dialogue: Dictionary, voices: Dictionary, manifest: Dictionary, audio_exists: Callable) -> void:
	var file := "assets/voices/manifest.json"
	var clips: Variant = manifest.get("clips")
	if typeof(clips) != TYPE_DICTIONARY:
		_error(file, "file", "required field \"clips\" is missing")
		return
	if typeof(voices.get("speakers")) != TYPE_DICTIONARY:
		return
	for clip: Dictionary in VoiceClips.expected(dialogue, voices):
		var where := "clip \"%s\"" % clip.id
		var entry: Variant = clips.get(clip.id)
		if typeof(entry) != TYPE_DICTIONARY:
			_error(file, where, "the clip has no audio file. Run tools/voices/build.py (CI: the voices workflow).")
			continue
		if entry.get("hash") != clip.hash:
			_error(file, where, "the text, the voice, or the model changed. Run tools/voices/build.py (CI: the voices workflow).")
		if typeof(entry.get("duration_s")) not in [TYPE_INT, TYPE_FLOAT] or entry.duration_s <= 0.0:
			_error(file, where, "\"duration_s\" must be more than 0")
		if not audio_exists.call(VoiceClips.path(clip.id)):
			_error(file, where, "the file %s is missing" % VoiceClips.path(clip.id))


func _check_sign(item: Dictionary, file: String, where: String) -> void:
	if not item.has("sign"):
		return
	if _is_dict(item.sign, file, where + " sign"):
		for field: String in ["text", "bg", "fg"]:
			_require(item.sign, field, TYPE_STRING, file, where + " sign")


func _check_layout(layout: Dictionary, spot_ids: Dictionary, spots: Dictionary) -> void:
	var file := "world/hem_layout.json"
	_require(layout, "hem_width", TYPE_FLOAT, file, "file")
	_require(layout, "floor_height", TYPE_FLOAT, file, "file")
	if _require(layout, "house_depth", TYPE_FLOAT, file, "file") and layout.house_depth < TubeHouse.ROOM_DEPTH + 1.0:
		_error(file, "file", "\"house_depth\" must be more than the shop room depth plus 1 m")
	for row: String in ["opposite_lots", "beach_road_lots"]:
		if _require(layout, row, TYPE_ARRAY, file, "file"):
			for i in layout[row].size():
				var lot: Variant = layout[row][i]
				var where := "%s %d" % [row, i]
				if _is_dict(lot, file, where):
					_check_lot_shape(lot, file, where)
					if lot.has("spot"):
						_error(file, where, "a lot in \"%s\" cannot have a spot" % row)
	var placed := {}
	var lot_ids := {}
	if _require(layout, "lots", TYPE_ARRAY, file, "file"):
		for i in layout.lots.size():
			var lot: Variant = layout.lots[i]
			var where := "lot %d" % i
			if not _is_dict(lot, file, where):
				continue
			if _require(lot, "id", TYPE_STRING, file, where):
				where = "lot \"%s\"" % lot.id
				lot_ids[lot.id] = true
			_check_lot_shape(lot, file, where)
			if lot.has("spot"):
				_check_placed_spot(lot.spot, spot_ids, placed, file, where)
	if _require(layout, "carts", TYPE_ARRAY, file, "file"):
		for i in layout.carts.size():
			var cart: Variant = layout.carts[i]
			var where := "cart %d" % i
			if not _is_dict(cart, file, where):
				continue
			if _require(cart, "spot", TYPE_STRING, file, where):
				where = "cart \"%s\"" % cart.spot
				_check_placed_spot(cart.spot, spot_ids, placed, file, where)
				if spot_ids.has(cart.spot) and spot_ids[cart.spot].get("kind") != "cart":
					_error(file, where, "spot \"%s\" is not a cart" % cart.spot)
			if _require(cart, "lot", TYPE_STRING, file, where) and not lot_ids.has(cart.lot):
				_error(file, where, "lot \"%s\" does not exist" % cart.lot)
			_require(cart, "offset", TYPE_FLOAT, file, where)
			_require(cart, "color", TYPE_STRING, file, where)
			_check_sign(cart, file, where)
	if _require(layout, "npcs", TYPE_ARRAY, file, "file"):
		var npc_ids := {}
		for npc: Variant in spots.get("npcs", []):
			if typeof(npc) == TYPE_DICTIONARY and npc.has("id"):
				npc_ids[npc.id] = true
		for i in layout.npcs.size():
			var npc: Variant = layout.npcs[i]
			var where := "npc %d" % i
			if not _is_dict(npc, file, where):
				continue
			if _require(npc, "npc", TYPE_STRING, file, where) and not npc_ids.has(npc.npc):
				_error(file, where, "npc \"%s\" does not exist in spots.json" % npc.npc)
			if _require(npc, "lot", TYPE_STRING, file, where) and not lot_ids.has(npc.lot):
				_error(file, where, "lot \"%s\" does not exist" % npc.lot)
			_require(npc, "offset", TYPE_FLOAT, file, where)
	if _require(layout, "beach", TYPE_DICTIONARY, file, "file"):
		var beach: Dictionary = layout.beach
		for field: String in ["road_width", "road_depth", "sand_width", "wall_height", "play_half_length",
				"steps_width"]:
			_require(beach, field, TYPE_FLOAT, file, "beach")
		_require(beach, "boat_colors", TYPE_ARRAY, file, "beach")
		if _require(beach, "spot", TYPE_STRING, file, "beach"):
			_check_placed_spot(beach.spot, spot_ids, placed, file, "beach")
	for spot_id: String in spot_ids:
		if not placed.has(spot_id):
			_error(file, "spot \"%s\"" % spot_id, "the spot has no place in the layout")
	_check_paints(layout, file)


## Two neighbor houses do not have the same color. A bold wall is at most 1
## house in 3 in the hẻm of homes, and 1 in 2 on the beach road (R10a,
## D-0004-09). The values are in palette.json.
func _check_paints(layout: Dictionary, file: String) -> void:
	var palette := HousePalette.data()
	var homes := 0
	var homes_bold := 0
	for row: String in ["lots", "opposite_lots", "beach_road_lots"]:
		var lots: Variant = layout.get(row)
		if typeof(lots) != TYPE_ARRAY:
			continue
		var bold := 0
		var count := 0
		for i in lots.size():
			var lot: Variant = lots[i]
			if typeof(lot) != TYPE_DICTIONARY or typeof(lot.get("paint")) != TYPE_STRING:
				continue
			count += 1
			if HousePalette.is_bold(Color(lot.paint)):
				bold += 1
			if i > 0 and typeof(lots[i - 1]) == TYPE_DICTIONARY and lots[i - 1].get("paint") == lot.paint:
				_error(file, "%s %d" % [row, i], "a house has the same color as its neighbor")
		if row == "beach_road_lots":
			if bold > floori(count * float(palette.bold_max_beach) + 0.001):
				_error(file, row, "too many bold walls: %d of %d" % [bold, count])
		else:
			homes += count
			homes_bold += bold
	if homes_bold > floori(homes * float(palette.bold_max_homes) + 0.001):
		_error(file, "lots", "too many bold walls in the hẻm: %d of %d" % [homes_bold, homes])


## Checks the fields that give the shape and the colors of a house.
func _check_lot_shape(lot: Dictionary, file: String, where: String) -> void:
	if _require(lot, "id", TYPE_STRING, file, where):
		where = "lot \"%s\"" % lot.id
	# Plan 0004, R10: the width, the floors, the kind, the style, the paint,
	# the paint age, and the seed of each house.
	if _require(lot, "width", TYPE_FLOAT, file, where) and (lot.width < 3.5 or lot.width > 5.0):
		_error(file, where, "\"width\" must be from 3.5 to 5 m")
	if _require(lot, "floors", TYPE_INT, file, where) and (lot.floors < 2 or lot.floors > 5):
		_error(file, where, "\"floors\" must be from 2 to 5")
	if _require(lot, "kind", TYPE_STRING, file, where) and not HOUSE_KINDS.has(lot.kind):
		_error(file, where, "kind \"%s\" must be one of %s" % [lot.kind, HOUSE_KINDS])
	if _require(lot, "style", TYPE_STRING, file, where) and not HOUSE_STYLES.has(lot.style):
		_error(file, where, "style \"%s\" must be one of %s" % [lot.style, HOUSE_STYLES])
	if _require(lot, "paint", TYPE_STRING, file, where) and not HousePalette.is_wall_color(Color(lot.paint)):
		_error(file, where, "paint \"%s\" is not a wall color of palette.json" % lot.paint)
	if lot.has("stripe") and (typeof(lot.stripe) != TYPE_STRING or typeof(lot.get("paint")) != TYPE_STRING
			or not HousePalette.is_two_color(Color(lot.paint), Color(lot.stripe))):
		_error(file, where, "paint and stripe \"%s\" are not a two-color front of palette.json" % str(lot.stripe))
	if _require(lot, "paint_age", TYPE_FLOAT, file, where) and (lot.paint_age < 0.0 or lot.paint_age > 1.0):
		_error(file, where, "\"paint_age\" must be from 0 to 1")
	_require(lot, "seed", TYPE_INT, file, where)
	if lot.has("roof") and not ROOF_KINDS.has(lot.roof):
		_error(file, where, "roof \"%s\" must be one of %s" % [lot.roof, ROOF_KINDS])
	if lot.has("front_tiles") and not FRONT_TILES.has(lot.front_tiles):
		_error(file, where, "front_tiles \"%s\" must be one of %s" % [lot.front_tiles, FRONT_TILES])
	_require(lot, "balcony", TYPE_BOOL, file, where)
	if _require(lot, "ground", TYPE_STRING, file, where) and not GROUND_TYPES.has(lot.ground):
		_error(file, where, "ground \"%s\" must be one of %s" % [lot.ground, GROUND_TYPES])
	_check_sign(lot, file, where)


func _check_placed_spot(spot_id: Variant, spot_ids: Dictionary, placed: Dictionary, file: String,
		where: String) -> void:
	if not spot_ids.has(spot_id):
		_error(file, where, "spot ID \"%s\" does not exist" % spot_id)
		return
	if placed.has(spot_id):
		_error(file, where, "spot \"%s\" has more than one place" % spot_id)
	placed[spot_id] = true


func _check_ui(ui: Dictionary) -> void:
	var file := "ui.json"
	for field: String in ["notebook_title", "notebook_count", "notebook_locked", "notebook_hint",
			"clock_title", "clock_hint", "settings_title", "settings_sensitivity", "settings_invert",
			"settings_gyro", "settings_fov", "settings_tap_walk", "center_view", "too_far", "phone_button",
			"home", "listen_on", "listen_off", "listen_empty", "listen_empty_on", "listen_save_hint", "phrasebook_title",
			"phrasebook_empty", "reply_play", "reply_say", "reply_english", "said_title", "said_done",
			"phrase_saved", "lens_empty", "lens_person", "messages_empty", "notify_card", "notify_message",
			"clock_day", "clock_rest", "clock_sleep_away", "notebook_phrases", "notebook_no_phrases",
			"settings_sound", "settings_subtitles", "settings_subtitle_size", "settings_subtitle_box",
			"settings_quality", "settings_fullscreen", "settings_mouse"]:
		_require(ui, field, TYPE_STRING, file, "file")
	if _require(ui, "apps", TYPE_DICTIONARY, file, "file"):
		for app: String in ["listen", "lens", "messages", "notebook", "clock", "settings"]:
			_require(ui.apps, app, TYPE_STRING, file, "apps")
	if _require(ui, "quality_presets", TYPE_DICTIONARY, file, "file"):
		for preset: String in Quality.NAMES:
			_require(ui.quality_presets, preset, TYPE_STRING, file, "quality_presets")
	if _require(ui, "subtitle_languages", TYPE_DICTIONARY, file, "file"):
		for language: String in SUBTITLE_IDS:
			_require(ui.subtitle_languages, language, TYPE_STRING, file, "subtitle_languages")
	if _require(ui, "tones", TYPE_DICTIONARY, file, "file"):
		for tone: String in ["ngang", "huyền", "sắc", "hỏi", "ngã", "nặng"]:
			_require(ui.tones, tone, TYPE_STRING, file, "tones")
	if _require(ui, "parts_of_day", TYPE_ARRAY, file, "file"):
		var last := 0
		for part: Variant in ui.parts_of_day:
			if not _is_dict(part, file, "parts_of_day"):
				continue
			for field: String in ["vi", "en"]:
				_require(part, field, TYPE_STRING, file, "parts_of_day")
			if _require(part, "before", TYPE_INT, file, "parts_of_day"):
				_check_minute(part.before, file, "parts_of_day", "before")
				if part.before <= last:
					_error(file, "parts_of_day", "\"before\" values must increase")
				last = part.before
		if last != MINUTES_PER_DAY:
			_error(file, "parts_of_day", "the last \"before\" value must be 1440")
	if _require(ui, "clock_choices", TYPE_ARRAY, file, "file"):
		for i in ui.clock_choices.size():
			var choice: Variant = ui.clock_choices[i]
			var where := "clock choice %d" % i
			if not _is_dict(choice, file, where):
				continue
			_require(choice, "id", TYPE_STRING, file, where)
			_require(choice, "label", TYPE_STRING, file, where)
			if not (choice.has("minutes") or choice.has("until") or choice.has("sleep")):
				_error(file, where, "a clock choice must have \"minutes\", \"until\", or \"sleep\"")
			if choice.has("minutes") and (typeof(choice.minutes) not in [TYPE_INT, TYPE_FLOAT] or choice.minutes <= 0):
				_error(file, where, "\"minutes\" must be a number more than 0")
			if choice.has("until"):
				_check_minute(choice.until, file, where, "until")


## Records an error for each text that is not in Unicode NFC form.
##
## Godot has no Unicode normalization function. All Vietnamese letters have a
## precomposed form in NFC, so a combining diacritical mark (U+0300 to U+036F)
## in a text shows that the text is not in NFC form.
func _check_text_nfc(value: Variant, file: String, path := "") -> void:
	match typeof(value):
		TYPE_STRING:
			if has_combining_mark(value):
				_error(file, path, "text is not in Unicode NFC form: \"%s\"" % value)
		TYPE_DICTIONARY:
			for key: Variant in value:
				_check_text_nfc(value[key], file, "%s.%s" % [path, key] if path else str(key))
		TYPE_ARRAY:
			for i in value.size():
				_check_text_nfc(value[i], file, "%s[%d]" % [path, i])


static func has_combining_mark(text: String) -> bool:
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 0x0300 and code <= 0x036F:
			return true
	return false
