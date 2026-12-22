extends Node3D

const BENCH := preload("res://assets/bench.glb")
const PANEL := preload("res://assets/panel.glb")
const TB := preload("res://assets/terminal_block.glb")
const RELAY := preload("res://assets/relay.glb")
const WOOD := preload("res://assets/wood.gdshader")
const SCALE_MM := 0.001
const ACCENT := Color("#ffbf69")
const GREEN := Color("#85dfae")

var embedded_in_workshop := false
var station_enabled := true
var overlay := CanvasLayer.new()

var state := BenchWireState.new()
var storage := BenchWorkspaceSave.new()
var history: Array[Dictionary] = []
var plate := Node3D.new()
var camera := BenchInspectCamera.new()
var cable := BenchCableView.new()
var ports: Dictionary = {}
var selected := ""
var grabbing := false
var drag_bend := BenchWireState.DEFAULT_BEND
var wire_lift := 0.0
var status := "TB.1.t 또는 R1.13의 나사를 선택하세요."
var readout: Label
var tip: Label
var task: Label
var performance: Label
var insert_button: Button
var screw_button: Button
var remove_button: Button
var elapsed_since_readout := 0.0
var frames_since_readout := 0

func _ready() -> void:
	if not embedded_in_workshop:
		_build_lighting()
	_build_workbench()
	_build_interface()
	camera.fov = 38.0
	camera.near = 0.008
	camera.far = 3.0
	add_child(camera)
	camera.current = not embedded_in_workshop
	camera.preset("orbit")
	set_station_enabled(not embedded_in_workshop)
	if "--fresh" not in OS.get_cmdline_user_args():
		_load_workspace(false)
	_refresh()

func _build_lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#273640")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c3dbf3")
	environment.ambient_light_energy = 0.61
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#bacde6")
	sky_mat.sky_horizon_color = Color("#e0e7f3")
	sky_mat.ground_horizon_color = Color("#a1a7ad")
	sky_mat.ground_bottom_color = Color("#657078")
	sky.sky_material = sky_mat
	environment.sky = sky
	world.environment = environment
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-56, -31, 0)
	key.light_color = Color("#fff1db")
	key.light_energy = 0.78
	key.shadow_enabled = true
	key.shadow_bias = 0.15
	key.shadow_normal_bias = 0.70
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 0.83
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-31, 126, 0)
	fill.light_color = Color("#bcd5ff")
	fill.light_energy = 0.28
	add_child(fill)

func _build_workbench() -> void:
	var desk := BENCH.instantiate()
	add_child(desk)
	var wood := desk.find_child("Wood", true, false) as MeshInstance3D
	if wood:
		var wood_material := ShaderMaterial.new()
		wood_material.shader = WOOD
		wood.material_override = wood_material
	if not embedded_in_workshop:
		var floor_mesh := MeshInstance3D.new()
		var floor_box := BoxMesh.new()
		floor_box.size = Vector3(8, 0.02, 8)
		floor_mesh.mesh = floor_box
		floor_mesh.position.y = -0.222
		floor_mesh.material_override = _material(Color("#56616b"), 0.86)
		add_child(floor_mesh)
	plate.name = "PanelSpace"
	add_child(plate)
	plate.add_child(PANEL.instantiate())
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bench.json"))
	plate.add_child(TB.instantiate()) # TB mesh already contains its modeled origin.
	var tb_origin := _origin(layout.terminal_block_origin)
	_place_terminals("TB", tb_origin, layout.terminal_block)
	for i in range(6):
		_plate_text(str(i + 1), tb_origin + Vector3(0.0063 + i * 0.0086, 0.01331, 0.021), 0.0039, Color("#15212a"))
	_plate_text("TB", tb_origin + Vector3(-0.011, 0.002, 0.022), 0.0060, Color("#273240"))
	for i in range(layout.relay_origins.size()):
		var origin := _origin(layout.relay_origins[i])
		var relay_id := "R%d" % (i + 1)
		var relay := RELAY.instantiate() as Node3D
		plate.add_child(relay)
		relay.position = origin
		_place_terminals(relay_id, origin, layout.relay)
		_plate_text(relay_id, origin + Vector3(0.0155, 0.03251, 0.0497), 0.0050, Color("#17242d"))
	_plate_text("TASK 01", Vector3(-0.079, 0.00012, -0.086), 0.006, Color("#29343f"))
	plate.add_child(cable)
	cable.material_override = _material(Color("#df9b32"), 0.46)

