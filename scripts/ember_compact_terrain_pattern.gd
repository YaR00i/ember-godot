@tool
class_name EmberCompactTerrainPattern
extends Resource
## Shared 16x16 material artwork. Each pixel selects base, light or shadow.

const SIZE := 16
const ROLE_IDS := ["soil", "grass", "sand", "stone"]
const DETAIL_SCALE_RANGE := Vector2(0.25, 3.0)
const DETAIL_DENSITY_RANGE := Vector2(0.0, 2.0)

@export var role_id := ""
@export var base_color := Color.WHITE
@export var light_color := Color.WHITE
@export var shadow_color := Color.WHITE
@export var pixels := PackedByteArray()
## Optional full-colour project texture. Existing 16x16 artwork remains editable
## and supplies the fallback when no texture is selected.
@export var albedo_texture: Texture2D
## Shared plant-cover shape: daisy/buttercup/lilac/poppy/cornflower/wheat.
@export_storage var flower_shape := 0
## Optional geometry associated with a material recipe. Density 0 leaves only the material.
@export_storage var detail_height := 1.0
@export_storage var detail_width := 1.0
@export_storage var detail_density := 1.0
## Snow cover settings in real metres, independent of optical material relief.
@export_storage var cover_depth_m := 0.20
@export_storage var cover_grain_m := 0.018
## Optional authored height paired with the colour (e.g. paving joints).
## Null uses the existing height-from-paint derivation. Optical only.
@export var depth_texture: Texture2D
## Legacy PNGs keep their existing sampling/height. Painted colour-only variants
## can opt out of luminance relief without changing independent authored channels.
@export var albedo_relief_enabled := true
@export var albedo_periodic := false
## Optional side artwork. Empty keeps the original top artwork on every face.
@export var side_pixels := PackedByteArray()
## Optional independent three-level artwork. Empty retains legacy colour heights.
@export var relief_pixels := PackedByteArray()
@export var side_relief_pixels := PackedByteArray()
@export var roughness_pixels := PackedByteArray()
@export var side_roughness_pixels := PackedByteArray()
@export_range(0.125,16.0,0.025) var pattern_size_m := 4.0
@export_range(0.0,0.5,0.01) var roughness_variation := 0.0
## Surface finish is independent of the painted tones and the semantic role.
## Zero values preserve the original fully matte terrain appearance.
@export_range(0.0, 1.0, 0.01) var gloss := 0.0
@export_range(0.0, 1.0, 0.01) var sheen := 0.0
@export_range(0.0, 0.3, 0.01) var pixel_relief := 0.0
## Independent light detail, in metres; zero strength keeps authored legacy finish.
@export_range(0.0, 0.3, 0.01) var micro_relief := 0.0
@export_range(0.03, 1.0, 0.01) var micro_size_m := 0.09
@export_range(0.0, 0.5, 0.01) var micro_roughness := 0.0

## Light response belongs to this variant, separate from artwork colours.
## Relative linear tints may exceed one. Legacy materials remain opt-out.
@export var style_rim_custom := false
@export var style_rim_enabled := false
@export_range(0.0,1.0,0.01) var style_rim_strength := 0.7
## Frame width of the rim on solid hulls, millimetres; 0 = not limited (other surfaces ignore it).
@export_range(0.0,50.0,0.5) var style_rim_width_mm := 0.0
## Detailed look: optical depth (mm, total) derived from the painted colour itself; 0 = none.
## Softness is the blur radius of the soft base in texels, sharpness the share of the strongest
## painted edges that become steps (see EmberMaterialHeight). Used by solid objects' detailed look.
@export_range(0.0,30.0,0.5) var depth_mm := 0.0
@export_range(0.5,6.0,0.1) var depth_softness := 2.5
@export_range(0.0,1.0,0.01) var depth_sharpness := 0.1
## Detailed look: how far (mm, at most) the faces of a solid object may drift from the flat low-poly hull
## toward the shape of the voxel Source; 0 = flat faces. Edges, silhouette and the collider stay exact.
@export_range(0.0,60.0,0.5) var form_pull_mm := 0.0

