shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform uint outdoor_camera_layers;
uniform vec3 eye;
uniform float reach = 3.8;
uniform float darkness;
uniform int opening_count;
uniform vec4 centers[8]; // World center, half height.
uniform vec4 normals[8]; // Outward normal, reveal strength.
uniform vec4 sides[8]; // Horizontal axis, half width.

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	if (CAMERA_VISIBLE_LAYERS != outdoor_camera_layers) {
		discard;
	}
	float reveal = 0.0;
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	if (opening_count > 0 && depth > 0.000001) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
		vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		vec3 point = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
		for (int i = 0; i < opening_count; i++) {
			vec3 center = centers[i].xyz;
			vec3 to_point = point - center;
			float outside = dot(to_point, normals[i].xyz);
			float distance = length(to_point);
			if (outside <= 0.0 || distance >= reach) continue;
			vec3 to_eye = eye - center;
			float inside = dot(to_eye, normals[i].xyz);
			vec3 hit = mix(to_eye, to_point, -inside / (outside - inside));
			float edge = min(sides[i].w - abs(dot(hit, sides[i].xyz)), centers[i].w - abs(hit.y));
			float aperture = smoothstep(0.0, min(reach * 0.08, sides[i].w * 0.76), edge);
			float range_fade = 1.0 - smoothstep(reach * 0.39, reach, distance);
			reveal = max(reveal, aperture * range_fade * normals[i].w);
		}
	}
	ALBEDO = vec3(0.0);
	ALPHA = darkness * (1.0 - reveal * (1.0 - darkness));
}
