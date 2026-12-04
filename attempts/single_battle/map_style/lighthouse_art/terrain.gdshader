shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "beam.gdshaderinc"
#include "../../fx/spatial_color.gdshaderinc"

// The shared field carries shore distance (G) for the sea and lantern light (B).
uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin;
uniform vec2 field_size;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float height = world_position.y;
	vec3 pigment = COLOR.rgb;
	vec3 night = pigment * vec3(0.88, 0.96, 1.12);
	if (UV.x > 0.5) {
		float light = texture(field, (p - field_origin) / field_size).b;
		night += light * (pigment * vec3(0.90, 0.45, 0.10) + vec3(0.24, 0.092, 0.018));
		if (height < ceiling + 0.85) {
			float elevation_fade = 1.0 - smoothstep(ceiling, ceiling + 0.85, height);
			night = lighthouse_sweep(night, pigment, p, elevation_fade);
		}
	}
	ALBEDO = spatial_output_color(night);
}
