// Shared world-space weather. Plant contact and river flow stay with their own fields.
global uniform bool ember_nature_preview;
global uniform vec4 ember_nature_wind; // world XZ direction, strength, gust intensity
global uniform vec2 ember_nature_wind_clock; // gust speed (m/s), phase override (-1 = live)

float ember_nature_phase(float live_phase) {
	return ember_nature_wind_clock.y >= 0.0 ? ember_nature_wind_clock.y : live_phase;
}

vec2 ember_nature_heading() {
	vec2 heading = ember_nature_wind.xy;
	return dot(heading, heading) > 0.0001 ? normalize(heading) : vec2(1.0, 0.0);
}

float ember_nature_gust(vec2 at, float time) {
	vec2 direction = ember_nature_heading();
	vec2 across = vec2(-direction.y, direction.x);
	vec2 field = at - direction * time * ember_nature_wind_clock.x;
	float lane = dot(field, direction);
	float cross_lane = dot(field, across);
	float broad = sin(lane * 0.27 + 0.75 * sin(cross_lane * 0.18));
	float smaller = sin(lane * 0.64 - cross_lane * 0.35);
	return smoothstep(-0.75, 0.9, broad * 0.73 + smaller * 0.27);
}

vec2 ember_nature_breeze(vec2 at, float time) {
	return ember_nature_heading() * max(0.0, ember_nature_wind.z
		+ ember_nature_wind.w * (ember_nature_gust(at, time) - 0.32));
}

vec2 ember_nature_ripple(vec2 at, float time, float footprint) {
	vec2 heading = ember_nature_heading();
	vec2 across = vec2(-heading.y, heading.x);
	vec2 directions[2] = { normalize(heading + across * 0.59), normalize(heading - across * 0.75) };
	float gust = length(ember_nature_breeze(at, time));
	return gust * (
		directions[0] * cos(dot(at, directions[0]) * 12.0 - time * 3.8) * (1.0 - smoothstep(0.55, 2.3, footprint * 12.0)) * 0.020
		+ directions[1] * cos(dot(at, directions[1]) * 17.0 - time * 4.7) * (1.0 - smoothstep(0.55, 2.3, footprint * 17.0)) * 0.014);
}
