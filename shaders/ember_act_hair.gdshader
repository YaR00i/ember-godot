shader_type spatial;
render_mode specular_disabled, cull_back;

#include "res://shaders/ember_act_palette.gdshaderinc"

// The importer specializes culling and alpha for each original material.
#define ACT_ALPHA_MODE 0
uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D paint_texture : source_color, hint_default_black, filter_linear_mipmap_anisotropic;
uniform vec4 base_factor : source_color = vec4(1.0);
uniform vec3 paint_factor : source_color = vec3(0.0);
uniform vec2 base_uv_scale = vec2(1.0);
uniform vec2 base_uv_offset = vec2(0.0);
uniform float alpha_threshold = 0.5;
uniform bool paint_multiply = false;
uniform bool paint_has_texture = false;
uniform float paint_strength = 0.0;

uniform vec3 color : source_color = vec3(1.0, 0.96, 0.84);
uniform vec3 lower_color : source_color = vec3(1.0, 0.97, 0.87);
uniform vec3 dark_color : source_color = vec3(0.72, 0.49, 0.27);
uniform float center_mm = 48.0;
uniform float min_mm = 15.0;
uniform float max_mm = 88.0;
uniform float move_mm = 38.0;
uniform float width_front_mm = 5.0;
uniform float width_rear_mm = 9.0;
uniform float strength = 0.52;
uniform float lower_strength = 0.42;
uniform float lower_start_mm = -39.0;
uniform float lower_width = 0.028;
uniform float braid_width = 0.095;
uniform float gap = 0.185;
uniform float tip_length = 1.0;
uniform float tip_width = 0.23;
uniform float tip_up = 0.53;
uniform float tip_down = 0.53;
uniform float taper_pct = 45.0;
uniform float tip_variation_pct = 35.0;
uniform bool tilt_enabled = true;
uniform float tilt_pct = 70.0;
uniform bool dark_enabled = false;
uniform float dark_thickness = 0.9;
uniform float dark_shift_up = 0.5;
uniform float dark_shift_down = 0.5;
uniform float local_band_strength : hint_range(0.0, 1.0) = 1.0;
uniform float strand_glint_strength : hint_range(0.0, 1.0) = 1.0;
uniform float fringe_relief : hint_range(0.0, 1.0) = 0.0;

// The active sun or moon picks the palette. Each real light places its own reflection.
instance uniform vec4 hair_key_light : instance_index(4) = vec4(0.0);
instance uniform vec3 hair_head_right : instance_index(0) = vec3(1.0, 0.0, 0.0);
instance uniform vec3 hair_head_up : instance_index(1) = vec3(0.0, 1.0, 0.0);
instance uniform vec3 hair_head_origin : instance_index(2) = vec3(0.0);
instance uniform float hair_world_per_metre : instance_index(3) = 1.0;

varying vec4 strand_data;
varying vec3 hair_position_world;
varying vec3 hair_key_view;
varying vec4 strand_brush;
varying float strand_along;
varying vec3 act_painted_glint;
varying vec4 fringe_flow;

void vertex() {
	// TEXCOORD_2: rest height in metres, 1 - back blend.
	// TEXCOORD_3: phase in turns, 1 - zone (0 invalid, .5 long, .75 braid, 1 crown).
	strand_data = vec4(CUSTOM0.x, 1.0 - CUSTOM0.y, CUSTOM0.z, 1.0 - CUSTOM0.w);
	hair_position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	strand_along = 1.0 - UV2.y;
}

float brush(float distance, float body, vec2 peak, float separation) {
	vec2 edge = vec2(body) + peak;
	vec2 soft = min(mix(vec2(0.26), vec2(0.10), smoothstep(0.0, 0.95, peak)), edge * 0.6);
	return separation
		* (1.0 - smoothstep(edge.x - soft.x, edge.x, distance))
		* (1.0 - smoothstep(edge.y - soft.y, edge.y, -distance));
}

