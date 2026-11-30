#include "res://shaders/ember_surface_optics.gdshaderinc"

uniform sampler2D paving_albedo : source_color, filter_linear, repeat_enable;
uniform sampler2D paving_depth : filter_linear_mipmap, repeat_enable;
uniform float paving_size_m = 0.9;
uniform bool smolder_soil = false;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float soil_size_m = 0.6;

vec2 ember_cover_plane(vec3 position, vec3 normal) {
	vec3 axis = abs(normal);
	if (axis.y >= max(axis.x, axis.z)) { return position.xz; }
	return axis.x > axis.z ? position.zy : position.xy;
}

vec3 ember_crystal_crust(vec2 position, float grazing, out vec3 glow) {
	vec3 strata = vec3(position, 0.27 + sin(position.x * 0.63) * 0.18);
	float tint = smoothstep(0.22, 0.78, ember_optics_cloud_noise(strata * 1.25));
	float inclusions = ember_optics_cloud_noise(strata * 2.6 + 19.0);
	float cracks = ember_optics_cracks(strata, 1.8, 0.022, 37.0);
	float seam = cracks * smoothstep(0.43, 0.71, inclusions);
	vec3 deep = mix(vec3(0.025, 0.010, 0.065), vec3(0.13, 0.045, 0.23), tint);
	vec3 clear = vec3(0.22, 0.14, 0.43);
	glow = mix(deep * 0.18, clear * 0.38, seam) * (0.71 + grazing * 0.45);
	return mix(deep, clear, seam * 0.48 + grazing * 0.15);
}

vec3 ember_smolder_earth(vec2 position_m, float time, out vec3 glow) {
	vec3 soil = texture(soil_albedo, position_m / soil_size_m).rgb;
	vec3 ground = vec3(position_m, 0.43);
	float ash = smoothstep(0.29, 0.76, ember_optics_cloud_noise(ground * 3.4));
	float dust = ember_optics_cloud_noise(ground * 17.0 + 7.0);
	vec3 charred = soil * vec3(0.55, 0.39, 0.29) * mix(0.64, 1.27, dust);
	vec3 ash_color = vec3(0.092, 0.077, 0.067) * (0.70 + dust * 0.52);
	vec3 color = mix(charred, ash_color, ash * 0.68);

	float pockets = smoothstep(0.47, 0.70, ember_optics_cloud_noise(ground * 5.0 + 29.0));
	float fissure = ember_optics_cracks(ground + vec3(dust * 0.06), 1.4, 0.020, 63.0);
	float seam = pow(fissure, 2.6) * pockets * pockets;
	vec2 grain = position_m * 8.5;
	vec2 cell = floor(grain);
	float seed = ember_optics_hash(vec3(cell, 17.2));
	vec2 center = vec2(seed, ember_optics_hash(vec3(cell, 37.1))) * 0.58 + 0.21;
	vec2 offset = fract(grain) - center;
	float distance = length(offset * vec2(0.83, 1.2));
	float edge = clamp(length(fwidth(grain)) * 0.55, 0.025, 0.10);
	float ember = (1.0 - smoothstep(0.052, 0.083 + edge, distance)) * smoothstep(0.78, 0.94, seed);
	float pulse = 0.76 + 0.24 * sin(time * 2.2 + seed * 31.0);
	glow = vec3(0.90, 0.10, 0.009) * (seam * 0.88 + ember * pulse * 1.45);
	return mix(color, vec3(0.10, 0.026, 0.014), min(1.0, seam + ember) * 0.56);
}

vec3 ember_smolder_crust(vec2 position_m, float time, out vec3 glow) {
	if (smolder_soil) {
		return ember_smolder_earth(position_m, time, glow);
	}
	vec2 uv = position_m / paving_size_m;
	vec3 paving = texture(paving_albedo, uv).rgb;
	float height = texture(paving_depth, uv).r;
	float stone = dot(paving, vec3(0.2126, 0.7152, 0.0722));
	float bevel = smoothstep(0.21, 0.63, height);
	float joint = 1.0 - smoothstep(0.21, 0.41, height);
	float core = 1.0 - smoothstep(0.15, 0.28, height);
	float ash = ember_optics_cloud_noise(vec3(position_m * 22.0, 3.1));
	float heat = ember_optics_cloud_noise(vec3(position_m * 7.6, 8.3));
	float pulse = 0.86 + sin(time * 2.0 + heat * 13.0) * 0.14;
	vec3 charcoal = mix(vec3(0.009, 0.007, 0.009), vec3(0.074, 0.057, 0.052),
		smoothstep(0.15, 0.43, stone) * 0.65 + ash * 0.25);
	charcoal *= mix(0.54, 1.0, bevel);
	vec3 ember = mix(vec3(0.57, 0.030, 0.002), vec3(1.0, 0.28, 0.012), core * heat);
	glow = ember * joint * (0.30 + heat * 1.42) * pulse;
	return mix(charcoal, ember, joint * 0.29);
}
