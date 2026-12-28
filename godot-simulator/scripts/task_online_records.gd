class_name TaskOnlineRecords
extends Node

signal changed

const URL := "https://yljvxdqocewwaqvlfuds.supabase.co"
const PUBLIC_KEY := "sb_publishable_npaipGocfSDU2YX_bYLIAQ_Qda_WkRH"
const AUTH_SIGNUP := "/auth/v1/signup"
const AUTH_REFRESH := "/auth/v1/token?grant_type=refresh_token"
const LEADERBOARD := "/rest/v1/rpc/task1_leaderboard"
const SUBMIT := "/rest/v1/rpc/task1_submit_record"
const LIMIT := 512 * 1024
const MAX_PENDING := 100

var slot := "user://task1-online-records-v1.json"
var data := {"version": 1, "enabled": false, "session": {}, "pending": []}
var boards := {}
var loading := {}
var sending := false
var message := ""
var records: TaskLocalRecords
var retry := Timer.new()
var transport: Callable
var generation := 0

func setup(store: TaskLocalRecords) -> void:
	records = store
	records.result_saved.connect(enqueue)
	retry.one_shot = true
	add_child(retry)
	retry.timeout.connect(sync)
	var error := BenchWorkspaceSave.read_checked(slot, _read, LIMIT)
	if error not in [OK, ERR_FILE_NOT_FOUND]:
		message = "온라인 설정을 읽지 못했습니다. 기기 내 기록은 사용할 수 있어요."
	_schedule(30.0)

func set_enabled(enabled: bool) -> bool:
	var next := data.duplicate(true)
	next.enabled = enabled
	var stored := _write(next)
	# Honor opting out for this app session even if the disk write fails.
	if not enabled:
		data.enabled = false
	if stored or not enabled:
		generation += 1
		retry.stop()
		boards.clear()
		if enabled:
			_schedule(.25)
	if stored:
		message = "온라인 사용을 켰어요." if enabled else "온라인 사용을 껐어요. 대기 기록은 기기에 보관합니다."
	changed.emit()
	return stored

func enqueue(row: Dictionary) -> bool:
	if not data.enabled:
		return false
	var entry := {
		"p_mode": row.type, "p_run_id": row.id, "p_name": row.profile,
		"p_elapsed_ms": roundi(row.time * 1000), "p_version": "godot-" + str(ProjectSettings.get_setting("application/config/version")),
		"p_score": row.score if row.type == "exam" else null,
		"p_bad": TaskLocalRecords.defects(row) if row.type == "strip" else null,
	}
	if not _valid_entry(entry):
		_tell("온라인 등록 범위를 벗어난 기록입니다. 기기 내 기록은 저장돼요.")
		return false
	if data.pending.any(func(item: Dictionary) -> bool: return item.p_run_id == entry.p_run_id):
		return true
	if data.pending.size() >= MAX_PENDING:
		_tell("등록 대기 기록이 100개입니다. 새로고침으로 먼저 전송하세요.")
		return false
	var next := data.duplicate(true)
	next.pending.append(entry)
	var stored := _write(next)
	if stored:
		_schedule(.25)
	changed.emit()
	return stored

func load_board(mode: String, force := false) -> void:
	if not data.enabled or mode not in TaskLocalRecords.GROUPS or loading.has(mode):
		return
	if not force and boards.has(mode) and Time.get_ticks_msec() - int(boards[mode].fetched) < 15000:
		return
	var ticket := generation
	loading[mode] = true
	changed.emit()
	var reply := await _request(LEADERBOARD, {"p_mode": mode})
	loading.erase(mode)
	if ticket != generation or not data.enabled:
		changed.emit()
		return
	if not _ok(reply) or not reply.body is Array:
		_tell(_error_text(reply))
		return
	var rows: Array = []
	for row in reply.body.slice(0, 100):
		if _valid_public_row(row, mode):
			rows.append(row)
	boards[mode] = {"rows": rows, "fetched": Time.get_ticks_msec()}
	_tell("온라인 순위표를 불러왔어요.")

