shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "crowd_motion.gdshaderinc"

uniform vec4 ink : source_color = vec4(0.041, 0.035, 0.049, 1.0);
uniform float clearance = 0.0;
varying float opacity;

void vertex() {
	float airborne = smoothstep(0.0, 0.85, clearance);
	VERTEX.xz *= mix(1.0, 0.58, airborne);
	opacity = mix(0.72, 0.24, airborne);
	if (crowd) {
		VERTEX.z += travel(cycle_time(INSTANCE_CUSTOM.xy));
	}
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	ALBEDO = ink.rgb;
	ALPHA = opacity * (1.0 - smoothstep(0.08, 1.0, dot(point, point)));
}