void fragment() {
	vec2 base_uv = UV * base_uv_scale + base_uv_offset;
	vec4 base = texture(base_texture, base_uv) * base_factor;
#if ACT_ALPHA_MODE == 1
	if (base.a < alpha_threshold) {
		discard;
	}
#elif ACT_ALPHA_MODE == 2
	ALPHA = base.a;
#elif ACT_ALPHA_MODE == 3
	ALPHA = base.a;
	ALPHA_HASH_SCALE = alpha_threshold;
#endif
	ALBEDO = base.rgb;
	fringe_flow = vec4(0.0);
	hair_key_view = vec3(0.0);
	act_painted_glint = vec3(0.0);
	strand_brush = vec4(0.0);
	ROUGHNESS = 1.0;
	if (paint_strength > 0.0 && strand_glint_strength > 0.0) {
		vec3 painted = texture(paint_texture, base_uv).rgb;
		if (paint_multiply) {
			painted = paint_factor * (paint_has_texture ? painted : vec3(1.0));
		} else {
			painted += paint_factor;
		}
		act_painted_glint = clamp(painted, vec3(0.0), vec3(1.0)) * paint_strength / max(ALBEDO, vec3(0.04));
	}

	if (hair_key_light.w > 0.5) {
		hair_key_view = (VIEW_MATRIX * vec4(hair_key_light.xyz, 0.0)).xyz;
	}
	if (strand_data.w > 0.24 && strand_glint_strength > 0.0) {
		// Each side of a wrapped strand is its own visible brush surface.
		float across = 2.0 * abs(2.0 * UV2.x - 1.0) - 1.0;
		float edge = abs(across);
		float stop = 1.0 - clamp(gap, 0.0, 0.9);
		float separation = 1.0 - smoothstep(stop - 0.1, stop, edge);
		float body = mix(1.0, 0.48, smoothstep(0.33, 0.83, edge));
		body *= 1.0 - taper_pct * 0.01 * (1.0 - smoothstep(0.0, stop - 0.1, edge));
		float relative_edge = stop - edge - 0.115;
		float reach = max(stop * tip_width, 0.0001);
		float cusp = max(0.0, 1.0 - max(relative_edge / reach, -relative_edge / 0.115));
		strand_brush = vec4(across, separation, body, cusp * cusp);
	}
	if (fringe_relief > 0.0) {
		vec3 front = cross(hair_head_right, hair_head_up);
		float depth = dot(hair_position_world - hair_head_origin, front) / hair_world_per_metre;
		float front_mask = smoothstep(0.005, 0.044, depth);
		float fringe = fringe_relief * front_mask * smoothstep(-0.043, -0.020, strand_data.x) * step(0.24, strand_data.w);
		float edge = abs(2.0 * abs(2.0 * UV2.x - 1.0) - 1.0);
		float between = smoothstep(0.56, 0.96, edge);
		float roots = smoothstep(0.055, 0.105, strand_data.x);
		ALBEDO *= mix(vec3(1.0), vec3(0.68, 0.57, 0.48), fringe * max(0.80 * roots, 0.55 * between));

		// Follow the deformed card along its UVs, in view space. The original UV
		// supplies the along direction even on short cards with no lower band.
		vec2 ux = dFdx(vec2(UV2.x, UV.y));
		vec2 uy = dFdy(vec2(UV2.x, UV.y));
		float orientation = ux.x * uy.y - uy.x * ux.y;
		vec3 flow = (dFdy(VERTEX) * ux.x - dFdx(VERTEX) * uy.x) * sign(orientation);
		float magnitude = dot(flow, flow);
		if (magnitude > 1e-16) {
			fringe_flow = vec4(flow * inversesqrt(magnitude), fringe);
		}
	}
	EMISSION = act_shadow_fill(ALBEDO, NORMAL, VIEW, ACT_HAIR_SHADOW_TINT, ACT_HAIR_SHADOW_STRENGTH);
}

