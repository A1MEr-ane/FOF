int bayer_pair(ivec2 p) {
	return ((p.x ^ p.y) << 1) | p.y;
}

float screen_dither(vec2 pixel) {
	ivec2 p = ivec2(pixel) & ivec2(3);
	return (float(4 * bayer_pair(p & ivec2(1)) + bayer_pair(p >> 1)) + 0.5) / 16.0;
}
