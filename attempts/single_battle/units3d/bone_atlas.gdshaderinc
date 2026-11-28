// Three affine rows per bone, one row of texels per 60 Hz pose.
uniform bool crowd = false;
uniform sampler2D bone_atlas : filter_linear, repeat_disable;

vec3 bone_weights(vec4 joints, float second_weight) {
	return vec3(joints.w, second_weight, max(0.0, 1.0 - joints.w - second_weight));
}

void accumulate_bone(inout mat4 rows, vec2 uv, float texel, float weight) {
	rows[0] += textureLod(bone_atlas, uv, 0.0) * weight;
	rows[1] += textureLod(bone_atlas, uv + vec2(texel, 0.0), 0.0) * weight;
	rows[2] += textureLod(bone_atlas, uv + vec2(2.0 * texel, 0.0), 0.0) * weight;
}

mat4 skin_pose(vec3 bones, vec3 weights, float frame, float texel) {
	mat4 rows = mat4(0.0);
	accumulate_bone(rows, vec2((bones.x * 3.0 + 0.5) * texel, frame), texel, weights.x);
	if (weights.y > 0.0001) {
		accumulate_bone(rows, vec2((bones.y * 3.0 + 0.5) * texel, frame), texel, weights.y);
	}
	if (weights.z > 0.0001) {
		accumulate_bone(rows, vec2((bones.z * 3.0 + 0.5) * texel, frame), texel, weights.z);
	}
	return rows;
}

void deform(inout vec3 vertex_position, inout vec3 vertex_normal,
		vec4 joints, float second_weight, vec3 frames_blend) {
	float texel = 1.0 / float(textureSize(bone_atlas, 0).x);
	vec3 weights = bone_weights(joints, second_weight);
	mat4 rows = skin_pose(joints.xyz, weights, frames_blend.x, texel);
	if (frames_blend.z < 0.9999) {
		mat4 from = skin_pose(joints.xyz, weights, frames_blend.y, texel);
		rows = from * (1.0 - frames_blend.z) + rows * frames_blend.z;
	}
	vec4 point = vec4(vertex_position, 1.0);
	vertex_position = vec3(dot(rows[0], point), dot(rows[1], point), dot(rows[2], point));
	vertex_normal = normalize(vec3(dot(rows[0].xyz, vertex_normal),
		dot(rows[1].xyz, vertex_normal), dot(rows[2].xyz, vertex_normal)));
}
