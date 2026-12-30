class_name TaskDeviceInspection
extends Node3D

const CATALOG := "res://data/device_catalog.json"
const ASSETS := "res://assets/catalog/"
const SCULTA_PLC := preload("res://assets/sculta/plc_set.glb")
const SCULTA_DEVICES := {
	"servo": preload("res://assets/sculta/servo.glb"),
	"smps": preload("res://assets/sculta/smps.glb"),
}
const MM := 0.001
const DEVICE_LAYER := 16
const TERMINAL_LAYER := 8
const ACCENT := TaskWorkshopTheme.AMBER
const INLET := Color("#7be6c9")
const XTB_LID_GEOMETRY := {
	"xtb40": {"hinge_mm": Vector3(0, 16.5, 14.6), "center_mm": Vector2(16.65, 28.9),
		"size_mm": Vector3(4.5, 1.8, 28.6), "open_degrees": -118.0},
	"xtb50": {"hinge_mm": Vector3(0, 20.2, 3.5), "center_mm": Vector2(20.2, 27.45),
		"size_mm": Vector3(4.0, 1.85, 28.1), "open_degrees": -97.0},
}
const RELAY_NAMEPLATE := Vector3(24.05, 33.53, 53.89) * MM

var plate := Node3D.new()
var work := TaskPanelWork.new()
var interface_theme: Theme
var work_card: VBoxContainer
var reference_card: Control
var panel_model: Node3D
var camera := BenchInspectCamera.new()
var active := false
var loaded := false
var load_error := ""
var entries: Dictionary = {}
var types: Dictionary = {}
var width_mm := Vector2.ZERO
var plc_assembly: Dictionary
var plc_covers_open := true
var input_locked := false
var plc_flap_open := false
var plc_covers: Array[Node3D] = []
var plc_cover_poses: Array[Transform3D] = []
var plc_cover_shapes: Array[CollisionShape3D] = []
var plc_flap: Node3D
var plc_flap_pose: Transform3D
var plc_controls: HBoxContainer
var plc_cover_button: Button
var plc_flap_button: Button
var xtb_lids: Dictionary = {}
var xtb_lid_button: Button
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
	add_child(work)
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
		if loaded:
			set_plc_covers(true)
			set_plc_flap(false)
			_open_xtb_lids()
		return
	prepare()
	camera.make_current()
	_refresh_panel()

func prepare() -> void:
	if not loaded and load_error.is_empty():
		_build_catalog()

func _build_catalog() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if not data is Dictionary or data.get("schema") != 1:
		load_error = "기구 자료를 읽을 수 없습니다."
		return
	width_mm = Vector2(data.panel_mm[0], data.panel_mm[1])
	types = data.types
	plc_assembly = data.plc_assembly
	panel_model = _model("panel")
	TaskWorkshopFinish.finish_model(panel_model, {"Galvanized steel": "sheet"})
	plate.add_child(panel_model)
	var plc_models := _instantiate_plc_models()
	var scene_cache: Dictionary = {}
	device_list.add_item("제어판 전체")
	device_list.set_item_metadata(0, "")
	for placement: Dictionary in data.devices:
		var kind: String = placement.model
		var definition: Dictionary = types[kind]
		var instance: Node3D
		if kind in plc_models:
			instance = plc_models[kind]
		else:
			if not scene_cache.has(kind):
				scene_cache[kind] = SCULTA_DEVICES[kind] if kind in SCULTA_DEVICES else load(ASSETS + kind + ".glb")
			instance = (scene_cache[kind] as PackedScene).instantiate() as Node3D
		if kind in SCULTA_DEVICES:
			TaskWorkshopFinish.finish_model(instance, {
				"Textured slate shell": "servo_resin", "Heat sink aluminum": "aluminum",
				"Textured ivory casing": "smps_resin",
			})
		plate.add_child(instance)
		instance.position = Vector3(placement.xy_mm[0], 2 if kind == "servo" else 6, placement.xy_mm[1]) * MM
		var id: String = placement.id
		instance.name = id
		_register_device(id, instance, definition, kind)
		if kind in ["xtb40", "xtb50"]:
			_setup_xtb_lid(id)
		device_list.add_item("%s  ·  %s" % [id, definition.name])
		device_list.set_item_metadata(device_list.item_count - 1, id)
		var label_at := Vector3(definition.outline_mm[0] * 0.5, 0.17, -5.6) * MM
		_model_text(instance, id, label_at, 5.7, Color("#1d2a34"))
		if kind == "relay":
			var insert: Node3D = instance.get_node("Insert")
			_model_text(insert, id, insert.to_local(instance.to_global(RELAY_NAMEPLATE)), 2.6, Color("#16242f"))
		elif kind == "fuse":
			var fuse_rating := "5A" if id == "FS1" else "3A"
			var fuse_ink := Color("#ffd34d") if id == "FS1" else Color("#9ce2ff")
			for pole in range(2):
				var insert: Node3D = instance.get_node("Fuse_%d" % pole)
				var label: Vector3 = Vector3(9 + 18 * pole, 42.49, 61.12) * MM
				_model_text(insert, fuse_rating, insert.to_local(instance.to_global(label)), 3.17, fuse_ink)
	loaded = true
	_setup_plc_lids()
	work.setup(plate, panel_model, entries, data.frames, work_card)
	work.station_changed.connect(_work_station)
	_preset("oblique")

