class_name BenchInspectCamera
extends Camera3D

var target := Vector3(0.010, 0.002, 0.005)
var yaw := -0.40
var pitch := 0.86
var distance := 0.50

func preset(mode: String, focus := Vector3.ZERO) -> void:
	match mode:
		"top":
			target = Vector3.ZERO
			yaw = 0.0
			pitch = PI / 2.0
			distance = 0.47
		"front":
			target = Vector3(0.005, 0.006, 0.0)
			yaw = 0.0
			pitch = 0.08
			distance = 0.47
		"focus":
			target = focus
			yaw = -0.35
			pitch = 1.04
			distance = 0.15
		_:
			target = Vector3(0.010, 0.002, 0.005)
			yaw = -0.40
			pitch = 0.86
			distance = 0.50
	update_transform()

func orbit(movement: Vector2) -> void:
	yaw = wrapf(yaw - movement.x * 0.006, -PI, PI)
	pitch = clampf(pitch + movement.y * 0.006, 0.045, PI / 2.0)
	update_transform()

func pan(movement: Vector2) -> void:
	var scale := 2.0 * distance * tan(deg_to_rad(fov) * 0.5) / get_viewport().get_visible_rect().size.y
	target += (-global_basis.x * movement.x + global_basis.y * movement.y) * scale
	target = target.clamp(Vector3(-0.30, -0.065, -0.24), Vector3(0.30, 0.10, 0.24))
	update_transform()

func zoom(factor: float) -> void:
	distance = clampf(distance * factor, 0.072, 1.35)
	update_transform()

func update_transform() -> void:
	rotation = Vector3(-pitch, yaw, 0.0)
	position = target + basis.z * distance
