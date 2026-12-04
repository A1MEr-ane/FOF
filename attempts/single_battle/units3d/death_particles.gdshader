shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;

#include "../fx/spatial_color.gdshaderinc"

uniform sampler2D soul_fire : source_color, filter_linear, repeat_disable;
uniform vec4 gravefire : source_color = vec4(0.3333, 0.8549, 0.7569, 1.0);
uniform vec4 dust : source_color = vec4(0.70, 0.60, 0.52, 1.0);
varying flat vec2 particle;

void vertex() {
	particle = INSTANCE_CUSTOM.xz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (particle.x < 0.5) {
		float radius = length(p);
		float core = 1.0 - smoothstep(0.20, 0.43, radius);
		float halo = 1.0 - smoothstep(0.20, 0.94, radius);
		ALBEDO = spatial_output_color(mix(spatial_linear_color(gravefire.rgb), vec3(0.91, 1.0, 0.97), core));
		EMISSION = gravefire.rgb * (1.10 * core + 0.24 * halo);
		ALPHA = max(core, halo * 0.42) * particle.y;
	} else if (particle.x < 1.5) {
		vec4 flame = texture(soul_fire, UV);
		ALBEDO = flame.rgb;
		ALPHA = flame.a * particle.y;
	} else {
		float angle = atan(p.y, p.x);
		float radius = length(p) + sin(angle * 7.0) * 0.04 + cos(angle * 13.0) * 0.025;
		float ring = smoothstep(0.40, 0.71, radius) * (1.0 - smoothstep(0.75, 1.0, radius));
		ALBEDO = dust.rgb;
		ALPHA = ring * particle.y;
	}
}
