class_name TaskEquipmentCheck
extends Node3D

signal drawing_requested
signal control_pressed(id: String, prior_direction: int)
signal external_release_requested
signal fault_session_requested
signal fault_review_requested
signal wire_connected
signal mistake(code: String, text: String)

signal focus_requested(at: Vector3, view_pitch: float, distance: float, yaw: float)

# Recognize retired terminal IDs when reading older workspace saves.
const RETIRED_TERMINALS := ["SIMROBOT.V", "SIMROBOT.G", "SIMROBOT.IN", "SIMROBOT.OUT"]

const CHECK_OUTPUTS := ["HMI", "PLC", "BZ", "FR", "BR"]
const MOTION_MARKS := {"power": 2.0, "auto_on": 3.0, "auto_off": 3.0, "manual": 1.0,
	"forward": 2.0, "stop_forward": 1.0, "reverse": 2.0, "stop_reverse": 1.0, "stop_button": 2.0}
const CABLE_LABELS := {"PWR": "전원선", "CV": "컨베이어선", "OP": "조작판선", "plug": "멀티탭 플러그"}
const CABLE_VIEWS := ["external", "power_leads", "cv_leads", "hmi_back"]
const TERMINAL_GROUP_VIEWS := {"PWR": "power_leads", "CV": "cv_leads", "OP": "hmi_back"}
const TERMINAL_LABELS := {"PWR": "전원 케이블", "CV": "컨베이어", "HMI": "HMI 터치 패널",
	"PB1": "시작 버튼", "PB0": "정지 버튼", "SS": "선택 스위치", "EMS": "비상정지",
	"BZ": "부저", "WL1": "흰색 램프", "WL2": "흰색 램프",
	"RL": "빨간 램프", "GL": "녹색 램프", "YL": "노란 램프"}
var pages: TabContainer

const REAR_TIE := 6
const CUT_TAIL := 7
const WRAP_BAND := 8
const TUCK_BAND := 9
const DRESS_WIRE := 10

var dress_select: Array = []
var dress_drag := false
var dress_start := Vector2.ZERO
var dress_box := Panel.new()

var harness_drag := false
var harness_start := Vector2.ZERO
var band_distance := -1.0
var band_start := -1.0
var finish_target: MeshInstance3D

var room: TaskWorkshopRoom
var catalog: TaskDeviceInspection
var assembly: TaskOperatorAssembly
var circuit := TaskEquipmentCircuit.new()
var wires: Array = []
var live_wires: Array = []
var task_wires: Array = []
var wiring := TaskWiringSetup.new()
var wire_history: Array[Dictionary] = []
var timing: Dictionary
var timer_controls: Dictionary = {}
var pack := -1.0
var hold_pack := false
var socket := -1
var active := false
var guided := false
var guided_wire_allowed: Callable
var demo_controlled := false
var exam_mode := false
var fault_mode := false
var exam_transport_allowed: Callable
var reference_button: Button
var review_button: Button
var elapsed := 0.0
var ui := CanvasLayer.new()
var status: Label
var motion: Label
var signals_label: Label
var wire_list: OptionButton
var wiring_tools := TaskWiringTools.new()
var trace_marks := Node3D.new()
var trace_mesh := MeshInstance3D.new()
var trace_material := StandardMaterial3D.new()
var trace_ring := TorusMesh.new()
var trace_terminal := ""
var trace_follow := false
var trace_members: Dictionary = {}
var trace_edges: Array[String] = []
var wire_tool: OptionButton
var wire_status: Label
var review_view: RichTextLabel
var exercise_button: Button
var timed_button: Button
var review_results: Dictionary = {}
var exercise_origin: Dictionary = {}
var exercise_time := 0.0
var exercise_kind := ""
var last_attempt: Dictionary = {}
var exercise_clock: Label
var terminals_a: OptionButton
var terminals_b: OptionButton
var meter_button: Button
var meter_probes: Array[Node3D] = []
var meter_enabled := false
var meter_red := ""
var meter_black := ""
var meter_hint := ""
var plug_button: Button
var mcb_button: Button
var mode_button: Button
var hold_button: Button
var focus: String = "belt"
var terminal_ids: Dictionary = {}
var lamp_covers: Dictionary = {}
var belt_marker: MeshInstance3D
var belt_phase := 0.0
var buzzer := AudioStreamPlayer3D.new()
var hmi_status := Label3D.new()
var checks := {}
var control_card: PanelContainer
var pending_terminal := ""
var selected_terminal := ""
var internal_wire_counts := Vector2i.ZERO
var held_control := ""
var external_cables := TaskWorkshopCables.new()
var driver: Node3D
var drive_motion: Tween

func setup(scene_room: TaskWorkshopRoom, devices: TaskDeviceInspection, hmi: TaskOperatorAssembly, theme: Theme) -> void:
	room = scene_room
	catalog = devices
	assembly = hmi
	catalog.work.hardware_changed.connect(_invalidate_check)
	catalog.work.station_changed.connect(refresh_external)
	assembly.hardware_changed.connect(_invalidate_check)
	add_child(external_cables)
	external_cables.setup(room, catalog, assembly, circuit.reference.pins)
	external_cables.rebuilt.connect(_update_external_status)
	catalog.work.unplugged_device = _device_unwired
	timing = circuit.reference.timers.duplicate()
	_build_ui(theme)
	for key in TaskOperatorAssembly.HOLES:
		var hole: Array = TaskOperatorAssembly.HOLES[key]
		if hole[3] in TaskEquipmentCircuit.LAMPS:
			var at := Vector3((hole[0] - 187.5) * .001, (135.0 - hole[1]) * .001, .0174)
			var node := TaskEquipmentMesh.round_part(room.operator_panel, at, .0084, .002, Color("#fcf3bd"))
			node.rotation.x = PI / 2
			node.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			node.hide()
			lamp_covers[hole[3]] = node
	belt_marker = TaskEquipmentMesh.block(room.conveyor, Vector3(0, .0512, .0432),
		Vector3(.0012, .0003, .048), Color("#3b9451"))
	belt_marker.hide()
	_build_outputs()
	_build_meter_probes()
	_build_trace()
	finish_target = TaskEquipmentMesh.round_part(self, Vector3.ZERO, .017, .006, Color("#f7b948"))
	finish_target.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish_target.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	finish_target.hide()
	set_active(false)

func set_active(enabled: bool) -> void:
	if active and not enabled:
		if catalog.work.drag_wire != null:
			catalog.work.stop_wire_drag()
		if driver != null:
			driver.hide()
		finish_exercise()
		circuit.inputs.mcb = false
		release_pointer()
		pending_terminal = ""
		selected_terminal = ""
		_set_meter(false)
		harness_drag = false
		cancel_dress()
		catalog.work.draw_dress_targets(false, {}, [], [])
		finish_target.hide()
		wiring_tools.hide()
		_clear_trace()
		external_cables.show_ports("")
		_tick(0)
	active = enabled
	ui.visible = enabled
	if enabled:
		if terminal_ids.is_empty():
			_load_terminals()
		_view("belt")
		_show_review()
	_update_text()

func _build_ui(theme: Theme) -> void:
	ui.layer = 3
	add_child(ui)
	var shell := PanelContainer.new()
	control_card = shell
	shell.theme = theme
	shell.theme_type_variation = "SidePane"
	ui.add_child(shell)
	shell.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shell.offset_left = 6
	shell.offset_right = 324
	shell.offset_top = TaskWorkshopTheme.BODY_TOP
	shell.offset_bottom = -35
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	shell.add_child(scroll)
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(card)
	var title := Label.new()
	title.text = "기구 동작 검사"
	title.add_theme_font_size_override("font_size", 21)
	card.add_child(title)
	var views := HBoxContainer.new()
	card.add_child(views)
	for choice in [["belt", "컨베이어"], ["hmi", "조작판"], ["outlet", "멀티탭"], ["panel", "제어판"]]:
		_button(views, choice[1], _view.bind(choice[0]))
	pages = TabContainer.new()
	pages.tab_changed.connect(_update_cable_ports)
	card.add_child(pages)
	var operating := VBoxContainer.new()
	operating.name = "동작"
	pages.add_child(operating)
	var wiring_tab := VBoxContainer.new()
	wiring_tab.add_theme_constant_override("separation", 3)
	wiring_tab.name = "배선"
	pages.add_child(wiring_tab)
	var review_tab := VBoxContainer.new()
	review_tab.name = "검사표"
	pages.add_child(review_tab)
	var power := HBoxContainer.new()
	operating.add_child(power)
	plug_button = _button(power, "플러그 연결", func() -> void: _plug(maxi(0, socket)))
	mcb_button = _button(power, "MCB 켜기", _mcb)
	mode_button = _button(power, "SS 자동", _switch_mode)
	var operator := HBoxContainer.new()
	operating.add_child(operator)
	_momentary(operator, "PB1", "pb1")
	_momentary(operator, "PB0", "pb0")
	_momentary(operator, "부저 시험", "plc_out")
	_button(operator, "EMS", _emergency)
	var pack_tools := HBoxContainer.new()
	operating.add_child(pack_tools)
	_button(pack_tools, "S1에 팩 놓기", _place_pack.bind(.16))
	_button(pack_tools, "S2에 팩 놓기", _place_pack.bind(.34))
	_button(pack_tools, "팩 회수", _place_pack.bind(-1.0))
	hold_button = _button(operating, "팩 붙잡기", _toggle_hold)
	hold_button.toggle_mode = true
	var timer_row := HBoxContainer.new()
	operating.add_child(timer_row)
	for id in TaskEquipmentCircuit.TIMERS:
		var setting := SpinBox.new()
		setting.prefix = id + " "
		setting.min_value = 0.0
		setting.max_value = 30.0
		setting.step = .5
		setting.value = timing[id]
		setting.value_changed.connect(_timer_changed.bind(id))
		timer_row.add_child(setting)
		timer_controls[id] = setting
	reference_button = _button(wiring_tab, "122가닥 예제와 외부선 불러오기", use_reference)
	terminals_a = _options(wiring_tab)
	terminals_b = _options(wiring_tab)
	terminals_a.item_selected.connect(_select_terminal_from.bind(terminals_a))
	terminals_b.item_selected.connect(_select_terminal_from.bind(terminals_b))
	var insert_row := HBoxContainer.new()
	wiring_tab.add_child(insert_row)
	_button(insert_row, "양끝 삽입", _connect_selected)
	_button(insert_row, "체결·풀기 F", _toggle_selected_terminal)
	var meter_row := HBoxContainer.new()
	wiring_tab.add_child(meter_row)
	meter_button = _button(meter_row, "테스터 M", toggle_meter)
	meter_button.toggle_mode = true
	_button(meter_row, "선택 단자 측정", _measure_selected_terminals)
	wire_list = _options(wiring_tab)
	wire_list.item_selected.connect(func(_index: int) -> void: _highlight_selected())
	var edit_row := HBoxContainer.new()
	wiring_tab.add_child(edit_row)
	_button(edit_row, "선 제거", _disconnect_selected)
	_button(edit_row, "경로 초기화", _clear_guides)
	wire_tool = _options(wiring_tab)
	for action in ["단자 삽입", "단자 체결·풀기", "덕트 경유점 추가", "제어판 타이", "제어판 밴드", "제어판 타이·밴드 제거",
			"조작판 타이", "니퍼 · 타이 꼬리", "헬리컬 밴드 모으기·감기", "감은 밴드 덕트에 넣기", "선 정리 J"]:
		wire_tool.add_item(action)
	wire_tool.item_selected.connect(_wiring_tool_selected)
	var dress_style := StyleBoxFlat.new()
	dress_style.bg_color = Color(0.18, 0.72, 0.7, .14)
	dress_style.border_color = Color("#83eee0")
	dress_style.set_border_width_all(1)
	dress_box.add_theme_stylebox_override("panel", dress_style)
	dress_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(dress_box)
	dress_box.hide()
	var route_views := _options(wiring_tab)
	for caption in ["외부선 시점", "전체 배선 · 경유점", "전원 케이블 선 끝", "컨베이어 선 끝", "조작판 뒷면 단자"]:
		route_views.add_item(caption)
	route_views.item_selected.connect(func(index: int) -> void:
		route_views.select(0)
		if index > 0:
			_view(CABLE_VIEWS[index - 1]))
	wire_status = Label.new()
	wire_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wiring_tab.add_child(wire_status)
	var reference_row := HBoxContainer.new()
	wiring_tab.add_child(reference_row)
	_button(reference_row, "회로도 V", func() -> void: drawing_requested.emit())
	_button(reference_row, "단자 찾기", wiring_tools.show_search)
	_button(reference_row, "배선 목록", _show_wire_exchange)
	var actions := HBoxContainer.new()
	wiring_tab.add_child(actions)
	_button(actions, "되돌리기 Z", undo_wiring)
	_button(actions, "운반용 외부선 분리", _release_external)
	review_button = _button(review_tab, "가상 동작 검사 실행", run_review)
	exercise_button = _button(review_tab, "고장 실습 F10", _open_fault_session)
	timed_button = _button(review_tab, "시간 재고 배선 연습", _toggle_exercise.bind("timed"))
	review_view = RichTextLabel.new()
	review_view.custom_minimum_size = Vector2(0, 227)
	review_tab.add_child(review_view)
	exercise_clock = Label.new()
	exercise_clock.hide()
	card.add_child(exercise_clock)
	motion = Label.new()
	card.add_child(motion)
	signals_label = Label.new()
	signals_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(signals_label)
	status = Label.new()
	status.custom_minimum_size = Vector2(274, 47)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", TaskWorkshopTheme.AMBER)
	card.add_child(status)
	var close := Label.new()
	close.text = "P 조립 · F6 저장/F7 불러오기 · Esc 닫기"
	close.add_theme_font_size_override("font_size", 12)
	close.add_theme_color_override("font_color", TaskWorkshopTheme.MUTED)
	card.add_child(close)
	wiring_tools.theme = theme
	wiring_tools.query_changed.connect(_search_terminals)
	wiring_tools.terminal_requested.connect(_inspect_terminal)
	wiring_tools.import_requested.connect(_preview_wire_import)
	wiring_tools.import_confirmed.connect(_import_wires)
	wiring_tools.notice.connect(_message)
	ui.add_child(wiring_tools)
	wiring_tools.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	wiring_tools.offset_left = -483
	wiring_tools.offset_right = -22
	wiring_tools.offset_top = TaskWorkshopTheme.BODY_TOP
	_show_review()

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _momentary(parent: Control, title: String, input: String) -> void:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.button_down.connect(_set_input.bind(input, true))
	button.button_up.connect(_set_input.bind(input, false))
	parent.add_child(button)

