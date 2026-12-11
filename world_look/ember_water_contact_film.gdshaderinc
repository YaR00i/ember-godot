// Water-facing contact line, shared by shallow banks, walls and props.
// Distance and width are measured on the water surface in metres.
float ember_contact_film(float distance_to_edge, float width, float footprint,
		float softness, float variation, vec2 world, float clock, vec2 flow,
		float lift, float attach) {
	if (distance_to_edge >= width * 3.2 + footprint) return 0.0;
	vec2 offset = world - flow * 0.37;
	float broad = sin(dot(offset, vec2(3.2, 4.7)) + clock * 1.24);
	float fine = sin(dot(offset, vec2(-7.3, 5.9)) - clock * 0.93);
	float breathing = mix(broad, fine, 0.29);
	float rim_width = width * (1.0 + breathing * variation * 0.43 + clamp(lift * 1.7, -0.17, 0.21));
	float feather = clamp(footprint + width * (0.13 + 0.36 * softness), 0.006, width * 0.68);
	float edge = 1.0 - smoothstep(rim_width - feather, rim_width + footprint, distance_to_edge);

	// Sparse pieces split off the rim, opening up clear water between arcs.
	float outer = rim_width * (1.79 + 0.24 * broad);
	float strip = 1.0 - smoothstep(rim_width * 0.06, rim_width * 0.24 + footprint,
		abs(distance_to_edge - outer));
	float connected = smoothstep(-0.02, 0.81, broad * 0.62 + fine * 0.38);
	float thread = strip * connected * min(attach, 1.3) * 0.59;
	return max(edge, thread);
}