func set_work_mode(enabled: bool) -> void:
	if not loaded or work.active == enabled:
		return
	panel_turns = 0
	plate.transform = Transform3D.IDENTITY
	reference_card.visible = not enabled
	if enabled:
		_open_xtb_lids()
	work.set_active(enabled)
	_work_station()

func _work_station() -> void:
	rotation.x = 0.0
	position = Vector3(-1.71, 0.735, -1.45)
	if work.active:
		if work.state.stage == 0:
			position = Vector3(-1.71, 0.057, 0.74)
		elif work.state.stage == 2:
			position = TaskWorkshopRoom.PANEL_MOUNT_ORIGIN
			rotation.x = PI / 2.0
		view_kind = "top"
	if active:
		select_device("", false)
		close_focus = false
		_preset(view_kind)

func _model(kind: String) -> Node3D:
	return (load(ASSETS + kind + ".glb") as PackedScene).instantiate()

static func _instantiate_plc_models() -> Dictionary:
	var assembly := SCULTA_PLC.instantiate()
	var models := {"plc": assembly.get_node("PlcModel"),
		"pos": assembly.get_node("PositioningCardModel")}
	# Share the imported print texture while retaining both device-local anchors.
	for anchor in models.values():
		assembly.remove_child(anchor)
	assembly.free()
	return models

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

