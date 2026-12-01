shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 ground_color : source_color = vec4(0.75, 0.23, 0.85, 1.0);
uniform float fill_alpha = 0.19;
uniform float rim_alpha = 0.76;
uniform float cast_progress : hint_range(0.0, 1.0) = 0.0;
uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float rune_phase = 0.0;

float brush_ring(float distance, float radius, float width) {
	return 1.0 - smoothstep(width * 0.45, width, abs(distance - radius));
}

void fragment() {
	vec2 from_center = UV * 2.0 - vec2(1.0);
	float distance = length(from_center);
	float front = mix(0.08, 0.98, 1.0 - pow(1.0 - cast_progress, 2.0));
	float disk = 1.0 - smoothstep(front - 0.045, front + 0.009, distance);
	float angle = atan(from_center.y, from_center.x) + rune_phase;
	float sweep = brush_ring(distance, front, 0.037) * (1.0 - cast_progress * 0.42);
	float etch = brush_ring(distance, front * 0.91, 0.014) * cast_progress;
	float runes = smoothstep(0.75, 0.95, cos(angle * 18.0)) *
		brush_ring(distance, front * (0.83 + 0.017 * sin(angle * 18.0)), 0.041) * cast_progress;
	ALBEDO = ground_color.rgb;
	ALPHA = max(disk * fill_alpha, max(sweep, max(etch * 0.38, runes * 0.72)) * rim_alpha) * visibility;
}