func _options(parent: Control) -> OptionButton:
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	parent.add_child(choice)
	return choice

func _load_terminals() -> void:
	if not terminal_ids.is_empty():
		return
	terminals_a.add_item("첫 단자")
	terminals_b.add_item("둘째 단자")
	for id in catalog.entries:
		for key in catalog.entries[id].ports:
			terminal_ids[id + "." + key] = true
	for id in circuit.reference.pins:
		terminal_ids[id] = true
	for key in circuit.reference.power:
		terminal_ids["PWR." + key] = true
	for key in circuit.reference.conveyor:
		terminal_ids["CV." + key] = true
	for id in terminal_ids:
		terminals_a.add_item(id)
		terminals_b.add_item(id)
	_refresh_wires()

func use_reference() -> void:
	if exam_mode or fault_mode or guided or not exercise_kind.is_empty():
		_message("연습 중에는 예제 덮어쓰기를 사용할 수 없습니다.")
		return
	_load_reference()

func _load_reference() -> void:
	if circuit.inputs.mcb:
		_message("가상 차단기를 내린 뒤 배선을 바꾸세요.")
		return
	_remember_wiring()
	wires = circuit.reference.wires.duplicate(true)
	_clear_results()
	for key in circuit.reference.power:
		wires.append(["PWR." + key, circuit.reference.power[key]])
	for key in circuit.reference.conveyor:
		wires.append(["CV." + key, circuit.reference.conveyor[key]])
	wiring.restore({}, wires)
	_refresh_wires()
	_message("예제 배선 122가닥과 외부선 9가닥을 연결했습니다.")

func _connect_selected() -> void:
	if terminals_a.selected <= 0 or terminals_b.selected <= 0:
		_message("두 단자를 선택하세요.")
		return
	connect_wire(terminals_a.get_item_text(terminals_a.selected), terminals_b.get_item_text(terminals_b.selected))

func _build_meter_probes() -> void:
	for color in [Color("#ed4b4f"), Color("#242b34")]:
		var probe := Node3D.new()
		add_child(probe)
		TaskEquipmentMesh.round_part(probe, Vector3.UP * .014, .0028, .021, color)
		TaskEquipmentMesh.round_part(probe, Vector3.UP * .003, .0011, .006, Color("#c5d0d7"))
		probe.hide()
		meter_probes.append(probe)

func toggle_meter(focus_tool := true) -> void:
	if meter_enabled:
		_set_meter(false)
		_message("테스터를 내려놓았습니다.")
		return
	if catalog.work.state.stage != 1:
		meter_button.set_pressed_no_signal(false)
		_message("책상에 제어판을 놓고 테스터를 사용하세요.")
		return
	if focus_tool and focus not in ["panel", "power_leads", "cv_leads", "hmi_back"]:
		_view("panel")
	_set_meter(true)

func _set_meter(enabled: bool) -> void:
	meter_enabled = enabled
	meter_button.set_pressed_no_signal(enabled)
	meter_red = ""
	meter_black = ""
	meter_hint = ""
	for probe in meter_probes:
		probe.hide()
	if enabled:
		pending_terminal = ""
		selected_terminal = ""
	_update_cable_ports()
	_update_finish_target()
	_refresh_dress()
	if enabled:
		_update_meter()

func _measure_selected_terminals() -> void:
	if catalog.work.state.stage != 1:
		_message("책상에 제어판을 놓고 테스터를 사용하세요.")
		return
	if terminals_a.selected <= 0 or terminals_b.selected <= 0:
		_message("두 단자를 선택하세요.")
		return
	var red := terminals_a.get_item_text(terminals_a.selected)
	var black := terminals_b.get_item_text(terminals_b.selected)
	if red == black or not _terminal_accessible(red) or not _terminal_accessible(black):
		_message("서로 다른 두 단자를 고르고 기구와 덮개를 확인하세요.")
		return
	if not meter_enabled:
		toggle_meter()
	meter_red = red
	meter_black = black
	meter_hint = ""
	external_cables.ensure_current()
	_tick(0.0)

func _touch_meter(terminal: String) -> void:
	meter_hint = ""
	if terminal.is_empty() or (meter_black.is_empty() and meter_red == terminal):
		meter_red = ""
		meter_black = ""
	elif not _terminal_accessible(terminal):
		meter_hint = "기구를 설치하고 단자 덮개를 여세요."
	elif meter_red.is_empty() or not meter_black.is_empty():
		meter_red = terminal
		meter_black = ""
	else:
		meter_black = terminal
	external_cables.ensure_current()
	_tick(0.0)

func _update_meter() -> void:
	if not meter_enabled:
		return
	if (not meter_red.is_empty() and not _terminal_accessible(meter_red)) or (
			not meter_black.is_empty() and not _terminal_accessible(meter_black)):
		meter_red = ""
		meter_black = ""
	_place_meter_probe(meter_probes[0], meter_red)
	_place_meter_probe(meter_probes[1], meter_black)
	var kind := "전압" if circuit.inputs.mcb else "도통"
	if not meter_hint.is_empty():
		_message(meter_hint)
	elif meter_red.is_empty():
		_message("테스터 %s · 빨간 리드봉을 댈 단자를 누르세요." % kind)
	elif meter_black.is_empty():
		_message("빨강 %s\n검은 리드봉을 댈 단자를 누르세요." % meter_red)
	else:
		_message("테스터 %s · %s\n빨강 %s / 검정 %s" % [
			kind, circuit.meter_read(meter_red, meter_black), meter_red, meter_black])

func _place_meter_probe(probe: Node3D, terminal: String) -> void:
	probe.hide()
	if terminal.is_empty() or not _terminal_accessible(terminal):
		return
	var split := terminal.split(".", true, 1)
	var group := split[0]
	var point: Vector3
	var normal: Vector3
	if focus == "panel" and group in catalog.entries:
		point = catalog.contact_global(group, split[1])
		normal = catalog.plate.global_basis.y
	elif group == external_cables.port_group and terminal in external_cables.contacts:
		point = external_cables.contacts[terminal]
		normal = -room.operator_panel.global_basis.z if group == "OP" else Vector3.UP
	else:
		return
	probe.global_position = point
	probe.quaternion = Quaternion(Vector3.UP, normal.normalized())
	probe.show()

func connect_wire(a: String, b: String) -> bool:
	if guided and guided_wire_allowed.is_valid() and not guided_wire_allowed.call(a, b):
		_message("현재 연습 카드에 표시된 전선부터 연결하세요.")
		mistake.emit("guided_wire", "%s ↔ %s · 안내에 없는 연결을 시도했습니다." % [a, b])
		return false
	if circuit.inputs.mcb or catalog.work.state.stage != 1 or a == b or not terminal_ids.has(a) or not terminal_ids.has(b):
		_message("차단기를 내리고 서로 다른 두 단자를 고르세요.")
		return false
	for wire in task_wires:
		if wire == [a, b] or wire == [b, a]:
			_message("이미 이어진 단자입니다.")
			return false
	for endpoint: String in [a, b]:
		if endpoint.begins_with("PWR.") or endpoint.begins_with("CV."):
			var target := b if endpoint == a else a
			if not (target.begins_with("TB.") and target.ends_with(".b")):
				_message("전원·컨베이어 선은 단자대 아래쪽에 꽂으세요.")
				mistake.emit("external_terminal", "%s ↔ %s · 외부선은 단자대 아래쪽에 연결합니다." % [a, b])
				return false
	var unused: Array[String] = []
	for terminal in [a, b]:
		if not _terminal_accessible(terminal):
			_message("해당 기구를 설치하고 단자 보호 커버를 벗기세요.")
			return false
		var used := 0
		for wire in task_wires:
			used += int(terminal in wire)
		if used >= _terminal_limit(terminal):
			_message("단자의 연결 용량을 확인하세요.")
			mistake.emit("terminal_full", "%s ↔ %s · %s의 연결 용량을 넘었습니다." % [a, b, terminal])
			return false
		if used == 0:
			unused.append(terminal)
		elif wiring.clamped.has(terminal):
			_message("%s의 체결을 먼저 푸세요." % terminal)
			return false
	_remember_wiring()
	for terminal in unused:
		wiring.clamped.erase(terminal)
	wires.append([a, b])
	var key := TaskWiringSetup.edge(a, b)
	wiring.crimped[key] = true
	if not catalog.work.default_dress(key).is_empty():
		wiring.dress[key] = TaskDuctDress.EMPTY.duplicate()
	_clear_results()
	_refresh_wires(wires.size() - 1)
	_message("압착단자를 붙여 삽입했습니다. 양끝을 체결하면 도통됩니다.")
	wire_connected.emit()
	return true

func _terminal_limit(id: String) -> int:
	return 1 if _external(id) or id in RETIRED_TERMINALS else 2

func _terminal_accessible(terminal: String) -> bool:
	var item := terminal.get_slice(".", 0)
	if item == "TB" and catalog.work.state.get("tb_cover", false):
		return false
	if item == "PLC" and not catalog.plc_covers_open:
		return false
	if item == "OP":
		return assembly.state.mounted
	if item == "PWR":
		return room.cord.visible
	if item == "CV":
		return room.conveyor.visible
	return item not in catalog.entries or catalog.work.state.get(item, false)

func _disconnect_selected() -> void:
	if circuit.inputs.mcb or wire_list.selected <= 0:
		_message("차단기를 내리고 분리할 선을 고르세요.")
		return
	var pair: Array = wires[_selected_wire_index()]
	if not _terminal_accessible(pair[0]) or not _terminal_accessible(pair[1]):
		_message("단자 덮개를 벗긴 뒤 선을 빼세요.")
		return
	if wiring.clamped.has(pair[0]) or wiring.clamped.has(pair[1]):
		_message("선의 양끝을 모두 푼 뒤 빼세요.")
		return
	_remember_wiring()
	wires.remove_at(_selected_wire_index())
	wiring.remove_unused(wires)
	_clear_results()
	_refresh_wires()
	_message("선택한 전선을 분리했습니다.")

