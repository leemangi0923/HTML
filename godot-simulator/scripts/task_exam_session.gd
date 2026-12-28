class_name TaskExamSession
extends CanvasLayer

const LIMIT := TaskExamScore.LIMIT
const SAVE_INTERVAL := 10.0
const ENTRY_VIEWS := ["room", "assembly", "panel", "equipment", "walk"]
const PART_KEYS := {
	"power": ["SMPS", "WL1"], "auto_on": ["PLC", "WL2"], "auto_off": ["PLC", "WL2"],
	"forward": ["motor", "lamps"], "stop_forward": ["motor", "lamps"],
	"reverse": ["motor", "lamps"], "stop_reverse": ["motor", "lamps"],
}

var app
var active := false
var record: Dictionary = {}
var initial: Dictionary
var origin: Dictionary = {}
var elapsed := 0.0
var last_save := 0.0
var tick_at := 0
var unsafe_drill := false
var transport_inspection: Dictionary = {}
var slot := "user://task1-exam-v1.json"
var save_error := ""
var run_id := ""
var profile := "게스트"
var strip_average := 0.0
var prep_count := 0
var prep_elapsed := 0.0

var shade: ColorRect
var menu: PanelContainer
var confirm: PanelContainer
var result: PanelContainer
var clock_panel: PanelContainer
var clock: Label
var submit_button: Button
var menu_info: Label
var notice: Label
var continue_button: Button
var prep_check: CheckButton
var confirm_text: Label
var confirm_action: Button
var result_total: Label
var result_detail: Label
var result_scroll: ScrollContainer
var result_rows: VBoxContainer
var confirm_kind := ""

func setup(workshop, theme: Theme) -> void:
	app = workshop
	layer = 6
	initial = app._equipment_snapshot().duplicate(true)
	_build_ui(theme)
	app.preparation.changed.connect(_preparation_finished)
	app.preparation.material_placed.connect(save)
	app.catalog.work.drill_without_gloves.connect(_record_drill_violation)
	app.equipment.external_release_requested.connect(_before_external_release)
	app.equipment.exam_transport_allowed = _transport_passed
	app.equipment.wire_connected.connect(_charge_strip_preparation)

func toggle() -> void:
	if app.fault.active or app.fault.modal_open():
		app._equipment_notice("고장 실습을 저장하고 나온 뒤 시험을 여세요.")
		return
	if app.training.active():
		app._equipment_notice("단계별 연습이나 시연을 끝내고 시험을 여세요.")
		return
	if active:
		if submitted():
			_show_result()
		elif confirm.visible:
			_close_confirm()
		elif app.preparation.completed:
			_ask_submit()
		else:
			notice.text = "재료를 배치하고 준비 완료를 누르면 시험이 시작됩니다."
		return
	if result.visible or confirm.visible:
		dismiss_overlay()
		return
	if menu.visible:
		menu.hide()
		_sync_ui()
		return
	if app.carry.held != null or not app.preparation.held.is_empty() or not app.equipment.exercise_kind.is_empty():
		app._equipment_notice("재료를 내려놓거나 진행 중인 연습을 끝내세요.")
		return
	app.training.dismiss_overlay()
	app.catalog.prepare()
	app.equipment._load_terminals()
	var error := BenchWorkspaceSave.read_checked(slot, _read_record, app.EQUIPMENT_SAVE_LIMIT)
	menu_info.text = "재료를 준비하고 완료를 누르면 3시간 30분 시험이 시작됩니다."
	continue_button.visible = not record.is_empty()
	prep_check.set_pressed_no_signal(app.records.data.prep_enabled)
	var average: float = app.records.strip_average()
	prep_check.text = "선 준비 시간 더하기 · 최근 평균 %s" % format_time(average) if average > 0 else "선 준비 시간 더하기 · 저장한 실습부터 적용"
	if error != OK and error != ERR_FILE_NOT_FOUND:
		menu_info.text = "저장한 시험 파일을 읽을 수 없습니다. 기존 파일은 보존됩니다."
	elif not record.is_empty():
		if record.status == "submitted":
			menu_info.text = "지난 시험 · %s 소요" % format_time(record.elapsed)
			continue_button.text = "지난 채점표 보기"
		elif record.state.preparation.ready:
			menu_info.text = "진행 중인 시험 · %s 남음" % format_time(LIMIT - record.elapsed)
			continue_button.text = "시험 이어서"
		else:
			menu_info.text = "진행 중인 시험 · 재료 준비"
			continue_button.text = "준비 이어서"
	menu.show()
	_sync_ui()

