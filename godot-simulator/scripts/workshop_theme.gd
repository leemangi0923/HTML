class_name TaskWorkshopTheme
extends RefCounted

const INK := Color("#1a1e21")
const MUTED := Color("#59626a")
const ACCENT := Color("#f3c11b")
const AMBER := Color("#88500c")
const SELECTED_INK := Color("#261f00")
const SUCCESS := Color("#1d7f47")
const BODY_TOP := 57

static func create() -> Theme:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Arial"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", INK)
	theme.set_color("default_color", "RichTextLabel", INK)
	theme.set_color("font_color", "LineEdit", INK)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_stylebox("normal", "LineEdit", _shape("#ffffff", "#a9b4bb", 5, 8, 6))
	theme.set_stylebox("panel", "PopupMenu", _shape("#f7f8f8", "#a9b4bb", 5, 5, 4))
	theme.set_stylebox("hover", "PopupMenu", _shape("#f3c11b", "", 4, 5, 4))
	theme.set_color("font_color", "PopupMenu", INK)
	theme.set_color("font_hover_color", "PopupMenu", SELECTED_INK)
	theme.set_color("font_disabled_color", "PopupMenu", MUTED)
	theme.set_stylebox("panel", "PanelContainer", _shape("#f7f8f8", "#cdd4d8", 12, 14, 12))
	theme.set_type_variation("WorkshopChrome", "PanelContainer")
	theme.set_stylebox("panel", "WorkshopChrome", _shape("#f7f8f8", "#cdd4d8", 11, 8, 7))
	theme.set_type_variation("TopBar", "PanelContainer")
	theme.set_stylebox("panel", "TopBar", _shape("#f7f8f8", "#cdd4d8", 0, 10, 5))
	theme.set_type_variation("SidePane", "PanelContainer")
	theme.set_stylebox("panel", "SidePane", _shape("#f7f8f8", "#cdd4d8", 0, 12, 12))
	theme.set_type_variation("ChecklistRow", "PanelContainer")
	theme.set_stylebox("panel", "ChecklistRow", _shape("#edf0f1", "#d6dde0", 6, 8, 7))
	theme.set_type_variation("StageAction", "Button")
	_buttons(theme, "StageAction", 4, 9, 9)
	theme.set_type_variation("HotbarFrame", "PanelContainer")
	theme.set_stylebox("panel", "HotbarFrame", _shape("#18232be8", "#63747d", 11, 6, 6))
	theme.set_type_variation("HotbarSlot", "Button")
	_buttons(theme, "HotbarSlot", 4, 4, 4)
	theme.set_stylebox("normal", "HotbarSlot", _shape("#e7edef", "#bcc8cd", 7, 4, 4))
	theme.set_stylebox("disabled", "HotbarSlot", _shape("#ccd7dc", "#bac7ce", 7, 4, 4))
	var selected := _shape("#ffce40", "#ffe28c", 7, 4, 4)
	selected.set_border_width_all(2)
	theme.set_stylebox("pressed", "HotbarSlot", selected)
	theme.set_type_variation("MaterialAction", "Button")
	_buttons(theme, "MaterialAction", 3, 6, 6)
	theme.set_type_variation("ShortcutBadge", "PanelContainer")
	theme.set_stylebox("panel", "ShortcutBadge", _shape("#e0e5e8", "#cdd4d8", 4, 4, 1))
	theme.set_stylebox("separator", "HSeparator", _shape("#cdd4d8", "", 0, 0, 0))
	theme.set_stylebox("separator", "VSeparator", _shape("#cdd4d8", "", 0, 0, 0))

	_buttons(theme, "Button", 6, 8, 8)
	_buttons(theme, "OptionButton", 6, 8, 8)
	theme.set_constant("arrow_margin", "OptionButton", 8)
	theme.set_type_variation("WorkshopAction", "Button")
	_buttons(theme, "WorkshopAction", 6, 8, 36)
	theme.set_font_size("font_size", "WorkshopAction", 13)
	theme.set_type_variation("PrimaryAction", "Button")
	_buttons(theme, "PrimaryAction", 7, 9, 9)
	theme.set_stylebox("normal", "PrimaryAction", _shape("#f3c11b", "", 6, 9, 7))
	theme.set_stylebox("hover", "PrimaryAction", _shape("#ffda55", "", 6, 9, 7))
	theme.set_stylebox("pressed", "PrimaryAction", _shape("#eab415", "", 6, 9, 7))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "PrimaryAction", Color("#261f00"))

	theme.set_stylebox("panel", "TabContainer", _shape("#f7f8f8", "#cdd4d8", 7, 8, 8))
	theme.set_stylebox("tab_selected", "TabContainer", _shape("#f3c11b", "#d7a500", 5, 8, 5))
	theme.set_stylebox("tab_hovered", "TabContainer", _shape("#e1e6e9", "", 5, 8, 5))
	theme.set_stylebox("tab_unselected", "TabContainer", _shape("#edf0f1", "", 5, 8, 5))
	theme.set_color("font_selected_color", "TabContainer", SELECTED_INK)
	theme.set_color("font_unselected_color", "TabContainer", MUTED)
	theme.set_stylebox("background", "ProgressBar", _shape("#e1e6e9", "", 3, 0, 0))
	theme.set_stylebox("fill", "ProgressBar", _shape("#f3c11b", "", 3, 0, 0))
	return theme

static func _buttons(theme: Theme, type: String, vertical: int, left: int, right: int) -> void:
	var boxes := {
		"normal": _shape("#edf0f1", "#cdd4d8", 6, left, vertical),
		"hover": _shape("#e5eaed", "#9ca8af", 6, left, vertical),
		"pressed": _shape("#f3c11b", "#d7a500", 6, left, vertical),
		"hover_pressed": _shape("#ffda55", "#d7a500", 6, left, vertical),
		"disabled": _shape("#edf0f1", "#d3d9dc", 6, left, vertical),
	}
	for state in boxes:
		var box: StyleBoxFlat = boxes[state]
		box.content_margin_right = right
		theme.set_stylebox(state, type, box)
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(state, type, INK)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, type, SELECTED_INK)
	theme.set_color("font_disabled_color", type, Color("#6c757d"))
	var focus := _shape("#00000000", "#f3c11b", 6, 0, 0)
	theme.set_stylebox("focus", type, focus)

static func _shape(fill: String, border: String, radius: int, horizontal: int, vertical: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(fill)
	if not border.is_empty():
		box.border_color = Color(border)
		box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	return box
