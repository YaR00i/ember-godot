shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix;
#include "res://shaders/ember_surface_grid.gdshaderinc"

uniform mat4 world_to_plan;
uniform sampler2D index_map : filter_nearest, repeat_disable;
uniform sampler2D segment_map : filter_nearest, repeat_disable;
uniform vec2 page_origin;
uniform ivec2 page_size = ivec2(1);
uniform int data_width = 256;
uniform bool selected_fill = false;
uniform vec2 selected_corners[4];
uniform bool selected_grid = true;
uniform vec4 grid_axes = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 grid_offset;
uniform bool detail_grid_enabled = false;
uniform vec2 detail_grid_center;
uniform bool water_cut_enabled = false;
uniform sampler2D water_cut : filter_nearest, repeat_disable;
uniform ivec2 water_cut_origin;
uniform ivec2 water_cut_size = ivec2(1);
varying vec2 plan_position;

vec4 segment_texel(int address) {
	return texelFetch(segment_map, ivec2(address % data_width, address / data_width), 0);
}

void vertex() {
	plan_position = (world_to_plan * MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / 16.0;
}

void fragment() {
	if (water_cut_enabled) {
		ivec2 cell = ivec2(floor(plan_position * 16.0)) - water_cut_origin;
		if (all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, water_cut_size)) && texelFetch(water_cut, cell, 0).r > 0.5) discard;
	}
	float pixel = max(length(dFdx(plan_position)), length(dFdy(plan_position)));
	vec3 ink = vec3(0.0);
	float opacity = 0.0;
	if (selected_fill) {
		bool positive = true;
		bool negative = true;
		for (int i = 0; i < 4; i++) {
			vec2 edge = selected_corners[(i + 1) % 4] - selected_corners[i];
			vec2 offset = plan_position - selected_corners[i];
			float cross = edge.x * offset.y - edge.y * offset.x;
			positive = positive && cross >= 0.0;
			negative = negative && cross <= 0.0;
		}
		if (positive || negative) {
			ink = vec3(1.0, 0.75, 0.3);
			opacity = 0.025;
			vec2 grid_position = mat2(grid_axes.xy, grid_axes.zw) * plan_position + grid_offset;
			if (selected_grid) opacity += surface_grid_line(grid_position, 1.0, 1.0, 0.003) * 0.10;
			if (selected_grid && detail_grid_enabled && pixel < 0.25 / 8.0) {
				vec2 centre = mat2(grid_axes.xy, grid_axes.zw) * detail_grid_center + grid_offset;
				float radius = max(abs(grid_position.x - centre.x), abs(grid_position.y - centre.y));
				opacity += surface_grid_line(grid_position, 0.25, 1.0, 0.001) * 0.12 * (1.0 - smoothstep(1.7, 2.0, radius));
			}
		}
	}
	ivec2 cell = ivec2(floor(plan_position / 16.0) - page_origin);
	if (all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, page_size))) {
		vec2 span = texelFetch(index_map, cell, 0).rg;
		int start = int(span.x);
		int count = int(span.y);
		for (int i = 0; i < count; i++) {
			vec4 edge = segment_texel((start + i) * 2);
			vec4 colour = segment_texel((start + i) * 2 + 1);
			vec2 ab = edge.zw - edge.xy;
			float t = clamp(dot(plan_position - edge.xy, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0);
			float distance_to_line = length(plan_position - mix(edge.xy, edge.zw, t));
			float width = max(pixel * (colour.a > 0.8 ? 1.35 : 0.85), 0.008);
			float alpha = (1.0 - smoothstep(width, width + max(pixel, 0.003), distance_to_line)) * colour.a;
			if (alpha > opacity) { ink = colour.rgb; opacity = alpha; }
		}
	}
	if (opacity < 0.005) discard;
	ALBEDO = ink;
	ALPHA = opacity;
}
