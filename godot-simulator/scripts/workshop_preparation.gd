class_name TaskWorkshopPreparation
extends Node3D

signal focus_requested(at: Vector3)
signal changed
signal material_placed

const ITEMS := {
	"opplate": ["HMI 철판", "robot", Vector3(1.87, .86, -1.24), Vector2(.375, .27)],
	"opkit": ["HMI와 주변 기구", "robot", Vector3(.94, .86, -1.39), Vector2(.29, .26)],
	"wood": ["작업용 나무판", "floor", Vector3(-1.33, 0, 1.04), Vector2(1.55, 1.08)],
	"panel": ["제어판 철판", "wood", Vector3(-1.33, .053, 1.04), Vector2(.76, .60)],
	"frames": ["덕트 6개와 찬넬 3개", "desk", Vector3(-1.93, .729, -.95), Vector2(.38, .30)],
	"devices": ["제어판 기구 18세트", "desk", Vector3(-.75, .729, -1.36), Vector2(.31, .36)],
}
const PREP_ORDER := ["wood", "panel", "opplate", "opkit", "frames", "devices"]
const DESTINATIONS := {"floor": "준비 바닥", "wood": "작업용 나무판", "robot": "로봇 상판", "desk": "배선 책상"}

var room: TaskWorkshopRoom
var placed: Dictionary = {}
var completed := false
var tray_allowed := true
var elapsed := 0.0
var held := ""
var markers := Node3D.new()
var tray: PanelContainer
var buttons: Dictionary = {}
var notice: Label
var clock: Label
var progress_text: Label
var progress_bar: ProgressBar
var begin_button: Button
var outlines: Dictionary = {}
var stock: Dictionary = {}

func setup(scene_room: TaskWorkshopRoom, hud: CanvasLayer, theme: Theme) -> void:
	room = scene_room
	add_child(markers)
	for key in ITEMS:
		var item: Array = ITEMS[key]
		var origin: Vector3 = item[2]
		var size: Vector2 = item[3]
		var guide := Node3D.new()
		guide.position = origin + Vector3.UP * .003
		markers.add_child(guide)
		for side in [-1, 1]:
			TaskEquipmentMesh.block(guide, Vector3(side * size.x / 2, 0, 0), Vector3(.008, .003, size.y), Color("#e9b643"))
			TaskEquipmentMesh.block(guide, Vector3(0, 0, side * size.y / 2), Vector3(size.x, .003, .008), Color("#e9b643"))
		outlines[key] = guide
		if key in ["opkit", "panel", "frames", "devices"]:
			var part := Node3D.new()
			part.position = origin
			markers.add_child(part)
			stock[key] = part
			_build_stock(key, part, size)

	tray = PanelContainer.new()
	tray.custom_minimum_size.x = 246
	tray.theme = theme
	tray.theme_type_variation = "SidePane"
	hud.add_child(tray)
	tray.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	tray.offset_left = 6
	tray.offset_right = 252
	tray.offset_top = TaskWorkshopTheme.BODY_TOP
	tray.offset_bottom = -75
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	tray.add_child(list)
	var head := HBoxContainer.new()
	list.add_child(head)
	var title := Label.new()
	title.text = "재료함"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	head.add_child(title)
	clock = Label.new()
	clock.text = "0:00"
	clock.add_theme_color_override("font_color", TaskWorkshopTheme.MUTED)
	head.add_child(clock)
	var completion := HBoxContainer.new()
	completion.add_theme_constant_override("separation", 10)
	list.add_child(completion)
	progress_bar = ProgressBar.new()
	progress_bar.show_percentage = false
	progress_bar.max_value = ITEMS.size()
	progress_bar.custom_minimum_size.y = 5
	progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	completion.add_child(progress_bar)
	progress_text = Label.new()
	progress_text.add_theme_color_override("font_color", TaskWorkshopTheme.SUCCESS)
	progress_text.add_theme_font_size_override("font_size", 12)
	completion.add_child(progress_text)
	for key in ITEMS:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.pressed.connect(pick.bind(key))
		list.add_child(button)
		buttons[key] = button
	begin_button = Button.new()
	begin_button.text = "과제 시작"
	begin_button.theme_type_variation = "PrimaryAction"
	begin_button.focus_mode = Control.FOCUS_NONE
	begin_button.pressed.connect(begin_work)
	list.add_child(begin_button)
	notice = Label.new()
	notice.custom_minimum_size.x = 218
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_size_override("font_size", 13)
	list.add_child(notice)
	refresh()

