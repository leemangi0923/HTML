class_name TaskWorkshopRoom
extends Node3D

const BENCH_ORIGIN := Vector3(-1.33, 0.94, -1.16)
const ROBOT_TABLE_CENTER := Vector2(1.36, -1.12)
const WALK_BOUNDARY_LAYER := 1 << 9
const ROBOT_TABLE_HEIGHT := .86
const ROBOT_TABLE_THICKNESS := .058
const ROBOT_TABLE_UNDERSIDE := ROBOT_TABLE_HEIGHT - ROBOT_TABLE_THICKNESS
const PANEL_MOUNT_ORIGIN := Vector3(1.21, ROBOT_TABLE_UNDERSIDE - .012, ROBOT_TABLE_CENTER.y + .12)
const ZONES := {
	"all": Vector3(0, 0.70, 0),
	"bench": Vector3(-1.33, 0.76, -1.10),
	"floor": Vector3(-1.30, 0.035, 1.05),
	"top": Vector3(1.33, 0.87, -1.05),
	"side": Vector3(ROBOT_TABLE_CENTER.x, .47, PANEL_MOUNT_ORIGIN.z),
}
const CONTROLLER := preload("res://assets/robot_controller.glb")
const CONTROLLER_BASE := Vector3(0.97, 0.196, -0.90)
const OPERATOR_PANEL := preload("res://assets/operator_panel.glb")
const CONVEYOR := preload("res://assets/conveyor.glb")
const POWER_CORD := preload("res://assets/catalog/power_cord.glb")
const OUTLET_BASE := Vector3(-0.42, 0, 0.15)

var supports: Dictionary = {}
var wood_board: MeshInstance3D
var wall_north: MeshInstance3D
var wall_east: MeshInstance3D
var controller_cover_preview := false
var keyed_cover: Node3D
var controller_service_bay: Node3D
var operator_panel: Node3D
var operator_stand: Node3D
var conveyor: StaticBody3D
var cord: StaticBody3D
var test_pack: Node3D
var outlet_plug: Node3D
var parts: Array[StaticBody3D] = []
var materials: Dictionary = {}

func _ready() -> void:
	_build_room()
	_build_workstations()
	_build_materials()

func _build_room() -> void:
	var floor_mesh := _surface("floor", "바닥", Vector3(0, 0, 0), Vector2(5.24, 4.16), 0.12, "#697478")
	floor_mesh.material_override = TaskWorkshopFinish.surface("floor")
	wall_north = _solid("NorthWall", Vector3(0, 1.24, -2.12), Vector3(5.30, 2.48, 0.08), "#d9dcd5")
	wall_east = _solid("EastWall", Vector3(2.66, 1.24, 0), Vector3(0.08, 2.48, 4.32), "#d9dcd5")
	wall_north.material_override = TaskWorkshopFinish.surface("wall")
	wall_east.material_override = TaskWorkshopFinish.surface("wall")
	_box(wall_north, Vector3(0, -.73, .041), Vector3(5.24, 1.01, .004),
		"#8b9a97").material_override = TaskWorkshopFinish.surface("wall_base")
	_box(wall_east, Vector3(-.041, -.73, 0), Vector3(.004, 1.01, 4.16),
		"#8b9a97").material_override = TaskWorkshopFinish.surface("wall_base")
	_box(wall_north, Vector3(0, -1.193, 0.049), Vector3(5.24, 0.094, 0.014), "#3d4a4b")
	_box(wall_east, Vector3(-0.049, -1.193, 0), Vector3(0.014, 0.094, 4.16), "#3d4a4b")
	_box(wall_north, Vector3(0, -0.19, 0.049), Vector3(5.24, 0.041, 0.016), "#cfb07a")
	for x in [-1.50, 1.49]:
		_box(wall_north, Vector3(x, 0.58, 0.049), Vector3(1.33, 0.55, 0.034), "#545e61")
		var frame := _box(wall_north, Vector3(x, 0.58, 0.071), Vector3(1.28, 0.50, 0.025), "#b1b9bb")
		frame.material_override = TaskWorkshopFinish.surface("aluminum")
		for pane in [-1, 1]:
			_box(wall_north, Vector3(x + .314 * pane, 0.58, 0.086), Vector3(0.602, 0.44, 0.008), "#8fa7aa")
		_box(wall_north, Vector3(x, .302, .067), Vector3(1.39, .035, .113), "#b8b9ad")
	_collider("WestBoundary", Vector3(-2.66, 1.10, 0), Vector3(0.08, 2.20, 4.32)).collision_layer = WALK_BOUNDARY_LAYER
	_collider("SouthBoundary", Vector3(0, 1.10, 2.12), Vector3(5.30, 2.20, 0.08)).collision_layer = WALK_BOUNDARY_LAYER
	_build_floor_marks()
	_room_label("가공 · 준비", Vector3(-1.33, 0.006, 1.72), true)
	_room_label("장착 · 확인", Vector3(1.32, 0.006, 1.02), true)

