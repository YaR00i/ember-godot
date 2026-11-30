shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2DArray cloud_frames : filter_linear_mipmap, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform float phase : hint_range(0.0, 1.0) = 0.0;
varying float high_angle;
varying float contact_fade_distance;

void vertex() {
	vec3 view_right = INV_VIEW_MATRIX[0].xyz;
	vec3 view_up = INV_VIEW_MATRIX[1].xyz;
	vec2 footprint = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
	float cell_size = length(MODEL_MATRIX[1].xyz);
	float growth = mix(0.62, 1.25, smoothstep(0.0, 0.72, phase));
	// Leave room for both the irregular transparent rim and the overlap at cell seams.
	float width = max(dot(abs(view_right.xz), footprint), cell_size) * 1.86;
	float height = (dot(abs(view_up.xz), footprint) + cell_size * 0.72) * 1.50;
	high_angle = smoothstep(0.39, 0.82, abs(INV_VIEW_MATRIX[2].y));
	contact_fade_distance = cell_size * 0.27;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(view_right * width * growth, 0.0),
		vec4(view_up * height * growth, 0.0),
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float frame = phase * 6.0;
	float first = floor(frame);
	float next = min(first + 1.0, 6.0);
	vec4 low = mix(texture(cloud_frames, vec3(UV, first)),
		texture(cloud_frames, vec3(UV, next)), fract(frame));
	vec4 high = mix(texture(cloud_frames, vec3(UV, first + 7.0)),
		texture(cloud_frames, vec3(UV, next + 7.0)), fract(frame));
	vec4 cloud = mix(low, high, high_angle);
	float opacity = smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.32, 1.0, phase));
	// Frames store premultiplied sRGB to keep interpolation from darkening the rim.
	vec3 srgb = cloud.rgb / max(cloud.a, 0.004);
	ALBEDO = pow(srgb, vec3(2.2)) * 1.14;
	float depth = texture(scene_depth, SCREEN_UV).r;
	vec4 surface_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float surface_z = surface_view.z / surface_view.w;
	float contact = smoothstep(0.0, contact_fade_distance, VERTEX.z - surface_z);
	ALPHA = min(cloud.a * 1.10, 0.98) * opacity * contact;
}
