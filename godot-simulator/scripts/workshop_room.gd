class_name TaskWorkshopRoom
extends Node3D

const BENCH_ORIGIN := Vector3(-1.33, 0.94, -1.16)
const ZONES := {
	"all": Vector3(0, 0.70, 0),
	"bench": Vector3(-1.33, 0.76, -1.10),
	"floor": Vector3(-1.30, 0.035, 1.05),
	"top": Vector3(1.33, 0.87, -1.05),
	"side": Vector3(1.35, 0.47, -0.58),
}
const WOOD := preload("res://assets/wood.gdshader")

var supports: Dictionary = {}
var wall_north: MeshInstance3D
var wall_east: MeshInstance3D
var cover: Node3D
var parts: Array[StaticBody3D] = []
var materials: Dictionary = {}

func _ready() -> void:
	_build_room()
	_build_workstations()
	_build_materials()

func _build_room() -> void:
	_surface("floor", "바닥", Vector3(0, 0, 0), Vector2(5.24, 4.16), 0.12, "#535e66")
	wall_north = _solid("NorthWall", Vector3(0, 1.24, -2.12), Vector3(5.30, 2.48, 0.08), "#8596a1")
	wall_east = _solid("EastWall", Vector3(2.66, 1.24, 0), Vector3(0.08, 2.48, 4.32), "#718794")
	_box(wall_north, Vector3(0, -1.165, 0.047), Vector3(5.24, 0.15, 0.014), "#344451")
	_box(wall_east, Vector3(-0.047, -1.165, 0), Vector3(0.014, 0.15, 4.16), "#344451")
	_box(wall_north, Vector3(0, -0.13, 0.047), Vector3(5.24, 0.032, 0.013), "#cb944e")
	for x in [-1.50, 1.49]:
		_box(wall_north, Vector3(x, 0.58, 0.049), Vector3(1.33, 0.55, 0.034), "#5c727e")
		_box(wall_north, Vector3(x, 0.58, 0.074), Vector3(1.24, 0.46, 0.016), "#a7bac5")
		_box(wall_north, Vector3(x, 0.58, 0.088), Vector3(0.028, 0.46, 0.013), "#657b87")
	_collider("WestBoundary", Vector3(-2.66, 1.10, 0), Vector3(0.08, 2.20, 4.32))
	_collider("SouthBoundary", Vector3(0, 1.10, 2.12), Vector3(5.30, 2.20, 0.08))
	for x in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		_box(self, Vector3(x, 0.0002, 0), Vector3(0.008, 0.0003, 4.14), "#4b565e")
	for z in [-1.5, -0.5, 0.5, 1.5]:
		_box(self, Vector3(0, 0.0002, z), Vector3(5.22, 0.0003, 0.008), "#4b565e")
	# Mark the floor work area and the central walkway.
	for x in [-2.32, -0.35]:
		_box(self, Vector3(x, 0.001, 1.06), Vector3(0.023, 0.002, 1.54), "#dca853")
	for z in [0.30, 1.82]:
		_box(self, Vector3(-1.335, 0.001, z), Vector3(1.97, 0.002, 0.023), "#dca853")
	for z in [-1.75, -1.25, -0.75, -0.25, 0.25, 0.75, 1.25, 1.75]:
		_box(self, Vector3(0, 0.001, z), Vector3(0.035, 0.002, 0.26), "#7c8a90")
	_room_label("가공 · 준비", Vector3(-1.33, 0.006, 1.72), true)
	_room_label("장착 · 확인", Vector3(1.32, 0.006, 1.02), true)

