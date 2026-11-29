shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D region_rects : filter_nearest, repeat_disable;
uniform float strength;
uniform vec4 tint : source_color = vec4(1.0, 0.53, 0.54, 0.32);
varying vec2 ground_xz;

void vertex() {
	ground_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	bool inside = false;
	for (int i = 0; i < textureSize(region_rects, 0).x; i++) {
		vec4 rect = texelFetch(region_rects, ivec2(i, 0), 0);
		if (all(greaterThanEqual(ground_xz, rect.xy)) && all(lessThanEqual(ground_xz, rect.zw))) {
			inside = true;
			break;
		}
	}
	if (!inside) {
		discard;
	}
	ALBEDO = tint.rgb;
	ALPHA = tint.a * strength;
}
