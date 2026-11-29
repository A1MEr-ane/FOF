#include "crowd_motion.gdshaderinc"

// Three affine texels per bone, with one row for each pose in the blended turn/walk/attack cycle.
uniform sampler2D bone_atlas : filter_linear, repeat_disable;

void accumulate_bone(inout vec4 x, inout vec4 y, inout vec4 z,
		float bone, float frame, float texel, float weight) {
	float u = (bone * 3.0 + 0.5) * texel;
	x += textureLod(bone_atlas, vec2(u, frame), 0.0) * weight;
	y += textureLod(bone_atlas, vec2(u + texel, frame), 0.0) * weight;
	z += textureLod(bone_atlas, vec2(u + 2.0 * texel, frame), 0.0) * weight;
}

void deform(inout vec3 vertex_position, inout vec3 vertex_normal,
		vec4 joints, float second_weight, vec2 playback) {
	vec2 texel = 1.0 / vec2(textureSize(bone_atlas, 0));
	float time = cycle_time(playback);
	float frame = mix(0.5 * texel.y, 1.0 - 0.5 * texel.y, time / (2.0 * leg_time));
	vec4 x = vec4(0.0);
	vec4 y = vec4(0.0);
	vec4 z = vec4(0.0);
	accumulate_bone(x, y, z, joints.x, frame, texel.x, joints.w);
	if (second_weight > 0.0001) {
		accumulate_bone(x, y, z, joints.y, frame, texel.x, second_weight);
	}
	float remaining = 1.0 - joints.w - second_weight;
	if (remaining > 0.0001) {
		accumulate_bone(x, y, z, joints.z, frame, texel.x, remaining);
	}
	vec4 point = vec4(vertex_position, 1.0);
	vertex_position = vec3(dot(x, point), dot(y, point), dot(z, point) + travel(time));
	vertex_normal = vec3(dot(x.xyz, vertex_normal), dot(y.xyz, vertex_normal), dot(z.xyz, vertex_normal));
}
