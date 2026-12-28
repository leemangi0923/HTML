extends SceneTree

var failed := false
var app: Node3D
var capture_prefix := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	capture_prefix = OS.get_environment("TASK2_CAPTURE_PREFIX")
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await physics_frame
	await physics_frame
	_key(KEY_4)
	var wood_point: Vector2 = app.orbit.unproject_position(TaskWorkshopPreparation.ITEMS.wood[2])
	var wood_click := InputEventMouseButton.new()
	wood_click.button_index = MOUSE_BUTTON_LEFT
	wood_click.position = wood_point
	wood_click.pressed = true
	root.push_input(wood_click, true)
	wood_click = wood_click.duplicate()
	wood_click.pressed = false
	root.push_input(wood_click, true)
	_check(app.zone == "all" and app.preparation.placed.has("wood"), "A screen click places the wood from the initial overview")
	var boundary: StaticBody3D = app.room.get_node("SouthBoundary")
	_check(bool(app.walk.collision_mask & boundary.collision_layer), "The invisible boundary still stops the player")
	_key(KEY_2)
	_check(app.preparation.held == "opplate" and app.hotbar.selected == 1, "Number keys hold the corresponding material")
	_check(app.preparation.place("robot", Vector3(1.87, .86, -1.24)), "The selected material can be placed normally")
	_key(KEY_1)
	var distance: float = app.orbit.distance
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_check(app.preparation.held == "opkit" and app.hotbar.selected == 2,
		"Wheel selection skips the material already placed")
	_check(is_equal_approx(app.orbit.distance, distance), "Changing hotbar slot does not zoom the camera")
	_wheel(MOUSE_BUTTON_WHEEL_UP, true)
	_check(app.orbit.distance < distance and app.preparation.held == "opkit", "Ctrl-wheel zooms without changing the held material")
	_key(KEY_1)
	app.preparation.restore({})
	app._open_zone("all")
	await physics_frame
	await physics_frame
	_check(app.mode == "room" and root.get_camera_3d() == app.orbit, "The main scene starts with the workshop overview")
	await _capture("overview")
	var angle: float = app.orbit.yaw
	var orbit_motion := InputEventMouseMotion.new()
	orbit_motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	orbit_motion.relative = Vector2(24, -11)
	orbit_motion.position = Vector2(640, 360)
	root.push_input(orbit_motion, true)
	_check(not is_equal_approx(app.orbit.yaw, angle), "Right-button movement orbits around the focused zone")
	app.orbit.yaw = PI
	app.orbit.update_transform()
	app._update_visible_geometry()
	_check(not app.room.wall_north.visible, "The outside view clears the wall but retains its body")
	_key(KEY_0)
	_check(app.room.wall_north.visible, "Returning inside the view restores the wall")
	_key(KEY_7, true)
	_check(app.zone == "floor" and app.orbit.target == TaskWorkshopRoom.ZONES.floor, "Floor shortcut focuses the preparation board")
	_key(KEY_8, true)
	_check(app.zone == "top", "Robot top shortcut changes the focused zone")
	_key(KEY_9, true)
	_check(not app.room.has_node("ControllerGuard"), "The workshop has no external controller guard")
	var left: MeshInstance3D = app.room.get_node("PanelMountUpright0")
	var right: MeshInstance3D = app.room.get_node("PanelMountUpright1")
	var table: Rect2 = app.room.supports.robot.bounds
	_check(is_equal_approx((left.global_position.x + right.global_position.x) * .5, 1.59),
		"The mounting rails retain the original lateral position to the right")
	for member: MeshInstance3D in [left, right, app.room.get_node("PanelMountCrossrail0"), app.room.get_node("PanelMountCrossrail1")]:
		var depth := member.global_position.z
		_check(depth > table.get_center().y and depth < table.get_center().y + .16,
			"Every mounting rail sits slightly in front of the tabletop depth midpoint")
	_check(app.room.controller_service_bay.visible and not app.room.keyed_cover.visible,
		"The installed controller starts with its own keyed cover removed")
	await process_frame
	var lid_click := InputEventMouseButton.new()
	lid_click.button_index = MOUSE_BUTTON_LEFT
	lid_click.position = app.keyed_cover_button.get_global_rect().get_center()
	lid_click.pressed = true
	root.push_input(lid_click, true)
	lid_click = lid_click.duplicate()
	lid_click.pressed = false
	root.push_input(lid_click, true)
	_check(app.room.keyed_cover.visible and not app.room.controller_service_bay.visible,
		"The dock previews the controller's own keyed cover")
	_key(KEY_K)
	_check(app.room.controller_service_bay.visible and not app.room.keyed_cover.visible, "K returns to the installed open bay")
	await _capture("side")
	_key(KEY_K)
	_key(KEY_8, true)
	_check(app.room.controller_service_bay.visible and not app.room.keyed_cover.visible,
		"Changing zones returns the controller to its installed open configuration")

	_key(KEY_6, true)
	var bench: Node3D = app.bench
	_check(bench.station_enabled and root.get_camera_3d() == bench.camera, "Workstation opens the precise wiring camera")
	_key(KEY_4)
	var center: Vector3 = bench.plate.to_global(bench.ports["TB.1.t"].screw)
	var cursor: Vector2 = bench.camera.unproject_position(center)
	_check(cursor.distance_to(root.get_visible_rect().size / 2.0) < 1.0, "Translated station focuses the terminal in the view center")
	_key(KEY_E)
	_key(KEY_F)
	_key(KEY_5)
	_key(KEY_E)
	_key(KEY_F)
	_check(bench.state.conducts("TB.1.b", "R1.13"), "The wiring tool still works inside the room")
	_key(KEY_0)
	_key(KEY_V)
	_check(app.drawing.visible and app.drawing.conducts, "The drawing reflects the existing wiring")
	app.drawing.chart.zoom_by(1.25)
	_check(app.drawing.chart.scale_factor > 1.0, "The drawing zooms separately")
	app.drawing.chart.reset_view()
	await _capture("drawing")
	_key(KEY_ESCAPE)
	_key(KEY_6, true)
	_check(bench.selected == "R1.13" and bench.state.conducts("TB.1.b", "R1.13"), "Leaving precise mode preserves view selection and wiring")

	_key(KEY_TAB)
	_check(app.mode == "walk" and root.get_camera_3d() == app.walk.camera, "Tab opens the first-person camera")
	_check(app.reticle.get_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 0.01,
		"The displayed reticle and first-person picking ray use the same center")
	var start: Vector3 = app.walk.position
	Input.action_press("workshop_forward")
	await _ticks(14)
	Input.action_release("workshop_forward")
	_check(app.walk.position.distance_to(start) > 0.20, "WASD moves the first-person body")
	_key(KEY_C)
	await _ticks(15)
	_check(app.walk.crouched and app.walk.camera.position.y < 1.13, "C reduces both body and eye height")
	_key(KEY_C)
	_check(not app.walk.crouched, "The player stands in open space")
	await _ticks(13)
	app.walk.position = Vector3(-1.33, 0.02, -0.24)
	app.walk.aim_at(TaskWorkshopRoom.BENCH_ORIGIN)
	_key(KEY_E)
	_check(app.mode == "bench", "Approaching and aiming at the workbench opens precise mode")
	_key(KEY_TAB)
	await _capture("walk")
	var before_collision: Vector3 = app.walk.position
	Input.action_press("workshop_forward")
	await _ticks(48)
	Input.action_release("workshop_forward")
	_check(app.walk.position.z < before_collision.z and app.walk.position.z >= -0.47, "Table collision stops walking through its edge")
	_key(KEY_ESCAPE)

	_key(KEY_7, true)
	var panel: StaticBody3D = app.room.parts[0]
	var original: Vector3 = panel.global_position
	_check(app.carry.pick(_above(original)), "Ray picks up the practice plate")
	_key(KEY_8, true)
	_check(app.carry.held == panel, "Changing the viewed zone preserves the held material")
	_check(not app.carry.drop(_above(Vector3(0.62, 0.86, -1.16))), "The plate rejects the non-preparation robot surface")
	_key(KEY_ESCAPE)
	_check(app.carry.held == null and panel.global_position == original and panel.visible, "Cancel restores the original part and collision")
	await _ticks(2)

	var conveyor: StaticBody3D = app.room.parts[1]
	var conveyor_start: Vector3 = conveyor.global_position
	_check(app.carry.pick(_above(conveyor_start)), "Ray picks up the conveyor on the upper surface")
	_check(not app.carry.drop(_above(Vector3(-1.46, 0.053, 1.07))), "The conveyor cannot overlap the practice plate")
	_check(not app.carry.drop(_above(Vector3(-0.59, 0.053, 1.04))), "The complete footprint must fit within the board")
	var board_target := Vector3(-0.94, 0.053, 0.65)
	_check(app.carry.drop(_above(board_target)), "The conveyor can be set on the wooden board")
	_check(conveyor.global_position.distance_to(board_target) < 0.0001, "Placement uses the hit surface height")
	_key(KEY_7, true)
	await _capture("floor")
	_key(KEY_Z)
	_check(conveyor.global_position.distance_to(conveyor_start) < 0.0001, "Undo returns the conveyor to its original support")
	await _ticks(2)
	_check(app.carry.pick(_above(conveyor_start)), "The conveyor can be picked up again")
	var conveyor_floor := Vector3(0.70, 0, 1.25)
	_check(app.carry.drop(_above(conveyor_floor)), "The conveyor can be placed on the floor")
	await _ticks(2)
	_check(app.carry.pick(_above(conveyor_floor)), "The conveyor can be picked up from the floor")
	_check(app.carry.drop(_above(Vector3(-0.86, 0.729, -0.80))), "The conveyor can be placed on the wiring desk")
	await _ticks(2)
	var cord: StaticBody3D = app.room.parts[2]
	_check(app.carry.pick(_above(cord.global_position)), "The power cable can be picked up on the floor")
	_check(app.carry.drop(_above(Vector3(1.45, 0, 1.35))), "The power cable can be placed on a free floor area")
	await _ticks(2)
	_check(app.carry.pick(_above(cord.global_position)), "The power cable can be picked up again")
	_check(app.carry.drop(_above(Vector3(-1.00, 0.053, 1.42))), "The power cable can be placed on the wooden board")

	print("Stage Two: ", "FAILED" if failed else "PASS")
	quit(1 if failed else 0)

func _above(at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at - Vector3.UP * 0.09, 3)
	return app.room.get_world_3d().direct_space_state.intersect_ray(ray)

func _key(code: Key, alt := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.alt_pressed = alt
	root.push_input(event, true)
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	root.push_input(released, true)

func _wheel(button: MouseButton, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = Vector2(639, 360)
	event.pressed = true
	event.ctrl_pressed = ctrl
	root.push_input(event, true)

func _ticks(count: int) -> void:
	for i in range(count):
		await physics_frame

func _capture(label: String) -> void:
	var only := OS.get_environment("TASK2_CAPTURE_VIEW")
	if capture_prefix.is_empty() or (not only.is_empty() and only != label):
		return
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("%s-%s.png" % [capture_prefix, label]) == OK, "Captured " + label)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)
