shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec2 origin;
uniform vec2 axis;
uniform vec2 warning_axis;
uniform float reach;
uniform float half_tangent;
uniform float ceiling;
uniform float strength;
uniform float warning;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 offset = world_position.xz - origin;
	float radius = length(offset);
	float along = dot(offset, axis);
	float crosswise = abs(offset.x * axis.y - offset.y * axis.x);
	float warning_along = dot(offset, warning_axis);
	float width = abs(offset.x * warning_axis.y - offset.y * warning_axis.x);
	float warning_edge = 0.21 + fwidth(width);
	bool in_beam = along > 0.0 && crosswise < along * half_tangent;
	bool in_warning = warning > 0.0 && warning_along > 4.0 && width < warning_edge;
	if (world_position.y > ceiling || radius >= reach || (!in_beam && !in_warning)) {
		discard;
	}
	float fade = 1.0 - smoothstep(0.78, 1.0, radius / reach);
	float warm = 0.0;
	if (in_beam) {
		float spread = crosswise / max(along * half_tangent, 0.01);
		float distance_to_pool = (along / reach - 0.67) / 0.24;
		float pool = exp(-distance_to_pool * distance_to_pool - spread * spread * 8.0);
		float spill = 0.19 * (1.0 - smoothstep(0.14, 1.0, spread));
		warm = strength * fade * smoothstep(0.0, 5.0, along) * (spill + 0.40 * pool);
	}
	float lead = warning * fade * smoothstep(4.0, 11.0, warning_along)
		* (1.0 - smoothstep(0.04, warning_edge, width)) * 0.52;
	ALBEDO = mix(vec3(1.0, 0.79, 0.41), vec3(1.0, 0.88, 0.63), lead / max(0.001, warm + lead));
	ALPHA = warm + lead;
}