vec3 strand_glint(vec3 normal, vec3 view, vec3 light, vec3 albedo, mat4 to_world, float energy) {
	float lit = smoothstep(0.04, 0.56, dot(normal, light));
	float facing = smoothstep(0.04, 0.50, dot(normal, view));
	float visibility = lit * facing;
	vec3 glint = act_painted_glint * (0.30 * visibility);
	if (strand_brush.y > 0.0 && visibility > 0.001) {
		vec3 half_raw = light + view;
		vec3 half_view = half_raw * inversesqrt(max(dot(half_raw, half_raw), 0.0001));
		vec3 half_world = (to_world * vec4(half_view, 0.0)).xyz;
		vec3 light_world = (to_world * vec4(light, 0.0)).xyz;
		float elevation = dot(half_world, hair_head_up);
		float side = dot(light_world, hair_head_right);
		vec3 head_back = cross(hair_head_right, hair_head_up);
		float phase = strand_data.z * TAU;
		float independent_edge = cos(phase) * side + sin(phase) * dot(light_world, head_back);
		float across = strand_brush.x;
		float separation = strand_brush.y;
		float body = strand_brush.z;
		float variation = independent_edge * tip_variation_pct * 0.01;
		float peak = strand_brush.w * tip_length * (1.0 + mix(-1.0, 1.0, smoothstep(-0.35, 0.35, across)) * variation);
		vec2 peaks = vec2(tip_up, tip_down) * peak;

		float tilt = tilt_enabled ? tilt_pct * 0.01 * side : 0.0;
		float lateral_position = dot(hair_position_world - hair_head_origin, hair_head_right) / hair_world_per_metre;
		float rear = clamp(strand_data.y, 0.0, 1.0);
		float width = mix(width_front_mm, width_rear_mm, rear) * (1.0 + abs(tilt) * rear * 0.13);
		float head_height = strand_data.x * 1000.0;
		float low = min(min_mm, max_mm);
		float high = max(min_mm, max_mm);
		float available = high - low;
		vec2 extents = 1.0 + max(vec2(tip_up, tip_down), vec2(0.0)) * tip_length * (1.0 + abs(variation));
		float top_rim = dark_enabled ? max(0.0, dark_shift_up + (dark_thickness - 1.0) * extents.x) : 0.0;
		float bottom_rim = dark_enabled ? max(0.0, dark_shift_down + (dark_thickness - 1.0) * extents.y) : 0.0;
		// Keep some room for travel even when very long tips fill most of the allowed band.
		float travel_room = min(available * 0.32, abs(move_mm) * 0.38);
		width = clamp(width, 0.0, (available - travel_room) / max(extents.x + extents.y + top_rim + bottom_rim, 0.001));
		float center = center_mm + elevation * move_mm + clamp(lateral_position * 400.0, -18.0, 18.0) * tilt;
		center = clamp(center, low + width * (extents.y + bottom_rim), high - width * (extents.x + top_rim));
		float crown_distance = (head_height - center) / max(width, 0.001);
		float tangent_half = dot(fringe_flow.xyz, half_view);
		if (fringe_flow.w > 0.0) {
			float bend = clamp((tangent_half - 0.18) * 3.1 + independent_edge * 0.5, -1.65, 1.65);
			crown_distance += bend * fringe_flow.w;
		}
		float crown_visible = step(0.001, width) * step(low, head_height) * step(head_height, high);
		bool lower_capable = strand_data.w < 0.88;
		float lower_blend = lower_capable ? 1.0 - smoothstep(lower_start_mm - 54.0, lower_start_mm, head_height) : 0.0;
		float braid_mix = smoothstep(0.56, 0.69, strand_data.w);
		float lower_center = 0.39 + elevation * 0.22 + tilt * 0.06;
		float local_width = max(mix(lower_width, braid_width, braid_mix), 0.001);
		float lower_distance = (strand_along - lower_center) / local_width;
		float crown_stroke = brush(crown_distance, body, peaks, separation) * crown_visible * (1.0 - lower_blend);
		float lower_stroke = brush(lower_distance, body, peaks, separation) * lower_blend;
		float normal_half = dot(normal, half_view);
		float reflection = smoothstep(0.40, 0.94, normal_half);
		float along_reflection = 1.0 - smoothstep(0.11, 0.62, abs(tangent_half - 0.18));
		along_reflection *= smoothstep(0.25, 0.85, normal_half);
		reflection = mix(reflection, along_reflection, fringe_flow.w);
		float light_hair = smoothstep(0.16, 0.52, dot(albedo, vec3(0.2126, 0.7152, 0.0722)));
		vec3 stroke = color * (crown_stroke * strength)
			+ lower_color * (lower_stroke * lower_strength);
		float weak_reflection = mix(0.15, 0.07, fringe_flow.w);
		vec3 reflected = 1.38 * stroke * mix(weak_reflection, 1.0, reflection);
		if (dark_enabled && dark_thickness > 0.0) {
			float crown_top = brush((crown_distance - dark_shift_up) / dark_thickness, body, peaks, separation);
			float crown_bottom = brush((crown_distance + dark_shift_down) / dark_thickness, body, peaks, separation);
			float lower_top = brush((lower_distance - dark_shift_up) / dark_thickness, body, peaks, separation);
			float lower_bottom = brush((lower_distance + dark_shift_down) / dark_thickness, body, peaks, separation);
			float contour = max(crown_top, crown_bottom) * crown_visible * (1.0 - lower_blend)
				+ max(lower_top, lower_bottom) * lower_blend * step(0.0001, lower_strength);
			reflected += (min(dark_color, albedo) - albedo) * contour
				* (1.0 - max(crown_stroke, lower_stroke)) * mix(0.27, 0.08, light_hair);
		}
		glint += reflected * visibility / max(albedo, vec3(0.12));
	}
	return glint * energy * strand_glint_strength;
}

