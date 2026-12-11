#include "res://world_look/ember_runoff_cells.gdshaderinc"

// Draw the edges of cells, leaving the water visible through their interiors.
// The shoreline band and the contact line are evaluated by the water material.
float ember_surf_pattern(vec2 world, vec2 wave_tilt, vec2 drift, float time, float size, float pixel_size) {
	vec2 p = (world + drift * time + wave_tilt * 0.34) / size;
	vec2 bend = vec2(
		sin(p.y * 1.26 + time * 0.67) + 0.43 * sin(p.x * 2.15 - p.y),
		sin(p.x * 1.13 - time * 0.56) + 0.40 * sin(p.y * 1.92 + p.x));
	p += bend * 0.30;
	p += sin(vec2(3.21 * p.x + 2.71 * p.y, 3.08 * p.y - 2.86 * p.x)
		+ vec2(time * 0.42, -time * 0.37)) * 0.12;
	vec2 origin = floor(p);
	vec2 local = fract(p);
	vec3 distances = vec3(4.0);
	for (int z = -1; z <= 1; ++z) {
		for (int x = -1; x <= 1; ++x) {
			vec2 cell = vec2(float(x), float(z));
			vec2 seed = runoff_cell_site(origin + cell).xy;
			vec2 offset = local - (cell + 0.12 + seed * 0.76);
			float d = dot(offset, offset);
			float second = max(distances.x, d);
			distances = vec3(min(distances.x, d), min(distances.y, second),
				min(distances.z, max(distances.y, second)));
		}
	}
	float join = max(0.17 - (distances.z - distances.y), 0.0);
	float edge = max(0.0, distances.y - distances.x - join * join);
	float antialias = clamp(pixel_size * 0.50, 0.007, 0.060);
	float width = mix(0.032, 0.055, sin(dot(p, vec2(1.11, 0.86))) * 0.5 + 0.5);
	float line = 1.0 - smoothstep(width - antialias, width + antialias, edge);
	float opening = smoothstep(-0.88, -0.15, sin(p.x * 0.89 + p.y * 1.46) * sin(p.y * 0.71 - p.x * 0.62));
	return line * opening * (1.0 - smoothstep(0.12, 0.33, pixel_size));
}

uniform bool ember_live_foam = false;
uniform sampler2D ember_foam_history : filter_linear, repeat_disable, hint_default_black;
uniform vec2 ember_foam_focus;
uniform vec4 ember_foam_frame = vec4(0.0, 0.0, 1.0, 1.0);

#include "res://world_look/ember_foam_profiles.gdshaderinc"

float ember_transported_foam(vec2 world, vec4 look) {
	vec2 uv = (world - ember_foam_frame.xy) / ember_foam_frame.zw;
	float distance_from_center = length(world - ember_foam_focus) / ember_foam_frame.z;
	if (distance_from_center >= 0.43) return 0.0;
	float mass = textureLod(ember_foam_history, uv, 0.0).r;
	float visibility_floor = ember_scatter_water_look ? look.y * 0.56 : look.y;
	float ramp = ember_scatter_water_look ? 0.19 : 0.32;
	if (ember_scatter_stock_optics) {
		// Thin aeration across the bed should read as water. Preserve
		// contrast for the dense patches carried by actual breaking waves.
		visibility_floor = look.y + 0.075;
		ramp = 0.29;
	}
	float contour = pow(smoothstep(visibility_floor, visibility_floor + ramp, mass), max(look.x, 0.05));
	return contour * mix(0.72, 1.0, smoothstep(0.20, 0.62, mass))
		* (1.0 - smoothstep(0.30, 0.43, distance_from_center));
}