func start_new() -> void:
	if active:
		leave()
	_enter(_fresh_state(), "room")
	unsafe_drill = false
	transport_inspection = {}
	elapsed = 0.0
	last_save = 0.0
	run_id = TaskLocalRecords.new_id()
	profile = app.records.data.profile
	strip_average = roundf(app.records.strip_average() * 1000.0) / 1000.0 if app.records.data.prep_enabled else 0.0
	prep_count = 0
	prep_elapsed = 0.0
	record = _draft()
	_update_clock()
	save()

func resume() -> void:
	if record.is_empty():
		return
	if record.status == "submitted":
		_show_result()
		return
	_enter(record.state.duplicate(true), record.view)
	elapsed = record.elapsed
	last_save = elapsed
	unsafe_drill = record.unsafe_drill
	transport_inspection = record.transport.duplicate(true)
	run_id = record.get("run_id", "")
	profile = record.get("profile", "게스트")
	strip_average = record.get("strip_average", 0.0)
	prep_count = int(record.get("prep_count", 0))
	prep_elapsed = record.get("prep_elapsed", 0.0)
	_update_clock()

func _enter(state: Dictionary, view: String) -> void:
	origin = app.capture_workspace_session()
	active = true
	menu.hide()
	confirm.hide()
	result.hide()
	notice.text = ""
	save_error = ""
	app.drawing.hide()
	app.equipment.set_exam_mode(true)
	app.assembly.show_placement_guides = false
	app._load_equipment_snapshot(state)
	app._open_zone("all")
	if view != "room" and app.preparation.completed:
		app._set_mode(view)
	tick_at = Time.get_ticks_msec()
	_sync_ui()

func _fresh_state() -> Dictionary:
	var state := initial.duplicate(true)
	state.preparation = {"ready": false, "placed": {}, "elapsed": 0.0}
	return state

func leave() -> void:
	if not active:
		return
	if not submitted():
		app.carry.cancel()
		app.preparation.cancel()
		save()
	active = false
	confirm.hide()
	result.hide()
	app.equipment.set_exam_mode(false)
	app.assembly.show_placement_guides = true
	app.restore_workspace_session(origin)
	origin.clear()
	_sync_ui()
	if not save_error.is_empty():
		app._equipment_notice(save_error)

func submitted() -> bool:
	return active and record.get("status") == "submitted"

func modal_open() -> bool:
	return menu.visible or confirm.visible or result.visible or submitted()

func dismiss_overlay() -> bool:
	if confirm.visible:
		_close_confirm()
	elif result.visible:
		if active:
			leave()
		else:
			result.hide()
			menu.show()
			_sync_ui()
	elif menu.visible:
		menu.hide()
		_sync_ui()
	else:
		return false
	return true

func _preparation_finished() -> void:
	if not active or submitted():
		return
	elapsed = 0.0
	last_save = 0.0
	tick_at = Time.get_ticks_msec()
	_update_clock()
	save()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var seconds := float(now - tick_at) / 1000.0
	tick_at = now
	if active and not submitted() and not confirm.visible and get_window().mode != Window.MODE_MINIMIZED:
		advance(seconds)

