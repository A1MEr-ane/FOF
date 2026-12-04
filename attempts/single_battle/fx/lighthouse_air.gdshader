shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "spatial_color.gdshaderinc"

uniform float strength;
instance uniform bool halo = false;
varying vec2 ray_position;

float ray_width(float progress) {
	return mix(0.035, 1.0, progress);
}

void vertex() {
	if (!halo) {
		VERTEX.x *= ray_width(UV.y);
		ray_position = vec2(VERTEX.x, UV.y);
	}
}

void fragment() {
	if (halo) {
		float r = length(UV * 2.0 - 1.0);
		float soft = 1.0 - smoothstep(0.0, 0.98, r);
		ALBEDO = spatial_output_color(vec3(1.0, 0.70, 0.37));
		ALPHA = strength * soft * soft * 0.27;
	} else {
		// Interpolated UV.x is skewed by the trapezoid's triangle diagonal.
		// Recover a symmetric cross-section from the ray's actual local position.
		float lateral = abs(ray_position.x) * 2.0 / ray_width(ray_position.y);
		float edge = 1.0 - smoothstep(0.04, 0.96, lateral);
		float fade = 1.0 - smoothstep(0.06, 1.0, ray_position.y);
		ALBEDO = spatial_output_color(mix(vec3(1.0, 0.68, 0.36), vec3(1.0, 0.89, 0.64), edge));
		ALPHA = strength * fade * edge * edge * 0.25;
	}
}
