#ifndef EMBER_RUNOFF_REGION_LOOKUP
#define EMBER_RUNOFF_REGION_LOOKUP
uniform sampler2D ember_region_ids : filter_nearest, repeat_disable, hint_default_black;

bool ember_runoff_is_watercourse(int region) {
	// Authored reaches inherit the shared river row when individual rows run out.
	return region == 3 || region >= 5;
}

int ember_runoff_region(vec2 field_uv, vec2 world_xz, float level, float marine, float sea_level,
		vec4 lake_bounds, float lake_level) {
	if (any(lessThan(field_uv, vec2(0.0))) || any(greaterThan(field_uv, vec2(1.0)))) return 1;
	int course = int(round(textureLod(ember_region_ids, field_uv, 0.0).r * 255.0));
	if (course >= 3) return course;
	if (marine > 0.5 || abs(level - sea_level) < 0.38) return 1;
	vec2 inside = min(world_xz - lake_bounds.xy, lake_bounds.zw - world_xz);
	if (min(inside.x, inside.y) >= 0.0 && abs(level - lake_level) < 0.52) return 4;
	return 2;
}
#endif
