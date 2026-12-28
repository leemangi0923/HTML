class_name TaskTraining
extends CanvasLayer

const SAVE_LIMIT := 512 * 1024
const SHEET_TABS := ["ac", "a", "m"]
const VIEW_NAMES := {"hmi_back": "조작판 뒤", "cv_leads": "컨베이어 선 끝", "power_leads": "전원 선 끝", "wiring_panel": "제어판"}

var app
var plan := TaskLessonPlan.new()
var mode := ""
var lesson := 0
var cursor := 0
var playing := false
var speed := 1.0
var remaining := 0.0
var hold_time := 0.0
var action_elapsed := 0.0
var pb0_armed := false
var pb0_stopped := false
var demo_buzzer := false
var checkpoint: Dictionary = {}
var completed: Dictionary = {}
var slot := "user://task1-guided-practice.json"
var origin: Dictionary = {}
var initial: Dictionary
var live_check_interval := 0.0
var acting := false

var menu: PanelContainer
var card: PanelContainer
var explanation: PanelContainer
var explain_tab: OptionButton
var explain_heading: Label
var explain_detail: RichTextLabel
var explain_index := 0
var picker: OptionButton
var resume_button: Button
var menu_notice: Label
var caption: Label
var hint: Label
var progress: Label
var focus_a: Button
var focus_b: Button
var diagram_button: Button
var practice_tools: HBoxContainer
var demo_tools: VBoxContainer
var play_button: Button
var seek_bar: HSlider
var seek_chapter: OptionButton
var seek_speed: OptionButton
var end_tools: HBoxContainer
var next_lesson: Button
var mark_layer := LessonMarks.new()

func setup(workshop, theme: Theme) -> void:
	app = workshop
	layer = 5
	initial = app._equipment_snapshot().duplicate(true)
	_build_interface(theme)
	app.equipment.control_pressed.connect(_on_control_pressed)

func active() -> bool:
	return not mode.is_empty()

func toggle_menu() -> void:
	if app.fault.active or app.fault.modal_open():
		app._equipment_notice("고장 실습을 저장하고 나온 뒤 연습을 여세요.")
		return
	if active():
		stop()
		return
	if explanation.visible:
		_close_explanation()
		return
	if menu.visible:
		menu.hide()
		return
	if app.carry.held != null or not app.preparation.held.is_empty() or not app.equipment.exercise_kind.is_empty():
		app._equipment_notice("재료를 내려놓거나 진행 중인 연습을 끝내세요.")
		return
	_prepare_plan()
	_refresh_menu()
	menu.show()

func dismiss_overlay() -> bool:
	if explanation.visible:
		_close_explanation()
	elif menu.visible:
		menu.hide()
	elif mode == "demo":
		stop()
	else:
		return false
	return true

func _prepare_plan() -> void:
	if not plan.steps.is_empty():
		return
	app.catalog.prepare()
	app.equipment._load_terminals()
	plan.part_names = {"cord": str(app.room.cord.name), "conveyor": str(app.room.conveyor.name)}
	plan.setup(app.catalog.work, initial, app.equipment.circuit.reference)
	BenchWorkspaceSave.read_checked(slot, _load_record, SAVE_LIMIT)
	seek_bar.max_value = plan.steps.size() - 1
	for chapter: Dictionary in plan.chapters:
		seek_chapter.add_item(chapter.title)

func start_practice(index: int, resume := false) -> void:
	_prepare_plan()
	if not active():
		origin = app.capture_workspace_session()
	app.carry.cancel()
	app.preparation.cancel()
	menu.hide()
	explanation.hide()
	playing = false
	mode = "practice"
	lesson = index
	var chapter: Dictionary = plan.chapters[lesson]
	cursor = int(checkpoint.cursor) if resume else chapter.start
	var state: Dictionary = checkpoint.state if resume else _example_at(cursor)
	app._load_equipment_snapshot(state.duplicate(true))
	app.equipment.guided = true
	if resume and checkpoint.has("motion"):
		app.restore_live_motion(checkpoint.motion)
	reset_progress()
	_present_step()
	_save_record()

func start_demo() -> void:
	_prepare_plan()
	origin = app.capture_workspace_session()
	menu.hide()
	mode = "demo"
	app.equipment.demo_controlled = true
	app.catalog.input_locked = true
	speed = 1.0
	seek_speed.select(0)
	playing = false
	demo_seek(0)
	playing = true
	_refresh_card()

