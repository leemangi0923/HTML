class_name TaskWireDrag
extends RefCounted

const PARTS := 12
const PICK := 6
const SUPPORT_HEIGHT := .008
const MAX_HEIGHT := .145

var points := PackedVector3Array()
var previous := PackedVector3Array()
var held_at := Vector3.ZERO
var bounds := Rect2()
var space := TaskWireSpace.new()
var link_lengths := PackedFloat32Array()
var budgets := Vector2.ZERO
var grip_offset := Vector2.ZERO
var lift := 0.0
var held := true
var moved := false

func begin(first: Vector3, last: Vector3, duct: Rect2) -> void:
	var span := PackedVector3Array()
	for i in range(PARTS + 1):
		span.append(first.lerp(last, float(i) / PARTS))
	begin_span(span, duct, TaskWireSpace.new(), first.distance_to(last) * .12)

func begin_span(span: PackedVector3Array, area: Rect2, obstacles: TaskWireSpace, slack: float) -> void:
	bounds = area
	space = obstacles
	points = span.duplicate()
	previous = span.duplicate()
	held_at = span[PICK]
	lift = held_at.y
	held = true
	moved = false
	budgets = Vector2.ZERO
	link_lengths.clear()
	for i in range(1, points.size()):
		var length := points[i].distance_to(points[i - 1]) + slack / PARTS
		link_lengths.append(length)
		budgets[int(i > PICK)] += length

func hold(point: Vector2) -> void:
	hold_height(point, .024)

func hold_height(point: Vector2, height: float) -> void:
	var at := point + grip_offset
	var target := _bounded(Vector3(at.x, height, at.y))
	for i in range(3):
		target = points[0] + (target - points[0]).limit_length(budgets.x)
		target = points[-1] + (target - points[-1]).limit_length(budgets.y)
	var wanted := space.move(held_at, _bounded(target))
	if wanted.distance_squared_to(held_at) > .00000025:
		moved = true
	held_at = wanted

func can_hold(target: Vector3) -> bool:
	return (_bounded(target).distance_squared_to(target) < .00000001
		and target.distance_to(points[0]) <= budgets.x
		and target.distance_to(points[-1]) <= budgets.y
		and not space.segment_blocked(held_at, target))

func step(delta: float) -> bool:
	var original := points.duplicate()
	var gravity := Vector3.DOWN * 9.8 * delta * delta
	for i in range(1, PARTS):
		if held and i == PICK:
			continue
		var now := points[i]
		_reposition(i, now + (now - previous[i]) * .75 + gravity)
		previous[i] = now
	if held:
		points[PICK] = held_at
	for attempt in range(12):
		for i in range(PARTS):
			var a_moving := i != 0 and (not held or i != PICK)
			var b_moving := i + 1 != PARTS and (not held or i + 1 != PICK)
			var span := points[i + 1] - points[i]
			var length := span.length()
			var rest := link_lengths[i]
			if length <= rest or not (a_moving or b_moving):
				continue
			var correction := span * ((length - rest) / length / float(int(a_moving) + int(b_moving)))
			if a_moving:
				_reposition(i, points[i] + correction)
			if b_moving:
				_reposition(i + 1, points[i + 1] - correction)
	if space.path_blocked(points) or measure(points) > budgets.x + budgets.y + .001:
		points = original
		previous = original.duplicate()
		held_at = points[PICK]
		return false
	return true

func _reposition(index: int, target: Vector3) -> void:
	points[index] = space.move(points[index], _bounded(target))

func _bounded(point: Vector3) -> Vector3:
	if space.limit.has_volume():
		point = point.clamp(space.limit.position, space.limit.end)
	return Vector3(clampf(point.x, bounds.position.x, bounds.end.x),
		clampf(point.y, SUPPORT_HEIGHT, MAX_HEIGHT), clampf(point.z, bounds.position.y, bounds.end.y))

func simplified_points(keep_grip := false) -> PackedVector3Array:
	var result := PackedVector3Array([points[0]])
	for i in range(1, points.size() - 1):
		var next := points[i + 1]
		var closest := Geometry3D.get_closest_point_to_segment(points[i], result[-1], next)
		if (keep_grip and i == PICK) or closest.distance_to(points[i]) > .00035 or space.segment_blocked(result[-1], next):
			result.append(points[i])
	result.append(points[-1])
	return result

static func measure(path: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length
