extends SceneTree

var failed := false
var app: Node3D
var catalog: TaskDeviceInspection
var prefix := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	prefix = OS.get_environment("TASK3_CAPTURE_PREFIX")
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	_key(KEY_6)
	var preserved := {"schema": 1, "inserted": ["TB.1.t", "R1.13"],
		"tightened": ["TB.1.t", "R1.13"], "bend": [0.0, 0.035]}
	_check(app.bench.state.restore(preserved), "Known wiring fixture loaded")
	_key(KEY_B)
	catalog = app.catalog
	_check(catalog.active and root.get_camera_3d() == catalog.camera, "B opens the device inspection camera")
	_check(catalog.loaded and catalog.entries.size() == 19, "The panel loads all 19 device instances")
	if not catalog.loaded or catalog.entries.size() != 19:
		quit(1)
		return
	_check(catalog.width_mm == Vector2(760, 600), "The original panel dimensions are preserved")
	var port_total := 0
	for id in catalog.entries:
		var entry: Dictionary = catalog.entries[id]
		port_total += entry.ports.size()
		_check(entry.ports.size() == entry.terminal_housing.get_child_count(), "%s has one pick shape per terminal" % id)
		_check(entry.anchor.position.y > 0, "%s is mounted above the panel plane" % id)
	_check(port_total == 360, "345 original points and 15 servo points")
	await _settle()
	await _capture("panel")
	for id in catalog.entries:
		for key in catalog.entries[id].ports:
			var hit := _ray_from_above(id, key)
			_check(hit.get("device") == id and hit.get("pin") == key, "Catalog port ray selects %s.%s: %s" % [id, key, hit])

	var probes := [
		["MCB", "T2"], ["FS2", "B2"], ["SMPS", "V1"], ["PLC", "RX"],
		["R2", "14"], ["T3", "2"], ["XTB1", "A1"], ["XTB2", "B25"],
		["TB", "40.b"], ["SV", "L1"], ["SV", "PE"]
	]
	for sample in probes:
		_pick_top(sample[0], sample[1])
	_check(catalog.entries["MCB"].ports["T2"].mark == "3", "Printed terminal number is independent of the ID")
	_check(catalog.entries["SV"].ports["L1"].tool == "lever" and catalog.entries["SV"].ports["PE"].tool == "screw",
		"Servo push connector and protective-earth screw have distinct geometry")

	var target_before := catalog.contact_global("MCB", "T2")
	var old_center := catalog.plate.to_global(Vector3(.380, 0, .300))
	_key(KEY_T)
	await _settle()
	_check(catalog.panel_turns == 1 and catalog.contact_global("MCB", "T2") != target_before, "T rotates the actual board")
	_check(catalog.plate.to_global(Vector3(.380, 0, .300)).distance_to(old_center) < .00001, "Board turns around its center")
	for sample in probes:
		_pick_top(sample[0], sample[1])
	catalog.plate.rotate_object_local(Vector3.FORWARD, 0.16)
	await _settle()
	catalog.select_device("SMPS", true)
	catalog.select_pin("V1")
	_key(KEY_F)
	var smps: Dictionary = catalog.entries["SMPS"]
	_check(catalog.marker.get_parent() == smps.anchor, "Alignment guides use the device transform")
	var contact := catalog.contact_global("SMPS", "V1")
	var direction: Vector3 = smps.anchor.global_basis.y.normalized()
	_check(catalog.tool_axis.global_basis.y.normalized().dot(direction) > .999, "Tool axis follows the tilted device")
	_check(catalog.mark_ring.global_position.distance_to(contact + direction * .00145) < .00001,
		"The contact halo follows the same device-local point")
	var port: Dictionary = smps.ports["V1"]
	var mouth: Vector3 = smps.anchor.to_global(Vector3(port.mouth_mm[0], port.mouth_mm[1], port.mouth_mm[2]) * .001)
	var guide_offset: Vector3 = catalog.insertion_axis.global_basis.y * .0076
	_check(catalog.insertion_axis.global_position.distance_to(mouth + guide_offset) < .00001,
		"The cable insertion guide is aligned with the inlet")

	# Restore the standard panel pose for the close visual references.
	catalog.plate.rotation.z = 0.0
	for i in range(3):
		_key(KEY_T)
	catalog.select_device("PLC", true)
	catalog.select_pin("P2E")
	_key(KEY_1)
	await _capture("plc")
	catalog.select_device("SV", true)
	catalog.select_pin("L1")
	_check(absf(catalog.tool_axis.position.x - catalog.insertion_axis.position.x) > 0.004,
		"Servo tool approach points at the lever beside the cable inlet")
	_key(KEY_3)
	await _capture("servo")
	catalog.select_device("R2", true)
	catalog.select_pin("14")
	_key(KEY_1)
	await _capture("relay")

	_key(KEY_TAB)
	_check(app.mode == "walk", "The catalog can switch to first-person mode")
	_key(KEY_B)
	_check(app.mode == "catalog", "B returns from walking to the open catalog")
	_key(KEY_ESCAPE)
	_check(app.mode == "bench" and not catalog.active, "Leaving inspection returns to the same bench mode")
	_check(app.bench.state.conducts("TB.1.b", "R1.13"), "Inspection preserves the bench wiring")
	print("Stage Three: ", "FAILED" if failed else "PASS")
	quit(1 if failed else 0)

func _ray_from_above(id: String, key: String) -> Dictionary:
	catalog.camera.target = catalog.to_local(catalog.contact_global(id, key))
	catalog.camera.pitch = PI / 2.0
	catalog.camera.yaw = 0.0
	catalog.camera.distance = 0.28
	catalog.camera.update_transform()
	return catalog.pick_at(root.get_visible_rect().get_center())

func _pick_top(id: String, key: String) -> void:
	var hit := _ray_from_above(id, key)
	_check(hit.get("device") == id and hit.get("pin") == key, "Ray selects %s.%s (%s)" % [id, key, hit])
	var click := InputEventMouseButton.new()
	click.position = root.get_visible_rect().get_center()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click, true)
	_check(catalog.selected_device == id and catalog.selected_pin == key, "Viewport click selects %s.%s" % [id, key])
	var released := click.duplicate() as InputEventMouseButton
	released.pressed = false
	root.push_input(released, true)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	root.push_input(released, true)

func _settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame

func _capture(view: String) -> void:
	if prefix.is_empty():
		return
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("%s-%s.png" % [prefix, view]) == OK, "Capture " + view)
	print("%s: %s visible draw calls, %s visible primitives" % [view,
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])

func _check(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		push_error(what)