static func _box_shape(body: CollisionObject3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.position = at
	node.shape = shape
	body.add_child(node)
	return node

func _setup_xtb_lid(id: String) -> void:
	var entry: Dictionary = entries[id]
	var cover: Node3D = entry.anchor.get_node("XtbLid")
	var width: float = entry.definition.outline_mm[0]
	var geometry: Dictionary = XTB_LID_GEOMETRY[entry.kind]
	var center: Vector2 = geometry.center_mm
	var size: Vector3 = geometry.size_mm
	var shape := _box_shape(entry.occluder, Vector3(width * .5, center.x, center.y) * MM,
		Vector3(width - size.x, size.y, size.z) * MM)
	xtb_lids[id] = {"cover": cover, "closed_pose": cover.transform, "shape": shape, "open": false,
		"hinge": geometry.hinge_mm * MM, "open_angle": deg_to_rad(geometry.open_degrees)}
	set_xtb_lid(id, true)

func _open_xtb_lids() -> void:
	for id: String in xtb_lids:
		set_xtb_lid(id, true)

func set_xtb_lid(id: String, open: bool) -> void:
	var lid: Dictionary = xtb_lids[id]
	lid.open = open
	var angle: float = lid.open_angle if open else 0.0
	lid.cover.transform = _hinged(lid.closed_pose, lid.hinge, Vector3.RIGHT, angle)
	lid.shape.disabled = open
	if selected_device == id:
		pin_list.disabled = not open
		pin_labels.visible = open
		if not open:
			select_pin("")
		else:
			_refresh_panel()

func _terminal_accessible(id: String) -> bool:
	if id == "PLC":
		return plc_covers_open
	return id not in xtb_lids or xtb_lids[id].open

func _setup_plc_lids() -> void:
	var anchor: Node3D = entries.PLC.anchor
	plc_flap = anchor.get_node("PlcFlap")
	plc_flap_pose = plc_flap.transform
	for name_and_center in [["PlcCoverTop", 6.9], ["PlcCoverBottom", 53.1]]:
		var cover: Node3D = anchor.get_node(name_and_center[0])
		plc_covers.append(cover)
		plc_cover_poses.append(cover.transform)
		plc_cover_shapes.append(_box_shape(entries.PLC.occluder,
			Vector3(plc_assembly.plc_width_mm * .5, 63.6, name_and_center[1]) * MM,
			Vector3(plc_assembly.plc_width_mm - .6, 2.8, 13.8) * MM))
	set_plc_covers(true)

func set_plc_covers(open: bool) -> void:
	plc_covers_open = open
	for i in range(plc_covers.size()):
		var hinge := Vector3(0, 0.06383, 0.0136 if i == 0 else 0.0464)
		var angle := deg_to_rad(100.0 if i == 0 else -100.0) if open else 0.0
		plc_covers[i].transform = _hinged(plc_cover_poses[i], hinge, Vector3.RIGHT, angle)
		plc_cover_shapes[i].disabled = open
	if plc_cover_button != null:
		plc_cover_button.text = "단자 덮개 닫기" if open else "단자 덮개 열기"
	if selected_device == "PLC":
		if not open:
			select_pin("")
		pin_list.disabled = not open
		pin_labels.visible = open
		_refresh_panel()

func set_plc_flap(open: bool) -> void:
	plc_flap_open = open
	plc_flap.transform = _hinged(plc_flap_pose, Vector3(.0273, .0638, 0), Vector3.BACK,
		-1.65 if open else 0.0)
	plc_flap_button.text = "통신 덮개 닫기" if open else "통신 덮개 열기"

static func _hinged(pose: Transform3D, hinge: Vector3, axis: Vector3, angle: float) -> Transform3D:
	var basis := Basis(axis, angle)
	return Transform3D(basis, hinge - basis * hinge) * pose

static func _meters(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2]) * MM

func pick_at(pixel: Vector2, viewport_camera: Camera3D = null) -> Dictionary:
	var eye := camera as Camera3D if viewport_camera == null else viewport_camera
	var origin := eye.project_ray_origin(pixel)
	var direction := eye.project_ray_normal(pixel)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * eye.far, DEVICE_LAYER | TERMINAL_LAYER)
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
	pin_list.disabled = pin_list.item_count == 1 or not _terminal_accessible(id)
	_build_pin_labels()
	if focus:
		close_focus = not id.is_empty()
		_preset(view_kind)
	_refresh_panel()

