class_name TaskLessonPlan
extends RefCounted

const SOURCE := "res://data/task_lessons.json"
const HOLD_SECONDS := TaskOperationReview.HOLD_TIME

var chapters: Array[Dictionary] = []
var steps: Array[Dictionary] = []
var reference: Dictionary
var guide: Dictionary
var ties: Array[Dictionary] = []
var review: Dictionary
var blank: Dictionary

func setup(work: TaskPanelWork, initial: Dictionary, circuit: Dictionary) -> void:
	reference = circuit
	guide = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	blank = initial.duplicate(true)
	blank.preparation = {"placed": {}, "ready": false, "elapsed": 0.0}
	for key in blank.hmi:
		blank.hmi[key] = 0 if key in TaskOperatorAssembly.HOLES else false
	blank.hmi.label_sites = {}
	blank.panel = {"stage": 0, "gloves": false, "detailed": true}
	blank.mistakes = {}
	blank.check = {"wires": [], "wiring": TaskWiringSetup.new().snapshot(), "checks": {},
		"review": {}, "last_attempt": {}, "timing": reference.timers.duplicate(), "socket": -1, "pack": -1.0}
	_build_assembly(work)
	_build_wiring(work)
	_build_operation(work)
	_build_finish(work)
	chapters[-1].end = steps.size()

func _chapter(title: String, description: String, group := -1) -> void:
	if not chapters.is_empty():
		chapters[-1].end = steps.size()
	chapters.append({"title": title, "description": description, "start": steps.size(), "group": group})

func _step(kind: String, view: String, title: String, hint: String, args := {}) -> void:
	steps.append({"kind": kind, "view": view, "title": title, "hint": hint,
		"args": args, "chapter": chapters.size() - 1})

