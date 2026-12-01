shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "beam.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform float ripple_clock;
uniform vec3 deep : source_color = vec3(0.064, 0.115, 0.23);
uniform vec3 swell : source_color = vec3(0.112, 0.213, 0.385);
uniform vec3 shallows : source_color = vec3(0.21, 0.31, 0.46);
uniform vec3 foam : source_color = vec3(0.60, 0.69, 0.82);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	vec2 uv = (p - field_origin) / field_size;
	vec2 coast = texture(field, uv).gb;
	float distance = coast.x * 3.5;
	float time = ripple_clock;
	float curl = sin(p.x * 0.29 + p.y * 0.35 - time * 0.48);
	float ripple = 0.5 + 0.5 * sin(p.y * 2.12 + p.x * 0.81 + curl * 1.6 - time * 0.82);
	float swell_mask = 0.5 + 0.5 * sin(p.y * 0.39 - p.x * 0.12 + curl * 0.66 + time * 0.30);
	vec3 water = mix(deep, swell, 0.37 * swell_mask + ripple * ripple * 0.11);
	if (distance < 3.2) {
		water = mix(water, shallows, (1.0 - smoothstep(0.02, 3.2, distance)) * 0.66);
		float drift = (curl + sin(p.y * 0.9 - p.x * 0.93 + time)) * 0.09;
		float first = 1.0 - smoothstep(0.045, 0.19 + fwidth(distance) * 0.55, abs(distance - 0.18 - drift));
		float second = 1.0 - smoothstep(0.03, 0.12, abs(distance - 0.61 + drift));
		float breaks = smoothstep(-0.52, 0.68, sin(p.x * 1.74 + p.y * 1.3) + 0.5 * sin(p.x * 4.9 - p.y * 4.2));
		water = mix(water, foam, first * (0.10 + breaks * 0.50) + second * breaks * 0.21);
	}
	float dock_glint = coast.y * ripple * ripple * ripple;
	water += vec3(0.31, 0.11, 0.018) * dock_glint;
	ALBEDO = lighthouse_sweep(water, water * vec3(0.87, 0.76, 0.54) + vec3(0.21, 0.13, 0.037) * ripple, p);
}
