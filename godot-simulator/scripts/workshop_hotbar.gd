class_name TaskWorkshopHotbar
extends PanelContainer

signal slot_selected(index: int)

const SLOT_COUNT := 9
const SLOT_SIZE := 44
const TOOL_ICONS := preload("res://assets/workshop_tools.png")

var buttons: Array[Button] = []
var entries: Array = []
var selected := -1
var selected_name := ""
var icons: Array[AtlasTexture] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = "HotbarFrame"
	for i in range(15):
		var icon := AtlasTexture.new()
		icon.atlas = TOOL_ICONS
		icon.region = Rect2(i * 24, 0, 24, 24)
		icons.append(icon)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	add_child(row)
	for i in range(SLOT_COUNT):
		var button := Button.new()
		button.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		button.theme_type_variation = "HotbarSlot"
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.pressed.connect(choose.bind(i))
		row.add_child(button)
		var key := Label.new()
		key.text = str(i + 1)
		key.position = Vector2(4, 2)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key.add_theme_font_size_override("font_size", 10)
		key.add_theme_color_override("font_color", TaskWorkshopTheme.MUTED)
		button.add_child(key)
		buttons.append(button)

func show_tools(tools: Array, equipped: String) -> void:
	entries = tools
	selected = -1
	selected_name = ""
	for i in range(buttons.size()):
		var button := buttons[i]
		var entry: Array = entries[i] if i < entries.size() else []
		if not entry.is_empty() and entry[0] == equipped:
			selected = i
			selected_name = entry[1]
		button.disabled = entry.is_empty() or not entry[3]
		button.tooltip_text = "" if entry.is_empty() else "%d · %s" % [i + 1, entry[1]]
		button.icon = null if entry.is_empty() or entry[2] < 0 else icons[entry[2]]
		button.text = "" if entry.is_empty() else entry[4]
		button.modulate.a = .65 if entry.is_empty() else 1.0
		button.set_pressed_no_signal(selected == i)

func choose(index: int) -> void:
	if index >= 0 and index < entries.size() and entries[index][3]:
		slot_selected.emit(index)

func cycle(direction: int) -> void:
	var start := selected
	if start < 0:
		start = -1 if direction > 0 else 0
	for step in range(1, entries.size() + 1):
		var candidate := posmod(start + step * direction, entries.size())
		if candidate == selected:
			return
		if entries[candidate][3]:
			choose(candidate)
			return
