extends SceneTree

var app: Node3D
var station: TaskOperatorAssembly
var failed := false
var prefix := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	prefix = OS.get_environment("TASK4_CAPTURE_PREFIX")
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.preparation.restore({})
	_key(KEY_H)
	station = app.assembly
	await process_frame
	_check(app.mode == "assembly" and root.get_camera_3d() == station.camera, "H opens the operator station")
	_check(station.remaining("white") == 2 and station.remaining("ring") == 10, "Initial inventory")
	_check(not station.material_card.visible, "The material drawer starts collapsed")
	_key(KEY_Q)
	_key(KEY_4)
	_check(station.selected == "ring" and app.hotbar.selected == 3, "HMI hotbar page two can select a silver ring")
	_key(KEY_Q)
	_key(KEY_2)
	_check(station.selected == "touch", "HMI hotbar page one can select the touchscreen")
	_check(station.touch_guide.visible, "The touchscreen opening is outlined when the part is held")
	_key(KEY_3)
	_key(KEY_Q)
	_check(station.selected == "white" and app.hotbar_name.text.contains("백색 표시등"),
		"The previously held part stays visible by name on the other page")
	_key(KEY_Q)
	_click(app.left_toggle.get_global_rect().get_center())
	await process_frame
	_check(station.material_card.visible, "The drawer tab reopens the HMI inventory")
	var assembly_card := station.status_label.get_parent().get_parent() as Control
	_check(root.get_visible_rect().encloses(assembly_card.get_global_rect()), "All HMI inventory and controls fit on screen")
	await _capture("start")

	_key(KEY_F)
	_check(not station.state.mounted, "Incomplete plate cannot mount")
	_choose("ring")
	_hole("h1")
	_check(station.remaining("ring") == 10 and not _visible("Ring_h1"), "Ring requires a body")
	_choose("cap")
	_hole("h6")
	_check(station.remaining("cap") == 1, "Cap requires a fastened ring")
	_choose("touch")
	_hole("v1")
	_check(station.remaining("touch") == 1, "HMI cannot be fitted in a round hole")
	_click_drawing(Vector2(146.75, 100))
	_check(station.state.touch and _visible("TouchPanel"), "HMI inserted through the square cutout")

	_choose("red_lamp")
	_hole("h1")
	_check(not _visible("Body_h1"), "Incorrect type cannot be installed")
	_choose("white")
	_hole("h1")
	_hole("h1")
	_check(station.remaining("white") == 1, "Repeated clicks cannot consume another body")
	_hole("h2")
	_check(station.remaining("white") == 0, "Two distinct white lamp positions are filled")

	for key in TaskOperatorAssembly.HOLES:
		if key in ["h1", "h2"]:
			continue
		_choose(TaskOperatorAssembly.HOLES[key][2])
		_hole(key)
		_check(_visible("Body_" + key), "Body inserted at " + key)

	_choose("ring")
	_key(KEY_T)
	_hole("h3")
	_check(not station.front and not _visible("Ring_h3"), "Rear-side ring installation is blocked")
	_key(KEY_T)
	for key in TaskOperatorAssembly.HOLES:
		_hole(key)
	_check(station.remaining("ring") == 0 and _visible("Ring_h3"), "Every front ring is attached")
	_key(KEY_F)
	_check(not station.state.mounted, "Even with all rings, the emergency cap is required")
	_choose("cap")
	_hole("h6")
	_check(station.complete() and _visible("EmergencyCap"), "Emergency cap attaches after its ring")
	await _capture("assembled")

	_key(KEY_F)
	_check(station.state.mounted and TaskOperatorAssembly.label_count(station.state) == 0, "A complete plate can attach to the stand")
	station.labels_button.pressed.emit()
	_click_drawing(station.label_rects.h1.get_center())
	await process_frame
	_check(station.label_options.visible and root.get_visible_rect().encloses(assembly_card.get_global_rect()),
		"The HMI controls fit even with the label picker open")
	station._apply_label_option(2)
	_check(TaskOperatorAssembly.label_count(station.state) == 0, "Wrong label text is refused")
	var order := TaskOperatorAssembly.label_ids()
	for i in range(order.size()):
		_click_drawing(station.label_rects[order[i]].get_center())
		station._apply_label_option(i + 1)
	_check(station.state.labels and station.labels_3d.ss_manual.visible and station.labels_3d.ss_auto.visible
		and TaskOperatorAssembly.label_count(station.state) == 13, "All individual labels, including both SS directions, appear")
	_key(KEY_X)
	_click_drawing(station.label_rects.ss_auto.get_center())
	_check(not station.state.labels and not station.labels_3d.ss_auto.visible, "Removing one label changes the completion score")
	_key(KEY_Z)
	_check(station.state.labels and station.labels_3d.ss_auto.visible, "Undo restores the removed label")
	var older := station.state.duplicate(true)
	older.erase("label_sites")
	_check(station.valid_state(older), "Older operator snapshots remain valid")
	station.restore(older)
	_check(TaskOperatorAssembly.label_count(station.state) == 13, "Older completed labels become individual labels")
	_check(station.panel.position.is_equal_approx(TaskOperatorAssembly.MOUNTED_BASE), "Finished plate reaches the actual stand")
	await _capture("mounted")
	_key(KEY_X)
	_hole("h6")
	_check(_visible("EmergencyCap"), "Disassembly requires detaching from the stand")
	_key(KEY_F)
	_check(not station.state.mounted, "The plate can detach from the stand")
	_key(KEY_T)
	_hole("h6")
	_check(_visible("EmergencyCap") and _visible("Ring_h6"), "Rear-side removal is blocked")
	_key(KEY_T)
	_hole("h6")
	_check(not _visible("EmergencyCap") and _visible("Ring_h6"), "Cap comes off first")
	_hole("h6")
	_check(not _visible("Ring_h6") and _visible("Body_h6"), "Front ring comes off without the body")
	_hole("h3")
	_check(not _visible("Ring_h3") and _visible("Body_h3"), "Removing ring exposes the body")
	await _capture("ring-removed")
	_key(KEY_Z)
	_check(_visible("Ring_h3") and station.remaining("ring") == 1, "Undo restores the ring and inventory")
	_hole("h6")
	_check(not _visible("Body_h6") and station.remaining("emergency") == 1, "Body can be removed after cap and ring")
	_check(not station.labels_3d.h6.visible, "Removing a body also removes its associated label")

	_key(KEY_ESCAPE)
	_check(app.mode == "room" and app.zone == "top", "Exit returns to the robot table")
	_key(KEY_H)
	_check(app.assembly == station and not _visible("Body_h6") and _visible("Ring_h3"), "Reopening preserves progress")
	print("Stage Four operator assembly: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _choose(key: String) -> void:
	var button: Button = station.stock_buttons[key]
	_click(button.get_global_rect().get_center())
	_check(station.selected == key, "Inventory button selects " + key)

func _hole(key: String) -> void:
	var hole: Array = TaskOperatorAssembly.HOLES[key]
	_click_drawing(Vector2(hole[0], hole[1]))

func _click_drawing(draw_point: Vector2) -> void:
	var offset := draw_point - TaskOperatorAssembly.DRAWING_CENTER
	var at := station.panel.to_global(Vector3(offset.x, -offset.y, 0) * 0.001)
	_click(station.camera.unproject_position(at))

func _click(pixel: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	var released := event.duplicate() as InputEventMouseButton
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

func _visible(part: String) -> bool:
	return station.panel.get_node(part).visible

func _capture(view: String) -> void:
	if prefix.is_empty():
		return
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("%s-%s.png" % [prefix, view]) == OK, "Capture " + view)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
