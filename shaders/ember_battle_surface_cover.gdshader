shader_type spatial;
#ifdef EMBER_SNOW_DEPTH
render_mode depth_prepass_alpha, cull_back;
#else
render_mode depth_draw_never, cull_disabled;
#endif

#include "res://shaders/ember_crystal_cover.gdshaderinc"
#include "res://shaders/ember_snow_cover.gdshaderinc"

#ifdef EMBER_SNOW_DEPTH
uniform sampler2D coverage_map : filter_linear_mipmap, repeat_disable;
#else
uniform sampler2D coverage_map : source_color, filter_linear_mipmap, repeat_disable;
#endif
uniform bool frozen = true;
uniform bool preview = false;
uniform bool fire = false;
uniform vec3 liquid_tint = vec3(1.0);
uniform bool crystal = false;
uniform bool smolder = false;
uniform bool snow = false;
uniform vec2 snow_patch_extent = vec2(16.0);
uniform sampler2D snow_pressure : filter_linear, repeat_disable;
uniform bool snow_pressure_enabled = false;
uniform sampler2D snow_floor : filter_linear, repeat_disable;
uniform bool snow_grid_mesh = false;
uniform vec2 snow_grid_center;
uniform float snow_grid_span = 72.0;
uniform float pattern_unit = 16.0;
uniform vec4 suppression = vec4(0.0);
varying vec3 cover_world_position;

float snow_height(vec2 uv) {
	float amount = textureLod(coverage_map, uv, 0.0).r;
	float mass = ember_snow_mass(amount);
	vec2 pressure = snow_pressure_enabled ? textureLod(snow_pressure, uv, 0.0).rg : vec2(0.0);
	return mass * snow_unit * snow_depth_m * (1.0 - pressure.r * 0.96 + pressure.g * 0.18 * (1.0-pressure.r));
}

float snow_base(vec2 uv) {
	return snow_grid_mesh ? textureLod(snow_floor, uv, 0.0).r : 0.0;
}

void vertex() {
	if (snow) {
		if (snow_grid_mesh) {
			VERTEX.xz += snow_grid_center;
			UV = (VERTEX.xz - snow_grid_center) / snow_grid_span + vec2(0.5);
			VERTEX.y = snow_base(UV);
		}
		VERTEX.y += snow_height(UV) / max(length(MODEL_MATRIX[1].xyz), 0.0001);
		vec2 step_uv = 1.0 / vec2(textureSize(coverage_map, 0));
		float dx = snow_height(UV+vec2(step_uv.x,0)) - snow_height(UV-vec2(step_uv.x,0));
		float dz = snow_height(UV+vec2(0,step_uv.y)) - snow_height(UV-vec2(0,step_uv.y));
		if (snow_grid_mesh) {
			dx += snow_base(UV+vec2(step_uv.x,0))-snow_base(UV-vec2(step_uv.x,0));
			dz += snow_base(UV+vec2(0,step_uv.y))-snow_base(UV-vec2(0,step_uv.y));
		}
		vec2 slope = vec2(dx,dz) / (2.0 * step_uv * snow_patch_extent);
		NORMAL = normalize(NORMAL + vec3(-slope.x,0,-slope.y));
	}
	cover_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 patch = texture(coverage_map, UV);
	if (patch.a < 0.004) { discard; }
	ALBEDO = patch.rgb;
	if (fire) {
		vec2 position = cover_world_position.xz;
		if (all(greaterThanEqual(position, suppression.xy)) && all(lessThan(position, suppression.zw))) { discard; }
		float rhythm = sin(position.x * 0.89 + position.y * 1.38 - TIME * 4.0);
		float surge = sin(position.x * 1.43 - position.y * 0.72 + rhythm * 1.15 - TIME * 5.1);
		float ember = smoothstep(0.15, 0.71, patch.r + surge * 0.15);
		EMISSION = patch.rgb * (0.26 + ember * (1.02 + surge * 0.55));
		ROUGHNESS = 0.8;
		ALPHA = patch.a * (preview ? 0.65 : 0.94);
	} else if (crystal) {
		float grazing = 1.0 - abs(dot(normalize(NORMAL), VIEW));
		vec3 glow;
		ALBEDO = ember_crystal_crust(cover_world_position.xz * (3.2 / pattern_unit), grazing, glow);
		EMISSION = glow;
		ROUGHNESS = 0.24;
		SPECULAR = 0.75;
		ALPHA = patch.a * (preview ? 0.64 : 0.79);
	} else if (smolder) {
		vec3 glow;
		ALBEDO = ember_smolder_crust(cover_world_position.xz / pattern_unit, TIME, glow);
		EMISSION = glow;
		ROUGHNESS = 0.96;
		ALPHA = patch.a * 0.88;
	} else if (snow) {
		if (snow_grid_mesh && texture(snow_floor, UV).g < 0.5) { discard; }
		float pressure = snow_pressure_enabled ? texture(snow_pressure,UV).r : 0.0;
		ALBEDO = ember_snow_colour(cover_world_position);
		ALBEDO *= 1.0 - pressure * 0.34;
		ROUGHNESS = mix(0.87,0.62,pressure);
		SPECULAR = 0.22;
		ALPHA = patch.a * ember_snow_powder(patch.r,cover_world_position,vec3(0.0,1.0,0.0)) * mix(1.0-pressure,1.0,smoothstep(0.25,0.68,patch.r)) * (preview ? 0.7 : 1.0);
	} else if (frozen) {
		ROUGHNESS = mix(0.12, 0.59, smoothstep(0.62, 0.96, patch.b));
		SPECULAR = 0.65;
		ALPHA = patch.a * (preview ? 0.71 : 0.97);
	} else {
		ALBEDO *= liquid_tint;
		float pool = smoothstep(0.055, 0.16, patch.b);
		float grazing = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.6);
		ROUGHNESS = mix(0.32, 0.055, pool);
		SPECULAR = 0.82;
		EMISSION = vec3(0.20, 0.23, 0.25) * liquid_tint * pool * (0.31 + grazing * 0.64);
		ALPHA = patch.a * mix(0.51, 0.77, pool);
	}
}
