# Diagnostic for v0.8.0. Run in a temporary copy after import, see docs/godot-review.md.
extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Only touch an exclusive scratch directory. Never load the default player save.
	var folder := "user://review-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	var w := WorkshopWiring.new()
	w.save_path = folder + "/mock.json"
	w.legacy_save_path = folder + "/unused.json"
	var original := JSON.stringify({"schema": 999, "installed": [], "held": {}, "note": "keep"})
	var file := FileAccess.open(w.save_path, FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(original)
	file.close()
	root.add_child(w)
	w.persistence = false
	var after := FileAccess.get_file_as_string(w.save_path)
	print("unknown schema file unchanged at startup: ", after == original)
	if after != original:
		print("replacement schema: ", JSON.parse_string(after).get("schema"))
	DirAccess.remove_absolute(w.save_path)
	DirAccess.remove_absolute(folder)

	var a := w.terminal_keys.find("R1.13")
	var b := w.terminal_keys.find("R2.14")
	if a < 0 or b < 0:
		quit(1)
		return
	var marker := w._end(w.terminals[a], w.visuals, true)
	var offset := marker.position - w.terminals[b]
	print("R1.13 marker to R2.14 top-view distance (mm): ", Vector2(offset.x, offset.z).length() * 1000)
	for kind in ["standard", "long"]:
		var wire := WorkshopWireRope.new()
		wire.initialize(Vector3(0, 2, 0), Vector3.RIGHT, WorkshopWiring.LENGTH[kind])
		var path := w._smooth_points(wire.points)
		var mesh := WorkshopWiring.tube_mesh(path)
		print(kind, " points=", wire.points.size(), " samples=", path.size(),
			" triangles=", mesh.surface_get_array_index_len(0) / 3)

	# Keep every rope awake. Test scheduling separately from mesh creation and drawing.
	for count in [4, 8, 129]:
		var ticks := PackedInt32Array()
		ticks.resize(count)
		w.connection_nodes.clear()
		w.queue_offset = 0
		for i in range(count):
			var rope := WorkshopWireRope.new()
			rope.initialize(Vector3(0, 2, 0), Vector3.RIGHT, 1.2)
			w.connection_nodes[i] = {"rope": rope, "dirty": false}
		for tick in range(60):
			for entry in w.connection_nodes.values():
				entry.rope.sleeping = false
				entry.dirty = false
			w._physics_process(1.0 / 60)
			for i in range(count):
				if w.connection_nodes[i].dirty:
					ticks[i] += 1
		print("awake=", count, " physics updates per wire in 60 ticks: ", "min=", Array(ticks).min(), " max=", Array(ticks).max())
	w.connection_nodes.clear()
	w.free()
	quit()