## Optional optical layers for solid stones in the detailed look. Legacy materials stay opt-out.
@export var stone_edges_enabled := false
@export var stone_weathering_enabled := false
@export_range(0.0,80.0,0.5) var stone_edge_width_mm := 20.0
@export_range(0.0,1.0,0.01) var stone_edge_strength := 1.0
@export var stone_faces_enabled := false
@export_range(0.0,1.0,0.01) var stone_face_pattern_variation := 1.0
@export_range(0.0,1.0,0.01) var stone_face_tint_variation := 1.0

@export_group("Grass light response")
@export var grass_light_enabled := false
@export_range(0.52,0.85,0.01) var grass_light_low := 0.64
@export_range(0.0,1.0,0.01) var grass_light_tint_strength := 1.0
@export var grass_light_cool := Color(0.96,1.0,1.04)
@export var grass_light_warm := Color(1.075,1.0,0.94)
@export var grass_light_shadow_color := Color(0.62,0.90,1.02)
@export_range(0.0,0.15,0.005) var grass_light_shadow_fill := 0.07
@export_group("")

func suggested_grass_light_tones() -> Dictionary:
	# Relative to the authored base pigment. Explicit suggestion, not image
	# analysis and never automatically applied when base_color changes.
	return {"grass_light_cool":Color(0.96,1.0,1.04),"grass_light_warm":Color(1.075,1.0,0.94),"grass_light_shadow_color":Color(0.62,0.90,1.02)}


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not is_finite(cover_depth_m) or cover_depth_m < 0.01 or cover_depth_m > 0.60: errors.append("cover_depth_m outside 0.01..0.60")
	if not is_finite(cover_grain_m) or cover_grain_m < 0.005 or cover_grain_m > 0.06: errors.append("cover_grain_m outside 0.005..0.06")
	if flower_shape not in [0,1,2,3,4,5]: errors.append("unknown flower-cover shape")
	for field in ["detail_height", "detail_width"]:
		var scale: float = get(field)
		if not is_finite(scale) or scale < DETAIL_SCALE_RANGE.x or scale > DETAIL_SCALE_RANGE.y:
			errors.append(field + " outside 0.25..3")
	if not is_finite(detail_density) or detail_density < DETAIL_DENSITY_RANGE.x or detail_density > DETAIL_DENSITY_RANGE.y:
		errors.append("detail_density outside 0..2")
	if not is_finite(style_rim_strength) or style_rim_strength < 0.0 or style_rim_strength > 1.0: errors.append("style_rim_strength outside 0..1")
	if not is_finite(style_rim_width_mm) or style_rim_width_mm < 0.0 or style_rim_width_mm > 50.0: errors.append("style_rim_width_mm outside 0..50")
	if not is_finite(depth_mm) or depth_mm < 0.0 or depth_mm > 30.0: errors.append("depth_mm outside 0..30")
	if not is_finite(depth_softness) or depth_softness < 0.5 or depth_softness > 6.0: errors.append("depth_softness outside 0.5..6")
	if not is_finite(depth_sharpness) or depth_sharpness < 0.0 or depth_sharpness > 1.0: errors.append("depth_sharpness outside 0..1")
	if not is_finite(form_pull_mm) or form_pull_mm < 0.0 or form_pull_mm > 60.0: errors.append("form_pull_mm outside 0..60")
	if (stone_edges_enabled or stone_faces_enabled or stone_weathering_enabled) and role_id!="stone":errors.append("solid stone layers require stone role")
	for spec in [["stone_edge_width_mm",80.0],["stone_edge_strength",1.0],["stone_face_pattern_variation",1.0],["stone_face_tint_variation",1.0]]:
		var value:float=get(spec[0])
		if not is_finite(value) or value<0.0 or value>float(spec[1]):errors.append(str(spec[0])+" outside range")
	if albedo_texture != null and (albedo_texture.get_width()<=0 or albedo_texture.get_height()<=0 or albedo_texture.get_width()>4096 or albedo_texture.get_height()>4096):
		errors.append("terrain PNG texture must be within 1..4096 pixels per side")
	if depth_texture != null and (depth_texture.get_width() <= 0 or depth_texture.get_height() <= 0 or depth_texture.get_width() > 4096 or depth_texture.get_height() > 4096):
		errors.append("terrain depth texture must be within 1..4096 pixels per side")
	if role_id not in ROLE_IDS:
		errors.append("unknown compact terrain pattern role")
	if grass_light_enabled and role_id != "grass": errors.append("grass light response requires grass role")
	for spec in [["grass_light_low",0.52,0.85],["grass_light_tint_strength",0.0,1.0],["grass_light_shadow_fill",0.0,0.15]]:
		var value: float=get(spec[0])
		if not is_finite(value) or value < spec[1] or value > spec[2]:errors.append(str(spec[0])+" outside range")
	for field in ["grass_light_cool","grass_light_warm","grass_light_shadow_color"]:
		var tint: Color=get(field)
		if not Vector3(tint.r,tint.g,tint.b).is_finite() or not is_finite(tint.a) or not is_equal_approx(tint.a,1.0) or minf(tint.r,minf(tint.g,tint.b))<0.0 or maxf(tint.r,maxf(tint.g,tint.b))>2.0:
			errors.append(field+" must be an opaque relative tint within 0..2")
	if pixels.size() != SIZE * SIZE:
		errors.append("compact terrain pattern must contain 16x16 pixels")
	else:
		for value in pixels:
			if value > 2:
				errors.append("compact terrain pattern has an invalid tone index")
				break
	if not side_pixels.is_empty():
		if side_pixels.size() != SIZE * SIZE:
			errors.append("compact terrain side pattern must contain 16x16 pixels")
		else:
			for value in side_pixels:
				if value > 2:
					errors.append("compact terrain side pattern has an invalid tone index")
					break
	for field in ["relief_pixels","side_relief_pixels","roughness_pixels","side_roughness_pixels"]:
		var artwork: PackedByteArray = get(field)
		if not artwork.is_empty():
			if artwork.size()!=SIZE*SIZE: errors.append(field+" must contain 16x16 levels")
			else:
				for value in artwork:
					if value>2: errors.append(field+" has invalid level"); break
	for color in [base_color, light_color, shadow_color]:
		if not is_equal_approx(color.a, 1.0):
			errors.append("compact terrain pattern tones must be opaque")
			break
	if not is_finite(gloss) or gloss < 0.0 or gloss > 1.0:
		errors.append("compact terrain gloss must be within 0..1")
	if not is_finite(sheen) or sheen < 0.0 or sheen > 1.0:
		errors.append("compact terrain sheen must be within 0..1")
	if not is_finite(pixel_relief) or pixel_relief < 0.0 or pixel_relief > 0.3:
		errors.append("compact terrain pixel relief must be within 0..0.3")
	for spec in [["micro_relief",0.0,0.3],["micro_size_m",0.03,1.0],["micro_roughness",0.0,0.5],["pattern_size_m",0.125,16.0],["roughness_variation",0.0,0.5]]:
		var value: float = get(spec[0])
		if not is_finite(value) or value < spec[1] or value > spec[2]:
			errors.append("compact terrain " + str(spec[0]) + " outside range")
	return errors


