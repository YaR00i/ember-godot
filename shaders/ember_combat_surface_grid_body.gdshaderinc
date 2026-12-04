#include "res://shaders/ember_surface_grid.gdshaderinc"

uniform mat4 world_to_arena;
uniform vec2 grid_origin;
uniform vec2 grid_size;
uniform float cell_size = 1.2;
uniform vec4 line_color : source_color = vec4(0.85, 0.94, 1.0, 0.66);
uniform sampler2D cell_colors : source_color, filter_nearest, repeat_disable;
uniform sampler2D obstacle_cells : filter_nearest, repeat_disable;
uniform bool show_obstacles = false;
uniform bool cell_outline = false;
uniform bool wave_enabled = false;
uniform vec2 wave_origin;
uniform float wave_radius = -1.2;
uniform float field_opacity : hint_range(0.0, 1.0) = 1.0;
varying vec2 arena_xz;

#ifdef EMBER_GRID_OPAQUE_DEPTH
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;

float view_distance(float depth, mat4 inverse_projection) {
	vec4 view = inverse_projection * vec4(0.0, 0.0, depth, 1.0);
	return -view.z / view.w;
}
#endif

void vertex() {
	arena_xz = (world_to_arena * MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	if (CAMERA_VISIBLE_LAYERS == (1u << 18u)) { discard; }
	vec2 position = arena_xz - grid_origin;
	// Half a pixel beyond the boundary keeps the outer frame complete.
	vec2 margin = fwidth(position) * 0.7;
	if (any(lessThan(position, -margin)) || any(greaterThan(position, grid_size + margin))) { discard; }
	float line = surface_grid_line(position, cell_size, 1.25, 0.002);
	vec4 fill = textureLod(cell_colors, position / grid_size, 0.0);
	vec2 phase = fract(position / cell_size);
	float edge = min(min(phase.x, phase.y), min(1.0 - phase.x, 1.0 - phase.y));
	if (cell_outline) {
		float feather = clamp(fwidth(edge), 0.01, 0.035);
		float inset = smoothstep(0.055 - feather, 0.055 + feather, edge);
		float rim = 1.0 - smoothstep(0.090, 0.12, edge);
		fill.a = min(1.0, fill.a * inset * (1.0 + 0.65 * rim));
	} else {
		fill.a *= smoothstep(0.035, 0.07, edge);
	}
	float line_alpha = line * line_color.a;
	float alpha = line_alpha + fill.a * (1.0 - line_alpha);
	vec3 pigment = line_color.rgb * line_alpha + fill.rgb * fill.a * (1.0 - line_alpha);
	if (show_obstacles) {
		vec2 grid = position / cell_size;
		vec2 tile = floor(grid);
		vec2 size = grid_size / cell_size;
		vec2 uv = (tile + 0.5) / size;
		vec3 obstacle = textureLod(obstacle_cells, uv, 0.0).rgb;
		float west = tile.x >= 1.0 ? textureLod(obstacle_cells, uv - vec2(1.0 / size.x, 0.0), 0.0).g : 0.0;
		float north = tile.y >= 1.0 ? textureLod(obstacle_cells, uv - vec2(0.0, 1.0 / size.y), 0.0).b : 0.0;
		float wall = max(max(west * (1.0 - smoothstep(0.025, 0.075, phase.x)),
			obstacle.g * smoothstep(0.925, 0.975, phase.x)),
			max(north * (1.0 - smoothstep(0.025, 0.075, phase.y)),
				obstacle.b * smoothstep(0.925, 0.975, phase.y)));
		float stripe = fract((grid.x + grid.y) * 4.0);
		float hatch = smoothstep(0.06, 0.20, stripe) * (1.0 - smoothstep(0.30, 0.44, stripe));
		float inset = smoothstep(0.025, 0.10, edge);
		float mark = max(wall * 0.92, obstacle.r * inset * (0.26 + 0.56 * hatch));
		vec3 obstacle_color = vec3(0.60, 0.65, 0.70);
		pigment = pigment * (1.0 - mark) + obstacle_color * mark;
		alpha = alpha * (1.0 - mark) + mark;
	}
	if (wave_enabled) {
		float delta = (distance(arena_xz, wave_origin) - wave_radius) / cell_size;
		float revealed = 1.0 - smoothstep(-0.45, 0.03, delta);
		float crest = 1.0 - smoothstep(0.02, 0.29, abs(delta + 0.12));
		float light = crest * (0.12 + 0.55 * line);
		alpha *= revealed;
		pigment *= revealed;
		pigment = pigment * (1.0 - light) + vec3(0.83, 1.0, 0.90) * light;
		alpha = alpha * (1.0 - light) + light;
	}
	if (alpha < 0.01) { discard; }
#ifdef EMBER_GRID_OPAQUE_DEPTH
	// Keep the floor projection and cell picking aligned. Water already drew
	// its color, but only opaque scene depth should hide the tactical marks.
	float scene_depth = textureLod(opaque_depth, SCREEN_UV, 0.0).r;
	float gap = view_distance(FRAGCOORD.z, INV_PROJECTION_MATRIX)
		- view_distance(scene_depth, INV_PROJECTION_MATRIX);
	if (gap > 0.014) { discard; }
#endif
	ALBEDO = pigment / alpha;
	ALPHA = alpha * field_opacity;
}