func advance(seconds: float, persist := false) -> void:
	if not active or submitted() or not app.preparation.completed:
		return
	elapsed = clampf(elapsed + seconds, 0.0, LIMIT)
	_update_clock()
	if elapsed >= LIMIT:
		submit(true)
	elif persist or elapsed - last_save >= SAVE_INTERVAL:
		save()

func _charge_strip_preparation() -> void:
	if not active or submitted() or not app.preparation.completed or strip_average <= 0.0:
		return
	var count: int = app.equipment.task_wires.filter(func(pair: Array) -> bool:
		return not TaskLessonPlan.is_supply(pair[0]) and not TaskLessonPlan.is_supply(pair[1])).size()
	if count <= prep_count:
		return
	var charge := TaskLocalRecords.charge_for(count, strip_average) - TaskLocalRecords.charge_for(prep_count, strip_average)
	prep_count = count
	prep_elapsed += minf(charge, LIMIT - elapsed)
	advance(charge, true)

func _record_drill_violation() -> void:
	if active and not submitted() and not unsafe_drill:
		unsafe_drill = true

func _before_external_release() -> void:
	if not active or submitted():
		return
	var evidence := _live_evidence()
	if _passed_transport_checks(evidence):
		transport_inspection = {"key": _core(), "leads": _external_edges(), "evidence": evidence}
		save.call_deferred()

func _transport_passed() -> bool:
	return _passed_transport_checks(_transport_evidence())

func _passed_transport_checks(evidence: Dictionary) -> bool:
	if evidence.is_empty():
		return false
	for id in TaskOperationReview.LABELS:
		if id not in ["buzzer", "emergency"] and not evidence.results[id]:
			return false
	return true

func _transport_evidence() -> Dictionary:
	if transport_inspection.is_empty() or transport_inspection.key != _core():
		return {}
	for edge in _external_edges():
		if edge not in transport_inspection.leads:
			return {}
	return transport_inspection.evidence

func _core() -> String:
	var station: TaskEquipmentCheck = app.equipment
	var edges := PackedStringArray()
	for pair: Array in station.task_wires:
		if not TaskLessonPlan.is_supply(pair[0]) and not TaskLessonPlan.is_supply(pair[1]):
			edges.append(TaskWiringSetup.edge(pair[0], pair[1]) + (":1" if station.wiring.is_tight(pair) else ":0"))
	edges.sort()
	var hardware: Dictionary = {}
	for id: String in app.catalog.entries:
		hardware[id] = app.catalog.work.state.get(id, false)
	for id: String in app.catalog.work.inserts:
		hardware["insert_" + id] = app.catalog.work.state.get("insert_" + id, false)
	var hmi: Dictionary = app.assembly.state.duplicate()
	hmi.erase("labels")
	var timing := PackedInt32Array()
	for id in TaskEquipmentCircuit.TIMERS:
		timing.append(roundi(float(station.timing[id]) * 1000000))
	return JSON.stringify([edges, hardware, hmi, timing])

func _external_edges() -> Array[String]:
	var edges: Array[String] = []
	for pair: Array in app.equipment.task_wires:
		if TaskLessonPlan.is_supply(pair[0]) or TaskLessonPlan.is_supply(pair[1]):
			edges.append(TaskWiringSetup.edge(pair[0], pair[1]))
	return edges

func _live_evidence() -> Dictionary:
	var station: TaskEquipmentCheck = app.equipment
	if station.catalog.work.state.stage != 1 or not app.room.conveyor.visible:
		return {}
	station.external_cables.ensure_current()
	if not station._outlet_connected():
		return {}
	var conducting := station._present_live_wires()
	var names := {}
	for pair: Array in conducting:
		for terminal: String in pair:
			names[terminal] = true
	for id in TaskWorkshopCables.POWER_PINS + TaskWorkshopCables.BELT_PINS:
		if not names.has(id):
			return {}
	var evaluator := TaskOperationReview.new()
	var results := evaluator.run(conducting, station.catalog.work.state, true, station.timing)
	return {"results": results, "parts": evaluator.parts, "hold_rule": evaluator.hold_rule}

