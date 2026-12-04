shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "../map_style/lighthouse_art/beam.gdshaderinc"
#include "spatial_color.gdshaderinc"

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 light = lighthouse_light(world_position.xz);
	if (world_position.y > ceiling || light.x + light.y <= 0.001) {
		discard;
	}
	ALBEDO = spatial_output_color(mix(vec3(1.0, 0.77, 0.40), vec3(0.91, 0.78, 0.58), light.y));
	ALPHA = light.x * 0.51 + light.y * 0.28;
}