func face_pixels(side := false) -> PackedByteArray:
	return side_pixels if side and not side_pixels.is_empty() else pixels


func to_image(side := false) -> Image:
	if not validation_errors().is_empty():
		return null
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var tones := [base_color, light_color, shadow_color]
	var artwork := face_pixels(side)
	for y in SIZE:
		for x in SIZE:
			image.set_pixel(x, y, tones[artwork[x + y * SIZE]])
	return image


func surface_pixels(channel: String, side := false) -> PackedByteArray:
	if channel=="color": return face_pixels(side)
	var top: PackedByteArray=relief_pixels if channel=="relief" else roughness_pixels
	var sides: PackedByteArray=side_relief_pixels if channel=="relief" else side_roughness_pixels
	if side and not sides.is_empty(): return sides
	if not top.is_empty(): return top
	if channel=="relief": return face_pixels(side)
	var neutral:=PackedByteArray(); neutral.resize(SIZE*SIZE); return neutral

func surface_image(channel: String, side := false) -> Image:
	if channel=="color": return to_image(side)
	if not validation_errors().is_empty(): return null
	var image:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	var artwork:=surface_pixels(channel,side)
	for y in SIZE:
		for x in SIZE:
			var level: float=[0.5,1.0,0.0][artwork[x+y*SIZE]]
			image.set_pixel(x,y,Color(level,level,level,1.0))
	return image