func _build_assembly(work: TaskPanelWork) -> void:
	_chapter("과제 준비", "재료를 표시된 작업 구역에 옮기고 준비를 완료합니다.")
	for key: String in TaskWorkshopPreparation.ITEMS:
		_step("material", "room", TaskWorkshopPreparation.ITEMS[key][0] + " 놓기", "왼쪽에서 재료를 고른 뒤 표시된 자리를 누르세요.", {"key": key})
	_step("prepare", "room", "준비 완료", "왼쪽의 ‘준비 완료 · 과제 시작’을 누르세요.")
	_chapter("조작판 조립", "느슨한 철판에서 본체, 앞면 링, 캡 순서로 조립합니다.")
	_step("hmi", "assembly", "HMI 끼우기", "HMI 터치 패널을 골라 사각 구멍을 누르세요.", {"key": "touch", "value": true})
	for key: String in TaskOperatorAssembly.HOLES:
		var hole: Array = TaskOperatorAssembly.HOLES[key]
		_step("hmi", "assembly", hole[3] + " 본체 끼우기",
			"%s을(를) 골라 표시한 구멍을 누르세요." % TaskOperatorAssembly.STOCK[hole[2]][0], {"key": key, "value": 1})
	for key: String in TaskOperatorAssembly.HOLES:
		_step("hmi", "assembly", TaskOperatorAssembly.HOLES[key][3] + " 앞면 링 체결",
			"은색 고정 링을 골라 앞면의 본체를 누르세요.", {"key": key, "value": 2})
	_step("hmi", "assembly", "비상정지 빨간 캡 끼우기", "은색 링을 체결한 EMS에 빨간 캡을 누르세요.", {"key": "cap", "value": true})
	_step("hmi", "assembly", "상판 지지대에 부착", "왼쪽의 ‘지지대에 부착 F’를 누르세요.", {"key": "mounted", "value": true})
	for id: String in TaskOperatorAssembly.label_ids():
		var text := TaskOperatorAssembly.label_text(id)
		_step("label", "assembly", text + " 견출지 붙이기", "견출지 공구를 켜고 표시한 자리에서 ‘%s’를 고르세요." % text, {"id": id, "text": text})
		steps[-1]["new_detail"] = id != "h1"
	_chapter("덕트·찬넬과 제어판 가공", "나무판 위에서 덕트·찬넬을 놓고 서보 위치를 가공합니다.")
	for i in range(6):
		_panel("mark_%d" % i, "덕트 %d 여백 표시" % (i + 1), "빨간 펜 · 덕트 여백", work.frame_rects[i].get_center())
	for i in range(work.frame_rects.size()):
		_panel("tape_%d" % i, "양면테이프 · 부품 %d" % (i + 1), "양면테이프", work.frame_rects[i].get_center())
	_panel("frame_0", "왼쪽 세로 덕트 설치", "덕트·찬넬 설치", work.frame_rects[0].get_center())
	for i in range(TaskPanelWork.HOLES.size()):
		_panel("measure_%d" % i, "서보 구멍 위치 %d 표시" % (i + 1), "자 · 서보 구멍 표시", TaskPanelWork.HOLES[i])
	for i in range(1, work.frame_rects.size()):
		_panel("frame_%d" % i, "덕트·찬넬 설치 · 부품 %d" % (i + 1), "덕트·찬넬 설치", work.frame_rects[i].get_center())
	_panel("gloves", "장갑 착용", "왼쪽의 ‘장갑 착용’을 누르세요.", Vector2.INF)
	for i in range(work.frame_points.size()):
		_panel("frame_drill_%d" % i, "프레임 구멍 %d/27 가공" % (i + 1), "드릴", work.frame_points[i])
	for i in range(TaskPanelWork.HOLES.size()):
		_panel("drill_%d" % i, "서보 구멍 %d 가공" % (i + 1), "드릴", TaskPanelWork.HOLES[i])
	_panel("gloves", "장갑 벗기", "왼쪽의 ‘장갑 벗기’를 누르세요.", Vector2.INF, false)
	for i in range(TaskPanelWork.HOLES.size()):
		_panel("fasten_%d" % i, "서보 고정 나사 %d 체결" % (i + 1), "M4 나사 체결", TaskPanelWork.HOLES[i])
	for i in range(work.frame_points.size()):
		_panel("frame_bolt_%d" % i, "프레임 볼트 %d/27 체결" % (i + 1), "M4 나사 체결", work.frame_points[i])
	for i in range(work.junction_sites.size()):
		_panel("junction_%d" % i, "덕트 이음부 %d/8 열기" % (i + 1), "손 · 덕트 이음부 작업", work.junction_sites[i].get_center())
	_panel("stage", "제어판을 작업 책상으로 옮기기", "왼쪽의 철판 이동 버튼을 누르세요.", Vector2.INF, 1)
	_chapter("제어판 기구 설치", "기구를 장착하고 각 기구 묶음의 양끝을 고정합니다.")
	for key: String in work.entries:
		if key != "POS":
			var name := "PLC와 위치결정카드" if key == "PLC" else key
			_panel(key, name + " 장착", "기구 장착", work.device_rects[key].get_center())
	for i in range(work.stopper_targets.size()):
		var stop: Dictionary = work.stopper_targets[i]
		_panel(stop.key, "스토퍼 %d 고정" % (i + 1), "스토퍼", stop.site)

func _panel(key: String, title: String, tool: String, point: Vector2, value: Variant = true) -> void:
	_step("panel", "panel", title, "‘%s’ 공구로 표시한 곳을 누르세요." % tool if point.is_finite() else tool,
		{"key": key, "value": value, "point": point})
	steps[-1]["new_detail"] = key.begins_with("frame_drill_") or key.begins_with("frame_bolt_") or key.begins_with("junction_")

func _step_in_version(step: Dictionary, version: int) -> bool:
	return not step.get("dress_detail", false) and (version >= 2 or not step.get("new_detail", false))

func legacy_bounds(index: int, version := 1) -> Vector2i:
	var bounds := Vector2i.ZERO
	var chapter: Dictionary = chapters[index]
	for i in range(chapter.end):
		if _step_in_version(steps[i], version):
			bounds.y += 1
			bounds.x += int(i < chapter.start)
	# Both previous course versions had a representative waypoint after wiring group 5.
	var former_waypoint := chapters.find_custom(func(item: Dictionary) -> bool: return item.group == 5)
	bounds.y += int(index >= former_waypoint)
	bounds.x += int(index > former_waypoint)
	return bounds

