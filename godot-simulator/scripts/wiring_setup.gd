class_name TaskWiringSetup
extends RefCounted

const MAX_GUIDES := 6
const MAX_BUNDLES := 48
const MAX_HMI_TIES := 30
const MAX_SHAPE_POINTS := 144
const SHAPE_SCALE := 10000.0
const MAX_ROOM_GUIDES := 6
const ROOM_GROUPS := ["OP", "PWR", "CV"]

var clamped: Dictionary = {}
var crimped: Dictionary = {}
var guides: Dictionary = {}
var shapes: Dictionary = {}
var dress: Dictionary = {}
var room_guides: Dictionary = {}
var bundles: Array = []
var hmi_ties: Array = []
var hmi_band := {"edges": [], "coverage": 0.0, "tucked": false}

static func hmi_edge(key: String) -> bool:
	return not key.contains("SIMROBOT.") and (key.begins_with("OP.") or key.contains("|OP."))

static func hmi_run(key: String) -> bool:
	return hmi_edge(key) and not (key.begins_with("OP.") and key.contains("|OP.")) and not key.contains("PWR.") and not key.contains("CV.")


static func edge(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a

func is_tight(pair: Array) -> bool:
	return clamped.has(pair[0]) and clamped.has(pair[1])

func toggle_clamp(terminal: String) -> void:
	if clamped.has(terminal):
		clamped.erase(terminal)
	else:
		clamped[terminal] = true

func tighten_all(wires: Array) -> void:
	clamped.clear()
	for pair: Array in wires:
		for terminal: String in pair:
			clamped[terminal] = true

func remove_unused(wires: Array) -> void:
	var ends := {}
	var edges := {}
	for pair: Array in wires:
		ends[pair[0]] = true
		ends[pair[1]] = true
		edges[edge(pair[0], pair[1])] = true
	for terminal in clamped.keys():
		if terminal not in ends:
			clamped.erase(terminal)
	for key in guides.keys():
		if key not in edges:
			guides.erase(key)
	for key in crimped.keys():
		if key not in edges:
			crimped.erase(key)
	for key in shapes.keys():
		if key not in edges:
			shapes.erase(key)
	for key in dress.keys():
		if key not in edges:
			dress.erase(key)
	for index in range(bundles.size() - 1, -1, -1):
		var bundle: Dictionary = bundles[index]
		bundle.edges = bundle.edges.filter(func(key: String) -> bool: return key in edges)
		if bundle.edges.size() < 2:
			bundles.remove_at(index)

func refresh_hmi(wires: Array) -> void:
	var available := {}
	var runs: Array = []
	for pair: Array in wires:
		var key := edge(pair[0], pair[1])
		if hmi_edge(key):
			available[key] = true
		if hmi_run(key):
			runs.append(key)
	for i in range(hmi_ties.size() - 1, -1, -1):
		var tie: Dictionary = hmi_ties[i]
		tie.edges = tie.edges.filter(func(key: String) -> bool: return key in available)
		if tie.edges.size() < 2:
			hmi_ties.remove_at(i)
	hmi_band.edges = hmi_band.edges.filter(func(key: String) -> bool: return key in runs)
	if hmi_band.edges.size() != runs.size() or runs.is_empty():
		hmi_band.coverage = 0.0
		hmi_band.tucked = false

func snapshot() -> Dictionary:
	return {"clamped": clamped, "crimped": crimped, "guides": guides, "shapes": shapes,
		"dress": dress, "bundles": bundles, "room_guides": room_guides, "hmi_ties": hmi_ties, "hmi_band": hmi_band}

func restore(saved: Dictionary, wires: Array) -> void:
	if saved.is_empty():
		tighten_all(wires)
		crimped.clear()
		for pair: Array in wires:
			crimped[edge(pair[0], pair[1])] = true
		guides.clear()
		shapes.clear()
		dress.clear()
		room_guides.clear()
		bundles.clear()
		hmi_ties.clear()
		hmi_band = {"edges": [], "coverage": 0.0, "tucked": false}
		return
	clamped = saved.clamped.duplicate()
	crimped = saved.get("crimped", {}).duplicate()
	guides = saved.guides.duplicate(true)
	shapes = saved.get("shapes", {}).duplicate(true)
	dress = saved.get("dress", {}).duplicate(true)
	room_guides = saved.get("room_guides", {}).duplicate(true)
	bundles = saved.bundles.duplicate(true)
	hmi_ties = saved.get("hmi_ties", []).duplicate(true)
	hmi_band = saved.get("hmi_band", {"edges": [], "coverage": 0.0, "tucked": false}).duplicate(true)

static func encode_shape(path: PackedVector3Array) -> Array:
	var encoded := []
	for point in path:
		encoded.append_array([roundi(point.x * SHAPE_SCALE), roundi(point.y * SHAPE_SCALE), roundi(point.z * SHAPE_SCALE)])
	return encoded

static func decode_shape(encoded: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in range(0, encoded.size(), 3):
		var point := Vector3(encoded[i], encoded[i + 1], encoded[i + 2]) / SHAPE_SCALE
		if result.is_empty() or not point.is_equal_approx(result[-1]):
			result.append(point)
	return result

static func valid_state(data: Variant, wires: Array) -> bool:
	if not data is Dictionary or not data.get("clamped") is Dictionary or not data.get("guides") is Dictionary:
		return false
	if not data.get("bundles") is Array or data.bundles.size() > MAX_BUNDLES:
		return false
	var terminals := {}
	var edges := {}
	for pair: Array in wires:
		terminals[pair[0]] = true
		terminals[pair[1]] = true
		edges[edge(pair[0], pair[1])] = true
	for terminal in data.clamped:
		if terminal not in terminals or data.clamped[terminal] != true:
			return false
	var prepared: Variant = data.get("crimped", {})
	if not prepared is Dictionary:
		return false
	for key in prepared:
		if key not in edges or prepared[key] != true:
			return false
	for key in data.guides:
		var points: Variant = data.guides[key]
		if key not in edges or not points is Array or points.size() > MAX_GUIDES:
			return false
		for point in points:
			if not _valid_point(point):
				return false
	var shapes_data: Variant = data.get("shapes", {})
	if not shapes_data is Dictionary:
		return false
	for key in shapes_data:
		if key not in edges or not _valid_shape(shapes_data[key]):
			return false
	var dressed: Variant = data.get("dress", {})
	if not dressed is Dictionary:
		return false
	for key in dressed:
		if key not in edges or not TaskDuctDress.eligible(key) or not TaskDuctDress.valid_step(dressed[key]):
			return false
	var room_points: Variant = data.get("room_guides", {})
	if not room_points is Dictionary:
		return false
	for group in room_points:
		var points: Variant = room_points[group]
		if group not in ROOM_GROUPS or not points is Array or points.size() > MAX_ROOM_GUIDES:
			return false
		for site in points:
			if not valid_room_guide(site):
				return false
	for bundle in data.bundles:
		if not bundle is Dictionary or bundle.get("kind") not in ["tie", "band"] or not _valid_point(bundle.get("at")):
			return false
		var height: Variant = bundle.get("height", .017)
		if (not height is float and not height is int) or not is_finite(height):
			return false
		if height < TaskWireBundleDrag.MIN_HEIGHT or height > TaskWireDrag.MAX_HEIGHT:
			return false
		if not bundle.get("along_x", true) is bool:
			return false
		if not bundle.get("edges") is Array or bundle.edges.size() < 2:
			return false
		var seen := {}
		for key in bundle.edges:
			if not key is String or key not in edges or key in seen:
				return false
			seen[key] = true
	return _valid_hmi(data, edges)

static func _valid_hmi(data: Dictionary, edges: Dictionary) -> bool:
	var ties: Variant = data.get("hmi_ties", [])
	if not ties is Array or ties.size() > MAX_HMI_TIES:
		return false
	for tie in ties:
		if not tie is Dictionary or not _valid_hmi_edges(tie.get("edges"), edges, false) or tie.edges.size() < 2:
			return false
		if not tie.get("cut") is bool:
			return false
		var at: Variant = tie.get("at")
		if not at is Array or at.size() != 3:
			return false
		for coordinate in at:
			if (not coordinate is float and not coordinate is int) or not is_finite(coordinate) or absf(coordinate) > .75:
				return false
	var band: Variant = data.get("hmi_band", {"edges": [], "coverage": 0.0, "tucked": false})
	if not band is Dictionary or not _valid_hmi_edges(band.get("edges"), edges, true) or not band.get("tucked") is bool:
		return false
	var coverage: Variant = band.get("coverage")
	if (not coverage is float and not coverage is int) or not is_finite(coverage) or coverage < 0 or coverage > 1:
		return false
	if band.tucked and coverage != 1:
		return false
	return coverage == 0 or (not band.edges.is_empty() and band.edges.size() == edges.keys().filter(hmi_run).size())

static func _valid_hmi_edges(keys: Variant, edges: Dictionary, run: bool) -> bool:
	if not keys is Array:
		return false
	var seen := {}
	for key in keys:
		if not key is String or not edges.has(key) or seen.has(key) or not hmi_edge(key) or (run and not hmi_run(key)):
			return false
		seen[key] = true
	return true

static func _valid_point(point: Variant) -> bool:
	if not point is Array or point.size() != 2:
		return false
	for coordinate in point:
		if (not coordinate is float and not coordinate is int) or not is_finite(coordinate):
			return false
	return point[0] >= 0 and point[0] <= .760 and point[1] >= 0 and point[1] <= .600

static func valid_room_guide(point: Variant) -> bool:
	if not point is Array or point.size() != 2:
		return false
	for coordinate in point:
		if (not coordinate is float and not coordinate is int) or not is_finite(coordinate):
			return false
	return absf(point[0]) <= 2.55 and absf(point[1]) <= 2.0

static func _valid_shape(encoded: Variant) -> bool:
	if not encoded is Array or encoded.size() < 6 or encoded.size() % 3 != 0 or encoded.size() > MAX_SHAPE_POINTS * 3:
		return false
	var limits := [7600, 1450, 6000]
	for i in range(encoded.size()):
		var value: Variant = encoded[i]
		if not (value is int or value is float) or not is_finite(value) or value < 0 or value > limits[i % 3]:
			return false
		if floorf(value) != value:
			return false
	return true
