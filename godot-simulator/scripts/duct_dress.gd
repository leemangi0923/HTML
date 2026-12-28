class_name TaskDuctDress
extends RefCounted

# Match the gap between the 14 mm pitch teeth in the 3D duct model.
const FIRST_GAP := .013
const PITCH := .014
const SLOTS_PER_WALL := 42
const REACH := .030
const EMPTY := [-1, -1, 0]
const WIRE_LENGTH := .8
const FLOOR := .008

var ducts: Array[Rect2]

func _init(rects: Array[Rect2]) -> void:
	ducts = rects

static func eligible(key: String) -> bool:
	for terminal in key.split("|"):
		if terminal.get_slice(".", 0) in ["CV", "OP", "PWR", "SIMROBOT"]:
			return false
	return true

static func row(slot: int) -> int:
	return 2 + floori(slot / float(SLOTS_PER_WALL * 2))

static func wall(slot: int) -> int:
	return floori(slot / float(SLOTS_PER_WALL)) % 2

static func valid_step(step: Variant) -> bool:
	if not step is Array or step.size() != 3:
		return false
	for i in range(3):
		var value: Variant = step[i]
		var low := -1 if i < 2 else -2
		var high := SLOTS_PER_WALL * 8 - 1 if i < 2 else 2
		if (not value is int and not value is float) or not is_finite(value) or value < low or value > high or value != floorf(value):
			return false
	if step[2] == 0:
		return true
	if step[0] < 0 or step[1] < 0:
		return false
	return absf(step[2]) == (1 if row(int(step[0])) == row(int(step[1])) else 2)

func position(slot: int, height := FLOOR) -> Vector3:
	var rect := ducts[row(slot)]
	return Vector3(rect.position.x + FIRST_GAP + (slot % SLOTS_PER_WALL) * PITCH, height,
		rect.position.y + .002 if wall(slot) == 0 else rect.end.y - .002)

func facing_row(pin: Vector3, direction := 0.0) -> int:
	var nearest := 2
	var distance := INF
	for i in range(2, ducts.size()):
		var rect := ducts[i]
		var delta := rect.get_center().y - pin.z
		if direction * delta < 0.0:
			continue
		if absf(delta) < distance:
			distance = absf(delta)
			nearest = i
	if not is_finite(distance):
		return facing_row(pin)
	return nearest

func candidates(pin: Vector3, direction := 0.0) -> Array[int]:
	var duct := facing_row(pin, direction)
	var rect := ducts[duct]
	var side := int(pin.z > rect.get_center().y)
	var slots: Array[int] = []
	var near := roundi((pin.x - rect.position.x - FIRST_GAP) / PITCH)
	for offset in [0, -1, 1, -2, 2]:
		var i: int = near + offset
		if i >= 0 and i < SLOTS_PER_WALL and absf(rect.position.x + FIRST_GAP + i * PITCH - pin.x) <= REACH:
			slots.append(((duct - 2) * 2 + side) * SLOTS_PER_WALL + i)
	return slots

func travel(step: Array) -> Array[int]:
	var a := int(step[0])
	var b := int(step[1])
	if a < 0 or b < 0:
		return []
	var first := row(a)
	var last := row(b)
	if first == last:
		return [first]
	var side := int(position(a).x + position(b).x > ducts[0].get_center().x + ducts[1].get_center().x)
	return [first, side, last]

func wire_length(a: Vector3, b: Vector3, nearest: Array) -> float:
	var route := _inside(a, b, nearest, 0.0)
	var needed := TaskWireDrag.measure(route) + .06
	return WIRE_LENGTH if needed <= WIRE_LENGTH else ceilf(needed / .10) * .10

func _lead(pin: Vector3, slot: int, lane: float) -> PackedVector3Array:
	if slot < 0:
		return PackedVector3Array([pin])
	var hole := position(slot)
	hole.x += lane * .1
	var inward := 1.0 if wall(slot) == 0 else -1.0
	return PackedVector3Array([pin, Vector3(hole.x, hole.y, hole.z - inward * .006), hole,
		Vector3(hole.x, hole.y, ducts[row(slot)].get_center().y + lane)])

