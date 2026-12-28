class_name TaskPanelWork
extends Node3D

signal station_changed
signal drill_without_gloves
signal hardware_changed
signal mistake(code: String, text: String)

const MM := 0.001
const HOLES := [Vector2(640, 66), Vector2(640, 214)]
const FRAME_HOLES := 27
const JUNCTIONS := 8
const SHORT_CHANNEL := preload("res://assets/sculta/channel_500.glb")
const LONG_CHANNEL := preload("res://assets/sculta/channel_575.glb")
const RAILS := [
	[6, [["MCB"], ["FS1"], ["FS2"], ["SMPS"], ["PLC", "POS"]]],
	[7, [["R1", "R2", "R3", "R4", "R5", "R6"], ["T1", "T2", "T3"], ["XTB1"]]],
	[8, [["TB"], ["XTB2"]]],
]
const CLAMP_AT := [Vector2(8, 36), Vector2(8, 564), Vector2(752, 36), Vector2(752, 564)]
const TOOLS := [
	["mark", "빨간 펜 · 덕트 여백"], ["tape", "양면테이프"], ["frame", "덕트·찬넬 설치"],
	["measure", "자 · 서보 구멍 표시"], ["drill", "드릴"], ["fasten", "M4 나사 체결"],
	["device", "기구 장착"], ["unfit", "기구 분리"], ["stopper", "스토퍼"], ["insert", "퓨즈·릴레이·타이머"],
	["cover", "덕트 덮개"], ["tb_cover", "단자대 보호 커버"], ["clamp", "퀵그립 클램프"],
	["junction", "손 · 덕트 이음부 작업"],
]

var plate: Node3D
var model: Node3D
var entries: Dictionary
var frame_rects: Array[Rect2] = []
var frame_points: Array[Vector2] = []
var junction_sites: Array[Rect2] = []
var drill_guides: Array[MeshInstance3D] = []
var joint_guides: Array[MeshInstance3D] = []
var show_fabrication_guides := true
var device_rects: Dictionary = {}
var stopper_targets: Array[Dictionary] = []
var markers: Dictionary = {}
var inserts: Dictionary = {}
var state := {"stage": 0, "gloves": false, "detailed": true}
var history: Array[Dictionary] = []
var started := false
var controls: VBoxContainer
var tool_list: OptionButton
var feedback: Label
var progress: Label
var gloves_button: Button
var move_button: Button
var active := false
var transport_allowed: Callable
var unplugged_device: Callable
var wire_lines: MeshInstance3D
var wire_highlight: MeshInstance3D
var wire_paths: Dictionary = {}
var wire_colors: Dictionary = {}
var wire_budgets: Dictionary = {}
var operator_tucked := false
var shaped_wires: Dictionary = {}
var wire_rects: Array[Rect2] = []
var dressing: TaskDuctDress
var dress_ends: Dictionary = {}
var dress_loops: Dictionary = {}
var pending_ducts: Dictionary = {}
var dress_mesh: MeshInstance3D
var wire_dress: Dictionary = {}
var wire_bundle_meshes: Node3D
var tb_cover: MeshInstance3D
var drag_mesh: MeshInstance3D
var drag_preview_points: Dictionary = {}
var drag_preview_elapsed := 0.0
var drag_wire: TaskWireDrag
var drag_key := ""
var drag_sections: Dictionary = {}
var drag_bundle: TaskWireBundleDrag
var drag_bundle_index := -1
var drag_bundle_lead := 0
var drag_bundle_marker: Node3D
var drag_bundle_preview: Dictionary = {}
var clearance: StaticBody3D

func setup(at: Node3D, panel_model: Node3D, devices: Dictionary, frames: Array, card: VBoxContainer) -> void:
	plate = at
	model = panel_model
	entries = devices
	controls = card
	for frame in frames:
		frame_rects.append(Rect2(frame.x, frame.y, frame.w, frame.h))
		if frame.type == "duct":
			wire_rects.append(Rect2(frame.x * MM, frame.y * MM, frame.w * MM, frame.h * MM))
	_apply_channel_meshes()
	TaskWorkshopFinish.finish_model(model, {"Light polymer": "wiring_duct"})
	dressing = TaskDuctDress.new(wire_rects)
	_build_fabrication_sites()
	for id in entries:
		var entry: Dictionary = entries[id]
		var size: Array = entry.definition.outline_mm
		device_rects[id] = Rect2(Vector2(entry.anchor.position.x, entry.anchor.position.z) / MM,
			Vector2(size[0], size[1]))
		_register_inserts(id, entry)
	var terminal_strip: Node3D = entries.TB.anchor
	tb_cover = TaskEquipmentMesh.block(terminal_strip, Vector3(.174, .028, .021),
		Vector3(.350, .004, .042), Color("#8caeba72"))
	tb_cover.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tb_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_stoppers()
	_build_markers()
	_build_ui()
	wire_lines = MeshInstance3D.new()
	wire_lines.mesh = ImmediateMesh.new()
	wire_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var insulation := StandardMaterial3D.new()
	insulation.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	insulation.vertex_color_use_as_albedo = true
	wire_lines.material_override = insulation
	plate.add_child(wire_lines)
	wire_highlight = MeshInstance3D.new()
	wire_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var highlight := StandardMaterial3D.new()
	highlight.albedo_color = Color("#f5b25a")
	wire_highlight.material_override = highlight
	wire_lines.add_child(wire_highlight)
	dress_mesh = MeshInstance3D.new()
	dress_mesh.mesh = ImmediateMesh.new()
	dress_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dress_ink := StandardMaterial3D.new()
	dress_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dress_ink.vertex_color_use_as_albedo = true
	dress_mesh.material_override = dress_ink
	wire_lines.add_child(dress_mesh)
	drag_mesh = MeshInstance3D.new()
	drag_mesh.material_override = highlight
	drag_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire_lines.add_child(drag_mesh)
	set_physics_process(false)
	wire_bundle_meshes = Node3D.new()
	wire_lines.add_child(wire_bundle_meshes)
	var footprint := BoxShape3D.new()
	footprint.size = Vector3(.760, .020, .600)
	var shape := CollisionShape3D.new()
	shape.shape = footprint
	shape.position = Vector3(.380, .006, .300)
	clearance = StaticBody3D.new()
	clearance.collision_mask = 0
	clearance.add_child(shape)
	plate.add_child(clearance)
	set_active(false)

func _apply_channel_meshes() -> void:
	var short_channel := SHORT_CHANNEL.instantiate()
	var long_channel := LONG_CHANNEL.instantiate()
	var short_mesh: Mesh = short_channel.get_node("rail").mesh
	var long_mesh: Mesh = long_channel.get_node("rail").mesh
	var finish := TaskWorkshopFinish.surface("din_rail")
	for row in RAILS:
		var index: int = row[0]
		var rect := frame_rects[index]
		var rail: MeshInstance3D = model.get_node("Frame_%d" % index)
		rail.mesh = short_mesh if index == 6 else long_mesh
		rail.material_override = finish
		rail.transform = Transform3D(Basis.IDENTITY, Vector3(rect.position.x, 0.0, rect.get_center().y) * MM)
	short_channel.free()
	long_channel.free()