func select_pin(key: String) -> void:
	if selected_device.is_empty() or key not in entries[selected_device].ports or not _terminal_accessible(selected_device):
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
	pin_labels.visible = _terminal_accessible(selected_device)
	if selected_device.is_empty():
		return
	var entry: Dictionary = entries[selected_device]
	pin_labels.reparent(entry.anchor, false)
	pin_labels.transform = Transform3D.IDENTITY
	if entry.kind in ["tb", "relay", "timer", "fuse"]:
		return # These meshes carry permanent terminal markings.
	var label_color := Color("#23313c") if entry.kind in ["mcb", "xtb40", "xtb50"] else Color("#edf3f7")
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
		if selected_device in plc_assembly.members:
			var dims := _meters(plc_assembly.dimensions_mm)
			return to_local(entries.PLC.anchor.to_global(Vector3(dims.x * .5, dims.z * .82, dims.y * .5)))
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
		span = (plc_assembly.dimensions_mm[0] if selected_device in plc_assembly.members else maxf(dims[0], dims[1])) * MM
	camera.distance = maxf(span * (2.04 if close_focus else 1.79), 0.176)
	match kind:
		"top":
			camera.pitch = PI / 2.0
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
	if work.active:
		return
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
	if input_locked or not active or not loaded:
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			camera.orbit(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			camera.pan(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if work.active and not event.ctrl_pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: camera.zoom(0.87)
			MOUSE_BUTTON_WHEEL_DOWN: camera.zoom(1.15)
			MOUSE_BUTTON_LEFT:
				if work.active:
					work.click(camera, event.position)
					return
				var result := pick_at(event.position)
				if result.is_empty():
					return
				if result.device != selected_device:
					select_device(result.device, false)
				select_pin(result.pin)
				if event.double_click:
					_focus_current()
	elif event is InputEventKey and event.pressed and not event.echo:
		if work.active and event.physical_keycode in [KEY_1, KEY_2, KEY_3] and not event.ctrl_pressed:
			return
		match event.physical_keycode:
			KEY_1: _preset("oblique")
			KEY_2: _preset("top")
			KEY_3: _preset("side")
			KEY_T: _rotate_plate()
			KEY_F: _toggle_axes()
			KEY_Z:
				if work.active:
					work.undo()

func _build_ui() -> void:
	ui.layer = 2
	add_child(ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = interface_theme
	ui.add_child(root)
	work_card = _card(root, Control.PRESET_TOP_LEFT, Vector2(6, TaskWorkshopTheme.BODY_TOP), Vector2(274, 0))
	work_card.get_parent().hide()
	var left := _card(root, Control.PRESET_TOP_LEFT, Vector2(6, TaskWorkshopTheme.BODY_TOP), Vector2(266, 0))
	reference_card = left.get_parent() as Control
	title = _text(left, "제어판 전체", 20, TaskWorkshopTheme.INK)
	device_list = OptionButton.new()
	device_list.focus_mode = Control.FOCUS_NONE
	device_list.fit_to_longest_item = false
	device_list.item_selected.connect(func(index: int) -> void: select_device(device_list.get_item_metadata(index), true))
	left.add_child(device_list)
	info = _text(left, "", 14, TaskWorkshopTheme.INK)
	part_notes = _text(left, "", 13, TaskWorkshopTheme.MUTED)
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
	plc_controls = HBoxContainer.new()
	left.add_child(plc_controls)
	_button(plc_controls, "단자 덮개 닫기", func() -> void: set_plc_covers(not plc_covers_open))
	plc_cover_button = plc_controls.get_child(0)
	_button(plc_controls, "통신 덮개 열기", func() -> void: set_plc_flap(not plc_flap_open))
	plc_flap_button = plc_controls.get_child(1)
	plc_controls.hide()
	_button(left, "단자 덮개 닫기", func() -> void:
		if selected_device in xtb_lids:
			set_xtb_lid(selected_device, not xtb_lids[selected_device].open))
	xtb_lid_button = left.get_child(-1)
	xtb_lid_button.hide()

func _refresh_panel() -> void:
	_update_markers()
	plc_controls.visible = selected_device in ["PLC", "POS"]
	xtb_lid_button.visible = selected_device in xtb_lids
	if xtb_lid_button.visible:
		xtb_lid_button.text = "단자 덮개 닫기" if _terminal_accessible(selected_device) else "단자 덮개 열기"
	if not load_error.is_empty():
		info.text = load_error
		return
	if selected_device.is_empty():
		info.text = "760 × 600 mm  ·  기구 18세트"
		part_notes.text = "기구 또는 단자를 클릭하세요.\n두 번 누르면 선택한 기구를 확대합니다."
		pin_info.text = "단자 선택 대기"
		pin_list.disabled = true
		return
	var entry: Dictionary = entries[selected_device]
	info.text = "%s  ·  %d개 단자" % [selected_device, entry.ports.size()]
	if plc_controls.visible:
		info.text = "PLC와 위치결정카드"
		part_notes.text = "%s\n한 세트 %d × %d × %d mm" % ([entry.definition.appearance] + plc_assembly.dimensions_mm)
	else:
		part_notes.text = "%s\n%.1f × %.1f mm · 높이 잠정" % [entry.definition.appearance,
			entry.definition.outline_mm[0], entry.definition.outline_mm[1]]
	if selected_pin.is_empty():
		match selected_device:
			"POS": pin_info.text = "위치결정카드 커넥터"
			"PLC", "XTB1", "XTB2": pin_info.text = "나사를 선택하세요." if _terminal_accessible(selected_device) else "단자 덮개를 열어 주세요."
			_: pin_info.text = "나사 또는 구멍을 선택하세요."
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