func _build_stock(key: String, part: Node3D, size: Vector2) -> void:
	if key == "panel":
		TaskEquipmentMesh.block(part, Vector3.UP * .004, Vector3(size.x, .007, size.y), Color("#9eacb5"))
		return
	var ink := Color("#546775")
	TaskEquipmentMesh.block(part, Vector3.UP * .01, Vector3(size.x, .02, size.y), ink)
	match key:
		"frames":
			for i in range(9):
				TaskEquipmentMesh.block(part, Vector3(0, .034, -.125 + i * .030),
					Vector3(.32, .028, .015), Color("#c0ced3") if i >= 6 else Color("#e7e6db"))
		"opkit":
			TaskEquipmentMesh.block(part, Vector3(-.018, .032, -.049), Vector3(.21, .021, .099), Color("#293743"))
			for i in range(10):
				var color: Color = [Color("#be3f45"), Color("#31975e"), Color("#e3bd43")][i % 3]
				TaskEquipmentMesh.round_part(part, Vector3(-.11 + (i % 5) * .053, .033, .038 + (i / 5) * .043), .013, .027, color)
		"devices":
			for i in range(18):
				TaskEquipmentMesh.block(part, Vector3(-.128 + (i % 6) * .051, .042, -.111 + (i / 6) * .107),
					Vector3(.038, .06, .073), Color("#bbc6ca").darkened((i % 4) * .12))

func _process(delta: float) -> void:
	if not completed and tray != null:
		elapsed += delta
		var seconds := int(elapsed)
		var value := "%d:%02d" % [seconds / 60, seconds % 60]
		if clock.text != value:
			clock.text = value

func pick(key: String, focus_target := true) -> void:
	if completed or key not in ITEMS:
		return
	if held == key:
		cancel()
		return
	held = key
	refresh()
	if focus_target:
		focus_requested.emit(ITEMS[key][2])

func place(surface: String, at: Vector3) -> bool:
	if held.is_empty():
		return false
	var slot: Array = ITEMS[held]
	var center: Vector3 = slot[2]
	var size: Vector2 = slot[3]
	var area := Rect2(Vector2(center.x, center.z) - size / 2.0, size)
	if slot[1] != surface or not area.grow(.016).has_point(Vector2(at.x, at.z)) or (held == "panel" and not placed.has("wood")):
		notice.text = "해당 재료의 표시된 준비 자리에 놓으세요."
		return false
	placed[held] = true
	held = ""
	refresh()
	material_placed.emit()
	return true

func cancel() -> bool:
	if held.is_empty():
		return false
	held = ""
	refresh()
	return true

func begin_work() -> bool:
	if completed or placed.size() != ITEMS.size() or not held.is_empty():
		return false
	completed = true
	refresh()
	changed.emit()
	return true

func guidance() -> String:
	if not held.is_empty():
		if held == "panel" and not placed.has("wood"):
			return "4번 작업용 나무판을 준비 바닥에 먼저 놓으세요."
		return "%s → %s의 노란 자리를 누르세요." % [ITEMS[held][0], DESTINATIONS[ITEMS[held][1]]]
	for key in PREP_ORDER:
		if not placed.has(key):
			return "%d번 %s 선택 → %s에 놓기" % [ITEMS.keys().find(key) + 2, ITEMS[key][0], DESTINATIONS[ITEMS[key][1]]]
	return "준비 완료 · 상단의 과제 시작을 누르세요."

func set_tray_allowed(enabled: bool) -> void:
	tray_allowed = enabled
	tray.visible = not completed and tray_allowed

func refresh() -> void:
	tray.visible = not completed and tray_allowed
	progress_bar.value = placed.size()
	progress_text.text = "%d/%d" % [placed.size(), ITEMS.size()]
	room.show_preparation_materials(completed or placed.has("wood"), completed or placed.has("opplate"), completed)
	for key in ITEMS:
		var button: Button = buttons[key]
		button.text = "%s  %s" % ["✓" if placed.has(key) else "·", ITEMS[key][0]]
		button.disabled = placed.has(key)
		button.set_pressed_no_signal(held == key)
		outlines[key].visible = not completed and held == key
		if key in stock:
			stock[key].visible = not completed and placed.has(key)
	begin_button.disabled = placed.size() != ITEMS.size() or not held.is_empty()
	notice.text = guidance()
	notice.add_theme_color_override("font_color", TaskWorkshopTheme.MUTED if held.is_empty() else TaskWorkshopTheme.AMBER)

func snapshot() -> Dictionary:
	return {"ready": completed, "elapsed": elapsed, "placed": placed.duplicate()}

static func valid_state(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("ready") is bool or not saved.get("placed") is Dictionary:
		return false
	var seconds: Variant = saved.get("elapsed")
	if (not seconds is float and not seconds is int) or not is_finite(seconds) or seconds < 0:
		return false
	for key in saved.placed:
		if key not in ITEMS or saved.placed[key] != true:
			return false
	return not saved.ready or saved.placed.size() == ITEMS.size()

func restore(saved: Dictionary) -> void:
	completed = saved.get("ready", true)
	elapsed = saved.get("elapsed", 0.0)
	placed.assign(saved.get("placed", {}))
	if completed:
		for key in ITEMS:
			placed[key] = true
	held = ""
	refresh()