func _build_fabrication_sites() -> void:
	for frame in frame_rects:
		var horizontal := frame.size.x > frame.size.y
		var length := frame.size.x if horizontal else frame.size.y
		var transverse := frame.size.y / 2 if horizontal else frame.size.x / 2
		for distance in [30.0, length / 2, length - 30.0]:
			frame_points.append(frame.position + (Vector2(distance, transverse) if horizontal else Vector2(transverse, distance)))
	for row in range(2, 6):
		var transverse := frame_rects[row]
		for side in range(2):
			var edge := frame_rects[0].end.x - 6.5 if side == 0 else frame_rects[1].position.x
			junction_sites.append(Rect2(edge, transverse.position.y, 6.5, transverse.size.y))
	for point in frame_points:
		drill_guides.append(_site_ring(point, 5.5, .005))
	for site in junction_sites:
		joint_guides.append(_site_ring(site.get_center(), 7.0, .020))

func _site_ring(point: Vector2, radius: float, height: float) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.inner_radius = (radius - .7) * MM
	ring.outer_radius = radius * MM
	ring.rings = 14
	ring.ring_segments = 5
	var marker := TaskEquipmentMesh.create(plate, Vector3(point.x * MM, height, point.y * MM), ring, Color("#df8d37"))
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.hide()
	return marker

func _register_inserts(id: String, entry: Dictionary) -> void:
	var anchor: Node3D = entry.anchor
	if entry.kind == "fuse":
		for index in range(2):
			inserts["%s_%d" % [id, index]] = anchor.get_node("Fuse_%d" % index)
		if id == "FS1":
			var scorch := TaskEquipmentMesh.round_part(anchor, Vector3(.009, .036, .039), .0034, .022, Color("#35251f"))
			scorch.rotation.x = PI / 2.0
			markers["burnt_FS1_0"] = scorch
	elif entry.kind in ["relay", "timer"]:
		inserts[id] = anchor.get_node("Insert")

func _build_stoppers() -> void:
	for rail in RAILS:
		var rect := frame_rects[rail[0]]
		for group in rail[1]:
			var first: Rect2 = device_rects[group.front()]
			var last: Rect2 = device_rects[group.back()]
			for x in [first.position.x - 4, last.end.x + 4]:
				var site := Vector2(x, rect.get_center().y)
				var key := "stop_%d" % stopper_targets.size()
				stopper_targets.append({"key": key, "group": group, "site": site})
				markers[key] = TaskEquipmentMesh.stopper(plate, _world_mm(site, 3.6))

func _build_markers() -> void:
	for i in range(6):
		var frame := frame_rects[i]
		var point := frame.get_center()
		var along_x := frame.size.x > frame.size.y
		var size := Vector3(frame.size.x, 0.32, .7) if along_x else Vector3(.7, .32, frame.size.y)
		point += Vector2(0, frame.size.y / 2 + 1.4) if along_x else Vector2(frame.size.x / 2 + 1.4, 0)
		markers["mark_%d" % i] = TaskEquipmentMesh.block(plate, _world_mm(point, .17), size * MM, Color("#b53238"))
	for i in range(2):
		var center := _world_mm(HOLES[i], .15)
		markers["measure_%d" % i] = TaskEquipmentMesh.block(plate, center, Vector3(.008, .0004, .001), Color("#a92c35"))
		markers["fasten_%d" % i] = TaskEquipmentMesh.round_part(plate, _world_mm(HOLES[i], 3), .0038, .002, Color("#a7b1b6"))
	for i in range(CLAMP_AT.size()):
		markers["clamp_%d" % i] = TaskEquipmentMesh.clamp(plate, _world_mm(CLAMP_AT[i], 0), -1.0 if i < 2 else 1.0)

func _build_ui() -> void:
	var title := Label.new()
	title.text = "제어판 조립"
	title.add_theme_font_size_override("font_size", 20)
	controls.add_child(title)
	progress = Label.new()
	controls.add_child(progress)
	tool_list = OptionButton.new()
	tool_list.focus_mode = Control.FOCUS_NONE
	for tool in TOOLS:
		tool_list.add_item(tool[1])
	tool_list.item_selected.connect(func(_index: int) -> void: _refresh_fabrication_guides())
	controls.add_child(tool_list)
	gloves_button = _button("장갑 착용", _toggle_gloves)
	move_button = _button("", move_panel)
	_button("되돌리기 Z", undo)
	feedback = Label.new()
	feedback.custom_minimum_size.x = 230
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(feedback)

func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	controls.add_child(button)
	return button

func set_active(enabled: bool) -> void:
	active = enabled
	controls.get_parent().visible = enabled
	_refresh_models()
	_refresh()

func click(camera: Camera3D, point: Vector2) -> void:
	var ray := camera.project_ray_origin(point)
	var start := plate.to_local(ray)
	var end := plate.to_local(ray + camera.project_ray_normal(point) * 4)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_segment(start, end)
	if hit == null:
		return
	var at := Vector2(hit.x, hit.z) / MM
	apply_tool(TOOLS[tool_list.selected][0], at)

func apply_tool(tool: String, at: Vector2) -> void:
	var message := "선택한 공구가 닿을 위치를 누르세요."
	match tool:
		"mark", "tape", "frame":
			if state.stage != 0:
				message = "바닥 나무판 위에서 철판을 제작하세요."
			else:
				message = _fit_frame(tool, at)
		"measure", "drill", "fasten":
			if state.stage != 0:
				message = "바닥 나무판 위에서 서보 구멍을 가공하세요."
			else:
				message = _fit_fastener(tool, at)
		"junction":
			message = _fit_junction(at) if state.stage == 0 else "기구를 달기 전에 이음부를 가공하세요."
		"device", "unfit", "stopper", "insert", "cover", "tb_cover":
			if state.stage != 1:
				message = "기구와 덮개는 작업 책상에서 설치하세요."
			else:
				message = _fit_equipment(tool, at)
		"clamp":
			if state.stage != 2:
				message = "로봇 옆면으로 철판을 옮긴 뒤 고정하세요."
			else:
				for i in range(CLAMP_AT.size()):
					if at.distance_to(CLAMP_AT[i]) < 29:
						_toggle("clamp_%d" % i)
						message = "클램프 %d/4개 고정" % _count("clamp_", 4)
						break
	_refresh(message)

func _fit_frame(tool: String, at: Vector2) -> String:
	for i in range(frame_rects.size()):
		if not frame_rects[i].has_point(at):
			continue
		if tool == "mark" and i >= 6:
			return "덕트를 댈 자리를 표시하세요."
		if tool == "frame":
			if not _has("tape_%d" % i) or (i < 6 and not _has("mark_%d" % i)):
				return "덕트 여백을 표시하고 부품 뒷면에 양면테이프를 붙이세요."
		elif _has("frame_%d" % i):
			return "이미 설치한 부품입니다."
		_change("%s_%d" % [tool, i], true)
		return {"mark": "덕트 여백 표시 완료", "tape": "양면테이프 부착 완료", "frame": "덕트·찬넬 설치 완료"}[tool]
	return "철판의 덕트 또는 찬넬 자리를 누르세요."

