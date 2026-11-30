shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D outdoors : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float blur_level = 0.0;

void fragment() {
	COLOR = vec4(textureLod(outdoors, SCREEN_UV, blur_level).rgb, 1.0);
}
