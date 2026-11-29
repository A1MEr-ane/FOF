shader_type spatial;
render_mode unshaded, cull_disabled;

#include "surface_noise.gdshaderinc"

uniform float clock = 0.0;
uniform vec4 water : source_color = vec4(0.14, 0.23, 0.29, 1.0);
uniform vec4 mist_color : source_color = vec4(0.34, 0.43, 0.51, 1.0);
uniform vec4 moon : source_color = vec4(0.40, 0.58, 0.65, 1.0);
uniform float dawn = 0.0;
uniform sampler2D shore_field : filter_linear, repeat_disable;
uniform vec2 shore_origin;
uniform vec2 shore_size;
uniform float shore_reach;
uniform vec4 shallows : source_color;
uniform vec4 froth : source_color;
uniform vec2 boat_position;

varying vec2 water_pos;

void vertex() {
	water_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = water_pos + vec2(clock * 0.12, clock * 0.045);
	float fog = ink_wash(p * vec2(0.065, 0.25));
	float gust = ink_wash(p * vec2(0.36, 0.82));
	vec2 current = vec2(p.x + p.y * 0.62, p.y + p.x * 0.18);
	float cap = ink_wash(current * vec2(0.67, 3.5));
	float ripple = smoothstep(0.49, 0.75, cap);
	vec3 col = water.rgb * (0.85 + 0.20 * fog + 0.19 * ripple);
	vec2 shore_uv = (water_pos - shore_origin) / shore_size;
	vec3 shore = texture(shore_field, shore_uv).rgb;
	float distance_to_rocks = shore.r * shore_reach;
	float shelves = 1.0 - smoothstep(0.13, 2.70 + fog * 0.54, distance_to_rocks);
	col = mix(col, shallows.rgb, shelves * (0.39 + 0.29 * gust));

	float moon_path = 1.0 - smoothstep(2.0, 15.0, abs(water_pos.x + (water_pos.y - 19.0) * 0.37 - 54.0));
	float flashes = smoothstep(0.70, 0.93, cap + 0.13 * gust);
	col = mix(col, moon.rgb, flashes * (0.05 + 0.29 * moon_path) * (1.0 - 0.40 * dawn));

	float tide = 0.33 + sin(clock * 1.55 + water_pos.x * 0.62 + water_pos.y * 0.73) * 0.13 + 0.09 * gust;
	float crest = 1.0 - smoothstep(0.055, 0.155, abs(distance_to_rocks - tide));
	float backwash = 1.0 - smoothstep(0.026, 0.124, abs(distance_to_rocks - tide - 0.42 - 0.13 * gust));
	float broken = smoothstep(0.26, 0.56, gust + 0.12 * cap);
	col = mix(col, froth.rgb, (0.56 * crest + 0.27 * backwash) * broken * (0.84 + 0.16 * dawn));

	vec2 below_boat = water_pos - boat_position + vec2(0.27 + cap * 0.12, -0.49);
	float hull = 1.0 - smoothstep(0.66, 1.0, length(below_boat / vec2(1.68, 3.12)));
	col *= 1.0 - 0.59 * max(hull, shore.b);
	col = mix(col, moon.rgb, (1.0 - smoothstep(0.1, 0.7, abs(below_boat.x - 0.37))) *
			hull * flashes * 0.17);
	col += vec3(0.079, 0.029, 0.008) * shore.g * (0.40 + 0.60 * ripple) * (1.0 - dawn * 0.75);

	vec2 lagoon = (water_pos - vec2(19.2, 32.2)) / vec2(7.8, 4.1);
	float sheltered = 1.0 - smoothstep(0.26, 1.0, dot(lagoon, lagoon));
	float sea_mist = smoothstep(0.36, 0.88, fog) * (0.19 + shelves * 0.08 + sheltered * 0.37);
	col = mix(col, mist_color.rgb, sea_mist * (1.0 - dawn * 0.62));
	float far_water = 1.0 - smoothstep(-18.0, 20.0, water_pos.y);
	col *= 1.0 - 0.18 * far_water * (1.0 - dawn);
	ALBEDO = col;
}
