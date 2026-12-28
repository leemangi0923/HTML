extends Node3D

const WORKBENCH := preload("res://scenes/workbench.tscn")
const PANEL_SLOTS := [
	[["junction", "손 · 덕트 이음부", 0], ["tape", "양면테이프", 1], ["mark", "빨간 펜", 2],
		["measure", "자 · 서보 위치 표시", 3], ["gloves", "장갑", 4], ["drill", "드릴", 5],
		["fasten", "드라이버", 6], ["frame", "덕트·찬넬 설치", -1, "찬넬"]],
	[["device", "기구 장착", -1, "기구"], ["stopper", "스톱퍼", 7], ["insert", "퓨즈·릴레이·타이머", -1, "소켓"],
		["cover", "덕트 덮개", -1, "덮개"], ["tb_cover", "단자대 보호 커버", 8], ["unfit", "기구 분리", 0]],
	[["clamp", "옆면 고정 클램프", -1, "고정"]],
]
const EQUIPMENT_SLOTS := [
	["wire:0", "전선 삽입", 9], ["wire:1", "단자 체결·풀기", 6], ["wire:10", "선 정리", 10],
	["meter", "테스터", 13], ["wire:6", "조작판 케이블 타이", 12], ["wire:7", "니퍼 · 타이 꼬리", 11],
	["wire:8", "헬리컬 밴드 감기", -1, "밴드"], ["wire:9", "밴드를 덕트에 넣기", -1, "삽입"],
	["wire:2", "덕트 경유점", -1, "경로"],
]
const HMI_SLOTS := [
	[["touch", "HMI"], ["white", "백색"], ["red_lamp", "적색"], ["green_lamp", "녹색"],
		["yellow", "황색"], ["green", "PB1"], ["red", "PB0"], ["selector", "SS"]],
	[["buzzer", "BZ"], ["emergency", "EMS"], ["ring", "링"], ["cap", "캡"]],
]
const PREP_SLOT_LABELS := ["HMI", "기구", "나무", "철판", "찬넬", "제어"]
const ZONE_NAMES := {
	"all": "전체 작업실", "bench": "배선 책상", "floor": "준비 바닥",
	"top": "로봇 상판", "side": "장착 옆면",
}
const WALK_START := Vector3(-0.12, 0.04, 0.62)
const WALK_REACH := 2.10
const EQUIPMENT_SAVE_LIMIT := 4 * 1024 * 1024

var room := TaskWorkshopRoom.new()
var walk := TaskWorkshopPlayer.new()
var orbit := BenchInspectCamera.new()
var carry := TaskWorkshopCarry.new()
var bench: Node3D
var environment: Environment
var key_light: DirectionalLight3D
var drawing := TaskWiringDrawing.new()
var preparation := TaskWorkshopPreparation.new()
var catalog := TaskDeviceInspection.new()
var assembly := TaskOperatorAssembly.new()
var equipment := TaskEquipmentCheck.new()
var training := TaskTraining.new()
var exam := TaskExamSession.new()
var fault := TaskFaultSession.new()
var records := TaskLocalRecords.new()
var online_records := TaskOnlineRecords.new()
var mistake_log := TaskMistakeLog.new()
var strip_practice := TaskStripPractice.new()
var workshop_hud := CanvasLayer.new()
var catalog_return := "room"
var mode := "room"
var return_mode := "room"
var zone := "all"
var status := ""
var hover_message := ""
var update_delay := 0.0
var equipment_slot := "user://equipment-work-v1.json"
var view_label: Label
var room_status: Label
var reticle: Label
var keyed_cover_button: Button
var drawing_button: Button
var controls: PanelContainer
var stage_buttons: Array[Button] = []
var hotbar: TaskWorkshopHotbar
var hotbar_name: Label
var hotbar_page_button: Button
var hmi_hotbar_page := 0
var hotbar_glove_tool_index := -1
var prep_start_button: Button
var next_step_button: Button
var wiring_views: PanelContainer
var terminal_hint: Label
var prepare_badge: Label
var clock_label: Label
var mistakes_button: Button
var left_toggle: Button
var right_toggle: Button
var checklist: TaskWorkshopChecklist
var room_materials: PanelContainer
var left_open := false
var right_open := false
var task_stage := 0

func _ready() -> void:
	var theme := TaskWorkshopTheme.create()
	_build_lighting()
	add_child(room)
	bench = WORKBENCH.instantiate()
	bench.position = TaskWorkshopRoom.BENCH_ORIGIN
	bench.embedded_in_workshop = true
	bench.interface_theme = theme
	add_child(bench)
	catalog.position = Vector3(-1.71, 0.735, -1.45)
	catalog.interface_theme = theme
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
	_build_interface(theme)
	add_child(assembly)
	assembly.setup(room.operator_panel, theme)
	assembly.exit_requested.connect(_open_zone.bind("top"))
	add_child(equipment)
	equipment.setup(room, catalog, assembly, theme)
	carry.part_changed.connect(equipment.refresh_external)
	catalog.work.transport_allowed = equipment.can_transport
	catalog.work.station_changed.connect(_panel_stage_changed)
	equipment.focus_requested.connect(_focus_equipment)
	equipment.drawing_requested.connect(_toggle_drawing)
	equipment.wiring_tools.visibility_changed.connect(func() -> void:
		if equipment.wiring_tools.visible:
			drawing.hide())
	add_child(preparation)
	preparation.setup(room, workshop_hud, theme)
	preparation.focus_requested.connect(func(at: Vector3) -> void:
		_set_mode("room")
		_focus_equipment(at, 1.42, 1.50, 0.0))
	preparation.changed.connect(func() -> void:
		status = "준비 완료 · HMI 조립 H 또는 제어판 작업 P"
		_update_ui())
	add_child(training)
	training.setup(self, theme)
	equipment.guided_wire_allowed = training.allows_wire
	add_child(exam)
	exam.setup(self, theme)
	add_child(fault)
	fault.setup(self, theme)
	add_child(mistake_log)
	mistake_log.setup(self, theme)
	assembly.mistake.connect(_record_mistake.bind("조작판 조립"))
	catalog.work.mistake.connect(_record_mistake.bind("제어판 제작"))
	catalog.work.drill_without_gloves.connect(_record_mistake.bind("gloves", "장갑 없이 드릴을 사용했습니다.", "제어판 제작"))
	equipment.mistake.connect(_record_mistake.bind("배선·동작 검사"))
	records.read()
	add_child(online_records)
	online_records.setup(records)
	add_child(strip_practice)
	strip_practice.setup(self, records, online_records, theme)
	_open_zone("all")

