class_name TaskOperatorAssembly
extends Node3D

signal exit_requested
signal hardware_changed
signal mistake(code: String, text: String)

# X and Y are the front-view drawing coordinates in millimeters.
const HOLES := {
	"h1": [40, 230, "white", "WL1"], "h2": [100, 230, "white", "WL2"],
	"h3": [160, 230, "red_lamp", "RL"], "h4": [220, 230, "green_lamp", "GL"],
	"h5": [280, 230, "yellow", "YL"], "h6": [344.25, 230, "emergency", "EMS"],
	"v1": [344.25, 30, "green", "PB1"], "v2": [344.25, 80, "red", "PB0"],
	"v3": [344.25, 130, "selector", "SS"], "v4": [344.25, 180, "buzzer", "BZ"],
}
const STOCK := {
	"touch": ["HMI 터치 패널", 1], "white": ["백색 표시등", 2],
	"red_lamp": ["적색 표시등", 1], "green_lamp": ["녹색 표시등", 1],
	"yellow": ["황색 표시등", 1], "green": ["녹색 버튼", 1], "red": ["적색 버튼", 1],
	"selector": ["셀렉터", 1], "buzzer": ["부저", 1], "emergency": ["비상정지 본체", 1],
	"ring": ["은색 고정 링", 10], "cap": ["비상정지 빨간 캡", 1],
}
const HMI_CUT := Rect2(32.5, 20.75, 228.5, 158.5)
const DRAWING_CENTER := Vector2(187.5, 135.0)
const LABEL_EXTRA := {"ss_manual": ["v3", "수동"], "ss_auto": ["v3", "자동"], "hmi": ["touch", "HMI"]}
const LABEL_TOTAL := 13
const LOOSE_BASE := Vector3(1.87, 0.916, -1.24)
const MOUNTED_BASE := Vector3(1.90, 1.09, -1.47)

var camera := BenchInspectCamera.new()
var panel: Node3D
var ui := CanvasLayer.new()
var material_card: PanelContainer
var state := {"touch": false, "cap": false, "mounted": false, "labels": false, "label_sites": {}}
var history: Array[Dictionary] = []
var selected := "touch"
var front := true
var removing := false
var active := false
var show_placement_guides := true
var counts_label: Label
var status_label: Label
var face_button: Button
var remove_button: Button
var mount_button: Button
var labels_button: Button
var label_options: OptionButton
var label_tool := false
var pending_label := ""
var label_rects: Dictionary = {}
var labels_3d: Dictionary = {}
var label_guides: Dictionary = {}
var stock_buttons: Dictionary = {}
var guides: Dictionary = {}
var touch_guide: Node3D

func setup(model: Node3D, theme: Theme) -> void:
	panel = model
	for key in HOLES:
		state[key] = 0
	camera.near = 0.015
	camera.far = 32.0
	camera.fov = 44.0
	camera.zoom_limits = Vector2(0.28, 1.2)
	camera.pan_min = Vector3(1.57, 0.80, -1.70)
	camera.pan_max = Vector3(2.16, 1.30, -0.94)
	add_child(camera)
	_build_guides()
	_build_individual_labels(theme)
	_build_controls(theme)
	set_active(false)

func set_active(enabled: bool) -> void:
	if active != enabled:
		front = true
		removing = false
		label_tool = false
		pending_label = ""
	active = enabled
	ui.visible = active
	_update_model()
	if active:
		_focus()
		camera.make_current()
	_refresh()

func remaining(part: String) -> int:
	if part == "touch" or part == "cap":
		return 0 if state[part] else 1
	var used := 0
	for key in HOLES:
		if part == "ring":
			used += int(state[key] == 2)
		elif HOLES[key][2] == part:
			used += int(state[key] > 0)
	return STOCK[part][1] - used

func complete() -> bool:
	return state.touch and state.cap and remaining("ring") == 0

func select_part(part: String) -> void:
	if part not in STOCK or remaining(part) == 0:
		return
	selected = part
	label_tool = false
	pending_label = ""
	removing = false
	_refresh()

func clear_selection() -> void:
	selected = ""
	label_tool = false
	pending_label = ""
	removing = false
	_refresh()

