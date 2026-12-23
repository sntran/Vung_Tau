extends RefCounted
# PT-95 (report 0032, D-0032-02): the memory, the nodes, and the first frame of
# the houses of the data. Ba Cu at 17:00 on Low with no traffic: the houses of
# today (phases 1 and 3) and the houses of the data (phase 2, look=data). The
# limits of report 0032, section 5.1 (look=data less the houses of today): the
# heap at the first frame at most +100 MB, the heap 20 s after the ground is
# ready at most +250 MB, the nodes at most +5 000, and the first frame at most
# 15 % later (report 0034, D-0034-06; it was 10 %). Each phase writes its values
# to the out dir, and phase 3 compares them. The first start of a part of CI
# fills the caches of the files (PT-37): thus the first frame of phase 2 is
# compared with phase 3, which also starts with full caches. The heap and the
# nodes are compared with phase 3 too.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=off --look=old
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=off --look=data
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=off --look=old

const MB := 1048576.0
const MAX_START_HEAP_MB := 100.0
const MAX_HEAP_MB := 250.0
const MAX_NODES := 5000
## The first frame of look=data is at most this part later.
const MAX_FIRST_FRAME := 0.15
const AFTER_GROUND_S := 20.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	var data_look := DataLots.wanted()
	d.expect((w.data_lots != null) == data_look, "the houses of the data are there, but not with --look=old")
	var values := {"phase": d.phase, "look": "the data" if data_look else "today",
			"first_frame_ms": d.main().first_frame_ms, "start_heap": OS.get_static_memory_usage(),
			"start_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}
	d.step("phase %d, the houses of %s: at the start the heap %.0f MB and %d nodes; the first frame %.1f s" % [
			d.phase, values.look, values.start_heap / MB, values.start_nodes, values.first_frame_ms / 1000.0])
	d.expect(await d.wait_ground(120.0), "the ground is ready")
	await d.wait_seconds(AFTER_GROUND_S)
	values["heap"] = OS.get_static_memory_usage()
	values["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	d.step("%.0f s after the ground is ready: the heap %.0f MB and %d nodes" % [AFTER_GROUND_S, values.heap / MB, values.nodes])
	if data_look:
		var lots := w.data_lots
		var data_nodes := _count(lots)
		values["data_nodes"] = data_nodes
		d.step("the lots of the data: %d, the sidewalks %d nodes, %d tiles to build; the parts of the houses: %d with %d triangles" % [
				lots.lots.size(), data_nodes, lots.pending(), w.town.fronts.instances, w.town.fronts.triangles])
	var file := FileAccess.open(d.out_dir.path_join("phase_%d.json" % d.phase), FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()
	if d.phase == 3:
		_compare(d)


func _compare(d: PlaytestDriver) -> void:
	var phases := {}
	for phase in [1, 2, 3]:
		var text := FileAccess.get_file_as_string(d.out_dir.path_join("phase_%d.json" % phase))
		if not d.expect(text != "", "phase %d wrote its values" % phase):
			return
		phases[phase] = JSON.parse_string(text)
	var today: Dictionary = phases[3]
	var data: Dictionary = phases[2]
	d.step("the first frame of the houses of today: %.1f s in phase 1, %.1f s in phase 3" % [
			float(phases[1].first_frame_ms) / 1000.0, float(today.first_frame_ms) / 1000.0])
	var start_heap := (float(data.start_heap) - float(today.start_heap)) / MB
	_check(d, start_heap <= MAX_START_HEAP_MB, "look=data: the heap at the start at most %.0f MB more: %+.0f MB (%.0f MB, %.0f MB)" % [
			MAX_START_HEAP_MB, start_heap, float(data.start_heap) / MB, float(today.start_heap) / MB])
	var heap := (float(data.heap) - float(today.heap)) / MB
	_check(d, heap <= MAX_HEAP_MB, "look=data: the heap %.0f s after the ground at most %.0f MB more: %+.0f MB (%.0f MB, %.0f MB)" % [
			AFTER_GROUND_S, MAX_HEAP_MB, heap, float(data.heap) / MB, float(today.heap) / MB])
	var start_nodes := int(data.start_nodes) - int(today.start_nodes)
	var nodes := int(data.nodes) - int(today.nodes)
	_check(d, start_nodes <= MAX_NODES and nodes <= MAX_NODES,
			"look=data: at most %d nodes more: %+d at the start, %+d after %.0f s (%d, %d)" % [
			MAX_NODES, start_nodes, nodes, AFTER_GROUND_S, int(data.nodes), int(today.nodes)])
	var later := float(data.first_frame_ms) / float(today.first_frame_ms) - 1.0
	_check(d, later <= MAX_FIRST_FRAME, "look=data: the first frame at most %.0f %% later: %+.0f %% (%.1f s, %.1f s)" % [
			MAX_FIRST_FRAME * 100.0, later * 100.0, float(data.first_frame_ms) / 1000.0, float(today.first_frame_ms) / 1000.0])


## A step with the numbers when the check passes, else a failure.
func _check(d: PlaytestDriver, ok: bool, text: String) -> void:
	if ok:
		d.step(text)
	else:
		d.expect(false, text)


func _count(n: Node) -> int:
	var c := 1
	for child in n.get_children(true):
		c += _count(child)
	return c
