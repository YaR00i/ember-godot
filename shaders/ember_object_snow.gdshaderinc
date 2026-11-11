#include "res://shaders/ember_snow_cover.gdshaderinc"
uniform bool surface_snow_enabled = false;
uniform sampler3D surface_snow_mask : filter_linear, repeat_disable;
uniform vec3 surface_snow_origin;
uniform vec3 surface_snow_extent = vec3(1.0);

void ember_object_snow(vec3 local_position, vec3 world_position, vec3 world_normal,
		inout vec3 albedo, inout float roughness, inout float specular) {
	if (!surface_snow_enabled) { return; }
	vec3 uv = (local_position - surface_snow_origin) / surface_snow_extent;
	float mask = texture(surface_snow_mask, uv).r;
	float cover = ember_snow_coverage(mask, world_normal, world_position);
	albedo = mix(albedo, ember_snow_colour(world_position), cover);
	roughness = mix(roughness, 0.87, cover);
	specular = mix(specular, 0.22, cover);
}
