class_name TaskWireSpace
extends RefCounted

const CLEARANCE := .00135
const WIRE_SEPARATION := CLEARANCE * 2

var solids: Array[AABB] = []
var neighbours := PackedVector3Array()
var limit := AABB()

func segment_blocked(a: Vector3, b: Vector3) -> bool:
	for solid in solids:
		if solid.has_point(a) or solid.has_point(b) or solid.intersects_segment(a, b) != null:
			return true
	var bounds := AABB(a.min(b), (b - a).abs()).grow(WIRE_SEPARATION)
	for i in range(0, neighbours.size(), 2):
		var c := neighbours[i]
		var d := neighbours[i + 1]
		if not bounds.intersects(AABB(c.min(d), (d - c).abs()).grow(.00001)):
			continue
		if segment_distance(a, b, c, d) < WIRE_SEPARATION:
			return true
	return false

func path_blocked(points: PackedVector3Array) -> bool:
	for i in range(1, points.size()):
		if segment_blocked(points[i - 1], points[i]):
			return true
	return false

func move(from: Vector3, target: Vector3) -> Vector3:
	if not segment_blocked(from, target):
		return target
	# Move up or along each face when a diagonal would enter a solid.
	var result := from
	for axis in [Vector3.AXIS_Y, Vector3.AXIS_X, Vector3.AXIS_Z]:
		var next := result
		next[axis] = target[axis]
		if segment_blocked(result, next):
			var safe := 0.0
			var blocked := 1.0
			for i in range(7):
				var middle := (safe + blocked) * .5
				if segment_blocked(result, result.lerp(next, middle)):
					blocked = middle
				else:
					safe = middle
			next = result.lerp(next, safe)
		result = next
	return result

static func segment_distance(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> float:
	if a.is_equal_approx(b):
		return a.distance_to(Geometry3D.get_closest_point_to_segment(a, c, d))
	if c.is_equal_approx(d):
		return c.distance_to(Geometry3D.get_closest_point_to_segment(c, a, b))
	var points := Geometry3D.get_closest_points_between_segments(a, b, c, d)
	return points[0].distance_to(points[1])
