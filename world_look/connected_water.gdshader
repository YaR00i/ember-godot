// Copyright В© 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors.
// This file is an example ocean shader. You should be able to use any ocean shader with slight modification
// for the clipmap. See the note above vertex().

shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

//////////////////////////////
// Uniforms
//////////////////////////////
#include "res://world_look/ember_nature_water.gdshaderinc"

group_uniforms water;
uniform bool terrain_clipmap = true;
uniform bool continuous_ocean = false;
uniform bool marine_surface = false;
uniform float ocean_outlet_core = 0.0;
uniform vec2 ocean_detail_range = vec2(26.0, 60.0);
uniform vec2 river_detail_range = vec2(0.0);
uniform vec4 river_clipmap_cutout;
uniform float river_clipmap_level;
uniform float sea_level = 1.0;
uniform vec3 water_color : source_color = vec3(.1058, .1568, .2117); // This is a common deep blue
//uniform vec3 water_color : source_color = vec3(0.102, 0.212, 0.235); // This is a more green ocean
uniform float visible_depth : hint_range(0.001, 10000., .1) = 256.;
uniform float depth_curve : hint_range(0.001, 5.0) = .1;
uniform float refraction_strength : hint_range(0.0, .2, 0.001) = 0.02;
group_uniforms;

group_uniforms waves;
uniform float ripple_size : hint_range(0.5, 3.0, 0.01) = 1.48;
uniform float lake_ripple_size = 1.65;
uniform float lake_ripple_strength = 1.16;
uniform float lake_ripple_rate : hint_range(0.0, 3.0, 0.01) = 0.96;
group_uniforms;

group_uniforms reflections;
uniform float fresnel_scale : hint_range(0., 1.) = .5;
uniform float fresnel_power : hint_range(0., 10.) = 1.;
uniform float shadow_reflection : hint_range(0.0, 1.0) = 0.74;
uniform float specular : hint_range(0., 10.) = 1.;
group_uniforms;

// Uniforms set by C++
group_uniforms private_set_by_terrain;
uniform float _mesh_size = 32.;
uniform float _subdiv = 1.;
uniform float _vertex_spacing = 1.;
uniform float _vertex_density = 1.;
uniform vec3 _target_pos = vec3(0.,0.,0.);
uniform vec3 _light_direction = vec3(0.0, 0.0, 0.0);
uniform vec3 _light_color : source_color = vec3(1.0, 1.0, 1.0);
group_uniforms;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

varying vec3 v_vertex;
varying float direct_water_glint;
varying vec3 sunlit_surface_detail;

//////////////////////////////
// Surface noise
//////////////////////////////

#include "res://world_look/water_surface_ownership.gdshaderinc"

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
    uint n = (q.x ^ q.y) * 1597334673u;
    return float(n) * (1.0 / float(0xffffffffu));
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = smoothstep(0., 1., f);
    vec2 i1 = i + 1.0;

    float a = hash(i);
    float b = hash(vec2(i1.x, i.y));
    float c = hash(vec2(i.x, i1.y));
    float d = hash(i1);

    return 2.0 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y) - 1.0;
}

float square(float value) {
	return value * value;
}

uniform float preview_time = -1.0;

//////////////////////////////
// Vertex
//
// vertex() positions the vertices of the clipmap mesh across the geomorphed lods. You'll need the
// first two blocks for any other water shader, from the start to setting v_vertex.xz. After that
// your own shader can set the UV and v_vertex.Y however you like.
//////////////////////////////

uniform sampler2D water_floor : filter_linear, repeat_disable;
uniform sampler2D wake_texture : filter_nearest, repeat_disable;
uniform sampler2D wake_levels : filter_nearest, repeat_disable;
uniform vec2 wake_grid_origin;
uniform vec2 wake_grid_span = vec2(1.0);
uniform vec2 wake_grid_cells = vec2(1.0);
uniform float wake_strength = 0.0;
uniform float lake_shore_runup : hint_range(0.0, 1.0) = 1.0;
const float SHORE_LIFT = 0.055;
const float SEA_RUNUP_LIMIT = 0.28;
const float SWELL_SPEED = 1.7;
uniform vec4 sea_wave_bounds;
uniform bool sea_wave_wrap_coast = false;
uniform bool sea_wave_calm = false;
uniform float sea_wave_crest_foam : hint_range(0.0, 1.0, 0.01) = 0.9;
uniform vec2 sea_wave_heading = vec2(0.0, 1.0);
uniform float sea_wave_height = 0.0;
uniform float sea_wave_period = 2.6;
uniform float sea_wave_length_scale = 1.0;
uniform float sea_wave_ripple_size = 2.15;
uniform sampler2D marine_contacts : filter_linear, repeat_disable;
uniform sampler2D surf_contour : filter_linear, repeat_disable;
uniform vec2 surf_contour_origin;
uniform vec2 surf_contour_size = vec2(0.0);
uniform float sea_wave_sector = 0.0;
uniform sampler2D swell_exposure_a : filter_linear, repeat_disable;
uniform sampler2D swell_exposure_b : filter_linear, repeat_disable;
uniform vec2 swell_exposure_origin;
uniform vec2 swell_exposure_size = vec2(0.0);
uniform bool has_marine_contacts = false;
uniform vec2 marine_contact_origin;
uniform vec2 marine_contact_size = vec2(1.0);
uniform float marine_contact_reach = 1.45;
varying float sea_surface_offset;
varying float sea_draw_offset;
uniform vec2 comparison_center = vec2(0.0);
uniform vec2 comparison_half_size = vec2(0.0);
uniform float river_foam_strength = 0.64;
uniform float river_wave_strength = 1.0;
uniform vec4 river_mouths[4]; // water seam XZ, inward direction
uniform float river_mouth_widths[4];
uniform vec2 contact_position;
uniform float contact_flow = 0.0;
uniform float contact_level = 0.0;
uniform float contact_blockage = 0.0;
uniform vec2 contact_heading = vec2(0.0, 1.0);
uniform float contact_strength = 0.0;
uniform vec3 lake_sky_horizon : source_color = vec3(0.87, 0.92, 0.86);
uniform vec3 lake_sky_zenith : source_color = vec3(0.315, 0.56, 0.75);

uniform sampler2D flow_texture : filter_linear, repeat_disable;
uniform sampler2D lake_transition_texture : filter_linear, repeat_disable;
uniform bool vertical_banks = false;
uniform bool river_surface = false;
uniform vec2 flow_origin;
uniform vec2 flow_span = vec2(1.0);
uniform vec4 flow_obstacles[8]; // center XZ, reach, surface height
uniform vec4 flow_obstacle_shapes[8]; // radii XZ, direction of the first axis
uniform vec4 flow_obstacle_foam[8]; // strength, wake length and vertical tolerance in meters

vec4 channel_sample(vec2 at) {
	vec2 uv = (at - flow_origin) / flow_span;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return vec4(0.0);
	return texture(flow_texture, uv);
}

vec2 channel_velocity(vec2 at) {
	return channel_sample(at).rg;
}

vec2 side_of(vec2 axis) {
	return vec2(-axis.y, axis.x);
}

vec2 in_axes(vec2 offset, vec2 axis) {
	return vec2(dot(offset, axis), dot(offset, side_of(axis)));
}

float edge_distance(vec2 offset, vec2 radii) {
	// Distance from the ellipse along the ray from its center, in world meters.
	float scaled = length(offset / radii);
	if (scaled < 0.0001) return -min(radii.x, radii.y);
	return length(offset) * (1.0 - 1.0 / scaled);
}

vec2 stream_at(vec2 at) {
	vec2 velocity = channel_velocity(at);
	for (int i = 0; i < 8; i++) {
		vec4 rock = flow_obstacles[i];
		if (rock.z <= 0.0 || abs(rock.w - v_vertex.y) > flow_obstacle_foam[i].z) continue;
		vec4 shape = flow_obstacle_shapes[i];
		vec2 offset = at - rock.xy;
		float limit = max(shape.x, shape.y) + rock.z;
		if (dot(offset, offset) >= limit * limit) continue;
		vec2 local = in_axes(offset, shape.zw);
		float edge = edge_distance(local, shape.xy);
		if (edge >= rock.z) continue;
		vec2 unit = local / shape.xy;
		float distance_sq = dot(unit, unit);
		vec2 radial = unit * inversesqrt(max(distance_sq, 0.00001));
		vec2 incident = in_axes(channel_velocity(rock.xy), shape.zw) / shape.xy;
		vec2 deflection = (incident - 2.0 * dot(incident, radial) * radial) * shape.xy;
		velocity += (shape.zw * deflection.x + side_of(shape.zw) * deflection.y)
			* (1.0 - smoothstep(0.0, rock.z, edge)) / max(1.0, distance_sq);
	}
	if (contact_flow > 0.0 && contact_blockage > 0.0 && abs(contact_level - v_vertex.y) < 0.18) {
		vec2 offset = at - contact_position;
		float d2 = dot(offset, offset);
		const float radius = 0.24;
		const float reach = 0.51;
		if (d2 < reach * reach) {
			vec2 radial = offset * inversesqrt(max(d2, 0.00001));
			vec2 incoming = channel_velocity(contact_position);
			vec2 deflection = incoming - 2.0 * dot(incoming, radial) * radial;
			velocity += deflection * contact_blockage * radius * radius / max(d2, radius * radius)
				* (1.0 - smoothstep(radius, reach, sqrt(d2)));
		}
	}
	return velocity;
}

// Backtrace the texture in the common velocity field. Crossfaded samples
// periodically restart, keeping the ripples local to their stream.
vec2 backtrace(vec2 at, vec2 velocity, float age) {
	vec2 midpoint = at - velocity * age * 0.5;
	return at - stream_at(midpoint) * age;
}

vec2 floor_uv_at(vec2 at) {
	return ((at - wake_grid_origin) / wake_grid_span * (wake_grid_cells - vec2(1.0))
		+ vec2(0.5)) / wake_grid_cells;
}

float sea_weight(vec2 at) {
	if (sea_wave_height <= 0.0) return 0.0;
	if (sea_wave_wrap_coast) return 1.0;
	vec2 edge = min(at - sea_wave_bounds.xy, sea_wave_bounds.zw - at);
	return smoothstep(0.0, 3.0, min(edge.x, edge.y));
}

float sea_wavelength() {
	return SWELL_SPEED * sea_wave_length_scale * sea_wave_period;
}

vec4 marine_contact(vec2 at) {
	if (!has_marine_contacts) return vec4(1.0, 0.5, 0.5, 0.0);
	vec2 uv = (at - marine_contact_origin) / marine_contact_size;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return vec4(1.0, 0.5, 0.5, 0.0);
	return texture(marine_contacts, uv);
}

