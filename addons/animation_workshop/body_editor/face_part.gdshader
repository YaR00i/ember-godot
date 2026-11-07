// VRoid eye / brow / lash parts with the editor's recolour and density (body_editor_lab/scripts/skin_material.py face_part_materials):
// colour = mix(texture, target * luminance / avg_luminance, recolor); iris target by height in the iris (UV2.y) and side (UV2.x,
// heterochromia); alpha * alpha_mul. Unshaded and alpha-blended like the VRoid originals. Only used when a value differs from VRoid.
shader_type spatial;
render_mode unshaded, blend_mix, cull_back;
uniform sampler2D base_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform float recolor = 0.0;
uniform float avg_luminance = 0.5;
uniform bool iris_gradient = false;
uniform float hetero = 0.0;
uniform vec4 color_top : source_color = vec4(1.0);
uniform vec4 color_bottom : source_color = vec4(1.0);
uniform vec4 color2_top : source_color = vec4(1.0);
uniform vec4 color2_bottom : source_color = vec4(1.0);
uniform float alpha_mul = 1.0;
void fragment() {
	vec4 t = texture(base_tex, UV);
	float lum = dot(t.rgb, vec3(0.2126, 0.7152, 0.0722)) / max(avg_luminance, 1e-4);
	vec3 target = color_top.rgb;
	if (iris_gradient) {
		float side = UV2.x * hetero;
		// glTF flips V: Blender's "height in the iris" v arrives as 1 - v
		target = mix(mix(color_bottom.rgb, color2_bottom.rgb, side), mix(color_top.rgb, color2_top.rgb, side), 1.0 - UV2.y);
	}
	ALBEDO = mix(t.rgb, target * lum, recolor);
	ALPHA = min(t.a * alpha_mul, 1.0);
}
