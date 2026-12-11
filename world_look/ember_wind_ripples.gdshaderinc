#include "res://world_look/ember_runoff_cells.gdshaderinc"

// Local oscillation on overlapping triangular kernels. The gradient of
// each kernel is used for normals, so reflections do not drift as a sheet.
vec3 ember_ripple_patch(vec2 cell, vec2 at, float clock) {
	float radius = max(0.0, 0.5 - dot(at, at));
	vec3 seed = runoff_cell_site(cell + vec2(5.2, -3.1));
	float rate = mix(1.86, 4.12, seed.y);
	float phase = seed.x * 6.2831853 + clock * rate;
	vec2 tilt = vec2(cos(phase), sin(phase));
	float height = dot(tilt, at) + 0.14 * sin(phase * 0.81 + seed.z * 6.2831853);
	float shape = radius * radius * radius;
	float envelope = mix(0.65, 1.0, seed.z);
	return vec3(radius * height, radius * tilt - 8.0 * at * height) * (shape * envelope);
}

vec3 ember_wind_ripples(vec2 world, vec2 wind, float clock, float footprint) {
	if (footprint >= 0.51) return vec3(0.0);
	vec2 across = vec2(-wind.y, wind.x);
	vec2 local = vec2(dot(world, wind), dot(world, across));
	const vec2 scale = vec2(0.91, 1.17);
	vec2 point = local * scale;
	const float skew = 0.3660254;
	const float unskew = 0.2113249;
	vec2 cell = floor(point + (point.x + point.y) * skew);
	vec2 at = point - cell + (cell.x + cell.y) * unskew;
	vec2 middle = at.x >= at.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec3 shape = ember_ripple_patch(cell, at, clock)
		+ ember_ripple_patch(cell + middle, at - middle + unskew, clock)
		+ ember_ripple_patch(cell + vec2(1.0), at - 1.0 + 2.0 * unskew, clock);
	vec2 slope = shape.yz * scale;
	vec2 gradient = wind * slope.x + across * slope.y;
	return vec3(shape.x, gradient) * (8.8 * (1.0 - smoothstep(0.17, 0.51, footprint)));
}
