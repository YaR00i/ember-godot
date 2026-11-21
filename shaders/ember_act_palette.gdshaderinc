const vec3 ACT_HAIR_SHADOW_TINT = vec3(0.96, 0.91, 1.0);
const float ACT_HAIR_SHADOW_STRENGTH = 0.13;

vec3 act_sun_palette(vec3 tint, float influence) {
	float luminance = max(dot(tint, vec3(0.2126, 0.7152, 0.0722)), 0.22);
	return mix(vec3(1.0), tint / luminance, clamp(influence, 0.0, 1.0));
}

float act_local_diffuse(float facing) {
	// A soft entrance at the terminator followed by diffuse relief within the lit area.
	return smoothstep(-0.12, 0.30, facing) * mix(0.44, 1.0, max(facing, 0.0));
}

vec3 act_shadow_fill(vec3 albedo, vec3 normal, vec3 view, vec3 tint, float strength) {
	// Retain the colour of the material between lights, with less fill at grazing angles.
	float facing = dot(normalize(normal), view);
	float volume = mix(0.50, 1.0, smoothstep(0.02, 0.88, facing));
	return albedo * tint * (strength * volume);
}

vec3 act_local_dye(vec3 albedo, float hue_weight) {
	// Retain the lamp hue while keeping some of the material colour.
	return mix(vec3(1.0), 1.0 / max(albedo, vec3(0.12)), hue_weight);
}

float act_local_rim(vec3 normal, vec3 view, vec3 light) {
	float grazing = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	float edge = smoothstep(0.52, 0.91, grazing);
	float side_light = smoothstep(0.02, 0.54, dot(normal, light));
	float back_or_side = 1.0 - smoothstep(0.26, 0.78, dot(view, light));
	return edge * side_light * back_or_side;
}
