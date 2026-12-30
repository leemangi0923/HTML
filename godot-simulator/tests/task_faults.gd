extends SceneTree

var app: Node3D
var session: TaskFaultSession
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	session = app.fault
	session.slot = "user://task1-fault-integration-test.json"
	app.equipment_slot = "user://task1-fault-test-free.json"
	app.exam.slot = "user://task1-fault-test-exam.json"
	for slot: String in [session.slot, app.equipment_slot, app.exam.slot]:
		for suffix in ["", ".bak", ".pending"]:
			if FileAccess.file_exists(slot + suffix):
				DirAccess.remove_absolute(slot + suffix)
	app.preparation.restore({})
	app._set_mode("assembly")
	app.assembly._install("touch")
	app._save_equipment(false)
	var free_state: Dictionary = app._equipment_snapshot().duplicate(true)
	var free_file := FileAccess.get_file_as_string(app.equipment_slot)

	_key(KEY_F9)
	app.exam.start_new()
	app.exam.leave()
	var exam_file := FileAccess.get_file_as_string(app.exam.slot)
	_check(not exam_file.is_empty(), "An independent exam save exists before the fault session")

	_key(KEY_F10)
	_check(session.menu.visible and session.cases.item_count == 10, "F10 opens the ten-case selector")
	_check(session.faults.pairs.size() == 19, "All 19 source challenge pairs are available")
	await _capture("menu")
	_test_cases()

	session.start("study", 0)
	var station: TaskEquipmentCheck = app.equipment
	var work: TaskPanelWork = app.catalog.work
	_check(app.mode == "equipment" and station.fault_mode and work.state.burnt_FS1_0, "The selected scenario loads onto a prepared board")
	_check(not station.reference_button.visible and not station._can_import(), "Reference fill and file import cannot repair the exercise")
	_key(KEY_F9)
	_key(KEY_F8)
	_check(not app.training.menu.visible and not app.exam.modal_open(), "Other modes cannot replace the active fault")
	_key(KEY_M)
	station._touch_meter("FS1.T1")
	station._touch_meter("FS1.B1")
	_check(station.meter_enabled and station.status.text.contains("∞"), "The installed, blown fuse reads open on the meter")
	station._mcb()
	_check(station.circuit.inputs.mcb and not station.circuit.outputs.SMPS, "MCB can be switched on with a broken fuse installed")
	_check(station.circuit.meter_read("FS1.T1", "FS1.T2") == "AC 220 V"
		and station.circuit.meter_read("FS1.B1", "FS1.B2") == "0 V", "Voltage is present above the fuse and missing below it")
	station._mcb()
	station.toggle_meter()
	session.judge()
	_check(not session.run.solved and session.run.attempts == 1 and session.result.visible, "A failed check shows symptoms and lets the user keep working")
	session.dismiss_overlay()
	session._show_hints()
	for i in range(5):
		session.reveal_hint(0)
	_check(session.run.hints[0] == 4, "Study reveals four hints, one step at a time")
	session._locate(0)
	_check(not session.guide.visible and session.marks.targets.size() == 2, "The third hint can highlight the fuse terminals")
	await _capture("diagnosis")
	_key(KEY_P)
	work._select("insert")
	var holder_left: Node3D = work.inserts.FS1_0
	var holder_right: Node3D = work.inserts.FS1_1
	var rating: Label3D = holder_left.find_children("*", "Label3D", true, false)[0]
	var other_rating: Label3D = work.inserts.FS2_0.find_children("*", "Label3D", true, false)[0]
	_check(rating.text == "5A" and other_rating.text == "3A", "Installed fuse carriers show the circuit ratings")
	_check(work.markers.burnt_FS1_0.is_visible_in_tree(), "The failed pole shows the scorch mark")
	var rect: Rect2 = work.device_rects.FS1
	var local := Vector3(rect.position.x + 9, 0.0, rect.get_center().y) * .001
	var pixel: Vector2 = app.catalog.camera.unproject_position(app.catalog.plate.to_global(local))
	_click(pixel)
	_check(not work.state.get("burnt_FS1_0", false) and not work.state.insert_FS1_0,
		"The public fuse tool removes the burnt fuse and its damage state")
	_check(not holder_left.is_visible_in_tree() and not rating.is_visible_in_tree()
		and holder_right.is_visible_in_tree() and not work.markers.burnt_FS1_0.is_visible_in_tree(),
		"Removing one carrier empties only that pole and removes its rating and scorch mark")
	_click(pixel)
	_check(work.state.insert_FS1_0 and holder_left.is_visible_in_tree()
		and not work.state.get("burnt_FS1_0", false), "The fuse tool installs a healthy replacement")
	_key(KEY_I)
	session.judge()
	_check(session.run.solved and session.run.attempts == 2 and session.cleared.has("0"), "A repaired board passes and saves the completion")
	await _capture("result")
	session.leave()
	_check(app._equipment_snapshot() == free_state and app.mode == "assembly", "Leaving restores the prior free workspace")
	_check(FileAccess.get_file_as_string(app.equipment_slot) == free_file and FileAccess.get_file_as_string(app.exam.slot) == exam_file,
		"Free and exam records are byte-identical after the fault practice")

	# One repair of a two-fault fixture is saved and can be resumed.
	_key(KEY_F10)
	session._start_case("challenge", [1, 5])
	session.reveal_hint(0)
	session.reveal_hint(0)
	session.reveal_hint(0)
	_check(session.run.hints[0] == 2, "Challenge hints are limited to two levels")
	_reconnect("R3.5", "PLC.N")
	session.judge()
	_check(not session.run.solved, "One repair does not clear a two-fault exercise")
	session.dismiss_overlay()
	session.leave()
	session.run = {}
	_key(KEY_F10)
	session.resume()
	if session.run.is_empty():
		_check(false, "The stored challenge could not be resumed")
		quit(1)
		return
	_check(session.run.attempts == 1 and session.run.hints[0] == 2 and station.wiring.is_tight(["R3.5", "PLC.N"]),
		"Resume restores the partial repair, attempted check, and used hints")
	_reconnect("R4.14", "TB.14.t")
	session.judge()
	_check(session.run.solved, "Repairing the second fault passes the live inspection")
	session.leave()

	_key(KEY_F10)
	session.start("study", 1)
	_reconnect("R3.5", "TB.18.t")
	_reconnect("TB.18.b", "PLC.N")
	session.judge()
	_check(session.run.solved, "An electrically equivalent repair passes without requiring the reference wire pair")
	session.leave()

	_key(KEY_F10)
	session.start("rank")
	session.reveal_hint(0)
	_check(session.run.hints[0] == 0 and not session.hint_button.visible, "No hints can be revealed in the 10-round run")
	var order: Array = session.run.rank.order.duplicate()
	for i in range(10):
		_check(session.run.ids[0] == order[i] and session.run.rank.index == i, "Rank walks through the shuffled case order")
		app._load_equipment_snapshot(session.healthy.duplicate(true))
		session.judge()
		_check(session.run.solved, "Each repaired ranked round can be completed")
		if i < 9:
			session._next()
	_check(session.best_time > 0 and session.cleared.size() == 10, "Ten completed rounds record the elapsed personal best and all cleared cases")
	var rank_id: String = session.run.rank.record_id
	_check(app.records.all_for("fault").any(func(row: Dictionary) -> bool: return row.id == rank_id),
		"Completing the no-hint run publishes one entry to the device history")
	session.leave()
	print("Task faults: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _test_cases() -> void:
	var model := session.faults
	var healthy := session.healthy
	_check(_issues(healthy).is_empty(), "The unmodified reference passes")
	var individual := {}
	for pair in model.pool("intro") + model.pairs:
		var state := model.apply_to(healthy, pair)
		var detectable := not _issues(state).is_empty()
		_check(app._valid_equipment_snapshot(state) and detectable, "The generated fault is valid and detectable: %s" % str(pair))
		if pair.size() == 1:
			individual[pair[0]] = detectable
		else:
			for remaining in pair:
				_check(individual[remaining], "Both faults require repair: %s" % str(pair))
	var reversed := model.apply_to(healthy, [7])
	_check(["CV.FR", "TB.25.b"] in reversed.check.wires and ["CV.BR", "TB.24.b"] in reversed.check.wires,
		"Reversed motion swaps both external commands")
	_check(model.apply_to(healthy, [9]).check.timing.T3 == 3.0, "Late stop is seeded with the HTML T3 value")

func _issues(state: Dictionary) -> Array[String]:
	return TaskFaultCases.inspect(state.check.wires, state.panel, state.check.timing)

func _reconnect(a: String, b: String) -> void:
	var station: TaskEquipmentCheck = app.equipment
	for id in [a, b]:
		if station.wiring.clamped.has(id):
			_check(station.toggle_terminal(id), "Shared terminal can be opened before attaching a new wire")
	_check(station.connect_wire(a, b), "Wire inserted %s → %s" % [a, b])
	for id in [a, b]:
		_check(station.toggle_terminal(id), "Inserted contact can be tightened")

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)

func _capture(label: String) -> void:
	var prefix := OS.get_environment("TASK1_FAULT_CAPTURE")
	if prefix.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(prefix + "-" + label + ".png")
