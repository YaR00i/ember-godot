shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://shaders/ember_act_palette.gdshaderinc"

uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 base_factor = vec4(1.0);
uniform float alpha_cutoff = 0.5;
// 0: clothing and accessories, 1: body skin, 2: face, 3: facial drawing, 4: scalp.
uniform int surface_role = 0;
uniform float shade_center = 0.43;
uniform float shade_width = 0.46;
uniform float reflection_strength = 0.04;
uniform float iris_catchlight = 0.0;
uniform sampler2D iris_highlight_pattern : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform bool iris_highlight_overlay = false;
uniform float cheek_strength = 0.53;
uniform float cheek_height = -0.057;
uniform float cheek_offset = 0.043;
uniform float skin_cast_shadow_mix : hint_range(0.0, 1.0) = 1.0;

instance uniform vec3 hair_head_right = vec3(1.0, 0.0, 0.0);
instance uniform vec3 hair_head_up = vec3(0.0, 1.0, 0.0);
instance uniform vec3 hair_head_origin = vec3(0.0);
instance uniform float hair_world_per_metre = 1.0;
varying vec3 face_point;
varying vec3 face_normal;
const vec3 SKIN_SHADOW_TINT = vec3(1.0, 0.80, 0.71);

// Mira's highlight atlas paints one main catchlight in each eye cell.
float iris_main_highlight_mask(vec2 uv) {
	vec2 center = vec2(uv.x < 0.5 ? 224.0 : 720.0, 213.0);
	float distance_px = length(uv * vec2(1024.0, 512.0) - center);
	return 1.0 - smoothstep(20.0, 27.0, distance_px);
}

void vertex() {
	if (surface_role == 2 || surface_role == 3) {
		vec3 forward = cross(hair_head_right, hair_head_up);
		vec3 center = hair_head_origin + (hair_head_up * 0.080 + forward * 0.013) * hair_world_per_metre;
		vec3 offset = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - center) / hair_world_per_metre;
		face_point = vec3(dot(offset, hair_head_right), dot(offset, hair_head_up), dot(offset, forward));
	}
}

