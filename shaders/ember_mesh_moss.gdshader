shader_type spatial;
render_mode depth_draw_never;

#include "res://shaders/ember_object_moss.gdshaderinc"
#include "res://shaders/ember_crystal_cover.gdshaderinc"
#include "res://shaders/ember_snow_cover.gdshaderinc"

varying vec3 local_position;
varying vec3 cover_world_position;
uniform int cover_kind = 5;

void vertex() {
	local_position = VERTEX;
	cover_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 color;
	float coverage;
	float roughness = 0.94;
	float specular = 0.13;
	if (cover_kind == 5) {
		coverage = ember_moss_coverage(local_position, color) * 0.95;
	} else {
		vec3 uv = (local_position - object_moss_origin) / object_moss_extent;
		float mask = texture(object_moss_mask, uv).r;
		float pools = smoothstep(0.44, 0.70, moss_noise(local_position * 2.6));
		if (cover_kind == 6) {
			float wet = pools * smoothstep(0.38, 0.88, mask);
			float grazing = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
			color = mix(vec3(0.063, 0.073, 0.079), vec3(0.33, 0.35, 0.37), grazing * (0.42 + wet * 0.58));
			roughness = mix(0.30, 0.045, wet);
			specular = 0.85;
			coverage = mask * mix(0.38, 0.72, wet);
		} else if (cover_kind == 8) {
			float flicker = moss_noise(local_position * 4.5 + vec3(0.0, -TIME * 1.7, 0.0));
			float tongue = pow(smoothstep(0.35, 0.78,
				moss_noise(cover_world_position * vec3(0.41, 0.14, 0.43))), 1.65);
			float contour = mask + tongue * 0.37 * smoothstep(0.0, 0.14, mask);
			float rim = (1.0 - smoothstep(0.43, 0.72, contour)) * (0.34 + tongue * 0.66);
			float ember = max(smoothstep(0.39, 0.79, flicker) * 0.77, rim);
			color = mix(vec3(0.035, 0.007, 0.009), vec3(1.0, 0.18, 0.022), ember);
			EMISSION = color * (0.28 + 1.2 * ember);
			coverage = smoothstep(0.33, 0.40, contour) * 0.94;
		} else if (cover_kind == 9) {
			vec3 world_normal = mat3(INV_VIEW_MATRIX) * normalize(NORMAL);
			vec2 plane = ember_cover_plane(cover_world_position, world_normal);
			vec3 glow;
			float grazing = 1.0 - abs(dot(normalize(NORMAL), VIEW));
			color = ember_crystal_crust(plane * 0.20, grazing, glow);
			EMISSION = glow;
			roughness = 0.24;
			specular = 0.75;
			coverage = smoothstep(0.15, 0.65, mask) * 0.79;
		} else if (cover_kind == 12) {
			vec3 world_normal = mat3(INV_VIEW_MATRIX) * normalize(NORMAL);
			color = ember_snow_colour(cover_world_position);
			coverage = ember_snow_coverage(mask, world_normal, cover_world_position);
			roughness = 0.87;
			specular = 0.22;
		} else if (cover_kind == 10 || cover_kind == 11) {
			vec3 world_normal = mat3(INV_VIEW_MATRIX) * normalize(NORMAL);
			vec2 plane = ember_cover_plane(cover_world_position, world_normal);
			vec3 glow;
			color = ember_smolder_crust(plane / 16.0, TIME, glow);
			EMISSION = glow;
			roughness = 0.96;
			coverage = smoothstep(0.15, 0.65, mask) * 0.88;
		} else {
			float grain = moss_noise(local_position * 36.0);
			float streak = moss_noise(local_position * vec3(4.0, 20.0, 12.0));
			float field = mask + ((streak - 0.5) * 0.42 + (grain - 0.5) * 0.17) * sin(mask * 3.141593);
			float rim = 1.0 - smoothstep(0.44, 0.64, field);
			float frost = rim * mix(0.47, 0.94, smoothstep(0.36, 0.69, streak));
			color = mix(vec3(0.54, 0.64, 0.68), vec3(0.88, 0.94, 0.95), frost);
			roughness = mix(0.13, 0.67, frost);
			specular = 0.55;
			coverage = smoothstep(0.30, 0.40, field) * mix(0.29, 0.68, frost);
		}
	}
	if (coverage <= 0.0) { discard; }
	ALBEDO = color;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	ALPHA = coverage;
}