func _build_workstations() -> void:
	var bench_top := _surface("desk", "배선 책상", Vector3(-1.33, 0.729, -1.15), Vector2(1.77, 1.05), 0.049, "#9e673a")
	_wood(bench_top)
	_legs(-1.33, -1.15, 0.72, 1.77, 1.05, "#344453")
	_collider("BenchModule", BENCH_ORIGIN - Vector3(0, 0.079, 0), Vector3(0.57, 0.265, 0.41))
	_room_label("배선 책상", Vector3(-1.33, 0.753, -0.65), false)
	_box(self, Vector3(-1.99, 0.751, -1.40), Vector3(0.24, 0.045, 0.29), "#283c49")
	_box(self, Vector3(-1.99, 0.782, -1.40), Vector3(0.20, 0.018, 0.25), "#dc9f51")
	for x in [-2.08, -2.02, -1.96, -1.90]:
		_box(self, Vector3(x, 0.789, -1.40), Vector3(0.011, 0.035, 0.25), "#344453")
	var board := _surface("wood", "준비 나무판", Vector3(-1.33, 0.053, 1.04), Vector2(1.55, 1.08), 0.05, "#966139")
	_wood(board)
	for x in [-1.98, -0.68]:
		_box(self, Vector3(x, 0.056, 1.52), Vector3(0.15, 0.006, 0.022), "#6d482b")

	_surface("robot", "로봇 상판", Vector3(1.36, 0.86, -1.12), Vector2(1.77, 1.20), 0.058, "#66818e")
	_legs(1.36, -1.12, 0.84, 1.77, 1.20, "#6d818c")
	for x in [0.54, 2.18]:
		_profile(Vector3(x, 0.878, -1.12), Vector3(0.06, 0.038, 1.24))
	for z in [-1.73, -0.53]:
		_profile(Vector3(1.36, 0.878, z), Vector3(1.77, 0.038, 0.06))
	_profile(Vector3(1.36, 0.26, -0.59), Vector3(1.68, 0.055, 0.05))
	_room_label("로봇 상판", Vector3(1.36, 0.915, -1.63), true)
	_room_label("옆면 장착 레일", Vector3(1.38, 0.19, -0.55), false)

	# Unpowered controller model and a removable view obstruction in front of it.
	_solid("Controller", Vector3(0.97, 0.49, -0.82), Vector3(0.51, 0.48, 0.31), "#2f3b44")
	_box(self, Vector3(0.97, 0.47, -0.655), Vector3(0.45, 0.396, 0.025), "#445660")
	_box(self, Vector3(0.92, 0.60, -0.635), Vector3(0.23, 0.035, 0.018), "#1c282e")
	for i in range(6):
		_box(self, Vector3(0.815 + i * 0.045, 0.47, -0.633), Vector3(0.032, 0.043, 0.020), "#78a592")
	for i in range(7):
		_box(self, Vector3(1.218, 0.40 + i * 0.026, -0.81), Vector3(0.010, 0.009, 0.17), "#1d2a32")
	cover = _collider("ControllerGuard", Vector3(0.97, 0.50, -0.49), Vector3(0.54, 0.55, 0.045))
	_box(cover, Vector3.ZERO, Vector3(0.54, 0.55, 0.045), "#a1adb1")
	for z in [-0.023, 0.023]:
		_box(cover, Vector3(0, 0.16, z), Vector3(0.22, 0.036, 0.014), "#26333d")
	_room_label("제어기 가림판", Vector3(0.97, 0.54, -0.461), false, cover)
	_profile(Vector3(1.73, 0.52, -0.60), Vector3(0.43, 0.033, 0.055))
	_profile(Vector3(1.73, 0.40, -0.60), Vector3(0.43, 0.033, 0.055))

	# Upper HMI support and controls with distinct front pieces.
	_solid("OperatorPlate", Vector3(1.90, 1.11, -1.47), Vector3(0.43, 0.37, 0.065), "#6a7e88")
	_box(self, Vector3(1.90, 1.16, -1.429), Vector3(0.30, 0.185, 0.032), "#202c35")
	_box(self, Vector3(1.90, 1.16, -1.410), Vector3(0.262, 0.147, 0.009), "#47868c")
	_box(self, Vector3(1.90, 0.931, -1.50), Vector3(0.082, 0.14, 0.095), "#597480")
	for item in [[1.78, "#3e996e"], [1.89, "#da5252"], [2.02, "#efaa4c"]]:
		_cylinder(self, Vector3(item[0], 0.98, -1.413), 0.024, 0.014, "#475a67", Vector3(90, 0, 0))
		_cylinder(self, Vector3(item[0], 0.98, -1.402), 0.018, 0.016, item[1], Vector3(90, 0, 0))

