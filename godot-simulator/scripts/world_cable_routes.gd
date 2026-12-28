class_name TaskWorldCableRoutes
extends RefCounted

const FLOOR_Y := .009
const GRID_STEP := .075
const GRID_MIN := Vector2(-2.55, -2.01)
const GRID_SIZE := Vector2i(69, 54)
const CLEARANCE := .008
const EDGE_CLEARANCE := .032
const FIT_TOLERANCE := .0005

var room: TaskWorkshopRoom
var obstacles: Array[AABB] = []
var grids: Dictionary = {}

func setup(scene_room: TaskWorkshopRoom) -> void:
	room = scene_room
	obstacles.clear()
	grids.clear()
	for node in room.find_children("*", "CollisionShape3D", true, false):
		var collider := node as CollisionShape3D
		var owner := collider.get_parent() as StaticBody3D
		if owner == null or owner.collision_layer == 0 or not owner.is_visible_in_tree() or collider.disabled:
			continue
		if collider.shape is BoxShape3D:
			var size: Vector3 = collider.shape.size
			var bounds := collider.global_transform * AABB(-size / 2, size)
			obstacles.append(bounds.grow(CLEARANCE))

func support_for(origin: Vector3) -> String:
	var at := Vector2(origin.x, origin.z)
	var best := "floor"
	var height := 0.0
	for id in room.supports:
		var support: Dictionary = room.supports[id]
		if support.height > height and support.height <= origin.y + .007 and support.bounds.has_point(at):
			best = id
			height = support.height
	return best

func route(from: Vector3, to: Vector3, start_support: String, end_support: String, guides: Array = []) -> PackedVector3Array:
	var points := PackedVector3Array([from])
	var support := start_support
	for point: Array in guides:
		var at := Vector2(point[0], point[1])
		var next_support := "wood" if room.supports.wood.bounds.has_point(at) else "floor"
		var waypoint := Vector3(at.x, _rest_height(next_support), at.y)
		if not _append_leg(points, waypoint, support, next_support):
			return PackedVector3Array()
		support = next_support
	if not _append_leg(points, to, support, end_support):
		return PackedVector3Array()
	return _trim(points)

func _rest_height(support: String) -> float:
	return room.supports[support].height + FLOOR_Y

func _append_leg(points: PackedVector3Array, to: Vector3, first_support: String, last_support: String) -> bool:
	var from := points[-1]
	if first_support == last_support:
		# Try the lowest usable level first so the cable lies on its support.
		for y: float in [_rest_height(first_support), maxf(from.y, to.y)]:
			var a := Vector3(from.x, y, from.z)
			var b := Vector3(to.x, y, to.z)
			if not _clear(from, a) or not _clear(b, to):
				continue
			var level := flat_path(a, b)
			if not level.is_empty():
				points.append_array(level)
				points.append(to)
				return true
	var first := _down_to_floor(from, first_support, to)
	var last := _down_to_floor(to, last_support, from)
	if first.is_empty() or last.is_empty():
		return false
	var level := flat_path(first[-1], last[-1])
	if level.is_empty():
		return false
	points.append_array(first)
	points.append_array(level)
	last.reverse()
	points.append_array(last)
	return true

func _down_to_floor(at: Vector3, support_id: String, toward: Vector3) -> PackedVector3Array:
	var projected := Vector3(at.x, FLOOR_Y, at.z)
	if support_id == "floor":
		return PackedVector3Array([at, projected]) if _clear(at, projected) else PackedVector3Array()
	var bounds: Rect2 = room.supports[support_id].bounds
	for y: float in [_rest_height(support_id), maxf(at.y, _rest_height(support_id) + .045)]:
		var above := Vector3(at.x, y, at.z)
		if not _clear(at, above):
			continue
		var exits: Array[Vector3] = [
			Vector3(at.x, y, bounds.end.y + EDGE_CLEARANCE),
			Vector3(bounds.position.x - EDGE_CLEARANCE, y, at.z),
			Vector3(bounds.end.x + EDGE_CLEARANCE, y, at.z),
			Vector3(at.x, y, bounds.position.y - EDGE_CLEARANCE),
		]
		exits.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return at.distance_to(a) + a.distance_to(toward) < at.distance_to(b) + b.distance_to(toward))
		for exit in exits:
			var ground := Vector3(exit.x, FLOOR_Y, exit.z)
			var direction := exit - above
			direction.y = 0.0
			var landing := ground + direction.normalized() * clampf((y - FLOOR_Y) * .36, .033, .24)
			if not _within_floor(landing) or not _clear(exit, landing):
				landing = ground
			if not _within_floor(landing) or not _clear(exit, landing):
				continue
			var level := flat_path(above, exit)
			if not level.is_empty():
				level.insert(0, at)
				level.append(landing)
				return level
	return PackedVector3Array()

func fit(path: PackedVector3Array, limit: float) -> Dictionary:
	if path.size() < 2:
		return {"path": PackedVector3Array(), "issue": "blocked", "length": 0.0}
	var length := TaskWireDrag.measure(path)
	if length > limit + FIT_TOLERANCE:
		return {"path": PackedVector3Array(), "issue": "short", "length": length}
	var shaped := PackedVector3Array([path[0]])
	var spare := maxf(0.0, limit - length)
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var span := _relax_span(a, b, spare)
		spare = maxf(0.0, spare - (TaskWireDrag.measure(span) - a.distance_to(b)))
		shaped.append_array(span.slice(1))
	var rounded := BenchCableView.round_corners(shaped, .32)
	if _path_clear(rounded):
		shaped = rounded
	return {"path": shaped, "issue": "", "length": TaskWireDrag.measure(shaped)}

