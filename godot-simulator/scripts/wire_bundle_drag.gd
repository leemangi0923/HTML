class_name TaskWireBundleDrag
extends RefCounted

const MIN_HEIGHT := .0145

var members: Array[TaskWireDrag] = []
var anchors := PackedVector3Array()
var marker_start := Vector3.ZERO
var movement := Vector3.ZERO
var wanted := Vector3.ZERO
var fittings := TaskWireSpace.new()
var original_contacts: Dictionary = {}
var moved := false

func begin(ropes: Array[TaskWireDrag], marker: Vector3, solids: Array[AABB]) -> void:
	members = ropes
	marker_start = marker
	for rope in members:
		anchors.append(rope.held_at)
	for solid in solids:
		var expanded := solid.grow(.011)
		if not expanded.has_point(marker_start):
			fittings.solids.append(expanded)
	for a in range(members.size()):
		for b in range(a):
			if _touches(members[a].points, members[b].points):
				original_contacts[Vector2i(a, b)] = true

func hold_target(which: int, target: Vector3) -> void:
	wanted = target - anchors[which]

func step(delta: float) -> void:
	_move_toward(wanted, delta)

func settle() -> void:
	# Settle the fastener as a unit while individual strands sag.
	for i in range(12):
		_move_toward(movement + Vector3.DOWN * minf(.017, .0025 * (i + 1)), 1.0 / 60.0)

func marker_position() -> Vector3:
	return marker_start + movement

func _move_toward(target: Vector3, delta: float) -> void:
	if not _allowed(target):
		var valid := 0.0
		var denied := 1.0
		for i in range(8):
			var fraction := (valid + denied) * .5
			if _allowed(movement.lerp(target, fraction)):
				valid = fraction
			else:
				denied = fraction
		target = movement.lerp(target, valid)
	if not _advance(target, delta) and not target.is_equal_approx(movement):
		_advance(movement.lerp(target, .5), delta)

func _allowed(target: Vector3) -> bool:
	var marker := marker_start + target
	if marker.y < MIN_HEIGHT or marker.y > TaskWireDrag.MAX_HEIGHT:
		return false
	if not Rect2(0, 0, .760, .600).has_point(Vector2(marker.x, marker.z)):
		return false
	if fittings.segment_blocked(marker_position(), marker):
		return false
	for i in range(members.size()):
		if not members[i].can_hold(anchors[i] + target):
			return false
	return true

func _advance(target: Vector3, delta: float) -> bool:
	var positions := []
	var previous_positions := []
	for rope in members:
		positions.append(rope.points)
		previous_positions.append(rope.previous)
	var success := true
	for i in range(members.size()):
		var rope := members[i]
		rope.held_at = anchors[i] + target
		if not rope.step(delta):
			success = false
			break
	if not success or _created_overlap():
		for i in range(members.size()):
			members[i].points = positions[i]
			members[i].previous = previous_positions[i]
			members[i].held_at = anchors[i] + movement
		return false
	if target.distance_squared_to(movement) > .00000025:
		moved = true
	movement = target
	return true

func _created_overlap() -> bool:
	for a in range(members.size()):
		for b in range(a):
			if Vector2i(a, b) not in original_contacts and _touches(members[a].points, members[b].points):
				return true
	return false

func _touches(first: PackedVector3Array, second: PackedVector3Array) -> bool:
	for i in range(1, first.size()):
		var a := first[i - 1]
		var b := first[i]
		var bounds := AABB(a.min(b), (a - b).abs()).grow(TaskWireSpace.WIRE_SEPARATION)
		for j in range(1, second.size()):
			var c := second[j - 1]
			var d := second[j]
			if not bounds.intersects(AABB(c.min(d), (c - d).abs()).grow(.00001)):
				continue
			if TaskWireSpace.segment_distance(a, b, c, d) < TaskWireSpace.WIRE_SEPARATION:
				return true
	return false