func submit(timed_out := false) -> bool:
	if not active or submitted() or not app.preparation.completed:
		return false
	app.carry.cancel()
	app.preparation.cancel()
	app.equipment.cancel_drag()
	app.equipment.harness_drag = false
	app.equipment.release_pointer()
	var evidence := _live_evidence()
	if evidence.is_empty():
		evidence = _transport_evidence()
	if app.equipment.circuit.inputs.mcb:
		app.equipment._mcb()
	record = _draft()
	record.status = "submitted"
	record.evidence = evidence.duplicate(true)
	record.timed_out = timed_out
	_write()
	confirm.hide()
	app.drawing.hide()
	app.equipment.wiring_tools.hide()
	_show_result()
	return true

func save() -> void:
	if not active or submitted():
		return
	record = _draft()
	last_save = elapsed
	_write()

func _draft() -> Dictionary:
	var view: String = app.mode if app.mode in ENTRY_VIEWS else "room"
	return {"version": 1, "status": "running", "state": app._equipment_snapshot().duplicate(true),
		"elapsed": elapsed, "unsafe_drill": unsafe_drill, "transport": transport_inspection.duplicate(true), "view": view,
		"run_id": run_id, "profile": profile, "strip_average": strip_average, "prep_count": prep_count, "prep_elapsed": prep_elapsed}

func _write() -> void:
	var error := BenchWorkspaceSave.write_checked(slot, record, _valid_record, app.EQUIPMENT_SAVE_LIMIT)
	save_error = "" if error == OK else "시험 기록 저장 실패 · %s" % error_string(error)
	notice.text = save_error

func _read_record(value: Variant) -> bool:
	if not _valid_record(value):
		return false
	record = value
	return true

func _valid_record(value: Variant) -> bool:
	if not value is Dictionary or value.get("version") != 1 or value.get("status") not in ["running", "submitted"]:
		return false
	if not value.get("unsafe_drill") is bool or value.get("view") not in ENTRY_VIEWS or not app.equipment._in_range(value.get("elapsed"), 0, LIMIT):
		return false
	if not app._valid_equipment_snapshot(value.get("state")) or not value.state.has("preparation"):
		return false
	if not value.state.preparation.ready and (value.elapsed != 0 or value.status == "submitted"):
		return false
	if not value.get("run_id", "") is String or value.get("run_id", "").length() > 64:
		return false
	var name: Variant = value.get("profile", "게스트")
	if not name is String or name.is_empty() or TaskLocalRecords.normalize_name(name) != name:
		return false
	var count: Variant = value.get("prep_count", 0)
	if not app.equipment._in_range(count, 0, 4096) or int(count) != count:
		return false
	if not app.equipment._in_range(value.get("prep_elapsed", 0), 0, value.elapsed) or not app.equipment._in_range(value.get("strip_average", 0), 0, 100000000000.0):
		return false
	var saved: Variant = value.get("transport")
	if not saved is Dictionary:
		return false
	if not saved.is_empty():
		if not saved.get("key") is String or not saved.get("leads") is Array or not _valid_evidence(saved.get("evidence")):
			return false
		for edge in saved.leads:
			if not edge is String:
				return false
	return value.status == "running" or (value.get("timed_out") is bool and _valid_evidence(value.get("evidence")))

