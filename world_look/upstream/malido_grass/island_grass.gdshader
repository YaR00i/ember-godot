// Malido, Stylized Multimesh Grass Shader (CC0 1.0). See SOURCE.md.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;
// Nice Shader by @_Malido ^^

#include "res://world_look/meadow/ember_meadow_pigment.gdshaderinc"

uniform float meadow_pigment_variation = 0.0;
uniform float meadow_pigment_strength = 1.0;
uniform vec3 top_color: source_color;
uniform vec3 bottom_color: source_color;
uniform float ambient_occlusion_factor: hint_range(0.0, 1.0, 0.01) = 0.3;
uniform float player_displacement_strength: hint_range(0.0, 1.0, 0.01) = 0.4;
uniform float player_displacement_size: hint_range(0.0, 2.0, 0.01) = 1.0;

uniform vec3 wind_direction; // Use a negative y component to give it an extra touch (For displacement effect and noise scroll direction)
uniform float wind_strength: hint_range(0.0, 1.0, 0.01) = 0.3;
uniform sampler2D wind_noise; // Periln FBM Noise looks Best
uniform float wind_noise_size: hint_range(0.0, 1.0, 0.001) = 0.05; // high values dont work well
uniform float wind_noise_speed: hint_range(0.0, 1.0, 0.001) = 0.1;

// Instance the Player Position through a GDScript in the _physics_process
// Terrain3D owns the RenderingServer instances; one scene material binds the current leader.
uniform vec3 player_position = vec3(0.0, -10000.0, 0.0);
uniform bool _terrain_colors_bound = false;
uniform highp sampler2DArray _terrain_colors : source_color, filter_linear, repeat_disable;
uniform int _terrain_region_map[1024];
uniform float _terrain_region_size = 256.0;
uniform float _terrain_vertex_spacing = 1.0;
uniform float blade_height_scale = 1.0;
uniform float blade_width_scale = 1.0;
uniform vec2 distance_thinning = vec2(53.0, 108.0);
varying flat vec3 island_tint;
varying flat float distance_tint;

vec3 island_ground_color(vec2 world_root, vec3 fallback) {
	if (!_terrain_colors_bound) return fallback;
	vec2 uv = (world_root / _terrain_vertex_spacing + vec2(0.5)) / _terrain_region_size;
	ivec2 cell = ivec2(floor(uv)) + ivec2(16);
	if (any(lessThan(cell, ivec2(0))) || any(greaterThan(cell, ivec2(31)))) return fallback;
	int layer = _terrain_region_map[cell.y * 32 + cell.x] - 1;
	if (layer < 0) return fallback;
	return textureLod(_terrain_colors, vec3(fract(uv), float(layer)), 0.0).rgb;
}

void vertex() {
	VERTEX *= vec3(blade_width_scale, blade_height_scale, blade_width_scale);
	vec3 root = MODEL_MATRIX[3].xyz;
	float distance_m = length(CAMERA_POSITION_WORLD.xz - root.xz);
	// The root defines the seed, never a vertex or the instancer cell.
	float distance_weight = smoothstep(distance_thinning.x, distance_thinning.y, distance_m);
	float seed = fract(sin(dot(root.xz, vec2(27.137, 71.813))) * 43758.5453);
	float coverage = 1.0 - smoothstep(seed * 0.81, seed * 0.81 + 0.19, distance_weight);
	VERTEX.xz *= mix(0.92, 1.12, seed);
	VERTEX.y *= mix(0.93, 1.12, seed);
	island_tint = island_ground_color(root.xz, COLOR.rgb);
	if (meadow_pigment_variation > 0.0) {
		vec3 field = meadow_field_tone(sample_meadow_pigment(root.xz));
		vec3 tuft = mix(vec3(0.93, 0.98, 1.045), vec3(1.07, 1.02, 0.94), seed);
		island_tint *= mix(vec3(1.0), field * tuft, clamp(meadow_pigment_variation * meadow_pigment_strength, 0.0, 1.0));
	}
	distance_tint = distance_weight;
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	vec3 wind_texture = texture(wind_noise, world_position.xz * wind_noise_size + normalize(-wind_direction.xz) * (TIME + UV.y / 2.5) * wind_noise_speed).rgb;
	vec3 wind_vector = (vec4(wind_texture * normalize(wind_direction) * wind_strength, 0.0) * MODEL_MATRIX).xyz;

	float player_height = smoothstep(1.0, 0.0, length(player_position.y - world_position.y + 0.3));
	vec3 push_direction = vec3(world_position - player_position) * vec3(1 , -0.3 ,1);
	float player_position_factor = smoothstep(player_displacement_size, 0.0, length(push_direction));

	vec3 player_push_vector = (vec4(normalize(push_direction), 0.0) * MODEL_MATRIX).xyz;

	// Apply Player Position displacement
	VERTEX += player_push_vector * (1.0 - UV.y) * player_position_factor * player_displacement_strength * player_height;
	// Apply Wind displacement linearly
	VERTEX += wind_vector * (1.0 - UV.y) * (1.0 - player_position_factor * 0.7);

	// A new normal correction, which aligns the normals of the mesh facing upwards no matter the original direction.
	VERTEX *= coverage;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 color = mix(bottom_color, top_color, smoothstep(0.06, 0.88, 1.0 - UV.y));

	// Add fake ambient occlusion by darkening the base of the mesh
	float ao_fallof = pow(UV.y, 5.0);
	vec3 ao_color = bottom_color * (1.0 - ambient_occlusion_factor);

	vec3 blade_color = mix(color, ao_color, ao_fallof);
	vec3 tinted = mix(blade_color, blade_color * island_tint, 0.66);
	ALBEDO = mix(tinted, bottom_color * mix(vec3(1.0), island_tint, 0.75), distance_tint * 0.72);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;

	// Just removing some funny shading
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}