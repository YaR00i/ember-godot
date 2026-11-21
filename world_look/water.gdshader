// Clipmap vertex alignment adapted from Terrain3D's example ocean shader.
// Copyright © 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors.
// MIT: addons/terrain_3d/LICENSE.txt
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

group_uniforms Palette;
uniform vec4 shallow_color : source_color = vec4(0.32, 0.72, 0.67, 1.0);
uniform vec4 deep_color : source_color = vec4(0.13, 0.45, 0.55, 1.0);
uniform vec4 foam_color : source_color = vec4(0.80, 0.91, 0.85, 1.0);
uniform float visible_depth : hint_range(0.1, 32.0, 0.1) = 5.5;
uniform float shore_width : hint_range(0.05, 2.0, 0.01) = 0.42;
uniform float foam_strength : hint_range(0.0, 1.0, 0.01) = 0.64;

group_uniforms Surface;
uniform float wave_height : hint_range(0.0, 0.35, 0.001) = 0.13;
uniform float wave_speed : hint_range(0.0, 3.0, 0.01) = 0.82;
uniform float ripple_scale : hint_range(0.2, 4.0, 0.01) = 1.0;
uniform float refraction_strength : hint_range(0.0, 0.04, 0.001) = 0.01;
uniform float roughness : hint_range(0.05, 0.9, 0.01) = 0.26;

group_uniforms Waves;
uniform float wave_length : hint_range(0.5, 12.0, 0.1) = 3.7;
uniform float wave_direction_degrees : hint_range(-180.0, 180.0, 1.0) = 34.0;
uniform float wave_direction_spread : hint_range(0.0, 60.0, 1.0) = 27.0;
uniform float wave_scale_variation : hint_range(0.0, 1.0, 0.01) = 0.78;
uniform float wave_grouping : hint_range(0.0, 1.0, 0.01) = 0.72;
uniform float wind_ripple_strength : hint_range(0.0, 1.0, 0.01) = 0.20;
uniform float wave_crest_sharpness : hint_range(0.0, 1.0, 0.01) = 0.54;

group_uniforms Map_data;
uniform float sea_level = 1.0;
uniform vec2 _water_center = vec2(0.0);
uniform vec2 _water_half_size = vec2(0.0);
uniform vec4 river_clipmap_cutout = vec4(0.0);
uniform float river_clipmap_level = 0.0;

group_uniforms Terrain3D;
uniform bool terrain_clipmap = true;
uniform float _mesh_size = 32.0;
uniform float _subdiv = 1.0;
uniform float _vertex_spacing = 1.0;
uniform vec3 _target_pos = vec3(0.0);
uniform bool _preview_bed_bound = false;
uniform highp sampler2DArray _preview_height_maps : repeat_disable, filter_nearest;
uniform int _preview_regions[1024];
uniform float _preview_region_size = 64.0;
uniform float _preview_vertex_spacing = 1.0;
group_uniforms;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
varying vec3 v_vertex;

#include "res://world_look/water_waves.gdshaderinc"
#include "res://world_look/water_surface_ownership.gdshaderinc"

vec3 scene_position(vec2 uv, float raw_depth, mat4 inverse_projection, mat4 inverse_view) {
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, raw_depth, 1.0);
	return (inverse_view * vec4(view.xyz / view.w, 1.0)).xyz;
}

float terrain_height_texel(vec2 cell) {
	vec2 region = floor(cell / _preview_region_size);
	ivec2 index = ivec2(region) + ivec2(16);
	if (any(lessThan(index, ivec2(0))) || any(greaterThanEqual(index, ivec2(32)))) return 10000.0;
	int layer = _preview_regions[index.y * 32 + index.x] - 1;
	if (layer < 0) return 10000.0;
	return texelFetch(_preview_height_maps, ivec3(ivec2(cell - region * _preview_region_size), layer), 0).r;
}

float terrain_height(vec2 world) {
	vec2 sample_at = world / _preview_vertex_spacing;
	vec2 cell = floor(sample_at);
	vec2 between = fract(sample_at);
	float a = terrain_height_texel(cell);
	float b = terrain_height_texel(cell + vec2(1.0, 0.0));
	float c = terrain_height_texel(cell + vec2(0.0, 1.0));
	float d = terrain_height_texel(cell + vec2(1.0));
	if (max(max(a, b), max(c, d)) >= 9999.0) return 10000.0;
	return mix(mix(a, b, between.x), mix(c, d, between.x), between.y);
}

void vertex() {
	// Get vertex of flat plane in world coordinates and set world UV
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Local water meshes already have their final shore geometry.
	if (terrain_clipmap) {
		// Geomorph vertex across clipmap LODs
		float scale = MODEL_MATRIX[0][0];
		float inv_scale = 1.0 / scale;
		float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
		float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
		vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
		// For LOD0 morph from a regular grid to an alternating grid to align with LOD1+
		vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ? // LOD0 or not
			// Shift from regular to symmetric
			mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
				round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
				round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
			// Symmetric shift
			vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
		v_vertex.xz -= shift * scale * vertex_lerp;

		// Keep the wet footprint on the authored elevation through every wave phase.
		v_vertex.y = sea_level;
	}
	vec3 draw_position = v_vertex;
	draw_position.y = river_handoff_height(v_vertex.y, river_clipmap_level);
	VERTEX = (VIEW_MATRIX * vec4(draw_position, 1.0)).xyz;
}

