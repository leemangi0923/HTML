class_name TaskWorkshopCables
extends Node3D

signal rebuilt

const POWER_PINS := ["PWR.R", "PWR.T", "PWR.E"]
const BELT_PINS := ["CV.S+", "CV.S1", "CV.S2", "CV.S-", "CV.FR", "CV.BR"]
const COLORS := [Color("#8d543a"), Color("#34649b"), Color("#50845c"), Color("#a97c46")]
const JACKET := Color("#282f36")
const SELECTED := Color("#ffbc61")
# Training-scene allowances in meters, between the routed harness ends.
const LENGTH_LIMITS := {"PWR": 5.65, "CV": 5.60, "OP": 5.40, "plug": 3.20}
const BRIDGE_LIMIT := 4.50

var room: TaskWorkshopRoom
var catalog: TaskDeviceInspection
var assembly: TaskOperatorAssembly
var wire_root := Node3D.new()
var port_root := Node3D.new()
var highlight: MeshInstance3D
var router := TaskWorldCableRoutes.new()
var contacts: Dictionary = {}
var group_paths: Dictionary = {}
var lead_paths: Dictionary = {}
var operator_paths: Dictionary = {}
var route_reports: Dictionary = {}
var blocked_groups: Dictionary = {}
var unreachable_edges: Dictionary = {}
var selected_edge := ""
var port_group := ""
var operator_pins: Array = []
var wire_pairs: Array
var wiring: TaskWiringSetup
var socket := -1
var dirty := false

func setup(scene_room: TaskWorkshopRoom, devices: TaskDeviceInspection, hmi: TaskOperatorAssembly, pins: Array) -> void:
	room = scene_room
	catalog = devices
	assembly = hmi
	operator_pins = pins
	add_child(wire_root)
	add_child(port_root)
	highlight = MeshInstance3D.new()
	highlight.material_override = _material(SELECTED)
	highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(highlight)

func queue_rebuild(wires: Array, state: TaskWiringSetup, current_socket: int) -> void:
	wire_pairs = wires
	wiring = state
	socket = current_socket
	if not dirty:
		dirty = true
		_rebuild.call_deferred()

func ensure_current() -> void:
	if dirty:
		_rebuild()

func _rebuild() -> void:
	if not dirty:
		return
	dirty = false
	_clear_children(wire_root)
	group_paths.clear()
	lead_paths.clear()
	operator_paths.clear()
	blocked_groups.clear()
	route_reports.clear()
	unreachable_edges.clear()
	_collect_contacts()
	router.setup(room)
	var grouped := {"PWR": [], "CV": [], "OP": []}
	for pair: Array in wire_pairs:
		var first: String = pair[0]
		var second: String = pair[1]
		var a_group := _group(first)
		var b_group := _group(second)
		if a_group.is_empty() and b_group.is_empty():
			continue
		if a_group == "OP" and b_group == "OP":
			_add_operator_jumper(first, second)
		elif a_group.is_empty() != b_group.is_empty():
			var terminal := second if a_group.is_empty() else first
			var local_pin := first if a_group.is_empty() else second
			if terminal in contacts and local_pin.get_slice(".", 0) in catalog.entries:
				grouped[_group(terminal)].append([terminal, pair])
		elif first in contacts and second in contacts:
			_add_device_bridge(first, second)
	for group in grouped:
		if not grouped[group].is_empty():
			_add_group(group, grouped[group])
	_draw_hmi_finish()
	if socket >= 0 and room.cord.visible:
		_add_plug()
	_rebuild_ports()
	highlight_edge(selected_edge)
	rebuilt.emit()

func band_path() -> PackedVector3Array:
	var path: PackedVector3Array = group_paths.get("OP", PackedVector3Array()).duplicate()
	path.reverse()
	return path

func hmi_tie_position(tie: Dictionary) -> Vector3:
	return room.operator_panel.to_global(Vector3(tie.at[0], tie.at[1], tie.at[2]))

func _draw_hmi_finish() -> void:
	if not assembly.state.mounted:
		return
	for tie in wiring.hmi_ties:
		var center := hmi_tie_position(tie)
		var ring := TorusMesh.new()
		ring.inner_radius = .0045
		ring.outer_radius = .009
		ring.rings = 12
		ring.ring_segments = 5
		var mark := TaskEquipmentMesh.create(wire_root, center, ring, Color("#e0ddd0"))
		mark.quaternion = Quaternion(Vector3.UP, -room.operator_panel.global_basis.z)
		if not tie.cut:
			var tail := room.operator_panel.global_basis.x * .027
			_cable(PackedVector3Array([center, center + tail]), .0017, Color("#e0ddd0"))
	var path := band_path()
	if path.size() >= 2 and wiring.hmi_band.coverage > 0.0:
		_cable(TaskHarnessFinish.spiral(path, wiring.hmi_band.coverage), .00125, Color("#a7936d"))