func _release_external() -> void:
	if circuit.inputs.mcb:
		_message("가상 차단기를 내리고 외부선을 분리하세요.")
		return
	external_release_requested.emit()
	var prior_socket := socket
	_remember_wiring()
	wire_history[-1]["released_socket"] = prior_socket
	wires = wires.filter(func(pair: Array) -> bool: return not _is_task_wire(pair) or (not _external(pair[0]) and not _external(pair[1])))
	wiring.remove_unused(wires)
	if socket >= 0:
		_plug(socket)
	_refresh_wires()
	_message("전원과 컨베이어 외부선을 분리했습니다.")

func _external(terminal: String) -> bool:
	return terminal.begins_with("PWR.") or terminal.begins_with("CV.")

static func _is_task_wire(pair: Array) -> bool:
	return pair[0] not in RETIRED_TERMINALS and pair[1] not in RETIRED_TERMINALS

func _device_unwired(id: String) -> bool:
	var prefix := id + "."
	for pair in task_wires:
		if pair[0].begins_with(prefix) or pair[1].begins_with(prefix):
			return false
	return true

func _invalidate_check() -> void:
	_clear_results()
	wire_history.clear()
	refresh_external()

func _clear_results() -> void:
	checks.clear()
	review_results.clear()
	_show_review()

func transport_inspection_passed() -> bool:
	if not _ready_for_check() or not exercise_kind.is_empty():
		return false
	if exam_mode:
		return exam_transport_allowed.is_valid() and exam_transport_allowed.call()
	return checks.size() == 5 or _review_passed()

func has_external_connections() -> bool:
	for pair in task_wires:
		if _external(pair[0]) or _external(pair[1]):
			return true
	return socket >= 0

func can_transport() -> bool:
	return transport_inspection_passed() and not has_external_connections() and (
		not wiring.dress.values().any(func(detail: Array) -> bool: return detail[2] == 0))

func _refresh_wires(selected := -1) -> void:
	task_wires = wires.filter(_is_task_wire)
	for pair: Array in task_wires:
		wiring.crimped[TaskWiringSetup.edge(pair[0], pair[1])] = true
	wiring.refresh_hmi(task_wires)
	live_wires = task_wires.filter(wiring.is_tight)
	internal_wire_counts = Vector2i(_internal_count(task_wires), _internal_count(live_wires))
	wire_list.clear()
	wire_list.add_item("전선 %d가닥 · 도통 %d" % [task_wires.size(), live_wires.size()], 0)
	for index in range(wires.size()):
		var pair: Array = wires[index]
		if not _is_task_wire(pair):
			continue
		wire_list.add_item("%s ↔ %s · %s" % [pair[0], pair[1], "체결" if wiring.is_tight(pair) else "풀림"], index + 1)
		if selected == index:
			wire_list.select(wire_list.item_count - 1)
	catalog.work.draw_wires(task_wires, wiring)
	refresh_external()
	_highlight_selected()

func internal_progress() -> Vector2i:
	return internal_wire_counts

func _internal_count(connections: Array) -> int:
	var count := 0
	for pair: Array in connections:
		if not _external(pair[0]) and not _external(pair[1]):
			count += 1
	return count

func selected_contact() -> Vector3:
	if selected_terminal.is_empty() or not _terminal_accessible(selected_terminal):
		return Vector3.INF
	var parts := selected_terminal.split(".", true, 1)
	if focus == "panel" and parts[0] in catalog.entries:
		return catalog.contact_global(parts[0], parts[1])
	if parts[0] == external_cables.port_group:
		return external_cables.contacts.get(selected_terminal, Vector3.INF)
	return Vector3.INF

func refresh_external() -> void:
	external_cables.queue_rebuild(task_wires, wiring, socket)

func _selected_wire_index() -> int:
	return wire_list.get_selected_id() - 1

func _selected_edge() -> String:
	var index := _selected_wire_index()
	if index < 0 or index >= wires.size():
		return ""
	return TaskWiringSetup.edge(wires[index][0], wires[index][1])

func close_wiring_tool() -> bool:
	if wiring_tools.visible:
		wiring_tools.hide()
		return true
	if not trace_terminal.is_empty():
		_clear_trace()
		_message("단자 강조를 지웠습니다.")
		return true
	return false

func _terminal_installed(id: String) -> bool:
	if id not in terminal_ids:
		return false
	var group := id.get_slice(".", 0)
	match group:
		"OP": return assembly.state.mounted
		"PWR": return room.cord.visible
		"CV": return room.conveyor.visible
	return catalog.work.state.get(group, false)

static func _search_key(value: String) -> String:
	var normalized := value.to_upper()
	for ch in [".", " ", "_", "(", ")", "번", "·", "−", "-"]:
		normalized = normalized.replace(ch, "")
	return normalized

func _terminal_label(id: String) -> String:
	var group := id.get_slice(".", 0)
	var pin := id.get_slice(".", 1)
	if group in catalog.entries:
		var entry: Dictionary = catalog.entries[group]
		return "%s %s" % [entry.definition.name, entry.ports[id.substr(group.length() + 1)].mark]
	if group == "OP":
		return "%s %s" % [TERMINAL_LABELS.get(pin, pin), id.get_slice(".", 2)]
	return "%s %s" % [TERMINAL_LABELS.get(group, group), pin]

func _terminal_results(query: String) -> Array:
	var needle := _search_key(query)
	var results := []
	if needle.is_empty():
		return results
	for id: String in terminal_ids:
		if not _terminal_installed(id):
			continue
		var label := _terminal_label(id)
		if needle in _search_key(id + " " + label):
			results.append({"id": id, "label": label, "exact": needle == _search_key(id)})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.exact != b.exact:
			return a.exact
		return a.id.naturalnocasecmp_to(b.id) < 0)
	return results

func _search_terminals(query: String) -> void:
	wiring_tools.display_results(_terminal_results(query), not query.strip_edges().is_empty())

func _inspect_terminal(id: String, follow: bool) -> void:
	if not _terminal_installed(id):
		_message("현재 설치된 단자를 선택하세요.")
		return
	var group := id.get_slice(".", 0)
	external_cables.ensure_current()
	var contact := _trace_contact(id)
	if not contact.is_finite():
		return
	wiring_tools.hide()
	trace_terminal = id
	trace_follow = follow
	var target: String = TERMINAL_GROUP_VIEWS.get(group, "panel")
	_view(target)
	match target:
		"panel":
			var mounted: bool = catalog.work.state.stage == 2
			focus_requested.emit(contact, .10 if mounted else PI / 2.0, .94 if follow else .39, 0.0)
		"hmi_back": focus_requested.emit(contact, .30, .68 if follow else .39, PI)
		"power_leads": focus_requested.emit(contact, 1.18, .44 if follow else .26, PI / 2.0)
		"cv_leads": focus_requested.emit(contact, .99, .48 if follow else .29, PI)
	_refresh_trace()
	_message("%s · 연결된 단자 %d개" % [id, trace_members.size()] if follow else "%s · %s" % [id, _terminal_label(id)])

func _trace_contact(id: String) -> Vector3:
	var group := id.get_slice(".", 0)
	if group in catalog.entries:
		return catalog.contact_global(group, id.substr(group.length() + 1))
	return external_cables.contacts.get(id, Vector3.INF)

func _build_trace() -> void:
	trace_material.albedo_color = Color("#4ee6c2")
	trace_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trace_ring.inner_radius = .0034
	trace_ring.outer_radius = .0043
	trace_ring.rings = 12
	trace_ring.ring_segments = 5
	trace_mesh.material_override = trace_material
	trace_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trace_mesh)
	add_child(trace_marks)

func _clear_trace() -> void:
	trace_terminal = ""
	_refresh_trace()

func _refresh_trace() -> void:
	trace_members.clear()
	trace_edges.clear()
	trace_mesh.mesh = null
	for child in trace_marks.get_children():
		trace_marks.remove_child(child)
		child.queue_free()
	if trace_terminal.is_empty() or not _terminal_installed(trace_terminal):
		return
	trace_members[trace_terminal] = true
	if trace_follow:
		_follow_wires()
	for id: String in trace_members:
		var at := _trace_contact(id)
		if not at.is_finite():
			continue
		var group := id.get_slice(".", 0)
		var normal := Vector3.UP
		if group in catalog.entries:
			normal = catalog.plate.global_basis.y
		elif group == "OP":
			normal = -room.operator_panel.global_basis.z
		var ring := MeshInstance3D.new()
		ring.mesh = trace_ring
		ring.material_override = trace_material
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trace_marks.add_child(ring)
		ring.global_position = at + normal * .003
		ring.quaternion = Quaternion(Vector3.UP, normal.normalized())
		if id == trace_terminal:
			ring.scale *= 1.5
	_draw_traced_wires()

func _follow_wires() -> void:
	var pairs := task_wires.filter(func(pair: Array) -> bool:
		return _terminal_installed(pair[0]) and _terminal_installed(pair[1]))
	var links := pairs.duplicate()
	if catalog.work.state.get("TB", false):
		for index in range(1, 41):
			links.append(["TB.%d.t" % index, "TB.%d.b" % index])
	if catalog.work.state.get("SMPS", false):
		links.append_array([["SMPS.V1", "SMPS.V2"], ["SMPS.G1", "SMPS.G2"]])
	var neighbours := {}
	for pair: Array in links:
		for i in range(2):
			if pair[i] not in neighbours:
				neighbours[pair[i]] = []
			neighbours[pair[i]].append(pair[1 - i])
	var pending := [trace_terminal]
	while not pending.is_empty():
		var id: String = pending.pop_back()
		for other: String in neighbours.get(id, []):
			if other not in trace_members:
				trace_members[other] = true
				pending.append(other)
	for pair: Array in pairs:
		if pair[0] in trace_members and pair[1] in trace_members:
			trace_edges.append(TaskWiringSetup.edge(pair[0], pair[1]))

func _draw_traced_wires() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var drew := false
	for edge in trace_edges:
		var panel: PackedVector3Array = catalog.work.wire_paths.get(edge, PackedVector3Array())
		if panel.size() >= 2:
			surface.append_from(BenchCableView.tube(panel, .0018), 0, catalog.plate.global_transform)
			drew = true
		var room_path: PackedVector3Array = external_cables.lead_paths.get(edge, PackedVector3Array())
		if room_path.size() >= 2:
			surface.append_from(BenchCableView.tube(room_path, .007), 0, Transform3D.IDENTITY)
			drew = true
	if drew:
		trace_mesh.mesh = surface.commit()

func _is_internal_wire(pair: Array) -> bool:
	return _is_task_wire(pair) and not _external(pair[0]) and not _external(pair[1])

func _show_wire_exchange() -> void:
	if meter_enabled:
		_set_meter(false)
	wiring_tools.show_list(task_wires.filter(_is_internal_wire))

func _wires_for_import(text: String) -> Dictionary:
	var kept := wires.filter(func(pair: Array) -> bool: return not _is_internal_wire(pair))
	var used := {}
	var seen := {}
	for pair: Array in kept:
		if _is_task_wire(pair):
			for terminal: String in pair:
				used[terminal] = used.get(terminal, 0) + 1
	var incoming := []
	var skipped := 0
	for pair: Array in TaskWiringTools.parse(text):
		var a: String = pair[0]
		var b: String = pair[1]
		var key := TaskWiringSetup.edge(a, b)
		if not _is_internal_wire(pair) or not _terminal_installed(a) or not _terminal_installed(b) or a == b or key in seen or (
				used.get(a, 0) >= _terminal_limit(a) or used.get(b, 0) >= _terminal_limit(b)):
			skipped += 1
			continue
		incoming.append(pair)
		seen[key] = true
		used[a] = used.get(a, 0) + 1
		used[b] = used.get(b, 0) + 1
	return {"kept": kept, "incoming": incoming, "skipped": skipped}

func _can_import() -> bool:
	if guided or exam_mode or fault_mode:
		_message("현재 모드에서는 단자를 직접 연결하세요.")
		return false
	if circuit.inputs.mcb or catalog.work.state.stage != 1 or not exercise_kind.is_empty():
		_message("차단기를 내리고 일반 작업의 배선 책상에서 불러오세요.")
		return false
	return true

