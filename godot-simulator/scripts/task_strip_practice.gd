class_name TaskStripPractice
extends CanvasLayer

const TAB_NAMES := ["선 따기", "기기 내 기록", "온라인 순위"]
const RANK_NAMES := ["선 따기", "시험", "고장 10연속"]

var app
var records: TaskLocalRecords
var online: TaskOnlineRecords
var shade: ColorRect
var panel: PanelContainer
var content: VBoxContainer
var tabs: OptionButton
var clock: Label
var compare_type := 0

func setup(workshop, store: TaskLocalRecords, sharing: TaskOnlineRecords, theme: Theme) -> void:
	app = workshop
	records = store
	online = sharing
	online.changed.connect(func() -> void:
		if opened() and tabs.selected == 2:
			_render())
	layer = 7
	var root := Control.new()
	root.theme = theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade = ColorRect.new()
	shade.color = Color(0.05, 0.08, 0.12, .57)
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -382
	panel.offset_right = 382
	panel.offset_top = -310
	panel.offset_bottom = 310
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("#f7f8f8")
	skin.border_color = Color("#cdd4d8")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(9)
	skin.set_content_margin_all(15)
	panel.add_theme_stylebox_override("panel", skin)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 9)
	panel.add_child(frame)
	var header := HBoxContainer.new()
	frame.add_child(header)
	var title := _label(header, "선 따기 실습과 기록", 25)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs = OptionButton.new()
	header.add_child(tabs)
	for name in TAB_NAMES:
		tabs.add_item(name)
	tabs.item_selected.connect(func(index: int) -> void:
		_render()
		if index == 2:
			online.load_board(_rank_mode()))
	_button(header, "닫기", close)
	frame.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	panel.hide()
	shade.hide()

func opened() -> bool:
	return panel.visible

func toggle() -> void:
	if opened():
		close()
		return
	if app.exam.active or app.exam.modal_open() or app.fault.active or app.fault.modal_open() or app.training.active():
		app._equipment_notice("진행 중인 시험이나 실습을 마친 뒤 선 따기 기록을 여세요.")
		return
	app.training.dismiss_overlay()
	shade.show()
	panel.show()
	app.catalog.input_locked = true
	app.bench.set_process_unhandled_input(false)
	if app.mode == "walk":
		app.walk.set_active(false)
	_render()
	if tabs.selected == 2:
		online.load_board(_rank_mode())

func close() -> void:
	panel.hide()
	shade.hide()
	app.catalog.input_locked = false
	app.bench.set_process_unhandled_input(true)
	if app.mode == "walk":
		app.walk.set_active(true)

func _process(_delta: float) -> void:
	if not opened() or not is_instance_valid(clock) or records.data.running.is_empty():
		return
	clock.text = TaskExamSession.format_time(floorf(maxf(0.0, Time.get_unix_time_from_system() - records.data.running.since)))

func _render() -> void:
	clock = null
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	match tabs.selected:
		0: _render_strip()
		1: _render_ranks(false)
		2: _render_ranks(true)
	if not records.error.is_empty():
		_label(content, records.error, 14)

func _render_strip() -> void:
	_label(content, "실제 전선 20가닥을 자르고, 피복을 벗긴 뒤 페룰 단자를 압착하세요.", 16)
	var running: Dictionary = records.data.running
	var pending: Dictionary = records.data.pending
	if not pending.is_empty():
		_label(content, "%s · %s · 한 가닥씩 점검하고 불량 항목의 개수를 입력하세요." % [pending.profile, TaskExamSession.format_time(pending.time)], 16)
		for key: String in TaskLocalRecords.DEFECTS:
			var row := HBoxContainer.new()
			content.add_child(row)
			var label := _label(row, TaskLocalRecords.DEFECTS[key], 15)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var lower := _button(row, "−", _defect.bind(key, -1))
			lower.disabled = pending.bad[key] == 0
			var value := _label(row, "%d" % int(pending.bad[key]), 16)
			value.custom_minimum_size.x = 34
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var higher := _button(row, "+", _defect.bind(key, 1))
			higher.disabled = pending.bad[key] >= TaskLocalRecords.WIRE_COUNT
		var buttons := HBoxContainer.new()
		content.add_child(buttons)
		_button(buttons, "기록 저장", _save_strip)
		_button(buttons, "이번 결과 버리기", _discard)
	elif not running.is_empty():
		_label(content, "%s · 20가닥 작업 중" % running.profile, 16)
		clock = _label(content, "", 31)
		_process(0.0)
		var buttons := HBoxContainer.new()
		content.add_child(buttons)
		_button(buttons, "20가닥 완료", _stop)
		_button(buttons, "측정 취소", _discard)
	else:
		_label(content, "%s 이름으로 기록합니다." % records.data.profile, 15)
		_button(content, "20가닥 측정 시작", _start)
	content.add_child(HSeparator.new())
	var rows := records.all_for("strip")
	var avg := records.strip_average()
	if rows.is_empty():
		_label(content, "저장한 선 따기 기록이 없습니다.", 15)
		return
	var recent := records.recent_strips()
	var best: float = rows.map(func(row: Dictionary) -> float: return row.time).min()
	var bad: int = recent.reduce(func(sum: int, row: Dictionary) -> int: return sum + TaskLocalRecords.defects(row), 0)
	_label(content, "%d세트 · 최근 %d세트 평균 %s · 가닥당 %.1f초" % [
		rows.size(), recent.size(), TaskExamSession.format_time(avg), avg / TaskLocalRecords.WIRE_COUNT], 17)
	_label(content, "최고 시간 %s · 120가닥 예상 %s · 최근 불량 항목 %d건" % [
		TaskExamSession.format_time(best), TaskExamSession.format_time(avg * TaskLocalRecords.SET_COUNT), bad], 15)
	for i in range(recent.size() - 1, -1, -1):
		var row: Dictionary = recent[i]
		_label(content, "%s   %s   불량 %d건" % [row.profile, TaskExamSession.format_time(row.time), TaskLocalRecords.defects(row)], 14)

