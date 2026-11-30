// Screen-sized grid lines shared by the terrain brush and the battle overlay.
float surface_grid_line(vec2 position, float spacing, float width_px, float minimum_width) {
	vec2 phase = mod(position, vec2(spacing));
	vec2 distance_to_line = min(phase, vec2(spacing) - phase);
	vec2 pixel = max(fwidth(position) * width_px, vec2(minimum_width));
	vec2 line = vec2(1.0) - smoothstep(vec2(0.0), pixel, distance_to_line);
	// A vertical face exactly on a grid boundary must not become a solid stripe.
	line *= step(vec2(0.000001), fwidth(position));
	return max(line.x, line.y);
}
