shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "res://attempts/single_battle/units3d/bone_atlas.gdshaderinc"
#include "res://attempts/single_battle/units3d/death_dissolve.gdshaderinc"
#include "res://attempts/single_battle/fx/spatial_color.gdshaderinc"

uniform bool recolor = false;
uniform vec4 rim : source_color;
uniform vec4 fire : source_color = vec4(0.21, 0.98, 0.76, 1.0);
varying vec3 normal_world;
varying vec3 paint;
varying flat float flash;
varying flat float burn;

void vertex() {
	dissolve_point = VERTEX;
	death_progress = INSTANCE_CUSTOM.w;
	deform(VERTEX, NORMAL, CUSTOM0, CUSTOM1.x, INSTANCE_CUSTOM.xy);
	normal_world = MODEL_NORMAL_MATRIX * NORMAL;
	paint = COLOR.rgb;
	flash = INSTANCE_CUSTOM.z;
	burn = INSTANCE_CUSTOM.x;
}

void fragment() {
	float front = dissolve_threshold(dissolve_point) - death_progress;
	if (death_progress > 0.0 && front < 0.0) {
		discard;
	}
	vec3 base = paint;
	if (recolor) {
		float luminance = clamp(dot(base, vec3(0.21, 0.72, 0.07)), 0.0, 1.0);
		base = mix(vec3(0.026, 0.085, 0.087), vec3(0.43, 0.72, 0.64), luminance);
		float accent = step(0.5, UV.y) + (1.0 - step(0.5, UV.x)) * 0.2;
		base = mix(base, spatial_linear_color(fire.rgb), clamp(accent, 0.0, 0.82));
	}
	float light = smoothstep(-0.6, 0.8, dot(normalize(normal_world), normalize(vec3(-0.5, 0.8, 0.5))));
	base *= mix(0.64, 1.25, light);
	float edge = smoothstep(0.38, 0.93, 1.0 - abs(normalize(NORMAL).z));
	base = mix(base, spatial_linear_color(rim.rgb), edge * 0.38);
	base = mix(base, spatial_linear_color(fire.rgb), clamp(burn * 0.62, 0.0, 0.60));
	base = mix(base, vec3(1.0), clamp(flash, 0.0, 1.0));
	if (death_progress > 0.0) {
		float ember = 1.0 - smoothstep(0.008, 0.075, front);
		base = mix(base, spatial_linear_color(fire.rgb), ember);
	}
	ALBEDO = spatial_output_color(base);
}
