shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "beam.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform float base_height;
uniform float level_height;
uniform vec3 gravel : source_color = vec3(0.54, 0.43, 0.30);
uniform vec3 moss : source_color = vec3(0.38, 0.41, 0.24);
uniform vec3 wet_sand : source_color = vec3(0.34, 0.29, 0.29);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grain(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 p = world_position.xz;
	vec3 layers = texture(field, (p - field_origin) / field_size).rgb;
	vec3 pigment = COLOR.rgb;
	if (UV.y > 0.5) {
		pigment *= mix(0.91, 1.08, grain(floor(p * 10.0)));
	} else if (UV.x > 0.5) {
		float clouds = 0.5 + 0.5 * sin(p.x * 0.46 + p.y * 0.31 + sin(p.y * 0.51 - p.x * 0.38));
		float fleck = grain(floor(p * 7.0));
		float spot = smoothstep(0.77, 0.98, grain(floor(p * 0.88))) * (0.26 + fleck * 0.30);
		bool beach = world_position.y < base_height + 0.12;
		float dry = smoothstep(0.01, 0.63, layers.g);
		float damp = 1.0 - dry;
		if (beach) {
			float glint = pow(0.5 + 0.5 * sin(p.y * 9.0 + sin(p.x * 1.9)), 9.0) * fleck;
			pigment = mix(wet_sand, pigment, dry) + vec3(0.028, 0.033, 0.042) * glint * damp;
		} else {
			pigment = mix(pigment, moss, spot);
		}
		float edge = clamp(layers.r + (fleck - 0.5) * 0.17, 0.0, 1.0);
		pigment = mix(pigment, gravel * mix(0.87, 1.13, fleck), smoothstep(0.20, 0.80, edge) * 0.91);
		pigment *= 0.87 + clouds * 0.19 + fleck * 0.12;
	} else {
		float height = world_position.y;
		float strata = 0.94 + 0.08 * sin(height * 6.4 + p.x * 0.63 + p.y * 0.48);
		float silt = grain(floor(vec2(p.x - p.y, height * 0.59) * 5.0));
		pigment *= strata * (0.87 + silt * 0.24);
	}
	vec3 night = pigment * vec3(0.70, 0.84, 1.16) + vec3(0.009, 0.011, 0.022);
	float lamplight = layers.b * (UV.x > 0.5 || UV.y > 0.5 ? 1.0 : 0.14);
	night = mix(night, pigment * vec3(1.45, 1.13, 0.72) + vec3(0.25, 0.105, 0.016), lamplight);
	if ((UV.x > 0.5 || UV.y > 0.5) && world_position.y <= ceiling && world_position.y <= base_height + level_height + 0.023) {
		night = lighthouse_sweep(night, pigment, p);
	}
	ALBEDO = night;
}
