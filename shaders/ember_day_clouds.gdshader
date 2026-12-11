shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled;

#include "res://shaders/ember_cloud_lighting.gdshaderinc"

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
	vec4 clouds = ember_cloud_sample(eye_m, ray, 14);
	if (clouds.a <= 0.0) discard;
	ALBEDO = clouds.rgb;
	ALPHA = clouds.a;
}
