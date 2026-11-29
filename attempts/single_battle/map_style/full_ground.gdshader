shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back;

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform bool paint_shore = false;
uniform vec3 sand : source_color = vec3(0.61, 0.65, 0.73);
uniform vec3 wet_sand : source_color = vec3(0.44, 0.49, 0.61);
uniform vec3 soil : source_color = vec3(0.51, 0.52, 0.61);
uniform vec3 gravel : source_color = vec3(0.53, 0.59, 0.70);
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 t = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), t.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), t.x), t.y);
}

void fragment() {
	vec2 p = world_xz;
	vec3 mask = texture(field, (p - field_origin) / field_size).rgb;
	vec3 ground = COLOR.rgb;
	if (paint_shore) {
		float inland = (0.5 - mask.b) * 8.0;
		float coarse = noise(p * 0.41);
		float medium = noise(p * 1.08 + 11.6);
		float fine = noise(p * 4.4);
		float patches = 0.72 * coarse + 0.23 * medium + 0.05 * fine;
		ground *= mix(vec3(0.78, 0.87, 1.02), vec3(1.17, 1.18, 1.12), coarse);
		ground = mix(ground, soil, smoothstep(0.55, 0.73, patches) * 0.91);
		ground = mix(ground, gravel, smoothstep(0.67, 0.87, medium) * smoothstep(0.41, 0.69, fine) * 0.61);
		float coves = 0.61 * (coarse - 0.5) + 0.28 * (medium - 0.5);
		float beach = smoothstep(41.2, 44.8, p.y + 1.1 * sin(p.x * 0.43) + 1.55 * coarse);
		float pale = max(1.0 - smoothstep(0.28, 0.99, inland + coves), beach);
		float damp = 1.0 - smoothstep(0.06, 0.70, inland);
		ground = mix(ground, mix(sand, wet_sand, damp), pale);
		ground *= 0.96 + 0.10 * fine;
	}
	vec2 basin = (p - vec2(30.5, 20.0)) / vec2(21.0, 19.0);
	vec2 landing = (p - vec2(29.0, 34.0)) / vec2(13.5, 10.0);
	float moon = max(exp(-dot(basin, basin)), 0.69 * exp(-dot(landing, landing)));
	vec3 exposure = mix(vec3(0.61, 0.72, 0.94), vec3(1.26, 1.22, 1.16), moon);
	vec3 shade = mix(vec3(1.0), vec3(0.34, 0.40, 0.78), mask.r * 0.86);
	float lamp = mask.g;
	ALBEDO = ground * exposure * shade * (1.0 - lamp * 0.16) + vec3(0.63, 0.24, 0.054) * lamp * 0.62;
}
