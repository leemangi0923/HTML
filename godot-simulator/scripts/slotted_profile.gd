class_name TaskSlottedProfile
extends RefCounted

const FACE := [
	Vector2(-.91, -1), Vector2(-.24, -1), Vector2(-.24, -.83),
	Vector2(-.40, -.83), Vector2(-.40, -.55), Vector2(.40, -.55),
	Vector2(.40, -.83), Vector2(.24, -.83), Vector2(.24, -1), Vector2(.91, -1),
]

static var meshes: Dictionary = {}

static func build(size: Vector3) -> ArrayMesh:
	if size in meshes:
		return meshes[size]
	var long_axis := Vector3.BACK
	var span_u := Vector3.RIGHT
	var span_v := Vector3.UP
	if size.x > size.y and size.x > size.z:
		long_axis = Vector3.RIGHT
		span_u = Vector3.UP
		span_v = Vector3.BACK
	elif size.y > size.z:
		long_axis = Vector3.UP
		span_u = Vector3.BACK
		span_v = Vector3.RIGHT
	var length := size.dot(long_axis)
	var half_widths := Vector2(size.dot(span_u), size.dot(span_v)) * .5
	var contour := PackedVector2Array()
	for side in range(4):
		for vertex: Vector2 in FACE:
			contour.append(vertex.rotated(side * PI / 2.0) * half_widths)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := -long_axis * length * .5
	var finish := -start
	for i in range(contour.size()):
		var a := contour[i]
		var b := contour[(i + 1) % contour.size()]
		var local_normal := Vector2(b.y - a.y, a.x - b.x).normalized()
		var normal := span_u * local_normal.x + span_v * local_normal.y
		var rim_index := i % FACE.size()
		var shade := .36 if rim_index in [2, 3, 4, 5, 6] else 1.0
		var width := a.distance_to(b)
		var p := span_u * a.x + span_v * a.y
		var q := span_u * b.x + span_v * b.y
		_vertex(builder, p + start, normal, Vector2.ZERO, shade)
		_vertex(builder, p + finish, normal, Vector2(0, length), shade)
		_vertex(builder, q + finish, normal, Vector2(width, length), shade)
		_vertex(builder, p + start, normal, Vector2.ZERO, shade)
		_vertex(builder, q + finish, normal, Vector2(width, length), shade)
		_vertex(builder, q + start, normal, Vector2(width, 0), shade)
	var triangles := Geometry2D.triangulate_polygon(contour)
	for i in range(triangles.size() - 1, -1, -1):
		var uv := contour[triangles[i]]
		_vertex(builder, span_u * uv.x + span_v * uv.y + finish, long_axis, uv, .62)
	for index in triangles:
		var uv := contour[index]
		_vertex(builder, span_u * uv.x + span_v * uv.y + start, -long_axis, uv, .62)
	builder.index()
	var mesh := builder.commit()
	meshes[size] = mesh
	return mesh

static func _vertex(builder: SurfaceTool, point: Vector3, normal: Vector3, uv: Vector2, shade: float) -> void:
	builder.set_color(Color(shade, shade, shade))
	builder.set_normal(normal)
	builder.set_uv(uv)
	builder.add_vertex(point)
