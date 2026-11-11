shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, blend_mix;

#include "res://shaders/ember_surface_grid.gdshaderinc"

uniform mat4 world_to_arena;
uniform vec2 grid_origin;
uniform vec2 grid_size;
uniform float cell_size = 1.2;
uniform vec4 line_color : source_color = vec4(0.85, 0.94, 1.0, 0.66);
uniform sampler2D cell_colors : source_color, filter_nearest, repeat_disable;
uniform bool cell_outline = false;
uniform bool wave_enabled = false;
uniform vec2 wave_origin;
uniform float wave_radius = -1.2;
varying vec2 arena_xz;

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
	ALBEDO = pigment / alpha;
	ALPHA = alpha;
}
