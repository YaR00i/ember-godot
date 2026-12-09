#ifndef EMBER_FOAM_PROFILES
#define EMBER_FOAM_PROFILES
#include "res://world_look/ember_runoff_cells.gdshaderinc"
// Eight rows per region, in the order of UpstreamLook.FOAM.
uniform vec4 ember_foam_profiles[128];
const int FOAM_EDGE = 0;
const int FOAM_EDGE_AND_BIRTH = 1;
const int FOAM_BREAKER = 2;
const int FOAM_PATTERN = 3;
const int FOAM_RETURN = 4;
const int FOAM_RETENTION = 5;
const int FOAM_VISIBILITY = 6;
const int FOAM_SOURCES = 7;

vec4 ember_foam_profile(int region, int field) {
	return ember_foam_profiles[clamp(region, 0, 15) * 8 + field];
}

float ember_foam_shoal_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	vec2 blend = local * local * (3.0 - 2.0 * local);
	float lower = mix(runoff_cell_site(cell).x, runoff_cell_site(cell + vec2(1.0, 0.0)).x, blend.x);
	float upper = mix(runoff_cell_site(cell + vec2(0.0, 1.0)).x,
		runoff_cell_site(cell + 1.0).x, blend.x);
	return mix(lower, upper, blend.y);
}

float ember_foam_edge_depth(vec2 world, vec2 velocity, vec4 edge) {
	if (edge.w <= 0.0) return edge.y;
	float noise = ember_foam_shoal_noise((world - velocity * 0.42) * 2.8);
	return edge.y * (1.0 + (noise * 2.0 - 1.0) * edge.w);
}

float ember_foam_edge_band(float depth, float span, float softness) {
	float start = max(span * 0.15, span * (1.0 - 0.82 * softness));
	return 1.0 - smoothstep(start, span, depth);
}
#endif
