class_name TaskEquipmentMesh
extends RefCounted

static func block(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return create(parent, at, shape, color)

static func create(parent: Node3D, at: Vector3, shape: Mesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.62
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
	return mesh

static func round_part(parent: Node3D, at: Vector3, radius: float, length: float, color: Color) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = length
	cylinder.radial_segments = 16
	return create(parent, at, cylinder, color)

static func stopper(parent: Node3D, at: Vector3) -> Node3D:
	var part := Node3D.new()
	part.position = at
	parent.add_child(part)
	block(part, Vector3(0, .013, 0), Vector3(.008, .023, .045), Color("#8e938f"))
	block(part, Vector3(0, .019, 0), Vector3(.008, .012, .030), Color("#aeb3ab"))
	block(part, Vector3(0, .0251, .008), Vector3(.005, .0006, .008), Color("#e7e8de"))
	round_part(part, Vector3(0, .026, -.006), .00245, .0015, Color("#b4bdc3"))
	block(part, Vector3(0, .0268, -.006), Vector3(.0034, .0004, .0006), Color("#434b50"))
	return part

static func clamp(parent: Node3D, at: Vector3, side: float) -> Node3D:
	var part := Node3D.new()
	part.position = at
	parent.add_child(part)
	var black := Color("#252b2f")
	var yellow := Color("#e6ab25")
	block(part, Vector3(side * .038, -.021, 0), Vector3(.009, .106, .012), black)
	for height in [-.057, .009]:
		block(part, Vector3(side * .024, height, 0), Vector3(.043, .016, .027), yellow)
		block(part, Vector3(side * .008, height, 0), Vector3(.018, .018, .031), black)
	var grip := block(part, Vector3(side * .058, .024, .009), Vector3(.077, .025, .031), yellow)
	grip.rotation.y = side * .17
	var trigger := block(part, Vector3(side * .066, .038, .020), Vector3(.047, .008, .013), black)
	trigger.rotation.y = side * .29
	return part

static func outlet(parent: Node3D) -> void:
	block(parent, Vector3(0, .015, 0), Vector3(.32, .030, .057), Color("#ebe8dd"))
	block(parent, Vector3(-.138, .031, 0), Vector3(.018, .005, .023), Color("#9c2929"))
	for i in range(5):
		var x := -.104 + i * .052
		round_part(parent, Vector3(x, .0305, 0), .018, .0018, Color("#b6b7ae"))
		round_part(parent, Vector3(x, .0315, 0), .014, .0012, Color("#deddd4"))
		for pin in [-1, 1]:
			round_part(parent, Vector3(x + pin * .0054, .0323, 0), .0025, .0012, Color("#303638"))
			block(parent, Vector3(x, .0324, pin * .0125), Vector3(.009, .001, .0023), Color("#84877d"))
