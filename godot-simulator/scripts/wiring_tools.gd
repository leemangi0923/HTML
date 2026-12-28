class_name TaskWiringTools
extends PanelContainer

signal query_changed(query: String)
signal terminal_requested(id: String, trace: bool)
signal import_requested(text: String)
signal import_confirmed(text: String)
signal notice(message: String)

const FILE_LIMIT := 1024 * 1024

var title: Label
var search_box: VBoxContainer
var file_box: VBoxContainer
var import_row: HBoxContainer
var query: LineEdit
var rows: VBoxContainer
var count_label: Label
var exchange: TextEdit
var dialog := FileDialog.new()
var confirmation := ConfirmationDialog.new()
var pairs: Array = []
var pending_import := ""
var pending_csv := false

func _ready() -> void:
	var content := VBoxContainer.new()
	add_child(content)
	var bar := HBoxContainer.new()
	content.add_child(bar)
	title = Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	bar.add_child(title)
	_button(bar, "닫기", hide)
	_build_search(content)
	_build_exchange(content)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_selected.connect(_file_selected)
	add_child(dialog)
	confirmation.ok_button_text = "불러오기"
	confirmation.get_cancel_button().text = "취소"
	confirmation.confirmed.connect(func() -> void: import_confirmed.emit(pending_import))
	add_child(confirmation)
	hide()

func _build_search(content: Control) -> void:
	search_box = VBoxContainer.new()
	content.add_child(search_box)
	query = LineEdit.new()
	query.placeholder_text = "단자 기호나 이름 · 예: PLC P20, TB 1번, 부저"
	query.text_changed.connect(func(value: String) -> void: query_changed.emit(value))
	search_box.add_child(query)
	count_label = Label.new()
	search_box.add_child(count_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 288
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	search_box.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)

func _build_exchange(content: Control) -> void:
	file_box = VBoxContainer.new()
	content.add_child(file_box)
	exchange = TextEdit.new()
	exchange.custom_minimum_size = Vector2(433, 234)
	exchange.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	file_box.add_child(exchange)
	var save_row := HBoxContainer.new()
	file_box.add_child(save_row)
	_button(save_row, "목록 복사", func() -> void:
		DisplayServer.clipboard_set(to_text(pairs))
		notice.emit("배선 목록을 복사했습니다."))
	_button(save_row, "TXT 저장", _open_file.bind(false, false))
	_button(save_row, "CSV 저장", _open_file.bind(false, true))
	import_row = HBoxContainer.new()
	file_box.add_child(import_row)
	_button(import_row, "파일 열기", _open_file.bind(true, false))
	_button(import_row, "붙여 넣은 배선 불러오기", func() -> void: import_requested.emit(exchange.text))

func set_import_enabled(enabled: bool) -> void:
	import_row.visible = enabled
	exchange.editable = enabled

func _button(parent: Control, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)

func show_search() -> void:
	title.text = "단자 찾기"
	search_box.show()
	file_box.hide()
	show()
	reset_size()
	query.grab_focus()
	query.select_all()
	query_changed.emit(query.text)

func show_list(connections: Array) -> void:
	pairs = connections
	title.text = "배선 목록 · %d개" % pairs.size()
	search_box.hide()
	file_box.show()
	exchange.text = to_text(pairs)
	show()
	reset_size()

func display_results(results: Array, typed: bool) -> void:
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()
	if not typed:
		count_label.text = "설치된 기구의 단자 기호나 이름을 입력하세요."
	elif results.is_empty():
		count_label.text = "일치하는 설치 단자가 없습니다."
	else:
		count_label.text = "%d개 단자%s" % [results.size(), " · 처음 60개" if results.size() > 60 else ""]
	for item: Dictionary in results.slice(0, 60):
		var row := HBoxContainer.new()
		rows.add_child(row)
		var caption := Label.new()
		caption.text = "%s  ·  %s" % [item.id, item.label]
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(caption)
		_button(row, "위치", func() -> void: terminal_requested.emit(item.id, false))
		_button(row, "연결 추적", func() -> void: terminal_requested.emit(item.id, true))

func confirm_replacement(text: String, count: int, skipped: int) -> void:
	pending_import = text
	confirmation.dialog_text = "현재 제어판 배선을 %d개 연결로 바꿀까요?" % count
	if skipped > 0:
		confirmation.dialog_text += "\n설치되지 않았거나 중복된 연결 %d개를 건너뜁니다." % skipped
	confirmation.popup_centered()

func _open_file(reading: bool, csv: bool) -> void:
	pending_csv = csv
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if reading else FileDialog.FILE_MODE_SAVE_FILE
	dialog.filters = PackedStringArray(["*.txt, *.csv ; 배선 목록"]) if reading else (
		PackedStringArray(["*.csv ; CSV"]) if csv else PackedStringArray(["*.txt ; TXT"]))
	dialog.current_file = "" if reading else ("1과제_배선순서.csv" if csv else "1과제_배선순서.txt")
	dialog.popup_centered_clamped(Vector2i(760, 460))

func _file_selected(path: String) -> void:
	if dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		var source := FileAccess.open(path, FileAccess.READ)
		if source == null or source.get_length() > FILE_LIMIT:
			notice.emit("열 수 없는 배선 파일입니다.")
			return
		exchange.text = source.get_as_text()
	else:
		var suffix := ".csv" if pending_csv else ".txt"
		if not path.to_lower().ends_with(suffix):
			path += suffix
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			notice.emit("배선 목록을 저장할 수 없습니다.")
			return
		file.store_string(to_csv(pairs) if pending_csv else to_text(pairs))
		notice.emit("배선 목록을 저장했습니다." if file.get_error() == OK else "배선 목록을 저장할 수 없습니다.")

static func to_text(connections: Array) -> String:
	var lines := PackedStringArray(["1과제 배선 순서 · 총 %d개" % connections.size(), ""])
	for i in range(connections.size()):
		var pair: Array = connections[i]
		lines.append("%d. %s → %s  [%s | %s]" % [i + 1, pair[0], pair[1], pair[0], pair[1]])
	return "\n".join(lines) + "\n"

static func to_csv(connections: Array) -> String:
	var lines := PackedStringArray(["\ufeff순서,꽂은 시간,출발,도착,출발 기호,도착 기호"])
	for i in range(connections.size()):
		var pair: Array = connections[i]
		lines.append('%d,"","%s","%s","%s","%s"' % [i + 1, pair[0], pair[1], pair[0], pair[1]])
	return "\r\n".join(lines) + "\r\n"

static func parse(text: String) -> Array:
	var connections := []
	if text.length() > FILE_LIMIT:
		return connections
	var bracket := RegEx.create_from_string("\\[\\s*([^\\]|]+?)\\s*\\|\\s*([^\\]]+?)\\s*\\]")
	for line in text.split("\n", false):
		var match := bracket.search(line)
		if match != null:
			connections.append([match.get_string(1).strip_edges(), match.get_string(2).strip_edges()])
			continue
		# HTML CSV puts the two stable IDs in the last two columns.
		var columns := line.split(",")
		if columns.size() >= 2:
			var a := columns[-2].strip_edges().trim_prefix('"').trim_suffix('"')
			var b := columns[-1].strip_edges().trim_prefix('"').trim_suffix('"')
			if "." in a and "." in b:
				connections.append([a, b])
	return connections
