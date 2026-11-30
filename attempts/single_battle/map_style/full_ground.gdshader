shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D field : filter_linear, repeat_disable;
uniform sampler2D wear_field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform vec2 grid_size;
uniform vec2 town_center = vec2(31.0, 20.0);
uniform vec2 landing_center = vec2(27.0, 36.0);
uniform float beach_start = 1000.0;
uniform bool paint_shore = false;
uniform vec3 loam : source_color = vec3(0.54, 0.47, 0.40);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	vec2 uv = (p - field_origin) / field_size;
	vec4 mask = texture(field, uv);
	vec3 ground = COLOR.rgb;
	if (paint_shore) {
		// Four closely spaced blue-green values with irregular boundaries in world space.
		float tint = mask.a;
		vec3 grass = mix(vec3(0.69, 0.79, 0.89), vec3(0.89, 0.95, 1.0), smoothstep(0.30, 0.39, tint));
		grass = mix(grass, vec3(1.07, 1.10, 1.10), smoothstep(0.46, 0.54, tint));
		grass = mix(grass, vec3(1.29, 1.24, 1.12), smoothstep(0.61, 0.70, tint));
		float inland = (0.5 - mask.b) * 8.0;
		float bank = 1.0 - smoothstep(0.18, 0.61, inland + 0.45 * (tint - 0.5));
		float worn = smoothstep(0.28, 0.74, texture(wear_field, uv).r + (tint - 0.5) * 0.49);
		ground = mix(ground * grass, loam * mix(0.56, 0.91, tint), max(bank * 0.66, worn * 0.77));
		float beach = smoothstep(beach_start - 2.0, beach_start + 1.5, p.y + (tint - 0.5) * 2.0);
		ground = mix(ground, vec3(0.34, 0.29, 0.24) * mix(0.66, 1.0, tint), beach);
	}
	vec2 basin = (p - town_center) / vec2(24.0, 22.0);
	vec2 landing = (p - landing_center) / vec2(22.0, 15.0);
	float moon = max(exp(-dot(basin, basin)), 0.85 * exp(-dot(landing, landing)));
	vec3 exposure = mix(vec3(0.53, 0.68, 0.95), vec3(1.16, 1.15, 1.25), moon);
	vec2 outside_grid = max(max(-p, p - grid_size), vec2(0.0));
	float forest = smoothstep(0.0, 15.0, max(outside_grid.x, outside_grid.y));
	exposure *= mix(vec3(1.0), vec3(0.41, 0.53, 0.79), forest);
	vec3 shade = mix(vec3(1.0), vec3(0.39, 0.46, 0.76), mask.r * 0.87);
	float lamp = mask.g * (1.0 - forest);
	ALBEDO = ground * exposure * shade + vec3(0.52, 0.24, 0.072) * lamp * 0.63;
}
