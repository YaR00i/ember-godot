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
uniform float storybook_strength = 0.0;
uniform bool storybook_polished = false;
uniform bool storybook_refined = false;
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
	float width = storybook_refined ? 0.84 : (storybook_strength > 0.0 ? 0.92 : 1.25);
	float line = surface_grid_line(position, cell_size, width, 0.002);
	vec4 fill = textureLod(cell_colors, position / grid_size, 0.0);
	vec2 phase = fract(position / cell_size);
	float edge = min(min(phase.x, phase.y), min(1.0 - phase.x, 1.0 - phase.y));
	if (storybook_strength > 0.0 && fill.a > 0.0) {
		vec2 outline = abs(phase - vec2(0.5)) - vec2(0.442);
		float rounded_edge = length(max(outline + 0.026, vec2(0.0))) + min(max(outline.x + 0.026, outline.y + 0.026), 0.0) - 0.026;
		float aa = clamp(fwidth(rounded_edge), 0.005, 0.035);
		float mask = 1.0 - smoothstep(-aa, aa, rounded_edge);
		float rim = (1.0 - smoothstep(0.004, 0.022 + aa, abs(rounded_edge + 0.014))) * mask;
		float glow = (1.0 - smoothstep(0.0, 0.17, abs(rounded_edge + 0.024))) * mask;
		float corners = step(0.32, min(abs(phase.x - 0.5), abs(phase.y - 0.5)));
		float wash = 0.40 + 0.27 * (1.0 - (phase.x + phase.y) * 0.5);
		float tint = min(0.52, rim * 0.44 + glow * 0.16);
		if (storybook_polished) {
			float breath = 0.88 + 0.12 * sin(TIME * 2.4 - dot(floor(position / cell_size), vec2(0.24, 0.31)));
			float well = 1.0 - smoothstep(0.14, 0.61, length(phase - vec2(0.42, 0.43)));
			wash = 0.29 + well * 0.30 + glow * 0.13;
			tint += rim * 0.17 * breath;
			glow *= breath * 1.24;
		}
		fill.rgb = mix(fill.rgb, vec3(1.0, 0.97, 0.87), tint);
		fill.a = min(0.93, fill.a * storybook_strength * (mask * wash + rim * (0.50 + corners * 0.16) + glow * 0.27));
		if (storybook_refined) {
			// A feather outside the inset and a thin lit edge, both within the cell.
			float soft_rim = exp(-abs(rounded_edge + 0.012) * 27.0);
			float core = (1.0 - smoothstep(0.003, aa + 0.016, abs(rounded_edge + 0.012)));
			float breath = 0.92 + 0.08 * sin(TIME * 2.0 - dot(floor(position / cell_size), vec2(0.23, 0.31)));
			fill.a = min(0.86, fill.a * 0.80 + (soft_rim * 0.15 + core * 0.12) * breath * smoothstep(0.0, 0.35, fill.a + 0.20));
			fill.rgb = mix(fill.rgb, vec3(0.90, 0.99, 1.0), core * 0.33);
		}
	} else if (cell_outline) {
		float feather = clamp(fwidth(edge), 0.01, 0.035);
		float inset = smoothstep(0.055 - feather, 0.055 + feather, edge);
		float rim = 1.0 - smoothstep(0.090, 0.12, edge);
		fill.a = min(1.0, fill.a * inset * (1.0 + 0.65 * rim));
	} else {
		fill.a *= smoothstep(0.035, 0.07, edge);
	}
	float line_alpha = line * line_color.a;
	if (storybook_refined) {
		vec2 control_edge = min(position, grid_size - position) / cell_size;
		line_alpha *= mix(0.70, 1.0, smoothstep(0.0, 1.65, min(control_edge.x, control_edge.y)));
	}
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
		if (storybook_strength > 0.0) {
			mark = max(wall * 0.56, obstacle.r * inset * (0.04 + 0.15 * hatch));
		}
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
