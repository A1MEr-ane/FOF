shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

#include "bone_atlas.gdshaderinc"

uniform vec4 ink_color : source_color = vec4(0.071, 0.087, 0.131, 1.0);
uniform float width_px : hint_range(1.5, 2.0, 0.05) = 1.65;

void vertex() {
	if (crowd) {
		deform(VERTEX, NORMAL, CUSTOM0, CUSTOM1.x, INSTANCE_CUSTOM.xyz);
	}
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec4 tip = PROJECTION_MATRIX * vec4(view_normal, 0.0);
	vec2 direction_px = (tip.xy * clip.w - clip.xy * tip.w) * VIEWPORT_SIZE;
	vec2 offset_px = width_px * direction_px / max(length(direction_px), 0.0001);
	clip.xy += clip.w * 2.0 * offset_px / VIEWPORT_SIZE;
	POSITION = clip;
}

void fragment() {
	if (UV.x > 0.5) {
		discard;
	}
	ALBEDO = ink_color.rgb;
}
