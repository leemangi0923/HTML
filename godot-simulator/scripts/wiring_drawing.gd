class_name TaskWiringDrawing
extends PanelContainer

var chart := WiringChart.new()
const SHEETS := [
	preload("res://assets/circuits/power.png"),
	preload("res://assets/circuits/automatic.png"),
	preload("res://assets/circuits/manual.png"),
]

var header: Label
var body: VBoxContainer
var size_button: Button
var fold_button: Button
var sheet_tabs: HBoxContainer
var sheet_buttons: Array[Button] = []
var sheet_index := 0
var active_drag := false
var compact := true
var drag_origin := Vector2.ZERO
var conducts := false:
	set(value):
		conducts = value
		chart.conducts = value
		chart.queue_redraw()

func _ready() -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	add_child(content)
	var top := HBoxContainer.new()
	content.add_child(top)
	header = Label.new()
	header.text = "1과제 · 배선 연습 도면"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header.gui_input.connect(_drag_window)
	top.add_child(header)
	_button(top, "−", chart.zoom_by.bind(0.8))
	_button(top, "+", chart.zoom_by.bind(1.25))
	_button(top, "맞춤", chart.reset_view)
	size_button = _button(top, "크게", func() -> void: set_compact(not compact))
	fold_button = _button(top, "접기", _toggle_body)
	_button(top, "닫기", hide)
	body = VBoxContainer.new()
	content.add_child(body)
	sheet_tabs = HBoxContainer.new()
	body.add_child(sheet_tabs)
	var choices := ButtonGroup.new()
	var labels := ["교류 전원", "자동(A)", "수동(M)·컨베이어"]
	for i in range(labels.size()):
		var tab := _button(sheet_tabs, labels[i], select_sheet.bind(i))
		tab.toggle_mode = true
		tab.button_group = choices
		sheet_buttons.append(tab)
	sheet_tabs.hide()
	chart.custom_minimum_size = Vector2(408, 222)
	body.add_child(chart)
	var guide := Label.new()
	guide.text = "제목 끌기 · 휠 확대 · 도면 끌기"
	guide.modulate = TaskWorkshopTheme.MUTED
	guide.add_theme_font_size_override("font_size", 13)
	body.add_child(guide)
	_resize_chart()

func set_reference(enabled: bool) -> void:
	if enabled == sheet_tabs.visible:
		return
	sheet_tabs.visible = enabled
	header.text = "1과제 회로도" if enabled else "1과제 · 배선 연습 도면"
	_resize_chart()
	if enabled:
		select_sheet(sheet_index)
	else:
		chart.sheet = null
		chart.reset_view()
	reset_size()
	global_position = global_position.clamp(Vector2.ZERO, (get_viewport_rect().size - size).max(Vector2.ZERO))

func set_compact(enabled: bool) -> void:
	if compact == enabled:
		return
	compact = enabled
	size_button.text = "크게" if compact else "작게"
	_resize_chart()
	reset_size()
	_clamp_position.call_deferred()

func _toggle_body() -> void:
	body.visible = not body.visible
	fold_button.text = "접기" if body.visible else "펴기"
	reset_size()
	_clamp_position.call_deferred()

func dock_right() -> void:
	position = Vector2(get_viewport_rect().size.x - size.x - 12, TaskWorkshopTheme.BODY_TOP)
	_clamp_position()

func _clamp_position() -> void:
	position = position.clamp(Vector2.ZERO, (get_viewport_rect().size - size).max(Vector2.ZERO))

func _resize_chart() -> void:
	if not sheet_tabs.visible:
		chart.custom_minimum_size = Vector2(300, 175) if compact else Vector2(408, 222)
	else:
		chart.custom_minimum_size = Vector2(302, 232) if compact else Vector2(510, 315)

func select_sheet(index: int) -> void:
	if sheet_index == index and chart.sheet == SHEETS[index]:
		return
	sheet_buttons[sheet_index].set_pressed_no_signal(false)
	sheet_index = index
	sheet_buttons[index].set_pressed_no_signal(true)
	chart.sheet = SHEETS[index]
	chart.reset_view()

func set_marks(sheet: int, marks: Array, color := Color("#d62636")) -> void:
	chart.mark_sheet = SHEETS[sheet] if sheet >= 0 else null
	chart.marks = marks
	chart.mark_color = color
	chart.queue_redraw()

