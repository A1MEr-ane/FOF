shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 ink : source_color = vec4(0.035, 0.057, 0.082, 1.0);

void fragment() {
	ALBEDO = ink.rgb;
	ALPHA = 0.45 * (1.0 - smoothstep(0.26, 0.99, length(UV * 2.0 - 1.0)));
}