func stop(keep_demo := false) -> void:
	if not active():
		return
	if mode == "practice":
		app.carry.cancel()
		app.preparation.cancel()
		_save_record()
	elif demo_buzzer:
		app.equipment._set_input("plc_out", false)
	demo_buzzer = false
	playing = false
	mode = ""
	explanation.hide()
	app.drawing.hide()
	app.drawing.set_marks(-1, [])
	app.drawing.set_compact(false)
	app.equipment.guided = false
	app.equipment.demo_controlled = false
	app.catalog.input_locked = false
	if keep_demo:
		if app.equipment.circuit.inputs.mcb:
			app.equipment._mcb()
		app.equipment._place_pack(-1.0)
		app.equipment.hold_pack = false
		app._set_mode(app.mode)
	else:
		app.restore_workspace_session(origin)
	origin.clear()
	mark_layer.targets.clear()
	mark_layer.queue_redraw()
	card.hide()

func _example_at(count: int) -> Dictionary:
	# Prepare real review results and a tied harness only when a seek or lesson needs them.
	if count > _first_step("review") and plan.review.is_empty():
		var before := plan.at(_first_step("review"))
		plan.review = TaskOperationReview.new().run(before.check.wires, before.panel, true, before.check.timing)
	if count > _first_step("ties") and plan.ties.is_empty():
		var before := plan.at(_first_step("ties"))
		app._load_equipment_snapshot(before)
		app.equipment.external_cables.ensure_current()
		plan.ties = _sample_ties()
	return plan.at(count)

func _first_step(kind: String) -> int:
	return plan.steps.find_custom(func(step: Dictionary) -> bool: return step.kind == kind)

func _sample_ties() -> Array[Dictionary]:
	var paths: Dictionary = app.equipment.external_cables.operator_paths
	var samples: Array[Dictionary] = []
	var ties: Array[Dictionary] = []
	for key: String in paths:
		var path: PackedVector3Array = paths[key]
		var length := TaskWireDrag.measure(path)
		for step in range(1, int(length / .018)):
			var point := TaskHarnessFinish.point_along(path, step * .018)
			if point.distance_to(path[0]) >= .018 and point.distance_to(path[-1]) >= .018:
				samples.append({"key": key, "point": point})
	for first in samples:
		if ties.size() == 12:
			break
		var closest := .022
		var crossing := {}
		for second in samples:
			var distance: float = first.point.distance_to(second.point)
			if second.key != first.key and distance < closest:
				closest = distance
				crossing = second
		if crossing.is_empty():
			continue
		var local: Vector3 = app.room.operator_panel.to_local((first.point + crossing.point) * .5)
		if ties.any(func(tie: Dictionary) -> bool: return Vector3(tie.at[0], tie.at[1], tie.at[2]).distance_to(local) < .013):
			continue
		ties.append({"edges": [first.key, crossing.key], "at": [local.x, local.y, local.z], "cut": false})
	return ties

func allows_wire(a: String, b: String) -> bool:
	if mode != "practice":
		return true
	if cursor >= plan.chapters[lesson].end:
		return false
	var step: Dictionary = plan.steps[cursor]
	if step.kind != "wire":
		return false
	var pair: Array = step.args.pair
	return TaskWiringSetup.edge(a, b) == TaskWiringSetup.edge(pair[0], pair[1])

func _process(delta: float) -> void:
	if not active() or acting:
		return
	mark_layer.queue_redraw()
	if mode == "demo":
		if playing:
			_demo_tick(delta * speed)
		return
	if cursor >= plan.chapters[lesson].end:
		return
	var step: Dictionary = plan.steps[cursor]
	action_elapsed += delta
	if step.kind == "operate":
		_watch_motion(step.args.id, delta)
	live_check_interval += delta
	if live_check_interval < .07:
		return
	live_check_interval = 0.0
	if _done(step):
		cursor += 1
		reset_progress()
		if cursor == plan.chapters[lesson].end:
			completed[str(lesson)] = true
		_present_step()
		_save_record()
	else:
		_update_targets(step)
		_refresh_card()

func reset_progress() -> void:
	hold_time = 0.0
	action_elapsed = 0.0
	pb0_armed = false
	pb0_stopped = false

