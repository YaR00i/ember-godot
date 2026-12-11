shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 water_tint : source_color = vec3(0.35, 0.57, 0.61);
uniform float camera_water_depth = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float z = max(texture(scene_depth, SCREEN_UV).r, 0.00001);
	vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * point.xyz);
	float distance_in_water = min(length(point.xyz / point.w), 45.0);
	if (ray.y > 0.01) distance_in_water = min(distance_in_water, camera_water_depth / ray.y);
	float strength = smoothstep(0.015, 0.20, camera_water_depth);
	vec2 ripple = vec2(sin(SCREEN_UV.y * 43.0 + TIME * 1.75), cos(SCREEN_UV.x * 32.0 - TIME * 1.25));
	vec2 refracted_uv = clamp(SCREEN_UV + ripple * 0.0026 * strength, vec2(0.001), vec2(0.999));
	vec3 view = texture(scene_color, refracted_uv).rgb;
	vec3 transmission = exp(-vec3(0.29, 0.15, 0.09) * distance_in_water);
	ALBEDO = mix(view, water_tint, (1.0 - transmission) * strength);
	ALPHA = 1.0;
}
