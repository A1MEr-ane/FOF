shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "../units3d/bone_atlas.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 ink : source_color = vec4(0.86, 0.95, 0.99, 1.0);
varying flat float faction;

void vertex() {
	faction = INSTANCE_CUSTOM.x;
	if (UV.x > 0.5) {
		POSITION = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		deform(VERTEX, NORMAL, CUSTOM0, CUSTOM1.x, vec2(0.0, INSTANCE_CUSTOM.y));
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	// The battle camera is orthographic and uses reverse Z. Leave the ordinary
	// unit shading visible where the contour is in front of the rock.
	float depth = texture(scene_depth, SCREEN_UV).r;
	float clearance = abs(PROJECTION_MATRIX[2].z) * 0.34;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	clearance *= 0.5;
#endif
	if (depth - FRAGCOORD.z <= clearance) {
		discard;
	}
	float rim = pow(1.0 - abs(normalize(NORMAL).z), 1.6);
	ALBEDO = ink.rgb * mix(vec3(0.55, 0.98, 0.94), vec3(1.0, 0.82, 0.64), faction);
	ALPHA = 0.35 + 0.32 * rim;
}
