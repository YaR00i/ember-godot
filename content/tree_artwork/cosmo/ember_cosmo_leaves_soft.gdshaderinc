// Cosmo crowns share the vegetation light curve. The atlas supplies both coverage
// and tonal variation while each species owns its summer palette.
global uniform float ember_tree_foliage_detail;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, alpha_to_coverage, world_vertex_coords;

uniform bool ember_leaf_atlas = true;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 leaf_deep_color : source_color = vec3(0.319, 0.460, 0.184);
uniform vec3 backlight : source_color = vec3(0.39, 0.46, 0.23);
uniform vec3 leaf_base_tone : source_color = vec3(0.446, 0.598, 0.238);
uniform float alpha_scissor_threshold : hint_range(0.3, 0.8, 0.01) = 0.50;
uniform vec3 leaf_shadow_tint : source_color = vec3(0.56, 0.72, 0.58);
uniform float leaf_shadow_fill : hint_range(0.0, 0.5) = 0.16;
uniform float leaf_shadow_strength : hint_range(0.0, 1.0) = 0.44;
uniform float leaf_direct_shadow_strength : hint_range(0.0, 1.0) = 0.23;
uniform float leaf_light_bands : hint_range(0.0, 1.0) = 0.36;
uniform float leaf_sun_gain : hint_range(0.0, 1.0) = 0.40;
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.30);
uniform float wind_strength : hint_range(0.0, 0.25, 0.005) = 0.075;
uniform float wind_speed : hint_range(0.0, 3.0, 0.05) = 1.0;

void vertex() {
	float card_v = ember_leaf_atlas ? clamp((fract(UV.y * 2.0) - 0.008) / 0.984, 0.0, 1.0) : UV.y;
	float tip = 1.0 - card_v;
	float phase = TIME * wind_speed + dot(VERTEX, vec3(0.62, 0.30, 0.42));
	float sway = sin(phase) * 0.82 + sin(phase * 2.18) * 0.18;
	VERTEX += wind_direction * (tip * tip * sway * wind_strength);
}

void fragment() {
	vec4 leaf = texture(albedo_texture, UV, 0.28);
	float tone = smoothstep(0.015, 0.55, dot(leaf.rgb, vec3(0.2126, 0.7152, 0.0722)));
	vec3 palette = mix(leaf_deep_color, albedo.rgb, tone);
	vec3 painted = mix(albedo.rgb, leaf.rgb * vec3(1.04, 0.98, 0.82), 0.75);
	vec3 textured = mix(painted, palette, 0.62);
	ALBEDO = mix(leaf_base_tone, textured, ember_tree_foliage_detail);
	ALPHA = leaf.a * albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	ALPHA_ANTIALIASING_EDGE = alpha_scissor_threshold - 0.12;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_texture, 0));
	// Godot flips the back normal of a two-sided card. Recover the shared crown normal.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	BACKLIGHT = backlight * 0.88;
	AO = mix(COLOR.r, 1.0, 0.72);
	ROUGHNESS = 0.87;
	SPECULAR = 0.0;
}

void light() {
	float visibility = LIGHT_IS_DIRECTIONAL ? mix(1.0, ATTENUATION, leaf_shadow_strength) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	vec3 sun = vec3(1.13, 1.0, 0.88) * leaf_sun_gain;
	vec3 shade = ember_vegetation_soft_shade(facing, visibility, leaf_light_bands,
		leaf_shadow_tint * leaf_shadow_fill, sun);
	float receive = LIGHT_IS_DIRECTIONAL ? mix(1.0, ATTENUATION, leaf_direct_shadow_strength) : 1.0;
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * shade * receive / PI);
}
