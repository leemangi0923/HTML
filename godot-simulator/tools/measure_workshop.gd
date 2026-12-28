extends SceneTree

const WORKSHOP := preload("res://scenes/workshop.tscn")

var app: Node3D
var station: TaskEquipmentCheck
var work: TaskPanelWork
var scratch := ""
var sample_seconds := 60.0
var warmup_seconds := 10.0
var drag_pixel := Vector2.INF
var save_times: Array[float] = []
var load_times: Array[float] = []
var next_write := 0.0
var storage_error := OK

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name().to_lower() == "headless":
		printerr("Workshop performance requires a window and a renderer.")
		quit(2)
		return
	for option: String in OS.get_cmdline_user_args():
		if option.begins_with("--seconds="):
			sample_seconds = clampf(option.get_slice("=", 1).to_float(), 1.0, 180.0)
		elif option.begins_with("--warmup="):
			warmup_seconds = clampf(option.get_slice("=", 1).to_float(), 0.0, 60.0)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	scratch = "user://measurement-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_recursive_absolute(scratch) != OK:
		printerr("Cannot create the isolated benchmark directory.")
		quit(2)
		return
	app = WORKSHOP.instantiate()
	app.equipment_slot = scratch + "/workshop.json"
	app.records.path = scratch + "/records.json"
	app.online_records.slot = scratch + "/online.json"
	app.training.slot = scratch + "/practice.json"
	app.exam.slot = scratch + "/exam.json"
	app.fault.slot = scratch + "/fault.json"
	root.add_child(app)
	await process_frame
	app.training._prepare_plan()
	var fixture: Dictionary = app.training.plan.at(app.training._first_step("review"))
	if not app._load_equipment_snapshot(fixture):
		_finish(1, "Cannot load the full inspection scenario.")
		return
	station = app.equipment
	work = app.catalog.work
	app._set_mode("equipment")
	station._view("panel")
	if station.wires.size() != 131 or station.live_wires.size() != 131:
		_finish(1, "The scenario needs all 122 internal and nine external connections.")
		return
	print(JSON.stringify({
		"kind": "environment", "godot": Engine.get_version_info().string, "platform": OS.get_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "gpu": RenderingServer.get_video_adapter_name(),
		"api": RenderingServer.get_video_adapter_api_version(), "window": [root.size.x, root.size.y],
		"vsync": DisplayServer.window_get_vsync_mode(), "warmup_s": warmup_seconds, "sample_s": sample_seconds,
		"internal_wires": 122, "external_wires": 9, "dressed_wires": station.wiring.dress.size(),
	}))
	await _measure("idle", warmup_seconds)
	await _measure("orbit_and_terminal_picking", .5, _orbit_panel)
	# The saved alternative routing workflow can grab a strand while terminal ends stay fixed.
	var manual: Dictionary = fixture.duplicate(true)
	manual.check.wiring.dress.clear()
	if not app._load_equipment_snapshot(manual):
		_finish(1, "Cannot load the manually routed scenario.")
		return
	station._view("panel")
	if not _grab_strand():
		_finish(1, "Cannot find a visible, movable strand.")
		return
	await _measure("one_wire_held", .5, _drag_strand)
	station.cancel_drag()
	if not app._load_equipment_snapshot(fixture):
		_finish(1, "Cannot return to the saved inspection scenario.")
		return
	station._view("panel")
	await _measure("save_and_reload", .5, _save_and_reload)
	if storage_error != OK or save_times.is_empty() or load_times.is_empty() or station.live_wires.size() != 131:
		_finish(1, "The isolated workspace did not save and restore correctly.")
		return
	print(JSON.stringify({
		"kind": "storage_ms", "samples": save_times.size(),
		"save": _summary(save_times), "reload": _summary(load_times),
	}))
	_finish(0)

func _measure(name: String, warmup: float, action := Callable()) -> void:
	if warmup > 0.0:
		await create_timer(warmup).timeout
	var samples: Array[float] = []
	var start := Time.get_ticks_usec()
	var previous := start
	var elapsed := 0.0
	var slow := 0
	while elapsed < sample_seconds:
		if action.is_valid():
			action.call(elapsed)
		await process_frame
		var now := Time.get_ticks_usec()
		var frame := float(now - previous) / 1000.0
		samples.append(frame)
		slow += int(frame > 50.0)
		previous = now
		elapsed = float(now - start) / 1000000.0
	var stats := _summary(samples)
	stats.merge({"kind": "frame_ms", "phase": name, "frames": samples.size(), "over_50_ms": slow,
		"mean_fps": snappedf(float(samples.size()) / elapsed, .1),
		"draw_calls_last": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives_last": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"static_mib_last": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0), .1)})
	print(JSON.stringify(stats))

func _orbit_panel(seconds: float) -> void:
	var anchor := work.plate.to_global(Vector3(.33, .021, .33))
	app._focus_equipment(anchor, 1.17 + .20 * sin(seconds), .49 + .15 * cos(seconds), .35 * sin(seconds))
	var pin: Vector3 = app.catalog.contact_global("T1", "2")
	if pin.is_finite():
		app.catalog.pick_at(app.orbit.unproject_position(pin), app.orbit)

func _grab_strand() -> bool:
	for pair: Array in station.wires:
		var key := TaskWiringSetup.edge(pair[0], pair[1])
		if not TaskDuctDress.eligible(key):
			continue
		var points: PackedVector3Array = work.wire_paths.get(key, PackedVector3Array())
		for i in range(1, points.size()):
			if points[i - 1].distance_to(points[i]) < .033:
				continue
			var middle := (points[i - 1] + points[i]) / 2.0
			var pixel: Vector2 = app.orbit.unproject_position(work.plate.to_global(middle))
			if pixel.x > 320 and pixel.x < root.size.x - 22 and work.begin_wire_drag(key, app.orbit, pixel, station.wiring.bundles):
				drag_pixel = pixel
				return true
	return false

func _drag_strand(seconds: float) -> void:
	if seconds == 0.0:
		station.lift_drag(app.orbit, drag_pixel, .015)
	station.drag_pointer(app.orbit, drag_pixel + Vector2(sin(seconds * 2.0) * 10.0, cos(seconds * 2.0) * 5.0))

func _save_and_reload(seconds: float) -> void:
	if seconds < next_write or storage_error != OK:
		return
	next_write = seconds + 2.0
	var begin := Time.get_ticks_usec()
	storage_error = BenchWorkspaceSave.write_checked(app.equipment_slot, app._equipment_snapshot(), app._valid_equipment_snapshot, app.EQUIPMENT_SAVE_LIMIT)
	save_times.append(float(Time.get_ticks_usec() - begin) / 1000.0)
	if storage_error != OK:
		return
	begin = Time.get_ticks_usec()
	storage_error = BenchWorkspaceSave.read_checked(app.equipment_slot, app._load_equipment_snapshot, app.EQUIPMENT_SAVE_LIMIT)
	load_times.append(float(Time.get_ticks_usec() - begin) / 1000.0)
	station._view("panel")

static func _summary(samples: Array[float]) -> Dictionary:
	samples.sort()
	return {"p50": _percentile(samples, .50), "p95": _percentile(samples, .95),
		"p99": _percentile(samples, .99), "max": _percentile(samples, 1.0)}

static func _percentile(samples: Array[float], percentile: float) -> float:
	return snappedf(samples[ceili(samples.size() * percentile) - 1], .01)

func _finish(code: int, message := "") -> void:
	if not message.is_empty():
		printerr(message)
	for suffix: String in ["", ".bak", ".pending"]:
		var path := scratch + "/workshop.json" + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(scratch)
	quit(code)
