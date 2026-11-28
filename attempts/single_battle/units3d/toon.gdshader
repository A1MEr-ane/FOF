shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "bone_atlas.gdshaderinc"

uniform vec4 rim_color : source_color = vec4(0.36, 0.83, 0.73, 1.0);
varying vec3 facing_world;
varying vec3 palette;

vec3 linear_to_srgb(vec3 value) {
	return mix(12.92 * value, 1.055 * pow(value, vec3(1.0 / 2.4)) - 0.055,
		step(vec3(0.0031308), value));
}

void vertex() {
	if (crowd) {
		deform(VERTEX, NORMAL, CUSTOM0, CUSTOM1.x, INSTANCE_CUSTOM.xyz);
	}
	facing_world = MODEL_NORMAL_MATRIX * NORMAL;
	palette = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(facing_world);
	float light = dot(n, normalize(vec3(0.44, 0.82, 0.37)));
	vec3 band = vec3(0.43, 0.52, 0.69);
	if (light > 0.02) {
		band = vec3(0.73, 0.79, 0.89);
	}
	if (light > 0.56) {
		band = vec3(1.09, 1.05, 1.01);
	}
	float emissive = 1.0 - step(0.5, UV.y);
	vec3 base = palette * mix(band, vec3(1.12, 1.18, 1.16), emissive);
	if (OUTPUT_IS_SRGB) {
		base = linear_to_srgb(base);
	}
	float edge = smoothstep(0.68, 0.94, 1.0 - abs(normalize(NORMAL).z));
	float backlight = smoothstep(0.06, 0.70, dot(n, normalize(vec3(-0.60, 0.57, -0.42))));
	float rim_mask = 1.0 - step(0.5, UV.x);
	ALBEDO = mix(base, rim_color.rgb, rim_mask * edge * backlight * 0.38);
}