void fragment() {
	vec4 base = texture(base_texture, UV) * base_factor;
	ALBEDO = base.rgb;
	if (iris_highlight_overlay) {
		base.a *= 1.0 - iris_main_highlight_mask(UV);
		ALBEDO *= vec3(1.0, 0.97, 0.91);
	}
	if (surface_role == 2 || surface_role == 3) {
		face_normal = normalize(face_point * vec3(1.0, 0.46, 1.05) + vec3(0.0, 0.0, 0.025));
	}
	if (surface_role == 2) {
		// Follow the outside of the cheek and allow a narrower extension along the jaw.
		float jaw = 1.0 - smoothstep(-0.105, -0.068, face_point.y);
		float below_eye = 1.0 - smoothstep(-0.052, -0.028, face_point.y);
		float side = smoothstep(mix(0.40, 0.25, jaw), mix(0.73, 0.61, jaw), face_normal.x);
		float front = smoothstep(-0.22, 0.24, face_normal.z);
		ALBEDO *= mix(vec3(1.0), vec3(0.72, 0.62, 0.59), side * below_eye * front);
	}
	if (surface_role == 1 || surface_role == 2) {
		AO = 0.84;
		SSS_STRENGTH = surface_role == 2 ? 0.30 : 0.50;
		float fill_strength = surface_role == 2 ? 0.24 : 0.17;
		EMISSION = act_shadow_fill(ALBEDO, NORMAL, VIEW, SKIN_SHADOW_TINT, fill_strength);
	} else if (surface_role == 3) {
		EMISSION = act_shadow_fill(ALBEDO, NORMAL, VIEW, vec3(0.98, 0.89, 0.94), 0.10);
	} else if (surface_role == 4) {
		EMISSION = act_shadow_fill(ALBEDO, NORMAL, VIEW, ACT_HAIR_SHADOW_TINT, ACT_HAIR_SHADOW_STRENGTH);
	} else {
		EMISSION = act_shadow_fill(ALBEDO, NORMAL, VIEW, vec3(1.0), 0.055);
	}
	ALPHA = base.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	vec3 normal = normalize(NORMAL);
	float facing = dot(normal, LIGHT);
	bool face = surface_role == 2 || surface_role == 3;
	float rim = act_local_rim(normal, VIEW, LIGHT);
	if (!LIGHT_IS_DIRECTIONAL) {
		float diffuse = act_local_diffuse(facing) * (face ? 0.55 : 0.68);
		vec3 edge = rim * (face ? 0.04 : 0.27) * act_local_dye(ALBEDO, 0.45);
		DIFFUSE_LIGHT += (vec3(diffuse) + edge) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		float cast_visibility = ATTENUATION;
		float fringe_region = 0.0;
		if (surface_role == 2) {
			// Retain the fine sun-shadow shapes on the forehead and beneath the fringe.
			fringe_region = smoothstep(-0.045, -0.008, face_point.y);
			cast_visibility = mix(cast_visibility, smoothstep(0.655, 0.855, cast_visibility), fringe_region);
		}
		float visibility = cast_visibility;
		if (surface_role >= 1 && surface_role <= 3) {
			float shadow_fill = mix(0.36, 0.15, skin_cast_shadow_mix);
			shadow_fill *= 1.0 - 0.24 * fringe_region;
			visibility = mix(shadow_fill, 1.0, cast_visibility);
		}
		float response = surface_role == 1 ? mix(facing, 1.0, 0.23) : facing;
		float cheek = 0.0;
		float band_width = shade_width;
		float face_exposure = 1.0;
		if (face) {
			vec3 world_light = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
			vec3 forward = cross(hair_head_right, hair_head_up);
			vec3 direction = vec3(dot(world_light, hair_head_right), dot(world_light, hair_head_up), dot(world_light, forward));
			// The stylized shading follows the head. The light still controls exposure.
			face_exposure = mix(0.28, 1.0, smoothstep(-0.72, 0.14, direction.z));
			const vec3 face_key = vec3(-0.30, 0.16, 0.94);
			float side = smoothstep(0.37, 0.79, abs(direction.x)) * smoothstep(-0.29, 0.10, direction.z);
			// Match the ACT side-light terminator so the cheek accent falls on the shaded side.
			if (surface_role == 2) {
				band_width = mix(shade_width, 0.023, smoothstep(0.0, 0.58, side));
			}
			float side_response = 0.323 + 0.24 * direction.z + 9.2 * direction.x * face_point.x;
			response = mix(dot(face_normal, face_key), side_response, 0.92 * side);
			float vertical = face_point.y - cheek_height;
			float width = mix(0.0085, 0.015, smoothstep(-0.015, 0.010, vertical));
			float across = face_point.x * sign(direction.x) + cheek_offset + 0.10 * vertical;
			float patch = 1.0 - smoothstep(0.38, 1.0, length(vec2(across / width, vertical * 77.0)));
			float lower_falloff = mix(0.61, 1.0, smoothstep(-0.014, -0.003, vertical));
			cheek = patch * lower_falloff * side * mix(0.38, 1.0, smoothstep(0.04, 0.42, direction.y)) * cheek_strength;
		}
		float band = smoothstep(shade_center - band_width * 0.5, shade_center + band_width * 0.5, response);
		band = mix(band, 1.0, cheek);
		vec3 tint = vec3(1.0);
		if (surface_role == 1 || surface_role == 2) {
			float lit = band * cast_visibility;
			vec3 shadow = act_sun_palette(SKIN_SHADOW_TINT, 0.62);
			vec3 sun = act_sun_palette(vec3(1.0, 0.52, 0.72), 0.5 * lit);
			tint = mix(shadow, sun, lit);
		} else if (surface_role == 4) {
			tint = act_sun_palette(vec3(1.0, 0.61, 0.72), 0.54 * band * ATTENUATION);
		}
		float direct = mix(0.08, 0.72, band) * smoothstep(-0.16, 0.06, response);
		if (surface_role == 3) {
			direct = mix(0.22, 0.56, band) * smoothstep(-0.15, 0.10, response);
		}
		vec3 half_light = LIGHT + VIEW;
		half_light *= inversesqrt(max(dot(half_light, half_light), 0.0001));
		float glint = pow(max(dot(normal, half_light), 0.0), 24.0) * band * reflection_strength;
		if (iris_catchlight > 0.0) {
			vec3 reflected_direction = mat3(INV_VIEW_MATRIX) * half_light;
			vec2 angle = vec2(dot(reflected_direction, hair_head_right),
				-dot(reflected_direction, hair_head_up));
			vec2 shift = vec2(0.016, 0.022) + clamp(angle, vec2(-0.60), vec2(0.60)) * vec2(0.076, 0.055);
			vec2 source_uv = UV - shift;
			float shape = texture(iris_highlight_pattern, source_uv).a * iris_main_highlight_mask(source_uv);
			float catchlight = smoothstep(0.18, 0.92, shape);
			SPECULAR_LIGHT += catchlight * iris_catchlight * ATTENUATION * LIGHT_COLOR / PI;
		}
		vec3 edge_light = rim * (face ? 0.035 : 0.23) * act_local_dye(ALBEDO, 0.40);
		DIFFUSE_LIGHT += (direct * tint * visibility * face_exposure + (edge_light + vec3(glint)) * ATTENUATION) * LIGHT_COLOR / PI;
	}
}