func _build_lighting() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#293238")
	var reflection := PanoramaSkyMaterial.new()
	reflection.panorama = preload("res://assets/surfaces/workshop_reflection.png")
	var sky := Sky.new()
	sky.sky_material = reflection
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e5e8e3")
	environment.ambient_light_energy = 0.61
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-62, -33, 0)
	key_light.light_color = Color("#fff1dc")
	key_light.light_energy = 0.68
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.42
	key_light.shadow_normal_bias = 1.30
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(key_light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 129, 0)
	fill.light_color = Color("#dce7e8")
	fill.light_energy = 0.22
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
	if exam.active and next in ["catalog", "bench"]:
		_equipment_notice("시험 중에는 과제 철판과 회로도를 사용하세요.")
		return
	if fault.active and next in ["catalog", "bench"]:
		_equipment_notice("고장 실습의 제어판과 회로도를 사용하세요.")
		return
	if not preparation.completed and next in ["assembly", "panel", "equipment"]:
		status = "재료를 준비하고 과제 시작을 누르세요."
		_update_ui()
		return
	if next == "walk" and mode != "walk":
		return_mode = mode
		drawing.hide()
	if mode != next and drawing.visible:
		drawing.hide()
	mode = next
	if mode == "assembly":
		task_stage = 0
	elif mode == "panel":
		_panel_stage_changed()
	elif mode == "equipment" and task_stage not in [3, 4, 5]:
		task_stage = 4
	if room.controller_cover_preview and (zone != "side" or mode != "room"):
		room.set_controller_cover_preview(false)
	orbit.zoom_limits = Vector2(0.18, 8.0) if mode == "equipment" else Vector2(0.62, 10.0)
	orbit.pan_min.y = -0.10 if mode == "equipment" else 0.10
	walk.set_active(mode == "walk")
	bench.set_station_enabled(mode == "bench")
	catalog.set_active(mode in ["catalog", "panel"])
	catalog.work.show_fabrication_guides = not exam.active
	if mode == "equipment":
		catalog.prepare()
		orbit.make_current()
	var workshop_plate := mode != "catalog" and (mode == "panel" or catalog.work.started)
	catalog.set_work_mode(workshop_plate)
	catalog.visible = mode == "catalog" or (workshop_plate and mode != "bench")
	bench.visible = mode not in ["catalog", "panel"] and (not workshop_plate or catalog.work.state.stage != 1 or mode == "bench")
	var sample := room.parts[0]
	sample.set_meta("fixture_lock", workshop_plate)
	sample.visible = preparation.completed and not workshop_plate and carry.held != sample
	sample.collision_layer = 2 if sample.visible else 0
	equipment.set_active(mode == "equipment")
	equipment.external_cables.visible = mode not in ["catalog", "bench"]
	assembly.set_active(mode == "assembly")
	if mode == "room":
		orbit.make_current()
	if mode == "walk":
		walk.camera.make_current()
	var close_view := mode in ["catalog", "panel", "assembly"]
	environment.ambient_light_color = Color("#e9e7df") if close_view else Color("#e5e8e3")
	environment.ambient_light_energy = 0.40 if mode == "assembly" else (0.48 if close_view else 0.61)
	key_light.light_energy = 0.45 if mode == "assembly" else (0.53 if close_view else 0.70)
	key_light.directional_shadow_max_distance = 2.4 if mode in ["catalog", "panel"] else (1.35 if mode == "bench" else 12.0)
	key_light.shadow_bias = 0.15 if mode in ["bench", "catalog", "panel"] else 0.42
	key_light.shadow_normal_bias = 0.70 if mode in ["bench", "catalog", "panel"] else 1.30
	carry.ghost.hide()
	hover_message = ""
	status = ""
	_apply_material_visibility()
	_update_visible_geometry()
	_update_ui()

func _toggle_walk() -> void:
	_set_mode(return_mode if mode == "walk" else "walk")

func _toggle_catalog() -> void:
	if exam.active:
		_equipment_notice("기구 해설은 자유 작업에서 볼 수 있습니다.")
		return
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
	if drawing.visible:
		if mode == "equipment":
			equipment.wiring_tools.hide()
		drawing.set_reference(mode == "equipment" or exam.active or fault.active)
		if mode == "equipment" and not training.active():
			drawing.dock_right.call_deferred()
	drawing.conducts = bench.state.conducts("TB.1.b", "R1.13")

func _toggle_keyed_cover_preview() -> void:
	if mode == "room" and zone == "side":
		room.set_controller_cover_preview(not room.controller_cover_preview)
		_update_ui()

func _update_visible_geometry() -> void:
	var active_camera := get_viewport().get_camera_3d()
	if active_camera != null:
		var eye := active_camera.global_position
		room.wall_north.visible = eye.z > -2.12
		room.wall_east.visible = eye.x < 2.66

func _operate_carry() -> void:
	if not preparation.completed and not preparation.held.is_empty():
		_place_preparation(_pointed_surface())
		return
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

func _place_preparation(hit: Dictionary) -> void:
	if not hit.is_empty() and hit.normal.y > .8:
		preparation.place(hit.collider.get_meta("surface_id", ""), hit.position)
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
	if preparation.cancel():
		return
	if drawing.visible:
		drawing.hide()
	elif carry.cancel():
		status = "재료를 들기 전 위치로 돌려놓았습니다."
		_update_ui()
	elif mode == "walk":
		_set_mode(return_mode)
	elif mode == "catalog":
		_toggle_catalog()
	elif mode == "panel":
		if fault.active:
			_set_mode("equipment")
		else:
			_open_zone(["floor", "bench", "side"][catalog.work.state.stage])

func _focus_equipment(at: Vector3, view_pitch: float, distance: float, yaw: float) -> void:
	orbit.target = at
	orbit.pitch = view_pitch
	orbit.yaw = yaw
	orbit.distance = distance
	orbit.update_transform()
	_update_visible_geometry()

func _equipment_snapshot() -> Dictionary:
	var placement := {}
	for part in [room.cord, room.conveyor]:
		var at: Vector3 = part.position
		placement[str(part.name)] = [at.x, at.y, at.z]
	return {"version": 1, "panel": catalog.work.state, "hmi": assembly.state,
		"check": equipment.snapshot(), "placement": placement, "preparation": preparation.snapshot(),
		"mistakes": mistake_log.snapshot()}

func capture_workspace_session() -> Dictionary:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var session := {"state": _equipment_snapshot().duplicate(true),"mode": mode, "zone": zone, "return_mode": return_mode,
		"catalog_return": catalog_return,
		"front": assembly.front, "focus": equipment.focus, "motion": live_motion_snapshot(),
		"hmi_history": assembly.history.duplicate(true),
		"panel_history": catalog.work.history.duplicate(true), "wire_history": equipment.wire_history.duplicate(true),
		"plc_open": catalog.plc_covers_open, "plc_flap": catalog.plc_flap_open,
		"last_part": carry.last_part, "last_drop": carry.last_drop_origin, "camera": camera.global_transform,
		"drawing_open": drawing.visible, "sheet": drawing.sheet_index, "drawing_position": drawing.position,
		"drawing_zoom": drawing.chart.scale_factor, "drawing_pan": drawing.chart.pan}
	if camera is BenchInspectCamera:
		session.merge({"target": camera.target, "yaw": camera.yaw, "pitch": camera.pitch, "distance": camera.distance})
	return session

