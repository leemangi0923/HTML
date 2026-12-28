extends SceneTree

var app: Node3D
var exam: TaskExamSession
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	exam = app.exam
	exam.slot = "user://task1-exam-test.json"
	app.equipment_slot = "user://task1-exam-test-free.json"
	for slot: String in [exam.slot, app.equipment_slot]:
		for suffix in ["", ".bak", ".pending"]:
			if FileAccess.file_exists(slot + suffix):
				DirAccess.remove_absolute(slot + suffix)
	app.preparation.restore({})
	app._set_mode("assembly")
	app.assembly.select_part("touch")
	app.assembly._install("touch")
	var free_origin: Dictionary = app._equipment_snapshot().duplicate(true)
	app._save_equipment(false)
	var free_file := FileAccess.get_file_as_string(app.equipment_slot)

	_key(KEY_F9)
	_check(exam.menu.visible, "F9 opens the exam menu from assembly")
	exam._ask_new()
	_check(exam.confirm.visible, "A new exam requires the start confirmation")
	exam._confirm_choice()
	_check(exam.active and app.mode == "room" and not app.preparation.completed, "A new exam is a blank, isolated workshop")
	exam.advance(300.0)
	_check(exam.elapsed == 0 and exam.submit_button.disabled and not exam.submit(), "Preparation does not run the exam clock or accept submissions")
	for id: String in TaskWorkshopPreparation.ITEMS:
		var item: Array = TaskWorkshopPreparation.ITEMS[id]
		app.preparation.pick(id)
		_check(app.preparation.place(item[1], item[2]), "Preparation places " + id)
	_check(app.preparation.begin_work(), "Preparing the materials starts the exam")
	_check(exam.clock.text.contains("3:30:00") and not exam.submit_button.disabled, "Time starts at 3:30:00")
	exam.advance(36.0)
	_check(exam.elapsed >= 36.0, "The exam clock advances")
	_key(KEY_F8)
	_key(KEY_B)
	_key(KEY_F7)
	_check(not app.training.menu.visible and app.mode == "room" and not app.assembly.state.touch,
		"Training, the catalog and the free save cannot replace the current exam")
	_key(KEY_V)
	_check(app.drawing.visible and app.drawing.sheet_tabs.visible, "The original diagrams remain available")
	_key(KEY_ESCAPE)
	_key(KEY_P)
	var work: TaskPanelWork = app.catalog.work
	work.apply_tool("measure", TaskPanelWork.HOLES[0])
	work.apply_tool("drill", TaskPanelWork.HOLES[0])
	_check(exam.unsafe_drill and not work.state.get("drill_0", false), "A glove violation is recorded even though drilling is refused")
	work.apply_tool("drill", TaskPanelWork.HOLES[0])
	var journal: TaskMistakeLog = app.mistake_log
	_check(journal.data.count == 2 and journal.data.entries[0].code == "gloves" and journal.data.entries[0].at >= 36,
		"Both refused drill attempts retain their reason and the running exam time")
	_key(KEY_F12)
	_check(journal.visible and journal.entries.get_child_count() == 4, "F12 opens the scrollable mistake history during an exam")
	await _capture("mistakes")
	_key(KEY_ESCAPE)
	_check(not journal.visible, "Escape closes the journal and returns to the work")
	work._toggle_gloves()
	work.apply_tool("drill", TaskPanelWork.HOLES[0])
	_check(work.state.get("drill_0", false), "Drilling with gloves remains usable")
	_key(KEY_F6)
	exam.leave()
	_check(app._equipment_snapshot() == free_origin and app.mode == "assembly" and journal.data.count == 0,
		"Leaving an exam restores free assembly and its own mistake history")
	_check(FileAccess.get_file_as_string(app.equipment_slot) == free_file, "Exam saves leave the free file byte-identical")
	exam.record = {}
	_key(KEY_F9)
	_check(exam.continue_button.visible, "A running exam can be loaded from disk")
	exam.resume()
	_check(exam.active and exam.elapsed >= 36.0 and exam.unsafe_drill and work.state.get("drill_0", false), "Resume preserves work, elapsed time and glove violations")
	_check(journal.data.count == 2 and journal.data.entries[1].section == "제어판 제작", "Resume restores the detailed journal")
	_key(KEY_I)
	var station: TaskEquipmentCheck = app.equipment
	_check(not station.reference_button.visible and not station.review_button.visible and not station._can_import(),
		"Example bundles, automatic review and imported wiring are disabled in an exam")
	station.use_reference()
	_check(station.wires.is_empty(), "Invoking the example action does not insert wires")
	await _capture("exam")

	app.training._prepare_plan()
	var example: Dictionary = app.training._example_at(app.training._first_step("detach"))
	_check(app._load_equipment_snapshot(example.duplicate(true)), "Training can supply a full reference fixture for testing")
	var evidence := exam._live_evidence()
	_check(not evidence.is_empty() and exam._passed_transport_checks(evidence), "Reachable, clamped reference produces virtual inspection evidence")
	var partial_wires: Array = station.live_wires.filter(func(pair: Array) -> bool: return "OP.WL2.+" not in pair)
	var evaluator := TaskOperationReview.new()
	var partial_review := evaluator.run(partial_wires, work.state, true, station.timing)
	var partial_score := TaskExamScore.calculate(example,
		{"results": partial_review, "parts": evaluator.parts, "hold_rule": evaluator.hold_rule}, 6300.0, false)
	_check(_points(partial_score, "2-3") == 2.0 and _points(partial_score, "4-1") == 0.0,
		"PLC earns two points with the WL2 wire removed, and incomplete work earns no time bonus")

	station._release_external()
	_check(station.socket == -1 and station.wires.size() == 122 and exam._transport_passed(), "Detachment retains a valid inspection")
	_check(station.toggle_terminal("MCB.B1") and not exam._transport_passed(), "Breaking an internal clamp invalidates the retained inspection")
	_check(station.toggle_terminal("MCB.B1") and exam._transport_passed(), "Restoring the tested circuit restores eligibility")
	_key(KEY_P)
	work.move_panel()
	for point: Vector2 in TaskPanelWork.CLAMP_AT:
		work.apply_tool("clamp", point)
	_check(work.state.stage == 2 and work._count("clamp_", 4) == 4, "The inspected, disconnected board can be fixed in four places")
	var ready: Dictionary = app._equipment_snapshot().duplicate(true)
	var passed := TaskExamScore.calculate(ready, exam._transport_evidence(), 7200.0, false)
	_check(passed.total == 30.0 and _points(passed, "4-1") == .1, "The complete transported build earns 30 points")
	_check(TaskExamScore.calculate(ready, evidence, 7200.0, true).total == 29.9, "No time points after a glove violation")
	var missing_band := ready.duplicate(true)
	missing_band.check.wiring.hmi_band.tucked = false
	_check(TaskExamScore.calculate(missing_band, evidence, 7200.0, false).total == 29.9, "Wrapping alone does not earn time points")
	_check(TaskExamScore.time_bonus(1800.0) == .1 and TaskExamScore.time_bonus(1799.999) == .08
		and TaskExamScore.time_bonus(1200.0) == .06 and TaskExamScore.time_bonus(900.0) == .04
		and TaskExamScore.time_bonus(600.0) == .02 and TaskExamScore.time_bonus(599.999) == 0.0, "Time bonus uses every inclusive HTML boundary")
	exam.unsafe_drill = false
	exam.elapsed = 7200.0
	_key(KEY_F9)
	_check(exam.confirm.visible, "F9 confirms before manual submission")
	exam._confirm_choice()
	_check(exam.submitted() and exam.result.visible and exam.result_total.text.begins_with("30 /"),
		"Manual submission freezes elapsed time and shows a 30-point result")
	var saved_result := FileAccess.get_file_as_string(exam.slot)
	_key(KEY_Z)
	_key(KEY_P)
	_key(KEY_F6)
	exam.advance(100.0)
	_check(work._count("clamp_", 4) == 4 and exam.record.elapsed == 7200.0 and saved_result == FileAccess.get_file_as_string(exam.slot),
		"Submitted edits, clock changes and writes are blocked")
	await _capture("result")
	exam.leave()
	exam.record = {}
	_key(KEY_F9)
	exam.resume()
	_check(exam.result.visible and not exam.active and work.state.stage == 0 and exam.result_total.text.begins_with("30 /"), "A saved result opens without replacing free work")
	exam.dismiss_overlay()
	exam.start_new()
	app.preparation.restore({})
	exam.advance(float(TaskExamSession.LIMIT))
	_check(exam.submitted() and exam.record.timed_out and exam.record.elapsed == TaskExamSession.LIMIT,
		"At 3:30:00 the unfinished task is submitted automatically")
	var timeout_score := TaskExamScore.calculate(exam.record.state, exam.record.evidence, exam.record.elapsed, false)
	_check(timeout_score.total == 0.0, "A blank timed-out build is graded from its actual work")
	exam.leave()
	_check(app._equipment_snapshot() == free_origin, "Submission and returning from its result preserve the free workspace")
	print("Task exam: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _points(score: Dictionary, id: String) -> float:
	for row: Dictionary in score.rows:
		if row.id == id:
			return row.got
	return -1

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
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
	var prefix := OS.get_environment("TASK1_EXAM_CAPTURE")
	if prefix.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(prefix + "-" + label + ".png")