func _valid_evidence(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if not value.get("hold_rule") is bool or not value.get("results") is Dictionary or not value.get("parts") is Dictionary:
		return false
	for id in TaskOperationReview.LABELS:
		if not value.results.get(id) is bool:
			return false
	for group in PART_KEYS:
		if not value.parts.get(group) is Dictionary:
			return false
		for key in PART_KEYS[group]:
			if not value.parts[group].get(key) is bool:
				return false
	return true

static func format_time(seconds: float) -> String:
	var whole := ceili(maxf(0, seconds))
	return "%d:%02d:%02d" % [whole / 3600, (whole / 60) % 60, whole % 60]

func _ask_submit() -> void:
	if not app.preparation.completed or submitted():
		return
	_ask("submit", "지금 상태로 제출하고 채점할까요? 제출하면 시험 시간이 멈춥니다.", "제출하고 채점")

func _ask_new() -> void:
	var pending: bool = not record.is_empty() and record.status == "running"
	var text := "남은 시간과 현재 시험 작업을 지우고 새 시험을 준비할까요?" if pending 		else "새 시험을 준비할까요? 준비 완료를 누르면 3시간 30분 동안 작업합니다."
	text += " ‘%s’ 이름으로 기록합니다." % app.records.data.profile
	_ask("start", text, "시험 준비 시작")

func _ask(kind: String, text: String, action: String) -> void:
	confirm_kind = kind
	confirm_text.text = text
	confirm_action.text = action
	menu.hide()
	confirm.show()
	_sync_ui()

func _close_confirm() -> void:
	confirm.hide()
	if not active:
		menu.show()
	_sync_ui()

func _confirm_choice() -> void:
	if confirm_kind == "start":
		start_new()
	else:
		submit()

func _update_clock() -> void:
	clock.text = "시험 준비 · 타이머 대기" if not app.preparation.completed else "%s 남음" % format_time(LIMIT - elapsed)
	clock.add_theme_color_override("font_color", Color("#ad2833") if LIMIT - elapsed <= 300 else TaskWorkshopTheme.AMBER)
	submit_button.disabled = not app.preparation.completed
	if save_error.is_empty():
		notice.text = "선 준비 가산 %s" % format_time(prep_elapsed) if prep_elapsed > 0 else ""

func _sync_ui() -> void:
	shade.visible = modal_open()
	clock_panel.visible = active and not submitted() and not confirm.visible
	app.catalog.input_locked = modal_open() or app.training.menu.visible or app.training.explanation.visible or app.training.mode == "demo"
	if app.mode == "walk":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if modal_open() else Input.MOUSE_MODE_CAPTURED

func _show_result() -> void:
	menu.hide()
	var score := TaskExamScore.calculate(record.state, record.evidence, record.elapsed, record.unsafe_drill)
	result_total.text = "%s / 30점" % TaskExamScore.format_points(score.total)
	var prep := format_time(record.state.preparation.elapsed)
	result_detail.text = "%s · 준비 %s · 시험 %s / 3:30:00" % [
		"시간 종료로 자동 제출" if record.timed_out else "제출 완료", prep, format_time(record.elapsed)]
	result_detail.text += " · 실수 %d회" % record.state.get("mistakes", {}).get("count", 0)
	if record.get("prep_elapsed", 0.0) > 0.0:
		result_detail.text += " · 선 준비 가산 %s 포함" % format_time(record.prep_elapsed)
	if not record.get("run_id", "").is_empty() and save_error.is_empty():
		if not app.records.add_result("exam", record.run_id, record.profile, record.elapsed,
				{"score": score.total, "prep": record.get("prep_elapsed", 0.0)}):
			result_detail.text += "\n" + app.records.error
	if not save_error.is_empty():
		result_detail.text += "\n" + save_error
	for child in result_rows.get_children():
		result_rows.remove_child(child)
		child.queue_free()
	var max_by_group := [9.0, 18.0, 2.9, .1]
	for i in range(TaskExamScore.GROUPS.size()):
		var heading := "%s    %s / %s점" % [TaskExamScore.GROUPS[i],
			TaskExamScore.format_points(score.groups[i]), TaskExamScore.format_points(max_by_group[i])]
		_label(result_rows, heading, 17, TaskWorkshopTheme.AMBER)
		for row: Dictionary in score.rows:
			if int(row.id.get_slice("-", 0)) != i + 1:
				continue
			_label(result_rows, "%s  %s   %s/%s" % [row.id, row.title,
				TaskExamScore.format_points(row.got), TaskExamScore.format_points(row.max)], 15)
			_label(result_rows, row.detail, 13, Color("#b2c3ce"))
		result_rows.add_child(HSeparator.new())
	_label(result_rows, "제작 조건", 17, TaskWorkshopTheme.AMBER)
	for condition: Dictionary in score.conditions:
		_label(result_rows, "%s · %s · %s" % [condition.title, "충족" if condition.ok else "미충족", condition.detail], 14)
	result.show()
	result_scroll.set_deferred("scroll_vertical", 0)
	_sync_ui()

func _build_ui(theme: Theme) -> void:
	var root := Control.new()
	root.theme = theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clock_panel = _box(root, Control.PRESET_BOTTOM_RIGHT, Vector2(-324, -126), Vector2(-20, -70))
	clock_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var section := _column(clock_panel)
	clock = _label(section, "시험 준비 · 타이머 대기", 22)
	notice = _label(section, "", 13, TaskWorkshopTheme.MUTED)
	var actions := _row(section)
	submit_button = _button(actions, "제출하고 채점", _ask_submit)
	_button(actions, "저장하고 나오기", leave)
	clock_panel.hide()

	shade = ColorRect.new()
	shade.color = Color(0.05, 0.08, 0.12, .57)
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()

	menu = _box(root, Control.PRESET_CENTER, Vector2(-249, -107), Vector2(249, 107))
	section = _column(menu)
	_label(section, "1과제 시험", 25)
	menu_info = _label(section, "", 15)
	menu_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prep_check = CheckButton.new()
	section.add_child(prep_check)
	prep_check.toggled.connect(func(enabled: bool) -> void:
		if not app.records.set_prep_enabled(enabled):
			prep_check.set_pressed_no_signal(app.records.data.prep_enabled)
			menu_info.text = app.records.error)
	continue_button = _button(section, "시험 이어서", resume)
	continue_button.theme_type_variation = "PrimaryAction"
	_button(section, "새 시험 준비", _ask_new)
	_button(section, "닫기", dismiss_overlay)
	menu.hide()

	confirm = _box(root, Control.PRESET_CENTER, Vector2(-238, -70), Vector2(238, 65))
	section = _column(confirm)
	confirm_text = _label(section, "", 17)
	confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	actions = _row(section)
	confirm_action = _button(actions, "", _confirm_choice)
	_button(actions, "취소", _close_confirm)
	confirm.hide()

	result = _box(root, Control.PRESET_CENTER, Vector2(-348, -310), Vector2(348, 310))
	section = _column(result)
	var heading := _row(section)
	var title := _label(heading, "1과제 채점표", 25)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_total = _label(heading, "", 26, TaskWorkshopTheme.AMBER)
	result_detail = _label(section, "", 15, TaskWorkshopTheme.MUTED)
	_label(section, "기존 HTML 배점 기준 · Godot 가상 채점", 13, TaskWorkshopTheme.MUTED)
	result_scroll = ScrollContainer.new()
	result_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	result_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.add_child(result_scroll)
	result_rows = VBoxContainer.new()
	result_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_rows.add_theme_constant_override("separation", 5)
	result_scroll.add_child(result_rows)
	var footer := _row(section)
	_button(footer, "실수 기록", func() -> void:
		app.mistake_log.open_history(record.state.get("mistakes", {}), record.unsafe_drill))
	_button(footer, "닫기", dismiss_overlay)
	result.hide()

func _box(parent: Control, anchor: Control.LayoutPreset, start: Vector2, finish: Vector2) -> PanelContainer:
	var box := PanelContainer.new()
	parent.add_child(box)
	box.set_anchors_preset(anchor)
	box.offset_left = start.x
	box.offset_top = start.y
	box.offset_right = finish.x
	box.offset_bottom = finish.y
	return box

func _column(parent: Control) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 9)
	parent.add_child(rows)
	return rows

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _label(parent: Control, text: String, size: int, color := TaskWorkshopTheme.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button