func restore_cursor(index: int, previous: int, made: Dictionary, version := 1) -> int:
	var chapter: Dictionary = chapters[index]
	var before := legacy_bounds(index, version)
	if previous == before.y:
		return chapter.end
	if version == 1 and made.panel.stage == 0 and index == 2:
		return chapter.start
	var offset := previous - before.x
	for i in range(chapter.start, chapter.end):
		if _step_in_version(steps[i], version):
			if offset == 0:
				return i
			offset -= 1
	return chapter.end

func _wire(pair: Array, sheet := -1) -> void:
	_step("wire", _terminal_view(pair[0]), "%s → %s" % pair,
		"양끝에 전선을 삽입하고 두 단자를 체결하세요.", {"pair": pair, "sheet": sheet})

static func _terminal_view(id: String) -> String:
	return {"OP": "hmi_back", "CV": "cv_leads", "PWR": "power_leads"}.get(id.get_slice(".", 0), "wiring_panel")

func _build_wiring(work: TaskPanelWork) -> void:
	var offset := 0
	var pending: Array = []
	for i in range(guide.groups.size()):
		var group: Dictionary = guide.groups[i]
		_chapter(group.title, group.description, i)
		for j in range(int(group.count)):
			var pair: Array = reference.wires[offset + j]
			_wire(pair, int(group.sheet))
			var key := TaskWiringSetup.edge(pair[0], pair[1])
			var detail := work.default_dress(key)
			if not detail.is_empty():
				steps[-1].args.dress = key
				pending.append({"key": key, "detail": detail})
		offset += int(group.count)
		if i == 5:
			continue
		var first := true
		for item: Dictionary in pending:
			var key: String = item.key
			for end in range(2):
				var slot: int = item.detail[end]
				_step("dress_end", "wiring_panel", "%s 쪽 전선 끝 넣기" % key.get_slice("|", end),
					"선 정리(J)로 표시된 단자 쪽 끝을 고르고 마주 보는 슬롯을 누르세요.",
					{"key": key, "end": end, "slot": slot})
				steps[-1]["dress_detail"] = i == 6 or not first
				first = false
		for item: Dictionary in pending:
			var detail: Array = item.detail.duplicate()
			var vertical := TaskDuctDress.row(detail[0]) != TaskDuctDress.row(detail[1])
			detail[2] = 2 if vertical else 1
			if work.folded_dress(item.key, detail).is_empty():
				detail[2] = -detail[2]
			_step("dress_fold", "wiring_panel", "남는 선 접기 · %s" % item.key.replace("|", " ↔ "),
				"표시된 고리를 잡고 %s로 끌어 덕트 안에 접으세요." % ("위나 아래" if vertical else "왼쪽이나 오른쪽"),
				{"key": item.key, "detail": detail})
			steps[-1]["dress_detail"] = true
		pending.clear()

