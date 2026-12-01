shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "beam.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform sampler2D mottling : filter_linear, repeat_enable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform float base_height;
uniform float forest_entry_x;
uniform vec2 yard_min;
uniform vec2 yard_max;
uniform vec3 gravel : source_color = vec3(0.67, 0.54, 0.39);
uniform vec3 moss_gold : source_color = vec3(0.42, 0.47, 0.27);
uniform vec3 moss_blue : source_color = vec3(0.20, 0.33, 0.27);
uniform vec3 dry_sand : source_color = vec3(0.59, 0.51, 0.42);
uniform vec3 wet_sand : source_color = vec3(0.38, 0.33, 0.30);
uniform vec3 fog : source_color = vec3(0.11, 0.16, 0.24);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float noise_at(vec2 p) {
	return texture(mottling, p / 128.0).r;
}

vec3 paving(vec2 p, float field_noise) {
	vec2 stone = p / vec2(0.74, 0.54);
	stone.x += 0.5 * mod(floor(stone.y), 2.0);
	vec2 joint = abs(fract(stone + field_noise * 0.10) - 0.5);
	float grout = smoothstep(0.43, 0.50, max(joint.x, joint.y));
	grout *= 1.0 - smoothstep(0.15, 0.45, length(fwidth(stone)));
	vec3 shade = mix(vec3(0.17, 0.16, 0.14), vec3(0.24, 0.25, 0.22), field_noise);
	return mix(shade, shade * 0.62, grout * 0.60);
}

void fragment() {
	vec2 p = world_position.xz;
	float height = world_position.y;
	vec4 layers = texture(field, (p - field_origin) / field_size);
	vec3 pigment = COLOR.rgb;
	if (UV.y > 0.5) {
		pigment *= mix(0.86, 1.11, noise_at(p * 5.2));
	} else if (UV.x > 0.5) {
		float cloud = noise_at(p * 1.08);
		float variation = 0.68 * cloud + 0.32 * noise_at(p * 4.4 + 17.0);
		float dry = smoothstep(0.025, 0.43, layers.g + (variation - 0.5) * 0.076);
		vec3 sand = mix(wet_sand, dry_sand, dry);
		vec3 moss = mix(moss_blue, moss_gold, smoothstep(0.24, 0.76, cloud));
		vec3 meadow = mix(pigment, moss, 0.36);
		float cover = smoothstep(0.21, 2.94, height - base_height + (cloud - 0.5) * 0.84);
		pigment = mix(sand, meadow, cover) * (0.78 + variation * 0.46);
		float road = layers.r;
		if (p.y < -2.7) {
			float road_x = forest_entry_x + 1.34 * sin((-p.y - 2.7) * 0.072);
			road = 1.0 - smoothstep(0.95, 1.68, abs(p.x - road_x));
		}
		float road_edge = clamp(road + (variation - 0.5) * 0.24, 0.0, 1.0);
		vec3 earth = gravel * (0.84 + variation * 0.22 - layers.a * 0.17);
		pigment = mix(pigment, earth, smoothstep(0.15, 0.84, road_edge) * 0.92);
		if (all(greaterThan(p, yard_min)) && all(lessThan(p, yard_max))) {
			vec2 edge = min(p - yard_min, yard_max - p);
			float hem = smoothstep(0.02, 0.30 + variation * 0.27, min(edge.x, edge.y));
			pigment = mix(pigment, paving(p, variation), hem);
		}
	} else {
		float across = p.x * 0.74 + p.y * 0.92;
		float facets = noise_at(vec2(across * 2.7, height * 3.9));
		float beds = 0.5 + 0.5 * sin(height * 5.3 + facets * 2.6);
		float fissure = smoothstep(0.80, 0.99, noise_at(vec2(across * 10.5, height * 2.4)));
		pigment *= 0.87 + 0.27 * facets + 0.13 * beds - 0.23 * fissure * (1.0 - beds * 0.68);
	}
	vec3 night = pigment * vec3(0.71, 0.82, 1.02) + vec3(0.009, 0.013, 0.026);
	float distance_fog = smoothstep(0.0, 27.0, -p.y) * 0.64;
	night = mix(night, fog, distance_fog);
	float lamplight = layers.b * (UV.x > 0.5 ? 1.0 : 0.15);
	night = mix(night, pigment * vec3(1.46, 1.19, 0.82) + vec3(0.22, 0.102, 0.022), lamplight);
	if (UV.x > 0.5 && height < ceiling + 0.85) {
		float elevation_fade = 1.0 - smoothstep(ceiling, ceiling + 0.85, height);
		night = lighthouse_sweep(night, pigment, p, elevation_fade);
	}
	ALBEDO = night;
}
