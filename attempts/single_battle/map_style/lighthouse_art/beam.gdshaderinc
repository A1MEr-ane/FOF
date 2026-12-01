uniform vec2 origin;
uniform vec2 axis;
uniform vec2 warning_axis;
uniform float warning_radius;
uniform float reach;
uniform float half_tangent;
uniform float ceiling;
uniform float strength;
uniform float warning;

float wedge_edge(vec2 offset, vec2 direction) {
	float ahead = dot(offset, direction);
	float crosswise = abs(offset.x * direction.y - offset.y * direction.x);
	float lateral = crosswise / max(0.001, ahead * half_tangent);
	float falloff = 1.0 - smoothstep(0.08, 0.98, lateral);
	return ahead <= 0.0 ? 0.0 : falloff * falloff;
}

vec2 lighthouse_light(vec2 at) {
	if (strength <= 0.0) {
		return vec2(0.0);
	}
	vec2 offset = at - origin;
	float r2 = dot(offset, offset) / (reach * reach);
	if (r2 >= 1.0) {
		return vec2(0.0);
	}
	float fade = 1.0 - smoothstep(0.28, 1.0, r2);
	float edge = wedge_edge(offset, axis);
	float footprint = strength * fade * edge * 0.85 * smoothstep(0.02, 0.25, r2);
	float arc = 0.0;
	if (warning > 0.0) {
		float distance_to_arc = abs(sqrt(r2) * reach - warning_radius);
		arc = warning * wedge_edge(offset, warning_axis) * (1.0 - smoothstep(0.80, 1.0, r2))
			* (1.0 - smoothstep(0.02, 0.95, distance_to_arc));
	}
	return vec2(footprint, arc);
}

vec3 lighthouse_sweep(vec3 moonlit, vec3 pigment, vec2 at, float elevation_fade) {
	vec2 light = lighthouse_light(at) * elevation_fade;
	vec3 lit = pigment * vec3(1.27, 1.20, 1.05) + vec3(0.081, 0.058, 0.030);
	return mix(mix(moonlit, lit, light.x), vec3(0.91, 0.78, 0.58), light.y * 0.28);
}
