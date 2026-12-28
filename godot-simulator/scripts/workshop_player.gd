class_name TaskWorkshopPlayer
extends CharacterBody3D

const STANDING := 1.68
const CROUCHING := 1.02
const RADIUS := 0.19
const SPEED := 1.70
const MOUSE_SCALE := 0.0026
const MOVEMENT := {"workshop_left": KEY_A, "workshop_right": KEY_D, "workshop_forward": KEY_W, "workshop_back": KEY_S}
var active := false
var crouched := false
var camera := Camera3D.new()
var capsule := CapsuleShape3D.new()
var collider := CollisionShape3D.new()

func _ready() -> void:
	for action in MOVEMENT:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = MOVEMENT[action]
			InputMap.action_add_event(action, event)
	collision_mask = 3 | TaskWorkshopRoom.WALK_BOUNDARY_LAYER
	collision_layer = 4
	capsule.radius = RADIUS
	capsule.height = STANDING
	collider.shape = capsule
	collider.position.y = STANDING * 0.5
	add_child(collider)
	camera.fov = 65
	camera.near = 0.035
	camera.far = 32.0
	camera.position.y = STANDING - 0.12
	add_child(camera)

func set_active(enabled: bool) -> void:
	active = enabled
	velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
	if enabled:
		camera.make_current()

func aim_at(point: Vector3) -> void:
	var angle := camera.global_position.direction_to(point)
	rotation.y = atan2(-angle.x, -angle.z)
	camera.rotation.x = asin(clampf(angle.y, -1.0, 1.0))

func turn(change: Vector2) -> void:
	rotate_y(-change.x * MOUSE_SCALE)
	camera.rotation.x = clampf(camera.rotation.x - change.y * MOUSE_SCALE, -1.46, 1.43)

func toggle_crouch() -> bool:
	if crouched:
		var expanded := CapsuleShape3D.new()
		expanded.radius = RADIUS
		expanded.height = STANDING - 0.03
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = expanded
		query.transform.origin = global_position + Vector3.UP * (STANDING * 0.5 + 0.02)
		query.exclude = [get_rid()]
		query.collision_mask = collision_mask
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return false
	crouched = not crouched
	capsule.height = CROUCHING if crouched else STANDING
	collider.position.y = capsule.height * 0.5
	return true

func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if active:
		input = Input.get_vector("workshop_left", "workshop_right", "workshop_forward", "workshop_back")
	var direction := basis * Vector3(input.x, 0, input.y)
	var speed := SPEED * (0.55 if crouched else 1.0)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0 if is_on_floor() else velocity.y - 9.81 * delta
	move_and_slide()
	camera.position.y = move_toward(camera.position.y, capsule.height - 0.12, delta * 3.6)