func _done(step: Dictionary) -> bool:
	var args: Dictionary = step.args
	var station: TaskEquipmentCheck = app.equipment
	var wiring := station.wiring
	match step.kind:
		"material": return app.preparation.placed.has(args.key)
		"prepare": return app.preparation.completed
		"hmi": return app.assembly.state[args.key] == args.value
		"label": return app.assembly.state.label_sites.get(args.id) == args.text
		"panel": return app.catalog.work.state.get(args.key, false) == args.value
		"wire":
			return (args.pair in station.wires or [args.pair[1], args.pair[0]] in station.wires) and wiring.is_tight(args.pair)
		"dress_end": return wiring.dress.get(args.key, TaskDuctDress.EMPTY)[args.end] >= 0
		"dress_fold": return wiring.dress.get(args.key, TaskDuctDress.EMPTY)[2] != 0
		"place":
			var part: StaticBody3D = app.room.get(args.body)
			var before: Array = plan.blank.placement[str(part.name)]
			return part.visible and part.position.distance_to(Vector3(before[0], before[1], before[2])) > .018
		"socket": return station._outlet_connected()
		"operate": return _motion_done(args.id)
		"review": return station._review_passed()
		"ties": return wiring.hmi_ties.size() >= 12
		"cut": return not wiring.hmi_ties.is_empty() and wiring.hmi_ties.all(func(tie: Dictionary) -> bool: return tie.cut)
		"gather": return station._all_hmi_leads_gathered()
		"wrap": return wiring.hmi_band.coverage >= 1.0
		"tuck": return wiring.hmi_band.tucked
		"detach": return station.socket < 0 and not station.wires.any(func(pair: Array) -> bool:
			return TaskLessonPlan.is_supply(pair[0]) or TaskLessonPlan.is_supply(pair[1]))
	return false

func _watch_motion(id: String, delta: float) -> void:
	var station: TaskEquipmentCheck = app.equipment
	var direction := station.circuit.belt_direction()
	match id:
		"hold_forward", "hold_reverse":
			var expected := 1 if id == "hold_forward" else -1
			hold_time = hold_time + delta if station.hold_pack and direction == expected else 0.0
		"stop_button":
			pb0_armed = pb0_armed or direction != 0

func _on_control_pressed(id: String, prior_direction: int) -> void:
	if id == "pb0" and prior_direction != 0 and mode == "practice" and cursor < plan.chapters[lesson].end:
		pb0_stopped = app.equipment.circuit.belt_direction() == 0

func _motion_done(id: String) -> bool:
	var station: TaskEquipmentCheck = app.equipment
	var circuit := station.circuit
	var direction := circuit.belt_direction()
	match id:
		"power": return circuit.outputs.get("WL1", false) and circuit.outputs.get("HMI", false)
		"auto_on": return circuit.outputs.get("WL2", false) and circuit.outputs.get("PLC", false)
		"buzzer": return circuit.outputs.get("BZ", false) or station.checks.get("BZ", false)
		"auto_off": return circuit.inputs.mcb and not circuit.outputs.get("PLC", false)
		"manual": return circuit.outputs.get("RL", false)
		"forward": return direction == 1 and circuit.outputs.get("GL", false)
		"hold_forward", "hold_reverse": return hold_time >= TaskLessonPlan.HOLD_SECONDS
		"stop_forward": return direction == 0 and station.pack >= TaskEquipmentCircuit.SENSOR_TWO - .022 and not station.hold_pack
		"reverse": return direction == -1 and circuit.outputs.get("YL", false)
		"stop_reverse": return direction == 0 and station.pack >= 0.0 and station.pack <= TaskEquipmentCircuit.SENSOR_ONE + .022 and not station.hold_pack
		"stop_button": return pb0_stopped or pb0_armed and direction == 0 and circuit.inputs.pb0
		"off": return not circuit.inputs.mcb and station.pack < 0
	return false

func demo_seek(index: int) -> void:
	acting = true
	cursor = clampi(index, 0, plan.steps.size() - 1)
	var step: Dictionary = plan.steps[cursor]
	lesson = step.chapter
	var state := _example_at(cursor + 1)
	app._load_equipment_snapshot(state)
	remaining = float(step.args.get("seconds", .65))
	reset_progress()
	demo_buzzer = false
	_present_step()
	if step.kind == "operate":
		_demo_operate(step.args.id)
	acting = false

