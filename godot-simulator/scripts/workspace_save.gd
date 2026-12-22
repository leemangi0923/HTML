class_name BenchWorkspaceSave
extends RefCounted

var path := "user://phase-one.json"

func load_into(state: BenchWireState) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	if file.get_length() > 16 * 1024:
		return ERR_INVALID_DATA
	return OK if state.restore(JSON.parse_string(file.get_as_text())) else ERR_INVALID_DATA

func save(state: BenchWireState) -> Error:
	# Guard against overwrites both at startup and after a failed manual load.
	if FileAccess.file_exists(path):
		var existing := load_into(BenchWireState.new())
		if existing != OK:
			return existing
	var pending := path + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(state.snapshot(), "\t", true, true) + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK:
		return result
	var check := BenchWireState.new()
	if not check.restore(JSON.parse_string(FileAccess.get_file_as_string(pending))):
		return ERR_FILE_CORRUPT
	if FileAccess.file_exists(path):
		result = DirAccess.copy_absolute(path, path + ".bak")
		if result != OK:
			return result
	return DirAccess.rename_absolute(pending, path)