func _preview_wire_import(text: String) -> void:
	if not _can_import():
		return
	var result := _wires_for_import(text)
	if result.incoming.is_empty():
		_message("불러올 수 있는 배선이 없습니다. 단자와 파일 형식을 확인하세요.")
		return
	wiring_tools.confirm_replacement(text, result.incoming.size(), result.skipped)

func _import_wires(text: String) -> void:
	if not _can_import():
		return
	var result := _wires_for_import(text)
	if result.incoming.is_empty():
		return
	_remember_wiring()
	wiring.remove_unused(result.kept)
	wires = result.incoming + result.kept
	for pair: Array in result.incoming:
		wiring.crimped[TaskWiringSetup.edge(pair[0], pair[1])] = true
		for terminal: String in pair:
			wiring.clamped[terminal] = true
	_clear_results()
	_refresh_wires()
	_show_wire_exchange()
	_message("배선 %d개를 불러왔습니다." % result.incoming.size())

func _highlight_selected() -> void:
	catalog.work.highlight_wire(_selected_edge() if wire_tool.selected != DRESS_WIRE else "")
	_refresh_dress()
	external_cables.highlight_edge(_selected_edge())
	_show_wire_status()

func _select_terminal_from(index: int, options: OptionButton) -> void:
	selected_terminal = options.get_item_text(index) if index > 0 else ""
	_show_wire_status()

func _update_external_status() -> void:
	if wire_list.item_count > 0:
		wire_list.set_item_text(0, "전선 %d가닥 · 도통 %d" % [task_wires.size(), _present_live_wires().size()])
	if not trace_terminal.is_empty():
		_refresh_trace()
	_show_wire_status()
	_update_finish_target()

func _show_wire_status() -> void:
	var caption := "나사를 누르거나 목록에서 단자를 선택하세요."
	if not selected_terminal.is_empty():
		caption = "%s · %s" % [selected_terminal, "체결" if wiring.clamped.has(selected_terminal) else "풀림"]
	wire_status.text = "%s\n양끝 압착 %d/%d · 타이·밴드 %d개" % [
		caption, _crimped_count(task_wires), task_wires.size(), wiring.bundles.size()]
	if focus == "panel" and not wiring.dress.is_empty():
		var ends := 0
		var folded := 0
		for detail: Array in wiring.dress.values():
			ends += int(detail[0] >= 0) + int(detail[1] >= 0)
			folded += int(detail[2] != 0)
		wire_status.text += "\n덕트에 넣은 끝 %d/%d · 접은 선 %d/%d" % [ends, wiring.dress.size() * 2, folded, wiring.dress.size()]
	if focus != "external":
		return
	var group := _guide_group(_selected_edge())
	var report: Dictionary = external_cables.route_reports.get(group, {})
	if report.get("issue") == "":
		wire_status.text += "\n%s %.2f m · 남은 길이 %.2f m" % [
			CABLE_LABELS[group], report.length, maxf(0.0, TaskWorkshopCables.LENGTH_LIMITS[group] - report.length)]
	for blocked in external_cables.blocked_groups:
		var reason := "길이 부족" if external_cables.blocked_groups[blocked] == "short" else "경로 막힘"
		wire_status.text += "\n%s · %s" % [CABLE_LABELS[blocked], reason]

func _toggle_selected_terminal() -> void:
	toggle_terminal(selected_terminal)

func toggle_terminal(terminal: String) -> bool:
	if circuit.inputs.mcb or catalog.work.state.stage != 1:
		_message("책상에서 차단기를 내린 뒤 단자를 조작하세요.")
		return false
	if not task_wires.any(func(pair: Array) -> bool: return terminal in pair):
		_message("삽입한 전선이 있는 단자를 선택하세요.")
		return false
	if not _terminal_accessible(terminal):
		_message("단자 덮개를 벗기고 체결 또는 분리하세요.")
		return false
	_remember_wiring()
	wiring.toggle_clamp(terminal)
	_clear_results()
	_refresh_wires(_selected_wire_index())
	var pair := terminal.split(".", true, 1)
	var lever: bool = catalog.entries.has(pair[0]) and catalog.entries[pair[0]].ports[pair[1]].tool == "lever"
	if not lever and catalog.entries.has(pair[0]):
		_show_driver(pair[0], pair[1], wiring.clamped.has(terminal))
	var tool := "레버" if lever else "드라이버"
	_message("%s로 %s %s" % [tool, terminal, "체결" if wiring.clamped.has(terminal) else "풀기"])
	return true

func _show_driver(device: String, pin: String, closing: bool) -> void:
	if drive_motion != null and drive_motion.is_running():
		drive_motion.kill()
	if driver == null:
		driver = Node3D.new()
		add_child(driver)
		TaskEquipmentMesh.round_part(driver, Vector3.UP * .017, .0014, .033, Color("#b5c2ca"))
		TaskEquipmentMesh.round_part(driver, Vector3.UP * .050, .0065, .027, Color("#d39337"))
		TaskEquipmentMesh.block(driver, Vector3(.005, .050, 0), Vector3(.003, .021, .006), Color("#313841"))
	var entry: Dictionary = catalog.entries[device]
	var anchor: Node3D = entry.anchor
	var data: Dictionary = entry.ports[pin]
	var coords: Array = data.tool_point_mm
	var axis: Array = data.tool_axis
	var start := anchor.to_global(Vector3(coords[0], coords[1], coords[2]) * .001)
	var up := anchor.global_basis * Vector3(axis[0], axis[1], axis[2])
	driver.global_position = start
	driver.global_basis = Basis(Quaternion(Vector3.UP, up.normalized()))
	driver.show()
	drive_motion = create_tween()
	drive_motion.tween_method(func(angle: float) -> void:
		driver.global_basis = Basis(Quaternion(Vector3.UP, up.normalized())) * Basis(Vector3.UP, angle),
		0.0, TAU if closing else -TAU, .32)
	drive_motion.tween_callback(driver.hide)

func _remember_wiring() -> void:
	wire_history.append({"wires": wires.duplicate(true), "wiring": wiring.snapshot().duplicate(true),
		"checks": checks.duplicate(), "review": review_results.duplicate()})
	if wire_history.size() > 24:
		wire_history.pop_front()

func undo_wiring() -> void:
	if circuit.inputs.mcb or wire_history.is_empty() or catalog.work.state.stage == 2:
		return
	var key := _selected_edge()
	var before: Dictionary = wire_history.back()
	var old_dress: Dictionary = before.wiring.get("dress", {})
	var work := catalog.work
	for edge: String in wiring.dress:
		var current: Array = wiring.dress[edge]
		if current[2] != 0 and current != old_dress.get(edge) and not work.can_fold(current):
			_message("접은 전선을 되돌리려면 지나는 덕트의 덮개를 먼저 여세요.")
			return
	wire_history.pop_back()
	wires = before.wires
	wiring.restore(before.wiring, wires)
	checks = before.checks
	review_results = before.review
	if before.has("released_socket") and room.cord.visible:
		_set_socket(before.released_socket)
	var selected := wires.find_custom(func(pair: Array) -> bool: return TaskWiringSetup.edge(pair[0], pair[1]) == key)
	_refresh_wires(selected)
	_show_review()
	_message("직전 배선 조작을 되돌렸습니다.")

func _clear_guides() -> void:
	var key := _selected_edge()
	if focus == "external":
		_clear_room_guides(key)
		return
	if key in wiring.dress:
		var details: Array = wiring.dress[key]
		var open := true
		for end in range(2):
			if details[end] >= 0 and not catalog.work.slot_is_open(int(details[end])):
				open = false
		if details[2] != 0 and not catalog.work.can_fold(details):
			open = false
		if not circuit.inputs.mcb and catalog.work.state.stage == 1 and open:
			_remember_wiring()
			wiring.dress[key] = TaskDuctDress.EMPTY.duplicate()
			_refresh_wires(_selected_wire_index())
			_message("전선을 슬롯에서 꺼냈어요.")
		else:
			_message("지나는 덕트를 연 뒤 경로를 초기화하세요.")
		return
	if circuit.inputs.mcb or catalog.work.state.stage != 1 or (key not in wiring.guides and key not in wiring.shapes):
		return
	_remember_wiring()
	wiring.guides.erase(key)
	wiring.shapes.erase(key)
	wiring.bundles = wiring.bundles.filter(func(bundle: Dictionary) -> bool: return key not in bundle.edges)
	_refresh_wires(_selected_wire_index())
	_message("선의 자동 경로를 복원했습니다.")

func route_at(at: Vector2, tool: int) -> bool:
	if circuit.inputs.mcb or catalog.work.state.stage != 1 or (tool != 5 and not catalog.work.guide_allowed(at)):
		_message("차단기를 내리고 열린 덕트를 누르세요.")
		return false
	var point := [snappedf(at.x, .0005), snappedf(at.y, .0005)]
	if tool == 2:
		var key := _selected_edge()
		if key in wiring.dress:
			_message("이 전선은 선 정리(J)로 덕트 슬롯에 넣으세요.")
			return false
		var points: Array = wiring.guides.get(key, [])
		if key.is_empty() or points.size() >= TaskWiringSetup.MAX_GUIDES or point in points:
			_message("선을 선택하세요. 경유점은 선마다 최대 6개입니다.")
			return false
		_remember_wiring()
		points.append(point)
		wiring.guides[key] = points
		wiring.shapes.erase(key)
		wiring.bundles = wiring.bundles.filter(func(bundle: Dictionary) -> bool: return key not in bundle.edges)
	elif tool == 5:
		var nearest := -1
		var distance := .023
		for i in range(wiring.bundles.size()):
			if catalog.work.bundle_members(wiring.bundles[i]).size() < 2:
				continue
			var site: Array = wiring.bundles[i].at
			var offset := at.distance_to(Vector2(site[0], site[1]))
			if offset < distance:
				nearest = i
				distance = offset
		return _remove_bundle(nearest)
	else:
		var near := catalog.work.wires_near(at, .012)
		if near.size() < 2 or wiring.bundles.size() >= TaskWiringSetup.MAX_BUNDLES:
			_message("전선 두 가닥 이상이 지나가는 덕트 자리를 고르세요.")
			return false
		for bundle in wiring.bundles:
			if catalog.work.bundle_members(bundle).size() < 2:
				continue
			var site: Array = bundle.at
			if at.distance_to(Vector2(site[0], site[1])) < .015:
				_message("이미 타이 또는 밴드가 설치된 자리입니다.")
				return false
		_remember_wiring()
		wiring.bundles.append({"kind": "tie" if tool == 3 else "band", "at": point, "edges": near})
	_refresh_wires(_selected_wire_index())
	_show_review()
	_message("배선 경로와 정리 부품을 갱신했습니다.")
	return true

func _remove_bundle(index: int) -> bool:
	if index < 0 or index >= wiring.bundles.size():
		return false
	_remember_wiring()
	wiring.bundles.remove_at(index)
	_refresh_wires(_selected_wire_index())
	_show_review()
	_message("타이 또는 밴드를 제거했습니다.")
	return true

func _plug(index: int) -> void:
	if circuit.inputs.mcb:
		_message("가상 차단기를 내린 뒤 플러그를 조작하세요.")
		return
	if not room.cord.visible:
		_message("전원 케이블을 작업 표면 위에 내려놓으세요.")
		return
	if socket != index:
		var issue := external_cables.plug_issue(index)
		if not issue.is_empty():
			_message("플러그 케이블 길이가 부족합니다." if issue == "short" else "멀티탭까지의 경로가 막혔습니다.")
			return
	_set_socket(-1 if socket == index else index)
	_message("가상 멀티탭 %d번에 연결" % (socket + 1) if socket >= 0 else "플러그를 분리했습니다.")

func _set_socket(index: int) -> void:
	socket = index
	room.cord.set_meta("fixture_lock", socket >= 0)
	room.outlet_plug.position.x = -.104 + .052 * socket
	room.outlet_plug.visible = socket >= 0
	room.cord.find_child("CordPlug", true, false).visible = socket < 0
	refresh_external()
	_update_text()