func _inside(a: Vector3, b: Vector3, step: Array, lane: float) -> PackedVector3Array:
	var head := _lead(a, int(step[0]), lane)
	var tail := _lead(b, int(step[1]), lane)
	var route := travel(step)
	if route.size() == 3:
		var x := ducts[route[1]].get_center().x + lane
		head.append(Vector3(x, FLOOR, head[-1].z))
		head.append(Vector3(x, FLOOR, tail[-1].z))
	tail.reverse()
	head.append_array(tail)
	return head

func loose(a: Vector3, b: Vector3, step: Array, length: float, lane: float) -> Dictionary:
	var head := _lead(a, int(step[0]), lane)
	var tail := _lead(b, int(step[1]), lane)
	var start := head[-1]
	var finish := tail[-1]
	tail.reverse()
	var span := Vector2(finish.x - start.x, finish.z - start.z)
	var outward := span.orthogonal().normalized()
	if outward.is_zero_approx():
		outward = Vector2.DOWN
	var middle := Vector2((start.x + finish.x) / 2, (start.z + finish.z) / 2)
	if outward.dot(Vector2(.38, .3) - middle) < 0:
		outward = -outward
	outward = outward.rotated(lane * 12.0)
	var rise := Vector3(outward.x * .62, .82, outward.y * .62)
	var low := 0.0
	var high := length / 2.0
	var path := PackedVector3Array()
	var grip := Vector3.ZERO
	for i in range(13):
		var h := (low + high) / 2.0
		var left := start.lerp(finish, .36) + rise * h
		var right := start.lerp(finish, .64) + rise * h
		grip = left.lerp(right, .5)
		path = head.duplicate()
		path.append_array(PackedVector3Array([left, grip, right]))
		path.append_array(tail)
		path = BenchCableView.round_corners(path, .012)
		if TaskWireDrag.measure(path) < length:
			low = h
		else:
			high = h
	return {"path": path, "grip": grip}

func folded(a: Vector3, b: Vector3, step: Array, length: float, lane: float) -> PackedVector3Array:
	var route := travel(step)
	if route.is_empty() or step[2] == 0:
		return PackedVector3Array()
	var direct := _inside(a, b, step, lane)
	var vertical := route.size() == 3
	var direction := signf(step[2])
	var from_index := 4 if vertical else 3
	var next := direct[from_index + 1]
	var from := direct[from_index]
	var axis := Vector3.BACK if vertical else Vector3.RIGHT
	var across := Vector3.RIGHT if vertical else Vector3.BACK
	var rect := ducts[route[1] if vertical else route[0]]
	var edge := rect.end if direction > 0 else rect.position
	var start := from if from.dot(axis) * direction <= next.dot(axis) * direction else next
	var room := ((edge.y if vertical else edge.x) - start.dot(axis)) * direction - .007
	var slack := length - TaskWireDrag.measure(direct)
	if slack < -.001 or room < .025:
		return PackedVector3Array()
	var folds := clampi(ceili((slack + .018) / (room * 2.0)), 1, 4)
	var low := 0.0
	var high := room
	var path := PackedVector3Array()
	for i in range(13):
		var reach := (low + high) / 2.0
		var fold := PackedVector3Array([start])
		for turn in range(folds):
			var lane_a := across * (.002 + turn * .0025)
			var lane_b := lane_a + across * .0015
			fold.append(start + lane_a + axis * direction * reach)
			fold.append(start + lane_b + axis * direction * reach)
			fold.append(start + lane_b)
		var result := direct.slice(0, from_index + 1)
		if start != from:
			result.append_array(fold)
			result.append(start)
		else:
			result.append_array(fold.slice(1))
		result.append_array(direct.slice(from_index + (1 if start == from else 2)))
		path = BenchCableView.round_corners(result, .002)
		if TaskWireDrag.measure(path) < length:
			low = reach
		else:
			high = reach
	return path if absf(TaskWireDrag.measure(path) - length) < .003 else PackedVector3Array()