func _place_terminals(group: String, origin: Vector3, definitions: Array) -> void:
	for row in definitions:
		var id := "%s.%s" % [group, row.key]
		var screw := origin + Vector3(row.x, row.screw_y, row.z) * SCALE_MM
		var entry := origin + Vector3(row.x, row.entry_y, row.z + row.sign * row.entry_offset) * SCALE_MM
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.00215
		torus.outer_radius = 0.00256
		torus.rings = 20
		torus.ring_segments = 6
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = screw + Vector3(0, 0.00032, 0)
		ring.material_override = _material(ACCENT, 0.55)
		ring.visible = false
		plate.add_child(ring)
		ports[id] = {"screw": screw, "entry": entry, "ring": ring}
		if group != "TB":
			var offset := -0.00315 if int(row.key) in [1, 2, 3, 4, 9, 10, 11, 12] else 0.00295
			_plate_text(row.key, screw + Vector3(0, 0.00043, offset), 0.0022, Color("#ecf0f3"))

func _origin(coords: Array) -> Vector3:
	return Vector3(coords[0], 0, coords[1]) * SCALE_MM

func _plate_text(value: String, at: Vector3, width: float, color: Color) -> void:
	var label := Label3D.new()
	label.font = ThemeDB.fallback_font
	label.text = value
	label.font_size = 48
	label.pixel_size = width / 48.0
	label.outline_size = 0
	label.modulate = color
	label.rotation_degrees.x = -90
	label.position = at
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	plate.add_child(label)

static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat

func _mouse_on_plate(pixel: Vector2) -> Variant:
	var origin := plate.to_local(camera.project_ray_origin(pixel))
	var ray := plate.global_basis.inverse() * camera.project_ray_normal(pixel)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, ray)

func pick_terminal(pixel: Vector2) -> String:
	var winner := ""
	var best := 14.0
	for id: String in ports:
		var point := plate.to_global(ports[id].screw)
		if camera.is_position_behind(point) or _relay_blocks(point):
			continue
		var gap := camera.unproject_position(point).distance_to(pixel)
		if gap < best:
			best = gap
			winner = id
	return winner

func _relay_blocks(point: Vector3) -> bool:
	var eye := plate.to_local(camera.global_position)
	var end := plate.to_local(point)
	for x in [0.020, 0.056]:
		var housing := AABB(Vector3(x + 0.0025, 0.012, -0.037), Vector3(0.026, 0.020, 0.039))
		if housing.intersects_segment(eye, end) != null:
			return true
	return false

func set_station_enabled(enabled: bool) -> void:
	station_enabled = enabled
	overlay.visible = enabled
	if enabled:
		camera.make_current()
	elif grabbing:
		_cancel_grab()

