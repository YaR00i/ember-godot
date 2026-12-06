#include "res://shaders/ember_cloud_field.gdshaderinc"

uniform vec4 cloud_highlight : source_color = vec4(1.0, 0.9885, 0.969, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.722, 0.786, 0.849, 1.0);
uniform vec3 cloud_highlight_grade = vec3(1.0);
uniform vec3 cloud_shade_grade = vec3(1.0);

// The sky and its reflection use the same cloud positions, tint and lighting.
vec4 ember_cloud_sample(vec3 eye_m, vec3 ray, int layers) {
	float horizon_fade = smoothstep(0.04, 0.19, ray.y);
	if (horizon_fade <= 0.0 || eye_m.y >= CLOUD_BASE_M || cloud_daylight <= 0.0) {
		return vec4(0.0);
	}
	vec2 slope = ray.xz / ray.y;
	vec2 center = eye_m.xz + slope * (CLOUD_BASE_M + CLOUD_DEPTH_M * 0.5 - eye_m.y);
	// Cap the grazing path so the samples stay close enough at the horizon.
	vec2 march = ray.xz * min(CLOUD_DEPTH_M / ray.y, 64.0);
	vec2 sun_shift = cloud_sun_direction.xz / max(cloud_sun_direction.y, 0.12) * 17.0;
	vec3 color = vec3(0.0);
	float opacity = 0.0;
	for (int layer = 0; layer < layers; layer++) {
		float height = (float(layer) + 0.5) / float(layers);
		vec2 point_m = center + march * (height - 0.5);
		float mass = cloud_coverage(point_m);
		float base = smoothstep(0.0, 0.26, height);
		float crown = 1.0 - smoothstep(0.34 + mass * 0.44, 1.0, height);
		float alpha = (1.0 - pow(1.0 - mass * base * crown * 0.43, 14.0 / float(layers)))
			* (1.0 - opacity);
		float sunward_mass = cloud_coverage(point_m + sun_shift * (1.2 - height));
		float light = clamp(0.34 + (mass - sunward_mass) * 0.29 + height * 0.45, 0.0, 1.0);
		vec3 shade = mix(cloud_shade.rgb * cloud_shade_grade, cloud_highlight.rgb * cloud_highlight_grade * 1.16, light);
		color += shade * alpha;
		opacity += alpha;
	}
	vec3 tint = mix(vec3(1.0), cloud_sun_tint, 0.22);
	return vec4(color / max(opacity, 0.001) * tint, opacity * horizon_fade * cloud_daylight);
}
