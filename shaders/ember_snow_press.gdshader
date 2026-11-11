shader_type texture_blit;
render_mode blend_disabled;
uniform sampler2D state : hint_blit_source0;
uniform sampler2D footprint : hint_blit_source1;
void blit() {
	vec4 old = texelFetch(state, ivec2(FRAGCOORD.xy), 0);
	vec4 press = texture(footprint, UV) * MODULATE;
	COLOR0 = vec4(max(old.rg, press.rg), 0.0, 1.0);
}
