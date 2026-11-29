float ink_hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float ink_wash(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(ink_hash(cell), ink_hash(cell + vec2(1.0, 0.0)), f.x),
			mix(ink_hash(cell + vec2(0.0, 1.0)), ink_hash(cell + vec2(1.0)), f.x), f.y);
}