func _fit_fastener(tool: String, at: Vector2) -> String:
	for i in range(HOLES.size()):
		if at.distance_to(HOLES[i]) > 16.0:
			continue
		if tool == "drill" and (not _has("measure_%d" % i) or not state.gloves):
			if not state.gloves:
				drill_without_gloves.emit()
			return "자리를 표시하고 장갑을 착용하세요."
		if tool == "fasten" and not _has("drill_%d" % i):
			return "구멍을 가공한 뒤 M4 나사를 체결하세요."
		_change("%s_%d" % [tool, i], true)
		return {"measure": "서보 고정 구멍 표시", "drill": "서보 구멍 가공 완료", "fasten": "M4 나사 체결 완료"}[tool]
	if tool == "measure":
		return "서보 위·아래의 고정 구멍 위치를 누르세요."
	for i in range(frame_points.size()):
		if at.distance_to(frame_points[i]) > 12.0:
			continue
		if not _has("frame_%d" % floori(float(i) / 3)):
			return "먼저 해당 덕트나 찬넬을 붙이세요."
		if tool == "drill":
			if not state.gloves:
				drill_without_gloves.emit()
				return "드릴을 쓰기 전에 장갑을 착용하세요."
			if _has("frame_drill_%d" % i):
				return "이미 가공한 구멍입니다."
			_change("frame_drill_%d" % i, true)
			return "프레임 구멍 %d/27곳 가공" % _count("frame_drill_", FRAME_HOLES)
		if not _has("frame_drill_%d" % i):
			return "먼저 이 자리에 드릴로 구멍을 뚫으세요."
		if _has("frame_bolt_%d" % i):
			return "이미 볼트를 체결했습니다."
		_change("frame_bolt_%d" % i, true)
		return "프레임 M4 볼트 %d/27개 체결" % _count("frame_bolt_", FRAME_HOLES)
	return "덕트·찬넬의 양끝과 가운데 또는 서보 자리를 누르세요."

func _fit_junction(at: Vector2) -> String:
	for i in range(junction_sites.size()):
		if not junction_sites[i].grow(5.0).has_point(at):
			continue
		var row := floori(float(i) / 2) + 2
		if not _has("frame_%d" % (i % 2)) or not _has("frame_%d" % row):
			return "가로와 세로 덕트를 먼저 붙이세요."
		if _count("frame_bolt_", FRAME_HOLES) != FRAME_HOLES:
			return "덕트·찬넬을 M4 볼트로 먼저 고정하세요."
		if _has("junction_%d" % i):
			return "이미 열린 이음부입니다."
		_change("junction_%d" % i, true)
		return "이음부 %d/8곳을 열었습니다." % _count("junction_", JUNCTIONS)
	return "가로 덕트가 만나는 세로 덕트 안쪽 벽을 누르세요."

func _fit_equipment(tool: String, at: Vector2) -> String:
	if tool == "tb_cover":
		if not _has("TB") or not device_rects.TB.has_point(at):
			return "설치한 단자대를 누르세요."
		if not _has("tb_cover") and _manual_wire_blocks(_tb_cover_box()):
			return "정리한 전선이 단자대 커버 자리를 지나갑니다."
		_toggle("tb_cover")
		return "단자대 보호 커버를 씌웠습니다." if _has("tb_cover") else "단자대 보호 커버를 벗겼습니다."
	if tool == "cover":
		for i in range(6):
			if frame_rects[i].has_point(at):
				if not _has("cover_%d" % i) and pending_ducts.has(i):
					return "이 덕트로 들어갈 전선 %d가닥을 선 정리(J)로 마무리하세요." % pending_ducts[i]
				if not _has("cover_%d" % i) and _manual_wire_blocks(_duct_lid_box(wire_rects[i])):
					return "정리한 전선이 덮개 자리를 지나갑니다. 전선을 옮긴 뒤 덮으세요."
				_toggle("cover_%d" % i)
				return "덕트 덮개 상태를 바꿨습니다."
		return "덮을 덕트를 누르세요."
	if tool == "stopper":
		for stop in stopper_targets:
			if at.distance_to(stop.site) < 9:
				for id in stop.group:
					if not _has(id):
						return "이 기구 묶음을 장착한 뒤 양끝을 고정하세요."
				_toggle(stop.key)
				return "스토퍼 상태를 바꿨습니다."
		return "찬넬 위 기구 묶음의 양끝을 누르세요."
	for id in device_rects:
		var rect: Rect2 = device_rects[id]
		if not rect.has_point(at):
			continue
		if tool == "device":
			if id == "PLC" or id == "POS":
				_change("PLC", true)
				_change("POS", true, false)
				return "PLC와 위치결정 카드를 함께 장착했습니다."
			_change(id, true)
			return "%s 장착 완료" % id
		if not _has(id):
			return "먼저 홀더 또는 소켓을 설치하세요."
		if tool == "unfit":
			return _unfit_device(id)
		var insert := str(id)
		if entries[id].kind == "fuse":
			insert += "_0" if at.x < rect.get_center().x else "_1"
		if insert not in inserts:
			mistake.emit("socket", "%s에는 퓨즈·릴레이·타이머를 삽입할 소켓이 없습니다." % id)
			break
		var burnt := insert == "FS1_0" and _has("burnt_FS1_0")
		_toggle("insert_" + insert)
		if burnt:
			return "그을린 5A 퓨즈를 뺐습니다. 빈 홀더를 눌러 새 퓨즈를 끼우세요."
		return "%s 꽂기·분리 완료" % id
	return "설치할 기구 자리 또는 퓨즈 홀더·소켓을 누르세요."

func _unfit_device(id: String) -> String:
	if id == "TB" and _has("tb_cover"):
		return "단자대 보호 커버를 먼저 벗기세요."
	var group := ["PLC", "POS"] if id in ["PLC", "POS"] else [id]
	for item in group:
		if unplugged_device.is_valid() and not unplugged_device.call(item):
			return "기구에 연결된 선을 먼저 분리하세요."
		for insert in inserts:
			if (insert == item or insert.begins_with(item + "_")) and _has("insert_" + insert):
				return "퓨즈나 본체를 홀더·소켓에서 먼저 빼세요."
	for stop in stopper_targets:
		if id in stop.group and _has(stop.key):
			return "양끝 스토퍼를 먼저 풀어 주세요."
	for i in range(group.size()):
		_change(group[i], false, i == 0)
	return "%s 분리 완료" % id

func fabrication_ready() -> bool:
	return _count("frame_", 9) == 9 and _count("fasten_", 2) == 2 and (
		_count("frame_bolt_", FRAME_HOLES) == FRAME_HOLES and _count("junction_", JUNCTIONS) == JUNCTIONS)

func devices_fitted() -> bool:
	return not entries.is_empty() and _count_devices() == entries.size() and _count("stop_", stopper_targets.size()) == stopper_targets.size()

