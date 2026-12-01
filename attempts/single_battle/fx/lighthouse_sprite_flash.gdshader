shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D art : source_color, filter_linear, repeat_disable;
uniform float strength;

void fragment() {
	vec2 px = 1.7 / vec2(textureSize(art, 0));
	vec4 body = texture(art, UV);
	float neighbor = max(
		max(texture(art, UV + vec2(px.x, 0.0)).a, texture(art, UV - vec2(px.x, 0.0)).a),
		max(texture(art, UV + vec2(0.0, px.y)).a, texture(art, UV - vec2(0.0, px.y)).a));
	float rim = max(0.0, neighbor - body.a) * strength;
	ALBEDO = mix(body.rgb * COLOR.rgb, vec3(1.0, 0.98, 0.90), rim / max(0.001, rim + body.a));
	ALPHA = max(body.a * COLOR.a, rim);
}
