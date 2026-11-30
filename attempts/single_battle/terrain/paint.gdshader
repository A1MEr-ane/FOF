shader_type spatial;
render_mode unshaded, cull_disabled;

#include "surface_noise.gdshaderinc"
#include "../camera/screen_dither.gdshaderinc"

instance uniform float occlusion_opacity = 1.0;

uniform vec3 exposure = vec3(0.46, 0.59, 0.76);
uniform vec3 air = vec3(0.025, 0.042, 0.060);
uniform float dawn = 0.0;
uniform sampler2D shore_field : filter_linear, repeat_disable;
uniform vec2 shore_origin;
uniform vec2 shore_size;

varying vec3 world;
varying vec3 normal_world;

vec3 flagstones(vec2 p, float wash, float brush, vec3 pigment) {
	vec2 course = p / vec2(0.75, 0.47) + vec2(wash, brush) * 0.12;
	course.x += floor(course.y) * 0.5;
	vec2 seam = 0.5 - abs(fract(course) - 0.5);
	float distance = min(seam.x, seam.y);
	float edge = max(fwidth(course.x), fwidth(course.y)) * 0.67;
	float joint = 1.0 - smoothstep(0.025, 0.050 + edge, distance);
	float bevel = smoothstep(0.024, 0.065 + edge, seam.y) *
			(1.0 - smoothstep(0.081, 0.13 + edge, fract(course.y)));
	float stone = ink_hash(floor(course));
	return pigment * (0.83 + 0.35 * stone - 0.36 * joint + 0.15 * bevel);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (occlusion_opacity < 1.0 && screen_dither(FRAGCOORD.xy) >= occlusion_opacity) {
		discard;
	}
	float top = abs(normal_world.y);
	vec2 surface = mix(world.xz, vec2(world.x + world.z * 0.72, world.y), 1.0 - top);
	vec2 brush = vec2(surface.x + surface.y * 1.65, surface.y - surface.x * 0.34);
	float wash = ink_wash(surface * vec2(0.26, 0.31));
	float scumble = ink_wash(brush * vec2(0.87, 5.3));
	float stroke = smoothstep(0.64, 0.79, scumble) - 0.71 * (1.0 - smoothstep(0.19, 0.35, scumble));
	float lamp = texture(shore_field, (world.xz - shore_origin) / shore_size).g;
	vec3 pigment = COLOR.rgb;
	if (COLOR.a < 0.10) {
		float worn = smoothstep(0.48, 0.68, wash + stroke * 0.12);
		pigment = mix(pigment * vec3(0.83, 0.99, 0.99), vec3(0.34, 0.32, 0.23), worn * 0.78);
		pigment *= 0.88 + 0.25 * wash + 0.17 * stroke;
	} else if (COLOR.a < 0.30) {
		float dry = smoothstep(0.01, 0.27, world.y + wash * 0.09);
		pigment *= mix(vec3(0.55, 0.65, 0.76), vec3(1.07, 1.06, 1.02), dry);
		pigment *= 0.84 + 0.22 * wash + 0.15 * stroke;
	} else if (COLOR.a < 0.50) {
		pigment *= 0.79 + 0.40 * wash + 0.19 * stroke;
	} else if (COLOR.a < 0.70) {
		pigment = flagstones(surface, wash, scumble, pigment) * (0.90 + 0.16 * wash);
	} else {
		float weather = smoothstep(0.53, 0.85, wash + 0.28 * scumble);
		pigment *= 1.04 + 0.14 * stroke - 0.24 * weather - 0.10 * (1.0 - top);
	}
	vec3 color = pigment * (exposure + vec3(0.098, 0.066, 0.025) * top * dawn) + air * 0.42;
	float far_bank = (1.0 - smoothstep(3.0, 31.0, world.z)) * (1.0 - dawn * 0.68);
	color = mix(color, color * 0.82 + air * 0.17, far_bank);
	float low_fog = (1.0 - smoothstep(0.15, 0.88, world.y)) * wash * (1.0 - dawn * 0.72);
	color = mix(color, vec3(0.19, 0.26, 0.30), low_fog * 0.16);
	color += vec3(0.26, 0.102, 0.032) * lamp * (1.0 - 0.66 * dawn) * (0.74 + 0.26 * scumble);
	if (COLOR.a > 0.75 && COLOR.a < 0.93) {
		float flame = step(0.84, COLOR.a);
		float flicker = 0.93 + 0.07 * sin(TIME * 6.9 + world.x * 2.37 + world.z);
		vec3 fire = COLOR.rgb * mix(0.89, flicker, flame);
		color = mix(fire, color, dawn * 0.38);
	}
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(max(color, vec3(0.0)), vec3(2.2));
}
