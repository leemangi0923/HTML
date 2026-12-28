class_name TaskFaultSession
extends CanvasLayer

const SAVE_LIMIT := 4 * 1024 * 1024
const HINT_LABELS := ["고장 종류", "가벼운 도움", "핵심 해결 방법", "정답 해설"]
const REPLACE_WARNING := "진행 중인 실습을 새 실습으로 바꿀까요?"
const SETUP_FAILURE := "전원 케이블과 컨베이어를 연결하고 제어판·조작판과 소켓 부품을 모두 준비하세요."

var app
var faults := TaskFaultCases.new()
var healthy: Dictionary = {}
var origin: Dictionary = {}
var run: Dictionary = {}
var cleared: Dictionary = {}
var decks: Dictionary = {}
var best_time := 0.0
var active := false
var slot := "user://task1-fault-v1.json"
var unsaved_time := 0.0
var error_text := ""
var pending: Callable

var shade: ColorRect
var menu: PanelContainer
var confirm: PanelContainer
var result: PanelContainer
var card: PanelContainer
var guide: PanelContainer
var marks := TaskTraining.LessonMarks.new()
var menu_note: Label
var cases: OptionButton
var resume_button: Button
var progress: Label
var symptoms: Label
var current_time: Label
var hint_button: Button
var guide_rows: VBoxContainer
var confirm_text: Label
var result_title: Label
var report: RichTextLabel
var result_main: Button
var result_close: Button

func setup(workshop, theme: Theme) -> void:
	app = workshop
	layer = 6
	_build_ui(theme)
	app.equipment.fault_session_requested.connect(toggle)
	app.equipment.fault_review_requested.connect(judge)

func toggle() -> void:
	if app.exam.active or app.exam.modal_open() or app.training.active():
		app._equipment_notice("현재 시험이나 연습을 마친 뒤 고장 실습을 여세요.")
		return
	if modal_open():
		dismiss_overlay()
		return
	if app.carry.held != null or not app.preparation.held.is_empty() or not app.equipment.exercise_kind.is_empty():
		app._equipment_notice("재료를 내려놓거나 진행 중인 연습을 끝내세요.")
		return
	app.training.dismiss_overlay()
	_prepare_cases()
	if not active:
		var error := BenchWorkspaceSave.read_checked(slot, _read, SAVE_LIMIT)
		if error != OK and error != ERR_FILE_NOT_FOUND:
			error_text = "저장한 고장 실습을 읽을 수 없습니다. 기존 파일은 보존됩니다."
	_show_menu()

func _prepare_cases() -> void:
	if not healthy.is_empty():
		return
	app.training._prepare_plan()
	healthy = app.training.plan.at(app.training._first_step("operate"))

func modal_open() -> bool:
	return menu.visible or guide.visible or result.visible or confirm.visible

func dismiss_overlay() -> bool:
	if confirm.visible:
		confirm.hide()
		if not active:
			_show_menu()
		elif run.solved:
			result.show()
	elif guide.visible:
		guide.hide()
	elif result.visible:
		if run.solved:
			leave()
		else:
			result.hide()
	elif menu.visible:
		menu.hide()
	else:
		return false
	_sync_ui()
	return true

func _show_menu() -> void:
	var selected := maxi(cases.selected, 0)
	cases.clear()
	for i in range(faults.cases.size()):
		var solved := " ✓" if cleared.has(str(i)) else ""
		cases.add_item("%02d  %s%s" % [i + 1, faults.cases[i].title, solved])
	cases.select(selected)
	menu_note.text = "고장 %d/10종 해결" % cleared.size()
	if best_time > 0.0:
		menu_note.text += " · 10연속 최고 %s" % TaskExamSession.format_time(best_time)
	if not error_text.is_empty():
		menu_note.text += "\n" + error_text
	resume_button.visible = not run.is_empty()
	resume_button.text = "작업으로 돌아가기" if active else ("지난 실습 결과" if run.get("solved", false) else "지난 실습 이어서")
	menu.show()
	_sync_ui()

func _request_start(kind: String, id := -1) -> void:
	if kind == "rank" or (not run.is_empty() and not run.solved):
		var note := "힌트 없이 고장 10개를 해결합니다. 앱을 닫아 둔 시간도 기록에 포함됩니다." if kind == "rank" else REPLACE_WARNING
		_ask(note, start.bind(kind, id))
	else:
		start(kind, id)

func _ask(text: String, action: Callable) -> void:
	pending = action
	confirm_text.text = text
	menu.hide()
	result.hide()
	confirm.show()
	_sync_ui()