func _build_operation(work: TaskPanelWork) -> void:
	_chapter("외부선과 검사 준비", "전원과 컨베이어를 놓고 결선한 뒤 퓨즈, 릴레이와 타이머를 끼웁니다.")
	_step("place", "room", "전원 케이블 내려놓기", "케이블을 가리키고 R을 눌러 집은 뒤, 책상·바닥·나무판 위에 놓으세요.", {"body": "cord", "at": Vector3(1.60, 0, 1.40)})
	_step("socket", "outlet", "멀티탭에 플러그 꽂기", "표시한 멀티탭의 소켓을 누르세요.")
	for key: String in reference.power:
		_wire(["PWR." + key, reference.power[key]])
	_step("place", "room", "컨베이어 내려놓기", "컨베이어를 R로 집어 책상·바닥·나무판 위에 놓으세요.", {"body": "conveyor", "at": Vector3(-1.33, .055, 1.20)})
	for key: String in reference.conveyor:
		_wire(["CV." + key, reference.conveyor[key]])
	for id: String in work.inserts:
		var device := id.get_slice("_", 0)
		var rect: Rect2 = work.device_rects[device]
		var point := rect.get_center()
		if id.contains("_"):
			point.x += rect.size.x * (-.25 if id.ends_with("_0") else .25)
		var title := id.replace("_0", " 첫 번째").replace("_1", " 두 번째")
		_panel("insert_" + id, title + " 끼우기", "퓨즈·릴레이·타이머", point)
	_chapter("동작 검사", "램프와 부저, 컨베이어의 정회전·역회전·정지를 실제 가상 회로에서 확인합니다.")
	_operate("power", "hmi", "MCB 켜기", "WL1과 HMI가 켜지는지 확인하세요.")
	_operate("auto_on", "hmi", "자동에서 PB1 누르기", "WL2가 켜지고 PLC에 전원이 공급됩니다.")
	_operate("buzzer", "hmi", "부저 시험", "조작판 화면의 ‘부저 시험’을 누르세요.")
	_operate("auto_off", "hmi", "PB1 다시 누르기", "WL2와 PLC가 꺼지는지 확인하세요.")
	_operate("manual", "hmi", "SS를 수동으로 전환", "RL이 켜지는지 확인하세요.")
	_operate("forward", "belt", "S1에서 정회전 시작", "S1에 팩을 놓고 타이머가 끝나면 GL과 벨트 방향을 확인하세요.", 2.4)
	_operate("hold_forward", "belt", "정회전 중 팩 10초 붙잡기", "벨트가 도는 중 ‘팩 붙잡기’를 켜세요. 멈췄다면 S1부터 다시 시작하세요.", HOLD_SECONDS)
	_operate("stop_forward", "belt", "S2에서 정지", "팩을 놓고 S2에 닿은 뒤 벨트가 멈추는지 보세요.", 3.2)
	_operate("reverse", "belt", "S2에서 역회전 시작", "팩을 회수한 뒤 S2 센서 앞에 다시 놓으세요.", 3.9)
	_operate("hold_reverse", "belt", "역회전 중 팩 10초 붙잡기", "벨트가 도는 중 ‘팩 붙잡기’를 켜세요. 멈췄다면 S2부터 다시 시작하세요.", HOLD_SECONDS)
	_operate("stop_reverse", "belt", "S1에서 정지", "팩을 놓고 S1에 닿은 뒤 벨트가 멈추는지 보세요.", 3.2)
	_operate("stop_button", "belt", "PB0으로 벨트 정지", "S1에 팩을 놓아 정회전한 뒤 움직이는 동안 PB0을 누르세요.", 2.9)
	_operate("off", "hmi", "팩 회수·MCB 내리기", "팩을 치우고 차단기를 내리세요.")
	_step("review", "review", "동작 검사 받기", "검사표에서 ‘가상 동작 검사 실행’을 누르고 결과를 확인하세요.")

func _operate(id: String, view: String, title: String, hint: String, seconds := 1.25) -> void:
	_step("operate", view, title, hint, {"id": id, "seconds": seconds})

func _build_finish(work: TaskPanelWork) -> void:
	_chapter("배선 마무리와 장착", "조작판 타이와 밴드로 정리하고, 검사한 판을 로봇 옆면에 고정합니다.")
	_step("ties", "hmi_back", "조작판 케이블 타이 12개", "‘조작판 타이’로 뒤쪽 전선 두 가닥 이상을 가로질러 각 위치에서 묶으세요.")
	_step("cut", "hmi_back", "타이 꼬리 자르기", "‘니퍼 · 타이 꼬리’로 돌출한 꼬리를 모두 누르세요.")
	_step("gather", "hmi_back", "조작판 전선을 한 다발로", "‘헬리컬 밴드 모으기·감기’로 늘어진 선을 가로질러 모으세요.")
	_step("wrap", "external", "헬리컬 밴드 끝까지 감기", "조작판 쪽 끝에서 제어판 방향으로 다발을 따라 끄세요.")
	_step("tuck", "wiring_panel", "감은 다발을 덕트에 넣기", "오른쪽과 하단 덮개를 연 상태로 ‘감은 밴드 덕트에 넣기’를 골라 위쪽 출구를 누르세요.")
	for i in range(6):
		_panel("cover_%d" % i, "덕트 덮개 %d 닫기" % (i + 1), "덕트 덮개", work.frame_rects[i].get_center())
	_panel("tb_cover", "단자대 보호 커버 붙이기", "단자대 보호 커버", work.device_rects.TB.get_center())
	_step("detach", "wiring_panel", "운반 전 외부선 분리", "배선의 ‘운반용 외부선 분리’를 누르세요. 조작판 배선은 유지됩니다.")
	_panel("stage", "로봇 작업대 옆면으로 철판 이동", "왼쪽의 철판 이동 버튼을 누르세요.", Vector2.INF, 2)
	for i in range(TaskPanelWork.CLAMP_AT.size()):
		_panel("clamp_%d" % i, "클램프 %d 고정" % (i + 1), "퀵그립 클램프", TaskPanelWork.CLAMP_AT[i])