func sync() -> void:
	if not data.enabled or sending or data.pending.is_empty():
		return
	sending = true
	var ticket := generation
	_tell("대기 중인 기록을 등록하고 있어요.")
	var token := await _session(ticket)
	var affected := {}
	while not token.is_empty() and data.enabled and ticket == generation and not data.pending.is_empty():
		var row: Dictionary = data.pending.front()
		var reply := await _request(SUBMIT, row, token)
		if ticket != generation:
			break
		var accepted: bool = _ok(reply) and reply.body is bool and reply.body
		var invalid := _reply_has(reply, "INVALID_RECORD")
		if accepted or invalid:
			var next := data.duplicate(true)
			next.pending = next.pending.filter(func(item: Dictionary) -> bool: return item.p_run_id != row.p_run_id)
			if not _write(next):
				break
		if not accepted:
			if reply.status == 401 and not data.session.is_empty():
				var expired := data.duplicate(true)
				expired.session.expires_at = 0
				_write(expired)
			_tell(_error_text(reply))
			break
		affected[row.p_mode] = true
		if not data.pending.is_empty():
			await get_tree().create_timer(2.15).timeout
	if data.enabled and ticket == generation:
		if data.pending.is_empty() and not affected.is_empty():
			_tell("온라인 등록을 마쳤어요.")
		for mode: String in affected:
			load_board(mode, true)
	sending = false
	_schedule(30.0)
	changed.emit()

func _session(ticket: int) -> String:
	var previous: Dictionary = data.session
	var now := int(Time.get_unix_time_from_system())
	if previous.get("expires_at", 0) > now + 60:
		return previous.access_token
	var refreshing := not previous.is_empty()
	var endpoint := AUTH_REFRESH if refreshing else AUTH_SIGNUP
	var payload := {"refresh_token": previous.refresh_token} if refreshing else {}
	var reply := await _request(endpoint, payload)
	if ticket != generation or not data.enabled:
		return ""
	if not _ok(reply):
		if refreshing and reply.status in [400, 401]:
			var next := data.duplicate(true)
			next.session = {}
			_write(next)
		_tell(_error_text(reply))
		return ""
	if not reply.body is Dictionary:
		_tell("온라인 인증 응답을 확인할 수 없어요.")
		return ""
	var source: Dictionary = reply.body
	var session := {"access_token": source.get("access_token"), "refresh_token": source.get("refresh_token"),
		"expires_at": source.get("expires_at", now + 3600)}
	if not _valid_session(session):
		_tell("온라인 인증 응답을 확인할 수 없어요.")
		return ""
	var next := data.duplicate(true)
	next.session = session
	return session.access_token if _write(next) else ""