func _accept() -> void:
	confirm.hide()
	if pending.is_valid():
		pending.call()
	pending = Callable()
	_sync_ui()

func start(kind: String, id := -1) -> void:
	_prepare_cases()
	match kind:
		"study":
			_start_case(kind, [id])
		"intro", "challenge":
			_start_case(kind, _draw(kind))
		"rank":
			var order := range(faults.cases.size())
			order.shuffle()
			_start_case(kind, [order[0]], {"order": order, "index": 0, "since": Time.get_unix_time_from_system(),
				"finish": 0.0, "record_id": TaskLocalRecords.new_id(), "profile": app.records.data.profile})

func _draw(kind: String) -> Array:
	var pool := faults.pool(kind)
	var saved: Dictionary = decks.get(kind, {"bag": [], "last": -1})
	if saved.bag.is_empty():
		saved.bag = range(pool.size())
		saved.bag.shuffle()
		if saved.bag[0] == saved.last:
			var other: int = saved.bag[1]
			saved.bag[1] = saved.bag[0]
			saved.bag[0] = other
	saved.last = saved.bag.pop_front()
	decks[kind] = saved
	return pool[int(saved.last)].duplicate()

func _start_case(kind: String, ids: Array, rank: Dictionary = {}) -> void:
	var hints := []
	hints.resize(ids.size())
	hints.fill(0)
	run = {"kind": kind, "ids": ids, "hints": hints, "attempts": 0, "elapsed": 0.0,
		"solved": false, "issues": [], "rank": rank, "state": faults.apply_to(healthy, ids)}
	_load_workspace()
	save()

func _load_workspace() -> void:
	if not active:
		origin = app.capture_workspace_session()
		app.equipment.set_fault_mode(true)
		active = true
	app.carry.cancel()
	app.preparation.cancel()
	app.drawing.hide()
	app._load_equipment_snapshot(run.state.duplicate(true))
	app._set_mode("equipment")
	app.equipment._view("panel")
	app.equipment._message("MCB로 증상을 확인하고 테스터 M과 회로도로 원인을 찾으세요.")
	menu.hide()
	guide.hide()
	result.hide()
	confirm.hide()
	marks.targets.clear()
	unsaved_time = 0.0
	_refresh_card()
	if run.solved:
		_show_result()
	_sync_ui()

func resume() -> void:
	if active:
		menu.hide()
		_sync_ui()
	elif not run.is_empty():
		_load_workspace()

func leave() -> void:
	if not active:
		return
	app.carry.cancel()
	app.preparation.cancel()
	save()
	active = false
	result.hide()
	menu.hide()
	guide.hide()
	confirm.hide()
	marks.targets.clear()
	marks.queue_redraw()
	app.equipment.set_fault_mode(false)
	app.restore_workspace_session(origin)
	origin.clear()
	_sync_ui()
	if not error_text.is_empty():
		app._equipment_notice(error_text)

func judge() -> void:
	if not active or run.solved or modal_open():
		return
	var station: TaskEquipmentCheck = app.equipment
	run.attempts += 1
	station.external_cables.ensure_current()
	var wires := station._present_live_wires()
	var connected := {}
	for pair: Array in wires:
		for terminal: String in pair:
			connected[terminal] = true
	var external_ok := (TaskWorkshopCables.POWER_PINS + TaskWorkshopCables.BELT_PINS).all(
		func(id: String) -> bool: return connected.has(id))
	if not station._ready_for_check() or not station._outlet_connected() or not app.room.conveyor.visible or not external_ok:
		run.issues = [SETUP_FAILURE]
	else:
		run.issues = TaskFaultCases.inspect(wires, station.catalog.work.state, station.timing)
	run.solved = run.issues.is_empty()
	if run.solved:
		marks.targets.clear()
		for id: int in run.ids:
			cleared[str(id)] = true
		if _last_rank_round():
			run.rank.finish = maxf(run.rank.since + 1.0, Time.get_unix_time_from_system())
			var duration := _rank_time()
			if best_time == 0 or duration < best_time:
				best_time = duration
	save()
	_show_result()
	_sync_ui()

func _next() -> void:
	if not run.solved:
		return
	match run.kind:
		"study":
			start("study", (int(run.ids[0]) + 1) % faults.cases.size())
		"intro", "challenge":
			start(run.kind)
		"rank":
			if _last_rank_round():
				leave()
				return
			var rank: Dictionary = run.rank.duplicate(true)
			rank.index += 1
			_start_case("rank", [rank.order[int(rank.index)]], rank)

