shader_type spatial;
render_mode specular_disabled;

uniform sampler2D top_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float top_uv_scale : hint_range(0.05, 3.0) = 0.25;
uniform float side_uv_scale : hint_range(0.05, 3.0) = 0.25;
uniform vec4 sides : source_color = vec4(1.0);
uniform vec4 top : source_color = vec4(1.0);
// Conversion for meshes authored at a different scale than their scene.
instance uniform float mesh_units_to_meters = 1.0;
varying vec3 projection_position;
varying vec3 projection_normal;

void vertex() {
	projection_position = VERTEX * mesh_units_to_meters;
	projection_normal = NORMAL;
}

void fragment() {
	vec3 surface_normal = normalize(projection_normal);
	vec3 weights = pow(abs(surface_normal), vec3(6.0));
	weights /= dot(weights, vec3(1.0));

	vec3 side_uv = projection_position * side_uv_scale;
	vec3 side_color = (
		texture(side_albedo, vec2(side_uv.z, -side_uv.y) - 0.5).rgb * weights.x
		+ texture(side_albedo, side_uv.xz - 0.5).rgb * weights.y
		+ texture(side_albedo, vec2(side_uv.x, -side_uv.y) - 0.5).rgb * weights.z
	) * sides.rgb;
	vec3 top_color = texture(top_albedo, projection_position.xz * top_uv_scale - 0.5).rgb * top.rgb;
	ALBEDO = mix(side_color, top_color, smoothstep(0.48, 0.78, surface_normal.y));
	ROUGHNESS = 1.0;
}

void light() {
	float amount = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float shade = 0.24 + 0.32 * smoothstep(0.25, 0.28, amount)
		+ 0.44 * smoothstep(0.60, 0.63, amount);
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * shade / PI);
}
