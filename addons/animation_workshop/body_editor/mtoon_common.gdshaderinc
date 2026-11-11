// Shared code of mtoon_lite.gdshader (skin, face) and mtoon_cloth.gdshader (wardrobe parts). Toon skin in the spirit of VRoid's MToon 1.0: lit colour (texture x lit_color) or shade colour (lit x shade_factor),
// switched by N.L + shading_shift with softness shading_toony (1 = hard edge).
// Skin details as in the editor (body_editor_lab/scripts/skin_material.py): detail_tex R = joint blush, G = creases,
// B = nails (0.5 = nail edge); warm = peach shade and a reddish band on the light / shade border.
uniform sampler2D base_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 lit_color : source_color = vec4(1.0);
uniform vec3 shade_factor = vec3(0.98, 0.83, 0.83);
uniform float shading_shift = -0.13;
uniform float shading_toony = 0.64;
uniform sampler2D detail_tex : hint_default_black, filter_linear_mipmap;
uniform float joints = 0.0;
uniform float creases = 0.0;
uniform float nails = 0.0;
uniform float warm = 0.0;
uniform vec4 nail_color : source_color = vec4(1.0, 0.87, 0.86, 1.0);
uniform vec3 blush_mul = vec3(1.0, 0.62, 0.60);
uniform vec3 crease_mul = vec3(0.74, 0.55, 0.54);
uniform vec3 nail_rim_mul = vec3(0.85, 0.66, 0.66);
uniform vec3 warm_shade = vec3(1.0, 0.86, 0.80);
uniform vec3 warm_band = vec3(1.0, 0.80, 0.74);
// face makeup (face_makeup.py): layers R blush, G eye shadow, B lips (multiplied); layers2 R freckles (multiplied), G hair roots (painted)
uniform sampler2D layers_tex : hint_default_black, filter_linear_mipmap;
uniform sampler2D layers2_tex : hint_default_black, filter_linear_mipmap;
uniform float mk_blush = 0.0;
uniform float mk_shadow = 0.0;
uniform float mk_lips = 0.0;
uniform float mk_freckles = 0.0;
uniform float mk_roots = 0.0;
uniform vec4 mk_blush_color : source_color = vec4(1.0, 0.55, 0.58, 1.0);
uniform vec4 mk_shadow_color : source_color = vec4(0.80, 0.55, 0.62, 1.0);
uniform vec4 mk_lips_color : source_color = vec4(0.95, 0.42, 0.50, 1.0);
uniform vec4 mk_freckles_color : source_color = vec4(0.72, 0.48, 0.38, 1.0);
uniform vec4 mk_roots_color : source_color = vec4(0.85, 0.62, 0.35, 1.0);
// moving the layers (character.gd fills these from rig skin.makeup.layout and the sliders; Godot UV, V already flipped):
// sample at c + (uv - c - offset) / size, c = centre of this side (u > u_mid = the "_l" centre), offset.x mirrored by out_sign
uniform float u_mid = 0.5;
uniform vec2 blush_c_l = vec2(0.0); uniform vec2 blush_c_r = vec2(0.0); uniform vec2 blush_off = vec2(0.0);
uniform float blush_size = 1.0; uniform float blush_edge = 0.0; uniform float out_sign_l = 1.0;
uniform vec2 shadow_c_l = vec2(0.0); uniform vec2 shadow_c_r = vec2(0.0); uniform float shadow_off_v = 0.0; uniform float shadow_size = 1.0;
uniform vec2 freckles_c = vec2(0.0); uniform float freckles_off_v = 0.0; uniform float freckles_size = 1.0; uniform float freckles_edge = 0.0;
vec2 moved(vec2 uv, vec2 cl, vec2 cr, vec2 off, vec2 size) {
	bool left = uv.x > u_mid;
	vec2 c = left ? cl : cr;
	float sgn = left ? out_sign_l : -out_sign_l;
	return c + (uv - c - vec2(off.x * sgn, off.y)) / size;
}
float edged(float m, float e) { return mix(m, smoothstep(0.3, 0.7, m), e); }
// skin under the worn clothes (bake: SkinBaked COLOR_0.r = 1): not drawn, so it cannot poke through tight cloth in poses
uniform bool cover_on = false;
// garment textures with see-through parts (sheer knit, lace: alpha of base_tex): dithered, like the editor's material
uniform bool alpha_dither = false;
void fragment() {
	if (cover_on && COLOR.r > 0.99) { discard; }
	if (alpha_dither && texture(base_tex, UV).a < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) { discard; }
	vec3 c = (texture(base_tex, UV) * lit_color).rgb;
	vec3 d = texture(detail_tex, UV).rgb;
	c *= mix(vec3(1.0), blush_mul, d.r * joints);
	c *= mix(vec3(1.0), crease_mul, d.g * creases);
	float inside = smoothstep(0.42, 0.58, d.b);
	c = mix(c, nail_color.rgb, inside * nails);
	c *= mix(vec3(1.0), nail_rim_mul, inside * (1.0 - smoothstep(0.6, 0.8, d.b)) * nails);
	vec3 l1 = texture(layers_tex, UV).rgb;
	vec3 l2 = texture(layers2_tex, UV).rgb;
	float m_blush = edged(texture(layers_tex, moved(UV, blush_c_l, blush_c_r, blush_off, vec2(blush_size))).r, blush_edge);
	float m_shadow = texture(layers_tex, moved(UV, shadow_c_l, shadow_c_r, vec2(0.0, shadow_off_v), vec2(1.0, shadow_size))).g;
	float m_freckles = edged(texture(layers2_tex, moved(UV, freckles_c, freckles_c, vec2(0.0, freckles_off_v), vec2(freckles_size))).r, freckles_edge);
	c *= mix(vec3(1.0), mk_blush_color.rgb, m_blush * mk_blush);
	c *= mix(vec3(1.0), mk_shadow_color.rgb, m_shadow * mk_shadow);
	c *= mix(vec3(1.0), mk_lips_color.rgb, l1.b * mk_lips);
	c *= mix(vec3(1.0), mk_freckles_color.rgb, m_freckles * mk_freckles);
	c = mix(c, mk_roots_color.rgb, l2.g * mk_roots);
	ALBEDO = c;
}
void light() {
	float s = dot(NORMAL, LIGHT) + shading_shift;
	float lo = -1.0 + shading_toony, hi = 1.0 - shading_toony;
	s = clamp((s - lo) / max(hi - lo, 1e-4), 0.0, 1.0) * ATTENUATION;
	vec3 shade = shade_factor * mix(vec3(1.0), warm_shade, warm);
	vec3 band = mix(vec3(1.0), warm_band, 4.0 * s * (1.0 - s) * warm);
	DIFFUSE_LIGHT += mix(shade, vec3(1.0), s) * band * LIGHT_COLOR / PI;
}