func _retry() -> void:
	if run.kind == "rank":
		_ask("무힌트 10연속을 처음부터 다시 시작할까요?", start.bind("rank"))
	else:
		_ask("이번 고장을 처음 상태로 되돌릴까요?", _start_case.bind(run.kind, run.ids.duplicate()))

func reveal_hint(index: int) -> void:
	if not active or run.solved or index < 0 or index >= run.ids.size():
		return
	var limit: int = TaskFaultCases.HINT_LIMITS[run.kind]
	if run.hints[index] >= limit:
		return
	run.hints[index] += 1
	save()
	_fill_hints()

func _locate(index: int) -> void:
	if not active or run.hints[index] < 3:
		return
	var entry: Dictionary = faults.cases[run.ids[index]]
	var station: TaskEquipmentCheck = app.equipment
	guide.hide()
	app._set_mode("equipment")
	var targets: Array[Vector3] = []
	if entry.where.is_empty():
		station._view("panel")
		var point: Vector3 = app.catalog.entries[entry.device].anchor.to_global(Vector3(.018, .036, .036))
		app._focus_equipment(point, PI / 2.0, .42, 0.0)
		targets.append(point)
	else:
		station._inspect_terminal(entry.where[0], false)
		for terminal: String in entry.where:
			targets.append(station._trace_contact(terminal))
	marks.targets = targets
	_sync_ui()

func _last_rank_round() -> bool:
	return run.kind == "rank" and run.rank.index == faults.cases.size() - 1

func _rank_time() -> float:
	var finish: float = run.rank.finish if run.rank.finish > 0.0 else Time.get_unix_time_from_system()
	return maxf(1.0, finish - run.rank.since)

func _process(delta: float) -> void:
	if not active:
		return
	marks.queue_redraw()
	if run.solved or modal_open():
		return
	run.elapsed += delta
	unsaved_time += delta
	if unsaved_time >= 10.0:
		save()
	_update_clock()

func save() -> void:
	if not active:
		return
	run.state = app._equipment_snapshot().duplicate(true)
	var data := {"version": 1, "run": run, "cleared": cleared, "decks": decks, "best_time": best_time}
	var error := BenchWorkspaceSave.write_checked(slot, data, _valid, SAVE_LIMIT)
	error_text = "" if error == OK else "고장 실습 저장 실패 · %s" % error_string(error)
	unsaved_time = 0.0
	_update_clock()

func _read(data: Variant) -> bool:
	if not _valid(data):
		return false
	run = data.run
	run.ids = run.ids.map(func(id: float) -> int: return int(id))
	run.hints = run.hints.map(func(count: float) -> int: return int(count))
	run.attempts = int(run.attempts)
	cleared = data.cleared
	decks = data.decks
	best_time = data.best_time
	return true

func _valid(data: Variant) -> bool:
	if not data is Dictionary or data.get("version") != 1 or not data.get("run") is Dictionary:
		return false
	if not data.get("cleared") is Dictionary or not data.get("decks") is Dictionary:
		return false
	if not app.equipment._in_range(data.get("best_time"), 0, 1000000000):
		return false
	for key in data.cleared:
		if not key is String or not key.is_valid_int() or not int(key) in range(faults.cases.size()) or data.cleared[key] != true:
			return false
	for kind in data.decks:
		if kind not in ["intro", "challenge"]:
			return false
		var deck: Variant = data.decks[kind]
		var size := faults.pool(kind).size()
		if not deck is Dictionary or not _integer(deck.get("last"), -1, size - 1) or not _unique_indices(deck.get("bag"), size):
			return false
	var saved: Dictionary = data.run
	var kind: Variant = saved.get("kind")
	if kind not in TaskFaultCases.HINT_LIMITS or not saved.get("solved") is bool:
		return false
	if not _integer(saved.get("attempts"), 0, 1000000) or not app.equipment._in_range(saved.get("elapsed"), 0, 1000000000):
		return false
	if not _unique_indices(saved.get("ids"), faults.cases.size()):
		return false
	var ids: Array = saved.ids.map(func(id: float) -> int: return int(id))
	if ids not in faults.pool(kind):
		return false
	if not saved.get("issues") is Array or (saved.solved and not saved.issues.is_empty()):
		return false
	for issue in saved.issues:
		if issue not in [SETUP_FAILURE] + TaskOperationReview.LABELS.values() + TaskFaultCases.EXTRA_CHECKS.values():
			return false
	if not saved.get("hints") is Array or saved.hints.size() != saved.ids.size():
		return false
	for count in saved.hints:
		if not _integer(count, 0, TaskFaultCases.HINT_LIMITS[kind]):
			return false
	if not _valid_rank(saved) or not app._valid_equipment_snapshot(saved.get("state")):
		return false
	return saved.state.get("preparation", {}).get("ready", false)