func _rank_mode() -> String:
	return TaskLocalRecords.GROUPS[compare_type]

func _render_ranks(shared: bool) -> void:
	if not shared:
		var profile := HBoxContainer.new()
		content.add_child(profile)
		_label(profile, "닉네임", 15)
		var edit := LineEdit.new()
		edit.text = records.data.profile
		edit.max_length = 16
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		profile.add_child(edit)
		_button(profile, "저장", func() -> void:
			records.set_profile(edit.text)
			_render())
	var filters := OptionButton.new()
	content.add_child(filters)
	for name in RANK_NAMES:
		filters.add_item(name)
	filters.select(compare_type)
	filters.item_selected.connect(func(index: int) -> void:
		compare_type = index
		_render()
		if shared:
			online.load_board(_rank_mode()))
	var type := _rank_mode()
	var rules := ["불량 항목이 적은 순 · 동률은 빠른 순", "점수가 높은 순 · 동점은 빠른 순", "10개 모두 해결한 총시간이 빠른 순"]
	_label(content, rules[compare_type] + (" · 익명 사용자별 최고 성적" if shared else " · 닉네임별 최고 성적"), 14)
	if not shared:
		_rank_table(type, records.best_for(type), false)
		return
	_label(content, "동의하면 이후 기록의 닉네임·점수·불량 개수·시간·등록일이 공개됩니다. 익명 식별 번호로 기기를 구분합니다.", 15).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	content.add_child(actions)
	_button(actions, "온라인 사용 끄기" if online.data.enabled else "동의하고 온라인 사용", func() -> void:
		if online.set_enabled(not online.data.enabled) and online.data.enabled:
			online.load_board(_rank_mode(), true))
	var status := online.message
	if not online.data.pending.is_empty():
		status += " · 등록 대기 %d개" % online.data.pending.size()
	if not status.is_empty():
		_label(content, status, 14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not online.data.enabled:
		return
	_button(actions, "새로고침·다시 보내기", func() -> void:
		online.load_board(_rank_mode(), true)
		online.sync())
	var best: Array = records.best_for(type)
	var publish := _button(actions, "이 기기 최고 기록 등록", func() -> void:
		if online.enqueue(best[0]):
			online.sync())
	publish.disabled = best.is_empty()
	if online.loading.has(type):
		_label(content, "순위표를 불러오는 중…", 15)
	if online.boards.has(type):
		_rank_table(type, online.boards[type].rows, true)

func _rank_table(type: String, rows: Array, shared: bool) -> void:
	if rows.is_empty():
		_label(content, "아직 기록이 없습니다.", 16)
		return
	var table := Tree.new()
	table.columns = 5
	table.column_titles_visible = true
	table.hide_root = true
	table.custom_minimum_size.y = 350
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(table)
	var headers := ["순위", "닉네임", "점수 / 불량", "시간", "기록일"]
	for i in range(headers.size()):
		table.set_column_title(i, headers[i])
	table.set_column_expand_ratio(1, 2)
	var root := table.create_item()
	var place := 1
	for i in range(mini(rows.size(), 100)):
		var record: Dictionary = rows[i]
		if shared:
			place = int(record.place)
		elif i > 0 and TaskLocalRecords.compare(type, record, rows[i - 1]) != 0.0:
			place = i + 1
		var item := table.create_item(root)
		item.set_text(0, str(place))
		item.set_text(1, "%s #%s" % [record.name, record.tag] if shared else record.profile)
		var metric := "—"
		if type == "exam":
			metric = "%s / 30" % TaskExamScore.format_points(record.score)
		elif type == "strip":
			metric = "%d건" % (int(record.bad) if shared else TaskLocalRecords.defects(record))
		item.set_text(2, metric)
		item.set_text(3, TaskExamSession.format_time(float(record.t) / 1000.0 if shared else record.time))
		item.set_text(4, record.at.substr(0, 10) if shared else Time.get_date_string_from_unix_time(int(record.at)))

func _start() -> void:
	records.start_strip(Time.get_unix_time_from_system())
	_render()

func _stop() -> void:
	records.stop_strip(Time.get_unix_time_from_system())
	_render()

func _defect(key: String, amount: int) -> void:
	records.change_defect(key, amount)
	_render()

func _save_strip() -> void:
	records.keep_strip()
	_render()

func _discard() -> void:
	records.discard_strip()
	_render()

func _label(parent: Control, value: String, points: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", points)
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
