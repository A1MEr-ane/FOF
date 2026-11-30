shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 rim : source_color = vec4(0.353, 0.165, 0.149, 1.0);
uniform vec4 pool : source_color = vec4(0.239, 0.114, 0.106, 1.0);
varying flat vec3 stain;

void vertex() {
	stain = INSTANCE_CUSTOM.rgb;
}

float oval(vec2 point, vec2 center, vec2 radii) {
	return length((point - center) / radii);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float shape = oval(p, vec2(-0.13, 0.04), vec2(0.60, 0.43));
	if (stain.y < 0.25) {
		shape = min(shape, oval(p, vec2(0.26, -0.23), vec2(0.45, 0.34)));
		shape = min(shape, oval(p, vec2(0.68, 0.29), vec2(0.12, 0.095)));
	} else if (stain.y < 0.75) {
		shape = min(shape, oval(p, vec2(0.25, 0.31), vec2(0.40, 0.35)));
		shape = min(shape, oval(p, vec2(-0.32, -0.61), vec2(0.14, 0.12)));
	} else {
		shape = min(shape, oval(p, vec2(0.39, 0.04), vec2(0.39, 0.27)));
		shape = min(shape, oval(p, vec2(-0.08, -0.40), vec2(0.22, 0.27)));
		shape = min(shape, oval(p, vec2(0.57, -0.43), vec2(0.10, 0.16)));
	}
	float wash = sin(p.x * 32.0 + p.y * 17.0 + stain.z * 10.0) * sin(p.y * 41.0 - p.x * 9.0);
	shape += 0.075 * wash + 0.05 * sin(p.y * 67.0 + p.x * 34.0);
	ALBEDO = mix(pool.rgb, rim.rgb, smoothstep(0.28, 0.92, shape));
	ALPHA = stain.x * (0.82 - wash * 0.09) * (1.0 - smoothstep(0.86, 1.04, shape));
}
