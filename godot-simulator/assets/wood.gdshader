shader_type spatial;

uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 low_wood : source_color = vec4(0.41, 0.28, 0.19, 1.0);
uniform vec4 high_wood : source_color = vec4(0.63, 0.47, 0.31, 1.0);
uniform bool plywood = false;
varying vec3 grain_position;
varying vec3 surface_normal;

void vertex() {
	grain_position = VERTEX;
	surface_normal = NORMAL;
}

void fragment() {
	vec3 axis = abs(surface_normal);
	bool top = axis.y > max(axis.x, axis.z);
	vec2 grain_uv = top ? grain_position.xz : vec2(
		axis.x > axis.z ? grain_position.z : grain_position.x, grain_position.y);
	float grain = texture(grain_map, grain_uv * vec2(0.96, top ? 1.65 : 5.0)).r;
	float value = smoothstep(0.17, 0.82, grain);
	ALBEDO = mix(low_wood.rgb, high_wood.rgb, value);
	if (!top && plywood) {
		float laminate = abs(fract(grain_position.y * 124.0) - 0.5);
		float line = smoothstep(0.31, 0.43 + fwidth(laminate), laminate);
		ALBEDO *= 0.97 - 0.35 * line + value * 0.16;
	}
	ROUGHNESS = 0.64 - value * 0.18;
	SPECULAR = top ? 0.42 : 0.32;
}