func _request(endpoint: String, payload: Dictionary, bearer := "") -> Dictionary:
	var headers := PackedStringArray(["apikey: " + PUBLIC_KEY, "Content-Type: application/json"])
	if not bearer.is_empty():
		headers.append("Authorization: Bearer " + bearer)
	if transport.is_valid():
		return await transport.call(endpoint, payload, headers)
	var request := HTTPRequest.new()
	request.timeout = 8.0
	request.max_redirects = 0
	request.body_size_limit = LIMIT
	add_child(request)
	var error := request.request(URL + endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		request.queue_free()
		return {"status": 0, "body": null}
	var result: Array = await request.request_completed
	request.queue_free()
	var status: int = result[1] if result[0] == HTTPRequest.RESULT_SUCCESS else 0
	var parser := JSON.new()
	var body: Variant = parser.data if status > 0 and parser.parse(result[3].get_string_from_utf8()) == OK else null
	return {"status": status, "body": body}

func _schedule(seconds: float) -> void:
	if data.enabled and not sending and not data.pending.is_empty():
		retry.start(seconds)

func _tell(text: String) -> void:
	message = text
	changed.emit()

static func _ok(reply: Dictionary) -> bool:
	return reply.status >= 200 and reply.status < 300

static func _reply_has(reply: Dictionary, text: String) -> bool:
	return reply.body is Dictionary and JSON.stringify(reply.body).containsn(text)

static func _error_text(reply: Dictionary) -> String:
	if reply.status == 404 or _reply_has(reply, "PGRST202"):
		return "순위 서버에 랭킹 SQL 설정이 필요합니다."
	if _reply_has(reply, "anonymous"):
		return "순위 서버에서 익명 로그인을 허용해야 합니다."
	if _reply_has(reply, "INVALID_RECORD"):
		return "형식이나 범위를 벗어난 기록이라 온라인에 등록할 수 없어요."
	if reply.status == 429 or _reply_has(reply, "RATE_LIMITED"):
		return "등록이 몰렸어요. 잠시 뒤 다시 시도합니다."
	return "온라인에 연결하지 못했어요. 기기 내 기록은 그대로입니다."

func _read(value: Variant) -> bool:
	if not _valid(value):
		return false
	data = value
	return true

func _write(next: Dictionary) -> bool:
	if BenchWorkspaceSave.write_checked(slot, next, _valid, LIMIT) != OK:
		message = "온라인 설정이나 대기 기록을 저장하지 못했어요."
		return false
	data = next
	return true

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= low and value <= high

static func _whole(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and int(value) == value

static func _valid_session(value: Variant) -> bool:
	if not value is Dictionary or not _whole(value.get("expires_at"), 0, 100000000000):
		return false
	for key in ["access_token", "refresh_token"]:
		var token: Variant = value.get(key)
		if not token is String or token.is_empty() or token.length() > 8192 or token.contains("\r") or token.contains("\n"):
			return false
	return true

static func _metrics(mode: String, elapsed_ms: Variant, score: Variant, bad: Variant) -> bool:
	match mode:
		"exam": return _whole(elapsed_ms, 1000, 12600000) and _number(score, 0, 30) and bad == null
		"strip": return _whole(elapsed_ms, 1000, 86400000) and _whole(bad, 0, 80) and score == null
		"fault": return _whole(elapsed_ms, 1000, 604800000) and score == null and bad == null
	return false

static func _valid_entry(row: Variant) -> bool:
	if not row is Dictionary or not row.get("p_mode") is String or not row.get("p_name") is String:
		return false
	if row.p_name.is_empty() or TaskLocalRecords.normalize_name(row.p_name) != row.p_name:
		return false
	var id: Variant = row.get("p_run_id")
	var version: Variant = row.get("p_version")
	return id is String and not id.is_empty() and id.length() <= 100 and version is String and version.length() <= 32 and (
		_metrics(row.p_mode, row.get("p_elapsed_ms"), row.get("p_score"), row.get("p_bad")))

static func _valid_public_row(row: Variant, mode: String) -> bool:
	if not row is Dictionary or not row.get("name") is String or row.name.is_empty() or row.name.length() > 16:
		return false
	var tag: Variant = row.get("tag")
	var date: Variant = row.get("at")
	return tag is String and tag.length() == 8 and tag.is_valid_hex_number() and date is String and date.length() >= 10 and (
		_whole(row.get("place"), 1, 100) and _metrics(mode, row.get("t"), row.get("score"), row.get("bad")))

static func _valid(value: Variant) -> bool:
	if not value is Dictionary or value.get("version") != 1 or not value.get("enabled") is bool:
		return false
	var session: Variant = value.get("session")
	if not session is Dictionary or (not session.is_empty() and not _valid_session(session)):
		return false
	var pending: Variant = value.get("pending")
	if not pending is Array or pending.size() > MAX_PENDING:
		return false
	var seen := {}
	for row in pending:
		if not _valid_entry(row) or row.p_run_id in seen:
			return false
		seen[row.p_run_id] = true
	return true
