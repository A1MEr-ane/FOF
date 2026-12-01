shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float strength;
instance uniform bool halo = false;

void vertex() {
	if (!halo) {
		VERTEX.x *= mix(0.026, 1.0, UV.y);
	}
}

void fragment() {
	if (halo) {
		float r = length(UV * 2.0 - 1.0);
		float soft = 1.0 - smoothstep(0.05, 1.0, r);
		ALBEDO = mix(vec3(1.0, 0.45, 0.14), vec3(1.0, 0.88, 0.57), soft);
		ALPHA = strength * soft * soft * 0.55;
	} else {
		float lateral = abs(UV.x * 2.0 - 1.0);
		float edge = 1.0 - smoothstep(0.35, 1.0, lateral);
		float fade = 1.0 - smoothstep(0.21, 0.94, UV.y);
		ALBEDO = mix(vec3(1.0, 0.64, 0.27), vec3(1.0, 0.85, 0.55), edge);
		ALPHA = strength * fade * edge * (0.090 + 0.24 * edge);
	}
}