func _unhandled_input(event: InputEvent) -> void:
	if not station_enabled:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				camera.zoom(0.87)
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.zoom(1.15)
			MOUSE_BUTTON_LEFT:
				if event.shift_pressed:
					_start_grab(event.position)
				else:
					_select(pick_terminal(event.position))
	elif event is InputEventMouseMotion:
		if grabbing:
			var point: Variant = _mouse_on_plate(event.position)
			if point != null:
				drag_bend = Vector2(point.x, point.z).clamp(BenchWireState.BEND_MIN, BenchWireState.BEND_MAX)
				_draw_wire()
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			camera.orbit(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			camera.pan(event.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: camera.preset("orbit")
			KEY_2: camera.preset("top")
			KEY_3: camera.preset("front")
			KEY_4: _focus("TB.1.t")
			KEY_5: _focus("R1.13")
			KEY_E: _apply_action("insert")
			KEY_F: _apply_action("screw")
			KEY_X: _apply_action("remove")
			KEY_Z: _undo()
			KEY_S: _save_workspace()
			KEY_L: _load_workspace()
			KEY_ESCAPE: _cancel_grab()

func _input(event: InputEvent) -> void:
	if grabbing and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_grab()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and grabbing:
		_cancel_grab()

func _select(id: String) -> void:
	selected = id
	status = "선택할 단자의 나사를 누르세요." if id.is_empty() else "%s 선택" % id
	_refresh()

func _focus(id: String) -> void:
	_select(id)
	camera.preset("focus", to_local(plate.to_global(ports[id].screw)))

func _apply_action(action: String) -> void:
	if grabbing:
		return
	var before := state.snapshot()
	var changed := false
	match action:
		"insert":
			changed = state.insert(selected)
		"screw":
			changed = state.toggle_screw(selected)
			if changed:
				_show_driver(selected)
		"remove":
			changed = state.remove(selected)
	if changed:
		_remember(before)
		status = "%s · %s" % [selected, _terminal_status(selected)]
	else:
		status = "TB.1.t와 R1.13만 배선할 수 있습니다. 전선을 빼기 전에 나사를 푸세요."
	_refresh()

func _terminal_status(id: String) -> String:
	if id in state.tightened:
		return "조임 완료"
	if id in state.inserted:
		return "삽입 · 미조임"
	return "비어 있음"

func _remember(before: Dictionary) -> void:
	history.append(before)
	if history.size() > 32:
		history.pop_front()

func _start_grab(pixel: Vector2) -> void:
	if state.inserted.size() != 2 or cable.points.size() < 5:
		return
	var on_wire := false
	for i in range(2, cable.points.size() - 2):
		var a := camera.unproject_position(plate.to_global(cable.points[i - 1]))
		var b := camera.unproject_position(plate.to_global(cable.points[i]))
		if Geometry2D.get_closest_point_to_segment(pixel, a, b).distance_to(pixel) <= 13.0:
			on_wire = true
			break
	if not on_wire:
		return
	grabbing = true
	drag_bend = state.bend
	wire_lift = 0.016
	status = "잡은 전선을 옮기세요. Esc로 취소합니다."
	_draw_wire()
	_refresh_hud()

func _finish_grab() -> void:
	grabbing = false
	if drag_bend != state.bend:
		_remember(state.snapshot())
		state.bend = drag_bend
	status = "전선 경로를 정리했습니다."
	_refresh_hud()

func _cancel_grab() -> void:
	if not grabbing:
		return
	grabbing = false
	wire_lift = 0.0
	status = "전선의 이동을 취소했습니다."
	_refresh()

func _undo() -> void:
	if grabbing:
		_cancel_grab()
	elif not history.is_empty():
		state.restore(history.pop_back())
		wire_lift = 0.0
		status = "이전 작업을 복원했습니다."
		_refresh()

func _draw_wire() -> void:
	var bend := drag_bend if grabbing else state.bend
	cable.rebuild(state, ports, Vector3(bend.x, cable.SETTLED_HEIGHT + wire_lift, bend.y))

func _refresh() -> void:
	for id: String in ports:
		var ring: MeshInstance3D = ports[id].ring
		ring.visible = id == selected or id in state.tightened
		(ring.material_override as StandardMaterial3D).albedo_color = GREEN if id in state.tightened else ACCENT
	_draw_wire()
	_refresh_hud()

func _save_workspace() -> void:
	if grabbing:
		return
	var result := storage.save(state)
	status = "작업을 저장했습니다." if result == OK else "저장 실패 · 기존 파일을 보존했습니다. (%s)" % error_string(result)
	_refresh_hud()

func _load_workspace(show_missing := true) -> void:
	if grabbing:
		return
	var result := storage.load_into(state)
	if result == OK:
		history.clear()
		wire_lift = 0.0
		status = "저장한 작업을 불러왔습니다."
	elif result == ERR_FILE_NOT_FOUND:
		if show_missing:
			status = "저장한 작업이 없습니다."
	else:
		status = "저장 파일을 읽을 수 없습니다. 원본 파일은 보존됩니다."
	_refresh()

func _show_driver(id: String) -> void:
	# Brief tool-axis marker over the selected screw without obscuring nearby heads.
	var driver_tip := MeshInstance3D.new()
	var blade := BoxMesh.new()
	blade.size = Vector3(0.0027, 0.015, 0.00058)
	driver_tip.mesh = blade
	driver_tip.material_override = _material(Color("#b9c4cb"), 0.23)
	driver_tip.position = ports[id].screw + Vector3(0, 0.007, 0)
	plate.add_child(driver_tip)
	var tween := create_tween()
	tween.tween_property(driver_tip, "rotation:y", PI, 0.18)
	tween.tween_property(driver_tip, "position:y", driver_tip.position.y + 0.021, 0.21)
	tween.tween_callback(driver_tip.queue_free)

func _process(delta: float) -> void:
	if not grabbing and wire_lift > 0.0:
		wire_lift = move_toward(wire_lift, 0.0, delta * 0.09)
		_draw_wire()
	elapsed_since_readout += delta
	frames_since_readout += 1
	if elapsed_since_readout >= 0.6:
		var measurement := elapsed_since_readout / frames_since_readout
		performance.text = "%3.0f FPS   /   %4.1f ms" % [1.0 / measurement, 1000.0 * measurement]
		elapsed_since_readout = 0.0
		frames_since_readout = 0

func _build_interface() -> void:
	add_child(overlay)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Arial"])
	theme.default_font = font
	theme.default_font_size = 15
	ui.theme = theme
	overlay.add_child(ui)

	var heading := _card(ui, Vector2(24, 20), Vector2(390, 84))
	_label(heading, "산업용로봇   /   1과제", 14, ACCENT)
	_label(heading, "제어판 배선 실습", 28, Color("#f1f5f9"))

	var actions := _card(ui, Vector2(24, 138), Vector2(230, 335))
	_label(actions, "단자 선택", 13, Color("#aab9c8"))
	var shortcut := HBoxContainer.new()
	actions.add_child(shortcut)
	_button(shortcut, "TB.1.t  [4]", _focus.bind("TB.1.t"))
	_button(shortcut, "R1.13  [5]", _focus.bind("R1.13"))
	readout = _label(actions, "", 22, Color("#eef3f8"))
	task = _label(actions, "", 14, Color("#b8c5d0"))
	var separator := HSeparator.new()
	actions.add_child(separator)
	insert_button = _button(actions, "끝 끼우기   E", _apply_action.bind("insert"))
	screw_button = _button(actions, "나사 조이기   F", _apply_action.bind("screw"))
	remove_button = _button(actions, "끝 빼기   X", _apply_action.bind("remove"))
	_button(actions, "되돌리기   Z", _undo)
	var files := HBoxContainer.new()
	actions.add_child(files)
	_button(files, "저장   S", _save_workspace)
	_button(files, "불러오기   L", _load_workspace)

	var metrics := _card(ui, Vector2(-231, 66 if embedded_in_workshop else 20), Vector2(207, 52), Control.PRESET_TOP_RIGHT)
	performance = _label(metrics, "프레임 시간 측정 중", 14, Color("#d6e0e9"))

	var navigation := _card(ui, Vector2(-346, -183 if embedded_in_workshop else -127), Vector2(322, 104), Control.PRESET_BOTTOM_RIGHT)
	var views := HBoxContainer.new()
	navigation.add_child(views)
	_button(views, "사선   1", camera.preset.bind("orbit"))
	_button(views, "상단   2", camera.preset.bind("top"))
	_button(views, "정면   3", camera.preset.bind("front"))
	_label(navigation, "우클릭 회전  ·  휠 이동 및 확대\nShift+드래그로 전선 정리", 13, Color("#bac7d3"))

	var notice := _card(ui, Vector2(24, -152 if embedded_in_workshop else -96), Vector2(560, 73), Control.PRESET_BOTTOM_LEFT)
	_label(notice, "배선 상태", 12, ACCENT)
	tip = _label(notice, "", 15, Color("#e2eaf2"))

func _refresh_hud() -> void:
	readout.text = "단자 미선택" if selected.is_empty() else selected
	var path_status := "도통" if state.conducts("TB.1.b", "R1.13") else "미도통"
	task.text = "삽입 %d/2   ·   %s" % [state.inserted.size(), path_status]
	task.modulate = GREEN if path_status == "도통" else Color.WHITE
	var active := selected in BenchWireState.ENDS
	insert_button.disabled = not active or selected in state.inserted
	screw_button.disabled = selected not in state.inserted
	screw_button.text = "나사 풀기   F" if selected in state.tightened else "나사 조이기   F"
	remove_button.disabled = selected not in state.inserted or selected in state.tightened
	tip.text = status

func _card(parent: Control, at: Vector2, size: Vector2, anchor := Control.PRESET_TOP_LEFT) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.set_anchors_preset(anchor)
	panel.offset_left = at.x
	panel.offset_top = at.y
	panel.offset_right = at.x + size.x
	panel.offset_bottom = at.y + size.y
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color("#152029f5")
	card_style.border_color = Color("#485965")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(10)
	card_style.set_content_margin_all(13)
	panel.add_theme_stylebox_override("panel", card_style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	return column

func _label(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 29
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for mode in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {
			"normal": Color("#293944"), "hover": Color("#3b515f"),
			"pressed": Color("#62513a"), "disabled": Color("#202b33")
		}[mode]
		style.set_corner_radius_all(5)
		style.content_margin_left = 9.0
		style.content_margin_right = 9.0
		button.add_theme_stylebox_override(mode, style)
	button.add_theme_color_override("font_color", Color("#e8eef3"))
	button.add_theme_color_override("font_disabled_color", Color("#8696a3"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button
