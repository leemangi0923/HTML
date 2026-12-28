shader_type spatial;

uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_color : source_color = vec4(0.66, 0.69, 0.71, 1.0);
uniform float repeats_per_metre = 1.0;
uniform float variation = 0.3;
uniform float sheen = 0.25;
uniform float surface_roughness = 0.5;
uniform bool use_profile_uv = false;

varying vec3 local_position;
varying vec3 local_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	vec3 face = abs(local_normal);
	vec2 material_uv = face.y > max(face.x, face.z) ? local_position.xz :
		(face.x > face.z ? local_position.zy : local_position.xy);
	material_uv = (use_profile_uv ? UV : material_uv) * repeats_per_metre;
	float grain = texture(finish_map, material_uv).r - 0.5;
	ALBEDO = base_color.rgb * (1.0 + grain * variation) * (use_profile_uv ? COLOR.rgb : vec3(1.0));
	METALLIC = sheen;
	ROUGHNESS = clamp(surface_roughness - grain * variation * 0.28, 0.12, 1.0);
}
