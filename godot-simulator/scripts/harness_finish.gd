class_name TaskHarnessFinish
extends RefCounted

const TIE_REACH := .080
const END_MARGIN := .016

static func crossed(paths: Dictionary, camera: Camera3D, start: Vector2, finish: Vector2, endpoints: bool) -> Dictionary:
	var found := {}
	for key: String in paths:
		var path: PackedVector3Array = paths[key]
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			if camera.is_position_behind(a) or camera.is_position_behind(b):
				continue
			var screen_a := camera.unproject_position(a)
			var screen_b := camera.unproject_position(b)
			var hit: Variant = Geometry2D.segment_intersects_segment(start, finish, screen_a, screen_b)
			if hit == null or screen_a.distance_squared_to(screen_b) < .001:
				continue
			var at := a.lerp(b, screen_a.distance_to(hit) / screen_a.distance_to(screen_b))
			if endpoints or (at.distance_to(path[0]) >= END_MARGIN and at.distance_to(path[-1]) >= END_MARGIN):
				found[key] = at
				break
	return found

static func projected_path(path: PackedVector3Array, camera: Camera3D, pixel: Vector2, radius: float, from := 0.0, through := INF) -> float:
	var distance := 0.0
	var best := radius
	var picked := -1.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var span := a.distance_to(b)
		if distance <= through and distance + span >= from and not camera.is_position_behind(a) and not camera.is_position_behind(b):
			var screen_a := camera.unproject_position(a)
			var screen_b := camera.unproject_position(b)
			var nearest := Geometry2D.get_closest_point_to_segment(pixel, screen_a, screen_b)
			var gap := pixel.distance_to(nearest)
			if gap < best and screen_a.distance_squared_to(screen_b) > .001:
				var projected := distance + span * screen_a.distance_to(nearest) / screen_a.distance_to(screen_b)
				if projected >= from and projected <= through:
					best = gap
					picked = projected
		distance += span
	return picked

static func point_along(path: PackedVector3Array, at: float) -> Vector3:
	for i in range(1, path.size()):
		var span := path[i - 1].distance_to(path[i])
		if at <= span and span > 0.0:
			return path[i - 1].lerp(path[i], at / span)
		at -= span
	return path[-1]

static func spiral(path: PackedVector3Array, coverage: float) -> PackedVector3Array:
	var curve := PackedVector3Array()
	var length := TaskWireDrag.measure(path)
	var steps := maxi(2, ceili(coverage * length / .0035))
	var segment := 1
	var traveled := 0.0
	for i in range(steps + 1):
		var distance := length * coverage * float(i) / steps
		var span := path[segment - 1].distance_to(path[segment])
		while distance > traveled + span and segment < path.size() - 1:
			traveled += span
			segment += 1
			span = path[segment - 1].distance_to(path[segment])
		if span < .000001:
			continue
		var forward := (path[segment] - path[segment - 1]) / span
		var radial := forward.cross(Vector3.UP if absf(forward.y) < .95 else Vector3.RIGHT).normalized()
		var ratio := clampf((distance - traveled) / span, 0.0, 1.0)
		var axis_point := path[segment - 1].lerp(path[segment], ratio)
		curve.append(axis_point + radial.rotated(forward, distance * TAU / .017) * .0075)
	return curve

static func fit_ties(path: PackedVector3Array, key: String, ties: Array, panel: Node3D) -> PackedVector3Array:
	for tie: Dictionary in ties:
		var lane: int = tie.edges.find(key)
		if lane < 0:
			continue
		var center := panel.to_global(Vector3(tie.at[0], tie.at[1], tie.at[2]))
		var best := .044
		var segment := -1
		for i in range(1, path.size()):
			var closest := Geometry3D.get_closest_point_to_segment(center, path[i - 1], path[i])
			if center.distance_to(closest) < best:
				best = center.distance_to(closest)
				segment = i
		if segment >= 0 and center.distance_to(path[0]) > END_MARGIN and center.distance_to(path[-1]) > END_MARGIN:
			var shift: float = (float(lane) - (tie.edges.size() - 1) / 2.0) * .0025
			path.insert(segment, center + panel.global_basis.x * shift)
	return path