func _demo_tick(delta: float) -> void:
	remaining -= delta
	action_elapsed += delta
	var step: Dictionary = plan.steps[cursor]
	if step.kind == "operate":
		var station: TaskEquipmentCheck = app.equipment
		station._tick(delta)
		if demo_buzzer and action_elapsed >= .65:
			station._set_input("plc_out", false)
			demo_buzzer = false
		if step.args.id == "stop_button" and station.circuit.belt_direction() != 0:
			station._set_input("pb0", true)
			station._set_input("pb0", false)
	if remaining > 0.0:
		return
	if cursor == plan.steps.size() - 1:
		playing = false
		_refresh_card()
	else:
		demo_seek(cursor + 1)

func _demo_operate(id: String) -> void:
	var station: TaskEquipmentCheck = app.equipment
	if id == "off":
		return
	station._mcb()
	match id:
		"auto_on", "buzzer", "auto_off":
			_pulse(station, "pb1")
			if id == "buzzer":
				demo_buzzer = true
				station._set_input("plc_out", true)
			elif id == "auto_off":
				_pulse(station, "pb1")
		"manual", "forward", "hold_forward", "stop_forward", "reverse", "hold_reverse", "stop_reverse", "stop_button":
			station._switch_mode()
			if id == "manual":
				return
			var reverse := id.ends_with("reverse")
			station._place_pack(TaskEquipmentCircuit.SENSOR_TWO if reverse else TaskEquipmentCircuit.SENSOR_ONE)
			if id.begins_with("hold_") or id.begins_with("stop_") and id != "stop_button":
				var delay: float = station.timing.T2 if reverse else station.timing.T1
				for i in range(ceili((delay + .40) / .05)):
					station._tick(.05)
				station.hold_pack = id.begins_with("hold_")

func _pulse(station: TaskEquipmentCheck, input: String) -> void:
	station._set_input(input, true)
	station._set_input(input, false)

func _record_valid(value: Variant) -> bool:
	if not value is Dictionary or (value.get("version") != 1 and value.get("version") != 2 and value.get("version") != 3) or not value.get("completed") is Dictionary:
		return false
	for key in value.completed:
		if not key is String or not key.is_valid_int() or int(key) not in range(plan.chapters.size()) or value.completed[key] != true:
			return false
	if not value.get("last") is Dictionary:
		return false
	var last: Dictionary = value.last
	if last.is_empty():
		return true
	if not last.get("lesson") is float and not last.get("lesson") is int:
		return false
	var index := int(last.lesson)
	if index != last.lesson or index not in range(plan.chapters.size()):
		return false
	var chapter: Dictionary = plan.chapters[index]
	var count: Variant = last.get("cursor")
	var bounds := plan.legacy_bounds(index, int(value.version)) if value.version < 3 else Vector2i(chapter.start, chapter.end)
	return ((count is int or count is float) and int(count) == count and count >= bounds.x and count <= bounds.y
		and app._valid_equipment_snapshot(last.get("state")) and app.valid_live_motion(last.get("motion", {})))

func _load_record(value: Variant) -> bool:
	if not _record_valid(value):
		return false
	completed = value.completed
	checkpoint = value.last
	if value.version < 3 and not checkpoint.is_empty():
		checkpoint.cursor = plan.restore_cursor(int(checkpoint.lesson), int(checkpoint.cursor), checkpoint.state, int(value.version))
	return true

func _save_record() -> void:
	if mode != "practice" or app.carry.held != null or not app.preparation.held.is_empty():
		return
	checkpoint = {"lesson": lesson, "cursor": cursor, "state": app._equipment_snapshot().duplicate(true)}
	if cursor < plan.chapters[lesson].end and plan.steps[cursor].kind == "operate":
		checkpoint.motion = app.live_motion_snapshot()
	var error := BenchWorkspaceSave.write_checked(slot, {"version": 3, "last": checkpoint, "completed": completed}, _record_valid, SAVE_LIMIT)
	if error != OK:
		hint.text = "연습 기록을 저장하지 못했습니다. 이 세션에서는 계속 연습할 수 있습니다."

func save_shortcut(load_requested: bool) -> void:
	if mode == "practice":
		if load_requested:
			if not checkpoint.is_empty():
				start_practice(int(checkpoint.lesson), true)
		else:
			_save_record()

