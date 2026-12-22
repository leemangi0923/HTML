class_name TaskWiringDrawing
extends PanelContainer

var chart := WiringChart.new()
var header: Label
var active_drag := false
var drag_origin := Vector2.ZERO
var conducts := false:
	set(value):
		conducts = value
		chart.conducts = value
		chart.queue_redraw()

func _ready() -> void:
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("#17232e")
	skin.border_color = Color("#52687a")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(9)
	skin.set_content_margin_all(12)
	add_theme_stylebox_override("panel", skin)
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
	_button(top, "닫기", hide)
	chart.custom_minimum_size = Vector2(408, 222)
	content.add_child(chart)
	var guide := Label.new()
	guide.text = "제목 끌기 · 휠 확대 · 도면 끌기"
	guide.modulate = Color("#abbcc9")
	guide.add_theme_font_size_override("font_size", 13)
	content.add_child(guide)

func _button(parent: Control, text: String, action: Callable) -> void:
	var control := Button.new()
	control.text = text
	control.focus_mode = Control.FOCUS_NONE
	control.custom_minimum_size.x = 29
	control.pressed.connect(action)
	parent.add_child(control)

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
