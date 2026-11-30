shader_type spatial;
render_mode cull_front, specular_disabled, ambient_light_disabled;
#include "res://shaders/ember_act_palette.gdshaderinc"
uniform sampler2D base_texture : source_color, filter_linear_mipmap;
uniform vec3 outline_color : source_color = vec3(0.2,0.16,0.27);
uniform float outline_strength = 0.45;
uniform float outline_width = 0.35;
uniform float alpha_cutoff = 0.5;
uniform bool opaque_base = false;
uniform int surface_role = 0;
uniform float outline_world_width = 0.0;
uniform vec3 outline_tint = vec3(0.42, 0.40, 0.47);
uniform float outline_size_scale = 1.0;
uniform float outline_light_response = 1.0;
uniform vec3 outline_light_tint = vec3(1.0);
uniform vec4 base_factor = vec4(1.0);
uniform vec2 base_uv_scale = vec2(1.0);
uniform vec2 base_uv_offset = vec2(0.0);
varying vec3 outline_outward;

void vertex() {
	vec4 point = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	outline_outward = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	if (outline_world_width > 0.0) {
		point.xyz += outline_outward * outline_world_width * outline_size_scale;
	}
	vec4 clip = PROJECTION_MATRIX * point;
	if (outline_world_width <= 0.0) {
		clip.xy += outline_outward.xy * (0.6 + outline_width * 1.4) * outline_size_scale * 1.18 * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}
void fragment() {
	vec4 texel = texture(base_texture, UV * base_uv_scale + base_uv_offset);
	ALBEDO = mix(texel.rgb, outline_color, outline_strength);
	if (outline_world_width > 0.0) {
		if (IN_SHADOW_PASS) {
			discard;
		}
		texel *= base_factor;
		ALBEDO = texel.rgb * outline_tint;
		// Keep the material-coloured line visible in shade.
		EMISSION = ALBEDO * 0.46;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = (opaque_base ? 1.0 : texel.a) * step(0.001, outline_strength) * step(0.001, outline_size_scale);
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
}
void light() {
	float band = smoothstep(-0.10, 0.65, dot(normalize(NORMAL), LIGHT));
	vec3 response = vec3(1.0);
	if (outline_world_width > 0.0) {
		// The shell displays back faces. Light it using the original outward
		// normal and keep the response separate from the line's shade colour.
		float incidence = dot(normalize(outline_outward), LIGHT);
		band = smoothstep(0.0, 0.52, incidence);
		response = 1.15 * outline_light_response * outline_light_tint * act_local_dye(ALBEDO, 0.22);
	}
	vec3 tint = vec3(1.0);
	if (LIGHT_IS_DIRECTIONAL && surface_role == 4) {
		tint = act_sun_palette(vec3(1.0, 0.61, 0.72), 0.54 * band * ATTENUATION);
	} else if (LIGHT_IS_DIRECTIONAL && (surface_role == 1 || surface_role == 2)) {
		tint = act_sun_palette(vec3(1.0, 0.52, 0.72), 0.50 * band * ATTENUATION);
	}
	DIFFUSE_LIGHT += response * band * tint * ATTENUATION * LIGHT_COLOR / PI;
}