vec3 directional_wave(vec2 at, vec2 heading, float time) {
	float period = max(sea_wave_period, 1.0);
	float wavelength = sea_wavelength();
	vec2 local = in_axes(at - sea_wave_bounds.xy, heading);
	vec2 curve_a = vec2(0.061, 0.115);
	vec2 curve_b = vec2(-0.047, 0.24);
	float long_bend = dot(local, curve_a) + time * 0.13;
	float short_bend = dot(local, curve_b) - time * 0.17;
	float bend = 1.35 * sin(long_bend) + 0.40 * sin(short_bend);
	vec2 derivative = vec2(1.0, 0.0) + 1.35 * cos(long_bend) * curve_a + 0.40 * cos(short_bend) * curve_b;
	float phase = TAU * ((local.x + bend) / wavelength - time / period);
	return vec3(phase, heading * derivative.x + side_of(heading) * derivative.y);
}

float sea_phase(vec2 at, float time) {
	return directional_wave(at, sea_wave_heading, time).x;
}

const float REFRACTION_REACH = 22.0;
const float SHORE_WAVENUMBER_RATIO = 1.65;
const float WASH_START = -0.24;

float coast_validity(vec4 contour) {
	return smoothstep(0.2, 0.9, contour.a);
}

// Integrate the extra cross-shore wavenumber as the waves slow down.
// The added phase and its derivative are both zero at the offshore edge.
vec3 refracted_phase(vec2 at, vec2 heading, float time, vec4 contour) {
	vec3 wave = directional_wave(at, heading, time);
	float inward = dot(heading, contour.yz);
	float coverage = coast_validity(contour) * smoothstep(-0.15, 0.32, inward);
	if (coverage > 0.0 && contour.x > -REFRACTION_REACH) {
		float across = sqrt(SHORE_WAVENUMBER_RATIO * SHORE_WAVENUMBER_RATIO - (1.0 - inward * inward));
		float change = (across - inward) * coverage;
		float progress = clamp(1.0 + contour.x / REFRACTION_REACH, 0.0, 1.0);
		float extra_distance = REFRACTION_REACH * progress * progress * progress * (1.0 - 0.5 * progress)
			+ max(contour.x, 0.0);
		wave.x += TAU / sea_wavelength() * change * extra_distance;
		wave.yz += contour.yz * change * progress * progress * (3.0 - 2.0 * progress);
	}
	return wave;
}

// As the wave slows it rises, then its oscillating surface gives way to
// the swash in the last shallow section.
float swell_height_scale(vec4 contour, float bed_depth) {
	float approach = coast_validity(contour) * smoothstep(-15.0, -2.4, contour.x);
	float shelf = mix(0.79, 1.0, 1.0 - smoothstep(0.85, 4.0, bed_depth));
	float height = mix(0.23, 1.32, approach * shelf);
	return height * smoothstep(0.13, 0.66, bed_depth);
}

float direction_channel(vec4 a, vec4 b, int channel) {
	return channel < 4 ? a[channel] : b[channel - 4];
}

void sample_swell_exposure(vec2 sample_at, out vec4 a, out vec4 b) {
	a = vec4(1.0);
	b = vec4(1.0);
	if (swell_exposure_size.x > 0.0) {
		vec2 uv = (sample_at - swell_exposure_origin) / swell_exposure_size;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)))) {
			a = textureLod(swell_exposure_a, uv, 0.0);
			b = textureLod(swell_exposure_b, uv, 0.0);
		}
	}
}

// x is height, yz are the horizontal derivatives, w is incoming wave strength.
vec4 calm_open_swell(vec2 at, float time, out float crest) {
	vec2 heading = sea_wave_heading;
	vec2 local = in_axes(at - sea_wave_bounds.xy, heading);
	const vec2 warp_axis = vec2(0.054, 0.081);
	float slow_phase = dot(local, warp_axis) - time * 0.12;
	float warp = 0.62 * sin(slow_phase);
	vec2 warp_gradient = 0.62 * cos(slow_phase) * warp_axis;
	const vec2 ka = vec2(0.34, 0.105);
	const vec2 kb = vec2(0.09, -0.275);
	const vec2 kc = vec2(-0.17, 0.14);
	float a = dot(local, ka) - time * 0.34 + warp;
	float b = dot(local, kb) - time * 0.23 - warp * 0.68 + 1.9;
	float c = dot(local, kc) - time * 0.17 + warp * 0.51 + 4.0;
	vec3 weights = vec3(0.41, 0.34, 0.25);
	vec3 heights = weights * cos(vec3(a, b, c));
	vec3 slopes = -weights * sin(vec3(a, b, c));
	vec2 da = ka + warp_gradient;
	vec2 db = kb - warp_gradient * 0.68;
	vec2 dc = kc + warp_gradient * 0.51;
	float height = heights.x + heights.y + heights.z;
	vec2 gradient = slopes.x * da + slopes.y * db + slopes.z * dc;
	// Negative curvature along the swell heading picks out rounded wave tops.
	// Reuse the same phases and derivatives as displacement and lighting.
	vec3 along = vec3(da.x, db.x, dc.x);
	float warp_xx = -warp * warp_axis.x * warp_axis.x;
	float curvature = dot(heights, along * along) - dot(slopes, vec3(1.0, -0.68, 0.51)) * warp_xx;
	float ridge = 1.0 - smoothstep(0.012, 0.047, abs(gradient.x));
	crest = smoothstep(0.42, 0.70, height) * smoothstep(0.028, 0.047, curvature) * ridge;
	vec2 world_gradient = heading * gradient.x + side_of(heading) * gradient.y;
	return vec4(height, world_gradient * (sea_wavelength() / TAU), 1.0);
}

float calm_shore_clock(vec2 anchor, float time) {
	const float interval = 11.5;
	const float active_time = 7.0;
	float offset = 1.05 * sin(dot(anchor, vec2(0.067, 0.041)))
		+ 0.52 * sin(dot(anchor, vec2(-0.039, 0.058)));
	float shifted_time = time + offset;
	float cycle = floor(shifted_time / interval);
	float delay = 0.65 + 1.20 * hash(vec2(cycle, 29.0));
	return clamp((shifted_time - cycle * interval - delay) / active_time, 0.0, 0.9999);
}

float calm_crest_position(float age) {
	// Signed distance increases landward at every sampled shore segment.
	return mix(-9.5, -0.52, smoothstep(0.01, 0.42, age));
}

float calm_crest_energy(float age) {
	return smoothstep(0.015, 0.16, age) * (1.0 - smoothstep(0.34, 0.55, age));
}

vec4 sea_swell(vec2 at, vec2 sample_at, float time, vec4 contour, out float crest) {
	crest = 0.0;
	if (sea_wave_calm) {
		vec4 sea = calm_open_swell(at, time, crest);
		float shore = coast_validity(contour) * smoothstep(-16.0, -9.0, contour.x);
		if (shore > 0.0) {
			vec2 anchor = at + (WASH_START - contour.x) * contour.yz;
			float age = calm_shore_clock(anchor, time);
			float spread = (contour.x - calm_crest_position(age)) / 1.65;
			float pulse = exp(-spread * spread) * calm_crest_energy(age) * shore;
			sea.x += 0.72 * pulse;
			sea.yz -= (2.0 * 0.72 / 1.65) * spread * pulse * contour.yz * (sea_wavelength() / TAU);
		}
		return sea;
	}
	vec4 a, b;
	sample_swell_exposure(sample_at, a, b);
	vec2 side = side_of(sea_wave_heading);
	vec4 swell = vec4(0.0);
	float shoaling = coast_validity(contour) * smoothstep(-7.0, -0.8, contour.x);
	int primary_channel = int(floor(sea_wave_sector));
	float channel_mix = fract(sea_wave_sector);
	for (int band = 0; band < 3; band++) {
		float spread = float(band - 1);
		vec2 direction = normalize(sea_wave_heading + side * spread);
		vec3 wave = refracted_phase(at, direction, time * (1.0 + spread * 0.13), contour);
		float phase = wave.x + spread * 1.9;
		int channel = (primary_channel + band + 7) % 8;
		float exposure = mix(direction_channel(a, b, channel), direction_channel(a, b, (channel + 1) % 8), channel_mix);
		float primary = 1.0 - abs(spread);
		float direction_weight = mix(1.0, smoothstep(-0.18, 0.55, dot(direction, contour.yz)), shoaling);
		// Keep one broad direction in open water. Crossing swells compete
		// with its silhouette once the fine ripples fade at a distance.
		float offshore = sea_wave_wrap_coast ? mix(0.045, 0.91, primary) : mix(0.25, 0.50, primary);
		float weight = mix(offshore, mix(0.055, 0.89, primary), shoaling);
		swell += vec4(cos(phase), -sin(phase) * wave.yz, 1.0) * (weight * exposure * direction_weight);
	}
	return swell;
}

float built_contact(vec4 contact) {
	return smoothstep(0.55, 0.71, contact.a);
}

float pile_contact(vec4 contact) {
	return 1.0 - smoothstep(0.77, 0.91, contact.a);
}

float contact_weight(vec4 contact, float bed_slope) {
	float distance_to_wall = contact.r * marine_contact_reach;
	float built = built_contact(contact);
	float cliff = smoothstep(0.43, 0.92, bed_slope) * smoothstep(0.08, 0.40, contact.a) * (1.0 - built);
	float reach = mix(1.50, 0.76, pile_contact(contact));
	return max(built * (1.0 - smoothstep(0.08, reach, distance_to_wall)),
		cliff * 0.82 * (1.0 - smoothstep(0.08, 1.35, distance_to_wall)));
}

vec2 contact_normal(vec4 contact) {
	vec2 outward = contact.gb * 2.0 - 1.0;
	return outward / max(length(outward), 0.001);
}

float contact_incidence(vec2 outward, vec2 heading) {
	return smoothstep(-0.12, 0.80, dot(-outward, heading));
}

vec2 wall_wave_phases(vec2 at, vec2 outward, float distance_to_wall, float incidence, float time) {
	vec2 boundary = at - outward * distance_to_wall;
	float boundary_phase = sea_wave_calm ? -TAU * calm_shore_clock(boundary, time) : sea_phase(boundary, time);
	float offset = TAU * distance_to_wall * mix(0.25, 1.0, incidence) / sea_wavelength();
	return vec2(boundary_phase - offset, boundary_phase + offset);
}

vec2 shore_gradient(vec2 uv) {
	vec2 dx = vec2(0.35, 0.0) / wake_grid_span;
	vec2 dz = vec2(0.0, 0.35) / wake_grid_span;
	return vec2(textureLod(water_floor, uv + dx, 0.0).r - textureLod(water_floor, uv - dx, 0.0).r,
		textureLod(water_floor, uv + dz, 0.0).r - textureLod(water_floor, uv - dz, 0.0).r) / 0.70;
}

vec4 coast_at(vec2 at) {
	if (!sea_wave_wrap_coast || surf_contour_size.x <= 0.0) return vec4(0.0);
	vec2 uv = (at - surf_contour_origin) / surf_contour_size;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return vec4(0.0);
	vec4 coast = textureLod(surf_contour, uv, 0.0);
	coast.rgb /= max(coast.a, 0.01);
	coast.yz /= max(length(coast.yz), 0.01);
	return coast;
}

