shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

#include "../units3d/bone_atlas.gdshaderinc"
#include "../units3d/death_dissolve.gdshaderinc"

uniform vec4 ink_color : source_color = vec4(0.141, 0.098, 0.118, 1.0);
uniform float width_px : hint_range(1.5, 2.0, 0.05) = 2.0;

varying flat float exposure_flash;

void vertex() {
	exposure_flash = crowd ? max(0.0, -INSTANCE_CUSTOM.z * 4.0) : 0.0;
	dissolve_point = VERTEX;
	death_progress = crowd ? INSTANCE_CUSTOM.w : 0.0;
	// UV.x is constant per face. Collapse detail triangles before skinning and rasterization.
	if (UV.x > 0.5) {
		POSITION = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		if (crowd) {
			deform(VERTEX, NORMAL, CUSTOM0, CUSTOM1.x, INSTANCE_CUSTOM.xy);
		}
		vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		vec3 view_normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
		vec4 tip = PROJECTION_MATRIX * vec4(view_normal, 0.0);
		vec2 direction_px = (tip.xy * clip.w - clip.xy * tip.w) * VIEWPORT_SIZE;
		vec2 offset_px = (width_px + exposure_flash * 0.65) * direction_px / max(length(direction_px), 0.0001);
		clip.xy += clip.w * 2.0 * offset_px / VIEWPORT_SIZE;
		// Reverse Z. Recess by a fixed view-space distance, independent of the ortho far plane.
		clip.z -= abs(PROJECTION_MATRIX[2].z) * 0.035;
		POSITION = clip;
	}
}

void fragment() {
	// Trim slightly ahead of the body so the ink never fills a dissolved hole.
	if (!unit_coverage(FRAGCOORD.xy) || (death_progress > 0.0 && dissolve_threshold(dissolve_point) < death_progress + 0.023)) {
		discard;
	} else if (death_progress < 0.0 && screen_dither(FRAGCOORD.xy) >= 1.0 + death_progress) {
		discard;
	}
	ALBEDO = mix(ink_color.rgb, vec3(1.0, 0.98, 0.90), exposure_flash);
}
