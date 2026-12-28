class_name TaskFaultCases
extends RefCounted

const SOURCE := "res://data/task_faults.json"
const HINT_LIMITS := {"study": 4, "intro": 3, "challenge": 2, "rank": 0}
const EXTRA_CHECKS := {"servo": "서보 드라이버 전원", "auto_return": "SS 자동 복귀 후 수동 표시·벨트 꺼짐"}

var cases: Array
var pairs: Array

func _init() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	cases = data.scenarios
	pairs = data.pairs
	# Normalize JSON numbers once so case IDs use the same type as the UI and deck.
	for pair: Array in pairs:
		for i in range(pair.size()):
			pair[i] = int(pair[i])

func pool(kind: String) -> Array:
	if kind == "challenge":
		return pairs
	var singles := []
	for i in range(cases.size()):
		singles.append([i])
	return singles

func apply_to(healthy: Dictionary, ids: Array) -> Dictionary:
	var state := healthy.duplicate(true)
	var station: Dictionary = state.check
	for id: int in ids:
		var fault: Dictionary = cases[id]
		match fault.change:
			"fuse":
				state.panel.burnt_FS1_0 = true
			"wire":
				var key := TaskWiringSetup.edge(fault.where[0], fault.where[1])
				station.wires = station.wires.filter(func(pair: Array) -> bool: return TaskWiringSetup.edge(pair[0], pair[1]) != key)
			"swap":
				for pair: Array in station.wires:
					if pair[0] == "CV.FR":
						pair[1] = fault.where[1]
					elif pair[0] == "CV.BR":
						pair[1] = fault.where[0]
			"timer":
				station.timing.T3 = 3.0
	var wiring := TaskWiringSetup.new()
	wiring.restore(station.wiring, station.wires)
	wiring.remove_unused(station.wires)
	for pair: Array in station.wires:
		wiring.crimped[TaskWiringSetup.edge(pair[0], pair[1])] = true
	station.wiring = wiring.snapshot()
	station.review = {}
	station.checks = {}
	return state

static func inspect(wires: Array, installed: Dictionary, timing: Dictionary) -> Array[String]:
	var evaluator := TaskOperationReview.new()
	var review := evaluator.run(wires, installed, true, timing)
	var issues: Array[String] = []
	for id in TaskOperationReview.LABELS:
		if not review.get(id, false):
			issues.append(TaskOperationReview.LABELS[id])
	for id in EXTRA_CHECKS:
		if not evaluator.diagnostics.get(id, false):
			issues.append(EXTRA_CHECKS[id])
	return issues