// Reflect the strongest wave that actually reaches this side of the waterline.
vec4 structure_reflection(vec2 at, vec4 contact, float time, out float boundary_phase) {
	vec2 outward = contact_normal(contact);
	float distance_to_wall = contact.r * marine_contact_reach;
	vec2 boundary = at - outward * distance_to_wall;
	if (sea_wave_calm) {
		float age = calm_shore_clock(boundary, time);
		boundary_phase = -TAU * age;
		float rebound = smoothstep(0.10, 0.28, age) * (1.0 - smoothstep(0.40, 0.70, age));
		return vec4(boundary_phase + distance_to_wall * 1.6, outward, 0.30 * rebound);
	}
	vec4 a, b;
	sample_swell_exposure(boundary + outward * 1.35, a, b);
	vec2 side = side_of(sea_wave_heading);
	vec2 heading = sea_wave_heading;
	float energy = 0.0;
	float best = 0.0;
	float spread_choice = 0.0;
	int primary_channel = int(floor(sea_wave_sector));
	float channel_mix = fract(sea_wave_sector);
	for (int band = 0; band < 3; band++) {
		float spread = float(band - 1);
		vec2 direction = normalize(sea_wave_heading + side * spread);
		int channel = (primary_channel + band + 7) % 8;
		float exposure = mix(direction_channel(a, b, channel), direction_channel(a, b, (channel + 1) % 8), channel_mix);
		float arriving = exposure * contact_incidence(outward, direction) * mix(0.19, 0.94, 1.0 - abs(spread));
		if (arriving > best) {
			best = arriving;
			heading = direction;
			spread_choice = spread;
		}
		energy += arriving;
	}
	boundary_phase = 0.0;
	if (energy < 0.001) return vec4(0.0);
	vec3 wave = refracted_phase(boundary, heading, time * (1.0 + spread_choice * 0.13), coast_at(boundary));
	boundary_phase = wave.x + spread_choice * 1.9;
	float reflected_normal = max(0.15, -dot(wave.yz, outward));
	vec2 reflected = wave.yz - outward * dot(wave.yz, outward) + outward * reflected_normal;
	float phase = boundary_phase + TAU * distance_to_wall * reflected_normal / sea_wavelength();
	return vec4(phase, reflected * min(energy, 1.0), min(energy, 1.0));
}

float coast_weight(vec4 contour) {
	return coast_validity(contour) * (1.0 - smoothstep(3.0, 8.0, abs(contour.x)));
}

float wash_clock(vec2 point, vec4 contour, float time) {
	// Start the wash when the primary crest reaches the handoff on this
	// cross-section. Every point along it evaluates the same incoming wave.
	vec2 handoff = point + (WASH_START - contour.x) * contour.yz;
	contour.x = WASH_START;
	if (sea_wave_calm) return calm_shore_clock(handoff, time);
	return -refracted_phase(handoff, sea_wave_heading, time, contour).x / TAU;
}

float beach_weight(float slope) {
	return smoothstep(0.025, 0.10, slope) * (1.0 - smoothstep(0.55, 0.90, slope));
}

float wash_peak(float wave_height, float slope) {
	return min(1.75, min(SEA_RUNUP_LIMIT * 0.86, wave_height * 0.95) / max(slope, 0.10));
}

float wash_front(float clock, float wave_height, float slope) {
	float age = fract(clock);
	float turn = sea_wave_calm ? 0.42 : 0.38;
	float run_in = smoothstep(0.0, turn, age);
	float drain = 1.0 - smoothstep(turn, 0.99, age);
	return mix(WASH_START, wash_peak(wave_height, slope), run_in * drain);
}

float swash_cycle(float phase, float bed_depth, vec2 gradient, vec2 heading) {
	// Project the wave phase to the still-water contour.
	float slope = max(length(gradient), 0.08);
	return (0.16 - phase) / TAU - bed_depth * dot(heading, gradient)
		/ (slope * slope * sea_wavelength());
}

float swash_reach(float age) {
	return smoothstep(0.76, 1.0, age) - smoothstep(0.12, 0.76, age);
}

float sea_swash(float cycles, float wave_height, float onshore) {
	return min(SEA_RUNUP_LIMIT, wave_height * 0.48) * onshore * (0.85 + swash_reach(fract(cycles)));
}

float surf_breaking(float depth, float wave_height) {
	return smoothstep(0.012, 0.13, depth)
		* (1.0 - smoothstep(wave_height * 2.0, wave_height * 5.0, depth));
}

float foam_patches(vec2 at) {
	vec2 warp = vec2(noise(at * 3.7), noise(at * 4.2 + vec2(17.0, 8.0)));
	vec2 p = at * vec2(6.0, 8.0) + warp * 0.85;
	float body = noise(p) * 0.74 + noise(p * 2.1) * 0.26;
	return smoothstep(0.22, 0.50, body) * smoothstep(-0.32, 0.38, noise(at * 2.5));
}

float structure_foam(vec2 at, vec2 outward, float distance_to_wall, float pile, float boundary_phase, float energy) {
	float age = fract(-boundary_phase / TAU);
	float burst = smoothstep(0.0, 0.065, age) * (1.0 - smoothstep(0.16, 0.35, age));
	float drift = smoothstep(0.04, 0.67, age);
	float front = mix(0.12, mix(1.17, 0.59, pile), drift);
	float patches = foam_patches(at * 0.78 - outward * front * 0.50);
	float swash = (1.0 - smoothstep(0.08, mix(0.48, 0.29, pile), distance_to_wall))
		* burst * (0.58 + 0.42 * patches);
	float retreat = (1.0 - smoothstep(0.08, 0.32, abs(distance_to_wall - front)))
		* smoothstep(0.05, 0.21, age) * (1.0 - smoothstep(0.28, 0.69, age)) * patches;
	return mix(1.0, 0.66, pile) * energy * (swash * 1.38 + retreat * 0.72);
}

float swash_foam(vec2 at, float cycles, vec2 gradient, float wave_height) {
	vec2 shoreward = normalize(gradient);
	float slope = max(length(gradient), 0.08);
	float age = fract(cycles);
	float excursion = min(0.65, wave_height * 0.48 / slope);
	vec2 source = at - shoreward * (excursion * swash_reach(age));
	float source_depth = v_vertex.y - texture(water_floor, floor_uv_at(source)).r;
	float deposited = smoothstep(-0.06, 0.07, source_depth)
		* (1.0 - smoothstep(wave_height * 0.9, wave_height * 2.1, source_depth));
	// Use one spatial basis so variations in the terrain normal do not
	// rotate and stretch the foam pattern from pixel to pixel.
	vec2 local = in_axes(source, sea_wave_heading);
	vec2 pattern = local + vec2(0.0, mod(floor(cycles), 127.0) * 5.37);
	float recent = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.30, 0.88, age));
	// The previous deposit survives the phase wrap and is swept up again.
	float carried = (1.0 - smoothstep(0.12, 0.39, age)) * 0.48;
	recent = max(recent, smoothstep(0.59, 0.98, age) * 0.48);
	float foam = foam_patches(pattern) * recent;
	foam += foam_patches(local + vec2(0.0, mod(floor(cycles) - 1.0, 127.0) * 5.37)) * carried;
	return foam * deposited;
}

float surf_foam(vec2 at, float phase, float cycles, float bed_depth, float film_depth, float sea,
		float onshore, vec2 gradient, vec2 heading) {
	vec2 local = in_axes(at, sea_wave_heading);
	float wave_height = sea_wave_height * sea;
	float phase_age = fract((0.16 - phase) / TAU);
	float grains = noise(local * vec2(11.0, 17.0));
	float crest_shape = 0.16 + noise(vec2(floor((0.16 - phase) / TAU + 0.5), local.y * 1.35)) * 0.13;
	float crest = smoothstep(0.86, 0.995, cos(phase - crest_shape + grains * 0.11));
	float crest_patches = smoothstep(-0.60, 0.42, noise(vec2(local.x * 1.2, local.y * 4.6)));
	float breaking = surf_breaking(bed_depth, wave_height);

	// Foam left behind drifts more slowly than the swell. Backtrace to the
	// depth where the crest released it, and fade it by time since breaking.
	const float drift = 0.52;
	float age = phase_age * sea_wave_period / (1.0 - drift / (SWELL_SPEED * sea_wave_length_scale));
	vec2 source = at - heading * (age * drift);
	float source_depth = v_vertex.y - texture(water_floor, floor_uv_at(source)).r;
	float lifetime = sea_wave_period * 0.92;
	float remnant = smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(lifetime * 0.36, lifetime, age));
	float trace = remnant * surf_breaking(source_depth, wave_height) * foam_patches(in_axes(source, sea_wave_heading));
	if (bed_depth < wave_height * 2.5 && onshore > 0.0) {
		float near_shore = 1.0 - smoothstep(wave_height * 0.8, wave_height * 2.5, bed_depth);
		trace = mix(trace, swash_foam(at, cycles, gradient, wave_height) * 1.45, near_shore);
	}
	return (crest * breaking * crest_patches * 0.45 + trace * 0.50)
		* smoothstep(0.0, 0.017, film_depth) * onshore * sea * smoothstep(0.015, 0.18, wave_height);
}

vec2 contour_foam(vec2 at, vec4 contour, float clock, float phase, float wave_height, float slope) {
	float front = wash_front(clock, wave_height, slope);
	float age = fract(clock);
	if (sea_wave_calm && (age <= 0.0 || age >= 0.995)) return vec2(0.0);
	float run_back = smoothstep(0.38, 0.90, age);
	float peak = wash_peak(wave_height, slope);
	float ragged = noise(at * 5.6) * 0.075;
	float streaks = 0.36 + 0.64 * foam_patches(vec2(at.x * 0.8, at.y) + vec2(0.0, run_back * 0.4));
	// The breaker bends around the bay. Its white edge thins into the sheet
	// of water that runs up the sand and leaves foam as it drains back.
	float crest = smoothstep(0.55, 0.98, cos(phase + ragged * 2.0));
	if (sea_wave_calm) {
		float travel = abs(contour.x - calm_crest_position(age));
		crest = (1.0 - smoothstep(0.09, 0.58, travel)) * calm_crest_energy(age);
	}
	float break_band = smoothstep(-4.5, -1.8, contour.x)
		* (1.0 - smoothstep(WASH_START - 0.16, WASH_START + 0.10, contour.x));
	float lip_age = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.79, 0.995, age));
	float lip = (1.0 - smoothstep(0.035, 0.17, abs(front - contour.x + ragged))) * lip_age;
	float wake = smoothstep(front + 0.02, front + 0.13, contour.x)
		* (1.0 - smoothstep(peak - 0.06, peak + 0.09, contour.x))
		* smoothstep(-0.12, 0.12, contour.x) * run_back;
	float deposit = wake * (1.0 - smoothstep(0.72, 0.995, age));
	float foam = max(crest * break_band * streaks * 0.67, lip * streaks * 0.94);
	foam = max(foam, deposit * streaks * 0.55);
	return vec2(foam, deposit);
}

float water_bounds_margin(vec2 at) {
	vec2 margin = comparison_half_size - abs(at - comparison_center);
	return min(margin.x, margin.y);
}

float ocean_detail(vec2 at, vec2 camera_at) {
	float near_camera = 1.0 - smoothstep(ocean_detail_range.x, ocean_detail_range.y, distance(at, camera_at));
	// The sampled bed and interaction fields are finite. Fade to deep water before their edges.
	return near_camera * smoothstep(2.0, 14.0, water_bounds_margin(at));
}

