#include "../camera/screen_dither.gdshaderinc"

uniform vec3 dissolve_origin;
uniform vec3 dissolve_extent = vec3(1.0);
varying vec3 dissolve_point;
varying flat float death_progress;

float dissolve_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float dissolve_noise(vec3 point) {
	vec3 cell = floor(point);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(point));
	return mix(
		mix(mix(dissolve_hash(cell), dissolve_hash(cell + vec3(1, 0, 0)), f.x),
			mix(dissolve_hash(cell + vec3(0, 1, 0)), dissolve_hash(cell + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(dissolve_hash(cell + vec3(0, 0, 1)), dissolve_hash(cell + vec3(1, 0, 1)), f.x),
			mix(dissolve_hash(cell + vec3(0, 1, 1)), dissolve_hash(cell + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Rest-space coordinates keep the edge attached to the figure during skinning.
float dissolve_threshold(vec3 rest) {
	vec3 p = (rest - dissolve_origin) / max(dissolve_extent, vec3(0.01));
	float height = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
	float outer = clamp(length(p.xz), 0.0, 1.0);
	float grain = 0.68 * dissolve_noise(p * vec3(9, 14, 9))
		+ 0.32 * dissolve_noise(p * vec3(21, 26, 21));
	return 0.03 + 0.94 * (0.43 * grain + 0.36 * (1.0 - height) + 0.21 * (1.0 - outer));
}