func _collect_contacts() -> void:
	contacts.clear()
	if room.cord.visible:
		for i in range(POWER_PINS.size()):
			contacts[POWER_PINS[i]] = room.cord.to_global(Vector3(.101, .0035, [-.082, -.069, -.056][i]))
	if room.conveyor.visible:
		for i in range(BELT_PINS.size()):
			var base := -.143 if i < 4 else -.165
			var x := base + (i % 4 - 1.5) * .005
			contacts[BELT_PINS[i]] = room.conveyor.to_global(Vector3(x, .006, -.078))
	if assembly.state.mounted:
		for terminal: String in operator_pins:
			var point := _operator_pin(terminal)
			if point.is_finite():
				contacts[terminal] = room.operator_panel.to_global(point)

func _operator_pin(terminal: String) -> Vector3:
	var pieces := terminal.split(".")
	if pieces[1] == "HMI":
		var x: float = {"+": 241.0, "-": 233.5, "FG": 226.0}[pieces[2]]
		return _panel_pin(x, 155.0, -.027)
	for hole_id in TaskOperatorAssembly.HOLES:
		var hole: Array = TaskOperatorAssembly.HOLES[hole_id]
		if hole[3] != pieces[1]:
			continue
		var mark := pieces[2]
		var number := int(mark) if mark.is_valid_int() else (1 if mark == "+" else 2)
		var switch_contact: bool = hole[3] in ["EMS", "PB1", "PB0", "SS"]
		var x: float = hole[0] + (-6.75 if number <= 2 else 6.75) if switch_contact else hole[0]
		var y: float = hole[1] + (-6.5 if number % 2 == 1 else 6.5)
		return _panel_pin(x, y, -.028)
	return Vector3.INF

func _panel_pin(x: float, y: float, depth: float) -> Vector3:
	return Vector3((x - TaskOperatorAssembly.DRAWING_CENTER.x) * .001,
		(TaskOperatorAssembly.DRAWING_CENTER.y - y) * .001, depth)

func _group(terminal: String) -> String:
	var prefix := terminal.get_slice(".", 0)
	return prefix if prefix in TaskWiringSetup.ROOM_GROUPS else ""

func _device(group: String) -> Node3D:
	match group:
		"PWR": return room.cord
		"CV": return room.conveyor
	return room.operator_panel

func _device_hub(group: String) -> Vector3:
	match group:
		"PWR": return room.cord.to_global(Vector3(.220, .035, -.069))
		"CV": return room.conveyor.to_global(Vector3(-.151, .038, -.158))
	return room.operator_panel.to_global(Vector3(.120, -.086, -.125))

func _board_hub(group: String) -> Vector3:
	var x: float = {"OP": .705, "PWR": .044, "CV": .072}[group]
	var exit_z := -.043 if group == "OP" and wiring.hmi_band.tucked else .651
	return catalog.plate.to_global(Vector3(x, .036, exit_z))

func _group_route(group: String, guides: Array) -> Dictionary:
	var path := PackedVector3Array()
	if catalog.loaded and catalog.work.state.stage != 0:
		var start := _board_hub(group)
		var finish := _device_hub(group)
		path = router.route(start, finish, router.support_for(start), router.support_for(_device(group).global_position), guides)
	return router.fit(path, LENGTH_LIMITS[group])

func guide_issue(group: String, points: Array) -> String:
	ensure_current()
	if group not in route_reports:
		return "blocked"
	return _group_route(group, points).issue

func _add_group(group: String, pairs: Array) -> void:
	var report := _group_route(group, wiring.room_guides.get(group, []))
	route_reports[group] = report
	var route: PackedVector3Array = report.path
	if route.is_empty():
		blocked_groups[group] = report.issue
		for row: Array in pairs:
			unreachable_edges[TaskWiringSetup.edge(row[1][0], row[1][1])] = true
		return
	group_paths[group] = route
	_cable(route, .004 if pairs.size() <= 3 else .0062, JACKET)
	for row: Array in pairs:
		var terminal: String = row[0]
		var pair: Array = row[1]
		var edge := TaskWiringSetup.edge(pair[0], pair[1])
		var panel_trace: PackedVector3Array = catalog.work.wire_paths.get(edge, PackedVector3Array())
		if panel_trace.is_empty():
			continue
		var port := catalog.plate.to_global(panel_trace[0 if pair[0] == terminal else -1])
		var first := BenchCableView.round_corners(PackedVector3Array([port, route[0]]))
		var second := _device_branch(terminal, route[-1])
		if group == "OP":
			second = TaskHarnessFinish.fit_ties(second, edge, wiring.hmi_ties, room.operator_panel)
			operator_paths[edge] = second.duplicate()
		var color := _lead_color(terminal) if wiring.is_tight(pair) else Color("#e89543")
		_cable(first, .00165, color)
		_cable(second, .00165, SELECTED if edge in wiring.hmi_band.edges and wiring.hmi_band.coverage == 0.0 else color)
		var full := first.duplicate()
		full.append_array(route.slice(1))
		second.reverse()
		full.append_array(second.slice(1))
		lead_paths[edge] = full

