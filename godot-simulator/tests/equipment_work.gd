extends SceneTree

var app: Node3D
var work: TaskPanelWork
var station: TaskEquipmentCheck
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await _test_preparation()
	_key(KEY_P)
	work = app.catalog.work
	station = app.equipment
	_check(work.active and work.state.stage == 0, "P opens the fabrication bench")
	await process_frame
	_click(app.stage_buttons[2].get_global_rect().get_center())
	_check(app.task_stage == 1 and app.stage_buttons[1].button_pressed and not app.next_step_button.visible,
		"Requesting equipment installation before fabrication keeps the fabrication stage selected")
	work.move_panel()
	_check(work.state.stage == 0, "An incomplete panel cannot move to the workbench")
	work.apply_tool("drill", TaskPanelWork.HOLES[0])
	_check(not work.state.has("drill_0"), "Drilling requires a mark and gloves")
	var at: Vector2 = work.frame_rects[0].get_center()
	var point: Vector3 = app.catalog.plate.to_global(Vector3(at.x, 0, at.y) * .001)
	_click(app.catalog.camera.unproject_position(point))
	_check(work.state.get("mark_0", false), "A real click marks a duct position")
	for i in range(work.frame_rects.size()):
		at = work.frame_rects[i].get_center()
		if i < 6:
			work.apply_tool("mark", at)
		work.apply_tool("tape", at)
		work.apply_tool("frame", at)
	var first_hole: Vector2 = work.frame_points[0]
	work.apply_tool("drill", first_hole)
	work.apply_tool("fasten", first_hole)
	_check(work.model.get_node("FrameBlank_0").visible and not work.state.get("frame_bolt_0", false),
		"A frame hole needs gloves and a bolt needs an open hole")
	work._toggle_gloves()
	work._select("drill")
	var first_pixel: Vector2 = app.catalog.camera.unproject_position(app.catalog.plate.to_global(Vector3(first_hole.x, 0, first_hole.y) * .001))
	_click(first_pixel)
	_check(work.state.get("frame_drill_0", false) and not work.model.get_node("FrameBlank_0").visible
		and not work.model.get_node("SheetBlank_0").visible, "A drill click opens both frame and steel plate holes")
	await _capture("frame-hole")
	work.undo()
	_check(work.model.get_node("FrameBlank_0").visible, "Undo restores the filled hole")
	for frame_site in work.frame_points:
		work.apply_tool("drill", frame_site)
		work.apply_tool("fasten", frame_site)
	for hole in TaskPanelWork.HOLES:
		for tool in ["measure", "drill", "fasten"]:
			work.apply_tool(tool, hole)
	_check(not app.room.parts[0].visible and not work.model.get_node("DrillBlank_0").visible,
		"The old carry sample is hidden and the drill opens the plate mesh")
	work.move_panel()
	_check(work.state.stage == 0 and work._count("frame_bolt_", TaskPanelWork.FRAME_HOLES) == 27,
		"All 27 bolts are in place and uncut junctions block transfer")
	for site in work.junction_sites:
		work.apply_tool("junction", site.get_center())
	_check(work._count("junction_", TaskPanelWork.JUNCTIONS) == 8 and not work.model.get_node("Junction_0").visible
		and work._open_at_junction(0, 20.0) and not work._open_at_junction(0, 100.0),
		"Each junction removes the correct inner wall section")
	await _capture("fabricated")
	app._update_ui()
	await process_frame
	_check(app.next_step_button.visible, "A finished sheet offers the move without opening the material tray")
	_click(app.next_step_button.get_global_rect().get_center())
	_check(work.state.stage == 1 and app.task_stage == 2, "The finished sheet moves to the workbench and advances the stage")
	var older_panel := work.state.duplicate()
	older_panel.erase("detailed")
	for key: String in older_panel.keys():
		if key.begins_with("frame_drill_") or key.begins_with("frame_bolt_") or key.begins_with("junction_"):
			older_panel.erase(key)
	_check(work.valid_state(older_panel), "Older fabrication snapshots remain valid")
	work.restore(older_panel)
	_check(work.state.stage == 1 and work._count("frame_bolt_", TaskPanelWork.FRAME_HOLES) == 27
		and work._count("junction_", TaskPanelWork.JUNCTIONS) == 8, "Completed older plates retain their workbench progress")
	for id in work.device_rects:
		work.apply_tool("device", work.device_rects[id].get_center())
	for stop in work.stopper_targets:
		work.apply_tool("stopper", stop.site)
	for id in work.inserts:
		var split: PackedStringArray = id.split("_")
		var rect: Rect2 = work.device_rects[split[0]]
		var position := rect.get_center()
		if split.size() > 1:
			position.x += -5.0 if split[1] == "0" else 5.0
		work.apply_tool("insert", position)
	_check(work.equipment_installed(), "All devices, stoppers and inserts are fitted")
	var relay_at: Vector2 = work.device_rects.R1.get_center()
	var relay_contact: Vector3 = app.catalog.contact_global("R1", "13")
	var relay_insert: Node3D = work.inserts.R1
	var relay_label: Label3D = relay_insert.find_children("*", "Label3D", true, false)[0]
	work.apply_tool("insert", relay_at)
	_check(not relay_insert.is_visible_in_tree() and not relay_label.is_visible_in_tree(),
		"Removing the relay reveals the socket and removes the attached nameplate label")
	_check(app.catalog.contact_global("R1", "13") == relay_contact and app.catalog.entries.R1.anchor.visible,
		"Relay removal keeps the socket installed at the same wiring locations")
	work.apply_tool("insert", relay_at)
	_check(relay_insert.is_visible_in_tree() and relay_label.is_visible_in_tree() and work.equipment_installed(),
		"Reinserting the relay restores the module and its label")
	var timer_at: Vector2 = work.device_rects.T1.get_center()
	var timer_contact: Vector3 = app.catalog.contact_global("T1", "2")
	var timer_insert: Node3D = work.inserts.T1
	work.apply_tool("insert", timer_at)
	_check(not timer_insert.is_visible_in_tree() and app.catalog.entries.T1.anchor.is_visible_in_tree(),
		"Removing the timer leaves just the installed socket")
	work.apply_tool("insert", timer_at)
	_check(timer_insert.is_visible_in_tree() and app.catalog.contact_global("T1", "2") == timer_contact
		and work.equipment_installed(), "Reinserting the timer preserves its socket's wiring positions")
	for i in range(6):
		work.apply_tool("cover", work.frame_rects[i].get_center())
	_check(work.model.get_node("Cover_0").visible, "Duct covers are separate visual parts")
	work.apply_tool("tb_cover", work.device_rects.TB.get_center())
	_check(work.tb_cover.visible and app.catalog.entries.TB.terminal_housing.collision_layer == 0,
		"A TB cover hides terminal access until removed")
	work.apply_tool("tb_cover", work.device_rects.TB.get_center())
	_check(not work.tb_cover.visible and app.catalog.entries.TB.terminal_housing.collision_layer == 8,
		"Removing the TB cover restores picking")
	work.move_panel()
	_check(work.state.stage == 1, "Uninspected panel cannot move to mounting")
	await _capture("devices")

	app.assembly.state.mounted = true
	app.assembly.state.touch = true
	app.assembly.state.cap = true
	for id in TaskOperatorAssembly.HOLES:
		app.assembly.state[id] = 2
	app.assembly._update_model()
	_key(KEY_I)
	_check(station.active, "I opens equipment testing")
	station._mcb()
	_check(not station.circuit.outputs.get("SMPS", false), "Power remains off without a plug and wiring")
	station._mcb()
	station._view("panel")
	await physics_frame
	_key(KEY_4)
	var prior_camera: Transform3D = app.orbit.global_transform
	_mouse_button(Vector2(637, 355), MOUSE_BUTTON_WHEEL_DOWN, true)
	_check(station.focus == "panel" and app.orbit.global_transform.is_equal_approx(prior_camera) and
		station.wire_tool.selected == TaskEquipmentCheck.REAR_TIE,
		"Switching from the meter to cable ties with the wheel preserves the panel camera")
	_key(KEY_1)
	for terminal in [["MCB", "T1"], ["FS1", "T1"]]:
		var locator := app.catalog.contact_global(terminal[0], terminal[1]) as Vector3
		_click(app.orbit.unproject_position(locator))
	_check(station.wires.size() == 1, "Two pointer-selected terminals create an internal connection")
	_check(station.live_wires.is_empty(), "Insertion alone does not conduct")
	_check(station.internal_progress() == Vector2i(1, 0), "Wiring progress separates insertion and clamping")
	_check(station.wiring.crimped.size() == 1, "Connecting a wire automatically crimps its ends")
	_key(KEY_F)
	_check(station.live_wires.is_empty(), "One clamped end does not conduct")
	_check(station.toggle_terminal("MCB.T1") and station.live_wires.size() == 1,
		"Clamping the second end makes the wire conduct")
	_check(station.internal_progress() == Vector2i(1, 1), "A fully tightened wire increments the clamped count")
	station._disconnect_selected()
	_check(station.wires.size() == 1, "A tightened wire cannot be pulled out")
	station.toggle_terminal("MCB.T1")
	_check(station.live_wires.is_empty(), "Releasing a screw opens the circuit")
	station.undo_wiring()
	_check(station.live_wires.size() == 1, "Undo restores the clamp and electrical connection")
	await _test_duct_dress()
	await _test_external_endpoint_input()
	station.use_reference()
	_check(station.wires.size() == 131 and station.live_wires.size() == 131, "The reference is fitted with both ends clamped")
	_test_routing()
	station._toggle_exercise("fault")
	_check(station.live_wires.size() < station.wires.size() and not station.wiring.clamped.has("OP.WL1.+"),
		"Fault practice uses a copy with a loose contact")
	station.finish_exercise()
	_check(station.live_wires.size() == 131 and station.wiring.guides.size() == 1 and station.wiring.bundles.size() == 1,
		"Finishing fault practice restores wiring and routed accessories")
	station._toggle_exercise("timed")
	_check(station.wires.is_empty(), "Timed wiring opens an independent blank copy")
	station.use_reference()
	_check(station.wires.is_empty(), "Timed wiring disables reference loading")
	station.exercise_time = 72.0
	station._toggle_exercise("timed")
	_check(station.last_attempt.elapsed == 72 and station.wiring.guides.size() == 1,
		"Ending a timed attempt records its elapsed time and restores normal practice")
	station.pages.current_tab = 1
	_test_wire_space()
	await _test_free_route()
	await _test_bundle_drag()
	await _capture("wiring")
	await _test_room_routes()
	station._plug(2)
	await process_frame
	_check(app.room.outlet_plug.visible and app.room.cord.get_meta("fixture_lock"), "A socket is physically occupied")
	_check(station.external_cables.group_paths.has("plug"), "The plugged cord follows a 3D route to its socket")
	_check(station.external_cables.route_reports.plug.length <= TaskWorkshopCables.LENGTH_LIMITS.plug,
		"The plugged cable, including both connector tails, stays within its length allowance")
	station.run_review()
	_check(station._review_passed(), "Reference passes automated functional cases: %s" % station.review_results)
	_check(is_equal_approx(station.practice_marks().motion, 18.0), "The reference earns all virtual motion marks")
	station.pages.current_tab = 2
	await _capture("review")
	_check(not station.circuit.inputs.mcb, "Automated inspection does not change the live breaker state")
	_test_retired_wiring()
	await _test_wiring_reference()
	await _test_harness_finish()
	await _test_meter()
	station._mcb()
	_check(station.circuit.outputs.get("SMPS") and station.circuit.outputs.get("WL1"), "Reference powers SMPS and WL1")
	_check(station.circuit.outputs.get("HMI"), "HMI receives simulated power")
	station._view("hmi")
	var pb1 := app.room.operator_panel.to_global(Vector3(.15675, .105, .015)) as Vector3
	_click(app.orbit.unproject_position(pb1))
	_check(station.circuit.outputs.get("PLC") and station.circuit.outputs.get("WL2"), "PB1 switches the PLC and WL2 on")
	station._set_input("plc_out", true)
	_check(station.circuit.outputs.get("BZ"), "PLC output activates the buzzer")
	station._set_input("plc_out", false)
	station._set_input("pb1", true)
	station._set_input("pb1", false)
	_check(not station.circuit.outputs.get("PLC"), "PB1 toggles the PLC back off")
	station._switch_mode()
	_check(station.circuit.outputs.get("RL"), "Manual selection lights RL")
	station._view("belt")
	station._place_pack(.16)
	_check(not station.circuit.outputs.get("FR"), "S1 starts the delay before forward motion")
	_wait_sim(2.15)
	_check(station.circuit.outputs.get("FR") and station.circuit.outputs.get("GL"), "S1 starts forward motion and GL")
	_check(station.pack > .16 and app.room.test_pack.visible, "Pack moves on the belt")
	await _capture("conveyor")
	_wait_sim(3.3)
	_check(not station.circuit.outputs.get("FR"), "S2 stops forward motion after the stop delay")
	station._place_pack(-1)
	_wait_sim(1.5)
	station._place_pack(.34)
	_wait_sim(2.15)
	_check(station.circuit.outputs.get("BR") and station.circuit.outputs.get("YL"), "S2 starts reverse motion and YL")
	station._set_input("pb0", true)
	_check(not station.circuit.outputs.get("BR"), "PB0 stops the belt")
	station._set_input("pb0", false)
	station._mcb()
	station._release_external()
	await process_frame
	_check(not app.room.outlet_plug.visible and station.wires.size() == 122, "Transport disconnects only external leads")
	_check(not station.external_cables.group_paths.has("PWR") and not station.external_cables.group_paths.has("CV")
		and not station.external_cables.group_paths.has("plug") and station.external_cables.group_paths.has("OP"),
		"Transport removes only power and conveyor harness meshes; the HMI stays wired")
	_key(KEY_P)
	_check(app.mode == "panel", "P returns directly from inspection to assembly")
	work.move_panel()
	_check(work.state.stage == 2, "Inspected, unplugged panel can move to the side profiles")
	var table: Rect2 = app.room.supports.robot.bounds
	_check(is_equal_approx(app.catalog.plate.global_position.x, 1.21)
		and is_equal_approx(app.catalog.plate.global_position.z - table.get_center().y, .12),
		"The installed plate keeps its original lateral position and mounts just ahead of the depth midpoint")
	var tabletop: MeshInstance3D = app.room.get_node("로봇 상판")
	var tabletop_bottom := (tabletop.global_transform * tabletop.get_aabb()).position.y
	var steel: MeshInstance3D = app.catalog.panel_model.get_node("Galvanized steel")
	_check((steel.global_transform * steel.get_aabb()).end.y <= tabletop_bottom - .005,
		"The mounted steel sheet clears the underside of the tabletop")
	for i in range(TaskPanelWork.CLAMP_AT.size()):
		var clamp: Vector2 = TaskPanelWork.CLAMP_AT[i]
		var clamp_point: Vector3 = app.catalog.plate.to_global(Vector3(clamp.x, 0, clamp.y) * .001)
		var upright: MeshInstance3D = app.room.get_node("PanelMountUpright%d" % floori(i / 2.0))
		_check(is_equal_approx(clamp_point.x, upright.global_position.x)
			and is_equal_approx(clamp_point.z - upright.global_position.z, .027),
			"The mounted plate lines up with the uprights at clamp %d" % (i + 1))
		var upright_bounds := upright.global_transform * upright.get_aabb()
		_check(upright_bounds.position.y < clamp_point.y and clamp_point.y < upright_bounds.end.y,
			"Clamp %d is within the vertical span of its upright" % (i + 1))
		_click(app.catalog.camera.unproject_position(clamp_point))
		var installed_clamp: Node3D = work.markers["clamp_%d" % i]
		_check(installed_clamp.visible, "Clamp %d is visible after installation" % (i + 1))
		var clamp_top := -INF
		for mesh: MeshInstance3D in installed_clamp.get_children():
			clamp_top = maxf(clamp_top, (mesh.global_transform * mesh.get_aabb()).end.y)
		_check(clamp_top <= tabletop_bottom - .005,
			"All parts of clamp %d clear the underside of the tabletop" % (i + 1))
	_check(work._count("clamp_", 4) == 4, "Four individually installed clamps")
	work.move_panel()
	_check(work.state.stage == 2, "Clamps must be released before moving the panel")
	await _capture("mounted")
	var saved_shapes := station.wiring.shapes.duplicate(true)
	var saved_bundles := station.wiring.bundles.duplicate(true)
	app.equipment_slot = "user://equipment-work-regression.json"
	for suffix in ["", ".bak", ".pending"]:
		DirAccess.remove_absolute(app.equipment_slot + suffix)
	_key(KEY_F6)
	_check(FileAccess.file_exists(app.equipment_slot), "F6 saves the entire equipment workspace")
	_key(KEY_F6)
	_check(FileAccess.file_exists(app.equipment_slot + ".bak"), "A second save keeps a recoverable full workspace")
	var saved_slot: String = app.equipment_slot
	app.queue_free()
	await process_frame
	app = load("res://scenes/workshop.tscn").instantiate()
	root.add_child(app)
	app.equipment_slot = saved_slot
	await process_frame
	_key(KEY_F7)
	await process_frame
	_check(app.catalog.work.state.stage == 2 and app.catalog.work._count("clamp_", 4) == 4,
		"F7 restores the secured sheet in a new workshop")
	_check(app.assembly.state.mounted and app.equipment.wires.size() == 122 and app.equipment.checks.size() == 5,
		"Restore keeps HMI, internal wiring and inspection record")
	_check(app.equipment.live_wires.size() == 122 and app.equipment._review_passed(),
		"Restore keeps terminal clamps and the independently generated inspection record")
	_check(app.equipment.wiring.guides.size() == 1 and app.equipment.wiring.bundles.size() == 1,
		"Restore keeps routed points and grouped wires")
	var shapes: Dictionary = app.equipment.wiring.shapes
	_check(shapes.size() == saved_shapes.size() and app.catalog.work.shaped_wires.size() == saved_shapes.size(),
		"Save and restore keep all editable 3D wire shapes")
	for key in saved_shapes:
		_check(TaskWiringSetup.decode_shape(shapes.get(key, [])) == TaskWiringSetup.decode_shape(saved_shapes[key]),
			"Each edited 3D path restores to the same quantized coordinates")
	if not saved_bundles.is_empty() and not app.equipment.wiring.bundles.is_empty():
		var old_bundle: Dictionary = saved_bundles[0]
		var new_bundle: Dictionary = app.equipment.wiring.bundles[0]
		_check(new_bundle.kind == old_bundle.kind and new_bundle.edges == old_bundle.edges
			and new_bundle.get("along_x") == old_bundle.get("along_x")
			and is_equal_approx(new_bundle.get("height", -1), old_bundle.get("height", .017))
			and Vector2(new_bundle.at[0], new_bundle.at[1]).is_equal_approx(Vector2(old_bundle.at[0], old_bundle.at[1])),
			"Save and restore keep the moved fastener and its orientation")
		var invalid_bundle: Dictionary = app.equipment.snapshot().duplicate(true)
		invalid_bundle.wiring.bundles[0].height = .2
		_check(not app.equipment.valid_state(invalid_bundle), "An out-of-range fastener height is rejected")
		invalid_bundle.wiring.bundles[0].erase("height")
		invalid_bundle.wiring.bundles[0].erase("along_x")
		_check(app.equipment.valid_state(invalid_bundle), "Older routed bundles without height and orientation remain readable")
	if not saved_shapes.is_empty():
		var route_key = saved_shapes.keys().front()
		var invalid: Dictionary = app.equipment.snapshot().duplicate(true)
		invalid.wiring.shapes[route_key][0] = 9001
		_check(not app.equipment.valid_state(invalid), "Out-of-envelope stored cable shapes are rejected")
	_check(app.equipment.last_attempt.elapsed == 72, "The most recent timed attempt survives a save and restore")
	_check(app.equipment.wiring.room_guides.get("CV", []).size() == 2 and app.equipment.external_cables.group_paths.has("OP"),
		"Floor and wood waypoints and the attached HMI harness survive save, board mounting and reload")
	var legacy: Dictionary = app.equipment.snapshot().duplicate(true)
	legacy.erase("wiring")
	legacy.erase("review")
	_check(app.equipment.valid_state(legacy), "Old hookup-only saves remain valid")
	app.equipment.restore(legacy)
	_check(app.equipment.live_wires.size() == 122, "Old connected wires restore with their electrical behavior")
	var saved := FileAccess.get_file_as_string(saved_slot)
	var previous := FileAccess.get_file_as_string(saved_slot + ".bak")
	var broken := FileAccess.open(saved_slot, FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	_key(KEY_F7)
	_key(KEY_F6)
	_check(app.catalog.work.state.stage == 2 and FileAccess.get_file_as_string(saved_slot) == "{",
		"Invalid saves leave both the current workspace and original file intact")
	_check(not saved.is_empty(), "The verified save contained data")
	app._open_zone("side")
	_key(KEY_F7, true)
	_check(FileAccess.get_file_as_string(saved_slot) == previous and app.catalog.work.state.stage == 2
		and app.equipment.wiring.shapes.size() == saved_shapes.size() and app.equipment.checks.size() == 5,
		"Shift+F7 brings back the mounted panel, shaped wiring and inspection from the previous save")
	await _capture("backup-recovered")
	var prefix := saved_slot.get_file() + ".unreadable-"
	var preserved := false
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with(prefix):
			preserved = preserved or FileAccess.get_file_as_string("user://" + name) == "{"
			DirAccess.remove_absolute("user://" + name)
	_check(preserved, "Backup recovery keeps a separate copy of the unreadable file")
	_key(KEY_F7, true)
	_check(FileAccess.get_file_as_string(saved_slot) == previous and not Array(DirAccess.get_files_at("user://")).any(
			func(name: String) -> bool: return name.begins_with(prefix)),
		"A normal readable save is never replaced by explicit recovery")
	_key(KEY_F6)
	_check(BenchWorkspaceSave.read_checked(saved_slot, app._valid_equipment_snapshot, app.EQUIPMENT_SAVE_LIMIT) == OK,
		"Normal saving can continue after recovering the slot")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(saved_slot + suffix)
	print("Equipment work: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _test_preparation() -> void:
	var prep: TaskWorkshopPreparation = app.preparation
	_key(KEY_P)
	_check(app.mode == "room" and not prep.begin_work(), "A new practice waits for preparation before fabrication")
	prep.pick("panel")
	var panel := Vector3(-1.33, .053, 1.04)
	_check(not prep.place("wood", panel), "The plate waits until the wood is staged")
	prep.pick("wood")
	_check(not prep.place("desk", Vector3(-1.33, 0, 1.04)), "The wood only goes on the floor")
	await physics_frame
	_click(app.orbit.unproject_position(Vector3(-1.33, 0, 1.04)))
	_check(prep.placed.has("wood") and app.room.wood_board.visible, "A real viewport click sets the wood on the floor")
	for id: String in TaskWorkshopPreparation.ITEMS:
		if prep.placed.has(id):
			continue
		prep.pick(id)
		var item: Array = TaskWorkshopPreparation.ITEMS[id]
		_check(prep.place(item[1], item[2]), "The preparation station accepts %s at its work area" % id)
	app._open_zone("all")
	await _capture("prepared")
	_check(TaskWorkshopPreparation.valid_state(prep.snapshot()) and prep.begin_work(),
		"All six preparation groups unlock assembly and inspection")

func _test_duct_dress() -> void:
	var key := TaskWiringSetup.edge("MCB.T1", "FS1.T1")
	var nearest := work.default_dress(key)
	var duct := TaskDuctDress.row(nearest[0])
	var prior_panel := work.state.duplicate(true)
	var prior_station := station.snapshot().duplicate(true)
	var history := station.wire_history.duplicate(true)
	_check(station.wiring.dress[key] == TaskDuctDress.EMPTY and work.dress_ends.size() == 2,
		"New internal connections have two loose ends")
	for i in work.wire_rects.size():
		if work.state.get("cover_%d" % i, false):
			work.apply_tool("cover", work.frame_rects[i].get_center())
	work.apply_tool("cover", work.frame_rects[duct].get_center())
	_check(not work.state.get("cover_%d" % duct, false), "A live unfinished wire prevents closing its duct")
	var wire_length := TaskWireDrag.measure(work.wire_paths[key])
	_key(KEY_J)
	await physics_frame
	for end in range(2):
		_click(app.orbit.unproject_position(work.plate.to_global(work.dress_pin(key, end) + Vector3.UP * .004)))
		_check([key, end] in station.dress_select, "Click selects a terminal-side end")
		if end == 0:
			var wrong := (int(nearest[end]) + 8) % (TaskDuctDress.SLOTS_PER_WALL * 8)
			_click(app.orbit.unproject_position(work.plate.to_global(work.dressing.position(wrong, .021))))
			_check(station.wiring.dress[key][end] == -1, "A slot outside the 3 cm reach rejects the end")
			_click(app.orbit.unproject_position(work.plate.to_global(work.dress_pin(key, end) + Vector3.UP * .004)))
		_click(app.orbit.unproject_position(work.plate.to_global(work.dressing.position(nearest[end], .021))))
		_check(station.wiring.dress[key][end] == nearest[end], "The facing slot accepts the end")
		if end == 0:
			_check(key not in work.dress_loops, "One inserted end does not expose the folding grip")
	if key not in work.dress_loops:
		_check(false, "Both placed ends expose the folding grip")
		station.restore(prior_station)
		station.wire_history.assign(history)
		work.restore(prior_panel)
		station.wire_tool.select(0)
		return
	await _capture("dress-loop")
	var grip: Vector2 = app.orbit.unproject_position(work.plate.to_global(work.dress_loops[key] + Vector3.UP * .003))
	var folded := nearest.duplicate()
	var axis := 1 if TaskDuctDress.row(nearest[0]) == TaskDuctDress.row(nearest[1]) else 2
	folded[2] = axis
	if work.folded_dress(key, folded).is_empty():
		folded[2] = -axis
	var direction := Vector2.RIGHT if axis == 1 else Vector2.DOWN
	var target := grip + direction * 40 * signf(folded[2])
	_mouse_button(grip, MOUSE_BUTTON_LEFT, true)
	_mouse_button(target, MOUSE_BUTTON_LEFT, false)
	_check(station.wiring.dress[key] == folded and key not in work.dress_loops,
		"Dragging the loop along its duct folds it")
	_check(absf(TaskWireDrag.measure(work.wire_paths[key]) - wire_length) < .005 and station.live_wires.size() == 1,
		"Putting and folding the wire preserves length and electrical continuity")
	await _capture("dress-folded")
	var saved := station.snapshot().duplicate(true)
	var serial: Variant = JSON.parse_string(JSON.stringify(saved))
	_check(station.valid_state(serial), "The dressing fields survive JSON validation")
	var invalid: Dictionary = saved.duplicate(true)
	invalid.wiring.dress[key] = [-1, nearest[1], axis]
	_check(not station.valid_state(invalid), "A stored fold requires both ends")
	var folded_path: PackedVector3Array = work.wire_paths[key]
	_key(KEY_Z)
	_check(station.wiring.dress[key] == nearest and key in work.dress_loops, "Undo unfolds the wire without removing its ends")
	station.restore(serial)
	_check(work.wire_paths[key] == folded_path, "Restoring the slot and fold choices reproduces the route")
	work.apply_tool("cover", work.frame_rects[duct].get_center())
	_check(work.state.get("cover_%d" % duct, false), "A finished wire allows closing the duct")
	station.restore(prior_station)
	station.wire_history.assign(history)
	work.restore(prior_panel)
	station.wire_tool.select(0)
	station._wiring_tool_selected(0)

func _test_routing() -> void:
	var duct: Rect2 = work.wire_rects[3]
	var center := duct.get_center()
	station.wire_list.select(1)
	_check(not station.route_at(center, 2), "Closed ducts prevent route changes")
	work.apply_tool("cover", center * 1000)
	_check(station.route_at(center, 2), "A wire can be routed through an open duct")
	var tie_at := Vector2.INF
	for offset in range(10, 510, 10):
		var point := Vector2(duct.position.x + float(offset) * .001, center.y)
		if work.wires_near(point, .012).size() >= 2 and station.route_at(point, 3):
			tie_at = point
			break
	_check(tie_at.is_finite() and station.wiring.bundles.size() == 1,
		"A tie groups nearby wires in the duct")
	_check(station.route_at(tie_at, 5) and station.wiring.bundles.is_empty(), "The tie can be removed")
	_check(station.route_at(tie_at, 4) and station.wiring.bundles[0].kind == "band", "A helical band can be fitted in its place")
	var flex := TaskWireDrag.new()
	flex.begin(Vector3(.20, .013, center.y), Vector3(.31, .013, center.y), duct)
	var first := flex.points[0]
	var last := flex.points[-1]
	flex.hold(Vector2(.255, center.y + .01))
	for i in range(30):
		flex.step(1.0 / 60)
	_check(flex.points[0] == first and flex.points[-1] == last and flex.points[TaskWireDrag.PICK].y > .013,
		"The active wire bends without moving its anchored ends")
	work.apply_tool("cover", center * 1000)

func _test_retired_wiring() -> void:
	var original := station.snapshot().duplicate(true)
	var saved := original.duplicate(true)
	var retired := ["SIMROBOT.IN", "OP.HMI.+"]
	saved.wires.push_front(retired)
	saved.wiring.clamped[retired[0]] = true
	var edge := TaskWiringSetup.edge(retired[0], retired[1])
	saved.wiring.crimped[edge] = true
	var other := TaskWiringSetup.edge(original.wires[0][0], original.wires[0][1])
	var old_bundle := {"kind": "tie", "at": [.545, .36], "edges": [edge, other]}
	saved.wiring.bundles.append(old_bundle)
	_check(station.valid_state(saved), "Older saves with retired robot terminals still validate")
	station.restore(saved)
	_check(station.pages.get_tab_count() == 3 and not station.terminal_ids.has(retired[0])
		and station.wire_list.item_count == original.wires.size() + 1,
		"Retired terminals are omitted from task controls and the wire list")
	station.wire_list.select(1)
	_check(station._selected_edge() == TaskWiringSetup.edge(original.wires[0][0], original.wires[0][1]),
		"The visible selection still resolves to the correct stored wire")
	_check(station.live_wires.size() == original.wires.size() and not station.live_wires.has(retired)
		and station.snapshot().wires.has(retired) and station.snapshot().wiring.crimped.has(edge)
		and station.snapshot().wiring.bundles.has(old_bundle)
		and not work.wire_bundle_meshes.get_child(-1) is MeshInstance3D,
		"Retired connections are electrically inactive and remain in the saved workspace")
	station.restore(original)

func _test_wiring_reference() -> void:
	station._view("panel")
	_key(KEY_V)
	_check(app.drawing.is_visible_in_tree() and app.drawing.get_parent().visible and app.drawing.sheet_tabs.visible
		and app.drawing.chart.sheet.get_width() == 430,
		"V opens the original AC sheet in the equipment workspace")
	app.drawing.select_sheet(1)
	_check(app.drawing.chart.sheet.get_width() == 842, "The automatic sheet is available")
	app.drawing.select_sheet(2)
	_check(app.drawing.chart.sheet.get_width() == 1234, "The manual conveyor sheet is available")
	await _capture("circuit-sheet")
	_key(KEY_ESCAPE)
	_check(not app.drawing.visible and station.active, "Closing the drawing keeps the inspection open")
	var results := station._terminal_results("R1.13")
	_check(not results.is_empty() and results[0].id == "R1.13", "Terminal search ranks an exact ID first")
	_check(not station._terminal_results("부저").is_empty() and station._terminal_results("SIMROBOT").is_empty(),
		"Terminal search uses Korean model names and excludes retired terminals")
	station.wiring_tools.show_search()
	station.wiring_tools.query.text = "TB 19번"
	station._search_terminals("TB 19번")
	await process_frame
	_check(station.wiring_tools.rows.get_child_count() >= 2, "The search shows both installed terminal-block faces")
	station._inspect_terminal("TB.19.t", true)
	_check(not station.wiring_tools.visible and station.trace_members.has("TB.19.b")
		and station.trace_members.has("CV.S+") and station.trace_mesh.mesh != null
		and station.trace_marks.get_child_count() == station.trace_members.size(),
		"Trace follows the fixed terminal-block contact and the inserted external wire")
	await _capture("circuit-trace")
	station._inspect_terminal("SMPS.V1", false)
	_check(station.trace_members.size() == 1 and station.trace_mesh.mesh == null,
		"Location marks only the chosen contact")
	_key(KEY_ESCAPE)

	var backup := station.snapshot().duplicate(true)
	var internal := station.task_wires.filter(station._is_internal_wire)
	var txt := TaskWiringTools.to_text(internal)
	var csv := TaskWiringTools.to_csv(internal)
	_check(internal.size() == 122 and TaskWiringTools.parse(txt) == internal and TaskWiringTools.parse(csv) == internal,
		"Both HTML-compatible document formats round-trip the ordered internal wiring")
	var trial := "1. 예시  [MCB.T1 | FS1.T1]\n2. 중복  [FS1.T1 | MCB.T1]\n3. 잘못된 단자  [Q.1 | FS1.T1]"
	var candidates := station._wires_for_import(trial)
	_check(candidates.incoming.size() == 1 and candidates.skipped == 2 and station.wires.size() == 131,
		"Import preview identifies duplicate or unknown terminal pairs without changing wiring")
	station._import_wires(trial)
	_check(station.wires.size() == 10 and station.live_wires.has(["MCB.T1", "FS1.T1"])
		and station.wires.has(["CV.S1", "TB.20.b"]), "Import replaces internal wiring and preserves the separately connected leads")
	station.undo_wiring()
	_check(station.snapshot().wires == backup.wires and station.snapshot().wiring == backup.wiring,
		"Wiring import can be undone without losing the existing layout")
	station.restore(backup)

func _test_harness_finish() -> void:
	var before := station.snapshot().duplicate(true)
	station.wire_tool.select(TaskEquipmentCheck.REAR_TIE)
	station._wiring_tool_selected(TaskEquipmentCheck.REAR_TIE)
	await process_frame
	var paths := station.external_cables.operator_paths
	var stroke := PackedVector2Array()
	for x in range(400, 1030, 27):
		for y in range(170, 601, 12):
			var start := Vector2(x, y)
			var end := start + Vector2(76, 0)
			var contacts := TaskHarnessFinish.crossed(paths, app.orbit, start, end, false)
			if contacts.size() < 2:
				continue
			var center := Vector3.ZERO
			for contact: Vector3 in contacts.values():
				center += contact
			center /= contacts.size()
			if contacts.values().any(func(contact: Vector3) -> bool: return contact.distance_to(center) > .04):
				continue
			stroke = PackedVector2Array([start, end])
			break
		if not stroke.is_empty():
			break
	_check(not stroke.is_empty(), "The installed rear harness exposes a region where two wires can be tied")
	if stroke.is_empty():
		return
	_mouse_button(stroke[0], MOUSE_BUTTON_LEFT, true)
	_mouse_button(stroke[1], MOUSE_BUTTON_LEFT, false)
	_check(station.wiring.hmi_ties.size() == 1 and not station.wiring.hmi_ties[0].cut,
		"A viewport stroke ties the selected wires and leaves a tail")
	if station.wiring.hmi_ties.is_empty():
		return
	await process_frame
	var tie: Dictionary = station.wiring.hmi_ties[0]
	var tail: Vector3 = station.external_cables.hmi_tie_position(tie) + app.room.operator_panel.global_basis.x * .025
	station.wire_tool.select(TaskEquipmentCheck.CUT_TAIL)
	station._wiring_tool_selected(TaskEquipmentCheck.CUT_TAIL)
	_click(app.orbit.unproject_position(tail))
	_check(tie.cut, "Nippers cut the visible tie tail")
	await _capture("finish-tie")

	station.wire_tool.select(TaskEquipmentCheck.WRAP_BAND)
	station._wiring_tool_selected(TaskEquipmentCheck.WRAP_BAND)
	_check(not station._tuck_hmi_band(Vector2(.703, .032)), "The duct rejects a band that has not been wrapped")
	var gather_keys := station.external_cables.operator_paths.keys().filter(TaskWiringSetup.hmi_run)
	_check(station._gather_hmi(gather_keys) and station._all_hmi_leads_gathered(), "The external HMI runs gather as one bundle")
	await process_frame
	var path := station.external_cables.band_path()
	_check(path.size() >= 2, "The gathered harness has a visible path from the HMI to the board")
	if path.size() < 2:
		return
	var length := TaskWireDrag.measure(path)
	var tip: Vector2 = app.orbit.unproject_position(path[0])
	_mouse_button(tip, MOUSE_BUTTON_LEFT, true)
	for i in range(1, 181):
		var screen: Vector2 = app.orbit.unproject_position(TaskHarnessFinish.point_along(path, length * i / 180.0))
		var motion := InputEventMouseMotion.new()
		motion.position = screen
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
	_mouse_button(app.orbit.unproject_position(path[-1]), MOUSE_BUTTON_LEFT, false)
	_check(wiring_covered(), "Dragging along the complete harness wraps the band")
	await _capture("finish-band")
	station.wire_tool.select(TaskEquipmentCheck.TUCK_BAND)
	station._wiring_tool_selected(TaskEquipmentCheck.TUCK_BAND)
	for i in [1, 5]:
		if work.state.get("cover_%d" % i, false):
			work.apply_tool("cover", work.frame_rects[i].get_center())
	var previous_cover := work.state.get("cover_1", false) as bool
	work.state["cover_1"] = true
	_check(not station._tuck_hmi_band(Vector2(.703, .032)), "A closed right duct cover prevents tucking")
	work.state["cover_1"] = previous_cover
	var out: Vector3 = work.plate.to_global(Vector3(.703, .013, .032))
	_click(app.orbit.unproject_position(out))
	await process_frame
	_check(station.wiring.hmi_band.tucked and station.practice_marks().has_band
		and station.external_cables.group_paths.has("OP"), "The open exit accepts the wrapped wires and keeps the HMI route")
	var saved := station.snapshot().duplicate(true)
	_check(station.valid_state(saved), "Tie, cut tail and tucked band validate for F6/F7")
	station.restore(saved)
	_check(station.wiring.hmi_band.tucked and station.wiring.hmi_ties[0].cut, "The saved finishing work is restored")
	station.restore(before)
	station.wire_tool.select(0)

func wiring_covered() -> bool:
	return station.wiring.hmi_band.coverage == 1.0 and not station.wiring.hmi_band.tucked

func _test_meter() -> void:
	station._view("panel")
	await physics_frame
	var wiring_before := station.wiring.snapshot().duplicate(true)
	var connections_before := station.wires.duplicate(true)
	_key(KEY_M)
	_click_panel_pin("TB", "19.t")
	_click_panel_pin("TB", "19.b")
	_check(station.meter_enabled and station.socket >= 0 and station.status.text.contains("도통 0Ω")
		and station.meter_probes[0].visible and station.meter_probes[1].visible,
		"With MCB off, two clicked terminal-block contacts conduct even with the plug inserted")
	_click_panel_pin("SMPS", "V1")
	_click_panel_pin("SMPS", "G1")
	_check(station.status.text.contains("∞ 안 이어짐"), "The unpowered SMPS rails are separate")
	station._mcb()
	_check(station.status.text.contains("DC 24 V"), "Switching MCB on immediately updates the same probe pair")
	await _capture("meter-dc")
	_click_panel_pin("SMPS", "G1")
	_click_panel_pin("SMPS", "V1")
	_check(station.status.text.contains("DC −24 V"), "Reversing the red and black probes reverses DC polarity")
	_click_panel_pin("SMPS", "L")
	_click_panel_pin("SMPS", "N")
	_check(station.status.text.contains("AC 220 V"), "The powered supply input measures AC 220 V")
	_click_panel_pin("SMPS", "V1")
	_click_panel_pin("SMPS", "V2")
	_check(station.status.text.contains("0 V"), "Measuring two powered terminals on the same rail shows zero difference")
	_click_panel_pin("SMPS", "G1")
	station._view("hmi_back")
	await process_frame
	var hmi_positive: Vector3 = station.external_cables.contacts["OP.HMI.+"]
	_click(app.orbit.unproject_position(hmi_positive))
	_check(station.meter_red == "SMPS.G1" and station.meter_black == "OP.HMI.+" and station.status.text.contains("DC −24 V"),
		"The meter keeps the red probe when changing views to reach the HMI rear terminal")
	_key(KEY_ESCAPE)
	_check(not station.meter_enabled and station.focus == "hmi_back" and station.wires == connections_before
		and station.wiring.snapshot() == wiring_before, "Putting away the meter leaves the inspection and wiring intact")
	station._mcb()

	var opened := TaskEquipmentCircuit.new()
	opened.inputs.mcb = true
	var incomplete := work.state.duplicate()
	incomplete["insert_FS1_0"] = false
	opened.evaluate(station.live_wires, incomplete, true, 0, station.timing)
	_check(opened.meter_read("FS1.T1", "FS1.T2") == "AC 220 V"
		and opened.meter_read("SMPS.L", "SMPS.N") == "0 V"
		and opened.meter_read("SMPS.V1", "SMPS.G1") == "0 V", "An open fuse separates the live input from the dead supply")
	opened.evaluate(station.live_wires, work.state, false, 0, station.timing)
	_check(opened.meter_read("FS1.T1", "FS1.T2") == "0 V", "An unplugged source measures zero volts")

func _click_panel_pin(device: String, port: String) -> void:
	var contact: Vector3 = app.catalog.contact_global(device, port)
	_click(app.orbit.unproject_position(contact))

func _test_external_endpoint_input() -> void:
	await process_frame
	station._view("cv_leads")
	var pin: Vector3 = station.external_cables.contacts["CV.S1"]
	_click(app.orbit.unproject_position(pin))
	_check(station.pending_terminal == "CV.S1", "A real click selects a conveyor lead in the workshop view")
	station._view("panel")
	_click(app.orbit.unproject_position(app.catalog.contact_global("TB", "20.b")))
	_check(station.wires.has(["CV.S1", "TB.20.b"]), "The picked external lead can be inserted into a real panel terminal")

func _test_room_routes() -> void:
	var cables := station.external_cables
	var edge := TaskWiringSetup.edge("CV.S1", "TB.20.b")
	await process_frame
	for group in ["PWR", "CV", "OP"]:
		_check(cables.group_paths.has(group), "The reference wiring renders the %s harness: %s" % [group, cables.blocked_groups])
	var old_contact: Vector3 = cables.contacts["CV.S1"]
	var original: PackedVector3Array = cables.group_paths.get("CV", PackedVector3Array()).duplicate()
	_check(not original.is_empty() and cables.lead_paths[edge][-1].distance_to(old_contact) < .000001,
		"The rendered path ends at the conveyor's model-relative contact")
	if original.is_empty():
		return
	var support := _surface_body("wood")
	var floor := _surface_body("floor")
	var conveyor: StaticBody3D = app.room.conveyor
	_check(app.carry.pick({"collider": conveyor}), "The powered-off conveyor can be picked up with its leads attached")
	await process_frame
	_check(not cables.group_paths.has("CV") and station.wires.has(["CV.S1", "TB.20.b"]),
		"Picking up the conveyor suspends its visual harness and preserves the connection")
	_check(app.carry.drop({"collider": support, "normal": Vector3.UP, "position": Vector3(-1.44, .053, .97)}),
		"The connected conveyor can be placed on the preparation wood panel")
	await process_frame
	var new_contact: Vector3 = cables.contacts.get("CV.S1", Vector3.INF)
	_check(new_contact.is_finite() and new_contact.distance_to(old_contact) > 1.0
		and cables.lead_paths.has(edge) and cables.lead_paths[edge][-1].distance_to(new_contact) < .000001,
		"The harness follows the conveyor to its new supporting surface")
	var selected := station.wires.find(["CV.S1", "TB.20.b"])
	station.wire_list.select(selected + 1)
	station._highlight_selected()
	station._view("external")
	_check(not station.add_room_guide(Vector2(-2.125, -1.575)), "An occupied desk foot rejects a floor waypoint")
	_check(station.add_room_guide(Vector2(-.175, .225)), "The floor path can be routed through an open aisle waypoint")
	await process_frame
	_check(station.wiring.room_guides.get("CV", []).size() == 1
		and cables.group_paths.has("CV") and cables.group_paths.CV != original,
		"The renderer uses the authored floor passage for the relocated harness")
	var floor_route: PackedVector3Array = cables.group_paths.get("CV", PackedVector3Array())
	var rest := TaskWorldCableRoutes.FLOOR_Y
	_check(_rests_on(floor_route, rest, app.room.supports.floor.bounds)
		and _rests_on(floor_route, app.room.supports.wood.height + rest, app.room.supports.wood.bounds),
		"The fitted harness rests on the floor and on the wood before it reaches the conveyor")
	_check(cables.router._path_clear(floor_route)
		and TaskWireDrag.measure(floor_route) <= TaskWorkshopCables.LENGTH_LIMITS.CV + TaskWorldCableRoutes.FIT_TOLERANCE,
		"The entire sagging route clears obstacles and fits the conveyor cable")
	_check(not station.add_room_guide(Vector2(2.22, 1.67)) and station.status.text.contains("길이가 부족")
		and station.wiring.room_guides.CV.size() == 1 and cables.group_paths.CV == floor_route,
		"A reachable but overlength waypoint is rejected without changing the layout")
	_check(app.carry.pick({"collider": conveyor}) and app.carry.drop({
		"collider": floor, "normal": Vector3.UP, "position": Vector3(-2.27, 0, 1.88)}),
		"The conveyor can be moved to an available floor position outside the routed lead's reach")
	await process_frame
	_check(cables.blocked_groups.get("CV") == "short" and not cables.group_paths.has("CV")
		and not station._present_live_wires().has(["CV.S1", "TB.20.b"]) and station.wires.has(["CV.S1", "TB.20.b"]),
		"An overlength placement suspends conduction without deleting the wiring")
	_check(app.carry.undo_drop(), "Undo restores the conveyor on the wood")
	await process_frame
	_check(station._present_live_wires().has(["CV.S1", "TB.20.b"]) and cables.group_paths.has("CV"),
		"The lead conducts again after the conveyor is returned within reach")
	_click(app.orbit.unproject_position(Vector3(-1.8, .053, .68)))
	await process_frame
	_check(station.wiring.room_guides.CV.size() == 2 and cables.group_paths.has("CV"),
		"Clicking the wood adds a supported waypoint to the visible harness")
	var cord: StaticBody3D = app.room.cord
	_check(app.carry.pick({"collider": cord}) and app.carry.drop({
		"collider": floor, "normal": Vector3.UP, "position": Vector3(2.23, 0, 1.88)}),
		"The loose power cable can be placed on the far side of the floor")
	station._plug(2)
	_check(station.socket < 0 and not app.room.outlet_plug.visible and station.status.text.contains("길이가 부족"),
		"An outlet beyond the power cord's length refuses the plug")
	_check(app.carry.pick({"collider": cord}) and app.carry.drop({
		"collider": support, "normal": Vector3.UP, "position": Vector3(-1.60, .053, .66)}),
		"The power cable can be placed on the preparation wood panel")
	await process_frame
	station._plug(2)
	await process_frame
	var power: PackedVector3Array = cables.group_paths.get("plug", PackedVector3Array())
	_check(station.socket == 2 and _rests_on(power, rest, app.room.supports.floor.bounds)
		and _rests_on(power, app.room.supports.wood.height + rest, app.room.supports.wood.bounds),
		"The power cord reaches the outlet from the wood and settles onto both surfaces")
	await _capture("external")
	app._focus_equipment(Vector3(-1.10, .03, .69), .69, 2.65, -.13)
	await _capture("wood-rest")
	station._plug(2)
	station._view("hmi_back")
	await _capture("rear-leads")

func _surface_body(id: String) -> StaticBody3D:
	for node in app.room.find_children("*", "StaticBody3D", true, false):
		if node.get_meta("surface_id", "") == id:
			return node
	return null

func _rests_on(points: PackedVector3Array, y: float, bounds: Rect2) -> bool:
	for point in points:
		if is_equal_approx(point.y, y) and bounds.has_point(Vector2(point.x, point.z)):
			return true
	return false

func _test_wire_space() -> void:
	var space := TaskWireSpace.new()
	space.solids.append(AABB(Vector3(.38, 0, .28), Vector3(.04, .035, .04)))
	var first := Vector3(.32, .015, .30)
	var second := Vector3(.46, .015, .30)
	_check(space.segment_blocked(first, second), "A cable link detects a component crossing even with clear end points")
	_check(space.move(first, second).x < .38, "A fast pull stops at the component face")
	_check(not space.segment_blocked(first + Vector3.UP * .045, second + Vector3.UP * .045),
		"A cable can pass above an obstacle when it has room")
	space.solids.clear()
	space.neighbours.append_array([Vector3(.39, .015, .26), Vector3(.39, .015, .35)])
	_check(space.segment_blocked(first, second), "The live segment collides with a stationary neighbouring wire")
	_check(not space.segment_blocked(first + Vector3.UP * .005, second + Vector3.UP * .005),
		"One wire can cross above another with sufficient clearance")

func _test_free_route() -> void:
	for duct in work.wire_rects:
		work.apply_tool("cover", duct.get_center() * 1000)
	station._view("panel")
	# Find a visible straight run outside the ducts on the full reference board.
	var key := ""
	var pixel := Vector2.ZERO
	var starting_height := 0.0
	for i in range(station.wires.size()):
		var pair: Array = station.wires[i]
		if station._external(pair[0]) or station._external(pair[1]):
			continue
		var edge := TaskWiringSetup.edge(pair[0], pair[1])
		var path: PackedVector3Array = work.wire_paths.get(edge, PackedVector3Array())
		for j in range(1, path.size()):
			if path[j - 1].distance_to(path[j]) < .033:
				continue
			var center := (path[j - 1] + path[j]) / 2.0
			if work.wire_rects.any(func(duct: Rect2) -> bool: return duct.has_point(Vector2(center.x, center.z))):
				continue
			var at := app.orbit.unproject_position(work.plate.to_global(center)) as Vector2
			if at.x < 318 or at.x > 1250 or at.y < 35 or at.y > 710:
				continue
			if work.begin_wire_drag(edge, app.orbit, at, station.wiring.bundles):
				starting_height = work.drag_wire.held_at.y
				work.stop_wire_drag()
				station.wire_list.select(i + 1)
				station._highlight_selected()
				key = edge
				pixel = at
				break
		if not key.is_empty():
			break
	_check(not key.is_empty(), "The full panel has a grabbable 3D cable segment outside the ducts")
	if key.is_empty():
		return
	var baseline: PackedVector3Array = work.wire_paths[key].duplicate()
	_mouse_button(pixel, MOUSE_BUTTON_LEFT, true, true)
	_check(work.drag_wire != null, "Shift+mouse begins free cable dragging through the normal viewport")
	if work.drag_wire == null:
		return
	_mouse_button(pixel, MOUSE_BUTTON_WHEEL_UP, true)
	_mouse_button(pixel, MOUSE_BUTTON_WHEEL_UP, true)
	_check(work.drag_wire.lift > starting_height + .009, "Mouse wheel lifts the grabbed cable instead of zooming")
	for i in range(4):
		await physics_frame
	_key(KEY_ESCAPE)
	_check(work.drag_wire == null and station.wiring.shapes.is_empty() and work.wire_paths[key] == baseline,
		"Escape cancels a drag without changing the route")
	_mouse_button(pixel, MOUSE_BUTTON_LEFT, true, true)
	if work.drag_wire == null:
		_check(false, "A cancelled cable can be grabbed again")
		return
	for step in range(3):
		_mouse_button(pixel, MOUSE_BUTTON_WHEEL_UP, true)
		await physics_frame
	var motion := InputEventMouseMotion.new()
	motion.position = pixel + Vector2(12, 4)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	for i in range(5):
		await physics_frame
	await _capture("free-routing")
	_mouse_button(motion.position, MOUSE_BUTTON_LEFT, false)
	_check(station.wiring.shapes.size() == 1 and work.shaped_wires.has(key),
		"Releasing the mouse bakes the physical cable path")
	var updated: PackedVector3Array = work.wire_paths[key]
	_check(updated[0] == baseline[0] and updated[-1] == baseline[-1], "Both connected terminals remain fixed")
	_check(TaskWireDrag.measure(updated) <= work.wire_budgets[key] + .001, "The baked cable uses only its length budget")
	station.undo_wiring()
	_check(station.wiring.shapes.is_empty() and work.wire_paths[key] == baseline, "Wiring undo restores the prior three-dimensional route")
	_mouse_button(pixel, MOUSE_BUTTON_LEFT, true, true)
	if work.drag_wire != null:
		_mouse_button(pixel, MOUSE_BUTTON_WHEEL_UP, true)
		root.push_input(motion, true)
		await physics_frame
		_mouse_button(motion.position, MOUSE_BUTTON_LEFT, false)
	_check(work.shaped_wires.has(key), "A second edit persists for the save and restore regression")

func _test_bundle_drag() -> void:
	var original := station.wiring.bundles.duplicate(true)
	var selected := -1
	var installed := {}
	station.wiring.bundles.clear()
	work.draw_wires(station.wires, station.wiring)
	var internal := {}
	for pair in station.wires:
		if not station._external(pair[0]) and not station._external(pair[1]):
			internal[TaskWiringSetup.edge(pair[0], pair[1])] = true
	for duct in work.wire_rects:
		var horizontal := duct.size.x > duct.size.y
		for mm in range(25, int(maxf(duct.size.x, duct.size.y) * 1000) - 25, 10):
			var at: Vector2 = duct.position + (Vector2(mm * .001, duct.size.y / 2) if horizontal else Vector2(duct.size.x / 2, mm * .001))
			var near := work.wires_near(at, .012)
			if near.size() < 2 or near.size() > 6 or near.any(func(key: String) -> bool: return key not in internal):
				continue
			var candidate: Vector2 = app.orbit.unproject_position(work.plate.to_global(Vector3(at.x, .017, at.y)))
			if candidate.x < 318 or candidate.x > 1250 or candidate.y < 35 or candidate.y > 710:
				continue
			station.wiring.bundles = [{"kind": "band", "at": [at.x, at.y], "edges": near}]
			work._draw_bundles(station.wiring.bundles)
			if not work.begin_bundle_drag(near[0], app.orbit, candidate, station.wiring.bundles, 0):
				continue
			var group := work.drag_bundle
			group.hold_target(0, group.anchors[0] + Vector3.UP * .015)
			for i in range(8):
				group.step(1.0 / 60.0)
			var viable := group.movement.y > .005
			work.stop_wire_drag()
			if viable:
				installed = station.wiring.bundles[0].duplicate(true)
				selected = station.wires.find_custom(func(pair: Array) -> bool: return TaskWiringSetup.edge(pair[0], pair[1]) == near[0])
				break
		if selected >= 0:
			break
	_check(selected >= 0, "The reference panel contains a visible movable bundle")
	if selected < 0:
		station.wiring.bundles = original
		work.draw_wires(station.wires, station.wiring)
		return
	station.wire_list.select(selected + 1)
	station.wiring.bundles.clear()
	_check(station.route_at(Vector2(installed.at[0], installed.at[1]), 4), "The routing tool fits the movable band")
	if station.wiring.bundles.is_empty():
		return
	installed = station.wiring.bundles[0].duplicate(true)
	var pixel: Vector2 = app.orbit.unproject_position(work.plate.to_global(Vector3(installed.at[0], .017, installed.at[1])))
	var paths := work.wire_paths.duplicate()
	var before := station.wiring.shapes.duplicate(true)
	_mouse_button(pixel, MOUSE_BUTTON_LEFT, true, true)
	_check(work.drag_bundle != null, "Shift+click on a selected wire's fastener grabs the whole bundle")
	if work.drag_bundle == null:
		return
	var group := work.drag_bundle
	for i in range(3):
		_mouse_button(pixel, MOUSE_BUTTON_WHEEL_UP, true)
		await physics_frame
	_check(group.movement.y > .005, "Wheel lift moves the fastener")
	for i in range(group.members.size()):
		_check((group.members[i].points[TaskWireDrag.PICK] - group.anchors[i]).is_equal_approx(group.movement),
			"Every strand follows the fastener by the same displacement")
	_key(KEY_ESCAPE)
	_check(work.drag_wire == null and station.wiring.shapes == before and station.wiring.bundles[0] == installed,
		"Escape restores every strand and the fastener")
	for attempt in range(2):
		_mouse_button(pixel, MOUSE_BUTTON_LEFT, true, true)
		if work.drag_bundle == null:
			_check(false, "The cancelled bundle can be grabbed again")
			return
		for i in range(4):
			_mouse_button(pixel, MOUSE_BUTTON_WHEEL_UP, true)
			await physics_frame
		var motion := InputEventMouseMotion.new()
		motion.position = pixel + Vector2(7, 2)
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		for i in range(5):
			await physics_frame
		if attempt == 1:
			await _capture("wire-bundle")
		var lifted: Vector3 = work.drag_bundle.marker_position()
		_mouse_button(motion.position, MOUSE_BUTTON_LEFT, false)
		var bundle: Dictionary = station.wiring.bundles[0]
		_check(bundle.has("height") and bundle.height < lifted.y, "The fastener settles before its position is saved")
		for key: String in installed.edges:
			var path: PackedVector3Array = work.wire_paths[key]
			_check(key in station.wiring.shapes and path != paths[key], "Release saves a shaped path for every strand")
			_check(path[0] == paths[key][0] and path[-1] == paths[key][-1], "The tied wires stay connected to both terminals")
			_check(TaskWireDrag.measure(path) <= work.wire_budgets[key] + .001, "Each tied wire stays inside its own length budget")
		if attempt == 0:
			_key(KEY_Z)
			_check(station.wiring.shapes == before and station.wiring.bundles[0] == installed,
				"One undo restores the entire bundle edit")
	_check(station.live_wires.size() == station.wires.size(), "Physical bundle movement preserves electrical continuity")
	var placed: Dictionary = station.wiring.bundles[0].duplicate(true)
	var marker: Vector3 = work.wire_bundle_meshes.get_child(0).position
	var placed_pixel: Vector2 = app.orbit.unproject_position(work.plate.to_global(marker))
	station.wire_tool.select(5)
	_click(placed_pixel)
	_check(station.wiring.bundles.is_empty(), "Clicking the moved band with the removal tool takes it off")
	_key(KEY_Z)
	_check(station.wiring.bundles.size() == 1 and station.wiring.bundles[0] == placed,
		"Undo restores a removed band at its edited location")
	station.wire_tool.select(0)

func _mouse_button(pixel: Vector2, button: MouseButton, down: bool, shifted := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.button_index = button
	event.pressed = down
	event.shift_pressed = shifted
	root.push_input(event, true)

func _wait_sim(duration: float) -> void:
	for i in range(roundi(duration / .05)):
		station._tick(.05)

func _capture(view: String) -> void:
	var prefix := OS.get_environment("EQUIPMENT_CAPTURE_PREFIX")
	if prefix.is_empty():
		return
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png("%s-%s.png" % [prefix, view]) == OK, "Capture " + view)

func _key(code: Key, shifted := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.shift_pressed = shifted
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true
