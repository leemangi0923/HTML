extends Node3D

const WORKBENCH := preload("res://scenes/workbench.tscn")
const ACCENT := Color("#ffbf69")
const ZONE_NAMES := {
	"all": "전체 작업실", "bench": "배선 책상", "floor": "준비 바닥",
	"top": "로봇 상판", "side": "장착 옆면",
}
const WALK_START := Vector3(-0.12, 0.04, 0.62)
const WALK_REACH := 2.10

var room := TaskWorkshopRoom.new()
var walk := TaskWorkshopPlayer.new()
var orbit := BenchInspectCamera.new()
var carry := TaskWorkshopCarry.new()
var bench: Node3D
var key_light: DirectionalLight3D
var drawing := TaskWiringDrawing.new()
var catalog := TaskDeviceInspection.new()
var catalog_return := "room"
var mode := "room"
var return_mode := "room"
var zone := "all"
var hide_cover := false
var status := ""
var hover_message := ""
var update_delay := 0.0
var view_label: Label
var room_status: Label
var walk_help: Label
var reticle: Label
var walk_button: Button
var cover_button: Button
var catalog_button: Button
var heading: PanelContainer
var controls: PanelContainer
var zone_buttons: Dictionary = {}

func _ready() -> void:
	_build_lighting()
	add_child(room)
	bench = WORKBENCH.instantiate()
	bench.position = TaskWorkshopRoom.BENCH_ORIGIN
	bench.embedded_in_workshop = true
	add_child(bench)
	catalog.position = Vector3(-1.71, 0.735, -1.45)
	add_child(catalog)
	carry.room = room
	add_child(carry)
	walk.position = WALK_START
	add_child(walk)
	walk.aim_at(TaskWorkshopRoom.BENCH_ORIGIN)
	orbit.near = 0.035
	orbit.far = 32
	orbit.fov = 44
	orbit.pan_min = Vector3(-2.50, 0.10, -1.95)
	orbit.pan_max = Vector3(2.50, 1.52, 1.95)
	orbit.zoom_limits = Vector2(0.62, 10.0)
	add_child(orbit)
	_build_interface()
	_open_zone("all")

func _build_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#263641")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d0e0ee")
	environment.ambient_light_energy = 0.61
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-62, -33, 0)
	key_light.light_color = Color("#ffedda")
	key_light.light_energy = 0.70
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.42
	key_light.shadow_normal_bias = 1.30
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(key_light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 129, 0)
	fill.light_color = Color("#c3def9")
	fill.light_energy = 0.24
	add_child(fill)

func _open_zone(id: String) -> void:
	zone = id
	if id == "bench":
		_set_mode("bench")
		return
	orbit.target = TaskWorkshopRoom.ZONES[id]
	match id:
		"all":
			orbit.yaw = -0.44
			orbit.pitch = 0.91
			orbit.distance = 9.85
		"floor":
			orbit.yaw = 0.0
			orbit.pitch = 1.36
			orbit.distance = 2.55
		"top":
			orbit.yaw = -0.37
			orbit.pitch = 1.06
			orbit.distance = 2.38
		"side":
			orbit.yaw = 0.035
			orbit.pitch = 0.14
			orbit.distance = 2.08
	orbit.update_transform()
	_set_mode("room")

func _set_mode(next: String) -> void:
	if next == "walk" and mode != "walk":
		return_mode = mode
		drawing.hide()
	mode = next
	walk.set_active(mode == "walk")
	bench.set_station_enabled(mode == "bench")
	bench.visible = mode != "catalog"
	catalog.set_active(mode == "catalog")
	if mode == "room":
		orbit.make_current()
	if mode == "walk":
		walk.camera.make_current()
	key_light.directional_shadow_max_distance = 2.4 if mode == "catalog" else (1.35 if mode == "bench" else 12.0)
	key_light.shadow_bias = 0.15 if mode in ["bench", "catalog"] else 0.42
	key_light.shadow_normal_bias = 0.70 if mode in ["bench", "catalog"] else 1.30
	hide_cover = false
	carry.ghost.hide()
	hover_message = ""
	status = ""
	_update_visible_geometry()
	_update_ui()

func _toggle_walk() -> void:
	_set_mode(return_mode if mode == "walk" else "walk")

func _toggle_catalog() -> void:
	if mode == "catalog":
		_set_mode(catalog_return)
		return
	if mode != "walk":
		catalog_return = mode
	elif return_mode != "catalog":
		catalog_return = return_mode
	drawing.hide()
	_set_mode("catalog")

