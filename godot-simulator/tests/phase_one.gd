extends SceneTree

var failed := false
var app: Node3D
var capture_prefix := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	capture_prefix = OS.get_environment("TASK1_CAPTURE_PREFIX")
	app = load("res://scenes/workbench.tscn").instantiate()
	root.add_child(app)
	app.storage.path = "user://phase-one-test-%s.json" % OS.get_process_id()
	await process_frame
	_check(app.ports.size() == 40, "Fixture has two 14-pin sockets and six TB positions")
	await _capture("workbench")

	app.camera.preset("top")
	_click("TB.1.t")
	_key(KEY_E)
	_check(app.state.inserted == ["TB.1.t"], "Pointer selection and keyboard insertion")
	_key(KEY_F)
	_click("R1.13")
	_key(KEY_E)
	_check(not app.state.conducts("TB.1.b", "R1.13"), "One unfastened end does not conduct")
	_key(KEY_F)
	_check(app.state.conducts("TB.1.b", "R1.13"), "Two tight ends conduct via the TB bridge")
	_check(app.pick_terminal(_pixel("R2.14")) == "R2.14", "Second relay stays separately selectable")
	_key(KEY_X)
	_check(app.state.inserted.size() == 2, "A tight wire cannot be removed")
	var before: Dictionary = app.state.snapshot()
	if app.cable.points.is_empty():
		quit(1)
		return
	var closest: Vector2 = app.camera.unproject_position(app.plate.to_global(app.cable.points[app.cable.points.size() / 2]))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = closest
	press.shift_pressed = true
	press.pressed = true
	root.push_input(press, true)
	_check(app.grabbing, "Wire can be grabbed independently of screw selection")
	var bend := Vector2(0.009, 0.041)
	var move := InputEventMouseMotion.new()
	move.position = app.camera.unproject_position(app.plate.to_global(Vector3(bend.x, 0.0, bend.y)))
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move, true)
	var release := press.duplicate() as InputEventMouseButton
	release.position = move.position
	release.pressed = false
	root.push_input(release, true)
	_check(not app.grabbing and app.state.bend.distance_to(bend) < 0.00001, "Release retains the new route")
	_key(KEY_Z)
	_check(app.state.snapshot() == before, "Undo restores the pre-grab state")
	var routed := Vector2(-0.016, 0.039)
	app.state.bend = routed
	app._refresh()
	var shape: PackedVector3Array = app.cable.points.duplicate()
	_key(KEY_S)
	_check(FileAccess.file_exists(app.storage.path), "User action writes the workspace")
	_key(KEY_F)
	_check(not app.state.conducts("TB.1.b", "R1.13"), "Loosening opens the connection")
	_key(KEY_L)
	_check(app.state.conducts("TB.1.b", "R1.13"), "Reload restores the fastened connection")
	_check(app.cable.points == shape, "Reload reconstructs the identical route")
	_key(KEY_S)
	_check(FileAccess.file_exists(app.storage.path + ".bak"), "Second save keeps a prior copy")

	app.plate.rotation_degrees.z = 10.0
	_check(app.pick_terminal(_pixel("TB.1.t")) == "TB.1.t", "Picking follows a tilted panel")
	_check(app.pick_terminal(_pixel("R1.13")) == "R1.13", "Relay picking follows the same coordinate space")
	_check(app.cable.points[0] == app.ports["TB.1.t"].entry and app.cable.points[-1] == app.ports["R1.13"].entry,
		"The rendered cable uses the modeled entrance anchors")
	app.plate.rotation_degrees.z = 0.0

	var unknown := '{"schema":99,"keep":"original"}'
	var file := FileAccess.open(app.storage.path, FileAccess.WRITE)
	file.store_string(unknown)
	file.close()
	var previous: Dictionary = app.state.snapshot()
	_key(KEY_L)
	_key(KEY_S)
	_check(app.state.snapshot() == previous, "Invalid load retains current work")
	_check(FileAccess.get_file_as_string(app.storage.path) == unknown, "Invalid file survives load and save attempts")
	for suffix in ["", ".bak", ".pending"]:
		if FileAccess.file_exists(app.storage.path + suffix):
			DirAccess.remove_absolute(app.storage.path + suffix)

	app._focus("R1.13")
	app.camera.target = Vector3(0.034, 0.010, 0.013)
	app.camera.distance = 0.212
	app.camera.update_transform()
	app.status = "TB.1.b ↔ R1.13 · 도통 확인"
	app._refresh_hud()
	await _capture("relay")
	app.camera.preset("top")
	app.camera.distance = 0.32
	app.camera.update_transform()
	await _capture("top")
	app.camera.preset("front")
	app.camera.pitch = 0.30
	app.camera.distance = 0.36
	app.camera.update_transform()
	await _capture("front")
	print("Stage One: ", "FAILED" if failed else "PASS")
	quit(1 if failed else 0)

func _pixel(id: String) -> Vector2:
	return app.camera.unproject_position(app.plate.to_global(app.ports[id].screw))

func _click(id: String) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = _pixel(id)
	event.pressed = true
	root.push_input(event, true)
	_check(app.selected == id, "Screen pick selects %s (selected %s, direct pick %s, pixel %s)" % [id, app.selected, app.pick_terminal(event.position), event.position])

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	root.push_input(released, true)

func _capture(name_of_view: String) -> void:
	if capture_prefix.is_empty():
		return
	for frame in range(4):
		await process_frame
	app.set_process(false)
	app.performance.text = "1280 × 720   /   검토 렌더"
	await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("%s-%s.png" % [capture_prefix, name_of_view])
	app.set_process(true)
	_check(result == OK, "Capture %s" % name_of_view)
	print("Capture %s: %s draw calls / %s polygons" % [
		name_of_view, root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])

func _check(condition: bool, description: String) -> void:
	if not condition:
		failed = true
		push_error(description)