func _present_step() -> void:
	card.show()
	app.drawing.set_marks(-1, [])
	if cursor >= plan.chapters[lesson].end:
		mark_layer.targets.clear()
		_refresh_card()
		return
	var step: Dictionary = plan.steps[cursor]
	if mode == "demo" and (step.kind != "wire" or step.args.get("sheet", -1) < 0):
		app.drawing.hide()
	_show_view(step.view)
	var equipment: TaskEquipmentCheck = app.equipment
	if step.kind in ["dress_end", "dress_fold"]:
		var key: String = step.args.key
		var index := equipment.wires.find_custom(func(pair: Array) -> bool: return TaskWiringSetup.edge(pair[0], pair[1]) == key)
		if index >= 0:
			equipment.wire_list.select(equipment.wire_list.get_item_index(index + 1))
		if equipment.wire_tool.selected != TaskEquipmentCheck.DRESS_WIRE:
			equipment.choose_dress_tool()
		equipment._refresh_dress()
	elif step.kind == "wire" and equipment.wire_tool.selected == TaskEquipmentCheck.DRESS_WIRE:
		equipment.wire_tool.select(0)
		equipment._wiring_tool_selected(0)
	if step.kind == "place":
		var part: StaticBody3D = app.room.get(step.args.body)
		app._focus_equipment(part.global_position, 1.03, 2.15, 0.0)
	_update_targets(step)
	if step.kind == "wire" and step.args.sheet >= 0 and (mode == "demo" or app.drawing.visible):
		_show_diagram()
	_refresh_card()

func _show_view(view: String) -> void:
	if view in ["room", "assembly", "panel"]:
		if app.mode != view:
			if view == "room":
				app._open_zone("all")
			else:
				app._set_mode(view)
	else:
		if app.mode != "equipment":
			app._set_mode("equipment")
		var station: TaskEquipmentCheck = app.equipment
		if view == "review":
			station._view("panel")
			station.pages.current_tab = 2
		else:
			station._view("panel" if view == "wiring_panel" else view)
	if mode == "demo":
		app.workshop_hud.hide()
		app.assembly.ui.hide()
		app.catalog.ui.hide()
		app.equipment.ui.hide()

func _update_targets(step: Dictionary) -> void:
	var positions: Array[Vector3] = []
	var args: Dictionary = step.args
	match step.kind:
		"material":
			positions.append(TaskWorkshopPreparation.ITEMS[args.key][2])
		"hmi":
			if args.key in TaskOperatorAssembly.HOLES or args.key in ["cap", "touch"]:
				var at := TaskOperatorAssembly.HMI_CUT.get_center()
				if args.key != "touch":
					var hole: Array = TaskOperatorAssembly.HOLES["h6" if args.key == "cap" else args.key]
					at = Vector2(hole[0], hole[1])
				positions.append(app.room.operator_panel.to_global(Vector3(at.x - 187.5, 135 - at.y, 17) * .001))
		"label":
			var rect: Rect2 = app.assembly.label_rects[args.id]
			var at := rect.get_center() - TaskOperatorAssembly.DRAWING_CENTER
			positions.append(app.room.operator_panel.to_global(Vector3(at.x, -at.y, 3) * .001))
		"panel":
			if args.point.is_finite():
				positions.append(app.catalog.plate.to_global(Vector3(args.point.x, 3, args.point.y) * .001))
		"wire":
			if app.mode == "equipment":
				var station: TaskEquipmentCheck = app.equipment
				for id: String in args.pair:
					var which := TaskLessonPlan._terminal_view(id)
					if which == "wiring_panel" and station.focus == "panel" or station.focus == which:
						if station.pending_terminal != id or mode == "demo":
							positions.append(station._trace_contact(id))
		"dress_end":
			var work: TaskPanelWork = app.catalog.work
			var selected: Array = [args.key, args.end]
			if mode == "demo":
				positions.append(app.catalog.plate.to_global(work.dressing.position(args.slot, .021)))
			elif selected in app.equipment.dress_select:
				for slot in work.dress_slots(args.key, args.end):
					positions.append(app.catalog.plate.to_global(work.dressing.position(slot, .021)))
			else:
				positions.append(app.catalog.plate.to_global(work.dress_pin(args.key, args.end) + Vector3.UP * .004))
		"dress_fold":
			var work: TaskPanelWork = app.catalog.work
			if args.key in work.dress_loops:
				positions.append(app.catalog.plate.to_global(work.dress_loops[args.key] + Vector3.UP * .003))
		"place":
			var part: StaticBody3D = app.room.get(args.body)
			positions.append(args.at if mode == "demo" else part.global_position + Vector3.UP * .032)
		"socket":
			positions.append(TaskWorkshopRoom.OUTLET_BASE + Vector3.UP * .028)
		"tuck":
			positions.append(app.catalog.plate.to_global(Vector3(.700, .021, .021)))
		"operate":
			if step.view == "belt":
				var body: Node3D = app.room.conveyor
				var at := TaskEquipmentCircuit.SENSOR_TWO if args.id.ends_with("reverse") else TaskEquipmentCircuit.SENSOR_ONE
				positions.append(body.to_global(Vector3(at - .25, .06, .0432)))
			elif args.id in ["auto_on", "auto_off", "manual"]:
				var hole: Array = TaskOperatorAssembly.HOLES["v3" if args.id == "manual" else "v1"]
				positions.append(app.room.operator_panel.to_global(Vector3(hole[0] - 187.5, 135 - hole[1], 16) * .001))
	mark_layer.targets = positions

