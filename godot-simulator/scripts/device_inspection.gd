class_name TaskDeviceInspection
extends Node3D

const CATALOG := "res://data/device_catalog.json"
const ASSETS := "res://assets/catalog/"
const MM := 0.001
const DEVICE_LAYER := 16
const TERMINAL_LAYER := 8
const ACCENT := Color("#ffbf69")
const INLET := Color("#7be6c9")
# Print positions on the mesh nameplates in model-local millimeters.
const NAMEPLATES := {
	"mcb": Vector3(17.6, 61.60, 59),
	"smps": Vector3(25, 60.46, 35),
	"plc": Vector3(53, 45.88, 55),
	"relay": Vector3(15.5, 33.47, 48),
	"servo": Vector3(37, 61.57, 135),
}

var plate := Node3D.new()
var camera := BenchInspectCamera.new()
var active := false
var loaded := false
var load_error := ""
var entries: Dictionary = {}
var types: Dictionary = {}
var width_mm := Vector2.ZERO
var selected_device := ""
var selected_pin := ""
var view_kind := "oblique"
var close_focus := false
var panel_turns := 0
var show_axes := false
var device_list: OptionButton
var pin_list: OptionButton
var title: Label
var info: Label
var part_notes: Label
var pin_info: Label
var ui := CanvasLayer.new()
var marker := Node3D.new()
var pin_labels := Node3D.new()
var mark_ring := MeshInstance3D.new()
var tool_axis := MeshInstance3D.new()
var insertion_axis := MeshInstance3D.new()

func _ready() -> void:
	add_child(plate)
	camera.fov = 38
	camera.near = 0.006
	camera.far = 15.0
	camera.pan_min = Vector3(-0.54, -0.035, -0.44)
	camera.pan_max = Vector3(0.54, 0.24, 0.44)
	camera.zoom_limits = Vector2(0.085, 2.7)
	add_child(camera)
	_build_selection_markers()
	_build_ui()
	set_active(false)

func set_active(enabled: bool) -> void:
	active = enabled
	visible = enabled
	ui.visible = enabled
	if not enabled:
		return
	if not loaded and load_error.is_empty():
		_build_catalog()
	camera.make_current()
	_refresh_panel()

func _build_catalog() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if not data is Dictionary or data.get("schema") != 1:
		load_error = "기구 자료를 읽을 수 없습니다."
		return
	width_mm = Vector2(data.panel_mm[0], data.panel_mm[1])
	types = data.types
	plate.add_child(_model("panel"))
	var scene_cache: Dictionary = {}
	device_list.add_item("제어판 전체")
	device_list.set_item_metadata(0, "")
	for placement: Dictionary in data.devices:
		var kind: String = placement.model
		var definition: Dictionary = types[kind]
		if not scene_cache.has(kind):
			scene_cache[kind] = load(ASSETS + kind + ".glb")
		var instance := (scene_cache[kind] as PackedScene).instantiate() as Node3D
		plate.add_child(instance)
		instance.position = Vector3(placement.xy_mm[0], 2 if kind == "servo" else 6, placement.xy_mm[1]) * MM
		var id: String = placement.id
		instance.name = id
		_register_device(id, instance, definition, kind)
		device_list.add_item("%s  ·  %s" % [id, definition.name])
		device_list.set_item_metadata(device_list.item_count - 1, id)
		var label_at := Vector3(definition.outline_mm[0] * 0.5, 0.17, -5.6) * MM
		_model_text(instance, id, label_at, 5.7, Color("#1d2a34"))
		if kind in NAMEPLATES:
			var ink := Color("#f4f5f2") if kind == "mcb" else Color("#16242f")
			_model_text(instance, id, NAMEPLATES[kind] * MM, 4.1, ink)
	loaded = true
	_preset("oblique")

func _model(kind: String) -> Node3D:
	return (load(ASSETS + kind + ".glb") as PackedScene).instantiate()