void fragment() {
	vec2 local = abs(v_vertex.xz - _water_center);
	if (_water_half_size.x > 0.0 && (local.x > _water_half_size.x || local.y > _water_half_size.y)) {
		discard;
	}

	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec3 ground = scene_position(SCREEN_UV, max(raw_depth, 0.000001), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float bed = _preview_bed_bound ? terrain_height(v_vertex.xz) : 10000.0;
	bool anchored = bed < 9999.0;
	float depth = anchored ? v_vertex.y - bed : (raw_depth <= 0.000001 ? visible_depth : max(v_vertex.y - ground.y, 0.0));
	if (anchored && depth <= 0.008) discard;
	// The same surface is visible looking uphill along a river. Skip the
	// back of the sea plane and unbound preview surfaces.
	if (!FRONT_FACING && (terrain_clipmap || !anchored)) discard;
	bool river_owned = river_owns_surface(v_vertex.xz);
	if (terrain_clipmap && river_owned) discard;
	float handoff = 1.0;
	if (!terrain_clipmap && all(greaterThanEqual(v_vertex.xz, river_clipmap_cutout.xy))
			&& all(lessThan(v_vertex.xz, river_clipmap_cutout.zw))
			&& (anchored ? bed < river_clipmap_level - 0.03
				: raw_depth <= 0.000001 || ground.y < river_clipmap_level - 0.03)) {
		if (_receiving_river && _water_ownership_bound) {
			if (!river_owned) discard;
		} else {
			handoff = smoothstep(0.18, 0.35, v_vertex.y - river_clipmap_level);
			if (handoff <= 0.0) discard;
		}
	}
	float ray_depth = raw_depth <= 0.000001 ? visible_depth : min(length(v_vertex - ground), visible_depth);
	float grazing = 1.0 - smoothstep(0.14, 0.62, abs((mat3(INV_VIEW_MATRIX) * VIEW).y));
	float optical_length = anchored ? min(ray_depth, depth / max(0.15, 1.0 - grazing)) : ray_depth;
	float optical_depth = mix(depth, max(depth, optical_length), grazing);
	float absorption = 1.0 - exp(-2.4 * optical_depth / visible_depth);

	float frequency = ripple_scale / wave_length;
	vec2 point = v_vertex.xz * frequency;
	vec2 bends = vec2(
		broad_value_noise(point * 0.61 + vec2(14.2, 3.7)),
		broad_value_noise(point * 0.54 + vec2(-8.3, 23.4))
	);
	vec3 wave = natural_wave_state(point + (bends - 0.5) * 1.26, TIME);
	float estuary = river_handoff_nearby(v_vertex.xz) * (terrain_clipmap
		? 1.0 : 1.0 - smoothstep(0.05, 0.24, abs(v_vertex.y - river_clipmap_level)));
	float wave_amount = smoothstep(0.04, shore_width * 2.5, optical_depth) * (1.0 - estuary * 0.80);
	vec2 slope = wave.xy * (6.283185 * frequency * wave_height * wave_amount);
	vec3 normal_ws = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = mat3(VIEW_MATRIX) * normal_ws;
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	vec2 refraction_uv = clamp(SCREEN_UV + NORMAL.xy * refraction_strength
		* (1.0 - grazing) * smoothstep(0.02, shore_width, depth), vec2(0.002), vec2(0.998));
	if (refraction_strength > 0.0) {
		float candidate_depth = textureLod(depth_texture, refraction_uv, 0.0).r;
		vec3 candidate = scene_position(refraction_uv, max(candidate_depth, 0.000001), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		if (candidate.y >= v_vertex.y) {
			refraction_uv = SCREEN_UV;
		}
	}
	vec3 background = textureLod(screen_texture, refraction_uv, 0.0).rgb;
	vec3 tint = mix(shallow_color.rgb, deep_color.rgb, absorption);
	tint = mix(tint, vec3(0.46, 0.64, 0.69), fresnel * grazing * 0.86);
	float shore = smoothstep(0.008, 0.07, depth)
		* (1.0 - smoothstep(shore_width * 0.28, shore_width, depth));
	float foam_motion = mix(0.78, 1.0, smoothstep(-0.55, 0.65, wave.z));
	float foam = shore * foam_motion * foam_strength * (1.0 - grazing);
	float cover = clamp(0.23 + 0.65 * absorption + 0.16 * fresnel, 0.0, 0.96)
		* smoothstep(0.0, 0.22, optical_depth);
	cover = mix(cover, 0.98, fresnel * grazing * smoothstep(0.025, 0.18, depth));
	float crest = smoothstep(0.18, 0.75, wave.z);
	float patches = smoothstep(0.23, 0.78, bends.x);
	float ripple_light = mix(1.0, 0.91 + (0.13 + 0.19 * patches) * crest,
		wave_amount * min(1.0, wave_height / 0.13));
	ALBEDO = mix(tint * ripple_light, foam_color.rgb, foam) * mix(cover, 1.0, foam);
	EMISSION = background * (1.0 - cover) * (1.0 - foam) + foam_color.rgb * foam * 0.10;
	SPECULAR = 0.42;
	ROUGHNESS = roughness;
	ALPHA = handoff * (anchored ? smoothstep(0.008, 0.052, depth) : 1.0);
}