func _mcb() -> void:
	if not circuit.inputs.mcb and not _ready_for_check():
		_message("책상에서 제어판 기구와 퓨즈·릴레이·타이머를 설치하고 HMI 철판을 부착하세요.")
		return
	external_cables.ensure_current()
	circuit.inputs.mcb = not circuit.inputs.mcb
	_refresh_dress()
	_tick(0)
	if circuit.inputs.mcb and circuit.issue in ["가상 직류 회로 단락", "가상 교류·직류 회로가 섞였습니다."]:
		mistake.emit("circuit", circuit.issue)

func _ready_for_check() -> bool:
	return catalog.work.state.stage == 1 and catalog.work.equipment_installed() and assembly.state.mounted

func _switch_mode() -> void:
	_set_input("manual", not circuit.inputs.manual)

func _emergency() -> void:
	_set_input("emergency", not circuit.inputs.emergency)

func _set_input(input: String, value: bool) -> void:
	var prior_direction := circuit.belt_direction()
	circuit.inputs[input] = value
	_tick(0)
	if value:
		control_pressed.emit(input, prior_direction)

func _timer_changed(value: float, id: String) -> void:
	timing[id] = value
	_clear_results()
	wire_history.clear()
	_tick(0)

func _update_finish_target() -> void:
	if finish_target == null:
		return
	finish_target.hide()
	if not active or meter_enabled:
		return
	if wire_tool.selected == WRAP_BAND and focus == "external" and _all_hmi_leads_gathered() and wiring.hmi_band.coverage < 1.0:
		var path := external_cables.band_path()
		if path.size() >= 2:
			var distance: float = TaskWireDrag.measure(path) * wiring.hmi_band.coverage
			finish_target.global_position = TaskHarnessFinish.point_along(path, distance) + Vector3.UP * .012
			finish_target.show()
	elif wire_tool.selected == TUCK_BAND and focus == "panel" and not wiring.hmi_band.tucked:
		finish_target.global_position = catalog.plate.to_global(Vector3(.703, .024, .032))
		finish_target.show()

func _wiring_tool_selected(index: int, focus_tool := true) -> void:
	cancel_dress()
	if meter_enabled:
		toggle_meter()
	match index:
		REAR_TIE, CUT_TAIL:
			if focus_tool:
				_view("hmi_back")
			_message("조작판 전선을 가로질러 끌어 묶으세요." if index == REAR_TIE else "타이의 돌출된 꼬리를 누르세요.")
		WRAP_BAND:
			if _all_hmi_leads_gathered():
				if focus_tool:
					_view("external")
				_message("조작판 쪽 다발 끝에서 시작해 제어판 쪽으로 밴드를 밀어 감으세요.")
			else:
				if focus_tool:
					_view("hmi_back")
				_message("조작판과 제어판 사이의 선을 누르거나 가로질러 다발로 모으세요.")
		TUCK_BAND:
			if focus_tool:
				_view("panel")
			_message("커버를 열고 오른쪽 세로 덕트의 위쪽 출구를 누르세요.")
		DRESS_WIRE:
			if focus_tool:
				_view("panel")
			_message("단자 쪽 끝을 누르거나 둘러싸 고른 뒤 마주 보는 슬롯을 누르세요. 고리는 잡고 끌어 접으세요.")
	_highlight_selected()
	_update_finish_target()

func choose_dress_tool() -> void:
	wire_tool.select(DRESS_WIRE)
	_wiring_tool_selected(DRESS_WIRE)

func _dressing_here() -> bool:
	return active and focus == "panel" and wire_tool.selected == DRESS_WIRE and not meter_enabled and catalog.work.state.stage == 1 and not circuit.inputs.mcb

func _dressable_ends() -> Dictionary:
	var work := catalog.work
	var ends := work.dress_ends.duplicate()
	var key := _selected_edge()
	if not key.is_empty() and key not in wiring.dress and not work.default_dress(key).is_empty():
		for end in range(2):
			ends[[key, end]] = work.dress_pin(key, end)
	return ends

func _dress_slots() -> Array[int]:
	var slots: Array[int] = []
	for target: Array in dress_select:
		for slot in catalog.work.dress_slots(target[0], target[1]):
			if slot not in slots and catalog.work.slot_is_open(slot):
				slots.append(slot)
	return slots

func _refresh_dress() -> void:
	if not _dressing_here():
		catalog.work.draw_dress_targets(false, {}, [], [])
		return
	var ends := _dressable_ends()
	dress_select = dress_select.filter(func(target: Array) -> bool: return target in ends)
	catalog.work.draw_dress_targets(true, ends, dress_select, _dress_slots())

func cancel_dress() -> void:
	dress_drag = false
	dress_select.clear()
	dress_box.hide()

func begin_dress(pixel: Vector2) -> bool:
	if not active or focus != "panel" or meter_enabled or wire_tool.selected != DRESS_WIRE:
		return false
	if not _dressing_here():
		_message("차단기를 내리고 배선 책상에서 선을 정리하세요.")
		return true
	dress_drag = true
	dress_start = pixel
	return true

func move_dress(pixel: Vector2) -> void:
	var rect := Rect2(dress_start, pixel - dress_start).abs()
	dress_box.position = rect.position
	dress_box.size = rect.size
	dress_box.visible = rect.size.length() > 8

func _dress_pixel(camera: Camera3D, point: Vector3) -> Vector2:
	var world := catalog.plate.to_global(point)
	return Vector2.INF if camera.is_position_behind(world) else camera.unproject_position(world)

func finish_dress(camera: Camera3D, pixel: Vector2) -> void:
	if not dress_drag:
		return
	dress_drag = false
	dress_box.hide()
	if not _dressing_here():
		return
	var work := catalog.work
	var ends := _dressable_ends()
	var offset := pixel - dress_start
	if offset.length() < 8:
		var slot_hit := -1
		var nearest := 13.0
		for slot in _dress_slots():
			var distance := pixel.distance_to(_dress_pixel(camera, work.dressing.position(slot, .021)))
			if distance < nearest:
				nearest = distance
				slot_hit = slot
		if slot_hit >= 0:
			_put_dress_ends(slot_hit)
			return
		var terminal := ""
		for target: Array in ends:
			var distance := _dress_pixel(camera, ends[target] + Vector3.UP * .004).distance_to(pixel)
			if distance < nearest:
				nearest = distance
				terminal = target[0].get_slice("|", target[1])
		if terminal.is_empty():
			dress_select.clear()
			_message("전선 끝을 선택하고 마주 보는 청록색 슬롯을 누르세요.")
		else:
			var at_terminal := ends.keys().filter(func(target: Array) -> bool: return target[0].get_slice("|", target[1]) == terminal)
			if at_terminal.all(func(target: Array) -> bool: return target in dress_select):
				for target: Array in at_terminal:
					dress_select.erase(target)
			else:
				for target: Array in at_terminal:
					if target not in dress_select:
						dress_select.append(target)
	else:
		var box := Rect2(dress_start, offset).abs().grow(3.0)
		var enclosed := ends.keys().filter(func(target: Array) -> bool:
			return box.has_point(_dress_pixel(camera, ends[target] + Vector3.UP * .004)))
		var held_loop := work.dress_loops.values().any(func(at: Vector3) -> bool:
			return _dress_pixel(camera, at + Vector3.UP * .003).distance_to(dress_start) <= 12)
		if (held_loop or enclosed.is_empty()) and _fold_dress_gesture(camera, pixel):
			return
		dress_select = enclosed
		_message("고른 끝 %d개 · 들어갈 덕트 슬롯을 누르세요." % dress_select.size())
	_refresh_dress()

func _put_dress_ends(slot: int) -> void:
	var work := catalog.work
	if not work.slot_is_open(slot):
		return
	var inserted := dress_select.filter(func(target: Array) -> bool:
		return slot in work.dress_slots(target[0], target[1]) and wiring.is_tight(Array(target[0].split("|"))))
	if inserted.is_empty():
		_message("양쪽 단자의 나사를 체결한 뒤 마주 보는 슬롯에 넣으세요.")
		return
	_remember_wiring()
	for target: Array in inserted:
		var key: String = target[0]
		var detail: Array = wiring.dress.get(key, TaskDuctDress.EMPTY.duplicate())
		detail[target[1]] = slot
		wiring.dress[key] = detail
		wiring.shapes.erase(key)
		wiring.guides.erase(key)
		wiring.bundles = wiring.bundles.filter(func(bundle: Dictionary) -> bool: return key not in bundle.edges)
		dress_select.erase(target)
	_refresh_wires(_selected_wire_index())
	_message("전선 끝 %d개를 넣었어요. 양끝을 넣은 선은 고리를 끌어 접으세요." % inserted.size())

func _fold_dress_gesture(camera: Camera3D, pixel: Vector2) -> bool:
	var work := catalog.work
	var local_start := _board_point(camera, dress_start, .020)
	var local_finish := _board_point(camera, pixel, .020)
	var delta := local_finish - local_start
	var changes := {}
	var hit := false
	var error := ""
	for key: String in work.dress_loops:
		var grip := _dress_pixel(camera, work.dress_loops[key] + Vector3.UP * .003)
		if not grip.is_finite() or grip.distance_to(Geometry2D.get_closest_point_to_segment(grip, dress_start, pixel)) > 12:
			continue
		hit = true
		var detail: Array = wiring.dress[key].duplicate()
		var vertical := TaskDuctDress.row(int(detail[0])) != TaskDuctDress.row(int(detail[1]))
		var along := delta.y if vertical else delta.x
		var across := delta.x if vertical else delta.y
		if not delta.is_finite() or absf(along) < .015 or absf(along) < absf(across):
			error = "고리를 위·아래로 당기세요." if vertical else "고리를 왼쪽·오른쪽으로 당기세요."
			continue
		if not work.can_fold(detail) or not wiring.is_tight(Array(key.split("|"))):
			error = "지나는 덕트와 이음부를 열고 두 단자를 체결하세요."
			continue
		detail[2] = int(signf(along)) * (2 if vertical else 1)
		if work.folded_dress(key, detail).is_empty():
			error = "그 방향에는 남는 선을 접을 자리가 부족해요. 반대 방향으로 끌어 보세요."
			continue
		changes[key] = detail
	if not changes.is_empty():
		_remember_wiring()
		wiring.dress.merge(changes, true)
		_refresh_wires(_selected_wire_index())
		_message("남는 전선 %d가닥을 덕트 안에 접었어요." % changes.size())
	elif hit:
		_message(error)
	return hit

func _can_finish_hmi() -> bool:
	if circuit.inputs.mcb or catalog.work.state.stage != 1 or not assembly.state.mounted:
		_message("차단기를 내리고 조작판을 조립한 뒤 배선 책상에서 정리하세요.")
		return false
	return true

func _all_hmi_leads_gathered() -> bool:
	var count := 0
	for pair: Array in task_wires:
		if TaskWiringSetup.hmi_run(TaskWiringSetup.edge(pair[0], pair[1])):
			count += 1
	return count > 0 and wiring.hmi_band.edges.size() == count

func begin_harness_drag(camera: Camera3D, pixel: Vector2) -> bool:
	if meter_enabled or wire_tool.selected not in [REAR_TIE, WRAP_BAND]:
		return false
	if not _can_finish_hmi():
		return true
	external_cables.ensure_current()
	band_distance = -1.0
	if wire_tool.selected == WRAP_BAND and _all_hmi_leads_gathered():
		var path := external_cables.band_path()
		if path.size() < 2 or wiring.hmi_band.coverage >= 1.0:
			_message("밴드가 감겼으면 제어판 덕트에 넣으세요." if wiring.hmi_band.coverage >= 1.0 else "조작판 다발의 경로를 확인하세요.")
			return true
		var current: float = wiring.hmi_band.coverage * TaskWireDrag.measure(path)
		var at := TaskHarnessFinish.point_along(path, current)
		if focus not in ["external", "hmi_back"] or camera.is_position_behind(at) or pixel.distance_to(camera.unproject_position(at)) > 26:
			_message("전체 배선 보기에서 다발의 조작판 쪽 끝이나 감아 둔 밴드 끝을 잡으세요.")
			return true
		band_distance = current
		band_start = current
	elif focus != "hmi_back":
		_message("조작판 뒷면을 보고 선을 가로질러 끌어 주세요.")
		return true
	harness_start = pixel
	harness_drag = true
	return true