void vertex() {
	// Get vertex of flat plane in world coordinates and set world UV
    v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	if (terrain_clipmap) {
		// Geomorph vertex across clipmap LODs
		float scale = MODEL_MATRIX[0][0];
		float inv_scale = 1.0 / scale;
		float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
		float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
		vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
		// For LOD0 morph from a regular grid to an alternating grid to align with LOD1+
		vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ? // LOD0 or not
			// Shift from regular to symmetric
			mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
				round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
				round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
			// Symmetric shift
			vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
		v_vertex.xz -= shift * scale * vertex_lerp;

		// Keep the lake plane level. The wave field only tilts the surface normal.
		v_vertex.y = sea_level;
	}
	UV = v_vertex.xz;
	vec3 draw_position = v_vertex;
	draw_position.y = river_handoff_height(v_vertex.y, river_clipmap_level);
	sea_surface_offset = 0.0;
	sea_draw_offset = 0.0;
	float detail = terrain_clipmap && continuous_ocean ? ocean_detail(UV, INV_VIEW_MATRIX[3].xz) : 1.0;
	if (terrain_clipmap && detail > 0.0) {
		float sea = sea_weight(UV) * (1.0 - channel_sample(UV).a) * (1.0 - river_handoff_nearby(UV));
		if (lake_shore_runup > 0.0 || sea > 0.0) {
			float bed_depth = sea_level - textureLod(water_floor, floor_uv_at(UV), 0.0).r;
			float lake_edge = 1.0 - smoothstep(0.20, 0.65, abs(bed_depth));
			float lift = lake_shore_runup > 0.0 ? SHORE_LIFT : 0.0;
			draw_position.y += lift * lake_edge * (1.0 - channel_sample(UV).a) * (1.0 - sea);
			if (sea > 0.0 && bed_depth >= -SEA_RUNUP_LIMIT) {
				float time = preview_time >= 0.0 ? preview_time : TIME;
				float phase = sea_wave_calm ? 0.0 : sea_phase(UV, time);
				// Shared displacement at ring boundaries. Far crests remain in the fragment normals.
				float near_wave_range = min(24.0, sea_wavelength() * 5.2);
				float geometry_weight = 1.0 - smoothstep(near_wave_range * 0.65, near_wave_range,
					distance(UV, INV_VIEW_MATRIX[3].xz));
				float amplitude = sea_wave_height * 0.5 * geometry_weight;
				vec2 gradient = bed_depth < 2.2 ? shore_gradient(floor_uv_at(UV)) : vec2(0.0);
				float slope = length(gradient);
				vec2 shoreward = gradient / max(slope, 0.001);
				vec2 heading = sea_wave_wrap_coast ? shoreward : sea_wave_heading;
				float onshore = beach_weight(slope) * (sea_wave_wrap_coast ? 1.0 :
					smoothstep(0.05, 0.68, dot(heading, shoreward)));
				vec4 contour = coast_at(UV);
				float coast = coast_weight(contour);
				shoreward = mix(shoreward, contour.yz, coast);
				vec4 solid = marine_contact(UV);
				float wall = contact_weight(solid, slope);
				vec2 exposure_at = UV - shoreward * (0.75 * onshore + coast * max(0.0, contour.x));
				float built = built_contact(solid);
				exposure_at = mix(exposure_at, UV + contact_normal(solid) * 0.85, wall * (1.0 - built));
				float unused_crest;
				vec4 swell = sea_swell(UV, exposure_at, time, contour, unused_crest);
				onshore *= swell.w;
				float runup = 0.0;
				if (sea_wave_calm) {
					if (coast > 0.0) {
						runup = max(0.0, wash_front(wash_clock(UV, contour, time),
							sea_wave_height * onshore, slope)) * slope * coast;
					}
				} else {
					runup = coast > 0.5 ? max(0.0, wash_front(wash_clock(UV, contour, time), sea_wave_height * onshore, slope)) * slope
						: sea_swash(swash_cycle(phase, bed_depth, gradient, heading), sea_wave_height, onshore);
				}
				runup *= 1.0 - wall;
				float height_scale = sea_wave_wrap_coast ? swell_height_scale(contour, bed_depth)
					: smoothstep(0.18, 0.85, bed_depth);
				float offshore = amplitude * swell.x * height_scale;
				if (wall > 0.0 && built > 0.0) {
					float impact_phase;
					vec4 reflected = structure_reflection(UV, solid, time, impact_phase);
					float reflectance = mix(1.08, 0.63, pile_contact(solid));
					offshore += amplitude * wall * reflectance * reflected.w * cos(reflected.x)
						* smoothstep(0.015, 0.16, bed_depth);
				} else if (wall > 0.0) {
					vec2 normal = contact_normal(solid);
					float incidence = contact_incidence(normal, sea_wave_heading);
					if (sea_wave_calm) {
						vec2 boundary = UV - normal * (solid.r * marine_contact_reach);
						incidence = calm_crest_energy(calm_shore_clock(boundary, time));
					}
					vec2 phases = wall_wave_phases(UV, normal, solid.r * marine_contact_reach, incidence, time);
					float standing = amplitude * (0.65 * swell.x + 0.36 * swell.w * incidence * cos(phases.y));
					offshore = mix(offshore, standing * smoothstep(0.01, 0.12, bed_depth), wall);
				}
				float offshore_weight = max(smoothstep(0.08, 0.65, bed_depth), wall);
				sea_surface_offset = mix(runup, offshore, offshore_weight) * sea;
				// Keep the swash mesh over the beach. The fragment's signed film depth
				// still determines which part of it is wet.
				float shore_sheet = 1.0 - smoothstep(0.23, 0.35, abs(bed_depth));
				sea_draw_offset = mix(sea_surface_offset, max(sea_surface_offset, 0.022 - bed_depth),
					shore_sheet * sea * step(0.001, onshore) * (1.0 - wall));
			}
		}
		draw_position.y = mix(v_vertex.y, draw_position.y, detail);
		sea_surface_offset *= detail;
		sea_draw_offset *= detail;
		draw_position.y += sea_draw_offset;
	}
	VERTEX = (VIEW_MATRIX * vec4(draw_position, 1.0)).xyz;
}

//////////////////////////////
// Fragment
//////////////////////////////

uniform vec2 local_wake_center;
uniform int local_inlet_count;
uniform vec2 local_inlets[8];

float local_wake_weight(vec2 at) {
	float strength = 1.0 - smoothstep(18.0, 25.0, distance(at, local_wake_center));
	for (int i = 0; i < local_inlet_count; ++i) {
		strength = max(strength, 1.0 - smoothstep(8.0, 15.0, distance(at, local_inlets[i])));
	}
	return strength;
}

vec2 wake_gradient(vec2 at, float level) {
	float locality = local_wake_weight(at);
	if (locality <= 0.0) return vec2(0.0);
	vec2 cell = (at - wake_grid_origin) / wake_grid_span * (wake_grid_cells - vec2(1.0));
	if (any(lessThan(cell, vec2(1.0))) || any(greaterThanEqual(cell, wake_grid_cells - vec2(2.0)))) {
		return vec2(0.0);
	}
	ivec2 base = ivec2(floor(cell));
	vec2 weight = fract(cell);
	vec2 slope = vec2(0.0);
	for (int y = 0; y < 2; y++) {
		for (int x = 0; x < 2; x++) {
			ivec2 i = base + ivec2(x, y);
			float sample_level = texelFetch(wake_levels, i, 0).r;
			if (abs(sample_level - level) >= 0.18) continue;
			float center = texelFetch(wake_texture, i, 0).r;
			ivec2 left = i - ivec2(1, 0);
			ivec2 right = i + ivec2(1, 0);
			ivec2 up = i - ivec2(0, 1);
			ivec2 down = i + ivec2(0, 1);
			float l = abs(texelFetch(wake_levels, left, 0).r - sample_level) < 0.18 ? texelFetch(wake_texture, left, 0).r : center;
			float r = abs(texelFetch(wake_levels, right, 0).r - sample_level) < 0.18 ? texelFetch(wake_texture, right, 0).r : center;
			float u = abs(texelFetch(wake_levels, up, 0).r - sample_level) < 0.18 ? texelFetch(wake_texture, up, 0).r : center;
			float d = abs(texelFetch(wake_levels, down, 0).r - sample_level) < 0.18 ? texelFetch(wake_texture, down, 0).r : center;
			vec2 w = mix(vec2(1.0) - weight, weight, vec2(float(x), float(y)));
			slope += vec2(r - l, d - u) * w.x * w.y;
		}
	}
	return locality * slope * (0.25 * (wake_grid_cells.x - 1.0) / wake_grid_span.x);
}

float wake_height_at(vec2 at, float level) {
	float locality = local_wake_weight(at);
	if (locality <= 0.0) return 0.0;
	vec2 cell = (at - wake_grid_origin) / wake_grid_span * (wake_grid_cells - vec2(1.0));
	if (any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, wake_grid_cells - vec2(1.0)))) return 0.0;
	ivec2 base = ivec2(floor(cell));
	vec2 weight = fract(cell);
	float height = 0.0;
	for (int y = 0; y < 2; y++) {
		for (int x = 0; x < 2; x++) {
			ivec2 i = base + ivec2(x, y);
			if (abs(texelFetch(wake_levels, i, 0).r - level) >= 0.18) continue;
			vec2 w = mix(1.0 - weight, weight, vec2(float(x), float(y)));
			height += texelFetch(wake_texture, i, 0).r * w.x * w.y;
		}
	}
	return locality * height;
}

float foam_fragments(vec2 sample_at, vec2 direction) {
	float patches = noise(sample_at * 2.1);
	vec2 stretch = direction * 0.05;
	float filaments = 0.50 * noise(sample_at * 10.0)
		+ 0.25 * (noise((sample_at + stretch) * 10.0) + noise((sample_at - stretch) * 10.0));
	return smoothstep(0.20, 0.63, filaments) * smoothstep(-0.37, 0.37, patches);
}

// Both water types use this surface shape. Only the river transports it downstream.
float ripple_height(vec2 at, vec2 cross_stream, float frequency) {
	vec2 span = cross_stream * (0.85 / frequency);
	return 0.52 * noise(at * frequency)
		+ 0.24 * (noise((at + span) * frequency) + noise((at - span) * frequency));
}

vec3 ripple_sample(vec2 at, vec2 cross_stream, float frequency, float step_m) {
	float center = ripple_height(at, cross_stream, frequency);
	return vec3(center,
		ripple_height(at + vec2(step_m, 0.0), cross_stream, frequency) - center,
		ripple_height(at + vec2(0.0, step_m), cross_stream, frequency) - center);
}

vec3 flowing_ripple(vec2 a, vec2 b, vec2 heading, float frequency, float weight) {
	vec2 cross_stream = side_of(heading);
	// Give the two phases independent samples so a fading crest has no duplicate to jump to.
	return mix(ripple_sample(b + vec2(37.4, -12.6), cross_stream, frequency, 0.04),
		ripple_sample(a, cross_stream, frequency, 0.04), weight);
}

