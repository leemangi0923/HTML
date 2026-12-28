class_name TaskEquipmentCircuit
extends RefCounted

const RELAYS := ["R1", "R2", "R3", "R4", "R5", "R6"]
const TIMERS := ["T1", "T2", "T3"]
const LAMPS := ["WL1", "WL2", "RL", "GL", "YL"]
const BELT_LENGTH := .50
const BELT_SPEED := .10
const SENSOR_ONE := .16
const SENSOR_TWO := .34
const SENSOR_RADIUS := .020001

var inputs := {"mcb": false, "manual": false, "pb1": false, "pb0": false, "emergency": false,
	"s1": false, "s2": false, "plc_out": false}
var outputs: Dictionary = {}
var contacts: Dictionary = {}
var timers: Dictionary = {}
var issue := ""
var meter_ac_available := false
var meter_dc_available := false
var roots: Dictionary = {}
var reference: Dictionary

func _init() -> void:
	reference = JSON.parse_string(FileAccess.get_file_as_string("res://data/test_circuit.json"))
	for id in RELAYS:
		contacts[id] = false
	for id in TIMERS:
		timers[id] = {"on": false, "elapsed": 0.0, "out": false}

func evaluate(wires: Array, installed: Dictionary, plugged: bool, dt: float, timing: Dictionary) -> void:
	for id in TIMERS:
		if timers[id].on:
			timers[id].elapsed += dt
			timers[id].out = timers[id].elapsed + 0.000001 >= timing[id]
	for attempt in range(80):
		_build_network(wires, installed, plugged)
		var smps: bool = outputs.SMPS
		var changed := false
		for id in RELAYS:
			var energized: bool = installed.get("insert_" + id, false) == true and _dc(id + ".13", id + ".14", smps)
			if contacts[id] != energized:
				contacts[id] = energized
				changed = true
		for id in TIMERS:
			var on: bool = installed.get("insert_" + id, false) == true and smps and issue.is_empty() and (
				_same(id + ".7", "SMPS.V1") and _same(id + ".2", "SMPS.G1"))
			if timers[id].on != on:
				timers[id] = {"on": on, "elapsed": 0.0, "out": on and timing[id] <= 0.0}
				changed = true
		if not changed:
			_publish_dc(smps)
			return
	issue = "릴레이 접점이 안정되지 않습니다."
	outputs.clear()

func _build_network(wires: Array, installed: Dictionary, plugged: bool) -> void:
	roots.clear()
	outputs.clear()
	issue = ""
	meter_dc_available = false
	for wire in wires:
		_join(wire[0], wire[1])
	for index in range(1, 41):
		_join("TB.%d.t" % index, "TB.%d.b" % index)
	_join("SMPS.V1", "SMPS.V2")
	_join("SMPS.G1", "SMPS.G2")

	var r_in := _same("PWR.R", "MCB.B1") or _same("PWR.R", "MCB.T1")
	var t_in := _same("PWR.T", "MCB.B2") or _same("PWR.T", "MCB.T2")
	var grounded := _same("PWR.E", "TB.3.b") and not _same("PWR.E", "PWR.R") and not _same("PWR.E", "PWR.T")
	if inputs.mcb and installed.get("MCB", false):
		_join("MCB.T1", "MCB.B1")
		_join("MCB.T2", "MCB.B2")
	for holder in ["FS1", "FS2"]:
		if installed.get(holder, false):
			for pole in range(2):
				var fuse := "%s_%d" % [holder, pole]
				if installed.get("insert_" + fuse, false) and not installed.get("burnt_" + fuse, false):
					_join("%s.T%d" % [holder, pole + 1], "%s.B%d" % [holder, pole + 1])
	for id in RELAYS:
		if installed.get("insert_" + id, false):
			for pole in range(4):
				_join("%s.%d" % [id, pole + 9], "%s.%d" % [id, pole + (5 if contacts[id] else 1)])
	for id in TIMERS:
		if installed.get("insert_" + id, false):
			if timers[id].on:
				_join(id + ".1", id + ".3")
			_join(id + ".8", id + (".6" if timers[id].out else ".5"))
	_switch("PB1", inputs.pb1)
	_switch("PB0", inputs.pb0)
	_switch("SS", not inputs.manual)
	_switch("EMS", inputs.emergency)
	if plugged and _same("PWR.R", "PWR.T"):
		issue = "가상 전원 회로 단락"
	elif plugged and inputs.mcb and not (r_in and t_in and grounded):
		issue = "가상 전원 케이블의 세 연결점을 확인하세요."
	meter_ac_available = plugged and r_in and t_in and grounded and issue.is_empty()
	var ac_ready: bool = meter_ac_available and not inputs.emergency
	outputs.SMPS = ac_ready and _opposite("SMPS.L", "SMPS.N", "PWR.R", "PWR.T")
	outputs.PLC = ac_ready and _opposite("PLC.L", "PLC.N", "PWR.R", "PWR.T")
	outputs.SV = ac_ready and _opposite("SV.L1", "SV.L3", "PWR.R", "PWR.T") and _opposite("SV.C1", "SV.C2", "PWR.R", "PWR.T")
	if outputs.PLC and inputs.plc_out:
		for output in reference.outputs:
			_join(output[0], output[1])
	if outputs.SMPS and _same("CV.S-", "SMPS.G1"):
		for sensor in ["s1", "s2"]:
			if inputs[sensor]:
				_join("CV.S+", "CV." + sensor.to_upper())
	if outputs.SMPS and _same("SMPS.V1", "SMPS.G1"):
		issue = "가상 직류 회로 단락"
	if outputs.SMPS:
		for terminal in ["SMPS.V1", "SMPS.G1"]:
			if _same(terminal, "PWR.R") or _same(terminal, "PWR.T"):
				issue = "가상 교류·직류 회로가 섞였습니다."