func _focus_terminal(index: int) -> void:
	if cursor >= plan.chapters[lesson].end:
		return
	var args: Dictionary = plan.steps[cursor].args
	if args.has("pair"):
		var id: String = args.pair[index]
		if app.mode != "equipment":
			_show_view(TaskLessonPlan._terminal_view(id))
		app.equipment._inspect_terminal(id, false)
		_update_targets(plan.steps[cursor])

func _show_diagram() -> void:
	var step: Dictionary = plan.steps[cursor]
	var sheet: int = step.args.get("sheet", -1)
	if sheet < 0:
		return
	var trace: Variant = plan.section_trace(step.args.pair)
	app.drawing.show()
	app.drawing.set_reference(true)
	app.drawing.set_compact(true)
	app.drawing.select_sheet(sheet)
	app.drawing.set_marks(sheet, [] if trace == null else [trace])
	app.drawing.position = Vector2(maxf(12.0, app.get_viewport().get_visible_rect().size.x - 370.0), 16.0)

func _refresh_menu() -> void:
	picker.clear()
	for i in range(plan.chapters.size()):
		picker.add_item("%s  %s" % ["✓" if completed.has(str(i)) else "·", plan.chapters[i].title])
	resume_button.disabled = checkpoint.is_empty()
	menu_notice.text = "연습 완료 %d / %d" % [completed.size(), plan.chapters.size()]

func _refresh_card() -> void:
	var chapter: Dictionary = plan.chapters[lesson]
	var done: bool = mode == "practice" and cursor >= chapter.end
	var step: Dictionary = {} if done else plan.steps[cursor]
	progress.text = "%s · %s · %d/%d" % ["시연" if mode == "demo" else "연습", chapter.title,
		mini(cursor - chapter.start + 1, chapter.end - chapter.start), chapter.end - chapter.start]
	caption.text = "이 연습을 마쳤습니다." if done else step.title
	hint.text = chapter.description if done else _step_hint(step)
	var pair: Array = step.get("args", {}).get("pair", [])
	focus_a.visible = not pair.is_empty()
	focus_b.visible = not pair.is_empty() and step.kind == "wire"
	if not pair.is_empty():
		focus_a.text = pair[0]
		focus_b.text = pair[1]
	diagram_button.visible = step.get("args", {}).get("sheet", -1) >= 0
	practice_tools.visible = mode == "practice"
	end_tools.visible = done
	next_lesson.disabled = lesson + 1 >= plan.chapters.size()
	demo_tools.visible = mode == "demo"
	if mode == "demo":
		play_button.text = "일시정지" if playing else "재생"
		seek_bar.set_value_no_signal(cursor)
		seek_chapter.select(lesson)

func _step_hint(step: Dictionary) -> String:
	if mode == "demo":
		return step.hint
	var station: TaskEquipmentCheck = app.equipment
	if step.kind == "operate" and step.args.id.begins_with("hold_"):
		return "%.1f / %.0f초 · %s" % [hold_time, TaskLessonPlan.HOLD_SECONDS, step.hint]
	if step.kind == "ties":
		return "%d / 12개 · %s" % [station.wiring.hmi_ties.size(), step.hint]
	if step.kind == "wire":
		var pair: Array = step.args.pair
		if pair in station.wires or [pair[1], pair[0]] in station.wires:
			return "‘단자 체결·풀기’로 잠그거나 각 단자를 선택하고 F를 누르세요."
		for id: String in pair:
			if station.wiring.clamped.has(id):
				return "%s을(를) 먼저 푼 뒤 다음 선을 삽입하세요." % id
		if not station.pending_terminal.is_empty():
			var other: String = pair[1] if station.pending_terminal == pair[0] else pair[0]
			return "‘단자 삽입’ 상태에서 %s의 %s 단자를 누르세요." % [VIEW_NAMES[TaskLessonPlan._terminal_view(other)], other]
	return step.hint