func _register_device(id: String, anchor: Node3D, definition: Dictionary, kind: String) -> void:
	var housing := StaticBody3D.new()
	housing.collision_layer = DEVICE_LAYER
	housing.collision_mask = 0
	housing.set_meta("device", id)
	anchor.add_child(housing)
	var box: Array = definition.case_box_mm
	var size := Vector3(box[3], box[4], box[5]) * MM
	_box_shape(housing, _meters(box) + size / 2.0, size)
	var outline := Vector3(definition.outline_mm[0], 5.0, definition.outline_mm[1]) * MM
	_box_shape(housing, outline / 2.0, outline)
	var terminal_housing := StaticBody3D.new()
	terminal_housing.collision_layer = TERMINAL_LAYER
	terminal_housing.collision_mask = 0
	terminal_housing.set_meta("device", id)
	anchor.add_child(terminal_housing)
	var ports: Dictionary = {}
	var ordered: Array[String] = []
	for row: Dictionary in definition.ports:
		var center := _meters(row.contact_mm)
		var radius := minf(definition.cell_mm[0], definition.cell_mm[1]) * 0.36 * MM
		_box_shape(terminal_housing, center + Vector3.UP * (0.8 * MM),
			Vector3(2 * radius, 2.3 * MM, 2 * radius))
		ports[row.key] = row
		ordered.append(row.key)
	terminal_housing.set_meta("pins", ordered)
	entries[id] = {"anchor": anchor, "definition": definition, "ports": ports,
		"kind": kind, "occluder": housing, "terminal_housing": terminal_housing}

static func _box_shape(body: CollisionObject3D, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.position = at
	node.shape = shape
	body.add_child(node)

static func _meters(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2]) * MM

