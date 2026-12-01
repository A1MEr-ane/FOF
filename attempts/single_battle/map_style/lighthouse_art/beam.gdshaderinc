uniform vec2 origin;
uniform vec2 axis;
uniform vec2 warning_axis;
uniform float reach;
uniform float half_tangent;
uniform float ceiling;
uniform float strength;
uniform float warning;

vec3 lighthouse_sweep(vec3 moonlit, vec3 pigment, vec2 at) {
	if (strength <= 0.0) {
		return moonlit;
	}
	vec2 offset = at - origin;
	float radius_squared = dot(offset, offset);
	if (radius_squared >= reach * reach) {
		return moonlit;
	}
	float ahead = dot(offset, axis);
	float crosswise = abs(offset.x * axis.y - offset.y * axis.x);
	float warn_width = abs(offset.x * warning_axis.y - offset.y * warning_axis.x);
	float warn_pixel = 0.19 + fwidth(warn_width);
	float beam = 0.0;
	float lead = 0.0;
	float fade = 1.0 - smoothstep(0.63, 1.0, radius_squared / (reach * reach));
	if (ahead > 0.0 && crosswise < ahead * half_tangent) {
		float fan = crosswise / max(0.01, ahead * half_tangent);
		float pool = (ahead / reach - 0.66) * 3.6;
		beam = strength * fade * smoothstep(0.0, 5.0, ahead)
			* (0.35 * (1.0 - smoothstep(0.18, 1.0, fan)) + 0.49 * exp(-pool * pool - fan * fan * 5.0));
	}
	if (warning > 0.0 && dot(offset, warning_axis) > 4.0 && warn_width < warn_pixel) {
		lead = warning * fade * (1.0 - smoothstep(0.06, warn_pixel, warn_width));
	}
	vec3 dusk = mix(moonlit, pigment * vec3(1.68, 1.38, 0.92) + vec3(0.075, 0.036, 0.008), beam);
	return mix(dusk, vec3(0.91, 0.68, 0.35), lead * 0.41);
}