func at(count: int) -> Dictionary:
	var state := blank.duplicate(true)
	for i in range(count):
		apply(state, steps[i])
	return state

func apply(state: Dictionary, step: Dictionary) -> void:
	var args: Dictionary = step.args
	var check: Dictionary = state.check
	var wire_state: Dictionary = check.wiring
	match step.kind:
		"material": state.preparation.placed[args.key] = true
		"prepare": state.preparation.ready = true
		"hmi": state.hmi[args.key] = args.value
		"label":
			state.hmi.label_sites[args.id] = args.text
			state.hmi.labels = TaskOperatorAssembly.label_count(state.hmi) == TaskOperatorAssembly.LABEL_TOTAL
		"panel":
			state.panel[args.key] = args.value
			if args.key == "PLC":
				state.panel.POS = true
		"wire":
			var pair: Array = args.pair
			var key := TaskWiringSetup.edge(pair[0], pair[1])
			check.wires.append(pair)
			if args.has("dress"):
				wire_state.dress[key] = TaskDuctDress.EMPTY.duplicate()
			wire_state.crimped[key] = true
			for id: String in pair:
				wire_state.clamped[id] = true
		"dress_end":
			var detail: Array = wire_state.dress.get(args.key, TaskDuctDress.EMPTY.duplicate())
			detail[args.end] = args.slot
			wire_state.dress[args.key] = detail
		"dress_fold":
			wire_state.dress[args.key] = args.detail.duplicate()
		"place":
			var at_position: Vector3 = args.at
			var body := "cord" if args.body == "cord" else "conveyor"
			state.placement[part_name(body)] = [at_position.x, at_position.y, at_position.z]
		"socket": check.socket = 0
		"review": check.review = review.duplicate()
		"ties": wire_state.hmi_ties = ties.duplicate(true)
		"cut":
			for tie: Dictionary in wire_state.hmi_ties:
				tie.cut = true
		"gather":
			for pair: Array in check.wires:
				var key := TaskWiringSetup.edge(pair[0], pair[1])
				if TaskWiringSetup.hmi_run(key):
					wire_state.hmi_band.edges.append(key)
		"wrap": wire_state.hmi_band.coverage = 1.0
		"tuck": wire_state.hmi_band.tucked = true
		"detach":
			check.socket = -1
			check.wires = check.wires.filter(func(pair: Array) -> bool:
				return not TaskLessonPlan.is_supply(pair[0]) and not TaskLessonPlan.is_supply(pair[1]))
			var setup_state := TaskWiringSetup.new()
			setup_state.restore(wire_state, check.wires)
			setup_state.remove_unused(check.wires)
			check.wiring = setup_state.snapshot()

var part_names: Dictionary = {}

func part_name(key: String) -> String:
	return part_names[key]

static func is_supply(id: String) -> bool:
	return id.begins_with("PWR.") or id.begins_with("CV.")

func section_trace(pair: Array) -> Variant:
	return guide.traces.get("%s|%s" % pair, guide.traces.get("%s|%s" % [pair[1], pair[0]]))