vec3 broad_river_ripple(vec2 at, vec2 heading, float speed, float time) {
	// A broad advected wave keeps the current visible after the fine ripple samples stop.
	vec2 wave_axis = heading * 1.76 + side_of(heading) * 1.12;
	float phase = dot(at, wave_axis) - time * (1.76 * speed);
	return vec3(0.09 * sin(phase), wave_axis * (0.15 * cos(phase)));
}

vec3 standing_ripple(vec2 at, float frequency, float time) {
	// Fixed spatial fields oscillate in place. There is no time offset on world coordinates.
	vec3 a = ripple_sample(at, vec2(0.7071, 0.7071), frequency, 0.04);
	vec3 b = ripple_sample(at + vec2(-19.7, 61.3), vec2(-0.7071, 0.7071), frequency, 0.04);
	return 0.68 * (a * cos(time * lake_ripple_rate) + b * sin(time * lake_ripple_rate));
}

vec3 ocean_ripple_sample(vec2 point, bool sample_height) {
	vec2 cell = floor(point);
	vec2 f = fract(point);
	vec2 weight = f * f * (3.0 - 2.0 * f);
	vec2 slope = 6.0 * f * (1.0 - f);
	float a = hash(cell);
	float b = hash(cell + vec2(1.0, 0.0));
	float c = hash(cell + vec2(0.0, 1.0));
	float d = hash(cell + vec2(1.0));
	float height = sample_height ? mix(mix(a, b, weight.x), mix(c, d, weight.x), weight.y) : 0.5;
	vec2 gradient = slope * vec2(mix(b - a, d - c, weight.y), mix(c - a, d - b, weight.x));
	return vec3(height, gradient);
}

vec2 ocean_slope(vec2 at, float time, float fine_visibility, float pixel_span, bool sample_crest, out float ripple_crest) {
	ripple_crest = 0.0;
	if (fine_visibility <= 0.0) return vec2(0.0);
	vec2 wind = sea_wave_heading;
	vec2 sample_at = at - wind * time * (sea_wave_calm ? 0.12 : 0.34);
	float frequency = (sea_wave_calm ? 5.0 : 11.0) / sea_wave_ripple_size;
	// Two oblique bands cancel the grid and keep small glints between swell crests.
	const vec2 a = vec2(0.848, 0.530);
	const vec2 b = vec2(0.549, -0.836);
	vec2 broad = in_axes(sample_at, a) * frequency;
	vec2 fine = in_axes(sample_at, b) * (frequency * 1.72) + vec2(38.0, -24.0);
	float broad_filter = 1.0 - smoothstep(0.32, 0.73, pixel_span * frequency);
	float fine_filter = 1.0 - smoothstep(0.28, 0.69, pixel_span * frequency * 1.72);
	vec3 ripple_a = broad_filter > 0.0 ? ocean_ripple_sample(broad, sample_crest) : vec3(0.5, 0.0, 0.0);
	vec3 ripple_b = fine_filter > 0.0 ? ocean_ripple_sample(fine, sample_crest) : vec3(0.5, 0.0, 0.0);
	float broad_weight = 0.13 * broad_filter;
	float fine_weight = 0.086 * fine_filter;
	if (sample_crest) {
		// Use the high points of the same two ripple bands that tilt the
		// reflection normal. The pixel filters fade unresolved crests.
		float ripple_height = 0.5 + (broad_weight * (ripple_a.x - 0.5)
			+ fine_weight * (ripple_b.x - 0.5)) / (0.13 + 0.086);
		ripple_crest = smoothstep(0.75, 0.93, ripple_height) * fine_visibility;
	}
	return ((a * ripple_a.y + side_of(a) * ripple_a.z) * broad_weight
		+ (b * ripple_b.y + side_of(b) * ripple_b.z) * fine_weight) * fine_visibility;
}

float distant_crest_foam(vec2 at, float time, float pixel_span) {
	vec2 p = in_axes(at - sea_wave_bounds.xy, sea_wave_heading);
	p -= vec2(0.28, 0.09) * time;
	// The noise only cuts gaps and smaller flecks into an existing crest.
	float groups = smoothstep(-0.18, 0.32, noise(p * 0.19 + vec2(6.7, 14.8)));
	if (groups <= 0.0) return 0.0;
	float patches = smoothstep(0.10, 0.70, noise(p * vec2(0.96, 1.32)));
	if (patches <= 0.0) return 0.0;
	float grain = 0.5;
	if (pixel_span < 0.30) {
		grain = smoothstep(-0.36, 0.48, noise(p * vec2(3.6, 5.2) + vec2(12.4, 7.1)));
		grain = mix(grain, 0.5, smoothstep(0.075, 0.30, pixel_span));
	}
	return groups * patches * grain * (1.0 - smoothstep(0.18, 0.63, pixel_span));
}

float ocean_fresnel(vec3 view_world, vec3 normal) {
	return 0.12 + 0.54 * pow(1.0 - clamp(dot(view_world, normal), 0.0, 1.0), 3.0);
}

vec3 ocean_skylight(vec3 view_world, vec3 normal, float fresnel) {
	vec3 reflected = reflect(-view_world, normal);
	return mix(lake_sky_horizon, lake_sky_zenith, smoothstep(0.0, 0.92, reflected.y)) * fresnel;
}

float ocean_glint(vec3 view_world, vec3 normal, float daylight) {
	float alignment = max(0.0, dot(reflect(-view_world, normal), normalize(_light_direction + vec3(0.0001))));
	if (sea_wave_calm) {
		return (0.064 * pow(alignment, 15.0) + 0.13 * pow(alignment, 72.0)) * daylight;
	}
	return (0.075 * pow(alignment, 24.0) + 0.22 * pow(alignment, 102.0)) * daylight;
}

vec3 ocean_body(float depth) {
	return mix(vec3(0.15, 0.37, 0.36), water_color, smoothstep(0.1, 2.3, depth));
}