func _publish_dc(smps: bool) -> void:
	var valid := smps and issue.is_empty()
	meter_dc_available = valid
	outputs.HMI = valid and _same("OP.HMI.+", "SMPS.V1") and _same("OP.HMI.-", "SMPS.G1")
	for id in LAMPS:
		outputs[id] = _dc("OP." + id + ".+", "OP." + id + ".-", smps)
	outputs.BZ = _dc("OP.BZ.1", "OP.BZ.2", smps)
	for direction in ["FR", "BR"]:
		outputs[direction] = valid and _same("CV.S-", "SMPS.G1") and _same("CV." + direction, "SMPS.V1")
	if outputs.FR and outputs.BR:
		issue = "컨베이어에 정·역회전 신호가 동시에 들어왔습니다."
		outputs.FR = false
		outputs.BR = false

func set_pack(position: float) -> void:
	inputs.s1 = position >= 0 and absf(position - SENSOR_ONE) <= SENSOR_RADIUS
	inputs.s2 = position >= 0 and absf(position - SENSOR_TWO) <= SENSOR_RADIUS

func belt_direction() -> int:
	return int(outputs.get("FR", false)) - int(outputs.get("BR", false))

func advance_pack(position: float, delta: float, held: bool) -> float:
	if position < 0 or held:
		return position
	var next := position + belt_direction() * delta * BELT_SPEED
	return next if next >= 0 and next <= BELT_LENGTH else -1.0

func meter_read(red: String, black: String) -> String:
	if not inputs.mcb:
		return "도통 0Ω" if has_continuity(red, black) else "∞ 안 이어짐"
	if _same(red, black):
		return "0 V"
	if meter_ac_available and _opposite(red, black, "PWR.R", "PWR.T"):
		return "AC 220 V"
	if meter_dc_available:
		if _same(red, "SMPS.V1") and _same(black, "SMPS.G1"):
			return "DC 24 V"
		if _same(red, "SMPS.G1") and _same(black, "SMPS.V1"):
			return "DC −24 V"
	return "0 V"

func has_continuity(a: String, b: String) -> bool:
	return a != b and _same(a, b)

func _dc(a: String, b: String, smps: bool) -> bool:
	return smps and issue.is_empty() and _opposite(a, b, "SMPS.V1", "SMPS.G1")

func _opposite(a: String, b: String, positive: String, negative: String) -> bool:
	return (_same(a, positive) and _same(b, negative)) or (_same(a, negative) and _same(b, positive))

func _switch(id: String, pressed: bool) -> void:
	var prefix := "OP." + id
	_join(prefix + (".3" if pressed else ".1"), prefix + (".4" if pressed else ".2"))

func _same(a: String, b: String) -> bool:
	return _root(a) == _root(b)

func _root(port: String) -> String:
	var root := port
	while roots.has(root):
		root = roots[root]
	while roots.has(port):
		var next: String = roots[port]
		roots[port] = root
		port = next
	return root

func _join(a: String, b: String) -> void:
	var first := _root(a)
	var second := _root(b)
	if first != second:
		roots[first] = second