func _add_operator_jumper(first: String, second: String) -> void:
	if first not in contacts or second not in contacts:
		return
	var a: Vector3 = contacts[first]
	var b: Vector3 = contacts[second]
	var back := -room.operator_panel.global_basis.z
	var offset := .041 + float(TaskWiringSetup.edge(first, second).hash() % 6) * .002
	var points := BenchCableView.round_corners(PackedVector3Array([a, a + back * offset, b + back * offset, b]))
	var edge := TaskWiringSetup.edge(first, second)
	points = TaskHarnessFinish.fit_ties(points, edge, wiring.hmi_ties, room.operator_panel)
	operator_paths[edge] = points
	_cable(points, .00155, _lead_color(first))
	lead_paths[edge] = points

func _add_device_bridge(first: String, second: String) -> void:
	var group_a := _group(first)
	var group_b := _group(second)
	var a := _device_hub(group_a)
	var b := _device_hub(group_b)
	var edge := TaskWiringSetup.edge(first, second)
	var points := _device_branch(first, a)
	var other := _device_branch(second, b)
	var available := BRIDGE_LIMIT - TaskWireDrag.measure(points) - TaskWireDrag.measure(other)
	var corners := router.route(a, b, router.support_for(_device(group_a).global_position),
		router.support_for(_device(group_b).global_position))
	var route: PackedVector3Array = router.fit(corners, available).path
	if route.is_empty():
		unreachable_edges[edge] = true
		return
	points.append_array(route.slice(1))
	other.reverse()
	points.append_array(other.slice(1))
	lead_paths[edge] = points
	_cable(points, .0020, _lead_color(first))

func _device_branch(terminal: String, hub: Vector3) -> PackedVector3Array:
	var start: Vector3 = contacts[terminal]
	var direction := Vector3.RIGHT if terminal.begins_with("PWR.") else -Vector3.BACK
	return BenchCableView.round_corners(PackedVector3Array([start, start + direction * .032, hub]))

func plug_issue(index: int) -> String:
	ensure_current()
	return _plug_route(index).issue

func _plug_route(index: int) -> Dictionary:
	var outlet := room.outlet_plug.get_parent() as Node3D
	var x := -.104 + .052 * index
	var first := outlet.to_global(Vector3(x, .041, .026))
	var a := outlet.to_global(Vector3(x, .041, .059))
	var b := room.cord.to_global(Vector3(.213, .034, .016))
	var last := room.cord.to_global(Vector3(.095, .012, .016))
	var points := router.route(a, b, "floor", router.support_for(room.cord.global_position))
	var tails := a.distance_to(first) + b.distance_to(last)
	var report := router.fit(points, LENGTH_LIMITS.plug - tails)
	if report.issue != "blocked":
		report.length += tails
	if report.issue.is_empty():
		report.path.insert(0, first)
		report.path.append(last)
	return report

func _add_plug() -> void:
	var report := _plug_route(socket)
	route_reports["plug"] = report
	if not report.issue.is_empty():
		blocked_groups["plug"] = report.issue
		return
	group_paths["plug"] = report.path
	_cable(report.path, .0034, JACKET)

func _lead_color(terminal: String) -> Color:
	var i := POWER_PINS.find(terminal)
	return COLORS[i] if i >= 0 else COLORS[posmod(terminal.hash(), COLORS.size())]

func _cable(path: PackedVector3Array, radius: float, color: Color) -> void:
	if path.size() < 2:
		return
	var piece := MeshInstance3D.new()
	piece.mesh = BenchCableView.tube(path, radius)
	piece.material_override = _material(color)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire_root.add_child(piece)

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = .78
	return material

func highlight_edge(edge: String) -> void:
	selected_edge = edge
	var path: PackedVector3Array = lead_paths.get(edge, PackedVector3Array())
	highlight.mesh = BenchCableView.tube(path, .0072) if path.size() >= 2 else null

func show_ports(group: String) -> void:
	if port_group != group:
		port_group = group
		_rebuild_ports()

func _rebuild_ports() -> void:
	_clear_children(port_root)
	if port_group.is_empty():
		return
	for terminal: String in contacts:
		if _group(terminal) != port_group:
			continue
		var point: Vector3 = contacts[terminal]
		var marker := TaskEquipmentMesh.round_part(port_root, point, .003, .005, SELECTED)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var operator_pin := port_group == "OP"
		var label := Label3D.new()
		label.text = terminal.get_slice(".", 2 if operator_pin else 1)
		label.font_size = 24 if operator_pin else 30
		label.pixel_size = .00024 if operator_pin else .0003
		label.position = point + (Vector3(0, .005, -.005) if operator_pin else Vector3.UP * .018)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		port_root.add_child(label)

func pick(camera: Camera3D, pixel: Vector2) -> String:
	var best := 13.0
	var chosen := ""
	for terminal: String in contacts:
		if _group(terminal) != port_group or camera.is_position_behind(contacts[terminal]):
			continue
		var distance := camera.unproject_position(contacts[terminal]).distance_to(pixel)
		if distance < best:
			chosen = terminal
			best = distance
	return chosen

func _clear_children(node: Node3D) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
