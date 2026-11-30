shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

#include "res://shaders/ember_cloud_field.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float cloud_shadow_strength = 0.27;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	if (depth <= 0.0000001) {
		discard;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 point = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 point_m = (point.xyz / point.w - cloud_origin) / cloud_unit;
	float height = CLOUD_BASE_M - point_m.y;
	if (height <= 0.0) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = cloud_shadow_strength * cloud_daylight * cloud_sun_occlusion(point_m) * smoothstep(0.0, 12.0, height);
}
