shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "beam.gdshaderinc"
#include "../../fx/spatial_color.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;
uniform float shore_reach;
uniform float ripple_clock;
uniform vec3 deep : source_color = vec3(0.04, 0.13, 0.25);
uniform vec3 swell : source_color = vec3(0.12, 0.23, 0.37);
uniform vec3 shallows : source_color = vec3(0.23, 0.40, 0.48);
uniform vec3 foam : source_color = vec3(0.73, 0.81, 0.86);
uniform vec3 fog : source_color = vec3(0.045, 0.10, 0.20);

varying vec2 world_xz;
varying flat vec3 deep_linear;
varying flat vec3 swell_linear;
varying flat vec3 shallows_linear;
varying flat vec3 foam_linear;
varying flat vec3 fog_linear;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	deep_linear = spatial_linear_color(deep);
	swell_linear = spatial_linear_color(swell);
	shallows_linear = spatial_linear_color(shallows);
	foam_linear = spatial_linear_color(foam);
	fog_linear = spatial_linear_color(fog);
}

void fragment() {
	vec2 p = world_xz;
	vec2 uv = (p - field_origin) / field_size;
	bool in_field = all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)));
	vec2 coast = in_field ? texture(field, uv).gb : vec2(1.0, 0.0);
	float distance_to_shore = coast.x * shore_reach;
	float time = ripple_clock;
	float curl = sin(p.x * 0.29 + p.y * 0.35 - time * 0.48);
	float ripple = 0.5 + 0.5 * sin(p.y * 2.12 + p.x * 0.81 + curl * 1.6 - time * 0.82);
	float mask = 0.5 + 0.5 * sin(p.y * 0.39 - p.x * 0.12 + curl * 0.66 + time * 0.30);
	vec3 water = mix(deep_linear, swell_linear, 0.42 * mask + ripple * ripple * 0.13);
	if (coast.x < 0.97) {
		float wash = 1.0 - smoothstep(0.01, 0.97, coast.x);
		water = mix(water, shallows_linear, wash * (0.74 + 0.12 * mask));
		float drift = (curl + sin(p.y * 0.9 - p.x * 0.93 + time)) * 0.11;
		float anti_alias = fwidth(distance_to_shore) * 0.48;
		float first = 1.0 - smoothstep(0.05, 0.23 + anti_alias, abs(distance_to_shore - 0.20 - drift));
		float second = 1.0 - smoothstep(0.04, 0.20 + anti_alias, abs(distance_to_shore - 0.74 + drift));
		float breaks = smoothstep(-0.42, 0.81, sin(p.x * 1.74 + p.y * 1.3) + 0.44 * sin(p.x * 4.9 - p.y * 4.2));
		water = mix(water, foam_linear, first * (0.045 + breaks * 0.57) + second * breaks * 0.21);
	}
	float dock_glint = coast.y * ripple * ripple * ripple;
	water += vec3(0.26, 0.10, 0.022) * dock_glint;
	float distance_fog = smoothstep(27.0, 76.0, length((p - vec2(48.0, 34.0)) * vec2(0.79, 1.0))) * 0.15;
	water = mix(water, fog_linear, distance_fog);
	ALBEDO = spatial_output_color(lighthouse_sweep(water, water + vec3(0.12, 0.075, 0.035) * ripple, p, 1.0));
}
