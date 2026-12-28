class_name TaskExamScore
extends RefCounted

const LIMIT := 12600
const GROUPS := ["기구 배치", "동작", "제작", "시간"]
const MOTOR_ITEMS := [
	["2-6", "S1 감지 뒤 정회전과 GL 점등", "forward", 1.0],
	["2-7", "S2 감지 뒤 정지와 GL 소등", "stop_forward", .5],
	["2-8", "S2 감지 뒤 역회전과 YL 점등", "reverse", 1.0],
	["2-9", "S1 감지 뒤 정지와 YL 소등", "stop_reverse", .5],
]

static func calculate(state: Dictionary, evidence: Dictionary, elapsed: float, unsafe_drill: bool) -> Dictionary:
	var panel: Dictionary = state.panel
	var hmi: Dictionary = state.hmi
	var check: Dictionary = state.check
	var wiring: Dictionary = check.get("wiring", {})
	var wires: Array = check.wires.filter(TaskEquipmentCheck._is_task_wire)
	var placed_count := _count(panel, ["MCB", "FS1", "FS2", "SMPS", "PLC", "POS", "R1", "R2", "R3",
		"R4", "R5", "R6", "T1", "T2", "T3", "XTB1", "XTB2", "TB", "SV"])
	var rings := 0
	var bodies := int(hmi.touch)
	for key in TaskOperatorAssembly.HOLES:
		rings += int(hmi[key] == 2)
		bodies += int(hmi[key] > 0)
	var frame_count := _series(panel, "frame_", 9)
	var bolts := _series(panel, "frame_bolt_", TaskPanelWork.FRAME_HOLES) if panel.has("detailed") else frame_count * 3
	var covers := _series(panel, "cover_", 6)
	var clamps := _series(panel, "clamp_", 4) if panel.stage == 2 else 0
	var fuses := _count(panel, ["insert_FS1_0", "insert_FS1_1", "insert_FS2_0", "insert_FS2_1"])
	var stoppers := _series(panel, "stop_", 20)
	var ties: int = wiring.get("hmi_ties", []).size()
	var crimped := 0
	var bypasses := 0
	for pair: Array in wires:
		crimped += int(wiring.get("crimped", {}).has(TaskWiringSetup.edge(pair[0], pair[1])))
		var a: bool = pair[0].begins_with("OP.")
		var b: bool = pair[1].begins_with("OP.")
		if a != b:
			bypasses += int(not (pair[1] if a else pair[0]).begins_with("TB."))

	var assembled: bool = bodies == 11 and rings == 10 and hmi.cap and hmi.mounted
	var ready := not evidence.is_empty()
	var parts: Dictionary = evidence.get("parts", {})
	var results: Dictionary = evidence.get("results", {})
	var hold_rule: bool = evidence.get("hold_rule", true)
	var rows: Array[Dictionary] = [
		_row("1-1", "기구 배치", 3, 3 if placed_count == 19 else 0, "%d/19개 장착" % placed_count),
		_row("1-2", "HMI·램프·스위치 부착", 2, 2 if assembled else 0,
			"본체 %d/11 · 링 %d/10 · 비상정지 캡 %s · 지지대 %s" % [bodies, rings, _status(hmi.cap), _status(hmi.mounted)]),
		_row("1-3", "덕트·찬넬 부착과 덮개 닫기", 2, 2 if frame_count == 9 and bolts == TaskPanelWork.FRAME_HOLES and covers == 6 else 0,
			"프레임 %d/9 · M4 볼트 %d/27 · 덮개 %d/6" % [frame_count, bolts, covers]),
		_row("1-4", "로봇 작업대 옆면 장착", 2, 2 if clamps == 4 else 0, "클램프 %d/4" % clamps),
		_row("2-1", "퓨즈 FS1 5A · FS2 3A", 1, 1 if fuses == 4 else 0, "%d/4개 삽입" % fuses),
		_split("2-2", "MCB 켜기", "SMPS 전원", 1, "WL1 점등", 1, parts.get("power", {}), "SMPS", "WL1", ready),
		_split("2-3", "자동에서 PB1 누르기", "PLC 전원", 2, "WL2 점등", 1, parts.get("auto_on", {}), "PLC", "WL2", ready),
		_split("2-4", "PB1 다시 누르기", "PLC 차단", 2, "WL2 소등", 1, parts.get("auto_off", {}), "PLC", "WL2", ready),
		_row("2-5", "수동에서 RL 점등 · PLC와 WL2 꺼짐", 1, int(results.get("manual", false)), _motion_note(ready)),
	]
	for item: Array in MOTOR_ITEMS:
		var part: Dictionary = parts.get(item[2], {}) if hold_rule else {}
		var row := _split(item[0], item[1], "벨트", item[3], "표시등", item[3], part, "motor", "lamps", ready)
		if not hold_rule:
			row.detail = "조건 (7) 위반 · 팩을 붙잡는 동안 벨트가 멈췄어요."
		rows.append(row)
	rows.append_array([
		_row("2-10", "PB0으로 정·역회전 정지", 2, 2 if results.get("stop_button", false) else 0, _motion_note(ready)),
		_row("3-1", "스톱퍼 지정 위치 고정", 1, 1 if placed_count == 19 and stoppers == 20 else 0, "%d/20곳 고정" % stoppers),
		_row("3-2", "전선의 압착단자", 1, 1 if not wires.is_empty() and crimped == wires.size() else 0, "%d/%d가닥 압착" % [crimped, wires.size()]),
		_row("3-3", "조작판 케이블 타이", .5, .5 if ties >= 12 else 0, "%d/12개" % ties),
		_row("3-4", "조작판 견출지", .4, .4 if TaskOperatorAssembly.label_count(hmi) == TaskOperatorAssembly.LABEL_TOTAL else 0,
			"%d/13개 부착" % TaskOperatorAssembly.label_count(hmi)),
	])
	var has_tb: bool = panel.get("tb_cover", false)
	var tucked: bool = wiring.get("hmi_band", {}).get("tucked", false)
	var time_detail := "종료 %d분 전 제출" % floori(maxf(0.0, LIMIT - elapsed) / 60.0)
	var time_points := time_bonus(LIMIT - elapsed)
	var finished := has_tb and rows.all(func(row: Dictionary) -> bool:
		return row.id == "1-4" or is_equal_approx(row.got, row.max))
	if not finished:
		time_detail = "채점 항목과 단자대 커버를 완료해야 합니다."
	elif unsafe_drill:
		time_detail = "장갑 없이 드릴을 사용했습니다."
	elif bypasses > 0:
		time_detail = "단자대를 거치지 않은 조작판 전선이 있습니다."
	elif not tucked:
		time_detail = "헬리컬 밴드를 감아 오른쪽 덕트에 넣어야 합니다."
	if not finished or unsafe_drill or bypasses > 0 or not tucked:
		time_points = 0.0
	rows.append(_row("4-1", "시간 점수", .1, time_points, time_detail))
	var totals := [0.0, 0.0, 0.0, 0.0]
	for row in rows:
		totals[int(row.id.get_slice("-", 0)) - 1] += row.got
	var conditions := [
		{"title": "(5) 단자대 커버", "ok": has_tb, "detail": _status(has_tb)},
		{"title": "옆면 클램프", "ok": clamps == 4, "detail": "%d/4곳" % clamps},
		{"title": "(11) 조작판 전선의 단자대 경유", "ok": bypasses == 0, "detail": "미경유 %d가닥" % bypasses},
		{"title": "(8) 헬리컬 밴드 및 덕트 정리", "ok": tucked, "detail": _status(tucked)},
		{"title": "(9) 드릴 사용 시 장갑", "ok": not unsafe_drill, "detail": "장갑 미착용 시도" if unsafe_drill else "미착용 기록 없음"},
	]
	var total: float = totals.reduce(func(a: float, b: float) -> float: return a + b)
	return {"rows": rows, "groups": totals, "total": roundf(total * 100.0) / 100.0,
		"conditions": conditions}