void light() {
	vec3 normal = normalize(NORMAL);
	float facing = dot(normal, LIGHT);
	float cel = smoothstep(0.015, 0.33, facing);
	float upper = smoothstep(0.52, 0.94, facing);
	vec3 ramp = mix(vec3(0.56, 0.50, 0.46), vec3(0.67, 0.64, 0.59), upper);
	float key = LIGHT_IS_DIRECTIONAL ? smoothstep(0.998, 0.9998, dot(LIGHT, hair_key_view)) : 0.0;
	// Recolor only the key's diffuse contribution. Godot applies its shadow attenuation here.
	vec3 tint = act_sun_palette(vec3(1.0, 0.61, 0.72), 0.54 * key * cel * ATTENUATION);
	vec3 contribution = ramp * cel * tint;
	float rim = act_local_rim(normal, VIEW, LIGHT);
	vec3 edge_light = 0.25 * rim * act_local_dye(ALBEDO, 0.60);
	if (!LIGHT_IS_DIRECTIONAL) {
		contribution = vec3(0.57 * act_local_diffuse(facing));
		if (local_band_strength > 0.0) {
			// A rounded volume places the boundary across adjacent strand cards.
			// Their own normals give the band relief.
			vec3 offset = hair_position_world - hair_head_origin;
			vec3 radial = offset - hair_head_up * dot(offset, hair_head_up);
			vec3 outward = (VIEW_MATRIX * vec4(radial, 0.0)).xyz;
			float radius = length(outward);
			vec3 volume_normal = radius > hair_world_per_metre * 0.001
				? normalize(mix(normal, outward / radius, 0.80)) : normal;
			float local_band = smoothstep(0.05, 0.29, dot(volume_normal, LIGHT));
			float strand_relief = mix(0.61, 1.0, smoothstep(-0.25, 0.45, facing));
			vec3 lamp = abs(LIGHT_COLOR);
			vec3 hue = lamp / max(max(lamp.r, max(lamp.g, lamp.b)), 0.001);
			vec3 saturated = mix(vec3(0.42), vec3(1.0), hue);
			vec3 band = 0.53 * local_band * strand_relief * saturated * act_local_dye(ALBEDO, 0.61);
			contribution = mix(contribution, max(contribution, band), local_band_strength);
		}
		edge_light = 0.31 * rim * act_local_dye(ALBEDO, 0.84);
	}
	vec3 glint = vec3(0.0);
	if (strand_glint_strength > 0.0 && ATTENUATION > 0.001) {
		float energy = LIGHT_IS_DIRECTIONAL ? ATTENUATION * smoothstep(0.06, 0.80, ATTENUATION) : ATTENUATION * 1.20;
		glint = strand_glint(normal, VIEW, LIGHT, ALBEDO, INV_VIEW_MATRIX, energy);
	}
	DIFFUSE_LIGHT += ((contribution + edge_light) * ATTENUATION + glint) * LIGHT_COLOR / PI;
}
