shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "spatial_color.gdshaderinc"

instance uniform float age;

void fragment() {
	vec2 from_center = UV * 2.0 - 1.0;
	float swirl = sin(from_center.x * 8.0 + age * 5.0) * sin(from_center.y * 7.0 - age * 8.0);
	float edge = length(from_center) + swirl * 0.10;
	ALBEDO = spatial_output_color(mix(vec3(0.13, 0.14, 0.16), vec3(0.05, 0.049, 0.056), 1.0 - edge));
	ALPHA = (1.0 - smoothstep(0.13, 0.98, edge)) * (1.0 - age) * 0.78;
}