func _toggle_drawing() -> void:
	if mode == "walk":
		_set_mode(return_mode)
	drawing.visible = not drawing.visible
	drawing.conducts = bench.state.conducts("TB.1.b", "R1.13")

func _toggle_cover() -> void:
	if mode in ["bench", "catalog"]:
		_open_zone("side")
	elif mode == "walk":
		_open_zone("side")
	hide_cover = not hide_cover
	_update_visible_geometry()
	_update_ui()

func _update_visible_geometry() -> void:
	room.cover.visible = not hide_cover
	var active_camera := get_viewport().get_camera_3d()
	if active_camera != null:
		var eye := active_camera.global_position
		room.wall_north.visible = eye.z > -2.12
		room.wall_east.visible = eye.x < 2.66

func _operate_carry() -> void:
	if mode in ["bench", "catalog"]:
		return
	var hit := _pointed_surface()
	if carry.held != null:
		var title: String = carry.held.get_meta("part_title")
		status = "%s 내려놓음" % title if carry.drop(hit) else "이 위치에는 내려놓을 수 없습니다."
	elif carry.pick(hit):
		status = "%s 이동 중" % carry.held.get_meta("part_title")
	else:
		status = "연습 철판이나 컨베이어를 가리키고 R을 누르세요."
	_update_ui()

func _enter_bench() -> void:
	var at := walk.global_position
	var desk := TaskWorkshopRoom.BENCH_ORIGIN
	var distance := Vector2(at.x - desk.x, at.z - desk.z).length()
	var facing := -walk.camera.global_basis.z
	var from_eyes := walk.camera.global_position.direction_to(desk)
	if distance <= 1.42 and facing.dot(from_eyes) >= 0.54:
		_open_zone("bench")
	else:
		status = "배선 책상 앞에서 작업판을 보고 E를 누르세요."
		_update_ui()

func _pointed_surface() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var pixel := get_viewport().get_mouse_position()
	if mode == "walk":
		pixel = get_viewport().get_visible_rect().size / 2.0
	return carry.ray_hit(camera, pixel, WALK_REACH if mode == "walk" else 18.0)

