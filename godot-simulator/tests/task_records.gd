extends SceneTree

var app: Node3D
var records: TaskLocalRecords
var failed := false
var calls: Array[Dictionary] = []
var offline := false
var online: TaskOnlineRecords

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	records = app.records
	records.path = "user://task1-records-test.json"
	app.exam.slot = "user://task1-records-exam-test.json"
	for path: String in [records.path, app.exam.slot]:
		for suffix in ["", ".bak", ".pending"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	_check(records.set_profile("  실습생  "), "Recording profile is stored")
	var at := Time.get_unix_time_from_system() - 1000.0
	var durations := [120, 40, 50, 60, 70, 80]
	for index in range(durations.size()):
		_check(records.start_strip(at), "A physical batch timer starts")
		_check(records.stop_strip(at + durations[index]), "Stopping opens the 20-wire inspection")
		if index == 0:
			records.change_defect("len", 99)
			_check(records.data.pending.bad.len == 20, "One defect category is capped at 20")
			var disk := TaskLocalRecords.new()
			disk.path = records.path
			disk.read()
			_check(disk.data.pending.bad.len == 20 and disk.data.pending.time == 120, "Pending strip inspection survives app restart")
		_check(records.keep_strip(), "A strip batch is committed once")
		at += 130.0
	_check(records.strip_average() == 60.0 and records.all_for("strip").size() == 6, "The average uses the latest five physical batches")
	_check(records.set_prep_enabled(true), "The optional preparation timing is enabled")
	_check(TaskLocalRecords.charge_for(0, 60) == 0 and TaskLocalRecords.charge_for(1, 60) == 60
		and TaskLocalRecords.charge_for(20, 60) == 60 and TaskLocalRecords.charge_for(21, 60) == 120
		and TaskLocalRecords.charge_for(120, 60) == 360 and TaskLocalRecords.charge_for(121, 60) == 363, "Charges follow the HTML batch and after-120 boundaries")

	_key(KEY_F11)
	_check(app.strip_practice.opened(), "F11 opens the physical wire practice panel")
	await _capture("strip")
	_key(KEY_ESCAPE)

	_key(KEY_F9)
	var exam: TaskExamSession = app.exam
	exam.start_new()
	_check(exam.strip_average == 60.0 and exam.profile == "실습생", "A new exam freezes the average and nickname")
	app.training._prepare_plan()
	var empty: Dictionary = app.training.plan.at(app.training._first_step("wire"))
	_check(app._load_equipment_snapshot(empty), "Install a prepared, unwired exam test fixture")
	app._set_mode("equipment")
	var station: TaskEquipmentCheck = app.equipment
	_check(station.connect_wire("PWR.R", "TB.1.b") and exam.prep_elapsed == 0, "External power leads do not count toward the batch")
	_check(station.connect_wire("TB.1.t", "MCB.B1") and exam.prep_elapsed == 60.0, "A real internal insertion charges one batch")
	station.undo_wiring()
	_check(station.connect_wire("TB.1.t", "MCB.B1") and exam.prep_elapsed == 60.0, "Undo and reinsertion do not charge the same batch twice")
	_check(records.set_profile("다음 사용자") and records.set_prep_enabled(false), "Future exam preferences can change independently")
	exam.leave()
	exam.record = {}
	_key(KEY_F9)
	exam.resume()
	_check(exam.active and exam.prep_count == 1 and exam.strip_average == 60.0 and exam.profile == "실습생", "Exam resume keeps the charged watermark and profile")
	var id := exam.run_id
	_check(exam.submit(), "Submitting creates a local exam row")
	var graded := records.all_for("exam")
	_check(graded.size() == 1 and graded[0].id == id and graded[0].prep == 60.0 and graded[0].profile == "실습생", "The score records the original participant and applied time")
	exam.leave()
	_key(KEY_F9)
	exam.resume()
	exam.dismiss_overlay()
	exam.dismiss_overlay()
	_check(records.all_for("exam").size() == 1, "Reopening an exam result does not duplicate the ranking")

	_key(KEY_F9)
	exam.start_new()
	_check(exam.strip_average == 0.0, "Turning the option off skips the time charge on a new exam")
	exam.leave()
	records.add_result("exam", "exam-fast-low", "다음 사용자", 50, {"score": .5, "prep": 0})
	records.add_result("exam", "exam-best", "다음 사용자", 80, {"score": 28.5, "prep": 0})
	records.add_result("fault", "fault-run", "다음 사용자", 320.0)
	var best := records.best_for("exam")
	_check(best.size() == 2 and best[0].id == "exam-best", "Exam ranking uses best score per nickname before comparing time")
	_check(records.best_for("strip")[0].time == 40.0 and records.best_for("fault")[0].time == 320.0, "Strip and fault histories are comparable by their respective rules")
	_key(KEY_F11)
	app.strip_practice.tabs.select(1)
	app.strip_practice.compare_type = 1
	app.strip_practice._render()
	await _capture("rank")
	app.strip_practice.close()
	await _check_online()
	print("Task records: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _check_online() -> void:
	online = app.online_records
	online.slot = "user://task1-online-records-test.json"
	for suffix in ["", ".bak", ".pending"]:
		if FileAccess.file_exists(online.slot + suffix):
			DirAccess.remove_absolute(online.slot + suffix)
	online.transport = _reply
	await online.load_board("exam")
	await online.sync()
	_check(calls.is_empty() and online.data.pending.is_empty(), "No network calls or automatic backfill without consent")
	_check(online.set_enabled(true) and online.data.pending.is_empty(), "Opting in leaves past records private")
	offline = true
	_check(records.add_result("exam", "online-exam", "실습생", 83.125, {"score": 27.5, "prep": 0}), "Online candidates are first saved locally")
	_check(online.enqueue(records.all_for("exam")[-1]) and online.data.pending.size() == 1, "The same run only queues once")
	await online.sync()
	var persisted := online.data.duplicate(true)
	_check(persisted.pending.size() == 1 and persisted.pending[0].p_elapsed_ms == 83125,
		"A failed upload preserves the run and converts seconds to milliseconds")
	_check(persisted.session.get("refresh_token") == "fixture-refresh", "Anonymous authorization identity is reused")
	_check(BenchWorkspaceSave.read_checked(online.slot, online._read, online.LIMIT) == OK and online.data.pending.size() == 1 and online.data.pending[0].p_run_id == "online-exam",
		"An offline queue survives reopening its file")
	offline = false
	persisted.session.expires_at = 0
	_check(online._write(persisted), "Store an expired session to exercise the refresh path")
	await online.sync()
	_check(online.data.pending.is_empty() and calls.any(func(call: Dictionary) -> bool: return call.path == online.AUTH_REFRESH),
		"The next attempt refreshes authorization and drains the queue")
	_check(online.boards.exam.rows.size() == 1 and online.boards.exam.rows[0].name == "실습생",
		"Public rows are decoded and malformed rows are filtered")
	_key(KEY_F11)
	app.strip_practice.tabs.select(2)
	app.strip_practice.compare_type = 1
	app.strip_practice._render()
	await _capture("online")
	app.strip_practice.close()

	offline = true
	_check(records.add_result("fault", "online-fault", "실습생", 150), "A completed fault run joins the queue")
	await online.sync()
	_check(online.set_enabled(false), "Opt-out is saved")
	var before := calls.size()
	await online.load_board("fault", true)
	await online.sync()
	_check(records.add_result("fault", "offline-fault", "실습생", 130) and
		online.data.pending.size() == 1 and calls.size() == before,
		"Opt-out stops all calls and auto-queueing while preserving old pending work")

func _reply(path: String, body: Dictionary, headers: PackedStringArray) -> Dictionary:
	calls.append({"path": path, "body": body.duplicate(true)})
	match path:
		TaskOnlineRecords.AUTH_SIGNUP, TaskOnlineRecords.AUTH_REFRESH:
			_check(headers.size() == 2, "Authorization is not attached to anonymous signup or refresh")
			if path == TaskOnlineRecords.AUTH_REFRESH:
				_check(body.get("refresh_token") == "fixture-refresh", "Refresh uses the stored token")
			return {"status": 200, "body": {"access_token": "fixture-access", "refresh_token": "fixture-refresh",
				"expires_at": int(Time.get_unix_time_from_system()) + 3600}}
		TaskOnlineRecords.SUBMIT:
			_check(headers.has("Authorization: Bearer fixture-access"), "Submissions require the authenticated header")
			_check(body.p_version.begins_with("godot-"), "Online records identify the Godot simulator version")
			_check(body.p_mode in ["exam", "fault"] and body.p_bad == null, "The RPC receives the metrics for the chosen event")
			return {"status": 0, "body": null} if offline else {"status": 200, "body": true}
		TaskOnlineRecords.LEADERBOARD:
			_check(headers.size() == 2 and body.p_mode == "exam", "Leaderboard read uses only the public key")
			return {"status": 200, "body": [
				{"place": 1, "name": "실습생", "tag": "135acefe", "t": 83125, "score": 27.5,
					"bad": null, "at": "2026-12-26T01:11:00Z"},
				{"place": 2, "name": "범위 밖", "tag": "135aceff", "t": 1000, "score": 99, "bad": null, "at": "2026-12-26"},
			]}
	return {"status": 404, "body": null}

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func _capture(label: String) -> void:
	var prefix := OS.get_environment("TASK1_RECORDS_CAPTURE")
	if prefix.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(prefix + "-" + label + ".png")