func pick_at(pixel: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * camera.far, DEVICE_LAYER | TERMINAL_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var pins: Array = hit.collider.get_meta("pins", [])
	var key: String = pins[hit.shape] if hit.shape < pins.size() else ""
	return {"device": hit.collider.get_meta("device"), "pin": key}

func contact_global(id: String, key: String) -> Vector3:
	var entry: Dictionary = entries[id]
	return entry.anchor.to_global(_meters(entry.ports[key].contact_mm))

func select_device(id: String, focus: bool) -> void:
	if not id.is_empty() and id not in entries:
		return
	selected_device = id
	selected_pin = ""
	for index in range(device_list.item_count):
		if device_list.get_item_metadata(index) == id:
			device_list.select(index)
			break
	pin_list.clear()
	pin_list.add_item("단자 선택")
	pin_list.set_item_metadata(0, "")
	if id in entries:
		var ports: Dictionary = entries[id].ports
		for key in ports:
			var row: Dictionary = ports[key]
			pin_list.add_item(row.mark if row.mark == key else "%s  ·  %s" % [row.mark, key])
			pin_list.set_item_metadata(pin_list.item_count - 1, key)
	pin_list.disabled = pin_list.item_count == 1
	_build_pin_labels()
	if focus:
		close_focus = not id.is_empty()
		_preset(view_kind)
	_refresh_panel()

func select_pin(key: String) -> void:
	if selected_device.is_empty() or key not in entries[selected_device].ports:
		selected_pin = ""
	else:
		selected_pin = key
	for index in range(pin_list.item_count):
		if pin_list.get_item_metadata(index) == selected_pin:
			pin_list.select(index)
			break
	_refresh_panel()

func _build_pin_labels() -> void:
	for child in pin_labels.get_children():
		pin_labels.remove_child(child)
		child.queue_free()
	if selected_device.is_empty():
		return
	var entry: Dictionary = entries[selected_device]
	pin_labels.reparent(entry.anchor, false)
	pin_labels.transform = Transform3D.IDENTITY
	if entry.kind == "tb":
		for i in range(40):
			var key := "%d.t" % (i + 1)
			var port: Dictionary = entry.ports[key]
			var anchor := Vector3(port.contact_mm[0], 15.60, 21) * MM
			var print_mark: String = str(i + 1) if port.mark == key else "%d %s" % [i + 1, port.mark]
			_model_text(pin_labels, print_mark, anchor, 2.55, Color("#182731"))
		return
	var label_color := Color("#23313c") if entry.kind == "mcb" else Color("#edf3f7")
	for port: Dictionary in entry.ports.values():
		var at := _meters(port.contact_mm)
		var side := -1 if port.insertion_axis[2] < 0 else 1
		if entry.kind == "servo" and port.tool == "lever":
			at.x += 0.007
		else:
			at.z += (entry.definition.cell_mm[1] * 0.46) * side * MM
		at.y += 1.18 * MM
		var height := 2.2 if entry.kind in ["plc", "xtb40", "xtb50"] else 2.9
		_model_text(pin_labels, port.mark, at, height, label_color)

func _model_text(parent: Node3D, value: String, at: Vector3, height: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = value
	label.font_size = 48
	label.pixel_size = height * MM / 48.0
	label.outline_size = 0
	label.modulate = color
	label.position = at
	label.rotation_degrees.x = -90.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(label)

func _build_selection_markers() -> void:
	plate.add_child(pin_labels)
	plate.add_child(marker)
	var ring := TorusMesh.new()
	ring.rings = 20
	ring.ring_segments = 6
	ring.inner_radius = 0.0025
	ring.outer_radius = 0.0031
	mark_ring.mesh = ring
	mark_ring.material_override = _light_material(ACCENT)
	marker.add_child(mark_ring)
	_axis(tool_axis, ACCENT, 0.016)
	_axis(insertion_axis, INLET, 0.011)
	marker.hide()

func _axis(node: MeshInstance3D, color: Color, length: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.height = length
	mesh.top_radius = 0.00055
	mesh.bottom_radius = 0.00055
	mesh.radial_segments = 10
	node.mesh = mesh
	node.material_override = _light_material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(node)
	var tip := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0001
	cone.bottom_radius = 0.00155
	cone.height = 0.004
	cone.radial_segments = 10
	tip.mesh = cone
	tip.position.y = -length / 2.0 + 0.0015
	tip.rotation_degrees.x = 180.0
	tip.material_override = node.material_override
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(tip)

static func _light_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

func _update_markers() -> void:
	marker.visible = not selected_device.is_empty() and not selected_pin.is_empty()
	if not marker.visible:
		return
	var entry: Dictionary = entries[selected_device]
	var port: Dictionary = entry.ports[selected_pin]
	if marker.get_parent() != entry.anchor:
		marker.reparent(entry.anchor, false)
	marker.transform = Transform3D.IDENTITY
	var contact := _meters(port.contact_mm)
	var entry_point := _meters(port.mouth_mm)
	var outward := Vector3(port.tool_axis[0], port.tool_axis[1], port.tool_axis[2])
	var inward := Vector3(port.insertion_axis[0], port.insertion_axis[1], port.insertion_axis[2])
	mark_ring.position = contact + outward * 0.00145
	var radius_scale := minf(entry.definition.cell_mm[0], entry.definition.cell_mm[1]) / 7.1
	mark_ring.scale = Vector3.ONE * radius_scale
	tool_axis.visible = show_axes
	tool_axis.basis = Basis(Quaternion(Vector3.UP, outward))
	tool_axis.position = _meters(port.tool_point_mm) + outward * 0.0126
	insertion_axis.visible = show_axes
	insertion_axis.basis = Basis(Quaternion(Vector3.UP, -inward))
	insertion_axis.position = entry_point - inward * 0.0076

func _view_center() -> Vector3:
	if close_focus and selected_device in entries:
		var entry: Dictionary = entries[selected_device]
		var dims: Array = entry.definition.outline_mm
		var port_at: Vector3 = Vector3(dims[0] * 0.5, 13, dims[1] * 0.5) * MM
		return to_local(entry.anchor.to_global(port_at)) - Vector3.RIGHT * maxf(dims[0], dims[1]) * (0.16 * MM)
	return to_local(plate.to_global(Vector3(width_mm.x / 2.0, 0, width_mm.y / 2.0) * MM))

func _preset(kind: String) -> void:
	view_kind = kind
	camera.target = _view_center()
	var span := width_mm.x * MM
	if close_focus and selected_device in entries:
		var dims: Array = entries[selected_device].definition.outline_mm
		span = maxf(dims[0], dims[1]) * MM
	camera.distance = maxf(span * (2.04 if close_focus else 1.79), 0.176)
	match kind:
		"top":
			camera.pitch = PI / 2
			camera.yaw = 0.0
		"side":
			camera.pitch = 0.34
			camera.yaw = -0.60
		_:
			camera.pitch = 1.05
			camera.yaw = -0.27
	camera.update_transform()

func _focus_current() -> void:
	close_focus = not selected_device.is_empty()
	_preset(view_kind)

func _rotate_plate() -> void:
	panel_turns = (panel_turns + 1) % 4
	var center := Vector3(width_mm.x / 2.0, 0, width_mm.y / 2.0) * MM
	plate.rotation.y = float(panel_turns) * PI / 2.0
	plate.position = center - plate.basis * center
	_preset(view_kind)
	_refresh_panel()

func _toggle_axes() -> void:
	show_axes = not show_axes
	_refresh_panel()

func _unhandled_input(event: InputEvent) -> void:
	if not active or not loaded:
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			camera.orbit(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			camera.pan(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: camera.zoom(0.87)
			MOUSE_BUTTON_WHEEL_DOWN: camera.zoom(1.15)
			MOUSE_BUTTON_LEFT:
				var result := pick_at(event.position)
				if result.is_empty():
					return
				if result.device != selected_device:
					select_device(result.device, false)
				select_pin(result.pin)
				if event.double_click:
					_focus_current()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: _preset("oblique")
			KEY_2: _preset("top")
			KEY_3: _preset("side")
			KEY_T: _rotate_plate()
			KEY_F: _toggle_axes()

func _build_ui() -> void:
	ui.layer = 2
	add_child(ui)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Arial"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 14
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	ui.add_child(root)
	var left := _card(root, Control.PRESET_TOP_LEFT, Vector2(24, 20), Vector2(266, 336))
	_text(left, "산업용로봇  /  1과제", 13, ACCENT)
	title = _text(left, "제어판 기구 확인", 22, Color("#ebf3f8"))
	device_list = OptionButton.new()
	device_list.focus_mode = Control.FOCUS_NONE
	device_list.fit_to_longest_item = false
	device_list.item_selected.connect(func(index: int) -> void: select_device(device_list.get_item_metadata(index), true))
	left.add_child(device_list)
	info = _text(left, "", 14, Color("#ccdbe6"))
	part_notes = _text(left, "", 13, Color("#95aab9"))
	part_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pin_list = OptionButton.new()
	pin_list.focus_mode = Control.FOCUS_NONE
	pin_list.fit_to_longest_item = false
	pin_list.add_item("단자 선택")
	pin_list.set_item_metadata(0, "")
	pin_list.item_selected.connect(func(index: int) -> void: select_pin(pin_list.get_item_metadata(index)))
	left.add_child(pin_list)
	pin_info = _text(left, "", 14, ACCENT)
	var actions := HBoxContainer.new()
	left.add_child(actions)
	_button(actions, "기구 확대", _focus_current)
	_button(actions, "축 표시 F", _toggle_axes)

	var navigation := _card(root, Control.PRESET_BOTTOM_RIGHT, Vector2(-353, -152), Vector2(329, 75))
	var row := HBoxContainer.new()
	navigation.add_child(row)
	_button(row, "사선 1", _preset.bind("oblique"))
	_button(row, "상단 2", _preset.bind("top"))
	_button(row, "낮은 시점 3", _preset.bind("side"))
	_button(row, "판 회전 T", _rotate_plate)
	_text(navigation, "우클릭 회전 · 가운데 이동 · 휠 확대", 13, Color("#b5c7d6"))

func _refresh_panel() -> void:
	_update_markers()
	if not load_error.is_empty():
		info.text = load_error
		return
	if selected_device.is_empty():
		info.text = "760 × 600 mm  ·  기구 19개"
		part_notes.text = "기구 또는 단자를 클릭하세요.\n두 번 누르면 선택한 기구를 확대합니다."
		pin_info.text = "단자 선택 대기"
		pin_list.disabled = true
		return
	var entry: Dictionary = entries[selected_device]
	info.text = "%s  ·  %d개 단자" % [selected_device, entry.ports.size()]
	part_notes.text = "%s\n%.1f × %.1f mm · 높이 잠정" % [entry.definition.appearance,
		entry.definition.outline_mm[0], entry.definition.outline_mm[1]]
	if selected_pin.is_empty():
		pin_info.text = "나사 또는 구멍을 선택하세요."
	else:
		var port: Dictionary = entry.ports[selected_pin]
		pin_info.text = "%s.%s   /   표기 %s\n%s" % [selected_device, selected_pin, port.mark,
			"나사 체결 위치" if port.tool == "screw" else "레버형 커넥터"]

func _card(parent: Control, anchor: Control.LayoutPreset, at: Vector2, size: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.set_anchors_preset(anchor)
	panel.offset_left = at.x
	panel.offset_right = at.x + size.x
	panel.offset_top = at.y
	panel.offset_bottom = at.y + size.y
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#15212bf5")
	style.border_color = Color("#4d606f")
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(11)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	return column

func _text(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Control, value: String, action: Callable) -> void:
	var button := Button.new()
	button.text = value
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 29
	button.pressed.connect(action)
	parent.add_child(button)