func move_harness_drag(camera: Camera3D, pixel: Vector2) -> void:
	if band_distance < 0.0:
		return
	var path := external_cables.band_path()
	var at := TaskHarnessFinish.projected_path(path, camera, pixel, 23.0, band_distance, band_distance + .60)
	if at > band_distance and at - band_distance < .60:
		band_distance = at
		_message("헬리컬 밴드 %.0f%%" % (100.0 * band_distance / TaskWireDrag.measure(path)))

func finish_harness_drag(camera: Camera3D, pixel: Vector2) -> void:
	harness_drag = false
	if not _can_finish_hmi():
		return
	if band_distance >= 0.0:
		move_harness_drag(camera, pixel)
		var path := external_cables.band_path()
		var length := TaskWireDrag.measure(path)
		if length > 0.0 and band_distance > band_start + .006:
			_remember_wiring()
			wiring.hmi_band.coverage = 1.0 if band_distance >= length * .985 else band_distance / length
			_refresh_wires(_selected_wire_index())
			_show_review()
			_message("감기를 마쳤습니다. 오른쪽 덕트에 넣으세요." if wiring.hmi_band.coverage == 1.0 else "밴드 끝에서 이어서 감으세요.")
		band_distance = -1.0
		return
	var paths := external_cables.operator_paths
	var found := TaskHarnessFinish.crossed(paths, camera, harness_start, pixel, wire_tool.selected == WRAP_BAND)
	if wire_tool.selected == REAR_TIE:
		_tie_hmi(found)
	else:
		if found.is_empty():
			for key: String in paths:
				if TaskWiringSetup.hmi_run(key) and not wiring.hmi_band.edges.has(key) and (
						TaskHarnessFinish.projected_path(paths[key], camera, pixel, 14.0) >= 0):
					found[key] = true
					break
		_gather_hmi(found.keys())

func _tie_hmi(found: Dictionary) -> bool:
	if found.size() < 2 or wiring.hmi_ties.size() >= TaskWiringSetup.MAX_HMI_TIES:
		_message("조작판의 선 두 가닥 이상을 가로질러 묶으세요. 타이는 최대 30개입니다.")
		return false
	var mean := Vector3.ZERO
	for point: Vector3 in found.values():
		mean += point
	mean /= found.size()
	for point: Vector3 in found.values():
		if point.distance_to(mean) > TaskHarnessFinish.TIE_REACH * .5:
			_message("한 번에 약 8cm 안의 선을 묶으세요.")
			return false
	var local := room.operator_panel.to_local(mean)
	for tie in wiring.hmi_ties:
		if local.distance_to(Vector3(tie.at[0], tie.at[1], tie.at[2])) < .004:
			_message("이미 타이가 있는 자리입니다.")
			return false
	_remember_wiring()
	wiring.hmi_ties.append({"edges": found.keys(), "at": [local.x, local.y, local.z], "cut": false})
	_refresh_wires(_selected_wire_index())
	_show_review()
	_message("조작판 전선 %d가닥을 묶었습니다. 니퍼로 꼬리를 자르세요." % found.size())
	return true

func _gather_hmi(keys: Array) -> bool:
	var gathering := keys.filter(func(key: String) -> bool:
		return TaskWiringSetup.hmi_run(key) and key in external_cables.operator_paths and key not in wiring.hmi_band.edges)
	if gathering.is_empty():
		_message("늘어진 조작판 선을 누르거나 가로질러 끌어 모으세요.")
		return false
	_remember_wiring()
	wiring.hmi_band.edges.append_array(gathering)
	_refresh_wires(_selected_wire_index())
	if _all_hmi_leads_gathered():
		_view("external")
		_message("다 모았습니다. 다발의 조작판 쪽 끝을 잡고 제어판 방향으로 감으세요.")
	else:
		_message("조작판 선 %d가닥을 모았습니다." % wiring.hmi_band.edges.size())
	return true

func _cut_hmi_tail(camera: Camera3D, pixel: Vector2) -> void:
	if focus != "hmi_back" or not _can_finish_hmi():
		return
	var nearest := -1
	var distance := 16.0
	for i in range(wiring.hmi_ties.size()):
		var tie: Dictionary = wiring.hmi_ties[i]
		if tie.cut:
			continue
		var center := external_cables.hmi_tie_position(tie)
		var tail := center + room.operator_panel.global_basis.x * .027
		if camera.is_position_behind(center) or camera.is_position_behind(tail):
			continue
		var tip := Geometry2D.get_closest_point_to_segment(pixel,
			camera.unproject_position(center), camera.unproject_position(tail))
		var gap := tip.distance_to(pixel)
		if gap < distance:
			distance = gap
			nearest = i
	if nearest < 0:
		_message("묶은 타이에서 튀어나온 꼬리를 누르세요.")
		return
	_remember_wiring()
	wiring.hmi_ties[nearest].cut = true
	_refresh_wires(_selected_wire_index())
	_show_review()
	_message("타이 꼬리를 잘랐습니다.")

func _tuck_hmi_band(at: Vector2) -> bool:
	if not _can_finish_hmi():
		return false
	if not _all_hmi_leads_gathered() or wiring.hmi_band.coverage < 1.0 or wiring.hmi_band.tucked:
		_message("먼저 조작판 다발에 밴드를 끝까지 감으세요.")
		return false
	var work := catalog.work
	if not Rect2(.662, -.023, .076, .106).has_point(at):
		_message("오른쪽 세로 덕트의 위쪽 출구를 누르세요.")
		return false
	if not work.state.get("frame_1", false) or work.state.get("cover_1", false) or work.state.get("cover_5", false):
		_message("오른쪽 덕트를 부착하고, 오른쪽과 하단 덕트 커버를 여세요.")
		return false
	_remember_wiring()
	for key: String in wiring.hmi_band.edges:
		wiring.guides.erase(key)
		wiring.shapes.erase(key)
	wiring.bundles = wiring.bundles.filter(func(bundle: Dictionary) -> bool:
		return not bundle.edges.any(func(key: String) -> bool: return key in wiring.hmi_band.edges))
	wiring.hmi_band.tucked = true
	_refresh_wires(_selected_wire_index())
	_show_review()
	_message("다발을 덕트에 넣고 오른쪽 위로 헬리컬 밴드를 뺐습니다.")
	return true

func _view(target: String) -> void:
	focus = target
	pages.current_tab = 1 if target == "panel" or target in CABLE_VIEWS else 0
	_update_cable_ports()
	match target:
		"belt":
			focus_requested.emit(room.conveyor.global_position + Vector3.UP * .035, 0.84, .68, 0.0)
		"hmi":
			focus_requested.emit(room.operator_panel.global_position, 0.28, .61, 0.0)
		"outlet":
			focus_requested.emit(TaskWorkshopRoom.OUTLET_BASE, 1.2, .48, 0.0)
		"panel":
			var work := catalog.work
			if not work.started:
				_message("P에서 제어판을 먼저 준비하세요.")
				return
			var mounted: bool = work.state.stage == 2
			var center := catalog.plate.to_global(Vector3(.38, .018, .30))
			focus_requested.emit(center, .10 if mounted else PI / 2.0, 1.25, 0.0)
		"external":
			var center := Vector3(0, .56, -.50) if wire_tool.selected == WRAP_BAND else Vector3(0, .26, -.12)
			focus_requested.emit(center, .90, 6.3, -.18)
			_message("전선을 선택한 뒤 바닥이나 준비 나무판을 눌러 외부선 다발의 경유점을 추가합니다.")
		"power_leads":
			focus_requested.emit(room.cord.to_global(Vector3(.102, .012, -.069)), 1.18, .29, PI / 2.0)
		"cv_leads":
			focus_requested.emit(room.conveyor.to_global(Vector3(-.153, .012, -.078)), .99, .36, PI)
		"hmi_back":
			focus_requested.emit(room.operator_panel.to_global(Vector3(0, 0, -.044)), .30, .69, PI)
	_update_finish_target()

	_refresh_dress()

func _update_cable_ports(_tab := -1) -> void:
	var names := {"power_leads": "PWR", "cv_leads": "CV", "hmi_back": "OP"}
	external_cables.show_ports(names.get(focus, "") if pages.current_tab == 1 or meter_enabled else "")

func click(camera: Camera3D, point: Vector2) -> void:
	var start := camera.project_ray_origin(point)
	var end := start + camera.project_ray_normal(point) * 10
	if not meter_enabled and wire_tool.selected == CUT_TAIL and focus == "hmi_back":
		_cut_hmi_tail(camera, point)
		return
	if not meter_enabled and wire_tool.selected == TUCK_BAND and focus == "panel":
		var outlet := _board_point(camera, point, .013)
		if outlet.is_finite():
			_tuck_hmi_band(outlet)
		return
	if focus == "panel" and wire_tool.selected == DRESS_WIRE and not meter_enabled:
		if begin_dress(point):
			finish_dress(camera, point)
		return
	if focus == "belt":
		var plane := Plane(Vector3.UP, room.conveyor.global_position.y + .051)
		var hit: Variant = plane.intersects_segment(start, end)
		if hit != null:
			var local := room.conveyor.to_local(hit)
			if absf(local.x) <= .25 and absf(local.z - .0432) <= .026:
				_place_pack(local.x + .25)
	elif focus == "outlet":
		var hit: Variant = Plane(Vector3.UP, .033).intersects_segment(start, end)
		if hit != null and absf(hit.z - TaskWorkshopRoom.OUTLET_BASE.z) < .027:
			var relative: float = hit.x - TaskWorkshopRoom.OUTLET_BASE.x
			var index := roundi((relative + .104) / .052)
			if index >= 0 and index < 5 and absf(relative - (-.104 + .052 * index)) <= .019:
				_plug(index)
	elif focus == "panel":
		_click_terminal(camera, point, start, end)
	elif focus == "external":
		if meter_enabled:
			_touch_meter("")
			return
		var wood: Dictionary = room.supports.wood
		var hit: Variant = Plane(Vector3.UP, wood.height).intersects_segment(start, end)
		if hit == null or not wood.bounds.has_point(Vector2(hit.x, hit.z)):
			hit = Plane(Vector3.UP).intersects_segment(start, end)
		if hit != null:
			add_room_guide(Vector2(hit.x, hit.z))
	elif focus in CABLE_VIEWS:
		var terminal := external_cables.pick(camera, point)
		if meter_enabled:
			_touch_meter(terminal)
		elif not terminal.is_empty():
			_choose_terminal(terminal)
	elif focus == "hmi" and assembly.state.mounted:
		_click_hmi(start, end)

func _guide_group(edge: String) -> String:
	var parts := edge.split("|")
	if parts.size() != 2:
		return ""
	for i in range(2):
		var prefix := parts[i].get_slice(".", 0)
		if prefix in TaskWiringSetup.ROOM_GROUPS and parts[1 - i].get_slice(".", 0) in catalog.entries:
			return prefix
	return ""

func add_room_guide(at: Vector2) -> bool:
	if circuit.inputs.mcb or catalog.work.state.stage != 1:
		_message("차단기를 내리고 책상에서 외부 배선을 정리하세요.")
		return false
	var group := _guide_group(_selected_edge())
	var points: Array = wiring.room_guides.get(group, []).duplicate()
	var coordinate := [snappedf(at.x, .025), snappedf(at.y, .025)]
	if group.is_empty() or not TaskWiringSetup.valid_room_guide(coordinate):
		_message("제어판으로 이어지는 외부선을 선택하고 바닥이나 준비 나무판을 누르세요.")
		return false
	if coordinate in points or points.size() >= TaskWiringSetup.MAX_ROOM_GUIDES:
		_message("같은 지점은 추가할 수 없습니다. 다발별 경유점은 최대 6개입니다.")
		return false
	points.append(coordinate)
	var issue := external_cables.guide_issue(group, points)
	if not issue.is_empty():
		_message("이 경유점까지 연결할 전선 길이가 부족합니다." if issue == "short" else "경유점이 막혔습니다. 빈 바닥이나 나무판을 선택하세요.")
		return false
	_remember_wiring()
	wiring.room_guides[group] = points
	refresh_external()
	_message("%s 경유점 %d개" % [CABLE_LABELS[group], points.size()])
	return true