func move_panel() -> void:
	if state.stage == 0:
		if not fabrication_ready():
			_refresh("프레임 볼트 27개, 서보 고정 2곳, 덕트 이음부 8곳을 마무리하세요.")
			return
		_change("stage", 1)
		_select("device")
	elif state.stage == 1:
		if not devices_fitted():
			_refresh("기구와 스토퍼를 모두 설치하세요.")
			return
		if not pending_ducts.is_empty():
			_refresh("제어판을 옮기기 전에 선 정리(J)를 마치세요.")
			return
		if transport_allowed.is_valid() and not transport_allowed.call():
			_refresh("동작 검사에서 기구를 확인한 뒤 플러그와 외부선을 분리하세요.")
			return
		_change("stage", 2)
		_select("clamp")
	else:
		if _count("clamp_", 4) > 0:
			_refresh("네 자리의 클램프를 모두 풀고 철판을 옮기세요.")
			return
		_change("stage", 1)
	station_changed.emit()
	_refresh()

func equipment_installed() -> bool:
	if not devices_fitted():
		return false
	for id in inserts:
		if not _has("insert_" + id):
			return false
	return true

func _toggle_gloves() -> void:
	_change("gloves", not state.gloves)
	_refresh()

func undo() -> void:
	if history.is_empty():
		return
	var previous_stage: int = state.stage
	var undone := state
	state = history.pop_back()
	for key in undone:
		if _affects_check(key) and undone[key] != state.get(key, false):
			hardware_changed.emit()
			break
	if state.stage != previous_stage:
		station_changed.emit()
	_refresh_models()
	_refresh("직전 조작을 되돌렸습니다.")

func _has(key: String) -> bool:
	return state.get(key, false) == true

func _toggle(key: String) -> void:
	_change(key, not _has(key))

func _change(key: String, value: Variant, save_undo := true) -> void:
	if state.get(key, false) == value:
		return
	if save_undo:
		history.append(state.duplicate())
	started = true
	state[key] = value
	if key == "insert_FS1_0" and value == false:
		state.erase("burnt_FS1_0")
	if _affects_check(key):
		hardware_changed.emit()
	_refresh_models()

func _affects_check(key: String) -> bool:
	return key in entries or key.begins_with("insert_") or key.begins_with("stop_") or key == "burnt_FS1_0"

func restore(saved: Dictionary) -> void:
	state.assign(saved)
	state.stage = int(state.stage)
	if not saved.has("detailed") and state.stage > 0:
		for i in range(FRAME_HOLES):
			if _has("frame_%d" % floori(float(i) / 3)):
				state["frame_drill_%d" % i] = true
				state["frame_bolt_%d" % i] = true
		if _count("frame_bolt_", FRAME_HOLES) == FRAME_HOLES:
			for i in range(JUNCTIONS):
				state["junction_%d" % i] = true
	state.detailed = true
	history.clear()
	started = state.size() > 3 or state.gloves or state.stage > 0
	_select(["mark", "device", "clamp"][state.stage])
	_refresh_models()
	station_changed.emit()

