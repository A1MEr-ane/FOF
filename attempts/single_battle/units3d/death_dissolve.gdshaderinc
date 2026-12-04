#include "../camera/screen_dither.gdshaderinc"

uniform vec3 dissolve_origin;
uniform vec3 dissolve_extent = vec3(1.0);
uniform float unit_opacity = 1.0;
varying vec3 dissolve_point;
varying flat float death_progress;

bool unit_coverage(vec2 screen_point) {
	return !OUTPUT_IS_SRGB || unit_opacity >= 1.0 || screen_dither(screen_point) < unit_opacity;
}

// A single height front in bind space survives skinning, including the final horizontal pose.
float dissolve_threshold(vec3 rest) {
	vec3 p = (rest - dissolve_origin) / max(dissolve_extent, vec3(0.01));
	float height = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
	float ripple = 0.021 * sin(p.x * 6.0 + p.z * 3.1) + 0.012 * sin(p.z * 8.0 - p.x * 2.6);
	return 0.038 + 0.922 * height + ripple;
}