func _clear_room_guides(edge: String) -> void:
	var group := _guide_group(edge)
	if circuit.inputs.mcb or catalog.work.state.stage != 1 or group not in wiring.room_guides:
		return
	_remember_wiring()
	wiring.room_guides.erase(group)
	refresh_external()
	_message("외부선 다발의 자동 경로를 복원했습니다.")

func start_drag(camera: Camera3D, point: Vector2) -> void:
	var work := catalog.work
	if focus != "panel" or work.state.stage != 1 or circuit.inputs.mcb:
		return
	var key := _selected_edge()
	if key.is_empty():
		_message("목록에서 움직일 전선을 고르세요.")
		return
	var bundle_index := work.bundle_hit(key, camera, point, wiring.bundles)
	if bundle_index >= 0:
		if not work.begin_bundle_drag(key, camera, point, wiring.bundles, bundle_index):
			_message("다발에 묶인 선의 여유 길이와 덕트 덮개를 확인하세요.")
			return
	elif not work.begin_wire_drag(key, camera, point, wiring.bundles):
		_message("단자·덮개에서 떨어진 구간이나 선택한 선의 타이·밴드를 잡으세요.")
		return
	var held := work.drag_wire.held_at
	var at := _board_point(camera, point, held.y)
	if at.is_finite():
		work.drag_wire.grip_offset = Vector2(held.x, held.z) - at
	var label := "전선" if work.drag_bundle == null else "다발 %d가닥" % work.drag_bundle.members.size()
	_message("%s 이동 · 휠로 높이 조절 · Esc로 취소" % label)

func drag_pointer(camera: Camera3D, point: Vector2) -> void:
	var work := catalog.work
	var drag := work.drag_wire
	var at := _board_point(camera, point, drag.lift)
	if not at.is_finite():
		return
	if work.drag_bundle == null:
		drag.hold_height(at, drag.lift)
	else:
		at += drag.grip_offset
		work.drag_bundle.hold_target(work.drag_bundle_lead, Vector3(at.x, drag.lift, at.y))

func lift_drag(camera: Camera3D, pixel: Vector2, delta: float) -> void:
	var drag := catalog.work.drag_wire
	var before := _board_point(camera, pixel, drag.lift)
	drag.lift = clampf(drag.lift + delta, TaskWireDrag.SUPPORT_HEIGHT, TaskWireDrag.MAX_HEIGHT)
	var after := _board_point(camera, pixel, drag.lift)
	if before.is_finite() and after.is_finite():
		drag.grip_offset += before - after
	drag_pointer(camera, pixel)

func finish_drag() -> void:
	if catalog.work.drag_bundle != null:
		_finish_bundle_drag()
		return
	var key := catalog.work.drag_key
	var path := catalog.work.stop_wire_drag(true)
	if path.is_empty():
		_message("전선의 여유 길이와 기구 간격을 확인하세요.")
		return
	_remember_wiring()
	wiring.shapes[key] = TaskWiringSetup.encode_shape(path)
	_refresh_wires(_selected_wire_index())
	_message("3D 배선 경로를 적용했습니다.")

func _finish_bundle_drag() -> void:
	var work := catalog.work
	var result := work.stop_bundle_drag()
	if result.is_empty():
		_message("다발에 묶인 선의 여유 길이와 기구 간격을 확인하세요.")
		return
	_remember_wiring()
	for key in result.paths:
		wiring.shapes[key] = result.paths[key]
	var bundle: Dictionary = wiring.bundles[result.index]
	if not bundle.has("along_x"):
		bundle.along_x = work.bundle_along_x(Vector2(bundle.at[0], bundle.at[1]))
	var marker: Vector3 = result.position
	bundle.at = [snappedf(marker.x, .0001), snappedf(marker.z, .0001)]
	bundle.height = snappedf(marker.y, .0001)
	_refresh_wires(_selected_wire_index())
	_message("다발 %d가닥의 3D 배선 경로를 적용했습니다." % result.paths.size())

func cancel_drag() -> void:
	catalog.work.stop_wire_drag()
	_message("전선을 이전 경로에 놓았습니다.")

func _board_point(camera: Camera3D, point: Vector2, height: float) -> Vector2:
	var start := camera.project_ray_origin(point)
	var finish := start + camera.project_ray_normal(point) * 10
	var plate := catalog.plate
	var hit: Variant = Plane(Vector3.UP, height).intersects_segment(plate.to_local(start), plate.to_local(finish))
	return Vector2(hit.x, hit.z) if hit != null else Vector2.INF

func _click_terminal(camera: Camera3D, point: Vector2, start: Vector3, end: Vector3) -> void:
	if catalog.work.state.stage != 1:
		_message("작업 책상에 있는 제어판에 배선하세요.")
		return
	var chosen := catalog.pick_at(point, camera)
	if chosen.get("device") == "MCB" and chosen.pin.is_empty():
		var breaker: Node3D = catalog.entries.MCB.anchor
		var rocker_hit: Variant = Plane(Vector3.UP, .061).intersects_segment(breaker.to_local(start), breaker.to_local(end))
		if rocker_hit != null and Rect2(.004, .029, .027, .026).has_point(Vector2(rocker_hit.x, rocker_hit.z)):
			_mcb()
			return
	if meter_enabled:
		_touch_meter("" if chosen.is_empty() or chosen.pin.is_empty() else chosen.device + "." + chosen.pin)
		return
	if circuit.inputs.mcb:
		_message("가상 차단기를 내린 뒤 단자를 선택하세요.")
		return
	if wire_tool.selected == 5:
		var index := catalog.work.bundle_hit("", camera, point, wiring.bundles)
		if not _remove_bundle(index):
			_message("제거할 타이 또는 밴드를 누르세요.")
		return
	if wire_tool.selected >= REAR_TIE:
		_message("이 공구는 조작판 배선 마무리에 사용하세요.")
		return
	if wire_tool.selected >= 2:
		var plate := catalog.plate
		var hit: Variant = Plane(Vector3.UP).intersects_segment(plate.to_local(start), plate.to_local(end))
		if hit != null:
			route_at(Vector2(hit.x, hit.z), wire_tool.selected)
		return
	if chosen.is_empty() or chosen.pin.is_empty():
		return
	_choose_terminal(chosen.device + "." + chosen.pin)

func _choose_terminal(terminal: String) -> void:
	if circuit.inputs.mcb or catalog.work.state.stage != 1:
		_message("가상 차단기를 내리고 책상에서 배선하세요.")
		return
	selected_terminal = terminal
	_show_wire_status()
	if wire_tool.selected == 1:
		_toggle_selected_terminal()
		return
	if pending_terminal.is_empty():
		pending_terminal = terminal
		_message("%s 선택 · 이을 단자를 누르세요." % terminal)
	else:
		var first := pending_terminal
		pending_terminal = ""
		if first != terminal:
			connect_wire(first, terminal)
		else:
			_message("단자 선택을 취소했습니다.")

func _click_hmi(start: Vector3, end: Vector3) -> void:
	var panel := assembly.panel
	var point: Variant = Plane(Vector3.BACK).intersects_segment(panel.to_local(start), panel.to_local(end))
	if point == null or panel.to_local(start).z <= 0:
		return
	var at := TaskOperatorAssembly.DRAWING_CENTER + Vector2(point.x, -point.y) * 1000.0
	for id in TaskOperatorAssembly.HOLES:
		var hole: Array = TaskOperatorAssembly.HOLES[id]
		if at.distance_to(Vector2(hole[0], hole[1])) > 19.0:
			continue
		match hole[3]:
			"PB1", "PB0":
				release_pointer()
				held_control = hole[3].to_lower()
				_set_input(held_control, true)
			"SS": _switch_mode()
			"EMS": _emergency()
		break

func release_pointer() -> void:
	if not held_control.is_empty():
		_set_input(held_control, false)
		held_control = ""

func _place_pack(at: float) -> void:
	if not room.conveyor.visible:
		_message("먼저 컨베이어를 내려놓으세요.")
		return
	pack = at
	room.test_pack.visible = pack >= 0
	_tick(0)

func _toggle_hold() -> void:
	hold_pack = not hold_pack

func _build_outputs() -> void:
	hmi_status.position = Vector3(-.041, .039, .0095)
	hmi_status.text = "HMI  ·  동작 검사"
	hmi_status.font_size = 38
	hmi_status.pixel_size = .00027
	hmi_status.modulate = Color("#89d9bf")
	room.operator_panel.add_child(hmi_status)
	hmi_status.hide()
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 8000
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = 800
	var bytes := PackedByteArray()
	bytes.resize(1600)
	for i in range(800):
		bytes.encode_s16(i * 2, int(sin(TAU * 640.0 * i / 8000.0) * 1500))
	sound.data = bytes
	buzzer.stream = sound
	buzzer.position = Vector3(.156, -.045, .011)
	room.operator_panel.add_child(buzzer)

func _process(delta: float) -> void:
	if demo_controlled:
		return
	if not active and not circuit.inputs.mcb:
		return
	elapsed += delta
	if exercise_kind == "timed":
		exercise_time += delta
		exercise_clock.text = "배선 연습 시간 %s" % _elapsed_label(int(exercise_time))
	if elapsed >= 1.0 / 30.0:
		_tick(elapsed)
		elapsed = 0.0

func _tick(dt: float) -> void:
	if not room.conveyor.visible:
		pack = -1.0
	if circuit.inputs.mcb and not _ready_for_check():
		circuit.inputs.mcb = false
	circuit.set_pack(pack)
	circuit.evaluate(_present_live_wires(), catalog.work.state, _outlet_connected(), dt, timing)
	if circuit.issue == "가상 전원 회로 단락" and circuit.inputs.mcb:
		circuit.inputs.mcb = false
		circuit.evaluate(_present_live_wires(), catalog.work.state, _outlet_connected(), 0.0, timing)
		_message("가상 단락으로 MCB가 내려갔습니다.")
		mistake.emit("circuit", "가상 전원 회로 단락으로 MCB가 내려갔습니다.")
	if catalog.loaded:
		var rocker: Node3D = catalog.entries.MCB.anchor.get_node("Rocker")
		rocker.rotation.x = -.21 if circuit.inputs.mcb else 0.0
	var direction := circuit.belt_direction()
	belt_marker.visible = direction != 0 and room.conveyor.visible
	belt_phase = fposmod(belt_phase + direction * dt * .1, .490)
	belt_marker.position.x = belt_phase - .245
	pack = circuit.advance_pack(pack, dt, hold_pack)
	room.test_pack.position = Vector3(pack - .25, .051, .0432)
	room.test_pack.visible = pack >= 0.0
	for id in lamp_covers:
		lamp_covers[id].visible = circuit.outputs.get(id, false) and assembly.state.mounted
	hmi_status.visible = circuit.outputs.get("HMI", false) and assembly.state.mounted
	if circuit.outputs.get("BZ", false) and not buzzer.playing:
		buzzer.play()
	elif buzzer.playing and not circuit.outputs.get("BZ", false):
		buzzer.stop()
	if circuit.issue.is_empty() and circuit.inputs.mcb:
		for id in CHECK_OUTPUTS:
			if circuit.outputs.get(id, false):
				checks[id] = true
	_update_text()

func _outlet_connected() -> bool:
	return socket >= 0 and room.cord.visible and not external_cables.blocked_groups.has("plug")

func _present_live_wires() -> Array:
	var unreachable := external_cables.unreachable_edges
	if unreachable.is_empty() and room.cord.visible and room.conveyor.visible and assembly.state.mounted:
		return live_wires
	return live_wires.filter(func(pair: Array) -> bool:
		if unreachable.has(TaskWiringSetup.edge(pair[0], pair[1])):
			return false
		for terminal: String in pair:
			match terminal.get_slice(".", 0):
				"PWR":
					if not room.cord.visible:
						return false
				"CV":
					if not room.conveyor.visible:
						return false
				"OP":
					if not assembly.state.mounted:
						return false
		return true)

