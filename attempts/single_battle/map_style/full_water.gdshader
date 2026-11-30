shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform vec2 harbor_center = vec2(29.0, 25.0);
uniform vec2 reflection_origin = vec2(62.3, 21.0);
uniform float ripple_clock = 0.0;
uniform vec3 deep : source_color = vec3(0.090, 0.157, 0.295);
uniform vec3 blue : source_color = vec3(0.147, 0.287, 0.5);
uniform vec3 shallows : source_color = vec3(0.253, 0.383, 0.542);
uniform vec3 foam : source_color = vec3(0.72, 0.85, 0.97);
uniform vec3 silver : source_color = vec3(0.682, 0.754, 1.0);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = world_xz;
	vec2 uv = (p - field_origin) / field_size;
	float distance = texture(field, uv).b * 8.0 - 4.0;
	vec2 basin = (p - harbor_center) / vec2(42.0, 38.0);
	vec3 water = mix(deep, blue, exp(-dot(basin, basin)) * 0.89);
	water = mix(water, shallows, (1.0 - smoothstep(0.06, 3.15, distance)) * 0.77);

	float moon_x = reflection_origin.x - (p.y - reflection_origin.y) * 0.55;
	float reflection = (p.x - moon_x) / (1.25 + max(0.0, p.y) * 0.018);
	// Only the narrow moonlit strip needs animated ripples and sparkles.
	if (abs(reflection) < 3.0 && distance > 1.3 && p.y > -14.0 && p.y < 71.0) {
		float phase = p.y * 0.92 + sin(p.x * 0.46 + p.y * 0.19) * 0.72 - ripple_clock * 0.65;
		float ribbon = exp(-reflection * reflection * 1.75) * smoothstep(1.3, 4.0, distance);
		ribbon *= smoothstep(-14.0, 3.0, p.y) * (1.0 - smoothstep(47.0, 71.0, p.y));
		float ripple = pow(0.5 + 0.5 * cos(phase * 2.0), 6.0);
		float broken = smoothstep(-0.18, 0.78, sin(p.x * 1.19 + p.y * 0.61 + 0.35 * sin(p.y)));
		water = mix(water, silver, ribbon * (0.025 + 0.19 * ripple * broken));

		vec2 grid = p / vec2(2.63, 1.81);
		vec2 cell = floor(grid);
		float seed = hash(cell);
		vec2 spot = (fract(grid) - vec2(0.27 + seed * 0.46, 0.31 + hash(cell + 5.0) * 0.38)) * vec2(1.0, 3.3);
		float twinkle = 0.54 + 0.46 * sin(ripple_clock * 1.65 + seed * 37.0);
		float glint = (1.0 - smoothstep(0.08, 0.24, length(spot))) * step(0.86, seed);
		water = mix(water, silver, glint * twinkle * ribbon * 0.19);
	}

	float advance = 0.055 * sin(p.x * 0.54 + p.y * 0.37 - ripple_clock * 1.2);
	float edge = abs(distance - 0.23 - advance);
	float wash = 1.0 - smoothstep(0.047, 0.17 + fwidth(distance) * 0.6, edge);
	float foam_break = smoothstep(-0.73, 0.42, sin(p.x * 1.45 - p.y * 0.96)
		+ 0.39 * sin(p.x * 4.0 + p.y * 3.7));
	float second = 1.0 - smoothstep(0.024, 0.10, abs(distance - 0.53 + advance));
	water = mix(water, foam, wash * (0.17 + 0.52 * foam_break) + second * foam_break * 0.16);
	ALBEDO = water;
}