func _build_materials() -> void:
	var panel := _part("연습 철판", Vector3(-1.46, 0.053, 1.07), Vector3(0.52, 0.030, 0.37), ["floor", "wood", "desk"])
	_box(panel, Vector3(0, 0.013, 0), Vector3(0.52, 0.026, 0.37), "#adbfc7")
	for x in [-0.23, 0.23]:
		for z in [-0.156, 0.156]:
			_cylinder(panel, Vector3(x, 0.027, z), 0.012, 0.0045, "#5b6e77")
	_room_label("연습 철판", Vector3(0, 0.027, 0), true, panel)
	var conveyor := _part("컨베이어 모형", Vector3(1.35, 0.86, -0.96), Vector3(0.57, 0.101, 0.26), ["floor", "wood", "desk", "robot"])
	_box(conveyor, Vector3(0, 0.037, 0), Vector3(0.52, 0.059, 0.215), "#687b84")
	_box(conveyor, Vector3(0, 0.076, 0), Vector3(0.49, 0.024, 0.177), "#2d404d")
	for x in [-0.238, 0.238]:
		_cylinder(conveyor, Vector3(x, 0.068, 0), 0.024, 0.18, "#52616a", Vector3(90, 0, 0))
	for z in [-0.115, 0.115]:
		_box(conveyor, Vector3(0, 0.064, z), Vector3(0.57, 0.050, 0.024), "#aab9c2")
	for x in [-0.157, 0.157]:
		_box(conveyor, Vector3(x, 0.084, -0.107), Vector3(0.027, 0.030, 0.024), "#d6a15d")
	var cord := _part("전원 케이블 모형", Vector3(1.72, 0, 1.40), Vector3(0.32, 0.040, 0.21), ["floor", "wood", "desk"])
	for i in range(3):
		var loop := TorusMesh.new()
		loop.inner_radius = 0.061 + i * 0.013
		loop.outer_radius = loop.inner_radius + 0.010
		loop.rings = 24
		loop.ring_segments = 7
		_mesh(cord, Vector3(-0.052, 0.009, 0), loop, "#273541")
	_box(cord, Vector3(0.089, 0.019, 0.033), Vector3(0.068, 0.034, 0.050), "#30424d")
	for z in [0.020, 0.046]:
		_cylinder(cord, Vector3(0.136, 0.017, z), 0.004, 0.028, "#b7c3c9", Vector3(0, 0, 90))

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

func _legs(x: float, z: float, height: float, width: float, depth: float, color: String) -> void:
	for side in [-1, 1]:
		for end in [-1, 1]:
			var at := Vector3(x + side * (width / 2.0 - 0.09), height / 2.0, z + end * (depth / 2.0 - 0.09))
			_solid("DeskLeg", at, Vector3(0.055, height, 0.055), color)
			_box(self, Vector3(at.x, 0.022, at.z), Vector3(0.092, 0.044, 0.092), "#293742")
		_box(self, Vector3(x + side * (width / 2.0 - 0.09), 0.25, z), Vector3(0.047, 0.05, depth - 0.14), color)

func _profile(at: Vector3, size: Vector3) -> void:
	_solid("Frame", at, size, "#97aeb9")
	if size.x > size.z:
		_box(self, at + Vector3(0, 0, size.z * 0.5 + 0.0008), Vector3(size.x - 0.018, 0.009, 0.0014), "#50636c")
	else:
		_box(self, at + Vector3(0, size.y * 0.5 + 0.0008, 0), Vector3(0.009, 0.0014, size.z - 0.018), "#50636c")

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
	if color not in materials:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.73
		materials[color] = mat
	node.material_override = materials[color]
	parent.add_child(node)
	return node

func _wood(node: MeshInstance3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WOOD
	node.material_override = mat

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
	label.position = parent.to_local(at) if parent == cover else at
	if flat:
		label.rotation_degrees.x = -90
	parent.add_child(label)
