class_name TaskWorkshopCarry
extends Node3D

signal part_changed

var room: TaskWorkshopRoom
var held: StaticBody3D
var original_transform: Transform3D
var ghost := MeshInstance3D.new()
var ghost_material := StandardMaterial3D.new()
var last_part: StaticBody3D
var last_drop_origin: Transform3D

func _ready() -> void:
	ghost.mesh = BoxMesh.new()
	ghost.visible = false
	ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost.material_override = ghost_material
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)

func ray_hit(camera: Camera3D, pixel: Vector2, reach: float) -> Dictionary:
	var origin := camera.project_ray_origin(pixel)
	var end := origin + camera.project_ray_normal(pixel) * reach
	var query := PhysicsRayQueryParameters3D.create(origin, end, 3)
	return room.get_world_3d().direct_space_state.intersect_ray(query)

func pick(hit: Dictionary) -> bool:
	if held != null or hit.is_empty() or not hit.collider.has_meta("part_title") or hit.collider.get_meta("fixture_lock", false):
		return false
	held = hit.collider
	original_transform = held.global_transform
	held.collision_layer = 0
	held.hide()
	part_changed.emit()
	(ghost.mesh as BoxMesh).size = held.get_meta("part_size")
	return true

func show_destination(hit: Dictionary) -> String:
	ghost.hide()
	if held == null:
		return ""
	var destination := _destination(hit)
	if destination.is_empty():
		return "내려놓을 표면을 가리키세요."
	var size: Vector3 = held.get_meta("part_size")
	ghost.global_position = destination.position + Vector3.UP * (size.y / 2.0 + 0.002)
	ghost_material.albedo_color = Color(0.29, 0.84, 0.63, 0.37) if destination.valid else Color(0.95, 0.31, 0.25, 0.47)
	ghost.show()
	return destination.name if destination.valid else "공간이 부족하거나 허용되지 않는 표면입니다."

func drop(hit: Dictionary) -> bool:
	if held == null:
		return false
	var destination := _destination(hit)
	if not destination.get("valid", false):
		return false
	last_part = held
	last_drop_origin = original_transform
	var placement := original_transform
	placement.origin = destination.position
	_release(placement)
	return true

func cancel() -> bool:
	if held == null:
		return false
	_release(original_transform)
	return true

func undo_drop() -> bool:
	if held != null or last_part == null or last_part.get_meta("fixture_lock", false):
		return false
	var size: Vector3 = last_part.get_meta("part_size")
	if _blocked(last_drop_origin.origin, size, [last_part.get_rid()]):
		return false
	last_part.global_transform = last_drop_origin
	last_part = null
	part_changed.emit()
	return true

func _release(placement: Transform3D) -> void:
	held.global_transform = placement
	held.collision_layer = 2
	held.show()
	held = null
	ghost.hide()
	part_changed.emit()

func _destination(hit: Dictionary) -> Dictionary:
	if hit.is_empty() or hit.normal.y < 0.8 or not hit.collider.has_meta("surface_id"):
		return {}
	var id: String = hit.collider.get_meta("surface_id")
	var support: Dictionary = room.supports[id]
	var size: Vector3 = held.get_meta("part_size")
	var at := Vector3(hit.position.x, support.height, hit.position.z)
	var footprint := Vector2(size.x, size.z)
	var occupied := Rect2(Vector2(at.x, at.z) - footprint / 2.0, footprint)
	var valid: bool = id in (held.get_meta("surfaces") as Array) and support.bounds.encloses(occupied)
	if valid:
		valid = not _blocked(at, size, [hit.collider.get_rid()])
	return {"valid": valid, "position": at, "name": support.name}

func _blocked(at: Vector3, size: Vector3, excluded: Array[RID]) -> bool:
	var shape := BoxShape3D.new()
	shape.size = size - Vector3(0.003, 0.010, 0.003)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at + Vector3.UP * (size.y / 2.0 + 0.003)
	query.collision_mask = 7
	query.exclude = excluded
	return not room.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