void fragment() {
	bool extend_ocean = terrain_clipmap && continuous_ocean;
	float margin = water_bounds_margin(UV);
	if (terrain_clipmap && !extend_ocean && margin < 0.0) discard;
	vec2 camera_at = INV_VIEW_MATRIX[3].xz;
	float detail = extend_ocean ? ocean_detail(UV, camera_at) : 1.0;
	vec2 floor_uv = floor_uv_at(UV);
	// Beyond the authored bed, the ocean plane is open water and opaque terrain still writes depth.
	float floor_height = extend_ocean && margin <= 0.0 ? sea_level - visible_depth : texture(water_floor, floor_uv).r;
	float bed_depth = v_vertex.y - floor_height;
	bool inside_clipmap = all(greaterThanEqual(v_vertex.xz, river_clipmap_cutout.xy))
		&& all(lessThan(v_vertex.xz, river_clipmap_cutout.zw));
	bool river_owned = river_owns_surface(UV);
	if (terrain_clipmap && river_owned) discard;
	float outlet_marine = 0.0;
	bool owned_outlet = _receiving_river && _water_ownership_bound;
	if (!terrain_clipmap && inside_clipmap && river_clipmap_level - floor_height > 0.018) {
		float rise = v_vertex.y - river_clipmap_level;
		float handoff_level = max(0.006, ocean_outlet_core);
		if (owned_outlet) {
			if (!river_owned) discard;
			handoff_level = 0.012;
		} else if (rise <= handoff_level) {
			discard;
		}
		if (ocean_outlet_core > 0.0) {
			outlet_marine = 1.0 - smoothstep(handoff_level, handoff_level + 0.28, rise);
		}
	}
	float salt = terrain_clipmap && marine_surface ? 1.0 : outlet_marine;
	vec4 ocean_contour = terrain_clipmap && marine_surface ? coast_at(UV) : vec4(0.0);
	float time = preview_time >= 0.0 ? preview_time : TIME;
	vec2 open_slope = vec2(0.0);
	float ripple_crest = 0.0;
	float pixel_span = max(length(dFdx(UV)), length(dFdy(UV)));
	float distant_depth = floor_height >= 9999.0 ? visible_depth : bed_depth;
	if (extend_ocean) {
		// An RF floor sample at the last terrain texel can interpolate with
		// the no-terrain sentinel. Match the open sea before that boundary.
		distant_depth = mix(visible_depth, clamp(distant_depth, 0.0, visible_depth),
			smoothstep(0.8, 5.0, margin));
	}
	float foam_water = 0.0;
	if (sea_wave_calm && sea_wave_crest_foam > 0.0 && salt > 0.0) {
		foam_water = smoothstep(0.25, 1.4, distant_depth)
			* (1.0 - coast_validity(ocean_contour) * smoothstep(-13.0, -6.0, ocean_contour.x));
	}
	float near_foam_weight = 0.0;
	if (salt > 0.0 || detail < 1.0) {
		float camera_distance = distance(UV, camera_at);
		float fine_visibility = 1.0 - smoothstep(sea_wave_calm ? 55.0 : 38.0,
			sea_wave_calm ? 220.0 : 100.0, camera_distance);
		if (foam_water > 0.0) {
			// Replace the ripple-scale caps before they shrink below a pixel.
			float camera_height = INV_VIEW_MATRIX[3].y - v_vertex.y;
			float distance_squared = camera_distance * camera_distance + camera_height * camera_height;
			near_foam_weight = 1.0 - smoothstep(14.0 * 14.0, 32.0 * 32.0, distance_squared);
		}
		open_slope = ocean_slope(UV, time, fine_visibility, pixel_span,
			near_foam_weight > 0.0, ripple_crest) * (sea_wave_calm ? 0.52 : 1.0);
	}
	if (ember_nature_preview && (salt > 0.0 || detail < 1.0))
		open_slope = open_slope * 0.78 + ember_nature_ripple(UV, ember_nature_phase(time), pixel_span);
	vec3 view_world = mat3(INV_VIEW_MATRIX) * VIEW;

	// Both LODs use the same ocean optics and world-space wave field.
	vec3 distant_normal = vec3(0.0, 1.0, 0.0);
	float distant_fresnel = 0.0;
	float distant_alpha = 0.0;
	float offshore_crest = 0.0;
	vec4 distant_swell = vec4(0.0);
	float distant_crest = 0.0;
	if (detail < 1.0) {
		vec2 distant_slope = open_slope;
		float far_swell = terrain_clipmap ? sea_weight(UV) : 0.0;
		if (far_swell > 0.0) {
			float wavelength = sea_wavelength();
			float visible_wavelength = sea_wave_calm ? max(wavelength, 18.0) : wavelength;
			float visibility = 1.0 - smoothstep(0.14, 0.55, pixel_span / visible_wavelength);
			float height_scale = 0.12;
			if (sea_wave_wrap_coast) {
				height_scale = 0.50 * swell_height_scale(ocean_contour, distant_depth);
			}
			distant_swell = sea_swell(UV, UV, time, ocean_contour, distant_crest);
			offshore_crest = distant_crest * far_swell * visibility;
			distant_slope += distant_swell.yz * (TAU / wavelength) * sea_wave_height * height_scale * far_swell * visibility;
		}
		distant_normal = normalize(vec3(-distant_slope.x, 1.0, -distant_slope.y));
		distant_fresnel = ocean_fresnel(view_world, distant_normal);
		float bed_coverage = smoothstep(0.018, 0.18, distant_depth) * smoothstep(0.018, 0.047, distant_depth);
		// At the last bed texels rely on depth testing; filtering the no-terrain sentinel
		// would otherwise open a thin strip of dry pixels at the region boundary.
		distant_alpha = mix(1.0, bed_coverage, smoothstep(1.0, 3.0, margin));
	}

	NORMAL = mat3(VIEW_MATRIX) * distant_normal;
	ALBEDO = water_color;
	ALPHA = 0.0;
	EMISSION = vec3(0.0);
	float daytime = smoothstep(0.0, 0.1, _light_direction.y);
	float sky_sunlit_share = (1.0 - shadow_reflection) * daytime;
	float highlight_sunlit_share = (1.0 - 0.32 * min(shadow_reflection / 0.74, 1.0)) * daytime;
	direct_water_glint = 0.0;
	sunlit_surface_detail = vec3(0.0);
	ROUGHNESS = mix(0.19, 0.8, distant_fresnel) * daytime;
	SPECULAR = clamp(specular * distant_fresnel - 0.5 * (1.0 - daytime), 0.04, 0.30);

	if (detail > 0.0) {
		vec2 flow_at = (UV - flow_origin) / flow_span;
		vec4 channel = channel_sample(UV);
		float sea = terrain_clipmap ? sea_weight(UV) * (1.0 - channel.a) : 0.0;
		float sea_film_depth = bed_depth + sea_surface_offset;
		float surf_optics = mix(1.0, smoothstep(0.04, 0.29, sea_film_depth), sea);
		float shore_limit = terrain_clipmap && lake_shore_runup > 0.0 ? -SHORE_LIFT : 0.018;
		if (sea > 0.0) shore_limit = min(shore_limit, -SEA_RUNUP_LIMIT * sea);
		if (!vertical_banks && bed_depth <= shore_limit && detail >= 1.0) discard;
		if (vertical_banks || bed_depth > shore_limit) {
			float marine_depth = max(0.0, sea_level - floor_height);
			float transmission = 1.0 - smoothstep(0.12, 1.10, marine_depth);
			// Deep sea uses an opaque water color; the screen does not contribute there.
			bool needs_background = salt < 1.0 || transmission > 0.0;
			float depth_raw = 0.0;
			vec3 view_pos = vec3(0.0);
			float floor_world_y = 0.0;
			float water_depth = 0.0;
			if (vertical_banks || needs_background) {
				depth_raw = textureLod(depth_texture, SCREEN_UV, 0.0).r;
				vec4 clip_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
				view_pos = clip_pos.xyz / clip_pos.w;
				floor_world_y = (INV_VIEW_MATRIX * vec4(view_pos, 1.0)).y;
				water_depth = max(0.0, v_vertex.y + sea_draw_offset - floor_world_y);
			}
			float authored_depth = vertical_banks ? water_depth : max(0.0, bed_depth);
			vec2 base_stream = channel.rg;
			float speed_m = length(base_stream);
			float lake_transition = texture(lake_transition_texture, flow_at).r;
			float river_mix = river_surface ? mix(1.0, channel.a, max(lake_transition, outlet_marine)) : channel.a;
			float open_sea = salt * (1.0 - river_mix);
			vec2 heading = speed_m > 0.001 ? base_stream / speed_m : vec2(1.0, 0.0);
			float mouth_blend = 0.0;
			for (int i = 0; i < 4; i++) {
				vec4 mouth = river_mouths[i];
				if (dot(mouth.zw, mouth.zw) < 0.5) continue;
				vec2 local_mouth = in_axes(UV - mouth.xy, mouth.zw);
				float half_width = river_mouth_widths[i] * 0.5;
				float lateral = 1.0 - smoothstep(half_width * 0.90, half_width * 1.50, abs(local_mouth.y));
				float reach = local_mouth.x > 0.0 ? 4.2 : 5.5;
				float longitudinal = 1.0 - smoothstep(0.30, max(reach, half_width * 2.0), abs(local_mouth.x));
				mouth_blend = max(mouth_blend, lateral * longitudinal);
			}
			// Match compositing across the excavated opening where both meshes meet.
			authored_depth = mix(authored_depth, max(0.0, v_vertex.y - floor_height), mouth_blend);
			vec2 stream = stream_at(UV);
			const float flow_period = 1.15;
			float swell_phase = sea > 0.0 && !sea_wave_calm ? sea_phase(UV, time) : 0.0;
			float swell_amplitude = sea_wave_height * 0.5 * sea;
			vec2 coast_gradient = (sea > 0.0 && bed_depth < 2.2) ? shore_gradient(floor_uv) : vec2(0.0);
			vec4 contour = sea > 0.0 ? ocean_contour : vec4(0.0);
			float sea_height_scale = sea_wave_wrap_coast ? swell_height_scale(contour, bed_depth)
				: mix(1.22, 0.64, smoothstep(0.30, 2.2, bed_depth)) * smoothstep(0.015, 0.28, bed_depth);
			float coast = coast_weight(contour);
			vec2 shoreward = mix(coast_gradient / max(length(coast_gradient), 0.001), contour.yz, coast);
			vec4 solid = sea > 0.0 ? marine_contact(UV) : vec4(1.0, 0.5, 0.5, 0.0);
			float distance_to_solid = solid.r * marine_contact_reach;
			vec2 outward = contact_normal(solid);
			float incident = contact_incidence(outward, sea_wave_heading);
			float wall_contact = contact_weight(solid, length(coast_gradient));
			if (sea_wave_calm && wall_contact > 0.0) {
				incident = calm_crest_energy(calm_shore_clock(UV - outward * distance_to_solid, time));
			}
			float built = built_contact(solid);
			float pile = pile_contact(solid);
			vec2 exposure_at = UV - shoreward * (0.75 * beach_weight(length(coast_gradient)) + coast * max(0.0, contour.x));
			exposure_at = mix(exposure_at, UV + outward * 0.85, wall_contact * (1.0 - built));
			vec4 swell = vec4(0.0);
			if (sea > 0.0) {
				float near_crest;
				// Calm swell samples the same position and contour in both LODs.
				if (sea_wave_calm && detail < 1.0) {
					swell = distant_swell;
					near_crest = distant_crest;
				} else {
					swell = sea_swell(UV, exposure_at, time, contour, near_crest);
				}
				offshore_crest = mix(offshore_crest, near_crest * sea, detail);
			}
			vec2 wall_phases = vec2(0.0);
			vec4 reflected = vec4(0.0);
			float boundary_phase = 0.0;
			if (wall_contact > 0.0 && built > 0.0) {
				reflected = structure_reflection(UV, solid, time, boundary_phase);
			} else if (wall_contact > 0.0) {
				wall_phases = wall_wave_phases(UV, outward, distance_to_solid, incident, time);
			}
			float phase = fract(time / flow_period);
			float alternate = fract(phase + 0.5);
			float phase_mix = 1.0 - abs(2.0 * phase - 1.0);
			vec2 flow_uv_a = backtrace(UV, stream, phase * flow_period);
			vec2 flow_uv_b = backtrace(UV, stream, alternate * flow_period);
			float depth_response = smoothstep(0.04, mix(0.60, 0.32, lake_transition * river_mix), authored_depth);
			float ripple_frequency = 11.0 / ripple_size;
			vec3 lake_ripple = vec3(0.0);
			if (river_mix < 1.0 && open_sea < 1.0)
				lake_ripple = standing_ripple(UV, 11.0 / lake_ripple_size, time) * lake_ripple_strength;
			float wave_strength = river_wave_strength * smoothstep(0.03, 1.45, speed_m)
				* smoothstep(0.07, 0.26, authored_depth);
			float river_detail = 1.0;
			if (river_detail_range.y > river_detail_range.x && river_mix > 0.0) {
				float view_distance = distance(v_vertex, CAMERA_POSITION_WORLD);
				river_detail = 1.0 - smoothstep(river_detail_range.x, river_detail_range.y, view_distance);
				// Use the same rule on the channel and on its receiving water.
				river_detail = mix(river_detail, 1.0, max(salt, mouth_blend));
			}
			vec3 river_ripple = vec3(0.0);
			if (river_mix > 0.0 && speed_m > 0.001) {
				if (river_detail < 1.0) {
					river_ripple = broad_river_ripple(UV, heading, speed_m, time);
				}
				if (river_detail > 0.0) {
					vec3 close_ripple = flowing_ripple(flow_uv_a, flow_uv_b, heading, ripple_frequency, phase_mix);
					river_ripple = mix(river_ripple, close_ripple, river_detail);
				}
			}
			vec2 surface_slope = mix(lake_ripple.yz * 0.14,
				river_ripple.yz * (0.15 + wave_strength * 0.10), river_mix) * depth_response;
			surface_slope = mix(surface_slope, open_slope, open_sea);
			if (ember_nature_preview && open_sea < 1.0) {
				surface_slope += ember_nature_ripple(UV, ember_nature_phase(time), pixel_span)
					* mix(0.46, 0.16, river_mix) * (1.0 - open_sea) * depth_response;
			}
			if (sea > 0.0) {
				float k = TAU / sea_wavelength();
				float wave = swell_amplitude * sea_height_scale;
				vec2 arriving = swell.yz * (wave * k);
				float contact_wave = swell_amplitude * smoothstep(0.015, 0.16, bed_depth) * k;
				vec2 wall_waves = contact_wave * (0.65 * swell.yz - outward * 0.36 * swell.w * incident * sin(wall_phases.y));
				surface_slope += mix(arriving, wall_waves, wall_contact * (1.0 - built));
				surface_slope -= reflected.yz * sin(reflected.x) * wall_contact * contact_wave * mix(1.08, 0.63, pile);
			}
			surface_slope *= surf_optics;
			vec2 current_slope = vec2(0.0);
			float obstacle_foam = 0.0;
			for (int i = 0; i < 8; i++) {
				vec4 obstacle = flow_obstacles[i];
				if (obstacle.z <= 0.0 || abs(obstacle.w - v_vertex.y) > flow_obstacle_foam[i].z) continue;
				vec4 shape = flow_obstacle_shapes[i];
				vec2 foam = flow_obstacle_foam[i].xy;
				vec2 offset = UV - obstacle.xy;
				float limit = max(shape.x, shape.y) + max(obstacle.z, foam.y);
				if (dot(offset, offset) > limit * limit) continue;
				vec2 heading = channel_velocity(obstacle.xy);
				float speed = length(heading);
				if (speed < 0.04) continue;
				heading /= speed;
				vec2 side = side_of(heading);
				float along = dot(offset, heading);
				float across = dot(offset, side);
				vec2 local = in_axes(offset, shape.zw);
				float edge = edge_distance(local, shape.xy);
				float width = length(in_axes(side, shape.zw) * shape.xy);
				float nose = length(in_axes(heading, shape.zw) * shape.xy);
				float front = 1.0 - smoothstep(-nose * 0.45, nose * 0.18, along);
				float outside = smoothstep(-0.012, 0.014, edge);
				float grain = mix(noise(flow_uv_b * 24.0), noise(flow_uv_a * 24.0), phase_mix);
				float patches = smoothstep(-0.42, 0.57, grain);
				float crest = exp(-square((edge - 0.022 - grain * 0.012) / 0.027)) * front * outside;
				float tail = 0.0;
				if (foam.y > 0.0) {
					float wake_progress = clamp(along / foam.y, 0.0, 1.0);
					float center = width * mix(1.02, 0.55, wake_progress);
					center += 0.026 * grain;
					tail = exp(-square((abs(across) - center) / mix(0.031, 0.071, wake_progress)))
						* smoothstep(0.0, nose * 0.8, along) * (1.0 - smoothstep(0.12, 1.0, wake_progress))
						* outside;
				}
				float wave_range = min(0.15, obstacle.z);
				float bow_wave = sin(edge * 65.0 + grain * 0.30)
					* (1.0 - smoothstep(0.015, wave_range, edge)) * front * outside;
				current_slope += normalize(offset + vec2(0.00001)) * bow_wave * 0.036;
				obstacle_foam = max(obstacle_foam, foam.x * (0.80 * crest + 0.61 * tail)
					* patches * smoothstep(0.04, 0.55, speed));
			}
			vec2 wave_slope = vec2(0.0);
			if (wake_strength > 0.0) {
				wave_slope = wake_gradient(UV, v_vertex.y) * wake_strength
					* smoothstep(0.018, 0.26, authored_depth);
			}
			// The bow wave is attached to the current contact. The height field carries the wake.
			vec2 from_body = v_vertex.xz - contact_position;
			vec2 side = vec2(-contact_heading.y, contact_heading.x);
			vec2 bow = vec2(dot(from_body, side), dot(from_body, contact_heading));
			vec2 contact_size = mix(vec2(0.58, 0.51), vec2(0.40, 0.36), contact_flow);
			vec2 stretched = bow / contact_size;
			float radius = length(stretched);
			float edge = (radius - 1.0) * 4.2;
			float crest = exp(-edge * edge);
			float front = smoothstep(-0.16, mix(0.38, 0.25, contact_flow), bow.y);
			float contact = contact_strength * (1.0 - smoothstep(0.08, 0.20, abs(contact_level - v_vertex.y)))
				* smoothstep(0.025, 0.16, authored_depth);
			vec2 radial = stretched / max(radius, 0.001) / contact_size;
			vec2 bow_slope = -2.0 * edge * 4.2 * crest * radial * front * contact * 0.026;
			vec2 contact_slope = side * bow_slope.x + contact_heading * bow_slope.y;
			float body_crest = crest * front * contact;
			if (contact_flow > 0.0 && contact > 0.0) {
				// Two short waves open downstream in the frame of the moving body.
				float downstream = -bow.y;
				float spread = 0.23 + 0.36 * downstream;
				float arm_distance = abs(bow.x) - spread;
				float envelope = smoothstep(0.08, 0.29, downstream) * (1.0 - smoothstep(0.42, 1.25, downstream));
				float arm_phase = arm_distance * 37.0 + (preview_time >= 0.0 ? preview_time : TIME) * 2.2;
				float arm = exp(-square(arm_distance * 12.0)) * envelope * contact * contact_flow;
				contact_slope += side * sign(bow.x) * sin(arm_phase) * arm * 0.038;
				body_crest += arm * (0.5 + 0.5 * cos(arm_phase)) * 0.48;
			}
			vec2 total_slope = wave_slope * mix(3.4, 4.2, river_mix) + contact_slope + current_slope;
			vec3 interaction_normal = vec3(-total_slope.x, 0.0, -total_slope.y);
			vec3 world_normal = normalize(vec3(-surface_slope.x, 1.0, -surface_slope.y) + interaction_normal);
			NORMAL = mat3(VIEW_MATRIX) * world_normal;

			// Horizon mask: 1.0 when light is above horizon w/ fade at edge
			float daytime_mask = smoothstep(0., .1, _light_direction.y);

			// Reflections
			float cos_theta = max(0.0, dot(NORMAL, VIEW)); // 1.0 when perpendicular (looking straight down), ~0.0 grazing
			float fresnel_base = pow(1.0 - cos_theta, fresnel_power); // high at grazing, low straight down
			float fresnel = clamp(fresnel_scale * fresnel_base, 0.0, 1.0);
			ROUGHNESS = mix(0.19, 0.8, fresnel) * daytime_mask;
			SPECULAR = specular * fresnel;
			SPECULAR = clamp(SPECULAR - 0.5 * (1.0 - daytime_mask), 0.04, 0.30); // Mask far distance when sun is below horizon
			SPECULAR *= surf_optics;

			// Shore mask: 1.0 near the shore line
			float shore_mask = 1.0 - smoothstep(0.045, 0.26, authored_depth);
			float shore_motion = lake_ripple.x * 0.023 * (1.0 - river_mix) * (1.0 - mouth_blend);
			float wet_edge = 0.0;
			float sea_foam = 0.0;
			float shore_deposit = 0.0;
			if (coast > 0.0) {
				float slope = max(length(coast_gradient), 0.08);
				float wash = sea * swell.w * beach_weight(slope) * (1.0 - wall_contact);
				if (wash > 0.01) {
					float height = sea_wave_height * wash;
					float coast_time = wash_clock(UV, contour, time);
					float beach_phase = sea_wave_calm ? 0.0 : refracted_phase(UV, sea_wave_heading, time, contour).x;
					float front = wash_front(coast_time, height, slope);
					float film = (front - contour.x) * slope;
					sea_film_depth = mix(sea_film_depth, max(bed_depth, film),
						coast * smoothstep(-1.2, -0.28, contour.x) * (1.0 - wall_contact));
					vec2 foam = contour_foam(UV, contour, coast_time, beach_phase, height, slope);
					sea_foam = foam.x * coast * wash * smoothstep(0.035, 0.16, sea_wave_height);
					shore_deposit = foam.y * coast * wash;
				}
			}
			float surf_depth = sea_wave_height * sea * 5.0 + SWELL_SPEED * 0.1;
			if (terrain_clipmap && (lake_shore_runup > 0.0 || sea > 0.0) && bed_depth < max(0.16, surf_depth)) {
				vec2 uphill = sea_wave_wrap_coast && sea > 0.0 && bed_depth < 2.2 ? coast_gradient : shore_gradient(floor_uv);
				float slope = length(uphill);
				float beach = beach_weight(slope);
				float wave = 0.0;
				if (beach > 0.0 && wake_strength > 0.0) {
					vec2 offshore = -normalize(uphill);
					float reach = clamp((0.12 - bed_depth) / slope, 0.18, 1.0);
					wave = wake_height_at(UV + offshore * reach, v_vertex.y) * wake_strength;
				}
				float runup = clamp(shore_motion * 0.48 + 0.042 * tanh(wave * 200.0), -0.028, 0.048)
					* beach * lake_shore_runup * (1.0 - river_mix);
				if (sea > 0.0 && beach > 0.0 && !sea_wave_calm) {
					vec2 heading = sea_wave_wrap_coast ? uphill / slope : sea_wave_heading;
					float onshore = beach * (sea_wave_wrap_coast ? 1.0 : smoothstep(0.05, 0.68, dot(heading, uphill / slope)));
					float cycles = swash_cycle(swell_phase, bed_depth, uphill, heading);
					sea_foam = max(sea_foam, (1.0 - coast) * swell.w
						* surf_foam(UV, swell_phase, cycles, bed_depth, sea_film_depth, sea, onshore, uphill, heading));
				}
				float film_depth = mix(bed_depth + runup, sea_film_depth, sea);
				wet_edge = smoothstep(0.0, 0.024, film_depth) * (1.0 - smoothstep(0.025, 0.14, bed_depth))
					* beach * (1.0 - river_mix) * mix(lake_shore_runup, 1.0, sea);
			}
			if (sea > 0.0 && wall_contact > 0.0 && built > 0.0) {
				float splash = structure_foam(UV, outward, distance_to_solid, pile, boundary_phase, reflected.w)
					* wall_contact * smoothstep(0.012, 0.11, sea_film_depth)
					* smoothstep(0.02, 0.19, sea_wave_height * sea);
				sea_foam = max(sea_foam * (1.0 - wall_contact * 0.65), clamp(splash, 0.0, 0.88));
			} else if (sea > 0.0 && wall_contact > 0.0) {
				float impact_phase = smoothstep(0.12, 0.88, cos(wall_phases.x - 0.23));
				float foam_trail = smoothstep(0.34, 0.9, cos(wall_phases.y - 0.78));
				float broken_foam = foam_patches(UV * 0.64 - outward * foam_trail * 0.35);
				float edge_foam = (1.0 - smoothstep(0.08, 0.54, distance_to_solid))
					* (0.12 + 0.49 * impact_phase) * (0.45 + 0.55 * broken_foam);
				float wash_foam = foam_trail * broken_foam * 0.25
					* (1.0 - smoothstep(0.25, 1.22, distance_to_solid));
				float impact = wall_contact * swell.w * mix(0.14, 1.0, incident) * (edge_foam + wash_foam)
					* smoothstep(0.012, 0.11, sea_film_depth) * smoothstep(0.02, 0.19, sea_wave_height * sea);
				sea_foam = max(sea_foam * (1.0 - wall_contact * 0.65), impact);
			}
			ALPHA = !vertical_banks ? smoothstep(0.018, 0.18, authored_depth + shore_motion * shore_mask)
				* smoothstep(0.018, 0.047, authored_depth) : 1.0;
			ALPHA = mix(ALPHA, smoothstep(0.0, 0.095, sea_film_depth), sea);
			ALPHA = max(ALPHA, wet_edge * mix(0.38, 0.57, sea));
			ALPHA = max(ALPHA, max(shore_deposit * 0.31, sea_foam * 0.75)) * (owned_outlet ? 1.0 : 1.0 - outlet_marine);
			if (ALPHA < 0.001 && detail >= 1.0) discard;

			ALBEDO = water_color;

			vec3 background_color = water_color;
			if (needs_background) {
				// Offset only by the tilt relative to flat water, in view coordinates.
				vec2 flat_normal = (mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0)).xy;
				vec2 refract_offset = (NORMAL.xy - flat_normal) * refraction_strength;
				refract_offset *= smoothstep(0.05, 0.55, authored_depth) * mix(1.0, 0.38, river_mix) * (1.0 - 0.65 * mouth_blend);
				refract_offset *= surf_optics * mix(1.0, 0.30, salt);
				vec2 refract_uv = clamp(SCREEN_UV + refract_offset, vec2(0.001), vec2(0.999));

				float bent_depth = textureLod(depth_texture, refract_uv, 0.0).r;
				vec4 bent_clip = INV_PROJECTION_MATRIX * vec4(refract_uv * 2.0 - 1.0, bent_depth, 1.0);
				vec3 bent_view = bent_clip.xyz / bent_clip.w;
				vec3 bent_world = (INV_VIEW_MATRIX * vec4(bent_view, 1.0)).xyz;
				float refraction_mask = smoothstep(0.035, 0.24, v_vertex.y - bent_world.y)
					* (1.0 - smoothstep(0.16, 0.70, abs(floor_world_y - bent_world.y)));
				background_color = mix(texture(screen_texture, SCREEN_UV).rgb,
					texture(screen_texture, refract_uv).rgb, refraction_mask);
			}
			if (salt < 1.0) {
				// Depth fade based on vertical depth, with curve
				// The minimum amount helps to avoid ghosting around the player under the water
				float optical_depth = water_depth;
				if (river_surface && !vertical_banks && depth_raw > 0.000001 && water_depth > 0.0) {
					float ray_depth = min(length(VERTEX - view_pos), visible_depth);
					float grazing = 1.0 - smoothstep(0.16, 0.64, abs(view_world.y));
					optical_depth = mix(water_depth, max(water_depth, ray_depth), grazing * (1.0 - salt));
				}
				float normalized_depth = optical_depth / visible_depth;
				float depth_fade = pow(clamp(normalized_depth, 0.0, 1.0), depth_curve);
				ALBEDO = mix(background_color, ALBEDO, depth_fade);
			}
			float mouth_optics = mouth_blend * smoothstep(0.035, 0.32, authored_depth);
			vec3 salt_color = mix(ocean_body(marine_depth), background_color, transmission);
			ALBEDO = mix(ALBEDO, salt_color, salt);
			vec3 mouth_tone = mix(water_color, vec3(0.25), 0.64);
			ALBEDO = mix(ALBEDO, mouth_tone, mouth_optics * 0.82);
			ALBEDO *= 1.0 - wet_edge * 0.24 - shore_deposit * 0.17;
			if (ember_nature_preview && authored_depth < 1.75 && water_depth > 0.0) {
				vec2 bed_at = (INV_VIEW_MATRIX * vec4(view_pos, 1.0)).xz;
				float focus = ember_nature_caustic(bed_at, ember_nature_phase(time), authored_depth, pixel_span);
				ALBEDO += vec3(0.20, 0.32, 0.27) * focus * (1.0 - salt * 0.31);
			}
			if (sea > 0.0) {
				float swell_shading = (swell.x * 0.014 + dot(swell.yz, sea_wave_heading) * 0.019)
					* mix(1.0, 0.50, smoothstep(0.4, 2.8, bed_depth));
				ALBEDO *= 1.0 + swell_shading * smoothstep(0.05, 0.40, bed_depth)
					* clamp(swell_amplitude * sea_height_scale / 0.12, 0.0, 1.5);
			}
			vec3 sky_direction = reflect(-view_world, world_normal);
			vec3 sky_tone = mix(lake_sky_horizon, lake_sky_zenith, smoothstep(0.0, 0.95, sky_direction.y));
			float wake_light = clamp(dot(interaction_normal.xz, normalize(_light_direction.xz + vec2(0.001))) * 1.8, -0.065, 0.105);
			if (contact_flow > 0.0) ALBEDO = mix(ALBEDO, vec3(0.72, 0.82, 0.86), min(0.28, body_crest * 0.35 * contact_flow));
			float glint = 0.0;
			if (salt < 1.0) {
				float glint_frequency = 18.0 / ripple_size;
				vec2 lake_glint = vec2(0.0);
				if (river_mix < 1.0 && open_sea < 1.0) {
					lake_glint = (lake_ripple.yz * 0.60 + standing_ripple(UV, 18.0 / lake_ripple_size, time).yz * lake_ripple_strength * 0.40) * 0.30;
				}
				vec2 river_glint = vec2(0.0);
				if (river_mix > 0.0 && speed_m > 0.001) {
					vec2 fine_ripple = river_ripple.yz;
					if (river_detail > 0.0) {
						vec3 close_glint = flowing_ripple(flow_uv_a, flow_uv_b, heading, glint_frequency, phase_mix);
						fine_ripple = mix(fine_ripple, close_glint.yz, river_detail);
					}
					river_glint = (river_ripple.yz * 0.60 + fine_ripple * 0.40) * (0.42 + wave_strength * 0.13);
				}
				vec2 glint_slope = mix(lake_glint, river_glint, river_mix) * depth_response;
				vec3 reflection_normal = normalize(vec3(-glint_slope.x, 1.0, -glint_slope.y) + interaction_normal);
				vec3 glint_normal = normalize(mix(vec3(0.0, 1.0, 0.0), reflection_normal,
					1.38 + 1.05 * smoothstep(0.08, 0.48, authored_depth)));
				vec3 light_direction = normalize(_light_direction + vec3(0.0001));
				float sun_alignment = max(dot(reflect(-view_world, glint_normal), light_direction), 0.0);
				glint = (0.31 * pow(sun_alignment, mix(560.0, 760.0, river_mix))
					+ 0.037 * pow(sun_alignment, mix(220.0, 310.0, river_mix)))
					* mix(0.48, 1.0, river_mix) * daytime_mask * smoothstep(mix(0.12, 0.055, lake_transition * river_mix), 0.55, authored_depth);
			}
			float shore_light = exp(-square((authored_depth - 0.105 + shore_motion) * 19.0)) * 0.018 * (1.0 - lake_transition * 0.65);
			vec3 inland_reflection = sky_tone * (0.07 + 0.10 * fresnel);
			float sea_fresnel = ocean_fresnel(view_world, world_normal);
			vec3 marine_reflection = ocean_skylight(view_world, world_normal, sea_fresnel);
			vec3 marine_glint_normal = normalize(world_normal + vec3(-open_slope.x, 0.0, -open_slope.y) * 0.85 * surf_optics);
			direct_water_glint = mix(glint * surf_optics, ocean_glint(view_world, marine_glint_normal, daytime_mask), salt);
			ALBEDO *= 1.0 - salt * sea_fresnel;
			if (salt > 0.0) {
				// The explicit sun and sky share one normal and one energy split.
				SPECULAR *= 1.0 - salt;
				ROUGHNESS = mix(ROUGHNESS, 0.32, salt);
			}
			vec3 sky_reflection = mix(inland_reflection, marine_reflection, salt);
			if (ember_nature_preview) {
				vec4 mirror = ember_nature_reflection(v_vertex, world_normal, CAMERA_POSITION_WORLD);
				sky_reflection = mix(sky_reflection, mirror.rgb * 0.71,
					mirror.a * (0.26 + 0.61 * ocean_fresnel(view_world, world_normal)));
			}
			vec3 surface_highlight = sky_tone * (wake_light + shore_light
				+ max(0.0, river_ripple.x) * wave_strength * 0.19 * river_mix
				+ body_crest * mix(0.035, 0.22, contact_flow));

			if (river_detail > 0.0 && river_foam_strength > 0.0 && river_mix > 0.0) {
				// Air entrainment is strongest at shallow riffles and where nearby currents disagree.
				vec2 direction = base_stream / max(speed_m, 0.001);
				vec2 across_stream = side_of(direction) * 0.36;
				float shear = length(channel_velocity(UV + across_stream) - channel_velocity(UV - across_stream));
				float riffle = smoothstep(0.065, 0.22, authored_depth)
					* (1.0 - smoothstep(0.28, 0.78, authored_depth));
				float turbulence = max(riffle * 0.80, smoothstep(0.10, 0.65, shear));
				float fast_water = smoothstep(0.30, 1.03, speed_m);
				float flecks = mix(foam_fragments(flow_uv_b, direction), foam_fragments(flow_uv_a, direction), phase_mix);
				float open_water = smoothstep(0.08, 0.22, authored_depth);
				// The lake can carry foam out of the throat, but the broad current fan
				// does not generate a second ribbon of foam over the lake.
				float throat = 1.0 - lake_transition;
				float lake_foam_fade = mix(0.10, 1.0, throat * throat);
				float river_foam = river_foam_strength * fast_water * (0.14 + turbulence * 0.86)
					* flecks * open_water * river_mix * lake_foam_fade;
				obstacle_foam = max(obstacle_foam, river_foam * river_detail);
			}
			obstacle_foam *= smoothstep(0.045, 0.25, authored_depth);
			ALBEDO = mix(ALBEDO, vec3(0.79, 0.88, 0.89), obstacle_foam);
			ALBEDO = mix(ALBEDO, vec3(0.78, 0.86, 0.83), sea_foam);
			surface_highlight += vec3(0.18, 0.24, 0.24) * obstacle_foam + vec3(0.10, 0.13, 0.12) * sea_foam;
			// The reserved share is restored by directional light wherever the water receives sunlight.
			sunlit_surface_detail = sky_reflection * sky_sunlit_share
				+ max(vec3(0.0), surface_highlight) * highlight_sunlit_share;
			EMISSION = sky_reflection + surface_highlight - sunlit_surface_detail;
		}
	}

	if (detail < 1.0) {
		vec3 far_normal = mat3(VIEW_MATRIX) * distant_normal;
		vec3 far_emission = ocean_skylight(view_world, distant_normal, distant_fresnel);
		vec3 far_color = ocean_body(max(0.0, distant_depth)) * (1.0 - distant_fresnel);
		// Blend coverage before color so an invisible shore pixel doesn't tint the transition.
		float near_coverage = ALPHA * detail;
		ALPHA = near_coverage + distant_alpha * (1.0 - detail);
		float near_mix = near_coverage / max(ALPHA, 0.001);
		NORMAL = normalize(mix(far_normal, NORMAL, near_mix));
		ALBEDO = mix(far_color, ALBEDO, near_mix);
		vec3 far_sunlit_detail = far_emission * sky_sunlit_share;
		EMISSION = mix(far_emission - far_sunlit_detail, EMISSION, near_mix);
		sunlit_surface_detail = mix(far_sunlit_detail, sunlit_surface_detail, near_mix);
		ROUGHNESS = mix(0.32, ROUGHNESS, near_mix);
		SPECULAR *= near_mix;
		direct_water_glint = mix(ocean_glint(view_world, distant_normal, daytime), direct_water_glint, near_mix);
	}
	if (ALPHA < 0.001) discard;
	if (foam_water > 0.0 && offshore_crest > 0.0) {
		float distant_foam = 0.0;
		if (near_foam_weight < 1.0 && pixel_span < 0.63) {
			distant_foam = distant_crest_foam(UV, time, pixel_span);
		}
		float cap = mix(distant_foam, ripple_crest, near_foam_weight)
			* offshore_crest * foam_water * salt * sea_wave_crest_foam
			* smoothstep(0.035, 0.16, sea_wave_height);
		ALBEDO = mix(ALBEDO, vec3(0.83, 0.90, 0.88), cap * 0.62);
		sunlit_surface_detail += vec3(0.10, 0.14, 0.15) * cap * daytime;
	}
	TANGENT = normalize(cross(NORMAL, VIEW_MATRIX[2].xyz));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void light() {
	float illumination = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * (illumination / PI);
	if (LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * _light_direction) > 0.99) {
		vec3 sun_irradiance = LIGHT_COLOR / PI;
		float sun_strength = clamp(dot(sun_irradiance, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
		SPECULAR_LIGHT += ATTENUATION * (sun_irradiance * direct_water_glint
			+ sun_strength * sunlit_surface_detail);
	}
}