func valid_state(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("gloves") is bool:
		return false
	var stage: Variant = saved.get("stage")
	if (not stage is int and not stage is float) or int(stage) != stage or int(stage) not in [0, 1, 2]:
		return false
	if saved.has("detailed") and saved.detailed != true:
		return false
	var keys := markers.keys() + entries.keys()
	keys.append("tb_cover")
	for marker in inserts:
		keys.append("insert_" + marker)
	for i in range(frame_rects.size()):
		keys.append("frame_%d" % i)
		keys.append("tape_%d" % i)
		if i < 6:
			keys.append("cover_%d" % i)
	for i in range(HOLES.size()):
		keys.append("drill_%d" % i)
	for i in range(FRAME_HOLES):
		keys.append("frame_drill_%d" % i)
		keys.append("frame_bolt_%d" % i)
		if saved.get("frame_bolt_%d" % i, false) and not saved.get("frame_drill_%d" % i, false):
			return false
		if saved.get("frame_drill_%d" % i, false) and not saved.get("frame_%d" % floori(float(i) / 3), false):
			return false
	for i in range(JUNCTIONS):
		keys.append("junction_%d" % i)
		if saved.get("junction_%d" % i, false) and (
			not saved.get("frame_%d" % (i % 2), false) or not saved.get("frame_%d" % (floori(float(i) / 2) + 2), false)):
			return false
	for key in saved:
		if key not in ["stage", "gloves", "detailed"] and (key not in keys or not saved[key] is bool):
			return false
	return not saved.get("burnt_FS1_0", false) or saved.get("insert_FS1_0", false)

func _count(prefix: String, total: int) -> int:
	var count := 0
	for i in range(total):
		count += int(_has("%s%d" % [prefix, i]))
	return count

func _count_devices() -> int:
	var count := 0
	for id in entries:
		count += int(_has(id))
	return count

func _world_mm(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x, height, point.y) * MM

func _select(tool: String) -> void:
	for i in range(TOOLS.size()):
		if TOOLS[i][0] == tool:
			tool_list.select(i)
			_refresh_fabrication_guides()
			return

func _refresh_models() -> void:
	clearance.collision_layer = 4 if active and state.stage < 2 else 0
	wire_lines.visible = active and state.stage > 0
	for i in range(frame_rects.size()):
		model.get_node("Frame_%d" % i).visible = not active or _has("frame_%d" % i)
		if i < 6:
			model.get_node("Cover_%d" % i).visible = active and _has("cover_%d" % i)
	for i in range(frame_points.size()):
		var fitted := not active or _has("frame_%d" % floori(float(i) / 3))
		var drilled := active and _has("frame_drill_%d" % i)
		model.get_node("SheetBlank_%d" % i).visible = not drilled
		model.get_node("FrameBlank_%d" % i).visible = fitted and not drilled
		model.get_node("FrameBolt_%d" % i).visible = active and _has("frame_bolt_%d" % i)
	for i in range(junction_sites.size()):
		model.get_node("Junction_%d" % i).visible = not active or (_has("frame_%d" % (i % 2)) and not _has("junction_%d" % i))
	for id in entries:
		var installed := not active or _has(id)
		var entry: Dictionary = entries[id]
		entry.anchor.visible = installed
		entry.occluder.collision_layer = 16 if installed else 0
		entry.terminal_housing.collision_layer = 8 if installed and not (id == "TB" and active and _has("tb_cover")) else 0
	tb_cover.visible = active and _has("tb_cover")
	for id in inserts:
		inserts[id].visible = not active or _has("insert_" + id)
	for key in markers:
		markers[key].visible = active and _has(key)
	for i in range(HOLES.size()):
		model.get_node("DrillBlank_%d" % i).visible = not active or not _has("drill_%d" % i)
		if _has("drill_%d" % i):
			markers["measure_%d" % i].hide()
	_refresh_fabrication_guides()

func _refresh_fabrication_guides() -> void:
	var enabled: bool = show_fabrication_guides and active and state.stage == 0
	var tool: String = TOOLS[tool_list.selected][0]
	for i in range(drill_guides.size()):
		var available := _has("frame_%d" % floori(float(i) / 3))
		var drilled := _has("frame_drill_%d" % i)
		drill_guides[i].visible = enabled and available and (
			(tool == "drill" and not drilled) or (tool == "fasten" and drilled and not _has("frame_bolt_%d" % i)))
	for i in range(joint_guides.size()):
		joint_guides[i].visible = enabled and tool == "junction" and not _has("junction_%d" % i) and (
			_has("frame_%d" % (i % 2)) and _has("frame_%d" % (floori(float(i) / 2) + 2)))

func draw_wires(wires: Array, wiring: TaskWiringSetup) -> void:
	if drag_wire != null:
		_clear_drag()
	operator_tucked = wiring.hmi_band.tucked
	wire_paths.clear()
	wire_colors.clear()
	wire_budgets.clear()
	shaped_wires.clear()
	dress_ends.clear()
	dress_loops.clear()
	pending_ducts.clear()
	wire_dress = wiring.dress
	for i in range(wires.size()):
		var ends: Array = wires[i]
		if ends[0].begins_with("OP.") and ends[1].begins_with("OP."):
			continue
		var key := TaskWiringSetup.edge(ends[0], ends[1])
		var lane := posmod(key.hash(), 231)
		var a := _wire_contact(ends[0], lane)
		var b := _wire_contact(ends[1], lane)
		if not a.is_finite() or not b.is_finite():
			continue
		var corners := _wire_route(a, b, lane, wiring.guides.get(key, []))
		var points := BenchCableView.round_corners(corners)
		wire_budgets[key] = TaskWireDrag.measure(points) * 1.12
		if key in wiring.dress:
			var dressed := _dress_path(key, wiring.dress[key])
			if not dressed.is_empty():
				points = dressed
				wire_budgets[key] = TaskWireDrag.measure(points)
		elif wiring.shapes.has(key):
			var saved := TaskWiringSetup.decode_shape(wiring.shapes[key])
			if saved.size() >= 2:
				saved[0] = a
				saved[-1] = b
				if TaskWireDrag.measure(saved) <= wire_budgets[key] + .001:
					points = saved
					shaped_wires[key] = true
		wire_paths[key] = points
		var color := Color("#344d60") if i % 2 == 0 else Color("#936045")
		wire_colors[key] = color if wiring.is_tight(ends) else Color("#d1863d")
	_render_wire_mesh()
	_draw_bundles(wiring.bundles)

func _render_wire_mesh(skip: Array = []) -> void:
	var mesh := wire_lines.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var started := false
	for key in wire_paths:
		if key in skip:
			continue
		var points: PackedVector3Array = wire_paths[key]
		var color: Color = wire_colors[key]
		if not started:
			mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			started = true
		for point in range(1, points.size()):
			mesh.surface_set_color(color)
			mesh.surface_add_vertex(points[point - 1])
			mesh.surface_add_vertex(points[point])
	if started:
		mesh.surface_end()

func _wire_route(a: Vector3, b: Vector3, index: int, guides: Array) -> PackedVector3Array:
	var lane := float(index % 21 - 10) * .0011
	var za := _routing_row(a.z) + lane
	var zb := _routing_row(b.z) + lane
	var side := .060 if a.x + b.x < .760 else .700
	var points := PackedVector3Array([a, Vector3(a.x, .013, za)])
	if operator_tucked and minf(a.z, b.z) < .009 and maxf(a.x, b.x) > .695:
		# Route the tucked leads down the right vertical duct before turning toward the terminal row.
		if a.z < .009:
			points.append(Vector3(a.x, .013, zb))
		else:
			points.append(Vector3(b.x, .013, za))
	elif guides.is_empty() and not is_equal_approx(za, zb):
		points.append(Vector3(side + lane, .013, za))
		points.append(Vector3(side + lane, .013, zb))
	for guide in guides:
		points.append(Vector3(guide[0], .009, guide[1]))
	points.append(Vector3(b.x, .013, zb))
	points.append(b)
	return points

func dress_pin(key: String, end: int) -> Vector3:
	return _wire_contact(key.get_slice("|", end), posmod(key.hash(), 231))

func dress_slots(key: String, end: int) -> Array[int]:
	var pin := dress_pin(key, end)
	if not pin.is_finite():
		return []
	var id := key.get_slice("|", end).split(".", true, 1)
	var axis: Array = entries[id[0]].ports[id[1]].insertion_axis
	return dressing.candidates(pin, -float(axis[2]))

func default_dress(key: String) -> Array:
	if not TaskDuctDress.eligible(key):
		return []
	var a := dress_slots(key, 0)
	var b := dress_slots(key, 1)
	return [] if a.is_empty() or b.is_empty() else [a[0], b[0], 0]

func slot_is_open(slot: int) -> bool:
	var duct := TaskDuctDress.row(slot)
	return _has("frame_%d" % duct) and not _has("cover_%d" % duct)

func can_fold(step: Array) -> bool:
	var travel := dressing.travel(step)
	for duct in travel:
		if not _has("frame_%d" % duct) or _has("cover_%d" % duct):
			return false
	if travel.size() == 3:
		for duct in [travel[0], travel[2]]:
			if not _has("junction_%d" % ((duct - 2) * 2 + travel[1])):
				return false
	return not travel.is_empty()

func folded_dress(key: String, step: Array) -> PackedVector3Array:
	var a := dress_pin(key, 0)
	var b := dress_pin(key, 1)
	var nearest := default_dress(key)
	if nearest.is_empty():
		return PackedVector3Array()
	return dressing.folded(a, b, step, dressing.wire_length(a, b, nearest), _dress_lane(key))

func _dress_lane(key: String) -> float:
	return float(posmod(key.hash(), 29) - 14) * .00042

func _dress_path(key: String, details: Array) -> PackedVector3Array:
	var nearest := default_dress(key)
	if nearest.is_empty():
		return PackedVector3Array()
	if details[2] != 0:
		var folded := folded_dress(key, details)
		if not folded.is_empty():
			return folded
	var a := dress_pin(key, 0)
	var b := dress_pin(key, 1)
	var length := dressing.wire_length(a, b, nearest)
	for end in range(2):
		if details[end] < 0:
			dress_ends[[key, end]] = dress_pin(key, end)
		else:
			nearest[end] = details[end]
	for duct in dressing.travel(nearest):
		pending_ducts[duct] = pending_ducts.get(duct, 0) + 1
	var loose := dressing.loose(a, b, details, length, _dress_lane(key))
	if details[0] >= 0 and details[1] >= 0:
		dress_loops[key] = loose.grip
	return loose.path

func draw_dress_targets(enabled: bool, ends: Dictionary, selected: Array, slots: Array[int]) -> void:
	var mesh := dress_mesh.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if not enabled or (ends.is_empty() and dress_loops.is_empty() and slots.is_empty()):
		return
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for target in ends:
		_dress_ring(mesh, ends[target] + Vector3.UP * .004, .004,
			Color("#ffed72") if target in selected else Color("#ffa844"))
	for key in dress_loops:
		_dress_ring(mesh, dress_loops[key] + Vector3.UP * .003, .009, Color("#ffc45d"))
	for slot in slots:
		_dress_ring(mesh, dressing.position(slot, .021), .0045, Color("#73ebe0"))
	mesh.surface_end()

func _dress_ring(mesh: ImmediateMesh, at: Vector3, radius: float, ink: Color) -> void:
	for i in range(12):
		mesh.surface_set_color(ink)
		for j in [i, i + 1]:
			var angle := float(j) * TAU / 12
			mesh.surface_add_vertex(at + Vector3(cos(angle), 0, sin(angle)) * radius)

func guide_allowed(at: Vector2) -> bool:
	for i in range(wire_rects.size()):
		if wire_rects[i].has_point(at):
			return not _has("cover_%d" % i)
	return false

func wires_near(at: Vector2, radius: float) -> Array:
	var result := []
	for key in wire_paths:
		var path: PackedVector3Array = wire_paths[key]
		for i in range(1, path.size()):
			var first := Vector2(path[i - 1].x, path[i - 1].z)
			var last := Vector2(path[i].x, path[i].z)
			if Geometry2D.get_closest_point_to_segment(at, first, last).distance_to(at) <= radius:
				result.append(key)
				break
	return result

func highlight_wire(key: String) -> void:
	var path: PackedVector3Array = wire_paths.get(key, PackedVector3Array())
	wire_highlight.mesh = null if path.size() < 2 else BenchCableView.tube(path)

func begin_wire_drag(key: String, camera: Camera3D, pixel: Vector2, locked: Array) -> bool:
	var path: PackedVector3Array = wire_paths.get(key, PackedVector3Array())
	if drag_wire != null or path.size() < 2 or key in wire_dress:
		return false
	var lengths := _path_lengths(path)
	var distance := _pick_wire_distance(path, lengths, camera, pixel)
	if distance < 0:
		return false
	var solids := _wire_solids()
	var pick := _point_along(path, lengths, distance)
	if not _drag_visible(camera, pixel, pick, solids):
		return false
	var section := _build_drag_section(key, path, lengths, distance, solids, locked, [key])
	if section.is_empty():
		return false
	drag_sections[key] = section
	_start_drag(key)
	return true

func bundle_hit(key: String, camera: Camera3D, pixel: Vector2, bundles: Array) -> int:
	var nearest := 16.0
	var index := -1
	var solids := _wire_solids()
	for i in range(bundles.size()):
		var members := bundle_members(bundles[i])
		if members.size() < 2 or (not key.is_empty() and key not in members):
			continue
		var point := _bundle_point(bundles[i])
		var marker := plate.to_global(point)
		if camera.is_position_behind(marker):
			continue
		var distance := camera.unproject_position(marker).distance_to(pixel)
		if distance < nearest and _drag_visible(camera, pixel, point, solids):
			nearest = distance
			index = i
	return index

func begin_bundle_drag(key: String, camera: Camera3D, pixel: Vector2, bundles: Array, index: int) -> bool:
	if drag_wire != null or index < 0 or index >= bundles.size() or index >= wire_bundle_meshes.get_child_count():
		return false
	var bundle: Dictionary = bundles[index]
	var members := bundle_members(bundle)
	if members.size() < 2 or key not in members or members.any(func(member: String) -> bool: return member in wire_dress):
		return false
	var marker := _bundle_point(bundle)
	var solids := _wire_solids()
	if not _drag_visible(camera, pixel, marker, solids):
		return false
	var locked := bundles.duplicate()
	locked.remove_at(index)
	var sections := {}
	var ropes: Array[TaskWireDrag] = []
	for member: String in members:
		var path: PackedVector3Array = wire_paths.get(member, PackedVector3Array())
		if path.size() < 2:
			return false
		var lengths := _path_lengths(path)
		var distance := _distance_near_marker(path, lengths, marker)
		var section := _build_drag_section(member, path, lengths, distance, solids, locked, members)
		if section.is_empty():
			return false
		sections[member] = section
		ropes.append(section.rope)
	for member in sections:
		var rope: TaskWireDrag = sections[member].rope
		for other in sections:
			if other == member:
				continue
			var section: Dictionary = sections[other]
			var other_rope: TaskWireDrag = section.rope
			var prefix: PackedVector3Array = section.prefix.duplicate()
			prefix.append(other_rope.points[0])
			var suffix := PackedVector3Array([other_rope.points[-1]])
			suffix.append_array(section.suffix)
			_add_wire_neighbours(rope.space, rope.points, prefix)
			_add_wire_neighbours(rope.space, rope.points, suffix)
	drag_sections = sections
	drag_bundle_index = index
	drag_bundle_lead = members.find(key)
	drag_bundle_marker = wire_bundle_meshes.get_child(index) as Node3D
	drag_bundle = TaskWireBundleDrag.new()
	drag_bundle.begin(ropes, marker, solids)
	for member in drag_sections:
		var preview := MeshInstance3D.new()
		preview.material_override = drag_mesh.material_override
		preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wire_lines.add_child(preview)
		drag_bundle_preview[member] = preview
	_start_drag(key)
	return true

func _start_drag(key: String) -> void:
	drag_key = key
	drag_wire = drag_sections[key].rope
	wire_highlight.hide()
	_render_wire_mesh(drag_sections.keys())
	_render_drag()
	set_physics_process(true)

func _drag_visible(camera: Camera3D, pixel: Vector2, point: Vector3, solids: Array[AABB]) -> bool:
	var camera_at := plate.to_local(camera.project_ray_origin(pixel))
	for solid in solids:
		if solid.intersects_segment(camera_at, point) != null:
			return false
	return true

func _build_drag_section(key: String, path: PackedVector3Array, lengths: PackedFloat32Array, distance: float,
		solids: Array[AABB], locked: Array, moving: Array) -> Dictionary:
	if distance < .030 or lengths[-1] - distance < .030:
		return {}
	var slack := clampf(float(wire_budgets[key]) - lengths[-1], 0.0, .020)
	if slack < .002:
		return {}
	for half_length in [.075, .053, .036, .024]:
		var start := maxf(.012, distance - half_length)
		var end := minf(lengths[-1] - .012, distance + half_length)
		var span := _sample_span(path, lengths, start, distance, end)
		var obstacles := _drag_space(span, solids, moving)
		if obstacles.path_blocked(span) or _span_locked(key, span, locked):
			continue
		var prefix := PackedVector3Array()
		var suffix := PackedVector3Array()
		for i in range(path.size()):
			if lengths[i] < start:
				prefix.append(path[i])
			elif lengths[i] > end:
				suffix.append(path[i])
		var rope := TaskWireDrag.new()
		rope.begin_span(span, Rect2(.002, .002, .756, .596), obstacles, slack)
		return {"rope": rope, "prefix": prefix, "suffix": suffix}
	return {}

func _distance_near_marker(path: PackedVector3Array, lengths: PackedFloat32Array, marker: Vector3) -> float:
	var nearest := .027
	var distance := -1.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var closest := Geometry3D.get_closest_point_to_segment(marker, a, b)
		var separation := marker.distance_to(closest)
		if separation < nearest and lengths[i] > lengths[i - 1]:
			nearest = separation
			distance = lengths[i - 1] + a.distance_to(closest)
	return distance

func _pick_wire_distance(path: PackedVector3Array, lengths: PackedFloat32Array, camera: Camera3D, pixel: Vector2) -> float:
	var nearest := 15.0
	var distance := -1.0
	for i in range(1, path.size()):
		var a := plate.to_global(path[i - 1])
		var b := plate.to_global(path[i])
		if camera.is_position_behind(a) or camera.is_position_behind(b):
			continue
		var first := camera.unproject_position(a)
		var last := camera.unproject_position(b)
		var closest := Geometry2D.get_closest_point_to_segment(pixel, first, last)
		var pixels := closest.distance_to(pixel)
		if pixels < nearest and first.distance_squared_to(last) > .01:
			nearest = pixels
			distance = lerpf(lengths[i - 1], lengths[i], first.distance_to(closest) / first.distance_to(last))
	return distance

func _path_lengths(path: PackedVector3Array) -> PackedFloat32Array:
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		lengths.append(lengths[-1] + path[i - 1].distance_to(path[i]))
	return lengths

func _point_along(path: PackedVector3Array, lengths: PackedFloat32Array, distance: float) -> Vector3:
	for i in range(1, path.size()):
		if distance <= lengths[i] and lengths[i] > lengths[i - 1]:
			return path[i - 1].lerp(path[i], inverse_lerp(lengths[i - 1], lengths[i], distance))
	return path[-1]

func _sample_span(path: PackedVector3Array, lengths: PackedFloat32Array, start: float, middle: float, end: float) -> PackedVector3Array:
	var span := PackedVector3Array()
	for i in range(TaskWireDrag.PARTS + 1):
		var ratio := float(i) / TaskWireDrag.PICK
		var distance := lerpf(start, middle, ratio) if i <= TaskWireDrag.PICK else lerpf(middle, end, ratio - 1.0)
		span.append(_point_along(path, lengths, distance))
	return span

func _span_locked(key: String, span: PackedVector3Array, bundles: Array) -> bool:
	for bundle in bundles:
		var members := bundle_members(bundle)
		if members.size() < 2 or key not in members:
			continue
		var at := _bundle_point(bundle)
		for i in range(1, span.size()):
			if Geometry3D.get_closest_point_to_segment(at, span[i - 1], span[i]).distance_to(at) < .024:
				return true
	return false

func _wire_solids() -> Array[AABB]:
	var solids: Array[AABB] = []
	for id in entries:
		if not _has(id):
			continue
		var entry: Dictionary = entries[id]
		for child in entry.occluder.get_children():
			var shape := child as CollisionShape3D
			if shape == null or shape.disabled or not shape.shape is BoxShape3D:
				continue
			var size: Vector3 = shape.shape.size
			var center: Vector3 = entry.anchor.position + shape.position
			solids.append(AABB(center - size / 2.0, size).grow(TaskWireSpace.CLEARANCE))
	if _has("tb_cover"):
		solids.append(_tb_cover_box())
	for i in range(wire_rects.size()):
		var duct := wire_rects[i]
		if _has("cover_%d" % i):
			solids.append(_duct_lid_box(duct))
		var horizontal := duct.size.x > duct.size.y
		for offset in range(6, int(maxf(duct.size.x, duct.size.y) / MM) - 4, 14):
			for side_index in range(2):
				var side := .002 if side_index == 0 else (duct.size.y if horizontal else duct.size.x) - .002
				var center := duct.position + (Vector2(offset * MM, side) if horizontal else Vector2(side, offset * MM))
				if i < 2 and side_index != i and _open_at_junction(i, center.y / MM):
					continue
				var size := Vector3(.0084, .0174, .003) if horizontal else Vector3(.003, .0174, .0084)
				solids.append(AABB(Vector3(center.x, .010, center.y) - size / 2, size).grow(TaskWireSpace.CLEARANCE))
	return solids

func _open_at_junction(side: int, depth_mm: float) -> bool:
	for row in range(4):
		var key := row * 2 + side
		var site := junction_sites[key]
		if depth_mm >= site.position.y and depth_mm < site.end.y:
			return _has("junction_%d" % key)
	return false

func _duct_lid_box(rect: Rect2) -> AABB:
	return AABB(Vector3(rect.position.x, .0187, rect.position.y),
		Vector3(rect.size.x, .0022, rect.size.y)).grow(TaskWireSpace.CLEARANCE)

func _tb_cover_box() -> AABB:
	var strip: Vector3 = entries.TB.anchor.position
	return AABB(strip + Vector3(-.001, .025, 0), Vector3(.350, .006, .042)).grow(TaskWireSpace.CLEARANCE)

func _manual_wire_blocks(box: AABB) -> bool:
	var obstacle := TaskWireSpace.new()
	obstacle.solids.append(box)
	for key in shaped_wires:
		if obstacle.path_blocked(wire_paths[key]):
			return true
	return false

func _drag_space(span: PackedVector3Array, solids: Array[AABB], skip: Array) -> TaskWireSpace:
	var region := AABB(span[0], Vector3.ZERO)
	for point in span:
		region = region.expand(point)
	region = region.grow(.050)
	var space := TaskWireSpace.new()
	space.limit = region
	for solid in solids:
		if region.intersects(solid):
			space.solids.append(solid)
	for key in wire_paths:
		if key not in skip:
			_add_wire_neighbours(space, span, wire_paths[key])
	return space

func _add_wire_neighbours(space: TaskWireSpace, span: PackedVector3Array, path: PackedVector3Array) -> void:
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		if not space.limit.intersects(AABB(a.min(b), (b - a).abs()).grow(TaskWireSpace.WIRE_SEPARATION)):
			continue
		# Preserve contacts already present in the laid wiring.
		var touches_original := false
		for j in range(1, span.size()):
			if TaskWireSpace.segment_distance(a, b, span[j - 1], span[j]) < TaskWireSpace.WIRE_SEPARATION:
				touches_original = true
				break
		if not touches_original:
			space.neighbours.append_array([a, b])

func _physics_process(delta: float) -> void:
	if drag_wire == null:
		set_physics_process(false)
		return
	var step := minf(delta, 1.0 / 60.0)
	if drag_bundle != null:
		drag_bundle.step(step)
	else:
		drag_wire.step(step)
	drag_preview_elapsed += delta
	if drag_preview_elapsed + 0.00001 >= 1.0 / 30.0:
		drag_preview_elapsed = 0.0
		_render_drag()

func _render_drag() -> void:
	if drag_bundle != null:
		drag_bundle_marker.position = drag_bundle.marker_position()
		for key in drag_bundle_preview:
			_update_drag_preview(key, drag_bundle_preview[key])
	else:
		_update_drag_preview(drag_key, drag_mesh)

func _update_drag_preview(key: String, preview: MeshInstance3D) -> void:
	var rope: TaskWireDrag = drag_sections[key].rope
	var previous: PackedVector3Array = drag_preview_points.get(key, PackedVector3Array())
	if previous.size() == rope.points.size():
		var moved := false
		for i in range(previous.size()):
			if previous[i].distance_squared_to(rope.points[i]) >= 0.00015 * 0.00015:
				moved = true
				break
		if not moved:
			return
	preview.mesh = BenchCableView.tube(_drag_path(key))
	drag_preview_points[key] = rope.points.duplicate()

func _drag_path(key: String, simplify := false) -> PackedVector3Array:
	var section: Dictionary = drag_sections[key]
	var rope: TaskWireDrag = section.rope
	var path: PackedVector3Array = section.prefix.duplicate()
	path.append_array(rope.simplified_points(drag_bundle != null) if simplify else rope.points)
	path.append_array(section.suffix)
	return path

func _encoded_drag_path(key: String, path: PackedVector3Array) -> Array:
	if path.size() > TaskWiringSetup.MAX_SHAPE_POINTS:
		return []
	var encoded := TaskWiringSetup.encode_shape(path)
	var restored := TaskWiringSetup.decode_shape(encoded)
	if restored.size() < 2:
		return []
	restored[0] = path[0]
	restored[-1] = path[-1]
	return encoded if TaskWireDrag.measure(restored) <= wire_budgets[key] + .001 else []

func stop_wire_drag(accept := false) -> PackedVector3Array:
	var path := PackedVector3Array()
	if drag_bundle == null and drag_wire != null and accept and drag_wire.moved:
		drag_wire.step(1.0 / 60.0)
		drag_wire.held = false
		for i in range(10):
			drag_wire.step(1.0 / 60.0)
		path = _drag_path(drag_key, true)
		if _encoded_drag_path(drag_key, path).is_empty():
			path.clear()
	_clear_drag()
	return path

func stop_bundle_drag() -> Dictionary:
	var result := {}
	if drag_bundle == null:
		return result
	drag_bundle.step(1.0 / 60.0)
	if drag_bundle.moved:
		drag_bundle.settle()
		var paths := {}
		for key in drag_sections:
			var path := _encoded_drag_path(key, _drag_path(key, true))
			if path.is_empty():
				break
			paths[key] = path
		if paths.size() == drag_sections.size():
			result = {"paths": paths, "index": drag_bundle_index, "position": drag_bundle.marker_position()}
	_clear_drag()
	return result

func _clear_drag() -> void:
	if drag_bundle != null:
		drag_bundle_marker.position = drag_bundle.marker_start
		for mesh in drag_bundle_preview.values():
			wire_lines.remove_child(mesh)
			mesh.queue_free()
		drag_bundle_preview.clear()
		drag_bundle = null
		drag_bundle_marker = null
		drag_bundle_index = -1
	drag_wire = null
	drag_key = ""
	drag_sections.clear()
	drag_preview_points.clear()
	drag_preview_elapsed = 0.0
	set_physics_process(false)
	drag_mesh.mesh = null
	wire_highlight.show()
	_render_wire_mesh()

func _bundle_point(bundle: Dictionary) -> Vector3:
	return Vector3(bundle.at[0], bundle.get("height", .017), bundle.at[1])

func bundle_along_x(at: Vector2) -> bool:
	for rect in wire_rects:
		if rect.has_point(at):
			return rect.size.x > rect.size.y
	return true

func bundle_members(bundle: Dictionary) -> Array:
	return bundle.edges.filter(func(key: String) -> bool: return key in wire_paths)

func _draw_bundles(bundles: Array) -> void:
	for child in wire_bundle_meshes.get_children():
		wire_bundle_meshes.remove_child(child)
		child.queue_free()
	for bundle: Dictionary in bundles:
		if bundle_members(bundle).size() < 2:
			# Keep the saved indices for the editable markers.
			wire_bundle_meshes.add_child(Node3D.new())
			continue
		var point := _bundle_point(bundle)
		var along: bool = bundle.get("along_x", bundle_along_x(Vector2(point.x, point.z)))
		var axis := Vector3.RIGHT if along else Vector3.BACK
		var across := Vector3.BACK if along else Vector3.RIGHT
		if bundle.kind == "tie":
			var tie := TorusMesh.new()
			tie.inner_radius = .011
			tie.outer_radius = .014
			tie.rings = 12
			tie.ring_segments = 5
			var marker := TaskEquipmentMesh.create(wire_bundle_meshes, point, tie, Color("#2f3436"))
			marker.quaternion = Quaternion(Vector3.UP, axis)
		else:
			var path := PackedVector3Array()
			for i in range(41):
				var t := float(i) / 40.0
				var angle := t * TAU * 4
				path.append(axis * (t - .5) * .038 + (.012 * (cos(angle) * across + sin(angle) * Vector3.UP)))
			TaskEquipmentMesh.create(wire_bundle_meshes, point, BenchCableView.tube(path), Color("#a7a39b"))

func _wire_contact(id: String, index: int) -> Vector3:
	var pair := id.split(".", true, 1)
	if pair[0] in ["OP", "CV", "PWR"]:
		var entry_x := .705 if pair[0] == "OP" else .059
		if pair[0] == "OP" and operator_tucked:
			return Vector3(entry_x + float(index % 11 - 5) * .0011, .010, .007)
		return Vector3(entry_x + float(index % 11 - 5) * .0011, .019, .597)
	if pair.size() != 2 or pair[0] not in entries:
		return Vector3.INF
	var item: Dictionary = entries[pair[0]]
	if pair[1] not in item.ports:
		return Vector3.INF
	var pin: Array = item.ports[pair[1]].mouth_mm
	return item.anchor.position + Vector3(pin[0], pin[1], pin[2]) * MM

func _routing_row(depth: float) -> float:
	var nearest := frame_rects[2].get_center().y * MM
	for i in range(3, 6):
		var row := frame_rects[i].get_center().y * MM
		if absf(row - depth) < absf(nearest - depth):
			nearest = row
	return nearest

func _refresh(message := "") -> void:
	if not active:
		return
	match int(state.stage):
		0:
			progress.text = "준비 바닥 · 프레임 %d/9 · 서보 %d/2\n구멍 %d/27 · 볼트 %d/27 · 이음부 %d/8" % [
				_count("frame_", 9), _count("fasten_", 2), _count("frame_drill_", FRAME_HOLES),
				_count("frame_bolt_", FRAME_HOLES), _count("junction_", JUNCTIONS)]
			move_button.text = "작업 책상으로 옮기기"
		1:
			var fitted := 0
			for id in inserts:
				fitted += int(_has("insert_" + id))
			var installed_sets := _count_devices() - int(_has("PLC") and _has("POS"))
			progress.text = "작업 책상 · 기구 %d/18세트 · 스토퍼 %d/20\n소켓 부품 %d/13 · 덕트 덮개 %d/6" % [
				installed_sets, _count("stop_", 20), fitted, _count("cover_", 6)]
			move_button.text = "로봇 옆면으로 옮기기"
		2:
			progress.text = "로봇 옆면 · 클램프 %d/4" % _count("clamp_", 4)
			move_button.text = "작업 책상으로 되돌리기"
	gloves_button.text = "장갑 벗기" if state.gloves else "장갑 착용"
	feedback.text = message if not message.is_empty() else "공구를 고르고 철판의 작업 위치를 누르세요."
