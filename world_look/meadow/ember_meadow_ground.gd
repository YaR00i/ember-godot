@tool
extends RefCounted
## Add the island meadow underlay to the active native Terrain3D material.

const UNDERLAY_SLOT := &"ember_meadow_underlay_texture_id"
const LAYER_WEIGHT := "mat.total_weight += id_weight;"
const MATERIAL_INIT := "material(vec4(0.0), vec4(0.0), 0., 0., 0., 0.)"
const COVER_UV := "UV = v_vertex.xz * _vertex_density;"
const ALBEDO := "ALBEDO = mat.albedo_height.rgb * color_map.rgb;"

const UNIFORMS := """
#include "res://world_look/meadow/ember_meadow_pigment.gdshaderinc"
uniform float ember_meadow_patch_strength = 1.0;
uniform float ember_meadow_soil_strength = 0.0;
uniform int ember_meadow_moss_id = 0;
uniform int ember_meadow_soil_id = 3;
varying float ember_meadow_cover;
varying vec3 v_vertex;
"""

const MEADOW_ALBEDO := """
	float meadow_weight = mat.ember_meadow_layer.a * weight_inv;
	if (ember_meadow_soil_strength > 0.0 && meadow_weight > 0.0001 && ember_meadow_cover < 0.72) {
		float soil_scale = _texture_uv_scale_array[ember_meadow_soil_id];
		vec4 soil = textureGrad(_texture_array_albedo,
			vec3(v_vertex.xz * soil_scale, float(ember_meadow_soil_id)),
			base_ddx.xz * soil_scale, base_ddy.xz * soil_scale);
		float grain = meadow_pigment_noise(v_vertex.xz * 1.55 + vec2(7.4, 17.1));
		float edge = (soil.a - 0.5) * 0.22 + (grain - 0.5) * 0.25;
		float exposure = 1.0 - smoothstep(0.08, 0.62, ember_meadow_cover + edge);
		exposure *= mix(0.79, 1.0, grain);
		exposure *= ember_meadow_soil_strength;
		vec3 soil_rgb = soil.rgb * _texture_color_array[ember_meadow_soil_id].rgb;
		mat.albedo_height.rgb += exposure * (soil_rgb * meadow_weight - mat.ember_meadow_layer.rgb * weight_inv);
	}
	ALBEDO = mat.albedo_height.rgb * color_map.rgb;
"""


static func install(terrain: Terrain3D) -> bool:
	var native := terrain.material
	if native == null or native.shader_override_enabled or terrain.assets == null:
		return false
	for asset: Terrain3DTextureAsset in terrain.assets.get_texture_list():
		if asset == null or not asset.has_meta(UNDERLAY_SLOT): continue
		var soil_id := int(asset.get_meta(UNDERLAY_SLOT))
		if soil_id < 0 or soil_id >= terrain.assets.get_texture_list().size() or soil_id == asset.id:
			return false
		if terrain.assets.get_texture_asset(soil_id) == null:
			return false
		var code := RenderingServer.shader_get_code(native.get_shader_rid())
		if code.is_empty(): return false
		if not _supports(code):
			push_warning("Meadow underlay could not attach to this Terrain3D material.")
			return false
		var shader := Shader.new()
		shader.code = code.replace("varying vec3 v_vertex;", UNIFORMS) \
			.replace("float total_weight;", "float total_weight; vec4 ember_meadow_layer;") \
			.replace(MATERIAL_INIT, "material(vec4(0.0), vec4(0.0), 0., 0., 0., 0., vec4(0.0))") \
			.replace(COVER_UV, COVER_UV + "\n ember_meadow_cover = meadow_patch_density(v_vertex.xz, ember_meadow_patch_strength);") \
			.replace(LAYER_WEIGHT, LAYER_WEIGHT + "\n if (id == ember_meadow_moss_id) mat.ember_meadow_layer += vec4(alb.rgb, 1.0) * id_weight;") \
			.replace(ALBEDO, MEADOW_ALBEDO)
		native.shader_override = shader
		native.shader_override_enabled = true
		native.set_shader_param("ember_meadow_moss_id", asset.id)
		native.set_shader_param("ember_meadow_soil_id", soil_id)
		return true
	return false


static func _supports(code: String) -> bool:
	return code.count("varying vec3 v_vertex;") == 1 and code.count("float total_weight;") == 1 \
		and code.count(COVER_UV) == 1 and code.count(LAYER_WEIGHT) == 2 \
		and code.count(MATERIAL_INIT) == 1 and code.count(ALBEDO) == 1
