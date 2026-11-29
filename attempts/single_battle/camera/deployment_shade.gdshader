shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D walkable_cells : filter_nearest, repeat_disable;
uniform sampler2D boundaries : filter_nearest, repeat_disable;
uniform int line_count;
uniform int zone_count;
uniform bool friendly_coast;
uniform vec4 tint : source_color = vec4(0.64, 0.28, 0.25, 0.28);
varying vec2 ground_xz;

void vertex() {
	ground_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

bool inside_deployment_line(vec2 p) {
	bool inside = false;
	vec2 a = texelFetch(boundaries, ivec2(line_count - 1, 0), 0).xy;
	for (int i = 0; i < line_count; i++) {
		vec2 b = texelFetch(boundaries, ivec2(i, 0), 0).xy;
		if ((a.y > p.y) != (b.y > p.y)) {
			float x = mix(a.x, b.x, (p.y - a.y) / (b.y - a.y));
			if (p.x < x) {
				inside = !inside;
			}
		}
		a = b;
	}
	return inside;
}

bool in_friendly_zone(vec2 p) {
	for (int i = 0; i < zone_count; i++) {
		vec4 rect = texelFetch(boundaries, ivec2(i, 1), 0);
		vec2 end = rect.xy + vec2(rect.z, abs(rect.w));
		if (all(greaterThanEqual(p, rect.xy)) && all(lessThan(p, end))) {
			return rect.w > 0.0;
		}
	}
	return friendly_coast;
}

void fragment() {
	ivec2 cell = ivec2(floor(ground_xz));
	ivec2 size = textureSize(walkable_cells, 0);
	bool on_map = all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, size));
	if (on_map && texelFetch(walkable_cells, cell, 0).r > 0.5) {
		if (!inside_deployment_line(ground_xz) || in_friendly_zone(ground_xz)) {
			discard;
		}
	}
	float hatch = abs(fract((ground_xz.x + ground_xz.y) * 0.72) - 0.5);
	ALBEDO = tint.rgb;
	ALPHA = tint.a + 0.08 * (1.0 - smoothstep(0.05, 0.12, hatch));
}
