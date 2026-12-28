extends SceneTree

var app: Node3D
var training: TaskTraining
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	training = app.training
	training.slot = "user://task1-guided-regression.json"
	for suffix in ["", ".bak", ".pending"]:
		if FileAccess.file_exists(training.slot + suffix):
			DirAccess.remove_absolute(training.slot + suffix)
	_key(KEY_F8)
	_check(training.menu.visible, "F8 opens the course menu")
	var plan := training.plan
	_check(plan.chapters.size() == 14, "Preparation, assembly, seven wiring groups, operation and finishing are available")
	_check(plan.steps.filter(func(step: Dictionary) -> bool: return step.kind == "wire").size() == 131,
		"Seven groups use the original 122 internal wires and the nine external leads")
	_check(plan.guide.traces.size() == 62, "The three original diagrams have per-wire marks")
	_check(training._first_step("review") > 150, "Demo is split into single actions")
	_check(plan.steps.filter(func(step: Dictionary) -> bool: return step.kind == "dress_end").size() == 202
		and plan.steps.filter(func(step: Dictionary) -> bool: return step.kind == "dress_fold").size() == 101,
		"The course puts both ends and folds all 101 eligible internal wires")
	await _capture("menu")
	training._open_explanation()
	_check(training.explanation.visible and app.drawing.visible and not app.drawing.chart.marks.is_empty(),
		"The AC explanation opens with a matching diagram")
	training._close_explanation()

	# The first lesson uses the actual picking and start rules.
	var origin: Dictionary = app._equipment_snapshot().duplicate(true)
	training.start_practice(0)
	for id: String in TaskWorkshopPreparation.ITEMS:
		var item: Array = TaskWorkshopPreparation.ITEMS[id]
		app.preparation.pick(id)
		await physics_frame
		_click(app.orbit.unproject_position(item[2]))
		if not app.preparation.placed.has(id):
			_check(app.preparation.place(item[1], item[2]), "The staging surface is valid for " + id)
		training._process(.09)
	_check(app.preparation.begin_work(), "Practice opens after staging the required groups")
	training._process(.09)
	_check(training.completed.has("0"), "The preparation chapter records completion")
	training.stop()
	_check(app._equipment_snapshot() == origin, "Returning to work restores the original preparation and build")
	_check(BenchWorkspaceSave.read_checked(training.slot, training._record_valid, training.SAVE_LIMIT) == OK, "Practice uses an independent, valid save")

	var wire_chapter: int = plan.steps[training._first_step("wire")].chapter
	var old_steps := plan.legacy_bounds(wire_chapter)
	_check(plan.restore_cursor(wire_chapter, old_steps.x + 1, {"panel": {"stage": 1}}) == plan.chapters[wire_chapter].start + 1,
		"Existing practice cursors keep the same wire after adding fabrication actions")
	training.start_practice(wire_chapter)
	var station: TaskEquipmentCheck = app.equipment
	_check(app.assembly.state.mounted and app.catalog.work.state.stage == 1 and station.wires.is_empty(),
		"A wiring lesson starts with its prerequisite equipment and an empty target group")
	_check(not station.connect_wire("TB.2.t", "MCB.B2"), "A wire from a later step cannot bypass the current pair")
	_check(station.connect_wire("MCB.B1", "TB.1.t"), "The expected pair can be inserted in either direction")
	_check(station.toggle_terminal("TB.1.t"), "One end can be clamped")
	training._process(.08)
	_check(training.cursor == plan.chapters[wire_chapter].start, "Partially clamped pair does not advance")
	_check(station.toggle_terminal("MCB.B1"), "The other clamp remains interactive")
	training._process(.08)
	_check(training.cursor == plan.chapters[wire_chapter].start + 1, "Both clamps advance the live lesson")
	training._show_diagram()
	_check(app.drawing.sheet_index == 0 and not app.drawing.chart.marks.is_empty(), "The next AC pair highlights its circuit section")
	await _capture("wiring")
	var saved_cursor := training.cursor
	training.stop()
	training.start_practice(wire_chapter, true)
	_check(training.cursor == saved_cursor and station.wiring.is_tight(["TB.1.t", "MCB.B1"]),
		"Continuing a saved practice restores step and wire")
	training.stop()

	training.start_demo()
	training.playing = false
	_check(app.preparation.placed.size() == 1, "The first demonstration step visibly places one group")
	var first_wire := training._first_step("wire")
	training.demo_seek(first_wire)
	_check(station.wires.size() == 1 and station.live_wires.size() == 1 and app.drawing.visible,
		"Seeking to wiring replays the preceding assembly and inserts one conducting wire")
	training.demo_seek(first_wire - 1)
	_check(station.wires.is_empty(), "Seeking backward removes the later connection")
	var operation := training._first_step("operate")
	training.demo_seek(operation)
	_check(station.circuit.outputs.get("WL1") and station.circuit.outputs.get("HMI"),
		"Live demo powers the same virtual circuit")
	training.demo_seek(operation + 5)
	for i in range(47):
		training._demo_tick(.05)
	_check(station.circuit.outputs.get("FR"), "Live demonstration actually drives the belt forward")
	var paused_pack := station.pack
	await process_frame
	_check(is_equal_approx(station.pack, paused_pack), "Pause freezes the moving demo pack")
	training.demo_seek(operation + 6)
	_check(station.hold_pack and station.circuit.belt_direction() == 1, "The grab demo holds the pack while the belt continues")
	await _capture("motion")

	var tie_step := training._first_step("ties")
	training.demo_seek(tie_step)
	_check(station.wiring.hmi_ties.size() == 12, "The demo applies 12 example ties at positions sampled from the rear wire routes")
	training.demo_seek(training.plan.steps.size() - 1)
	_check(plan.review.size() == 13 and station._review_passed(), "The replay includes real results from all virtual inspection cases")
	_check(station.wiring.dress.size() == 101 and app.catalog.work.pending_ducts.is_empty(),
		"Every example fold has space in the 3D duct and leaves no unfinished wire")
	_check(station.wires.size() == 122 and station.socket == -1, "Only removable external connections are detached at mounting")
	_check(app.catalog.work.state.stage == 2 and app.catalog.work._count("clamp_", 4) == 4
		and station.wiring.hmi_band.tucked and station.wiring.hmi_ties.all(func(tie: Dictionary) -> bool: return tie.cut),
		"The last demo step shows the finished, cut, wrapped and clamped installation")
	await _capture("finished")
	training.stop()
	_check(app._equipment_snapshot() == origin, "Discarding the demo preserves the original work")
	training.start_demo()
	training.playing = false
	training.demo_seek(first_wire)
	training.stop(true)
	_check(station.wires.size() == 1 and not station.circuit.inputs.mcb, "Continuing from the demo adopts its current work with power off")
	print("Guided training: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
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

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func _capture(label: String) -> void:
	var prefix := OS.get_environment("TASK1_TRAINING_CAPTURE")
	if prefix.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(prefix + "-" + label + ".png")
