class_name BenchWireState
extends RefCounted

const ENDS := ["TB.1.t", "R1.13"]
const DEFAULT_BEND := Vector2(-0.009, 0.033)
# These limits keep the path in the open corridor between the two fixtures.
const BEND_MIN := Vector2(-0.042, 0.028)
const BEND_MAX := Vector2(0.044, 0.046)
const SCHEMA := 1

var inserted: Array[String] = []
var tightened: Array[String] = []
var bend := DEFAULT_BEND

func insert(id: String) -> bool:
	if id not in ENDS or id in inserted:
		return false
	inserted.append(id)
	return true

func toggle_screw(id: String) -> bool:
	if id not in inserted:
		return false
	if id in tightened:
		tightened.erase(id)
	else:
		tightened.append(id)
	return true

func remove(id: String) -> bool:
	if id not in inserted or id in tightened:
		return false
	inserted.erase(id)
	return true

func conducts(from_id: String, to_id: String) -> bool:
	if tightened.size() != 2:
		return false
	# TB.1.t and TB.1.b share a conductor in this training fixture.
	from_id = ENDS[0] if from_id == "TB.1.b" else from_id
	to_id = ENDS[0] if to_id == "TB.1.b" else to_id
	return from_id != to_id and from_id in ENDS and to_id in ENDS

func snapshot() -> Dictionary:
	return {
		"schema": SCHEMA,
		"inserted": inserted.duplicate(),
		"tightened": tightened.duplicate(),
		"bend": [bend.x, bend.y],
	}

func restore(data: Variant) -> bool:
	if not data is Dictionary or data.get("schema") != SCHEMA:
		return false
	var new_inserted: Variant = data.get("inserted")
	var new_tightened: Variant = data.get("tightened")
	var coords: Variant = data.get("bend")
	if not _valid_ends(new_inserted) or not _valid_ends(new_tightened):
		return false
	for id in new_tightened:
		if id not in new_inserted:
			return false
	if not coords is Array or coords.size() != 2:
		return false
	for value in coords:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return false
	var new_bend := Vector2(coords[0], coords[1])
	if not new_bend.is_finite() or new_bend != new_bend.clamp(BEND_MIN, BEND_MAX):
		return false
	inserted.assign(new_inserted)
	tightened.assign(new_tightened)
	bend = new_bend
	return true

static func _valid_ends(ids: Variant) -> bool:
	if not ids is Array or ids.size() > ENDS.size():
		return false
	for id in ids:
		if typeof(id) != TYPE_STRING or id not in ENDS or ids.count(id) != 1:
			return false
	return true
