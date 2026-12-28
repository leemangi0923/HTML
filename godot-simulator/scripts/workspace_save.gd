class_name BenchWorkspaceSave
extends RefCounted

var path := "user://phase-one.json"

func load_into(state: BenchWireState) -> Error:
	return read_checked(path, state.restore)

func save(state: BenchWireState) -> Error:
	var check := BenchWireState.new()
	return write_checked(path, state.snapshot(), check.restore)

static func read_checked(slot: String, accept: Callable, max_bytes := 16 * 1024) -> Error:
	if not FileAccess.file_exists(slot):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(slot, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	if file.get_length() > max_bytes:
		return ERR_INVALID_DATA
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return ERR_INVALID_DATA
	return OK if accept.call(parser.data) else ERR_INVALID_DATA

static func write_checked(slot: String, snapshot: Dictionary, accept: Callable, max_bytes := 16 * 1024) -> Error:
	# Guard against overwrites both at startup and after a failed manual load.
	if FileAccess.file_exists(slot):
		var existing := read_checked(slot, accept, max_bytes)
		if existing != OK:
			return existing
	var pending := slot + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(snapshot, "\t", true, true) + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK:
		return result
	if read_checked(pending, accept, max_bytes) != OK:
		return ERR_FILE_CORRUPT
	if FileAccess.file_exists(slot):
		result = DirAccess.copy_absolute(slot, slot + ".bak")
		if result != OK:
			return result
	return DirAccess.rename_absolute(pending, slot)

static func recover_backup(slot: String, validate: Callable, max_bytes := 16 * 1024) -> Error:
	var current := read_checked(slot, validate, max_bytes)
	if current == OK:
		return ERR_ALREADY_EXISTS
	if current not in [ERR_FILE_NOT_FOUND, ERR_INVALID_DATA]:
		return current
	var backup := slot + ".bak"
	var result := read_checked(backup, validate, max_bytes)
	if result != OK:
		return result

	var suffix := "%d-%d-%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id(), Time.get_ticks_usec()]
	var staged := slot + ".recovery-" + suffix
	result = DirAccess.copy_absolute(backup, staged)
	if result == OK:
		result = read_checked(staged, validate, max_bytes)
	if result == OK and FileAccess.file_exists(slot):
		# Archive the unreadable primary before replacing it. A healthy file may have appeared meanwhile.
		if read_checked(slot, validate, max_bytes) == OK:
			result = ERR_ALREADY_EXISTS
		else:
			result = DirAccess.copy_absolute(slot, slot + ".unreadable-" + suffix)
	if result == OK:
		result = DirAccess.rename_absolute(staged, slot)
	if FileAccess.file_exists(staged):
		DirAccess.remove_absolute(staged)
	return result