func _build_interface(theme: Theme) -> void:
	add_child(mark_layer)
	mark_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := Control.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.theme = theme
	add_child(back)

	menu = _box(back)
	menu.set_anchors_preset(Control.PRESET_CENTER)
	menu.offset_left = -226
	menu.offset_top = -150
	menu.custom_minimum_size.x = 452
	var list := _column(menu)
	_label(list, "1과제 로봇 연동장치 조립", 23)
	var modes := _row(list)
	_button(modes, "자유 작업", menu.hide)
	_button(modes, "시험 모드 F9", func() -> void:
		menu.hide()
		app.exam.toggle())
	menu_notice = _label(list, "", 14)
	picker = OptionButton.new()
	list.add_child(picker)
	var session := _row(list)
	var start := _button(session, "선택한 연습 시작", func() -> void: start_practice(picker.selected))
	start.theme_type_variation = "PrimaryAction"
	resume_button = _button(session, "지난 연습 이어서", func() -> void: start_practice(int(checkpoint.lesson), true))
	_button(list, "전체 시연", start_demo)
	_button(list, "고장 실습 F10", func() -> void: app.fault.toggle())
	_button(list, "선 따기·기록 F11", func() -> void: app.strip_practice.toggle())
	var menu_footer := _row(list)
	_button(menu_footer, "회로도 해설", _open_explanation)
	_button(menu_footer, "닫기", menu.hide)
	menu.hide()

	card = _box(back)
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_left = -360
	card.offset_right = -20
	card.offset_top = -40
	card.offset_bottom = -18
	list = _column(card)
	progress = _label(list, "", 14)
	progress.add_theme_color_override("font_color", TaskWorkshopTheme.SUCCESS)
	caption = _label(list, "", 19, 304)
	hint = _label(list, "", 14, 304)
	var pin_row := _row(list)
	focus_a = _button(pin_row, "", _focus_terminal.bind(0))
	focus_b = _button(pin_row, "", _focus_terminal.bind(1))
	diagram_button = _button(pin_row, "도면", _show_diagram)
	practice_tools = _row(list)
	_button(practice_tools, "처음부터", func() -> void: start_practice(lesson))
	_button(practice_tools, "해설", _open_explanation)
	_button(practice_tools, "작업으로 돌아가기", stop)
	end_tools = _row(list)
	next_lesson = _button(end_tools, "다음 연습", func() -> void: start_practice(lesson + 1))
	demo_tools = _column(list)
	seek_chapter = OptionButton.new()
	seek_chapter.fit_to_longest_item = false
	seek_chapter.item_selected.connect(func(index: int) -> void:
		playing = false
		demo_seek(plan.chapters[index].start))
	demo_tools.add_child(seek_chapter)
	seek_bar = HSlider.new()
	seek_bar.step = 1.0
	seek_bar.scrollable = false
	seek_bar.value_changed.connect(func(index: float) -> void:
		playing = false
		demo_seek(int(index)))
	demo_tools.add_child(seek_bar)
	var timeline := _row(demo_tools)
	_button(timeline, "이전", _shift.bind(-1))
	play_button = _button(timeline, "", func() -> void:
		playing = not playing
		_refresh_card())
	_button(timeline, "다음", _shift.bind(1))
	seek_speed = OptionButton.new()
	for rate in ["1×", "2×", "4×"]:
		seek_speed.add_item(rate)
	seek_speed.item_selected.connect(func(index: int) -> void: speed = [1.0, 2.0, 4.0][index])
	timeline.add_child(seek_speed)
	var end_row := _row(demo_tools)
	_button(end_row, "시연 상태에서 작업", stop.bind(true))
	_button(end_row, "닫기", stop)
	card.hide()

	explanation = _box(back)
	explanation.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	explanation.offset_left = 28
	explanation.offset_top = -176
	explanation.custom_minimum_size = Vector2(470, 352)
	list = _column(explanation)
	_label(list, "회로도 해설", 21)
	explain_tab = OptionButton.new()
	for name in ["교류 전원부", "자동(A)", "수동(M)", "공통선·신호", "기기 역할"]:
		explain_tab.add_item(name)
	explain_tab.item_selected.connect(func(_index: int) -> void:
		explain_index = 0
		_render_explanation())
	list.add_child(explain_tab)
	explain_heading = _label(list, "", 17)
	explain_detail = RichTextLabel.new()
	explain_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	explain_detail.custom_minimum_size = Vector2(430, 205)
	list.add_child(explain_detail)
	var page := _row(list)
	_button(page, "이전", _explain_shift.bind(-1))
	_button(page, "다음", _explain_shift.bind(1))
	_button(page, "닫기", _close_explanation)
	explanation.hide()
	menu.visibility_changed.connect(_sync_panel_input)
	explanation.visibility_changed.connect(_sync_panel_input)

