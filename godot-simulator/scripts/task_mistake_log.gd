class_name TaskMistakeLog
extends CanvasLayer

signal changed

const LIMIT := 200
const MAX_COUNT := 1000000
const CODES := ["gloves", "hmi_slot", "label", "socket", "guided_wire", "terminal_full", "external_terminal", "circuit"]

var app
var data := {"count": 0, "entries": [], "elapsed": 0.0}
var since := 0
var shade: ColorRect
var panel: PanelContainer
var title: Label
var notice: Label
var entries: VBoxContainer
var was_locked := false

func setup(workshop, theme: Theme) -> void:
	app = workshop
	layer = 8
	since = Time.get_ticks_msec()
	var root := Control.new()
	root.theme = theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade = ColorRect.new()
	shade.color = Color(0.05, 0.08, 0.12, .59)
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -325
	panel.offset_right = 325
	panel.offset_top = -258
	panel.offset_bottom = 258
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#f7f8f8")
	style.border_color = Color("#cdd4d8")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(15)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	title = _label(header, "", 23)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_button := Button.new()
	close_button.text = "닫기"
	close_button.pressed.connect(close)
	header.add_child(close_button)
	notice = _label(column, "", 14)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	entries = VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(entries)
	hide()

func elapsed() -> float:
	return data.elapsed + float(Time.get_ticks_msec() - since) / 1000.0

func store_clock() -> void:
	data.elapsed = snappedf(elapsed(), .001)
	since = Time.get_ticks_msec()

func snapshot() -> Dictionary:
	return data if data.count > 0 else {}

func restore(saved: Dictionary) -> void:
	data = {"count": 0, "entries": [], "elapsed": 0.0} if saved.is_empty() else saved.duplicate(true)
	since = Time.get_ticks_msec()
	changed.emit()

func record(code: String, text: String, section: String, seconds: float) -> void:
	data.count = mini(MAX_COUNT, int(data.count) + 1)
	data.entries.append({"code": code, "text": text.left(240), "section": section.left(80), "at": snappedf(seconds, .001)})
	if data.entries.size() > LIMIT:
		data.entries.pop_front()
	store_clock()
	changed.emit()

func open_history(saved: Dictionary, unsafe_drill := false) -> void:
	if visible:
		return
	was_locked = app.catalog.input_locked
	app.catalog.input_locked = true
	app.bench.set_process_unhandled_input(false)
	if app.mode == "walk":
		app.walk.set_active(false)
	var rows: Array = saved.get("entries", [])
	var count: int = int(saved.get("count", 0))
	title.text = "실수 기록 · %d회" % count
	notice.text = ""
	if count > rows.size():
		notice.text = "최근 %d건을 표시합니다. 이전 %d건은 횟수에 포함됩니다." % [rows.size(), count - rows.size()]
	if unsafe_drill or rows.any(func(row: Dictionary) -> bool: return row.code == "gloves"):
		if not notice.text.is_empty():
			notice.text += "\n"
		notice.text += "장갑 없이 드릴 사용 · 시험 시간점수 제외 조건"
	notice.visible = not notice.text.is_empty()
	for child in entries.get_children():
		entries.remove_child(child)
		child.queue_free()
	if rows.is_empty():
		_label(entries, "저장된 상세 기록이 없습니다." if unsafe_drill else "아직 기록된 실수가 없습니다.", 16)
	for item: Dictionary in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		entries.add_child(line)
		var stamp := _label(line, TaskExamSession.format_time(item.at), 15)
		stamp.custom_minimum_size.x = 80
		var text := _label(line, "%s · %s" % [item.section, item.text], 15)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entries.add_child(HSeparator.new())
	show()

func close() -> void:
	if not visible:
		return
	hide()
	app.catalog.input_locked = was_locked
	app.bench.set_process_unhandled_input(true)
	if app.mode == "walk" and not app.exam.modal_open() and not app.fault.modal_open():
		app.walk.set_active(true)

static func valid_state(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	if saved.is_empty():
		return true
	var rows: Variant = saved.get("entries")
	var count: Variant = saved.get("count")
	if not rows is Array or rows.size() > LIMIT or not _time(count, MAX_COUNT) or int(count) != count or count < rows.size():
		return false
	if not _time(saved.get("elapsed")):
		return false
	for row in rows:
		if not row is Dictionary or row.get("code") not in CODES or not _time(row.get("at")):
			return false
		if not _text_ok(row.get("section"), 80) or not _text_ok(row.get("text"), 240):
			return false
	return true

static func _time(value: Variant, high := 1000000000.0) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value <= high

static func _text_ok(value: Variant, length: int) -> bool:
	return value is String and not value.is_empty() and value.length() <= length

static func _label(parent: Control, value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label
