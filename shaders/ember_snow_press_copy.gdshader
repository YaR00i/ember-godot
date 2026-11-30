shader_type texture_blit;
render_mode blend_disabled;
uniform sampler2D state : hint_blit_source0;
void blit() {
	COLOR0 = texelFetch(state, ivec2(FRAGCOORD.xy), 0);
}
