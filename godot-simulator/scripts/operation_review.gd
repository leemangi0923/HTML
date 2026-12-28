class_name TaskOperationReview
extends RefCounted

const STEP := .05
const HOLD_TIME := 10.0
const MAX_OVERRUN := .090
const LABELS := {
	"power": "MCB · SMPS, WL1, HMI 전원", "auto_on": "PB1 · PLC, WL2 켜기",
	"auto_off": "PB1 다시 · PLC, WL2 끄기", "manual": "SS 수동 · RL 점등",
	"forward": "S1 · 지연 뒤 정회전", "hold_forward": "정회전 중 팩 붙잡기",
	"stop_forward": "S2 · 지연 뒤 정지", "reverse": "S2 · 지연 뒤 역회전",
	"hold_reverse": "역회전 중 팩 붙잡기", "stop_reverse": "S1 · 지연 뒤 정지",
	"stop_button": "PB0 · 양방향 정지", "buzzer": "PLC 부저 출력", "emergency": "EMS · 동작 차단",
}

var circuit := TaskEquipmentCircuit.new()
var wires: Array
var installed: Dictionary
var timing: Dictionary
var plugged: bool
var pack := -1.0
var held := false
var result := {}
var parts := {}
var diagnostics := {}
var hold_rule := true

func run(conducting: Array, hardware: Dictionary, has_power: bool, settings: Dictionary) -> Dictionary:
	wires = conducting
	installed = hardware
	plugged = has_power
	timing = settings
	circuit = TaskEquipmentCircuit.new()
	result = {}
	parts = {}
	diagnostics = {}
	hold_rule = true
	pack = -1.0
	held = false
	circuit.inputs.mcb = true
	_tick()
	parts.power = {"SMPS": _matches({"SMPS": true}), "WL1": _matches({"WL1": true})}
	diagnostics.servo = _matches({"SV": true})
	_record("power", _matches({"SMPS": true, "WL1": true, "HMI": true, "PLC": false}))
	_pulse("pb1")
	parts.auto_on = {"PLC": _matches({"PLC": true}), "WL2": _matches({"WL2": true})}
	_record("auto_on", _matches({"PLC": true, "WL2": true}))
	circuit.inputs.plc_out = true
	_tick()
	_record("buzzer", _matches({"BZ": true}))
	circuit.inputs.plc_out = false
	_pulse("pb1")
	parts.auto_off = {
		"PLC": parts.auto_on.PLC and _matches({"PLC": false}),
		"WL2": parts.auto_on.PLC and _matches({"WL2": false}),
	}
	_record("auto_off", result.auto_on and _matches({"PLC": false, "WL2": false}))
	circuit.inputs.manual = true
	_tick()
	_record("manual", _matches({"RL": true, "PLC": false, "WL2": false}))
	_direction(1, "forward", "GL", "YL", TaskEquipmentCircuit.SENSOR_ONE, TaskEquipmentCircuit.SENSOR_TWO)
	_direction(-1, "reverse", "YL", "GL", TaskEquipmentCircuit.SENSOR_TWO, TaskEquipmentCircuit.SENSOR_ONE)
	var stops := true
	for from in [TaskEquipmentCircuit.SENSOR_ONE, TaskEquipmentCircuit.SENSOR_TWO]:
		_start(from)
		var start_time := _wait_until(func() -> bool: return circuit.belt_direction() != 0, 5.0)
		_wait(.5)
		circuit.inputs.pb0 = true
		_tick()
		var stopped := _matches({"FR": false, "BR": false, "GL": false, "YL": false, "RL": true})
		circuit.inputs.pb0 = false
		_wait(2.0)
		stops = stops and start_time >= 0 and stopped and _matches({"FR": false, "BR": false, "GL": false, "YL": false})
	_record("stop_button", stops)
	_start(TaskEquipmentCircuit.SENSOR_ONE)
	var running := _wait_until(func() -> bool: return circuit.belt_direction() == 1, 5.0) >= 0
	circuit.inputs.emergency = true
	_tick()
	_record("emergency", running and _matches({"FR": false, "BR": false, "BZ": false}))
	pack = -1.0
	circuit.inputs.emergency = false
	circuit.inputs.manual = false
	_tick()
	diagnostics.auto_return = _matches({"RL": false, "PLC": false, "FR": false, "BR": false})
	return result.duplicate()

func _direction(direction: int, id: String, lamp: String, other: String, from: float, to: float) -> void:
	_start(from)
	var elapsed := _wait_until(func() -> bool: return circuit.belt_direction() != 0, 5.0)
	var running := circuit.belt_direction() == direction
	var expected_signals := {"FR": direction == 1, "BR": direction == -1}
	var expected_lamps := {lamp: true, other: false}
	parts[id] = {
		"motor": running and elapsed >= .8 and elapsed <= 3.5 and _matches(expected_signals),
		"lamps": running and _matches(expected_lamps),
	}
	_record(id, parts[id].motor and parts[id].lamps)
	var mid := (from + to) / 2.0
	var reached := _wait_until(func() -> bool: return (pack - mid) * direction >= 0 or pack < 0 or circuit.belt_direction() != direction, 6.0)
	held = true
	var holds_motor := running and reached >= 0 and pack >= 0 and circuit.belt_direction() == direction
	var lamp_during_hold := _matches({lamp: true})
	for i in range(roundi(HOLD_TIME / STEP)):
		if not holds_motor:
			break
		_tick(STEP)
		holds_motor = circuit.belt_direction() == direction
		lamp_during_hold = lamp_during_hold and _matches({lamp: true})
	held = false
	if running and not holds_motor:
		hold_rule = false
	var holding := holds_motor and lamp_during_hold
	_record("hold_" + id, holding)
	var stopped := _wait_until(func() -> bool: return pack < 0 or circuit.belt_direction() == 0, 8.0) if holding else -1.0
	var over := (pack - to) * direction
	var in_range := pack >= 0 and over >= -.0001 and over <= MAX_OVERRUN + .0001
	var stopped_motor := _matches({"FR": false, "BR": false})
	var lamp_off := _matches({lamp: false})
	_wait(2.0)
	parts["stop_" + id] = {
		"motor": stopped >= 0 and in_range and stopped_motor and _matches({"FR": false, "BR": false}),
		"lamps": stopped >= 0 and pack >= 0 and lamp_off,
	}
	_record("stop_" + id, parts["stop_" + id].motor and parts["stop_" + id].lamps)

func _start(at: float) -> void:
	pack = -1.0
	held = false
	_tick()
	_wait(1.5)
	pack = at
	_tick()

func _pulse(key: String) -> void:
	circuit.inputs[key] = true
	_tick()
	circuit.inputs[key] = false
	_tick()

func _wait(seconds: float) -> void:
	for i in range(roundi(seconds / STEP)):
		_tick(STEP)

func _wait_until(condition: Callable, seconds: float) -> float:
	for i in range(roundi(seconds / STEP) + 1):
		if condition.call():
			return i * STEP
		_tick(STEP)
	return -1.0

func _tick(delta := 0.0) -> void:
	pack = circuit.advance_pack(pack, delta, held)
	circuit.set_pack(pack)
	circuit.evaluate(wires, installed, plugged, delta, timing)

func _matches(expected: Dictionary) -> bool:
	if not circuit.issue.is_empty():
		return false
	for signal_name in expected:
		if circuit.outputs.get(signal_name, false) != expected[signal_name]:
			return false
	return true

func _record(id: String, passed: bool) -> void:
	result[id] = passed
