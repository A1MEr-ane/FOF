shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform bool paint_shore = false;
uniform vec3 sand : source_color = vec3(0.71, 0.64, 0.60);
uniform vec3 wet_sand : source_color = vec3(0.49, 0.50, 0.57);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 mask = texture(field, (world_xz - field_origin) / field_size).rgb;
	vec3 ground = COLOR.rgb;
	if (paint_shore) {
		float inland = (0.5 - mask.b) * 8.0;
		float x = world_xz.x;
		float z = world_xz.y;
		float coves = 0.13 * sin(x * 0.79 + z * 0.91) + 0.12 * cos(z * 1.8 - x * 0.29);
		float landing = smoothstep(40.4, 43.0, z + 0.62 * sin(x * 0.57) + 0.43 * cos(x * 0.32));
		float pale = max(1.0 - smoothstep(0.45, 0.98, inland + coves), landing);
		float damp = 1.0 - smoothstep(0.06, 0.64, inland);
		float patches = sin(x * 0.68 + 0.7 * cos(z * 0.65)) * sin(z * 0.51 - x * 0.11);
		ground *= mix(vec3(0.78, 0.88, 1.04), vec3(1.06, 1.08, 1.03), smoothstep(-0.55, 0.61, patches));
		ground = mix(ground, mix(sand, wet_sand, damp), pale);
	}
	float shadow = mask.r;
	float lamp = mask.g;
	vec3 shade = mix(vec3(1.0), vec3(0.37, 0.39, 0.71), shadow * 0.83);
	ALBEDO = ground * shade * (1.0 - lamp * 0.24) + vec3(0.40, 0.127, 0.038) * lamp * 0.74;
}
