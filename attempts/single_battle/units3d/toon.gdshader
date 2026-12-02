shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "bone_atlas.gdshaderinc"
#include "death_dissolve.gdshaderinc"

uniform vec4 soul_color : source_color = vec4(0.3333, 0.8549, 0.7569, 1.0);
uniform vec4 rim_color : source_color = vec4(0.30, 0.86, 0.75, 1.0);
uniform vec4 hurt_color : source_color = vec4(0.69, 0.42, 0.34, 1.0);
uniform vec4 frenzy_color : source_color = vec4(0.92, 0.36, 0.81, 1.0);
uniform bool battle_playback = false;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.84;
uniform float rim_wrap : hint_range(0.0, 1.0) = 0.0;
uniform vec3 moon_direction = vec3(-0.58, 0.80, 0.18);
uniform vec3 moon_white = vec3(0.96, 1.05, 1.29);
uniform vec3 sky_shade = vec3(0.36, 0.40, 0.72);
varying vec3 facing_world;
varying vec3 palette;
varying flat float hurt_flash;
varying flat float frenzy_tint;

vec3 linear_to_srgb(vec3 value) {
	return mix(12.92 * value, 1.055 * pow(value, vec3(1.0 / 2.4)) - 0.055,
		step(vec3(0.0031308), value));
}

void vertex() {
	dissolve_point = VERTEX;
	death_progress = crowd ? INSTANCE_CUSTOM.w : 0.0;
	if (crowd) {
		deform(VERTEX, NORMAL, CUSTOM0, CUSTOM1.x, INSTANCE_CUSTOM.xy);
	}
	facing_world = MODEL_NORMAL_MATRIX * NORMAL;
	palette = COLOR.rgb;
	hurt_flash = crowd ? INSTANCE_CUSTOM.z : 0.0;
	frenzy_tint = battle_playback ? INSTANCE_CUSTOM.x : 0.0;
}

void fragment() {
	float ember = 0.0;
	float halo = 0.0;
	if (death_progress > 0.0) {
		float front = dissolve_threshold(dissolve_point) - death_progress;
		if (front < 0.0) {
			discard;
		}
		ember = 1.0 - smoothstep(0.006, 0.034, front);
		halo = (1.0 - smoothstep(0.018, 0.105, front)) * 0.65;
	} else if (death_progress < 0.0 && screen_dither(FRAGCOORD.xy) >= 1.0 + death_progress) {
		discard;
	}
	vec3 n = normalize(facing_world);
	float light = dot(n, moon_direction);
	float ray = smoothstep(-0.38, 0.90, light);
	// Use the terrain's light colors with a stronger neutral fill on figures.
	vec3 shade = mix(sky_shade, vec3(1.0), 0.42);
	vec3 lit = mix(moon_white, vec3(1.0), 0.70);
	vec3 band = mix(shade, lit, 0.52 * smoothstep(0.25, 0.41, ray)
		+ 0.48 * smoothstep(0.72, 0.88, ray));
	// glTF flips Blender's V axis, putting the painted glow mask above 0.5.
	float emissive = step(0.5, UV.y);
	float height = clamp((dissolve_point.y - dissolve_origin.y) / max(dissolve_extent.y, 0.01) * 0.5 + 0.5, 0.0, 1.0);
	float volume = mix(0.84, 1.08, smoothstep(0.0, 0.92, height));
	vec3 base = palette * mix(band * volume, vec3(1.12, 1.18, 1.16), emissive);
	if (OUTPUT_IS_SRGB) {
		base = linear_to_srgb(base);
	}
	float edge = smoothstep(0.43, 0.84, 1.0 - abs(normalize(NORMAL).z));
	float backlight = mix(smoothstep(-0.45, 0.32, -light), 1.0, rim_wrap);
	float rim_mask = (1.0 - step(0.5, UV.x)) * (1.0 - emissive);
	vec3 color = mix(base, rim_color.rgb, rim_mask * edge * backlight * rim_strength);
	color *= mix(vec3(1.0), clamp(hurt_color.rgb, vec3(0.0), vec3(1.0)), clamp(hurt_flash, 0.0, 0.25));
	color *= mix(vec3(1.0), clamp(frenzy_color.rgb, vec3(0.0), vec3(1.0)), frenzy_tint);
	color *= 1.0 - 0.60 * clamp(-death_progress * 2.5, 0.0, 1.0);
	color = mix(color, vec3(1.0, 0.99, 0.96), clamp(hurt_flash - 1.0, 0.0, 1.0));
	color = mix(color, soul_color.rgb, halo);
	ALBEDO = mix(color, mix(soul_color.rgb, vec3(0.88, 1.0, 0.96), 0.57), ember);
	EMISSION = soul_color.rgb * (0.26 * ember + 0.09 * halo);
}
