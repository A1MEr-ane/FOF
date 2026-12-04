shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "spatial_color.gdshaderinc"

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);
	float distance = length(p);
	float edge = min(p.y * 0.52 - abs(p.x), 1.0 - distance);
	float aa = max(fwidth(edge), 0.005);
	float coverage = smoothstep(-aa, aa, edge);
	float rim = 1.0 - smoothstep(0.012, 0.045, edge);
	ALBEDO = spatial_output_color(mix(vec3(0.96, 0.56, 0.27), vec3(1.0, 0.75, 0.38), rim));
	ALPHA = coverage * smoothstep(0.08, 0.24, distance) * mix(0.20, 0.68, rim);
}
