class_name TaskLocalRecords
extends RefCounted

signal result_saved(row: Dictionary)

const LIMIT := 1024 * 1024
const WIRE_COUNT := 20
const SET_COUNT := 6
const GROUPS := ["strip", "exam", "fault"]
const DEFECTS := {
	"len": "벗긴 길이가 단자 8mm와 맞지 않음",
	"cut": "심선이 잘리거나 흩어짐",
	"crimp": "압착 뒤 구리선이 보이거나 피복이 물림",
	"pull": "당기면 빠짐",
}

var path := "user://task1-local-records-v1.json"
var data := {"version": 1, "profile": "게스트", "prep_enabled": true, "running": {}, "pending": {}, "rows": []}
var error := ""

func read() -> void:
	var result := BenchWorkspaceSave.read_checked(path, _read_data, LIMIT)
	error = "" if result in [OK, ERR_FILE_NOT_FOUND] else "기기 내 기록을 읽지 못했습니다. 기존 파일은 보존됩니다."

func _read_data(saved: Variant) -> bool:
	if not _valid(saved):
		return false
	data = saved
	return true

func _write(next: Dictionary) -> bool:
	var result := BenchWorkspaceSave.write_checked(path, next, _valid, LIMIT)
	error = "" if result == OK else "기록 저장 실패 · %s" % error_string(result)
	if result != OK:
		return false
	data = next
	return true

static func new_id() -> String:
	return "%d-%d-%d" % [int(Time.get_unix_time_from_system() * 1000), Time.get_ticks_usec(), randi()]

static func normalize_name(raw: String) -> String:
	var chars := PackedStringArray()
	for i in range(raw.length()):
		var code := raw.unicode_at(i)
		if code >= 32 and code != 127:
			chars.append(raw[i])
	return "".join(chars).strip_edges().substr(0, 16).strip_edges()

func set_profile(value: String) -> bool:
	var clean := normalize_name(value)
	if clean.is_empty():
		error = "닉네임을 1~16자로 입력하세요."
		return false
	var next := data.duplicate(true)
	next.profile = clean
	return _write(next)

func set_prep_enabled(enabled: bool) -> bool:
	var next := data.duplicate(true)
	next.prep_enabled = enabled
	return _write(next)

func start_strip(at: float) -> bool:
	if not data.running.is_empty() or not data.pending.is_empty():
		return false
	var next := data.duplicate(true)
	next.running = {"id": new_id(), "profile": data.profile, "since": at}
	return _write(next)

func stop_strip(at: float) -> bool:
	if data.running.is_empty():
		return false
	var next := data.duplicate(true)
	var previous: Dictionary = data.running
	next.pending = {"type": "strip", "id": previous.id, "profile": previous.profile, "at": at,
		"time": maxf(.001, at - previous.since), "bad": {"len": 0, "cut": 0, "crimp": 0, "pull": 0}}
	next.running = {}
	return _write(next)

func change_defect(id: String, amount: int) -> bool:
	if data.pending.is_empty() or id not in DEFECTS:
		return false
	var next := data.duplicate(true)
	next.pending.bad[id] = clampi(int(next.pending.bad[id]) + amount, 0, WIRE_COUNT)
	return _write(next)

func discard_strip() -> bool:
	var next := data.duplicate(true)
	next.running = {}
	next.pending = {}
	return _write(next)

func keep_strip() -> bool:
	if data.pending.is_empty():
		return false
	var next := data.duplicate(true)
	var row: Dictionary = next.pending
	var added := _append(next, row)
	next.pending = {}
	if not _write(next):
		return false
	if added:
		result_saved.emit(row)
	return true

func add_result(type: String, id: String, profile: String, seconds: float, extra := {}) -> bool:
	if id.is_empty():
		return false
	var row := {"type": type, "id": id, "profile": profile, "time": maxf(.001, seconds), "at": Time.get_unix_time_from_system()}
	row.merge(extra)
	var next := data.duplicate(true)
	if not _append(next, row):
		return true
	if not _write(next):
		return false
	result_saved.emit(row)
	return true

func _append(next: Dictionary, row: Dictionary) -> bool:
	if next.rows.any(func(existing: Dictionary) -> bool: return existing.id == row.id):
		return false
	next.rows.append(row)
	if next.rows.size() > 1000:
		next.rows.pop_front()
	return true

func all_for(type: String) -> Array:
	return data.rows.filter(func(row: Dictionary) -> bool: return row.type == type)

func recent_strips() -> Array:
	return all_for("strip").slice(-5)

func strip_average() -> float:
	var rows := recent_strips()
	if rows.is_empty():
		return 0.0
	var total: float = rows.reduce(func(sum: float, row: Dictionary) -> float: return sum + row.time, 0.0)
	return total / rows.size()

static func defects(row: Dictionary) -> int:
	var total := 0
	for amount in row.get("bad", {}).values():
		total += int(amount)
	return total

func best_for(type: String) -> Array:
	var rows := all_for(type)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var comparison := compare(type, a, b)
		return a.at < b.at if comparison == 0 else comparison < 0)
	var used := {}
	var best := []
	for row: Dictionary in rows:
		if not used.has(row.profile):
			used[row.profile] = true
			best.append(row)
	return best

static func compare(type: String, first: Dictionary, second: Dictionary) -> float:
	match type:
		"exam":
			if first.score != second.score:
				return second.score - first.score
		"strip":
			var difference := defects(first) - defects(second)
			if difference != 0:
				return difference
	return first.time - second.time

static func charge_for(wires: int, average: float) -> float:
	var opened := mini(SET_COUNT, ceili(float(wires) / WIRE_COUNT))
	var extra := float(maxi(0, wires - WIRE_COUNT * SET_COUNT)) / WIRE_COUNT
	return (opened + extra) * average

func _valid(saved: Variant) -> bool:
	if not saved is Dictionary or saved.get("version") != 1 or not _name_ok(saved.get("profile")) or not saved.get("prep_enabled") is bool:
		return false
	if not saved.get("running") is Dictionary or not saved.get("pending") is Dictionary or not saved.get("rows") is Array:
		return false
	if not saved.running.is_empty() and (not saved.pending.is_empty() or not _identity(saved.running) or not _number(saved.running.get("since"), 1.0)):
		return false
	if not saved.pending.is_empty() and (saved.pending.get("type") != "strip" or not _valid_row(saved.pending)):
		return false
	if saved.rows.size() > 1000:
		return false
	var ids := {}
	for row in saved.rows:
		if not _valid_row(row) or ids.has(row.id):
			return false
		ids[row.id] = true
	return true

func _valid_row(row: Variant) -> bool:
	if not row is Dictionary or not _identity(row) or row.get("type") not in GROUPS:
		return false
	if not _number(row.get("time"), .001) or not _number(row.get("at"), 1.0):
		return false
	if row.type == "exam":
		return _number(row.get("score"), 0.0, 30.0) and _number(row.get("prep", 0.0), 0.0, row.time)
	if row.type == "strip":
		if not row.get("bad") is Dictionary or row.bad.size() != DEFECTS.size():
			return false
		for id in DEFECTS:
			var amount: Variant = row.bad.get(id)
			if not _number(amount, 0.0, WIRE_COUNT) or int(amount) != amount:
				return false
	return true

func _identity(row: Dictionary) -> bool:
	return row.get("id") is String and not row.id.is_empty() and row.id.length() <= 64 and _name_ok(row.get("profile"))

func _name_ok(name: Variant) -> bool:
	return name is String and not name.is_empty() and normalize_name(name) == name

func _number(value: Variant, minimum: float, maximum := 100000000000.0) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= minimum and value <= maximum
