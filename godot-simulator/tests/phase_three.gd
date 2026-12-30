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
	_key(KEY_6, true)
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
	_check_plc_assembly()
	_check_channels()
	await _settle()
	await _capture("panel")
	for id in catalog.entries:
		for key in catalog.entries[id].ports:
			var hit := _ray_from_above(id, key)
			_check(hit.get("device") == id and hit.get("pin") == key, "Catalog port ray selects %s.%s: %s" % [id, key, hit])
	for id in ["MCB", "SMPS", "PLC", "SV", "XTB2", "TB", "R1", "T1", "FS1"]:
		_check_front_access(id)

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

	for sample in [["XTB1", "A1", "B20", 40], ["XTB2", "A1", "B25", 50]]:
		var id: String = sample[0]
		_check(catalog.entries[id].ports.size() == sample[3], "%s has the expected terminal count" % id)
		catalog.select_device(id, true)
		catalog.select_pin(sample[2])
		var contact := catalog.contact_global(id, sample[2])
		catalog.xtb_lid_button.pressed.emit()
		await _settle()
		_check(catalog.selected_pin.is_empty() and catalog.pin_list.disabled, "%s cover clears the selected terminal" % id)
		for key in sample.slice(1, 3):
			var covered := _ray_from_above(id, key)
			_check(covered.get("device") == id and covered.get("pin") == "", "%s.%s is covered" % [id, key])
		catalog.xtb_lid_button.pressed.emit()
		await _settle()
		_check(not catalog.pin_list.disabled and catalog.contact_global(id, sample[2]) == contact,
			"%s cover does not move the wiring coordinates" % id)
		for key in sample.slice(1, 3):
			_pick_top(id, key)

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
	catalog.plc_cover_button.pressed.emit()
	await _settle()
	var covered_pin := _ray_from_above("PLC", "P01")
	_check(not catalog.plc_covers_open and covered_pin.get("device") == "PLC" and covered_pin.get("pin") == "",
		"Closed terminal covers intercept a click before it reaches a screw")
	_key(KEY_2)
	await _capture("plc-closed")
	catalog.plc_cover_button.pressed.emit()
	catalog.plc_flap_button.pressed.emit()
	await _settle()
	_check(catalog.plc_covers_open and catalog.plc_flap_open and _ray_from_above("PLC", "P01").get("pin") == "P01",
		"The communications flap opens independently and opened terminal covers expose the screw rows")
	_key(KEY_1)
	await _capture("plc-open")
	catalog.plc_flap_button.pressed.emit()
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

func _check_plc_assembly() -> void:
	catalog.set_plc_covers(false)
	var footprint := AABB()
	for id in ["PLC", "POS"]:
		var anchor: Node3D = catalog.entries[id].anchor
		for node in anchor.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var current := catalog.plate.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			footprint = current if footprint == AABB() else footprint.merge(current)
	_check(footprint.size.distance_to(Vector3(.130, .065, .060)) < .00025,
		"Closed PLC and positioning card match the measured width, height and depth: %s" % footprint.size)
	var left: Node3D = catalog.entries.PLC.anchor
	var right: Node3D = catalog.entries.POS.anchor
	_check((right.position - left.position).distance_to(Vector3(.110, 0, 0)) < .00001,
		"The position card meets the PLC on the right without a gap")
	catalog.set_plc_covers(true)

func _check_channels() -> void:
	for index in range(6, 9):
		var frame: MeshInstance3D = catalog.panel_model.get_node("Frame_%d" % index)
		var rect: Rect2 = catalog.work.frame_rects[index]
		var bounds := frame.transform * frame.get_aabb()
		var target := Vector3(rect.position.x, 0.0, rect.position.y) * .001
		_check(bounds.position.distance_to(target) < .0001, "DIN rail %d starts at its placement datum" % index)
		_check(bounds.size.distance_to(Vector3(rect.size.x * .001, .0067, .035)) < .0001, "DIN rail %d keeps its mounting envelope" % index)
		_check(not _channel_web_at(frame.mesh, 30), "DIN rail %d has an open fabrication hole at 30 mm" % index)
		_check(not _channel_web_at(frame.mesh, 16) and _channel_web_at(frame.mesh, 25),
			"DIN rail %d has a real punched slot surrounded by steel" % index)

func _channel_web_at(mesh: Mesh, x_mm: float) -> bool:
	var from := Vector3(x_mm, 12, 0)
	var to := Vector3(x_mm, -1, 0)
	var triangles := mesh.get_faces()
	for i in range(0, triangles.size(), 3):
		var a := triangles[i] * 1000.0
		var b := triangles[i + 1] * 1000.0
		var c := triangles[i + 2] * 1000.0
		if Geometry3D.segment_intersects_triangle(from, to, a, b, c) != null:
			return true
	return false

func _check_front_access(id: String) -> void:
	var entry: Dictionary = catalog.entries[id]
	var anchor: Node3D = entry.anchor
	var triangles := PackedVector3Array()
	for node in anchor.find_children("*", "MeshInstance3D", true, false):
		var geometry := node as MeshInstance3D
		if not geometry.is_visible_in_tree():
			continue
		var to_device := anchor.global_transform.affine_inverse() * geometry.global_transform
		for vertex in geometry.mesh.get_faces():
			triangles.append(to_device * vertex)
	_check(not triangles.is_empty(), "%s model has visible triangles" % id)
	for key in entry.ports:
		var mm: Array = entry.ports[key].contact_mm
		var contact := Vector3(mm[0], mm[1], mm[2]) * 0.001
		# Leave room for the screw well rim or the face around a lever-type inlet.
		var from := contact + Vector3.UP * 0.025
		var to := contact + Vector3.UP * 0.0014
		_check(not _segment_hits_mesh(from, to, triangles),
			"%s.%s has clear access from the front" % [id, key])
		if entry.kind in ["tb", "relay", "timer", "fuse"]:
			var values: Array = entry.ports[key].mouth_mm
			var mouth := Vector3(values[0], values[1], values[2]) * .001
			var inward := Vector3.BACK * float(entry.ports[key].insertion_axis[2])
			var approach := .001 if entry.kind == "relay" else .003
			_check(not _segment_hits_mesh(mouth - inward * approach, mouth + inward * .002, triangles),
				"%s.%s has an open wire inlet at its defined mouth" % [id, key])

func _segment_hits_mesh(from: Vector3, to: Vector3, triangles: PackedVector3Array) -> bool:
	for i in range(0, triangles.size(), 3):
		if Geometry3D.segment_intersects_triangle(from, to, triangles[i], triangles[i + 1], triangles[i + 2]) != null:
			return true
	return false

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

func _key(code: Key, alt := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.alt_pressed = alt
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