func run_review() -> void:
	if exam_mode:
		return
	if fault_mode:
		fault_review_requested.emit()
		return
	external_cables.ensure_current()
	if not _ready_for_check() or not _outlet_connected() or not room.conveyor.visible:
		_message("제어판과 HMI를 조립하고 플러그 및 컨베이어를 준비하세요.")
		return
	review_results = TaskOperationReview.new().run(_present_live_wires(), catalog.work.state, true, timing)
	_show_review()
	if _review_passed():
		_message("가상 동작 검사 %d개를 통과했습니다." % review_results.size())
	else:
		_message("실패한 검사 항목과 배선 체결을 확인하세요.")

func _review_passed() -> bool:
	if review_results.size() != TaskOperationReview.LABELS.size():
		return false
	return review_results.values().all(func(passed: bool) -> bool: return passed)

func _show_review() -> void:
	if review_view == null:
		return
	if exam_mode:
		review_view.text = "제출 후 항목별 채점 결과를 볼 수 있습니다.\n회로의 동작은 조작판과 컨베이어에서 확인하세요."
		return
	if fault_mode:
		review_view.text = "측정과 수리를 마친 뒤 가상 동작 검사를 실행하세요."
		return
	var rows := PackedStringArray()
	if exercise_kind == "fault":
		rows.append("고장 찾기 · 예제 회로의 단자 한 곳이 풀려 있습니다.")
	elif exercise_kind == "timed":
		rows.append("시간 재고 배선 · 예제 없이 연결한 뒤 검사를 실행하세요.")
	for id in TaskOperationReview.LABELS:
		var state := "대기" if not review_results.has(id) else ("통과" if review_results[id] else "실패")
		rows.append("%s · %s" % [state, TaskOperationReview.LABELS[id]])
	var marks := practice_marks()
	rows.append("")
	rows.append("연습 점수 %.1f / 29.9 · 웹 배점 참고" % (marks.assembly + marks.motion + marks.fabrication))
	rows.append("배치 %.1f/9 · 동작 %.1f/18 · 제작 %.1f/2.9" % [marks.assembly, marks.motion, marks.fabrication])
	rows.append("단자대 커버 %s · 조작판 타이 %d/12" % [
		"부착" if catalog.work.state.get("tb_cover", false) else "대기", marks.hmi_ties])
	var band_state := "덕트에 넣음" if marks.has_band else (
		"감기 완료" if wiring.hmi_band.coverage == 1.0 else "대기")
	rows.append("타이 꼬리 자름 %d · 밴드 %s" % [wiring.hmi_ties.filter(func(t: Dictionary) -> bool: return t.cut).size(), band_state])
	rows.append("조작판의 TB 미경유 %d" % marks.bypasses)
	rows.append("시간 배점은 별도 기준 확인 대기")
	if not last_attempt.is_empty():
		rows.append("직전 연습 · %s · %d개 통과 · %.1f점" % [
			_elapsed_label(int(last_attempt.elapsed)), last_attempt.passed, last_attempt.marks])
	review_view.text = "\n".join(rows)

func _crimped_count(connections: Array) -> int:
	var total := 0
	for pair in connections:
		total += int(wiring.crimped.has(TaskWiringSetup.edge(pair[0], pair[1])))
	return total

func practice_marks() -> Dictionary:
	var connections := wires.filter(_is_task_wire)
	var work := catalog.work
	var placed := not catalog.entries.is_empty() and work._count_devices() == catalog.entries.size()
	var fit := float(placed) * 3
	fit += 2.0 if assembly.state.mounted and assembly.complete() else 0.0
	fit += 2.0 if work._count("frame_", 9) == 9 and work._count("frame_bolt_", TaskPanelWork.FRAME_HOLES) == TaskPanelWork.FRAME_HOLES and work._count("cover_", 6) == 6 else 0.0
	fit += 2.0 if work.state.stage == 2 and work._count("clamp_", 4) == 4 else 0.0
	var fuses := ["insert_FS1_0", "insert_FS1_1", "insert_FS2_0", "insert_FS2_1"]
	var has_fuses := fuses.all(func(id: String) -> bool: return work.state.get(id, false))
	var motion_marks := float(has_fuses)
	var holds: bool = review_results.get("hold_forward", false) and review_results.get("hold_reverse", false)
	for id in MOTION_MARKS:
		var belt_test: bool = id in ["forward", "stop_forward", "reverse", "stop_reverse"]
		if review_results.get(id, false) and (not belt_test or holds):
			motion_marks += MOTION_MARKS[id]
	var ties := wiring.hmi_ties.size()
	var banded: bool = wiring.hmi_band.tucked
	var manufacturing := 1.0 if placed and work._count("stop_", 20) == 20 else 0.0
	manufacturing += 1.0 if not connections.is_empty() and _crimped_count(connections) == connections.size() else 0.0
	manufacturing += .5 if ties >= 12 else 0.0
	manufacturing += .4 if TaskOperatorAssembly.label_count(assembly.state) == TaskOperatorAssembly.LABEL_TOTAL else 0.0
	var bypasses := 0
	for pair in connections:
		var a: String = pair[0]
		var b: String = pair[1]
		if a.begins_with("OP.") != b.begins_with("OP."):
			bypasses += int(not (b if a.begins_with("OP.") else a).begins_with("TB."))
	return {"assembly": fit, "motion": motion_marks, "fabrication": manufacturing,
		"hmi_ties": ties, "has_band": banded, "bypasses": bypasses}

func _open_fault_session() -> void:
	if exercise_kind.is_empty():
		fault_session_requested.emit()
	else:
		_toggle_exercise(exercise_kind)

func _toggle_exercise(kind: String) -> void:
	if guided or exam_mode or fault_mode:
		_message("단계별 연습을 끝낸 뒤 다른 연습을 시작하세요.")
		return
	if not exercise_kind.is_empty():
		var previous := exercise_kind
		var seconds := int(exercise_time)
		var passed := review_results.values().count(true)
		var marks := practice_marks()
		finish_exercise()
		if previous == "timed":
			last_attempt = {"elapsed": seconds, "passed": passed,
				"marks": marks.assembly + marks.motion + marks.fabrication}
		_show_review()
		pages.current_tab = 2
		_message("실습 종료 · %d개 통과%s. 원래 배선을 복원했습니다." % [
			passed, " · " + _elapsed_label(seconds) if previous == "timed" else ""])
		return
	if circuit.inputs.mcb or not _ready_for_check():
		_message("책상에서 조립을 마치고 가상 차단기를 내리세요.")
		return
	exercise_origin = snapshot().duplicate(true)
	exercise_kind = kind
	exercise_time = 0.0
	exercise_clock.visible = kind == "timed"
	if kind == "fault":
		_load_reference()
		wiring.clamped.erase("OP.WL1.+")
	else:
		wires.clear()
		wiring.restore({}, wires)
		_clear_results()
	wire_history.clear()
	_set_socket(-1)
	_place_pack(-1)
	_refresh_wires()
	exercise_button.text = "고장 연습 끝내기" if kind == "fault" else "배선 연습 끝내기"
	timed_button.hide()
	_show_review()

func finish_exercise() -> void:
	if exercise_kind.is_empty():
		return
	var original := exercise_origin
	exercise_origin = {}
	exercise_kind = ""
	restore(original)
	exercise_button.text = "고장 실습 F10"
	timed_button.show()
	exercise_clock.hide()

func _elapsed_label(seconds: int) -> String:
	return "%d분 %02d초" % [floori(float(seconds) / 60), seconds % 60]

func snapshot() -> Dictionary:
	return {"wires": wires, "wiring": wiring.snapshot(), "checks": checks, "review": review_results, "last_attempt": last_attempt,
		"timing": timing, "socket": socket, "pack": pack}

func valid_state(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("wires") is Array or not saved.get("checks") is Dictionary:
		return false
	var saved_socket: Variant = saved.get("socket")
	if not _in_range(saved_socket, -1, 4) or int(saved_socket) != saved_socket or not _in_range(saved.get("pack"), -1, .5):
		return false
	if not saved.get("timing") is Dictionary:
		return false
	for id in TaskEquipmentCircuit.TIMERS:
		if not _in_range(saved.timing.get(id), 0, 30):
			return false
	for checked in saved.checks:
		if checked not in CHECK_OUTPUTS or saved.checks[checked] != true:
			return false
	if saved.has("review"):
		if not saved.review is Dictionary:
			return false
		for id in saved.review:
			if id not in TaskOperationReview.LABELS or not saved.review[id] is bool:
				return false
	var attempt: Variant = saved.get("last_attempt", {})
	if not attempt is Dictionary:
		return false
	if not attempt.is_empty() and (not _in_range(attempt.get("elapsed"), 0, 1000000)
		or not _in_range(attempt.get("passed"), 0, TaskOperationReview.LABELS.size())
		or not _in_range(attempt.get("marks"), 0, 29.90001)):
		return false
	var counts := {}
	var edges := {}
	for pair in saved.wires:
		if not pair is Array or pair.size() != 2:
			return false
		var a: Variant = pair[0]
		var b: Variant = pair[1]
		if not a is String or not b is String or a == b:
			return false
		for terminal: String in pair:
			if terminal not in terminal_ids and terminal not in RETIRED_TERMINALS:
				return false
		var edge: String = a + "|" + b if a < b else b + "|" + a
		if edge in edges:
			return false
		edges[edge] = true
		for id in pair:
			if not _is_task_wire(pair) and id not in RETIRED_TERMINALS:
				continue
			counts[id] = counts.get(id, 0) + 1
			if counts[id] > _terminal_limit(id):
				return false
	return not saved.has("wiring") or TaskWiringSetup.valid_state(saved.wiring, saved.wires)

func _in_range(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and value >= low and value <= high

func restore(saved: Dictionary) -> void:
	wiring_tools.hide()
	_clear_trace()
	_set_meter(false)
	cancel_dress()
	circuit = TaskEquipmentCircuit.new()
	wires.assign(saved.wires)
	wiring.restore(saved.get("wiring", {}), wires)
	wire_history.clear()
	checks.assign(saved.checks)
	review_results.assign(saved.get("review", {}))
	last_attempt.assign(saved.get("last_attempt", {}))
	timing.assign(saved.timing)
	pack = saved.pack
	hold_pack = false
	hold_button.set_pressed_no_signal(false)
	pending_terminal = ""
	selected_terminal = ""
	held_control = ""
	for id in timer_controls:
		timer_controls[id].set_value_no_signal(timing[id])
	_set_socket(int(saved.socket))
	_refresh_wires()
	external_cables.ensure_current()
	_show_review()
	_tick(0)

func _message(value: String) -> void:
	status.text = value

func set_exam_mode(enabled: bool) -> void:
	exam_mode = enabled
	_update_assessment_controls()

func set_fault_mode(enabled: bool) -> void:
	fault_mode = enabled
	_update_assessment_controls()

func _update_assessment_controls() -> void:
	var limited := exam_mode or fault_mode
	reference_button.visible = not limited
	review_button.visible = not exam_mode
	exercise_button.visible = not limited
	timed_button.visible = not limited
	wiring_tools.set_import_enabled(not limited)
	if limited:
		wiring_tools.hide()
		_clear_trace()
	_show_review()

func _update_text() -> void:
	if not active:
		return
	plug_button.text = "플러그 연결" if socket < 0 else "플러그 분리"
	mcb_button.text = "MCB 끄기" if circuit.inputs.mcb else "MCB 켜기"
	mode_button.text = "SS 수동" if circuit.inputs.manual else "SS 자동"
	var on: PackedStringArray = []
	for id in ["HMI", "SMPS", "PLC", "SV", "WL1", "WL2", "RL", "GL", "YL", "BZ"]:
		if circuit.outputs.get(id, false):
			on.append(id)
	var outputs := ", ".join(on) if not on.is_empty() else "대기"
	signals_label.text = "출력 · %s" % outputs if exam_mode else "기구 확인 %d/5 · %s" % [checks.size(), outputs]
	var moving := "정지"
	if circuit.outputs.get("FR", false):
		moving = "정회전"
	elif circuit.outputs.get("BR", false):
		moving = "역회전"
	motion.text = "%s · S1 %s · S2 %s" % [moving, "감지" if circuit.inputs.s1 else "대기", "감지" if circuit.inputs.s2 else "대기"]
	if meter_enabled:
		_update_meter()
	elif not circuit.issue.is_empty():
		status.text = circuit.issue
