shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D shore_field : filter_linear, repeat_disable;
uniform vec2 field_origin = vec2(-24.0, -20.0);
uniform vec2 field_size = vec2(48.0, 40.0);
uniform float ripple_clock = 0.0;
uniform vec3 deep : source_color = vec3(0.066, 0.255, 0.365);
uniform vec3 open_water : source_color = vec3(0.106, 0.393, 0.500);
uniform vec3 shallows : source_color = vec3(0.230, 0.546, 0.560);
uniform vec3 foam : source_color = vec3(0.790, 0.920, 0.915);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (world_xz - field_origin) / field_size;
	float distance = texture(shore_field, uv).b * 8.0 - 2.0;
	float moon = exp(-dot((world_xz - vec2(-17.0, 3.0)) / vec2(33.0, 37.0),
		(world_xz - vec2(-17.0, 3.0)) / vec2(33.0, 37.0)));
	vec3 water = mix(deep, open_water, moon * 0.82);
	water = mix(water, shallows, 1.0 - smoothstep(-0.32, 2.85, distance));
	float coast_motion = 0.047 * sin(ripple_clock * 0.85 + world_xz.x * 0.39 + world_xz.y * 0.46);
	float edge = abs(distance - (0.30 + coast_motion));
	float transition = max(0.065, fwidth(distance) * 0.65);
	float wash = (1.0 - smoothstep(0.038, 0.12 + transition, edge));
	wash *= 0.64 + 0.14 * sin(world_xz.x * 0.68 - world_xz.y * 0.40);
	water = mix(water, foam, wash * 0.73);
	vec2 pier = (world_xz - vec2(-11.8, 12.0)) / vec2(1.75, 4.1);
	water *= 1.0 - (1.0 - smoothstep(0.24, 1.15, dot(pier, pier))) * 0.37;
	ALBEDO = water;
}
