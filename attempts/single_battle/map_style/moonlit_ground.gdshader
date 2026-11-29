shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D light_field : filter_linear, repeat_disable;
uniform vec2 field_origin = vec2(-24.0, -20.0);
uniform vec2 field_size = vec2(48.0, 40.0);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 field = texture(light_field, (world_xz - field_origin) / field_size).rg * UV.x;
	vec3 shade = mix(vec3(1.0), vec3(0.34, 0.38, 0.67), field.r);
	vec3 lamplight = vec3(0.48, 0.147, 0.042) * field.g * 0.74;
	ALBEDO = COLOR.rgb * shade * (1.0 - field.g * 0.28) + lamplight;
}
