shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform bool paint_shore = false;
uniform vec3 sand : source_color = vec3(0.43, 0.46, 0.45);
uniform vec3 wet_sand : source_color = vec3(0.32, 0.36, 0.37);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	vec4 mask = texture(field, (p - field_origin) / field_size);
	vec3 ground = COLOR.rgb;
	if (paint_shore) {
		float inland = (0.5 - mask.b) * 8.0;
		ground *= mix(vec3(0.82, 0.88, 0.96), vec3(1.13, 1.10, 1.03), mask.a);
		float coves = 0.76 * (mask.a - 0.5);
		float beach = smoothstep(43.1, 45.1, p.y + coves * 2.3);
		float pale = max(1.0 - smoothstep(0.24, 1.03, inland + coves), beach);
		float damp = 1.0 - smoothstep(0.06, 0.70, inland);
		ground = mix(ground, mix(sand, wet_sand, damp), pale);
	}
	vec2 basin = (p - vec2(30.5, 20.0)) / vec2(21.0, 19.0);
	vec2 landing = (p - vec2(29.0, 34.0)) / vec2(13.5, 10.0);
	float moon = max(exp(-dot(basin, basin)), 0.69 * exp(-dot(landing, landing)));
	vec3 exposure = mix(vec3(0.68, 0.78, 1.0), vec3(1.18, 1.15, 1.20), moon);
	vec3 shade = mix(vec3(1.0), vec3(0.34, 0.40, 0.78), mask.r * 0.86);
	float lamp = mask.g;
	ALBEDO = ground * exposure * shade * (1.0 - lamp * 0.16) + vec3(0.56, 0.23, 0.054) * lamp * 0.52;
}