func restore_workspace_session(snapshot: Dictionary) -> void:
	carry.cancel()
	_load_equipment_snapshot(snapshot.state)
	_set_mode(snapshot.mode)
	zone = snapshot.zone
	return_mode = snapshot.return_mode
	catalog_return = snapshot.catalog_return
	carry.last_part = snapshot.last_part
	carry.last_drop_origin = snapshot.last_drop
	assembly.history.assign(snapshot.hmi_history)
	catalog.work.history.assign(snapshot.panel_history)
	equipment.wire_history.assign(snapshot.wire_history)
	catalog.set_plc_covers(snapshot.plc_open)
	catalog.set_plc_flap(snapshot.plc_flap)
	if mode == "equipment":
		equipment._view(snapshot.focus)
	restore_live_motion(snapshot.motion)
	if mode == "assembly" and assembly.front != snapshot.front:
		assembly._flip()
	var camera: Camera3D = get_viewport().get_camera_3d()
	camera.global_transform = snapshot.camera
	if camera is BenchInspectCamera:
		camera.target = snapshot.target
		camera.yaw = snapshot.yaw
		camera.pitch = snapshot.pitch
		camera.distance = snapshot.distance
	drawing.visible = snapshot.drawing_open
	drawing.set_reference(mode == "equipment")
	if mode == "equipment":
		drawing.select_sheet(snapshot.sheet)
	drawing.chart.scale_factor = snapshot.drawing_zoom
	drawing.chart.pan = snapshot.drawing_pan
	drawing.chart.queue_redraw()
	drawing.global_position = snapshot.drawing_position
	_update_visible_geometry()
	_update_ui()

func live_motion_snapshot() -> Dictionary:
	var station: TaskEquipmentCheck = equipment
	var flags := station.circuit.inputs.duplicate()
	for id in ["pb1", "pb0", "plc_out"]:
		flags[id] = false
	return {"inputs": flags, "contacts": station.circuit.contacts.duplicate(),
		"timers": station.circuit.timers.duplicate(true), "hold": station.hold_pack}