func _valid_rank(saved: Dictionary) -> bool:
	var rank: Variant = saved.get("rank")
	if not rank is Dictionary:
		return false
	if saved.kind != "rank":
		return rank.is_empty()
	var count := faults.cases.size()
	if not _unique_indices(rank.get("order"), count) or rank.order.size() != count or not _integer(rank.get("index"), 0, count - 1):
		return false
	if not app.equipment._in_range(rank.get("since"), 1, 100000000000.0) or not app.equipment._in_range(rank.get("finish"), 0, 100000000000.0):
		return false
	var id: Variant = rank.get("record_id", "")
	var profile: Variant = rank.get("profile", "게스트")
	if not id is String or id.length() > 64 or not profile is String or profile.is_empty() or TaskLocalRecords.normalize_name(profile) != profile:
		return false
	return saved.ids[0] == rank.order[int(rank.index)] and (rank.finish == 0 or (
		saved.solved and rank.index == count - 1 and rank.finish >= rank.since))

func _unique_indices(values: Variant, size: int) -> bool:
	if not values is Array or values.size() > size:
		return false
	var seen := {}
	for value in values:
		if not _integer(value, 0, size - 1) or seen.has(int(value)):
			return false
		seen[int(value)] = true
	return true

func _integer(value: Variant, lower: int, upper: int) -> bool:
	return app.equipment._in_range(value, lower, upper) and int(value) == value

func _refresh_card() -> void:
	match run.kind:
		"study": progress.text = "선택 학습 · 고장 %d" % (int(run.ids[0]) + 1)
		"intro": progress.text = "입문 · 고장 1개"
		"challenge": progress.text = "도전 · 고장 2개"
		"rank": progress.text = "무힌트 10연속 · %d/10" % (int(run.rank.index) + 1)
	var lines := PackedStringArray()
	for id: int in run.ids:
		lines.append(faults.cases[id].symptom)
	symptoms.text = "\n\n".join(lines)
	hint_button.visible = TaskFaultCases.HINT_LIMITS[run.kind] > 0
	_update_clock()

func _update_clock() -> void:
	var seconds: float = _rank_time() if run.kind == "rank" else run.elapsed
	current_time.text = "%s · 검사 %d회" % [TaskExamSession.format_time(seconds), run.attempts]
	if not error_text.is_empty():
		current_time.text += "\n" + error_text

func _show_hints() -> void:
	_fill_hints()
	guide.show()
	_sync_ui()

func _fill_hints() -> void:
	for child in guide_rows.get_children():
		guide_rows.remove_child(child)
		child.queue_free()
	var limit: int = TaskFaultCases.HINT_LIMITS[run.kind]
	for i in range(run.ids.size()):
		var id: int = run.ids[i]
		var shown: int = run.hints[i]
		var entry: Dictionary = faults.cases[id]
		var row := _row(guide_rows)
		_label(row, "고장 %d · %d/%d" % [i + 1, shown, limit], 17, 0, TaskWorkshopTheme.AMBER)
		var expand := _button(row, "다음 힌트 보기", reveal_hint.bind(i))
		expand.disabled = shown >= limit
		for step in range(shown):
			var description: String = entry.hints[step]
			if id == 0 and step >= 2:
				description += " Godot에서는 제어판 P의 ‘퓨즈·릴레이·타이머’로 빼고 끼웁니다."
			_label(guide_rows, "%s · %s" % [HINT_LABELS[step], description], 15, 590)
		if shown >= 3:
			_button(guide_rows, "관련 위치 보기", _locate.bind(i))
		guide_rows.add_child(HSeparator.new())

func _show_result() -> void:
	result_title.text = "고장을 해결했습니다" if run.solved else "아직 동작하지 않는 항목이 있어요"
	if run.solved:
		var lines := PackedStringArray()
		var hints_used: bool = run.hints.any(func(count: int) -> bool: return count > 0)
		var seconds: float = _rank_time() if run.kind == "rank" else run.elapsed
		lines.append("실제 결선과 동작 검사 통과 · %s · 검사 %d회 · %s" % [
			TaskExamSession.format_time(seconds), run.attempts, "힌트 사용" if hints_used else "무힌트"])
		if _last_rank_round():
			lines.append("10개 모두 해결 · 최고 %s" % TaskExamSession.format_time(best_time))
			if not run.rank.get("record_id", "").is_empty() and run.rank.finish > 0.0:
				if not app.records.add_result("fault", run.rank.record_id, run.rank.profile, _rank_time()):
					lines.append(app.records.error)
		for id: int in run.ids:
			var entry: Dictionary = faults.cases[id]
			lines.append("%s\n%s" % [entry.hints[0], entry.hints[3]])
		report.text = "\n\n".join(lines)
	else:
		report.text = "계속 측정하고 고친 뒤 다시 검사할 수 있어요.\n\n" + "\n".join(run.issues)
	if not error_text.is_empty():
		report.text += "\n\n" + error_text
	report.scroll_to_line(0)
	result_main.text = "닫기" if _last_rank_round() and run.solved else ("다음 고장" if run.solved else "계속 찾기")
	result_close.visible = run.solved and not _last_rank_round()
	result.show()

