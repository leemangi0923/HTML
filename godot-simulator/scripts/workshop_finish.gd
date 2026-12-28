class_name TaskWorkshopFinish
extends RefCounted

const SURFACE := preload("res://assets/surfaces/industrial.gdshader")
const WOOD := preload("res://assets/wood.gdshader")
const TIMBER := preload("res://assets/surfaces/timber.png")
const STONE := preload("res://assets/surfaces/concrete.png")
const BRUSHED := preload("res://assets/surfaces/brushed.png")
const ZINC := preload("res://assets/surfaces/zinc.png")
const POLYMER := preload("res://assets/surfaces/polymer.png")
const FINISHES := {
	"floor": [STONE, "#687175", 1.6, 0.31, 0.02, 0.87],
	"wall": [STONE, "#b5b9b4", 3.0, 0.09, 0.0, 0.88],
	"wall_base": [STONE, "#7f918e", 2.8, 0.13, 0.0, 0.8],
	"profile": [BRUSHED, "#aab2b4", 3.8, 0.22, 0.56, 0.38],
	"sheet": [ZINC, "#929a9b", 7.6, 0.23, 0.34, 0.55],
	"aluminum": [BRUSHED, "#acb3b6", 5.8, 0.18, 0.49, 0.40],
	"din_rail": [BRUSHED, "#9ea7ad", 5.0, 0.24, 0.55, 0.46],
	"wiring_duct": [POLYMER, "#b4b5ae", 12.0, 0.14, 0.0, 0.76],
	"servo_resin": [POLYMER, "#526067", 14.0, 0.21, 0.0, 0.62],
	"smps_resin": [POLYMER, "#a7a89c", 14.0, 0.16, 0.0, 0.65],
	"steel": [BRUSHED, "#b6bcbe", 8.4, 0.15, 0.67, 0.32],
	"controller": [BRUSHED, "#b6bdc0", 4.6, 0.19, 0.56, 0.42],
	"housing": [POLYMER, "#30353a", 14.0, 0.29, 0.0, 0.62],
	"bezel": [POLYMER, "#272b2e", 15.0, 0.25, 0.0, 0.51],
	"plc_face": [POLYMER, "#90979b", 17.0, 0.20, 0.06, 0.66],
	"belt": [POLYMER, "#28834d", 14.0, 0.31, 0.0, 0.73],
}

static var materials: Dictionary = {}

static func surface(key: String) -> ShaderMaterial:
	if key not in materials:
		var values: Array = FINISHES[key]
		var finish := ShaderMaterial.new()
		finish.shader = SURFACE
		finish.set_shader_parameter("finish_map", values[0])
		finish.set_shader_parameter("base_color", Color(values[1]))
		finish.set_shader_parameter("repeats_per_metre", values[2])
		finish.set_shader_parameter("variation", values[3])
		finish.set_shader_parameter("sheen", values[4])
		finish.set_shader_parameter("surface_roughness", values[5])
		finish.set_shader_parameter("use_profile_uv", key == "profile")
		materials[key] = finish
	return materials[key]

static func timber(plywood := false) -> ShaderMaterial:
	var key := "plywood" if plywood else "timber"
	if key not in materials:
		var finish := ShaderMaterial.new()
		finish.shader = WOOD
		finish.set_shader_parameter("grain_map", TIMBER)
		finish.set_shader_parameter("plywood", plywood)
		if plywood:
			finish.set_shader_parameter("low_wood", Color("#8d633e"))
			finish.set_shader_parameter("high_wood", Color("#cda674"))
		materials[key] = finish
	return materials[key]

static func screen() -> StandardMaterial3D:
	if "screen" not in materials:
		var finish := StandardMaterial3D.new()
		finish.albedo_color = Color("#171e23")
		finish.metallic = 0.14
		finish.metallic_specular = 0.37
		finish.roughness = 0.29
		materials["screen"] = finish
	return materials["screen"]

static func finish_model(node: Node3D, palette: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for index in range(node.mesh.get_surface_count()):
			var current: Material = node.mesh.surface_get_material(index)
			if current != null and palette.has(current.resource_name):
				var key: String = palette[current.resource_name]
				node.set_surface_override_material(index, screen() if key == "screen" else surface(key))
	for child in node.get_children():
		if child is Node3D:
			finish_model(child, palette)
