shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "../../../fx/spatial_color.gdshaderinc"

const vec3 MOON = vec3(-0.68, 0.65, 0.34);
varying vec3 world_normal;

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float light = max(0.0, dot(normalize(world_normal), MOON));
	vec3 night = vec3(0.23, 0.25, 0.45) + light * vec3(0.92, 0.91, 0.81);
	ALBEDO = spatial_output_color(COLOR.rgb * night);
}
