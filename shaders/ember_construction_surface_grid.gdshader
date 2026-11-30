shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;

#include "res://shaders/ember_surface_grid.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 surface_point;
uniform vec3 surface_normal = vec3(0.0, 1.0, 0.0);
uniform vec3 grid_right = vec3(1.0, 0.0, 0.0);
uniform vec3 grid_forward = vec3(0.0, 0.0, 1.0);
uniform vec2 grid_offset;
uniform float spacing = 0.5;
uniform float radius = 1.5;
uniform float thickness = 0.5;
uniform float ring_size = 0.24;
uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.28, 1.0);
uniform bool transparent_plane = false;
uniform bool terrain_receiver = false;
uniform highp sampler2DArray terrain_heights : repeat_disable, filter_nearest;
uniform int terrain_regions[1024];
uniform float terrain_region_size = 256.0;
uniform float terrain_vertex_spacing = 1.0;
varying vec3 terrain_point;

// Terrain3D's native height atlas. The grid uses the ground rather than the depth of grass.
float height_texel(vec2 cell) {
	vec2 region = floor(cell / terrain_region_size);
	ivec2 index = ivec2(region) + ivec2(16);
	if (any(lessThan(index, ivec2(0))) || any(greaterThanEqual(index, ivec2(32)))) return 10000.0;
	int layer = terrain_regions[index.y * 32 + index.x] - 1;
	if (layer < 0) return 10000.0;
	return texelFetch(terrain_heights, ivec3(ivec2(cell - region * terrain_region_size), layer), 0).r;
}

float terrain_height(vec2 at) {
	vec2 sample_at = at / terrain_vertex_spacing;
	vec2 cell = floor(sample_at);
	vec2 t = fract(sample_at);
	float a = height_texel(cell);
	float b = height_texel(cell + vec2(1.0, 0.0));
	float c = height_texel(cell + vec2(0.0, 1.0));
	float d = height_texel(cell + vec2(1.0));
	if (max(max(a, b), max(c, d)) >= 9999.0) return 10000.0;
	return mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
}

void vertex() {
	if (terrain_receiver) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float height = terrain_height(world.xz);
		VERTEX.y += (height < 9999.0 ? height + 0.025 - world.y : 0.0) / MODEL_MATRIX[1].y;
		terrain_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

vec3 surface_world(vec2 uv, float depth, mat4 inverse_camera) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 point = inverse_camera * vec4(ndc, 1.0);
	return point.xyz / point.w;
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	if (depth <= 0.0000001 && !transparent_plane) discard;
	mat4 inverse_camera = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX;
	vec3 world = surface_world(SCREEN_UV, max(depth, 0.000001), inverse_camera);
	if (terrain_receiver) {
		if (terrain_height(terrain_point.xz) >= 9999.0) discard;
		float terrain_at_depth = terrain_height(world.xz);
		float surface_z = (VIEW_MATRIX * vec4(terrain_point, 1.0)).z;
		float depth_z = (VIEW_MATRIX * vec4(world, 1.0)).z;
		if (depth_z > surface_z + 0.025 && world.y > terrain_at_depth + 0.44) discard;
		world = terrain_point;
	} else if (transparent_plane) {
		// Transparent water does not write the same depth as the opaque support.
		vec3 near_point = surface_world(SCREEN_UV, 1.0, inverse_camera);
		vec3 segment = world - near_point;
		float denominator = dot(segment, surface_normal);
		if (abs(denominator) < 0.00001) discard;
		float fraction = dot(surface_point - near_point, surface_normal) / denominator;
		if (fraction < 0.0 || fraction > 1.001) discard;
		world = near_point + segment * fraction;
	}
	vec3 offset = world - surface_point;
	vec2 plane = vec2(dot(offset, grid_right), dot(offset, grid_forward));
	vec2 coords = plane + grid_offset;
	float distance_to_center = length(plane);
	float grid = surface_grid_line(coords, spacing, 1.15, 0.009);
	float major = surface_grid_line(coords, spacing * 4.0, 1.7, 0.015);
	float minor_fade = 1.0 - smoothstep(0.11, 0.40, max(fwidth(coords.x), fwidth(coords.y)) / spacing);
	float ring_width = max(fwidth(distance_to_center), 0.015);
	float ring = 1.0 - smoothstep(ring_width * 0.45, ring_width * 1.85, abs(distance_to_center - ring_size));
	float dot_mark = 1.0 - smoothstep(ring_size * 0.12, ring_size * 0.26, distance_to_center);
	float band = terrain_receiver ? 0.0 : abs(dot(offset, surface_normal));
	vec3 depth_normal = normalize(cross(dFdx(world), dFdy(world)));
	float facing = (transparent_plane || terrain_receiver) ? 1.0 : smoothstep(0.25, 0.72, abs(dot(depth_normal, surface_normal)));
	float fade = (1.0 - smoothstep(radius * 0.62, radius, distance_to_center))
		* (1.0 - smoothstep(thickness * 0.63, thickness, band));
	float lines = max(grid * 0.64 * minor_fade, major * 0.74);
	float anchor = max(ring, dot_mark);
	ALBEDO = mix(tint.rgb, vec3(1.0), anchor * 0.28);
	ALPHA = max(lines, anchor) * fade * facing * tint.a;
}