func _build_floor_marks() -> void:
	var seams: Array[Transform3D] = []
	for x in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		seams.append(Transform3D(Basis.from_scale(Vector3(0.008, 0.0003, 4.14)), Vector3(x, 0.0002, 0)))
	for z in [-1.5, -0.5, 0.5, 1.5]:
		seams.append(Transform3D(Basis.from_scale(Vector3(5.22, 0.0003, 0.008)), Vector3(0, 0.0002, z)))
	_floor_batch("FloorSeams", "#4b565e", seams)

	var outline: Array[Transform3D] = []
	for x in [-2.32, -0.35]:
		outline.append(Transform3D(Basis.from_scale(Vector3(0.023, 0.002, 1.54)), Vector3(x, 0.001, 1.06)))
	for z in [0.30, 1.82]:
		outline.append(Transform3D(Basis.from_scale(Vector3(1.97, 0.002, 0.023)), Vector3(-1.335, 0.001, z)))
	_floor_batch("PreparationOutline", "#dca853", outline)

	var walkway: Array[Transform3D] = []
	var dash_size := Basis.from_scale(Vector3(0.035, 0.002, 0.26))
	for z in [-1.75, -1.25, -0.75, -0.25, 0.25, 0.75, 1.25, 1.75]:
		walkway.append(Transform3D(dash_size, Vector3(0, 0.001, z)))
	_floor_batch("WalkwayDashes", "#7c8a90", walkway)

