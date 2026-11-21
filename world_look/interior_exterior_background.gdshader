shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform sampler2D outdoors : filter_linear, repeat_disable;
uniform bool outdoors_is_srgb;

void vertex() {
	// Behind all interior geometry in the reverse-Z depth buffer.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION = vec4(VERTEX.xy, -0.999999, 1.0);
#else
	POSITION = vec4(VERTEX.xy, 0.0000001, 1.0);
#endif
}

void fragment() {
	vec3 color = texture(outdoors, SCREEN_UV).rgb;
	// An LDR viewport stores display colors, while spatial shading uses linear colors.
	if (outdoors_is_srgb && !OUTPUT_IS_SRGB) {
		color = mix(pow((color + 0.055) / 1.055, vec3(2.4)), color / 12.92, lessThanEqual(color, vec3(0.04045)));
	}
	ALBEDO = color;
	ALPHA = 1.0;
}
