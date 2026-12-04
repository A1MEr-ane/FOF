shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "bone_atlas.gdshaderinc"
#include "death_dissolve.gdshaderinc"
#include "../fx/spatial_color.gdshaderinc"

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
	if (!unit_coverage(FRAGCOORD.xy)) {
		discard;
	}
	float ember = 0.0;
	float halo = 0.0;
	if (death_progress > 0.0) {
		float front = dissolve_threshold(dissolve_point) - death_progress;
		// Normalize the distance to the front in screen pixels at any ortho zoom.
		vec2 gradient = vec2(dFdx(front), dFdy(front));
		float edge_px = front / max(length(gradient), 0.001);
		if (front < 0.0) {
			discard;
		}
		ember = 1.0 - smoothstep(2.0, 3.8, edge_px);
		halo = (1.0 - smoothstep(2.5, 7.0, edge_px)) * 0.76;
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
	float edge = smoothstep(0.43, 0.84, 1.0 - abs(normalize(NORMAL).z));
	float backlight = mix(smoothstep(-0.45, 0.32, -light), 1.0, rim_wrap);
	float rim_mask = (1.0 - step(0.5, UV.x)) * (1.0 - emissive);
	vec3 color = mix(base, spatial_linear_color(rim_color.rgb), rim_mask * edge * backlight * rim_strength);
	color *= mix(vec3(1.0), clamp(spatial_linear_color(hurt_color.rgb), vec3(0.0), vec3(1.0)), clamp(hurt_flash, 0.0, 0.25));
	// The negative tint channel is reserved for the opaque defender sink.
	color *= mix(vec3(1.0), clamp(spatial_linear_color(frenzy_color.rgb), vec3(0.0), vec3(1.0)), max(0.0, frenzy_tint));
	color *= 1.0 - 0.72 * smoothstep(0.0, 0.55, -frenzy_tint);
	color = mix(color, vec3(1.0, 0.99, 0.96), clamp(hurt_flash - 1.0, 0.0, 1.0));
	vec3 soul = spatial_linear_color(soul_color.rgb);
	color = mix(color, soul, halo);
	ALBEDO = spatial_output_color(mix(color, mix(soul, vec3(0.76, 1.0, 0.91), 0.55), ember));
	EMISSION = soul_color.rgb * (1.55 * ember + 0.36 * halo);
}