func _relax_span(a: Vector3, b: Vector3, spare: float) -> PackedVector3Array:
	var result := PackedVector3Array([a, b])
	var length := a.distance_to(b)
	var lateral := Vector3(b.z - a.z, 0.0, a.x - b.x)
	if length < .16 or lateral.length_squared() < .001 or spare < .002:
		return result
	var support_id := support_for(a.lerp(b, .5))
	var on_surface := is_equal_approx(a.y, b.y) and absf(a.y - _rest_height(support_id)) < .001
	var bounds: Rect2 = room.supports[support_id].bounds
	var direction := lateral.normalized() if on_surface else Vector3.DOWN
	var amplitude := minf(length * .20, .16 if on_surface else .19)
	var segments := clampi(ceili(length / .085), 8, 26)
	# Retain the routed end points and reduce the bend if slack or clearance runs out.
	for attempt in range(6):
		var curve := PackedVector3Array([a])
		for i in range(1, segments):
			var t := float(i) / segments
			var envelope := sin(TAU * t) * pow(sin(PI * t), 2) if on_surface else 4.0 * t * (1.0 - t)
			curve.append(a.lerp(b, t) + direction * amplitude * envelope)
		curve.append(b)
		if on_surface and not _above_support(curve, bounds):
			amplitude *= .5
			continue
		if TaskWireDrag.measure(curve) <= length + spare and _path_clear(curve):
			return curve
		amplitude *= .5
	return result

func _above_support(path: PackedVector3Array, bounds: Rect2) -> bool:
	for point in path:
		if not bounds.has_point(Vector2(point.x, point.z)):
			return false
	return true

func _path_clear(path: PackedVector3Array) -> bool:
	for i in range(1, path.size()):
		if path[i].y < FLOOR_Y - .0001 or not _clear(path[i - 1], path[i]):
			return false
	return true

func flat_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not _within_floor(from) or not _within_floor(to):
		return PackedVector3Array()
	if _clear(from, to):
		return PackedVector3Array([from, to])
	var grid := _grid(from.y)
	var start := _reachable_cell(grid, from)
	var finish := _reachable_cell(grid, to)
	if start.x < 0 or finish.x < 0:
		return PackedVector3Array()
	var ids := grid.get_id_path(start, finish)
	if ids.is_empty():
		return PackedVector3Array()
	var raw := PackedVector3Array([from])
	for id in ids:
		raw.append(_world(id, from.y))
	raw.append(to)
	var points := PackedVector3Array([from])
	for i in range(2, raw.size()):
		if not _clear(points[-1], raw[i]):
			points.append(raw[i - 1])
	points.append(to)
	return _trim(points)

func _grid(y: float) -> AStarGrid2D:
	var key := roundi(y * 1000)
	if grids.has(key):
		return grids[key]
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, GRID_SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for box in obstacles:
		if y < box.position.y or y > box.end.y:
			continue
		# Expand by half a cell so a grid edge cannot cross a box between samples.
		var pad := Vector3(GRID_STEP * .51, 0, GRID_STEP * .51)
		var first := _cell(box.position - pad).clamp(Vector2i.ZERO, GRID_SIZE - Vector2i.ONE)
		var last := _cell(box.end + pad).clamp(Vector2i.ZERO, GRID_SIZE - Vector2i.ONE)
		grid.fill_solid_region(Rect2i(first, last - first + Vector2i.ONE))
	grids[key] = grid
	return grid

func _reachable_cell(grid: AStarGrid2D, from: Vector3) -> Vector2i:
	var center := _cell(from)
	var candidate := Vector2i(-1, -1)
	var best := INF
	for x in range(-3, 4):
		for z in range(-3, 4):
			var id := center + Vector2i(x, z)
			if not grid.region.has_point(id) or grid.is_point_solid(id):
				continue
			var point := _world(id, from.y)
			var distance := from.distance_squared_to(point)
			if distance < best and _clear(from, point):
				candidate = id
				best = distance
	return candidate

func _clear(a: Vector3, b: Vector3) -> bool:
	for box in obstacles:
		if box.has_point(a) or box.has_point(b) or box.intersects_segment(a, b) != null:
			return false
	return true

func _within_floor(point: Vector3) -> bool:
	return room.supports.floor.bounds.has_point(Vector2(point.x, point.z))

func _cell(point: Vector3) -> Vector2i:
	var offset := (Vector2(point.x, point.z) - GRID_MIN) / GRID_STEP
	return Vector2i(roundi(offset.x), roundi(offset.y))

func _world(cell: Vector2i, y: float) -> Vector3:
	var at := GRID_MIN + Vector2(cell) * GRID_STEP
	return Vector3(at.x, y, at.y)

func _trim(path: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for point in path:
		if result.is_empty() or point.distance_squared_to(result[-1]) > .00000001:
			result.append(point)
	return result