func handle_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_T: _flip()
			KEY_F: toggle_mount()
			KEY_X: _toggle_remove()
			KEY_Z: undo()
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			camera.orbit(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			camera.pan(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: _click(event.position)
			MOUSE_BUTTON_WHEEL_UP: camera.zoom(0.88)
			MOUSE_BUTTON_WHEEL_DOWN: camera.zoom(1.14)

func _click(pixel: Vector2) -> void:
	var start := panel.to_local(camera.project_ray_origin(pixel))
	var end := panel.to_local(camera.project_ray_origin(pixel) + camera.project_ray_normal(pixel) * 2)
	var point: Variant = Plane(Vector3.BACK, 0.0).intersects_segment(start, end)
	if point == null:
		return
	var drawing_point := DRAWING_CENTER + Vector2(point.x, -point.y) * 1000.0
	if label_tool:
		if front and start.z > 0.0:
			_select_label_at(drawing_point)
		else:
			_refresh("견출지는 조작판 앞면에 붙이세요.")
		return
	var slot := _slot_at(drawing_point)
	if slot.is_empty():
		status_label.text = "부품을 장착할 구멍이나 빼낼 기구를 누르세요."
	elif not front or start.z <= 0.0:
		status_label.text = "철판 앞면에서 조립하거나 분해하세요."
	elif state.mounted:
		status_label.text = "분해하려면 지지대에서 철판부터 분리하세요."
	elif removing:
		_remove(slot)
	else:
		_install(slot)

func _slot_at(point: Vector2) -> String:
	if HMI_CUT.grow(7.5 if state.touch else 0.0).has_point(point):
		return "touch"
	for key in HOLES:
		var hole: Array = HOLES[key]
		var radius := 23.0 if state[key] > 0 else 15.5
		if point.distance_to(Vector2(hole[0], hole[1])) <= radius:
			return key
	return ""

func _install(slot: String) -> void:
	if selected.is_empty():
		status_label.text = "재료함에서 끼울 부품을 고르세요."
	elif slot == "touch" and selected == "touch" and not state.touch:
		_change("touch", true, "HMI를 사각 개구부에 끼웠습니다.")
	elif slot == "touch" or selected == "touch":
		status_label.text = "HMI는 비어 있는 사각 개구부에 끼워야 합니다."
		if slot != selected:
			mistake.emit("hmi_slot", "선택한 부품이 HMI 사각 구멍과 맞지 않습니다.")
	elif selected == "ring":
		if state[slot] == 1:
			_change(slot, 2, "%s 앞면에 은색 고정 링을 체결했습니다." % HOLES[slot][3])
		else:
			status_label.text = "본체가 들어 있고 링이 없는 구멍을 누르세요."
	elif selected == "cap":
		if slot == "h6" and state.h6 == 2 and not state.cap:
			_change("cap", true, "비상정지 빨간 캡을 끼웠습니다.")
		else:
			status_label.text = "비상정지 본체에 앞면 링을 체결한 뒤 빨간 캡을 끼우세요."
	elif selected == HOLES[slot][2] and state[slot] == 0:
		_change(slot, 1, "%s 구멍에 본체를 끼웠습니다." % HOLES[slot][3])
	else:
		status_label.text = "선택한 기구에 맞는 빈 구멍을 누르세요."
		if selected != HOLES[slot][2]:
			mistake.emit("hmi_slot", "%s 자리에 다른 기구를 끼우려고 했습니다." % HOLES[slot][3])

func _remove(slot: String) -> void:
	if slot == "touch":
		if state.touch:
			_change("touch", false, "HMI를 빼서 재료함에 돌려놓았습니다.")
		else:
			status_label.text = "사각 개구부가 비어 있습니다."
	elif slot == "h6" and state.cap:
		_change("cap", false, "비상정지 캡을 먼저 분리했습니다.")
	elif state[slot] == 2:
		_change(slot, 1, "앞면 링을 풀었습니다. 본체 테두리가 드러납니다.")
	elif state[slot] == 1:
		_change(slot, 0, "%s 본체를 빼서 재료함에 돌려놓았습니다." % HOLES[slot][3])
	else:
		status_label.text = "이 구멍에는 부품이 없습니다."

func toggle_mount() -> void:
	if not state.mounted and not complete():
		status_label.text = "HMI, 본체 10개, 앞면 링 10개와 빨간 캡을 조립하세요."
		return
	var mount: bool = not state.mounted
	_change("mounted", mount, "조작판을 지지대에 부착했습니다." if mount else "지지대에서 조작판을 분리했습니다.")
	_focus()

func undo() -> void:
	if history.is_empty():
		return
	var was_mounted: bool = state.mounted
	var previous := state
	state = history.pop_back()
	for key in state:
		if key not in ["labels", "label_sites"] and state[key] != previous[key]:
			hardware_changed.emit()
			break
	_update_model()
	_refresh("직전 조작을 되돌렸습니다.")
	if was_mounted != state.mounted:
		_focus()

func _change(property: String, value: Variant, message: String) -> void:
	history.append(state.duplicate(true))
	state[property] = value
	if property == "label_sites":
		state.labels = label_count(state) == LABEL_TOTAL
	elif (property == "touch" and not value) or (property in HOLES and value == 0):
		for id: String in state.label_sites.keys():
			if label_owner(id) == property:
				state.label_sites.erase(id)
		state.labels = label_count(state) == LABEL_TOTAL
	if property != "label_sites":
		hardware_changed.emit()
	_update_model()
	_refresh(message)

func valid_state(saved: Variant) -> bool:
	if not saved is Dictionary or saved.size() != HOLES.size() + 3 + int(saved.has("labels")) + int(saved.has("label_sites")):
		return false
	if saved.has("labels") and not saved.labels is bool:
		return false
	for key in ["touch", "cap", "mounted"]:
		if not saved.get(key) is bool:
			return false
	for key in HOLES:
		var fitted: Variant = saved.get(key)
		if (not fitted is int and not fitted is float) or int(fitted) != fitted or int(fitted) not in [0, 1, 2]:
			return false
		if saved.mounted and saved[key] != 2:
			return false
	if saved.has("label_sites"):
		if not saved.label_sites is Dictionary or saved.get("labels", false) != (label_count(saved) == LABEL_TOTAL):
			return false
		for id in saved.label_sites:
			if id not in HOLES and id not in LABEL_EXTRA:
				return false
			if saved.label_sites[id] != label_text(id) or not label_eligible(saved, id):
				return false
	return (not saved.cap or saved.h6 == 2) and (not saved.mounted or (saved.touch and saved.cap))

func restore(saved: Dictionary) -> void:
	state.assign(saved.duplicate(true))
	if not saved.has("label_sites"):
		state.label_sites = {}
		if saved.get("labels", saved.mounted):
			for id: String in label_ids():
				if label_eligible(state, id):
					state.label_sites[id] = label_text(id)
	state.labels = label_count(state) == LABEL_TOTAL
	for key in HOLES:
		state[key] = int(state[key])
	history.clear()
	front = true
	removing = false
	label_tool = false
	pending_label = ""
	_update_model()
	if active:
		_focus()
		_refresh()

func _flip() -> void:
	front = not front
	pending_label = ""
	_update_model()
	_focus()
	_refresh("철판 앞면을 보고 있습니다." if front else "뒷면 보기입니다. 체결과 분리는 앞면에서 합니다.")

func _toggle_remove() -> void:
	removing = not removing
	pending_label = ""
	_refresh()

func _toggle_labels() -> void:
	if not front:
		return
	label_tool = not label_tool
	pending_label = ""
	removing = false
	_refresh()

static func label_ids() -> Array:
	return HOLES.keys() + LABEL_EXTRA.keys()

static func label_owner(id: String) -> String:
	return LABEL_EXTRA[id][0] if id in LABEL_EXTRA else id

static func label_text(id: String) -> String:
	return LABEL_EXTRA[id][1] if id in LABEL_EXTRA else HOLES[id][3]

static func label_eligible(hmi: Dictionary, id: String) -> bool:
	var owner := label_owner(id)
	return hmi.get(owner, false) == true if owner == "touch" else hmi.get(owner, 0) > 0

static func label_count(hmi: Dictionary) -> int:
	if hmi.has("label_sites"):
		return hmi.label_sites.size()
	return LABEL_TOTAL if hmi.get("labels", hmi.mounted) else 0

func _select_label_at(point: Vector2) -> void:
	pending_label = ""
	for id: String in label_rects:
		if not label_rects[id].grow(2.5).has_point(point):
			continue
		if not label_eligible(state, id):
			_refresh("해당 기구를 먼저 끼우세요.")
			return
		if removing:
			var updated: Dictionary = state.label_sites.duplicate()
			if not updated.erase(id):
				_refresh("이 자리에 견출지가 없습니다.")
				return
			_change("label_sites", updated, "견출지를 떼었습니다.")
			return
		if state.label_sites.has(id):
			_refresh("이미 견출지가 붙어 있습니다. X로 분리할 수 있습니다.")
			return
		pending_label = id
		label_options.select(0)
		_refresh("이 자리에 붙일 견출지 글자를 고르세요.")
		return
	_refresh("기구 바로 아래를 누르세요. SS 방향 글자는 손잡이 위 좌우에 붙입니다.")

func _apply_label_option(index: int) -> void:
	if pending_label.is_empty() or index <= 0:
		return
	var text := label_options.get_item_text(index)
	if text != label_text(pending_label):
		label_options.select(0)
		_refresh("이 자리에 맞는 견출지 글자를 다시 고르세요.")
		mistake.emit("label", "%s 자리에 ‘%s’ 견출지를 골랐습니다." % [label_text(pending_label), text])
		return
	var updated: Dictionary = state.label_sites.duplicate()
	updated[pending_label] = text
	pending_label = ""
	_change("label_sites", updated, "%s 견출지를 붙였습니다." % text)

func _update_model() -> void:
	panel.position = MOUNTED_BASE if state.mounted else LOOSE_BASE
	panel.rotation_degrees.x = 0.0 if state.mounted else (-90.0 if front else 90.0)
	panel.get_node("TouchPanel").visible = state.touch
	for key in HOLES:
		panel.get_node("Body_" + key).visible = state[key] > 0
		panel.get_node("Ring_" + key).visible = state[key] == 2
	panel.get_node("EmergencyCap").visible = state.cap
	panel.get_node("Labels").hide()
	for id: String in labels_3d:
		labels_3d[id].visible = state.label_sites.has(id)

func _build_individual_labels(theme: Theme) -> void:
	for id: String in HOLES:
		var hole: Array = HOLES[id]
		label_rects[id] = Rect2(hole[0] - 12.0, hole[1] + 18.0, 24.0, 8.5)
	var selector: Array = HOLES.v3
	label_rects.ss_manual = Rect2(selector[0] - 29.0, selector[1] - 19.0, 15, 7)
	label_rects.ss_auto = Rect2(selector[0] + 14.0, selector[1] - 19.0, 15, 7)
	label_rects.hmi = Rect2(HMI_CUT.get_center().x - 12.0, HMI_CUT.end.y + 11.0, 24.0, 8.5)
	for id: String in label_rects:
		var rect: Rect2 = label_rects[id]
		var anchor := Node3D.new()
		var center := rect.get_center()
		anchor.position = Vector3(center.x - DRAWING_CENTER.x, DRAWING_CENTER.y - center.y, 2.0) * .001
		panel.add_child(anchor)
		labels_3d[id] = anchor
		TaskEquipmentMesh.block(anchor, Vector3.ZERO, Vector3(rect.size.x, rect.size.y, .30) * .001, Color("#ece8d7"))
		var text := Label3D.new()
		text.text = label_text(id)
		text.font = theme.default_font
		text.font_size = 64
		text.pixel_size = .000073
		text.modulate = Color("#161c20")
		text.outline_size = 0
		text.position.z = .00022
		anchor.add_child(text)
		label_guides[id] = TaskEquipmentMesh.block(panel, anchor.position, Vector3(rect.size.x, rect.size.y, .16) * .001, Color("#e7b667"))
		label_guides[id].hide()

func _focus() -> void:
	camera.target = panel.global_position
	camera.pitch = 0.23 if state.mounted else 1.24
	camera.yaw = 0.08 if not state.mounted or front else PI
	camera.distance = 0.58
	camera.update_transform()

func _build_guides() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ffbf69")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0165
	ring.outer_radius = 0.0180
	ring.rings = 28
	ring.ring_segments = 6
	for key in HOLES:
		var mesh := MeshInstance3D.new()
		mesh.mesh = ring
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.rotation_degrees.x = 90.0
		var hole: Array = HOLES[key]
		mesh.position = Vector3((hole[0] - DRAWING_CENTER.x) * 0.001,
			(DRAWING_CENTER.y - hole[1]) * 0.001, 0.0017)
		panel.add_child(mesh)
		guides[key] = mesh
	touch_guide = Node3D.new()
	panel.add_child(touch_guide)
	var center := (HMI_CUT.get_center() - DRAWING_CENTER) * .001
	var half := HMI_CUT.size * .0005
	touch_guide.position = Vector3(center.x, -center.y, .0017)
	for side in [-1, 1]:
		TaskEquipmentMesh.create(touch_guide, Vector3(side * half.x, 0, 0),
			_guide_edge(Vector3(.002, 2.0 * half.y, .0005)), Color("#ffbf69")).material_override = material
		TaskEquipmentMesh.create(touch_guide, Vector3(0, side * half.y, 0),
			_guide_edge(Vector3(2.0 * half.x, .002, .0005)), Color("#ffbf69")).material_override = material

func _guide_edge(size: Vector3) -> BoxMesh:
	var edge := BoxMesh.new()
	edge.size = size
	return edge

func _build_controls(theme: Theme) -> void:
	ui.layer = 3
	add_child(ui)
	var card := PanelContainer.new()
	material_card = card
	card.position = Vector2(6, TaskWorkshopTheme.BODY_TOP)
	card.custom_minimum_size.x = 298
	card.theme = theme
	card.theme_type_variation = "SidePane"
	ui.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	card.add_child(rows)
	var title := Label.new()
	title.text = "재료함 · 조작판"
	title.add_theme_font_size_override("font_size", 18)
	rows.add_child(title)
	counts_label = Label.new()
	counts_label.add_theme_color_override("font_color", TaskWorkshopTheme.SUCCESS)
	rows.add_child(counts_label)
	var stock := GridContainer.new()
	stock.columns = 2
	stock.add_theme_constant_override("h_separation", 5)
	stock.add_theme_constant_override("v_separation", 4)
	rows.add_child(stock)
	for key in STOCK:
		var button := _button(stock, "", select_part.bind(key))
		button.theme_type_variation = "MaterialAction"
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		stock_buttons[key] = button

	rows.add_child(HSeparator.new())
	var tools := HBoxContainer.new()
	rows.add_child(tools)
	face_button = _button(tools, "", _flip)
	remove_button = _button(tools, "", _toggle_remove)
	mount_button = _button(rows, "", toggle_mount)
	mount_button.theme_type_variation = "PrimaryAction"
	labels_button = _button(rows, "견출지 공구", _toggle_labels)
	label_options = OptionButton.new()
	label_options.add_item("붙일 견출지 글자 선택")
	for id: String in label_ids():
		label_options.add_item(label_text(id))
	label_options.item_selected.connect(_apply_label_option)
	rows.add_child(label_options)
	var navigation := HBoxContainer.new()
	rows.add_child(navigation)
	_button(navigation, "되돌리기 Z", undo)
	_button(navigation, "작업실 H", exit_requested.emit)
	status_label = Label.new()
	status_label.custom_minimum_size = Vector2(238, 43)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", TaskWorkshopTheme.AMBER)
	rows.add_child(status_label)

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _refresh(message := "") -> void:
	if not selected.is_empty() and remaining(selected) == 0:
		selected = ""
	var body_count := 0
	for key in HOLES:
		body_count += int(state[key] > 0)
	counts_label.text = "본체 %d/10 · 링 %d/10" % [body_count, 10 - remaining("ring")]
	for key in STOCK:
		var button: Button = stock_buttons[key]
		var count := remaining(key)
		button.text = "%s  ·  %d" % [STOCK[key][0], count]
		button.disabled = count == 0 or state.mounted
		button.set_pressed_no_signal(key == selected and not removing)
	labels_button.disabled = not front
	labels_button.text = "견출지 공구 · %d/13%s" % [label_count(state), " · 사용 중" if label_tool else ""]
	label_options.visible = label_tool and front and not pending_label.is_empty()
	for id: String in label_guides:
		label_guides[id].visible = show_placement_guides and active and front and label_tool and not removing and (
			label_eligible(state, id) and not state.label_sites.has(id))
	for key in guides:
		var matches: bool = (selected == HOLES[key][2] and state[key] == 0
			or selected == "ring" and state[key] == 1
			or selected == "cap" and key == "h6" and state.h6 == 2)
		guides[key].visible = show_placement_guides and active and front and not removing and not state.mounted and matches
	touch_guide.visible = show_placement_guides and active and front and selected == "touch" and not state.touch and not state.mounted
	face_button.text = "뒷면 보기 T" if front else "앞면 보기 T"
	remove_button.text = "조립으로 X" if removing else "분해 X"
	mount_button.text = "지지대에서 분리 F" if state.mounted else "지지대에 부착 F"
	if not message.is_empty():
		status_label.text = message
	elif label_tool:
		status_label.text = "떼어낼 견출지를 누르세요." if removing else "붙일 자리를 누르고 맞는 글자를 고르세요."
	elif state.mounted:
		status_label.text = "조립 완료. 뒷면을 보거나 지지대에서 분리할 수 있습니다."
	elif removing:
		status_label.text = "앞면에서 부품을 눌러 분리하세요."
	elif not selected.is_empty():
		status_label.text = "%s · 끼울 자리를 누르세요." % STOCK[selected][0]
	else:
		status_label.text = "철판에 끼울 부품을 재료함에서 고르세요."