func _floor_batch(title: String, color: String, marks: Array[Transform3D]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = marks.size()
	for i in range(marks.size()):
		batch.set_instance_transform(i, marks[i])
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = batch
	node.material_override = _material(color)
	add_child(node)

func _build_workstations() -> void:
	var bench_top := _surface("desk", "배선 책상", Vector3(-1.33, 0.729, -1.15), Vector2(1.77, 1.05), 0.049, "#9e673a")
	bench_top.material_override = TaskWorkshopFinish.timber()
	_legs(-1.33, -1.15, 0.72, 1.77, 1.05, "#344453")
	_collider("BenchModule", BENCH_ORIGIN - Vector3(0, 0.079, 0), Vector3(0.57, 0.265, 0.41))
	_room_label("배선 책상", Vector3(-1.33, 0.753, -0.65), false)
	_box(self, Vector3(-1.99, 0.751, -1.40), Vector3(0.24, 0.045, 0.29), "#283c49")
	_box(self, Vector3(-1.99, 0.782, -1.40), Vector3(0.20, 0.018, 0.25), "#dc9f51")
	for x in [-2.08, -2.02, -1.96, -1.90]:
		_box(self, Vector3(x, 0.789, -1.40), Vector3(0.011, 0.035, 0.25), "#344453")
	wood_board = _surface("wood", "준비 나무판", Vector3(-1.33, 0.053, 1.04), Vector2(1.55, 1.08), 0.05, "#966139")
	wood_board.material_override = TaskWorkshopFinish.timber(true)
	for x in [-1.98, -0.68]:
		_box(wood_board, Vector3(x + 1.33, .028, .48), Vector3(0.15, 0.006, 0.022), "#6d482b")

	var robot_top := _surface("robot", "로봇 상판", Vector3(ROBOT_TABLE_CENTER.x, ROBOT_TABLE_HEIGHT, ROBOT_TABLE_CENTER.y),
		Vector2(1.77, 1.20), ROBOT_TABLE_THICKNESS, "#aeb4b4")
	robot_top.material_override = TaskWorkshopFinish.surface("sheet")
	_legs(ROBOT_TABLE_CENTER.x, ROBOT_TABLE_CENTER.y, 0.84, 1.77, 1.20, "#6d818c", true)
	for x in [0.54, 2.18]:
		_profile(Vector3(x, 0.878, -1.12), Vector3(0.06, 0.038, 1.24))
	for z in [-1.73, -0.53]:
		_profile(Vector3(1.36, 0.878, z), Vector3(1.77, 0.038, 0.06))
	_profile(Vector3(1.36, 0.26, -0.59), Vector3(1.68, 0.055, 0.05))
	_room_label("로봇 상판", Vector3(1.36, 0.915, -1.63), true)

	var controller := CONTROLLER.instantiate() as Node3D
	controller.name = "Controller"
	controller.position = CONTROLLER_BASE
	TaskWorkshopFinish.finish_model(controller, {"Satin silver housing": "controller", "Satin metal shield": "aluminum",
		"Black molded frame": "housing", "Cast connector shells": "steel", "Satin inner chassis": "aluminum"})
	keyed_cover = controller.get_node("ControllerKeyedCover")
	controller_service_bay = controller.get_node("ControllerServiceBay")
	set_controller_cover_preview(false)
	controller.add_child(_collider("Housing", Vector3(0, 0.176, 0), Vector3(0.244, 0.352, 0.405), Vector3.ZERO, false))
	controller.add_child(_collider("CarryFrame", Vector3(0, 0.435, 0), Vector3(0.305, 0.166, 0.467), Vector3.ZERO, false))
	add_child(controller)
	for x in [-0.083, 0.083]:
		_profile(CONTROLLER_BASE + Vector3(x, -0.020, 0), Vector3(0.044, 0.040, 0.52))
	for z in [-0.24, 0.24]:
		_profile(CONTROLLER_BASE + Vector3(0, -0.044, z), Vector3(0.34, 0.040, 0.04))

	var left := PANEL_MOUNT_ORIGIN.x + TaskPanelWork.CLAMP_AT[0].x * TaskPanelWork.MM
	var right := PANEL_MOUNT_ORIGIN.x + TaskPanelWork.CLAMP_AT[2].x * TaskPanelWork.MM
	var middle := (left + right) * .5
	var upright_bottom := PANEL_MOUNT_ORIGIN.y - TaskPanelWork.CLAMP_AT[1].y * TaskPanelWork.MM - .04
	var upright_height := ROBOT_TABLE_UNDERSIDE - upright_bottom
	for i in range(2):
		_profile(Vector3(middle, PANEL_MOUNT_ORIGIN.y - [.32, .44][i], PANEL_MOUNT_ORIGIN.z - .0775),
			Vector3(right - left, .033, .055), "PanelMountCrossrail%d" % i)
		_profile(Vector3([left, right][i], upright_bottom + upright_height * .5, PANEL_MOUNT_ORIGIN.z - .027),
			Vector3(.033, upright_height, .046), "PanelMountUpright%d" % i)
	_room_label("옆면 장착 레일", Vector3(middle, upright_bottom - .025, PANEL_MOUNT_ORIGIN.z + .01), false)

	_build_operator_station()

func set_controller_cover_preview(show_closed: bool) -> void:
	controller_cover_preview = show_closed
	keyed_cover.visible = show_closed
	controller_service_bay.visible = not show_closed

func _build_operator_station() -> void:
	operator_panel = OPERATOR_PANEL.instantiate() as Node3D
	operator_panel.name = "OperatorPlate"
	TaskWorkshopFinish.finish_model(operator_panel, {"plate": "aluminum", "glass": "screen", "steel": "steel", "black": "bezel", "case": "housing"})
	operator_panel.add_child(_collider("OperatorAssembly", Vector3(0, 0, -0.010),
		Vector3(0.375, 0.270, 0.068), Vector3.ZERO, false))
	add_child(operator_panel)
	for x in [-0.176, 0.176]:
		_box(self, TaskOperatorAssembly.LOOSE_BASE + Vector3(x, -0.030, 0),
			Vector3(0.013, 0.053, 0.223), "#303d44")

	# The stand is a separate fixture behind the plate.
	var base := _solid("OperatorStand", Vector3(2.125, 0.868, -1.56), Vector3(0.085, 0.016, 0.086), "#a3afb3")
	operator_stand = base
	_cylinder(base, Vector3(0, 0.126, 0), 0.020, 0.24, "#929fa5")
	_cylinder(base, Vector3(-0.064, 0.240, 0), 0.014, 0.128, "#929fa5", Vector3(0, 0, 90))
	_cylinder(base, Vector3(-0.126, 0.240, 0.038), 0.014, 0.076, "#929fa5", Vector3(90, 0, 0))
	_box(base, Vector3(-0.126, 0.240, 0.079), Vector3(0.035, 0.047, 0.016), "#a3afb3")

func _build_materials() -> void:
	var panel := _part("연습 철판", Vector3(-1.46, 0.053, 1.07), Vector3(0.52, 0.030, 0.37), ["floor", "wood", "desk"])
	_box(panel, Vector3(0, 0.013, 0), Vector3(0.52, 0.026, 0.37), "#adbfc7")
	for x in [-0.23, 0.23]:
		for z in [-0.156, 0.156]:
			_cylinder(panel, Vector3(x, 0.027, z), 0.012, 0.0045, "#5b6e77")
	_room_label("연습 철판", Vector3(0, 0.027, 0), true, panel)
	conveyor = _part("컨베이어", Vector3(1.35, 0.86, -0.96), Vector3(0.528, 0.081, 0.172), ["floor", "wood", "desk", "robot"])
	var conveyor_model := CONVEYOR.instantiate() as Node3D
	TaskWorkshopFinish.finish_model(conveyor_model, {"belt": "belt", "aluminum": "aluminum", "fastener": "steel"})
	# Center the footprint over the motor and leads as well as the belt.
	conveyor_model.position.z = 0.0432
	conveyor.add_child(conveyor_model)
	test_pack = Node3D.new()
	test_pack.name = "TestPack"
	conveyor.add_child(test_pack)
	_box(test_pack, Vector3(0, .010, 0), Vector3(.040, .020, .040), "#b82a26")
	_box(test_pack, Vector3(0, .020, 0), Vector3(.036, .001, .036), "#d94a3b")
	test_pack.hide()
	cord = _part("전원 케이블", Vector3(1.72, 0, 1.40), Vector3(0.32, 0.040, 0.21), ["floor", "wood", "desk"])
	cord.add_child(POWER_CORD.instantiate())
	var outlet := _collider("PowerStrip", OUTLET_BASE, Vector3(.32, .035, .058), Vector3(0, .0175, 0))
	TaskEquipmentMesh.outlet(outlet)
	outlet_plug = Node3D.new()
	outlet.add_child(outlet_plug)
	_box(outlet_plug, Vector3(0, .042, 0), Vector3(.033, .022, .033), "#252c2e")
	_box(outlet_plug, Vector3(0, .041, .021), Vector3(.016, .013, .018), "#282d2d")
	outlet_plug.hide()

func show_preparation_materials(wood: bool, hmi: bool, practice_plate: bool) -> void:
	wood_board.visible = wood
	wood_board.get_child(0).collision_layer = int(wood)
	operator_panel.visible = hmi
	operator_panel.get_node("OperatorAssembly").collision_layer = int(hmi)
	parts[0].visible = practice_plate
	parts[0].collision_layer = 2 if practice_plate else 0

func _part(title: String, at: Vector3, size: Vector3, allowed: Array) -> StaticBody3D:
	var body := _collider(title, at, size, Vector3(0, size.y * 0.5, 0))
	body.collision_layer = 2
	body.set_meta("part_title", title)
	body.set_meta("part_size", size)
	body.set_meta("surfaces", allowed)
	parts.append(body)
	return body

func _surface(id: String, title: String, at: Vector3, size: Vector2, thickness: float, color: String) -> MeshInstance3D:
	var center := at - Vector3.UP * thickness * 0.5
	var bounds := Vector3(size.x, thickness, size.y)
	var mesh := _solid(title, center, bounds, color)
	var body: StaticBody3D = mesh.get_child(0)
	body.set_meta("surface_id", id)
	supports[id] = {"name": title, "bounds": Rect2(Vector2(at.x, at.z) - size / 2.0, size), "height": at.y}
	return mesh

func _legs(x: float, z: float, height: float, width: float, depth: float, color: String, aluminum := false) -> void:
	var bolts: Array[Transform3D] = []
	for side in [-1, 1]:
		for end in [-1, 1]:
			var at := Vector3(x + side * (width / 2.0 - 0.09), height / 2.0, z + end * (depth / 2.0 - 0.09))
			var leg_size := Vector3(0.055, height, 0.055)
			if aluminum:
				_profile(at, leg_size, "DeskLeg")
				var plate_at := Vector3(at.x, height - 0.052, at.z + end * 0.030)
				var plate := _box(self, plate_at, Vector3(0.040, 0.073, 0.006), "#979d9d")
				plate.name = "LegTiePlate"
				plate.material_override = TaskWorkshopFinish.surface("aluminum")
				var axis := Basis(Vector3.RIGHT, end * PI / 2)
				for offset in [-0.024, 0.024]:
					bolts.append(Transform3D(axis, plate_at + Vector3(0, offset, end * 0.004)))
			else:
				_solid("DeskLeg", at, leg_size, color)
			_box(self, Vector3(at.x, 0.022, at.z), Vector3(0.092, 0.044, 0.092), "#293742")
		var brace_at := Vector3(x + side * (width / 2.0 - 0.09), 0.25, z)
		var brace_size := Vector3(0.047, 0.05, depth - 0.14)
		if aluminum:
			_profile(brace_at, brace_size, "DeskBrace", false)
		else:
			_box(self, brace_at, brace_size, color)
	if aluminum:
		var head := CylinderMesh.new()
		head.height = 0.004
		head.top_radius = 0.006
		head.bottom_radius = 0.006
		head.radial_segments = 6
		head.rings = 0
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = head
		batch.instance_count = bolts.size()
		for i in range(bolts.size()):
			batch.set_instance_transform(i, bolts[i])
		var fasteners := MultiMeshInstance3D.new()
		fasteners.name = "LegTieBolts"
		fasteners.multimesh = batch
		fasteners.material_override = TaskWorkshopFinish.surface("steel")
		add_child(fasteners)

func _profile(at: Vector3, size: Vector3, title := "Frame", collides := true) -> void:
	var profile := _mesh(self, at, TaskSlottedProfile.build(size), "#afb7b9")
	profile.name = title
	profile.material_override = TaskWorkshopFinish.surface("profile")
	if collides:
		profile.add_child(_collider(title + "Shape", Vector3.ZERO, size, Vector3.ZERO, false))

func _solid(title: String, at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var mesh := _box(self, at, size, color)
	mesh.name = title
	mesh.add_child(_collider(title + "Shape", Vector3.ZERO, size, Vector3.ZERO, false))
	return mesh

func _collider(title: String, at: Vector3, size: Vector3, local_offset := Vector3.ZERO, attach := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title.validate_node_name()
	body.position = at
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.position = local_offset
	body.add_child(collider)
	if attach:
		add_child(body)
	return body

func _box(parent: Node3D, at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, at, mesh, color)

func _cylinder(parent: Node3D, at: Vector3, radius: float, length: float, color: String, rotation_in_degrees := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 16
	_mesh(parent, at, mesh, color).rotation_degrees = rotation_in_degrees

func _mesh(parent: Node3D, at: Vector3, shape: Mesh, color: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = at
	node.material_override = _material(color)
	parent.add_child(node)
	return node

func _material(color: String) -> StandardMaterial3D:
	if color not in materials:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.73
		materials[color] = mat
	return materials[color]

func _room_label(value: String, at: Vector3, flat: bool, parent: Node3D = null) -> void:
	if parent == null:
		parent = self
	var label := Label3D.new()
	label.font = SystemFont.new()
	label.font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR"])
	label.text = value
	label.font_size = 42
	label.pixel_size = 0.00105
	label.outline_size = 2
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.modulate = Color("#e6dee0")
	label.position = at
	if flat:
		label.rotation_degrees.x = -90
	parent.add_child(label)