func _result_primary() -> void:
	if not run.solved:
		dismiss_overlay()
	else:
		_next()

func _sync_ui() -> void:
	var blocked := modal_open()
	shade.visible = blocked
	card.visible = active and not blocked
	app.catalog.input_locked = blocked or app.exam.modal_open() or app.training.menu.visible or app.training.explanation.visible or app.training.mode == "demo"
	if app.mode == "walk":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if blocked else Input.MOUSE_MODE_CAPTURED

func _build_ui(theme: Theme) -> void:
	add_child(marks)
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var root := Control.new()
	root.theme = theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = _box(root, Control.PRESET_BOTTOM_RIGHT, Vector2(-389, -120), Vector2(-20, -75))
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var content := _column(card)
	progress = _label(content, "", 15, 0, TaskWorkshopTheme.AMBER)
	symptoms = _label(content, "", 17, 330)
	current_time = _label(content, "", 13, 330)
	hint_button = _button(content, "단계별 힌트", _show_hints)
	var actions := _row(content)
	_button(actions, "동작 검사", judge)
	_button(actions, "같은 고장 다시", _retry)
	_button(actions, "저장하고 나오기", leave)
	card.hide()

	shade = ColorRect.new()
	shade.color = Color(0.05, 0.08, 0.12, .57)
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()
	menu = _box(root, Control.PRESET_CENTER, Vector2(-253, -171), Vector2(253, 171))
	content = _column(menu)
	_label(content, "1과제 고장 실습", 25)
	menu_note = _label(content, "", 15, 456, Color("#bed0dc"))
	resume_button = _button(content, "", resume)
	cases = OptionButton.new()
	cases.fit_to_longest_item = false
	content.add_child(cases)
	_button(content, "선택한 고장 학습", func() -> void: _request_start("study", cases.selected))
	var levels := _row(content)
	_button(levels, "입문 · 고장 1개", _request_start.bind("intro"))
	_button(levels, "도전 · 고장 2개", _request_start.bind("challenge"))
	_button(content, "무힌트 10연속", _request_start.bind("rank"))
	_button(content, "닫기", dismiss_overlay)
	menu.hide()

	confirm = _box(root, Control.PRESET_CENTER, Vector2(-238, -71), Vector2(238, 70))
	content = _column(confirm)
	confirm_text = _label(content, "", 17, 430)
	actions = _row(content)
	_button(actions, "시작", _accept)
	_button(actions, "취소", dismiss_overlay)
	confirm.hide()

	guide = _box(root, Control.PRESET_CENTER, Vector2(-330, -224), Vector2(330, 224))
	content = _column(guide)
	_label(content, "단계별 힌트", 23)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	guide_rows = _column(scroll)
	guide_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(content, "작업으로 돌아가기", dismiss_overlay)
	guide.hide()

	result = _box(root, Control.PRESET_CENTER, Vector2(-335, -221), Vector2(335, 221))
	content = _column(result)
	result_title = _label(content, "", 23)
	report = RichTextLabel.new()
	report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(report)
	actions = _row(content)
	result_main = _button(actions, "", _result_primary)
	result_close = _button(actions, "저장하고 나오기", leave)
	result.hide()

func _box(parent: Control, anchor: Control.LayoutPreset, start: Vector2, finish: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	panel.set_anchors_preset(anchor)
	panel.offset_left = start.x
	panel.offset_top = start.y
	panel.offset_right = finish.x
	panel.offset_bottom = finish.y
	return panel

func _column(parent: Control) -> VBoxContainer:
	var container := VBoxContainer.new()
	container.add_theme_constant_override("separation", 9)
	parent.add_child(container)
	return container

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _label(parent: Control, text: String, size: int, width := 0, color := TaskWorkshopTheme.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if width > 0:
		label.custom_minimum_size.x = width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button
