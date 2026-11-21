shader_type fog;

#include "res://shaders/ember_cloud_field.gdshaderinc"

uniform float shaft_strength = 1.0;
uniform float shaft_density = 0.0015;
uniform vec4 fog_tint : source_color = vec4(1.0);

void fog() {
	vec3 point_m = (WORLD_POSITION - cloud_origin) / cloud_unit;
	float height = CLOUD_BASE_M - point_m.y;
	float gap = 1.0 - cloud_sun_occlusion(point_m);
	float below_cloud = smoothstep(-6.0, 17.0, height);
	DENSITY = shaft_density * gap * below_cloud * cloud_daylight;
	ALBEDO = vec3(0.0);
	EMISSION = cloud_sun_tint * fog_tint.rgb * shaft_strength;
}
