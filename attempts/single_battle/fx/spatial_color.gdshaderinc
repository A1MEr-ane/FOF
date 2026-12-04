// Custom shading uses linear RGB. Compatibility exposes sRGB shader inputs and outputs.
vec3 spatial_linear_color(vec3 color) {
	if (OUTPUT_IS_SRGB) {
		return mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), color));
	}
	return color;
}

vec3 spatial_output_color(vec3 color) {
	if (OUTPUT_IS_SRGB) {
		return mix(12.92 * color, 1.055 * pow(max(color, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
			step(vec3(0.0031308), color));
	}
	return color;
}