func _sync_panel_input() -> void:
	app.catalog.input_locked = mode == "demo" or menu.visible or explanation.visible

func _shift(amount: int) -> void:
	playing = false
	demo_seek(cursor + amount)

func _box(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	return panel

func _column(parent: Control) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	parent.add_child(list)
	return list

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row

func _label(parent: Control, value: String, points: int, width := 0) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", points)
	if width > 0:
		label.custom_minimum_size.x = width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _open_explanation() -> void:
	_prepare_plan()
	var tab := 0
	explain_index = 0
	if mode == "practice":
		var group: int = plan.chapters[lesson].group
		if group >= 0:
			tab = mini(group, 3)
			var step: Dictionary = plan.steps[mini(cursor, plan.chapters[lesson].end - 1)]
			if step.args.has("pair"):
				var pair: Array = step.args.pair
				var entries: Array = plan.guide.explanations[["ac", "a", "m", "com"][tab]]
				explain_index = maxi(0, entries.find_custom(func(entry: Dictionary) -> bool:
					return pair in entry.ws or [pair[1], pair[0]] in entry.ws))
	explain_tab.select(tab)
	menu.hide()
	explanation.show()
	_render_explanation()

func _close_explanation() -> void:
	explanation.hide()
	app.drawing.hide()
	app.drawing.set_marks(-1, [])
	app.drawing.set_compact(false)
	if not active():
		menu.show()

func _explain_shift(amount: int) -> void:
	explain_index += amount
	_render_explanation()

func _render_explanation() -> void:
	var tab := explain_tab.selected
	var entries: Array = plan.guide.roles if tab == 4 else plan.guide.explanations[["ac", "a", "m", "com"][tab]]
	explain_index = clampi(explain_index, 0, entries.size() - 1)
	var entry: Variant = entries[explain_index]
	var title: String = entry[0] if tab == 4 else entry.t
	explain_heading.text = "%d/%d  %s" % [explain_index + 1, entries.size(), title]
	var marks: Array = []
	if tab == 4:
		var lines := PackedStringArray()
		for role: Array in entry[1]:
			lines.append("%s — %s" % role)
		explain_detail.text = "\n\n".join(lines)
	else:
		explain_detail.text = entry.d
		marks = entry.get("mk", []).duplicate()
		if entry.get("tr", true):
			for pair: Array in entry.ws:
				var trace: Variant = plan.section_trace(pair)
				if trace != null:
					marks.append(trace)
		marks.append_array(entry.get("fl", []))
	if tab < SHEET_TABS.size():
		app.drawing.show()
		app.drawing.position = Vector2(maxf(16.0, app.get_viewport().get_visible_rect().size.x - 548.0), 26)
		app.drawing.set_reference(true)
		app.drawing.set_compact(false)
		app.drawing.select_sheet(tab)
		app.drawing.set_marks(tab, marks, Color("#d4671b") if entry.get("flow", false) else Color("#d62636"))
	else:
		app.drawing.hide()

class LessonMarks extends Control:
	var targets: Array[Vector3] = []

	func _draw() -> void:
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		for point in targets:
			if not point.is_finite() or camera.is_position_behind(point):
				continue
			var pixel := camera.unproject_position(point)
			draw_arc(pixel, 13, 0, TAU, 36, Color("#141a23"), 5, true)
			draw_arc(pixel, 13, 0, TAU, 36, Color("#ff6255"), 2.5, true)