static func format_points(value: float) -> String:
	return ("%.2f" % value).rstrip("0").rstrip(".")

static func time_bonus(remaining: float) -> float:
	for item in [[1800.0, .1], [1500.0, .08], [1200.0, .06], [900.0, .04], [600.0, .02]]:
		if remaining >= item[0]:
			return item[1]
	return 0.0

static func _row(id: String, title: String, maximum: float, awarded: float, detail: String) -> Dictionary:
	return {"id": id, "title": title, "max": maximum, "got": awarded, "detail": detail}

static func _split(id: String, title: String, a: String, points_a: float, b: String, points_b: float,
		values: Dictionary, key_a: String, key_b: String, ready: bool) -> Dictionary:
	var score_a := points_a if values.get(key_a, false) else 0.0
	var score_b := points_b if values.get(key_b, false) else 0.0
	var detail := "%s %s/%s · %s %s/%s" % [a, score_a, points_a, b, score_b, points_b] if ready else _motion_note(false)
	return _row(id, title, points_a + points_b, score_a + score_b, detail)

static func _count(state: Dictionary, keys: Array) -> int:
	return keys.filter(func(key: String) -> bool: return state.get(key, false)).size()

static func _series(state: Dictionary, prefix: String, count: int) -> int:
	var total := 0
	for i in range(count):
		total += int(state.get(prefix + str(i), false))
	return total

static func _status(value: bool) -> String:
	return "완료" if value else "미완료"

static func _motion_note(ready: bool) -> String:
	return "가상 회로 동작 결과" if ready else "전원·컨베이어 외부선과 플러그를 준비해야 합니다."
