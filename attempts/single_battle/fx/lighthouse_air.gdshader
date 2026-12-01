shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float strength;
uniform float clock;

void vertex() {
	VERTEX.x *= mix(0.07, 1.0, UV.y);
}

void fragment() {
	float lateral = abs(UV.x * 2.0 - 1.0);
	float distance_fade = (1.0 - smoothstep(0.12, 1.0, UV.y));
	float edge = 1.0 - smoothstep(0.12, 1.0, lateral);
	float core = exp(-lateral * lateral * 22.0);
	float rays = 0.87 + 0.13 * sin((UV.x + UV.y * 0.08) * 86.0 + clock * 3.0);
	ALBEDO = mix(vec3(1.0, 0.69, 0.33), vec3(1.0, 0.91, 0.67), core);
	ALPHA = strength * distance_fade * edge * (0.14 * rays + 0.27 * core);
}