func _cancel() -> void:
	if drawing.visible:
		drawing.hide()
	elif carry.cancel():
		status = "재료를 들기 전 위치로 돌려놓았습니다."
		_update_ui()
	elif mode == "walk":
		_set_mode(return_mode)
	elif mode == "catalog":
		_toggle_catalog()
	elif mode == "room" and hide_cover:
		_toggle_cover()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB: _toggle_walk()
			KEY_0: _open_zone("all")
			KEY_6: _open_zone("bench")
			KEY_7: _open_zone("floor")
			KEY_8: _open_zone("top")
			KEY_9: _open_zone("side")
			KEY_V: _toggle_drawing()
			KEY_B: _toggle_catalog()
			KEY_G: _toggle_cover()
			KEY_R: _operate_carry()
			KEY_ESCAPE: _cancel()
			KEY_C:
				if mode == "walk" and not walk.toggle_crouch():
					status = "머리 위 여유 공간을 확보하세요."
					_update_ui()
			KEY_E:
				if mode == "walk":
					_enter_bench()
			KEY_Z:
				if mode not in ["bench", "catalog"]:
					if carry.cancel() or carry.undo_drop():
						status = "재료 이동을 되돌렸습니다."
						_update_ui()
	elif event is InputEventMouseMotion:
		if mode == "walk" and not event.relative.is_zero_approx():
			walk.turn(event.relative)
		elif mode == "room":
			if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
				orbit.orbit(event.relative)
			elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
				orbit.pan(event.relative)
			_update_visible_geometry()
	elif event is InputEventMouseButton and event.pressed and mode == "room":
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit.zoom(0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit.zoom(1.14)
		_update_visible_geometry()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and mode == "walk":
		_set_mode(return_mode)

func _physics_process(delta: float) -> void:
	update_delay += delta
	if update_delay < 0.085:
		return
	update_delay = 0.0
	if drawing.visible:
		drawing.conducts = bench.state.conducts("TB.1.b", "R1.13")
	if mode in ["bench", "catalog"]:
		return
	var hit := _pointed_surface()
	hover_message = ""
	if carry.held != null:
		hover_message = carry.show_destination(hit)
	elif not hit.is_empty() and hit.collider.has_meta("part_title"):
		hover_message = "%s · R로 집기" % hit.collider.get_meta("part_title")
	_update_ui()

func _build_interface() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 2
	add_child(canvas)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Arial"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 15
	ui.theme = theme
	canvas.add_child(ui)

	heading = _panel(ui, Control.PRESET_TOP_LEFT, Vector2(24, 20), Vector2(252, 82))
	var title := VBoxContainer.new()
	heading.add_child(title)
	_text(title, "산업용로봇  /  1과제", 13, ACCENT)
	view_label = _text(title, "", 25, Color("#edf3f8"))

	var toolbar := _panel(ui, Control.PRESET_TOP_RIGHT, Vector2(-455, 20), Vector2(431, 44))
	var tools := HBoxContainer.new()
	toolbar.add_child(tools)
	catalog_button = _button(tools, "기구 B", _toggle_catalog)
	_button(tools, "도면 V", _toggle_drawing)
	cover_button = _button(tools, "가림판 G", _toggle_cover)
	walk_button = _button(tools, "1인칭 Tab", _toggle_walk)

	var dock := _panel(ui, Control.PRESET_CENTER_BOTTOM, Vector2(-397, -62), Vector2(794, 46))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	dock.add_child(row)
	var shortcuts := ["0", "6", "7", "8", "9"]
	var index := 0
	for id in ZONE_NAMES:
		var button := _button(row, "%s  %s" % [ZONE_NAMES[id], shortcuts[index]], _open_zone.bind(id))
		button.toggle_mode = true
		zone_buttons[id] = button
		index += 1

	controls = _panel(ui, Control.PRESET_BOTTOM_LEFT, Vector2(24, -139), Vector2(585, 63))
	var instructions := VBoxContainer.new()
	controls.add_child(instructions)
	room_status = _text(instructions, "", 15, ACCENT)
	walk_help = _text(instructions, "", 13, Color("#c6d3de"))
	reticle = _text(ui, "+", 23, Color("#f5ead9"))
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.offset_left = -14
	reticle.offset_right = 14
	reticle.offset_top = -18
	reticle.offset_bottom = 18
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(drawing)
	drawing.position = Vector2(828, 75)
	drawing.hide()

func _update_ui() -> void:
	view_label.text = "1인칭 이동" if mode == "walk" else ZONE_NAMES[zone]
	heading.visible = mode not in ["bench", "catalog"]
	controls.visible = mode not in ["bench", "catalog"]
	catalog_button.text = "기구 닫기 B" if mode == "catalog" else "기구 B"
	reticle.visible = mode == "walk"
	walk_button.text = "정밀 보기 Tab" if mode == "walk" else "1인칭 Tab"
	cover_button.text = "가림판 복구 G" if hide_cover else "가림판 G"
	for id in zone_buttons:
		(zone_buttons[id] as Button).set_pressed_no_signal(id == zone and mode != "walk")
	if carry.held:
		room_status.text = "%s · %s" % [carry.held.get_meta("part_title"), hover_message if not hover_message.is_empty() else "들고 있음"]
	else:
		room_status.text = hover_message if not hover_message.is_empty() else status
		if room_status.text.is_empty():
			room_status.text = "작업 구역을 선택하거나 재료를 가리키세요."
	walk_help.text = ("WASD 이동 · C 앉기 · E 배선 책상 · R 집기/놓기 · Esc 취소" if mode == "walk" else
		"우클릭 회전 · 가운데 버튼 이동 · 휠 확대 · R 집기/놓기 · Z 되돌리기")

func _panel(parent: Control, anchor: Control.LayoutPreset, at: Vector2, size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.set_anchors_preset(anchor)
	panel.offset_left = at.x
	panel.offset_top = at.y
	panel.offset_right = at.x + size.x
	panel.offset_bottom = at.y + size.y
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#15212bf5")
	style.border_color = Color("#4d606f")
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	return panel

func _text(parent: Control, value: String, size: int, color: Color) -> Label:
	var text := Label.new()
	text.text = value
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("font_size", size)
	text.add_theme_color_override("font_color", color)
	parent.add_child(text)
	return text

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for kind in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color("#2a3b47"), "hover": Color("#3a5263"), "pressed": Color("#64513c")}[kind]
		style.set_corner_radius_all(5)
		style.set_content_margin_all(6)
		button.add_theme_stylebox_override(kind, style)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