func valid_live_motion(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	if saved.is_empty():
		return true
	var circuit: TaskEquipmentCircuit = equipment.circuit
	if not saved.get("hold") is bool or not saved.get("inputs") is Dictionary \
			or not saved.get("contacts") is Dictionary or not saved.get("timers") is Dictionary:
		return false
	for id in circuit.inputs:
		if not saved.inputs.get(id) is bool:
			return false
	for id in TaskEquipmentCircuit.RELAYS:
		if not saved.contacts.get(id) is bool:
			return false
	for id in TaskEquipmentCircuit.TIMERS:
		var timer: Variant = saved.timers.get(id)
		if not timer is Dictionary or not timer.get("on") is bool or not timer.get("out") is bool \
				or not equipment._in_range(timer.get("elapsed"), 0.0, 360000.0):
			return false
	return true

func restore_live_motion(saved: Dictionary) -> void:
	var station: TaskEquipmentCheck = equipment
	station.circuit.inputs.assign(saved.inputs)
	station.circuit.contacts.assign(saved.contacts)
	station.circuit.timers.assign(saved.timers.duplicate(true))
	station.hold_pack = saved.hold
	station.hold_button.set_pressed_no_signal(saved.hold)
	station._tick(0)

func _valid_equipment_snapshot(saved: Variant) -> bool:
	if not saved is Dictionary or saved.get("version") != 1 or not saved.get("placement") is Dictionary:
		return false
	if not catalog.work.valid_state(saved.get("panel")) or not assembly.valid_state(saved.get("hmi")):
		return false
	for part in [room.cord, room.conveyor]:
		var at: Variant = saved.placement.get(str(part.name))
		if not at is Array or at.size() != 3:
			return false
		if not equipment._in_range(at[0], -2.62, 2.62) or not equipment._in_range(at[2], -2.08, 2.08):
			return false
		if not equipment._in_range(at[1], 0, .861):
			return false
	if saved.has("preparation") and not TaskWorkshopPreparation.valid_state(saved.preparation):
		return false
	return TaskMistakeLog.valid_state(saved.get("mistakes", {})) and equipment.valid_state(saved.get("check"))

func _save_equipment(load_requested: bool, recovery := false) -> void:
	if fault.active:
		if load_requested:
			_equipment_notice("고장 실습은 F10 메뉴에서 이어갈 수 있습니다.")
		else:
			fault.save()
			_equipment_notice("고장 실습 기록에 저장했습니다." if fault.error_text.is_empty() else fault.error_text)
		return
	if exam.active:
		if not load_requested:
			exam.save()
			_equipment_notice("시험 기록에 저장했습니다." if exam.save_error.is_empty() else exam.save_error)
		else:
			_equipment_notice("시험은 F9 시험 메뉴에서 이어갈 수 있습니다.")
		return
	if not equipment.exercise_kind.is_empty():
		_equipment_notice("연습을 끝내면 원래 작업을 저장하거나 불러올 수 있습니다.")
		return
	if carry.held != null or not preparation.held.is_empty():
		_equipment_notice("재료를 내려놓은 뒤 저장하거나 불러오세요.")
		return
	catalog.prepare()
	if not catalog.loaded:
		_equipment_notice(catalog.load_error)
		return
	equipment._load_terminals()
	var result: Error
	if recovery:
		result = BenchWorkspaceSave.recover_backup(equipment_slot, _valid_equipment_snapshot, EQUIPMENT_SAVE_LIMIT)
		if result == OK:
			result = BenchWorkspaceSave.read_checked(equipment_slot, _load_equipment_snapshot, EQUIPMENT_SAVE_LIMIT)
		_show_free_recovery(result)
		return
	if load_requested:
		result = BenchWorkspaceSave.read_checked(equipment_slot, _load_equipment_snapshot, EQUIPMENT_SAVE_LIMIT)
	else:
		mistake_log.store_clock()
		result = BenchWorkspaceSave.write_checked(equipment_slot, _equipment_snapshot(), _valid_equipment_snapshot, EQUIPMENT_SAVE_LIMIT)
	if result == OK:
		_equipment_notice("실습 상태를 불러왔습니다." if load_requested else "실습 상태를 저장했습니다.")
	elif result in [ERR_FILE_NOT_FOUND, ERR_INVALID_DATA] and FileAccess.file_exists(equipment_slot + ".bak"):
		_equipment_notice("저장 파일을 열 수 없어요. Shift+F7로 이전 정상본을 복구할 수 있습니다.")
	elif result == ERR_FILE_NOT_FOUND:
		_equipment_notice("저장한 실습이 없습니다.")
	else:
		_equipment_notice("실습 파일을 확인하세요. (%s)" % error_string(result))

func _show_free_recovery(result: Error) -> void:
	match result:
		OK: _equipment_notice("이전 정상본을 복구했습니다. 읽을 수 없던 원본이 있으면 별도 파일로 보관했습니다.")
		ERR_ALREADY_EXISTS: _equipment_notice("현재 저장이 정상입니다. F7로 불러오세요.")
		ERR_FILE_NOT_FOUND: _equipment_notice("이전 정상본이 없습니다.")
		ERR_INVALID_DATA: _equipment_notice("이전 정상본도 읽을 수 없어요. 저장 파일을 확인하세요.")
		_: _equipment_notice("저장을 복구할 수 없습니다. (%s)" % error_string(result))

func _load_equipment_snapshot(saved: Variant) -> bool:
	if not _valid_equipment_snapshot(saved):
		return false
	for part in [room.cord, room.conveyor]:
		var at: Array = saved.placement[str(part.name)]
		part.position = Vector3(at[0], at[1], at[2])
	carry.last_part = null
	mistake_log.restore(saved.get("mistakes", {}))
	preparation.restore(saved.get("preparation", {}))
	assembly.restore(saved.hmi)
	catalog.work.restore(saved.panel)
	if preparation.completed:
		_set_mode(mode)
	else:
		_open_zone("all")
	equipment.restore(saved.check)
	return true

func _equipment_notice(message: String) -> void:
	match mode:
		"equipment": equipment._message(message)
		"assembly": assembly._refresh(message)
		"panel": catalog.work._refresh(message)
		_:
			status = message
			_update_ui()

func _record_mistake(code: String, text: String, section: String) -> void:
	if exam.submitted() or training.mode == "demo":
		return
	var seconds := mistake_log.elapsed()
	if exam.active:
		seconds = exam.elapsed
	elif fault.active:
		seconds = fault._rank_time() if fault.run.kind == "rank" else float(fault.run.elapsed)
	mistake_log.record(code, text, section, seconds)
	if exam.active:
		exam.save()
	elif fault.active:
		fault.save()

func show_mistakes() -> void:
	if strip_practice.opened() or exam.modal_open() or fault.modal_open() or training.menu.visible or training.explanation.visible:
		return
	mistake_log.open_history(mistake_log.snapshot(), exam.active and exam.unsafe_drill)

func _input(event: InputEvent) -> void:
	if mistake_log.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_F12]:
			mistake_log.close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and not equipment.harness_drag and not equipment.dress_drag and catalog.work.drag_wire == null:
		if event.physical_keycode == KEY_F12:
			show_mistakes()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_F11 or (event.physical_keycode == KEY_ESCAPE and strip_practice.opened()):
			strip_practice.toggle()
			get_viewport().set_input_as_handled()
			return
		if strip_practice.opened():
			return
		if event.physical_keycode == KEY_F9:
			exam.toggle()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_F10:
			fault.toggle()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_ESCAPE and exam.dismiss_overlay():
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_ESCAPE and fault.dismiss_overlay():
			get_viewport().set_input_as_handled()
			return
	if (exam.modal_open() or fault.modal_open()) and event is InputEventKey:
		get_viewport().set_input_as_handled()
		return
	if mode == "equipment" and equipment.dress_drag:
		if event is InputEventMouseMotion:
			equipment.move_dress(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			equipment.finish_dress(orbit, event.position)
		elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			equipment.cancel_dress()
			equipment._refresh_dress()
		get_viewport().set_input_as_handled()
		return
	if mode == "equipment" and equipment.harness_drag:
		if event is InputEventMouseMotion:
			equipment.move_harness_drag(orbit, event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			equipment.finish_harness_drag(orbit, event.position)
		elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			equipment.harness_drag = false
		get_viewport().set_input_as_handled()
		return
	if mode != "equipment" or catalog.work.drag_wire == null:
		return
	if event is InputEventMouseMotion:
		equipment.drag_pointer(orbit, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			equipment.finish_drag()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			equipment.lift_drag(orbit, event.position, .005 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -.005)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		if event.pressed and event.physical_keycode == KEY_ESCAPE:
			equipment.cancel_drag()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if exam.modal_open() or fault.modal_open() or strip_practice.opened() or mistake_log.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F8:
			if exam.active:
				_equipment_notice("시험은 저장하고 나온 뒤 연습을 열 수 있습니다.")
			else:
				training.toggle_menu()
			return
		if event.physical_keycode == KEY_ESCAPE and training.dismiss_overlay():
			return
		if training.active() and event.physical_keycode in [KEY_F6, KEY_F7]:
			training.save_shortcut(event.physical_keycode == KEY_F7)
			return
	if training.mode == "demo" or training.menu.visible or training.explanation.visible:
		return
	if _handle_hotbar_input(event):
		get_viewport().set_input_as_handled()
		return
	if mode in ["room", "panel", "assembly", "equipment"] and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_F6, KEY_F7]:
			_save_equipment(event.physical_keycode == KEY_F7, event.physical_keycode == KEY_F7 and event.shift_pressed)
			return
	if mode == "equipment":
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_I: _open_zone("top")
				KEY_ESCAPE:
					if equipment.close_wiring_tool():
						return
					if drawing.visible:
						drawing.hide()
					elif equipment.meter_enabled:
						equipment.toggle_meter()
					else:
						_open_zone("top")
				KEY_V: _toggle_drawing()
				KEY_P: _set_mode("panel")
				KEY_M: equipment.toggle_meter()
				KEY_J: equipment.choose_dress_tool()
				KEY_F:
					if not equipment.meter_enabled:
						equipment._toggle_selected_terminal()
				KEY_Z: equipment.undo_wiring()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and (equipment.begin_dress(event.position) or equipment.begin_harness_drag(orbit, event.position)):
				return
			if event.pressed and event.shift_pressed and not equipment.meter_enabled:
				equipment.start_drag(orbit, event.position)
			elif event.pressed:
				equipment.click(orbit, event.position)
			else:
				equipment.release_pointer()
		else:
			_orbit_input(event)
		return
	if mode == "assembly":
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_H, KEY_ESCAPE]:
			_open_zone("top")
		else:
			assembly.handle_input(event)
			_update_visible_geometry()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB: _toggle_walk()
			KEY_0: _open_zone("all")
			KEY_V: _toggle_drawing()
			KEY_B: _toggle_catalog()
			KEY_H: _set_mode("assembly")
			KEY_I: _set_mode("equipment")
			KEY_P:
				if mode == "panel":
					_cancel()
				else:
					_set_mode("panel")
			KEY_K: _toggle_keyed_cover_preview()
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
				if mode not in ["bench", "catalog", "panel"]:
					if carry.cancel() or carry.undo_drop():
						status = "재료 이동을 되돌렸습니다."
						_update_ui()
	elif mode == "walk" and event is InputEventMouseMotion and not event.relative.is_zero_approx():
		walk.turn(event.relative)
	elif mode == "room":
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not preparation.held.is_empty():
			_place_preparation(carry.ray_hit(orbit, event.position, 18.0))
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and carry.held != null:
			_operate_carry()
		else:
			_orbit_input(event)

func _orbit_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			orbit.orbit(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			orbit.pan(event.relative)
		else:
			return
		_update_visible_geometry()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit.zoom(0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit.zoom(1.14)
		else:
			return
		_update_visible_geometry()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if exam.active:
			exam.save()
		if fault.active:
			fault.save()
	elif what in [NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		exam.tick_at = Time.get_ticks_msec()
		if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and mode == "walk":
			_set_mode(return_mode)

func _physics_process(delta: float) -> void:
	update_delay += delta
	if update_delay < 0.085:
		return
	update_delay = 0.0
	if drawing.visible:
		drawing.conducts = bench.state.conducts("TB.1.b", "R1.13")
	if mode in ["bench", "catalog", "panel", "assembly", "equipment"]:
		_update_ui()
		return
	var hit := _pointed_surface()
	hover_message = ""
	if carry.held != null:
		hover_message = carry.show_destination(hit)
	elif not hit.is_empty() and hit.collider.has_meta("part_title"):
		hover_message = "%s · R로 집기" % hit.collider.get_meta("part_title")
	_update_ui()

func _build_interface(theme: Theme) -> void:
	workshop_hud.layer = 2
	add_child(workshop_hud)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = theme
	workshop_hud.add_child(ui)

	var toolbar := _hud_panel(ui, Control.PRESET_TOP_WIDE, Vector2(12, 9), Vector2(-12, 46))
	var header := _hud_row(toolbar)
	_text(header, "1과제", 15, TaskWorkshopTheme.INK)
	prepare_badge = _text(header, "과제 준비", 13, TaskWorkshopTheme.AMBER)
	prep_start_button = _menu_button(header, "과제 시작", preparation.begin_work)
	prep_start_button.theme_type_variation = "PrimaryAction"
	for i in range(TaskWorkshopChecklist.STAGES.size()):
		var stage := _menu_button(header, TaskWorkshopChecklist.STAGES[i], _open_task_stage.bind(i))
		stage.toggle_mode = true
		stage.theme_type_variation = "StageAction"
		stage_buttons.append(stage)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)
	clock_label = _text(header, "준비 0:00", 12, TaskWorkshopTheme.MUTED)
	mistakes_button = _menu_button(header, "실수 0", show_mistakes)
	mistakes_button.tooltip_text = "실수 기록 · F12"
	_menu_button(header, "메인", _open_main_menu)
	drawing_button = _menu_button(header, "회로도", _toggle_drawing)
	drawing_button.toggle_mode = true
	_popup_menu(header, "작업 메뉴", [
		["기구 해설  B", _toggle_catalog], ["시험  F9", exam.toggle], ["고장 실습  F10", fault.toggle],
		["선 따기·기록  F11", strip_practice.toggle], ["검사표", _open_inspection_tab.bind(2)],
		["배선 목록", _open_wire_panel.bind(false)], ["단자 검색", _open_wire_panel.bind(true)],
		["시연 보기", _open_task_demo], ["조작판 뒤집기", _turn_operator], ["되돌리기", _undo_current_work],
	])

	checklist = TaskWorkshopChecklist.new()
	ui.add_child(checklist)
	checklist.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	checklist.offset_left = -264
	checklist.offset_right = 0
	checklist.offset_top = TaskWorkshopTheme.BODY_TOP
	checklist.offset_bottom = -75
	room_materials = _hud_panel(ui, Control.PRESET_LEFT_WIDE, Vector2(6, TaskWorkshopTheme.BODY_TOP), Vector2(252, -75))
	room_materials.theme_type_variation = "SidePane"
	var stock := VBoxContainer.new()
	room_materials.add_child(stock)
	_text(stock, "재료함", 18, TaskWorkshopTheme.INK)
	_menu_button(stock, "조작판 기구", _open_task_stage.bind(0))
	_menu_button(stock, "덕트·찬넬과 제어판 기구", _open_task_stage.bind(1))
	_menu_button(stock, "전원 케이블", _pick_room_material.bind(room.cord))
	_menu_button(stock, "컨베이어", _pick_room_material.bind(room.conveyor))
	left_toggle = _menu_button(ui, "‹", _toggle_material_panel)
	left_toggle.position = Vector2(254, TaskWorkshopTheme.BODY_TOP + 7)
	right_toggle = _menu_button(ui, "›", _toggle_checklist)
	right_toggle.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_toggle.offset_left = -295
	right_toggle.offset_right = -266
	right_toggle.offset_top = TaskWorkshopTheme.BODY_TOP + 7
	right_toggle.offset_bottom = TaskWorkshopTheme.BODY_TOP + 40

	hotbar = TaskWorkshopHotbar.new()
	ui.add_child(hotbar)
	hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar.offset_left = -224
	hotbar.offset_right = 224
	hotbar.offset_top = -67
	hotbar.offset_bottom = -11
	hotbar.slot_selected.connect(_activate_hotbar_slot)

	var name_plate := _hud_panel(ui, Control.PRESET_CENTER_BOTTOM, Vector2(-180, -101), Vector2(180, -73))
	hotbar_name = _text(name_plate, "", 14, TaskWorkshopTheme.INK)
	hotbar_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hotbar_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	next_step_button = _menu_button(ui, "", _advance_current_work)
	next_step_button.theme_type_variation = "PrimaryAction"
	next_step_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	next_step_button.offset_left = -112
	next_step_button.offset_right = 112
	next_step_button.offset_top = -144
	next_step_button.offset_bottom = -108
	wiring_views = _hud_panel(ui, Control.PRESET_BOTTOM_RIGHT, Vector2(-272, -102), Vector2(-12, -63))
	var wire_views := _hud_row(wiring_views)
	_menu_button(wire_views, "제어판", equipment._view.bind("panel"))
	_menu_button(wire_views, "HMI 뒷면", equipment._view.bind("hmi_back"))
	_menu_button(wire_views, "외부선", equipment._view.bind("external"))
	var pin_plate := _hud_panel(ui, Control.PRESET_TOP_LEFT, Vector2.ZERO, Vector2(126, 33))
	terminal_hint = _text(pin_plate, "", 12, TaskWorkshopTheme.INK)
	hotbar_page_button = _menu_button(ui, "부품 1/2 · Q", _flip_hotbar_page)
	hotbar_page_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_page_button.offset_left = 234
	hotbar_page_button.offset_right = 340
	hotbar_page_button.offset_top = -54
	hotbar_page_button.offset_bottom = -19

	var dock := _hud_panel(ui, Control.PRESET_BOTTOM_RIGHT, Vector2(-84, -56), Vector2(-12, -12))
	var row := _hud_row(dock)
	var shortcuts := ["0", "6", "7", "8", "9"]
	var views: Array = []
	var index := 0
	for id in ZONE_NAMES:
		views.append(["%s  Alt+%s" % [ZONE_NAMES[id], shortcuts[index]], _open_zone.bind(id)])
		index += 1
	views.append(["1인칭 / 정밀 보기  Tab", _toggle_walk])
	var detail_start := views.size()
	views.append_array([["제어판 사선", catalog._preset.bind("oblique")],
		["제어판 상단", catalog._preset.bind("top")], ["제어판 낮은 시점", catalog._preset.bind("side")],
		["제어판 회전  T", catalog._rotate_plate]])
	var view_menu := _popup_menu(row, "보기", views)
	view_menu.about_to_popup.connect(func() -> void:
		var popup := view_menu.get_popup()
		for i in range(detail_start, popup.item_count):
			popup.set_item_disabled(i, mode not in ["catalog", "panel"]))
	keyed_cover_button = _menu_button(ui, "열쇠 덮개 K", _toggle_keyed_cover_preview)
	keyed_cover_button.toggle_mode = true
	keyed_cover_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	keyed_cover_button.offset_left = -195
	keyed_cover_button.offset_right = -94
	keyed_cover_button.offset_top = -52
	keyed_cover_button.offset_bottom = -16

	controls = _hud_panel(ui, Control.PRESET_BOTTOM_LEFT, Vector2(12, -75), Vector2(335, -12))
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 3)
	controls.add_child(footer)
	view_label = _text(footer, "", 12, TaskWorkshopTheme.MUTED)
	room_status = _text(footer, "", 13, TaskWorkshopTheme.INK)
	room_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	room_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_status.max_lines_visible = 2
	reticle = _text(ui, "+", 23, Color("#f5ead9"))
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.offset_left = -14
	reticle.offset_right = 14
	reticle.offset_top = -18
	reticle.offset_bottom = 18
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var drawing_layer := CanvasLayer.new()
	drawing_layer.layer = 4
	add_child(drawing_layer)
	drawing.theme = theme
	drawing_layer.add_child(drawing)
	drawing.position = Vector2(808, TaskWorkshopTheme.BODY_TOP)
	drawing.hide()
	drawing.visibility_changed.connect(func() -> void: drawing_button.set_pressed_no_signal(drawing.visible))

func _update_ui() -> void:
	match mode:
		"walk": view_label.text = "1인칭 이동"
		"catalog": view_label.text = "기구 해설"
		"panel": view_label.text = "제어판 작업"
		"assembly": view_label.text = "HMI 조립"
		"equipment":
			task_stage = 3 if equipment.pages.current_tab == 1 else 4
			view_label.text = "배선" if task_stage == 3 else "동작 검사"
		_: view_label.text = ZONE_NAMES[zone]
	reticle.visible = mode == "walk"
	keyed_cover_button.visible = mode == "room" and zone == "side"
	keyed_cover_button.text = "열린 면 보기 K" if room.controller_cover_preview else "열쇠 덮개 K"
	keyed_cover_button.set_pressed_no_signal(room.controller_cover_preview)
	if carry.held:
		room_status.text = "%s · %s" % [carry.held.get_meta("part_title"), hover_message if not hover_message.is_empty() else "들고 있음"]
	else:
		room_status.text = hover_message if not hover_message.is_empty() else status
		match mode:
			"assembly": room_status.text = assembly.status_label.text
			"equipment": room_status.text = equipment.status.text
			"panel": room_status.text = catalog.work.feedback.text
			"bench": room_status.text = bench.status
	if not preparation.completed and mode in ["room", "walk"]:
		room_status.text = preparation.guidance()
	controls.visible = not room_status.text.is_empty()
	room.operator_stand.visible = not (mode == "assembly" and not assembly.front or mode == "equipment" and equipment.focus == "hmi_back")
	_refresh_terminal_hint()
	_refresh_task_hud()

func _refresh_task_hud() -> void:
	var preparing := not preparation.completed
	var show_stages := not preparing and not exam.active and not fault.active and not training.active()
	prepare_badge.visible = not show_stages
	if preparing:
		prepare_badge.text = "준비 %d/%d" % [preparation.placed.size(), TaskWorkshopPreparation.ITEMS.size()]
	elif exam.active:
		prepare_badge.text = "시험 모드"
	elif fault.active:
		prepare_badge.text = "고장 실습"
	else:
		prepare_badge.text = "시연 보기" if training.mode == "demo" else "단계별 연습"
	prep_start_button.visible = preparing and preparation.placed.size() == TaskWorkshopPreparation.ITEMS.size()
	prep_start_button.disabled = not preparation.held.is_empty()
	var tasks := TaskWorkshopChecklist.tasks_for(self, task_stage)
	for i in range(stage_buttons.size()):
		var button := stage_buttons[i]
		button.visible = show_stages
		if show_stages:
			var items := tasks if i == task_stage else TaskWorkshopChecklist.tasks_for(self, i)
			var done := TaskWorkshopChecklist.done_count(items)
			button.text = "%s  %s  %d/%d" % ["✓" if done == items.size() else str(i + 1),
				TaskWorkshopChecklist.STAGES[i], done, items.size()]
			button.set_pressed_no_signal(task_stage == i)
	var seconds := preparation.elapsed if preparing else maxf(0.0, mistake_log.elapsed() - preparation.elapsed)
	var time_prefix := "준비 " if preparing else ""
	if exam.active and not preparing:
		time_prefix = "남은 "
		seconds = maxf(0.0, TaskExamScore.LIMIT - exam.elapsed)
	var clock := TaskExamSession.format_time(seconds)
	clock_label.text = time_prefix + (clock.substr(2) if seconds < 3600.0 else clock)
	mistakes_button.text = "실수 %d" % mistake_log.data.count

	room_materials.visible = left_open and not preparing and mode in ["room", "walk"]
	left_toggle.text = "‹" if left_open else ("조작" if mode == "equipment" else "재료함")
	left_toggle.tooltip_text = "재료함 접기" if left_open else "재료함 펴기"
	left_toggle.position.x = _material_edge() if left_open else 12.0
	var wire_panel_open := mode == "equipment" and equipment.wiring_tools.visible
	var right_available := not drawing.visible and not wire_panel_open and not training.active() and mode != "bench"
	checklist.visible = right_open and right_available
	right_toggle.visible = right_available
	right_toggle.text = "›" if right_open else "할 일"
	right_toggle.tooltip_text = "할 일 접기" if right_open else "할 일 펴기"
	right_toggle.offset_right = -266 if right_open else -12
	right_toggle.offset_left = -293 if right_open else -67
	if checklist.visible:
		checklist.refresh(preparing, task_stage, tasks)

	_refresh_hotbar()
	_refresh_next_step()

func _refresh_hotbar() -> void:
	hotbar.visible = mode not in ["bench", "catalog"] and training.mode != "demo" and not exam.submitted()
	hotbar_page_button.visible = hotbar.visible and mode == "assembly"
	hotbar_page_button.text = ("본체" if hmi_hotbar_page == 0 else "고정") + " %d/2 · Q" % (hmi_hotbar_page + 1)
	var name_plate := hotbar_name.get_parent() as Control
	if not hotbar.visible:
		name_plate.hide()
		return
	var slots: Array = []
	var equipped := ""
	match mode:
		"assembly":
			slots.append(["hand", "손", 0, true, ""])
			for part: Array in HMI_SLOTS[hmi_hotbar_page]:
				var id: String = part[0]
				slots.append([id, TaskOperatorAssembly.STOCK[id][0], -1,
					assembly.remaining(id) > 0 and not assembly.state.mounted, part[1]])
			if hmi_hotbar_page == 1:
				slots.append_array([["label", "견출지", 8, assembly.front, ""],
					["remove", "부품 분해", 11, not assembly.state.mounted, ""]])
			if assembly.label_tool:
				equipped = "label"
			elif assembly.removing:
				equipped = "remove"
			else:
				equipped = "hand" if assembly.selected.is_empty() else assembly.selected
		"panel":
			var work := catalog.work
			slots = _hotbar_items(PANEL_SLOTS[work.state.stage])
			if work.tool_list.selected >= 0:
				equipped = TaskPanelWork.TOOLS[work.tool_list.selected][0]
			if work.state.stage == 0:
				slots[4][1] = "장갑 착용 중" if work.state.gloves else "장갑 착용"
				if work.state.gloves and work.tool_list.selected == hotbar_glove_tool_index:
					equipped = "gloves"
		"equipment":
			slots = _hotbar_items(EQUIPMENT_SLOTS, catalog.work.state.stage == 1)
			slots[3][3] = true
			if equipment.meter_enabled:
				equipped = "meter"
			elif equipment.pages.current_tab == 1:
				equipped = "wire:%d" % equipment.wire_tool.selected
		_:
			slots.append(["hand", "손", 0, true, ""])
			if not preparation.completed:
				var index := 0
				for key in TaskWorkshopPreparation.ITEMS:
					slots.append([key, TaskWorkshopPreparation.ITEMS[key][0], -1,
						not preparation.placed.has(key), PREP_SLOT_LABELS[index]])
					index += 1
				equipped = "hand" if preparation.held.is_empty() else preparation.held
			else:
				var part_slots := _carry_slots()
				var names := ["철판", "전원", "벨트"]
				equipped = "hand"
				for i in range(part_slots.size()):
					var part: StaticBody3D = part_slots[i]
					var id := "carry:%d" % i
					var available: bool = part == carry.held or (part.visible and not part.get_meta("fixture_lock", false))
					slots.append([id, part.get_meta("part_title"), -1, available, names[i]])
					if part == carry.held:
						equipped = id
	hotbar.show_tools(slots, equipped)
	var caption := hotbar.selected_name
	if mode == "assembly" and equipped in TaskOperatorAssembly.STOCK:
		caption = "%s · 남은 %d개" % [TaskOperatorAssembly.STOCK[equipped][0], assembly.remaining(equipped)]
	elif mode == "panel" and catalog.work.state.stage == 0 and equipped != "gloves":
		caption += " · 장갑 %s" % ("착용" if catalog.work.state.gloves else "미착용")
	elif mode == "equipment" and equipment.pages.current_tab == 1:
		var count := equipment.internal_progress()
		var progress := "삽입 %d/122 · 체결 %d/122" % [count.x, count.y]
		caption = progress if caption.is_empty() else caption + " · " + progress
	hotbar_name.text = caption
	name_plate.visible = not caption.is_empty()

func _hotbar_items(definition: Array, enabled := true) -> Array:
	var slots: Array = []
	for item: Array in definition:
		slots.append([item[0], item[1], item[2], enabled, item[3] if item.size() == 4 else ""])
	return slots

func _carry_slots() -> Array[StaticBody3D]:
	return [room.parts[0], room.cord, room.conveyor]

func _activate_hotbar_slot(index: int) -> void:
	if not hotbar.visible or training.menu.visible or training.explanation.visible or exam.modal_open() or fault.modal_open() or strip_practice.opened() or mistake_log.visible:
		return
	var id: String = hotbar.entries[index][0]
	match mode:
		"assembly":
			match id:
				"hand": assembly.clear_selection()
				"label":
					if not assembly.label_tool:
						assembly._toggle_labels()
				"remove":
					if assembly.label_tool:
						assembly.clear_selection()
					if not assembly.removing:
						assembly._toggle_remove()
				_: assembly.select_part(id)
		"panel":
			if id == "gloves":
				if not catalog.work.state.gloves:
					catalog.work._toggle_gloves()
				hotbar_glove_tool_index = catalog.work.tool_list.selected
			else:
				hotbar_glove_tool_index = -1
				catalog.work._select(id)
		"equipment":
			equipment.pages.current_tab = 1
			if id == "meter":
				if not equipment.meter_enabled:
					equipment.toggle_meter(false)
			else:
				if equipment.meter_enabled:
					equipment.toggle_meter()
				var tool := int(id.get_slice(":", 1))
				equipment.wire_tool.select(tool)
				equipment._wiring_tool_selected(tool, false)
		_:
			if id == "hand":
				preparation.cancel()
				carry.cancel()
			elif not preparation.completed:
				if preparation.held != id:
					preparation.pick(id, false)
			else:
				var part: StaticBody3D = _carry_slots()[int(id.get_slice(":", 1))]
				if carry.held != part:
					carry.cancel()
					_pick_room_material(part)
	_update_ui()

func _flip_hotbar_page() -> void:
	hmi_hotbar_page = 1 - hmi_hotbar_page
	_refresh_hotbar()

func _handle_hotbar_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode
		if event.alt_pressed:
			match key:
				KEY_0: _open_zone("all")
				KEY_6: _open_zone("bench")
				KEY_7: _open_zone("floor")
				KEY_8: _open_zone("top")
				KEY_9: _open_zone("side")
				_: return false
			return true
		if not hotbar.visible or event.ctrl_pressed or event.shift_pressed or event.meta_pressed:
			return false
		if key == KEY_Q and hotbar_page_button.visible:
			_flip_hotbar_page()
			return true
		if key >= KEY_1 and key <= KEY_9:
			hotbar.choose(key - KEY_1)
			return true
		if key >= KEY_KP_1 and key <= KEY_KP_9:
			hotbar.choose(key - KEY_KP_1)
			return true
	elif event is InputEventMouseButton and event.pressed and hotbar.visible and not event.ctrl_pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			hotbar.cycle(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			return true
	return false

func _open_main_menu() -> void:
	if not exam.active and not fault.active:
		training.toggle_menu()

func _open_task_demo() -> void:
	if preparation.completed and not exam.active and not fault.active and not training.active():
		training.start_demo()
	else:
		_equipment_notice("준비를 마치고 자유 작업에서 시연을 볼 수 있어요.")

func _turn_operator() -> void:
	_set_mode("assembly")
	if mode == "assembly":
		assembly._flip()

func _open_task_stage(stage: int) -> void:
	if not preparation.completed:
		return
	var work := catalog.work
	match stage:
		0: _set_mode("assembly")
		1, 2, 5:
			_set_mode("panel")
			if stage == 5 and work.state.stage == 1 and work.devices_fitted():
				task_stage = 5
				work._select("cover")
			elif stage != task_stage:
				work._refresh("가공부터 마치고 작업 책상으로 옮기세요." if work.state.stage == 0 else
					"철판이 놓인 자리에서 현재 단계를 진행하세요.")
		3, 4:
			if work.state.stage != 1 or not work.devices_fitted():
				_set_mode("panel")
				work._refresh("먼저 작업 책상에 제어판을 놓고 기구와 스톱퍼를 장착하세요.")
			else:
				_open_inspection_tab(1 if stage == 3 else 0)
	_update_ui()

func _refresh_next_step() -> void:
	var work := catalog.work
	var title := ""
	if preparation.completed and not training.active() and not fault.active and not exam.modal_open():
		if mode == "panel":
			match int(work.state.stage):
				0:
					if work.fabrication_ready():
						title = "작업 책상으로 옮기기"
				1:
					if equipment.can_transport():
						title = "로봇 옆면으로 옮기기"
					elif work.devices_fitted():
						title = "배선 시작"
				2: title = "클램프 고정 %d/4" % work._count("clamp_", 4)
		elif mode == "equipment" and equipment.transport_inspection_passed():
			if equipment.has_external_connections():
				title = "차단기 내리기" if equipment.circuit.inputs.mcb else "외부선 분리"
			elif equipment.can_transport():
				title = "로봇 옆면으로 옮기기"
	next_step_button.visible = not title.is_empty()
	next_step_button.text = title
	next_step_button.disabled = title.begins_with("클램프 고정")

func _advance_current_work() -> void:
	match next_step_button.text:
		"작업 책상으로 옮기기": catalog.work.move_panel()
		"배선 시작": _open_inspection_tab(1)
		"차단기 내리기": equipment._mcb()
		"외부선 분리": equipment._release_external()
		"로봇 옆면으로 옮기기":
			_set_mode_if_needed("panel")
			catalog.work.move_panel()
	_update_ui()

func _refresh_terminal_hint() -> void:
	var plate := terminal_hint.get_parent() as Control
	var wiring_active := mode == "equipment" and equipment.pages.current_tab == 1
	wiring_views.visible = wiring_active and not training.active()
	plate.hide()
	if not wiring_active or equipment.meter_enabled:
		return
	var point := equipment.selected_contact()
	if not point.is_finite() or orbit.is_position_behind(point):
		return
	var pixel := orbit.unproject_position(point)
	var safe := get_viewport().get_visible_rect().grow(-45)
	if not safe.has_point(pixel):
		return
	terminal_hint.text = "%s · %s" % [equipment.selected_terminal,
		"체결" if equipment.wiring.clamped.has(equipment.selected_terminal) else "풀림"]
	plate.position = (pixel + Vector2(10, -38)).clamp(safe.position, (safe.end - plate.size).max(safe.position))
	plate.show()

func _panel_stage_changed() -> void:
	if mode == "panel":
		task_stage = [1, 2, 5][catalog.work.state.stage]

func _open_inspection_tab(tab: int) -> void:
	_set_mode_if_needed("equipment")
	if mode == "equipment":
		equipment.pages.current_tab = tab
		if tab == 1:
			equipment._view("panel")
		task_stage = 3 if tab == 1 else 4
		_refresh_task_hud()

func _open_wire_panel(search: bool) -> void:
	_open_inspection_tab(1)
	if mode != "equipment":
		return
	if search:
		equipment.wiring_tools.show_search()
	else:
		equipment._show_wire_exchange()

func _undo_current_work() -> void:
	match mode:
		"assembly": assembly.undo()
		"panel": catalog.work.undo()
		"equipment": equipment.undo_wiring()
		"bench": bench._undo()
		_:
			if not carry.cancel():
				carry.undo_drop()

func _set_mode_if_needed(next: String) -> void:
	if mode != next:
		_set_mode(next)

func _pick_room_material(part: StaticBody3D) -> void:
	if carry.held == part:
		carry.cancel()
	elif part.visible and carry.pick({"collider": part}):
		status = "%s 이동 중" % part.get_meta("part_title")
	_update_ui()

func _toggle_material_panel() -> void:
	left_open = not left_open
	_apply_material_visibility()
	_refresh_task_hud()

func _apply_material_visibility() -> void:
	preparation.set_tray_allowed(left_open and mode in ["room", "walk"])
	bench.action_card.visible = left_open
	assembly.material_card.visible = left_open
	equipment.control_card.visible = left_open
	catalog.reference_card.visible = left_open and mode == "catalog"
	catalog.work_card.get_parent().visible = left_open and mode == "panel"

func _material_edge() -> float:
	var panel: Control
	match mode:
		"bench": panel = bench.action_card
		"assembly": panel = assembly.material_card
		"equipment": panel = equipment.control_card
		"catalog": panel = catalog.reference_card
		"panel": panel = catalog.work_card.get_parent()
		_: panel = room_materials if preparation.completed else preparation.tray
	return panel.get_global_rect().end.x + 2.0

func _toggle_checklist() -> void:
	right_open = not right_open
	_refresh_task_hud()

func _menu_button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _hud_panel(parent: Control, anchor: Control.LayoutPreset, start: Vector2, end: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme_type_variation = "WorkshopChrome"
	parent.add_child(panel)
	panel.set_anchors_preset(anchor)
	panel.offset_left = start.x
	panel.offset_top = start.y
	panel.offset_right = end.x
	panel.offset_bottom = end.y
	return panel

func _hud_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row

func _text(parent: Control, value: String, size: int, color: Color) -> Label:
	var text := Label.new()
	text.text = value
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("font_size", size)
	text.add_theme_color_override("font_color", color)
	parent.add_child(text)
	return text

func _popup_menu(parent: Control, title: String, entries: Array) -> MenuButton:
	var menu := MenuButton.new()
	menu.text = title
	menu.focus_mode = Control.FOCUS_NONE
	menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(menu)
	var popup := menu.get_popup()
	for row: Array in entries:
		popup.add_item(row[0])
	popup.id_pressed.connect(func(index: int) -> void:
		var action: Callable = entries[index][1]
		action.call())
	return menu
