shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled;

#include "res://shaders/ember_cloud_field.gdshaderinc"

uniform vec4 cloud_highlight : source_color = vec4(1.0, 0.9885, 0.969, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.722, 0.786, 0.849, 1.0);
uniform vec3 cloud_highlight_grade = vec3(1.0);
uniform vec3 cloud_shade_grade = vec3(1.0);

varying vec2 sky_ndc;

void vertex() {
	sky_ndc = VERTEX.xy;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION = vec4(sky_ndc, -0.999999, 1.0);
#else
	POSITION = vec4(sky_ndc, 0.000001, 1.0);
#endif
}

void fragment() {
	vec4 ray_view = INV_PROJECTION_MATRIX * vec4(sky_ndc, 1.0, 1.0);
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		ray_view.z = -2.4 / PROJECTION_MATRIX[1][1];
	}
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * ray_view.xyz);
	vec3 eye_m = (CAMERA_POSITION_WORLD - cloud_origin) / cloud_unit;
	float horizon_fade = smoothstep(0.04, 0.19, ray.y);
	if (horizon_fade <= 0.0 || eye_m.y >= CLOUD_BASE_M || cloud_daylight <= 0.0) {
		discard;
	}
	vec2 slope = ray.xz / ray.y;
	vec2 center = eye_m.xz + slope * (CLOUD_BASE_M + CLOUD_DEPTH_M * 0.5 - eye_m.y);
	// Cap the grazing path so the samples stay close enough at the horizon.
	vec2 march = ray.xz * min(CLOUD_DEPTH_M / ray.y, 64.0);
	vec2 sun_shift = cloud_sun_direction.xz / max(cloud_sun_direction.y, 0.12) * 17.0;
	vec3 color = vec3(0.0);
	float opacity = 0.0;
	for (int layer = 0; layer < 14; layer++) {
		float height = (float(layer) + 0.5) / 14.0;
		vec2 point_m = center + march * (height - 0.5);
		float mass = cloud_coverage(point_m);
		float base = smoothstep(0.0, 0.26, height);
		float crown = 1.0 - smoothstep(0.34 + mass * 0.44, 1.0, height);
		float alpha = mass * base * crown * 0.43 * (1.0 - opacity);
		float sunward_mass = cloud_coverage(point_m + sun_shift * (1.2 - height));
		float light = clamp(0.34 + (mass - sunward_mass) * 0.29 + height * 0.45, 0.0, 1.0);
		vec3 shade = mix(cloud_shade.rgb * cloud_shade_grade, cloud_highlight.rgb * cloud_highlight_grade * 1.16, light);
		color += shade * alpha;
		opacity += alpha;
	}
	ALBEDO = color / max(opacity, 0.001) * mix(vec3(1.0), cloud_sun_tint, 0.22);
	ALPHA = opacity * horizon_fade * cloud_daylight;
}
