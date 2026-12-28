class_name BenchCableView
extends MeshInstance3D

const RADIUS := 0.00125
const SIDES := 10
const SETTLED_HEIGHT := 0.00155
var points := PackedVector3Array()

func rebuild(state: BenchWireState, ports: Dictionary, pinch: Vector3) -> void:
	if state.inserted.is_empty():
		points.clear()
		mesh = null
		return
	var start: Vector3 = ports[BenchWireState.ENDS[0]].entry
	var finish: Vector3 = ports[BenchWireState.ENDS[1]].entry
	var corners := PackedVector3Array()
	if BenchWireState.ENDS[0] in state.inserted:
		corners.append_array([start, start + Vector3(0, 0, -0.009),
			Vector3(start.x, SETTLED_HEIGHT, 0.037)])
	else:
		corners.append(Vector3(-0.045, SETTLED_HEIGHT, 0.047))
	corners.append(pinch)
	if BenchWireState.ENDS[1] in state.inserted:
		# The inner coil terminal passes above the outer row of screws.
		corners.append_array([Vector3(finish.x, SETTLED_HEIGHT, 0.031),
			Vector3(finish.x, 0.015, 0.0215), finish + Vector3(0, 0, 0.003),
			finish])
	else:
		corners.append(Vector3(0.040, SETTLED_HEIGHT, 0.033))
	points = round_corners(corners)
	mesh = tube(points)

static func round_corners(corners: PackedVector3Array, min_turn := 0.0) -> PackedVector3Array:
	var rounded := PackedVector3Array([corners[0]])
	for i in range(1, corners.size() - 1):
		var center := corners[i]
		var left := corners[i - 1] - center
		var right := corners[i + 1] - center
		if min_turn > 0.0 and (-left).angle_to(right) < min_turn:
			rounded.append(center)
			continue
		var radius := minf(0.009, minf(left.length(), right.length()) * 0.42)
		var a := center + left.normalized() * radius
		var b := center + right.normalized() * radius
		for step in range(7):
			var t := float(step) / 6.0
			var point := a.lerp(center, t).lerp(center.lerp(b, t), t)
			if not rounded[-1].is_equal_approx(point):
				rounded.append(point)
	if not rounded[-1].is_equal_approx(corners[-1]):
		rounded.append(corners[-1])
	return rounded

static func tube(path: PackedVector3Array, radius := RADIUS) -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axis := Vector3.UP
	var index := 0
	for i in range(path.size()):
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var normal := (axis - tangent * axis.dot(tangent)).normalized()
		if normal.length_squared() < 0.1:
			normal = tangent.cross(Vector3.RIGHT).normalized()
		axis = normal
		var other := tangent.cross(normal).normalized()
		for side in range(SIDES):
			var angle := TAU * float(side) / float(SIDES)
			var radial := normal * cos(angle) + other * sin(angle)
			builder.set_normal(radial)
			builder.add_vertex(path[i] + radial * radius)
		if i > 0:
			for side in range(SIDES):
				var following := (side + 1) % SIDES
				var a := index - SIDES + side
				var b := index - SIDES + following
				var c := index + side
				var d := index + following
				builder.add_index(a)
				builder.add_index(c)
				builder.add_index(d)
				builder.add_index(a)
				builder.add_index(d)
				builder.add_index(b)
		index += SIDES
	return builder.commit()