func _button(parent: Control, text: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = text
	control.focus_mode = Control.FOCUS_NONE
	control.custom_minimum_size.x = 29
	control.pressed.connect(action)
	parent.add_child(control)
	return control

func _drag_window(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		active_drag = event.pressed
		drag_origin = header.get_global_mouse_position() - global_position
		header.accept_event()
	elif event is InputEventMouseMotion and active_drag:
		var limits := (get_viewport().get_visible_rect().size - size).max(Vector2.ZERO)
		global_position = (header.get_global_mouse_position() - drag_origin).clamp(Vector2.ZERO, limits)
		header.accept_event()

class WiringChart extends Control:
	var scale_factor := 1.0
	var pan := Vector2.ZERO
	var dragging := false
	var conducts := false
	var sheet: Texture2D
	var mark_sheet: Texture2D
	var marks: Array = []
	var mark_color := Color("#d62636")

	func _ready() -> void:
		clip_contents = true
		mouse_default_cursor_shape = Control.CURSOR_MOVE

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					if event.pressed:
						zoom_by(1.15)
				MOUSE_BUTTON_WHEEL_DOWN:
					if event.pressed:
						zoom_by(0.87)
				MOUSE_BUTTON_LEFT:
					dragging = event.pressed
				_:
					return
			accept_event()
		elif event is InputEventMouseMotion and dragging:
			pan = (pan + event.relative).clamp(-size, size)
			queue_redraw()
			accept_event()

	func zoom_by(factor: float) -> void:
		scale_factor = clampf(scale_factor * factor, 0.65, 2.8)
		queue_redraw()

	func reset_view() -> void:
		scale_factor = 1.0
		pan = Vector2.ZERO
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0f1821"))
		if sheet != null:
			var source := sheet.get_size()
			var fit := minf(size.x / source.x, size.y / source.y)
			var extent := source * fit * scale_factor
			var origin := (size - extent) / 2.0 + pan
			draw_texture_rect(sheet, Rect2(origin, extent), false)
			if sheet == mark_sheet:
				for segment: Variant in marks:
					_draw_mark(segment, origin, fit * scale_factor)
			return
		for x in range(0, int(size.x), 17):
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#1a2834"))
		for y in range(0, int(size.y), 17):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color("#1a2834"))
		var pen := Color("#b7cadb")
		var cable_ink := Color("#70e6ac") if conducts else Color("#e7b86e")
		draw_set_transform(size / 2.0 + pan, 0.0, Vector2.ONE * scale_factor)
		draw_rect(Rect2(-173, -51, 111, 118), Color("#243543"))
		draw_rect(Rect2(77, -51, 92, 65), Color("#243543"))
		draw_string(get_theme_default_font(), Vector2(-155, -26), "TB · 1", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pen)
		draw_string(get_theme_default_font(), Vector2(99, -26), "R1", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pen)
		draw_polyline(PackedVector2Array([Vector2(-68, -4), Vector2(82, -4)]), cable_ink, 3.0, true)
		draw_line(Vector2(-68, -4), Vector2(-68, 37), pen, 2.0, true)
		for pin in [Vector2(-68, -4), Vector2(-68, 37), Vector2(82, -4)]:
			draw_circle(pin, 5.5, cable_ink if pin.y < 0 else pen)
		draw_string(get_theme_default_font(), Vector2(-152, 13), "TB.1.t", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pen)
		draw_string(get_theme_default_font(), Vector2(-152, 45), "TB.1.b", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pen)
		draw_string(get_theme_default_font(), Vector2(95, 5), "R1.13", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pen)

	func _draw_mark(mark: Variant, origin: Vector2, scale: float) -> void:
		if mark is Dictionary:
			draw_arc(origin + Vector2(mark.c[0], mark.c[1]) * scale, mark.r * scale, 0, TAU, 36, mark_color, 3.0, true)
		elif mark is Array and not mark.is_empty():
			if mark[0][0] is Array:
				for branch: Array in mark:
					_draw_mark(branch, origin, scale)
			else:
				var points := PackedVector2Array()
				for point: Array in mark:
					points.append(origin + Vector2(point[0], point[1]) * scale)
				if points.size() > 1:
					draw_polyline(points, mark_color, 3.0, true)
