shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://world_look/plant_motion.gdshaderinc"

uniform vec4 grass_tint : source_color = vec4(0.455, 0.59, 0.32, 1.0);
uniform float tuft_width : hint_range(0.25, 2.0, 0.01) = 1.0;
varying flat vec3 root_view;

void vertex() {
	VERTEX.xz *= tuft_width;
	VERTEX = ember_plant_bend(VERTEX, MODEL_MATRIX, clamp(VERTEX.y / 0.32, 0.0, 1.0));
	root_view = MODELVIEW_MATRIX[3].xyz;
}

void fragment() {
	ALBEDO = grass_tint.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	NORMAL = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	LIGHT_VERTEX = root_view;
}

#include "res://world_look/grass_lighting.gdshaderinc"
