shader_type spatial;

varying vec3 grain_position;

float grain_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = vec4(dot(i, vec2(127.1, 311.7))) + vec4(0.0, 127.1, 311.7, 438.8);
	n = fract(sin(n) * 43758.5453);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

void vertex() {
	grain_position = VERTEX;
}

void fragment() {
	vec2 uv = grain_position.xz;
	float variation = grain_noise(uv * vec2(12.0, 118.0));
	float grain = sin(uv.y * 640.0 + variation * 2.8 + sin(uv.x * 23.0));
	float strands = grain_noise(uv * vec2(48.0, 980.0));
	vec3 honey = vec3(0.49, 0.305, 0.165);
	vec3 oak = vec3(0.31, 0.165, 0.075);
	ALBEDO = mix(oak, honey, clamp(0.54 + grain * 0.075 + variation * 0.27 + strands * 0.12, 0.0, 1.0));
	ROUGHNESS = 0.61;
}
