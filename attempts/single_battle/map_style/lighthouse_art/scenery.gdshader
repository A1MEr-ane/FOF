shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "../../camera/screen_dither.gdshaderinc"

instance uniform float occlusion_opacity = 1.0;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (occlusion_opacity < 1.0 && screen_dither(FRAGCOORD.xy) >= occlusion_opacity) {
		discard;
	}
	vec3 pigment = COLOR.rgb;
	if (UV.x > 0.5) {
		float across = world_position.x * 2.38 + UV.y * 0.5;
		float seam = abs(fract(across) - 0.5);
		float detail = 1.0 - smoothstep(0.16, 0.45, fwidth(across));
		float joint = smoothstep(0.41, 0.5, seam) * detail;
		pigment *= 1.0 - 0.29 * joint;
	}
	float distance_fog = smoothstep(0.0, 27.0, -world_position.z) * 0.51;
	ALBEDO = mix(pigment, vec3(0.012, 0.022, 0.034), distance_fog);
}
