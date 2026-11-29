// Instance custom data is playback speed and start time. Instances stay at their home transforms.
uniform bool crowd = false;
uniform float crowd_time = 0.0;
uniform float walk_time = 1.4;
uniform float leg_time = 3.02;
uniform float walk_distance = 0.64;

float cycle_time(vec2 playback) {
	return mod(crowd_time * playback.x + playback.y, 2.0 * leg_time);
}

float travel(float time) {
	float direction = 1.0 - 2.0 * step(leg_time, time);
	return direction * walk_distance * (clamp(mod(time, leg_time) / walk_time, 0.0, 1.0) - 0.5);
}
