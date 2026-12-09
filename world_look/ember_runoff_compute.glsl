#[compute]
#version 450

// Wind directions are shared with the visible sea approach.
// Use the same directional wave groups at the simulation boundary and in the distant sea.
#include "res://world_look/ember_runoff_wind.gdshaderinc"

layout(local_size_x = 8, local_size_y = 8) in;
// Floor height, initial depth, source weight, boundary (0 land / 1 solid / 2 sea).
layout(rgba32f, set = 0, binding = 0) uniform readonly image2D floor_data;
// Depth, horizontal velocity x/z, advected bubbles.
layout(rgba32f, set = 0, binding = 1) uniform readonly image2D current_water;
layout(rgba32f, set = 0, binding = 2) uniform writeonly image2D next_water;
layout(rgba32f, set = 0, binding = 3) uniform image2D discharge;
layout(rgba32f, set = 0, binding = 4) uniform image2D presentation;
layout(rgba32f, set = 0, binding = 5) uniform readonly image2D barrier_data;
layout(rgba32f, set = 0, binding = 6) uniform readonly image2D starting_profile;
// Interior lattice sample (x/z), signed distance to the retaining face, crest.
layout(rgba32f, set = 0, binding = 7) uniform readonly image2D wall_contact;
layout(r32f, set = 0, binding = 8) uniform image2D shore_moisture;
layout(rg32f, set = 0, binding = 9) uniform readonly image2D shore_detail_ground;
layout(r32f, set = 0, binding = 10) uniform image2D shore_detail_moisture;
layout(rg32f, set = 0, binding = 11) uniform readonly image2D shore_page_table;
// Shared water region ownership and optional tuning of the existing flux solver.
layout(r8ui, set = 0, binding = 12) uniform readonly uimage2D water_region_ids;
layout(rg32f, set = 0, binding = 13) uniform readonly image2D water_region_physics;
layout(push_constant, std430) uniform Parameters {
	float pass_id;
	float dt;
	float dx;
	float source_rate;
	float source_level;
	float contact_x;
	float contact_z;
	float contact_strength;
	float time;
	float wave_period;
	float wave_edge;
	float wave_amplitude[6];
	float wall_x;
	float wall_z;
	float sea_datum;
	float moisture_elapsed;
	float shore_tile_cells;
	float shore_samples_in_cell;
	float shore_page_extent;
	float shore_atlas_columns;
	float terrain_aligned;
	float tuned_region_physics;
} p;

const ivec2 offsets[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
const float SURFACE_CUTOFF = 0.006;
const float WET_CONTACT = 0.0002;
const float UNSUPPORTED_DRY_DEPTH = -1.0;
// Presentation W stores the sea weight in [0, 1], plus this flag when
// a marine surface has a wet sample behind it.
const float BACKED_SHORE_FLAG = 2.0;

float wind_elevation(ivec2 at, ivec2 extent, float sea_depth) {
	if (p.wave_amplitude[2] <= 0.0) return 0.0;
	bool along_x = p.wave_edge < 2.0;
	int edge = int(p.wave_edge);
	int axis = along_x ? at.x : at.y;
	int last = along_x ? extent.x - 1 : extent.y - 1;
	if (axis != ((edge & 1) == 0 ? 0 : last)) return 0.0;
	int side = along_x ? at.y : at.x;
	int span = along_x ? extent.y - 1 : extent.x - 1;
	float lateral = (float(side) - float(span) * 0.5) * p.dx;
	float height = 0.0;
	for (int i = 0; i < 6; ++i) {
		height += p.wave_amplitude[i] * runoff_wind_mode(i, p.time, lateral, 0.0, p.wave_period, sea_depth).x;
	}
	float taper = smoothstep(0.0, 12.0, float(min(side, span - side)) * p.dx);
	return height * taper * smoothstep(0.0, 4.0, p.time) * smoothstep(0.10, 0.5, sea_depth);
}

float contact_pressure(ivec2 at) {
	vec2 step_from_actor = (vec2(at) - vec2(p.contact_x, p.contact_z)) * p.dx;
	return p.contact_strength * exp(-dot(step_from_actor, step_from_actor) * 5.0);
}

bool write_wall_contact(ivec2 at, vec4 bed, float level) {
	ivec2 local = at - ivec2(p.wall_x, p.wall_z);
	if (any(greaterThanEqual(uvec2(local), uvec2(imageSize(wall_contact))))) return false;
	vec4 wall = imageLoad(wall_contact, local);
	if (wall.w <= level + SURFACE_CUTOFF || bed.a == 1.0) return false;
	ivec2 inside = ivec2(wall.xy);
	vec4 bottom = imageLoad(floor_data, inside);
	float depth = imageLoad(current_water, inside).r;
	float surface = bottom.r + depth;
	if (bottom.a == 1.0 || depth <= SURFACE_CUTOFF || surface >= wall.w - SURFACE_CUTOFF) return false;
	// Interpolate the actual bank contour between vertices. A small overlap
	// lets the opaque stone face close the contact without a subpixel crack.
	float clip_distance = wall.z + 0.05;
	float sea = smoothstep(0.1, 0.9, bed.g) * float(bed.b == 0.0);
	imageStore(presentation, at, vec4(surface, min(clip_distance, depth), depth, sea));
	return true;
}

void remember_wet_trace(ivec2 at, float depth) {
	if (p.moisture_elapsed <= 0.0) return;
	float retained = max(0.0, imageLoad(shore_moisture, at).r - p.moisture_elapsed * 0.10);
	float reached = smoothstep(0.001, 0.024, depth);
	imageStore(shore_moisture, at, vec4(max(retained, reached)));
}

vec3 contact_sample(ivec2 at) {
	vec4 surface = imageLoad(presentation, at);
	return vec3(surface.xy, step(BACKED_SHORE_FLAG, surface.w));
}

vec3 interpolate_contact(vec2 grid) {
	ivec2 extent = imageSize(presentation);
	ivec2 origin = clamp(ivec2(floor(grid)), ivec2(0), extent - 2);
	vec2 f = clamp(grid - vec2(origin), vec2(0.0), vec2(1.0));
	vec3 a = contact_sample(origin);
	vec3 b = contact_sample(origin + ivec2(1, 0));
	vec3 c = contact_sample(origin + ivec2(0, 1));
	vec3 d = contact_sample(origin + ivec2(1, 1));
	if (p.terrain_aligned > 0.5) {
		if (f.x >= f.y) return a + (b - a) * f.x + (d - b) * f.y;
		return a + (c - a) * f.y + (d - c) * f.x;
	}
	if (f.x + f.y <= 1.0) return a + (b - a) * f.x + (c - a) * f.y;
	return d + (c - d) * (1.0 - f.x) + (b - d) * (1.0 - f.y);
}

void update_detail_moisture(ivec2 at) {
	if (any(greaterThanEqual(at, ivec2(p.shore_page_extent)))) return;
	int slot = int(gl_GlobalInvocationID.z);
	vec2 page = imageLoad(shore_page_table, ivec2(slot, imageSize(shore_page_table).y - 1)).rg;
	vec2 grid = page * p.shore_tile_cells + (vec2(at) - 2.0) / p.shore_samples_in_cell;
	int columns = int(p.shore_atlas_columns);
	at += ivec2(slot % columns, slot / columns) * int(p.shore_page_extent);
	vec3 surface = interpolate_contact(grid);
	vec2 ground = imageLoad(shore_detail_ground, at).rg;
	float deck_guard = 1.0 - smoothstep(ground.g - 0.06, ground.g, surface.x);
	float marine = 1.0 - smoothstep(0.32, 0.55, abs(surface.x - p.sea_datum));
	float correction = clamp(surface.x - ground.r - surface.y, -0.04, 0.04);
	float precise_depth = mix(surface.y + correction, surface.x - ground.r, marine);
	float influence = max(smoothstep(-0.55, -0.40, surface.y), marine * smoothstep(0.64, 0.98, surface.z));
	float depth = mix(surface.y, precise_depth, influence * deck_guard);
	float reached = smoothstep(0.001, 0.024, depth);
	float retained = max(0.0, imageLoad(shore_detail_moisture, at).r - p.moisture_elapsed * 0.10);
	imageStore(shore_detail_moisture, at, vec4(max(retained, reached)));
}

bool write_coastal_deck_contact(ivec2 at, ivec2 extent, vec4 bed) {
	if (bed.a != 0.0 || bed.r <= p.sea_datum + 0.20) return false;
	int cells = int(p.shore_tile_cells);
	ivec2 page = at / cells;
	ivec2 table_size = imageSize(shore_page_table);
	if (page.x >= table_size.x || page.y >= table_size.y - 1) return false;
	int slot = int(imageLoad(shore_page_table, page).r) - 1;
	if (slot < 0) return false;
	int columns = int(p.shore_atlas_columns);
	ivec2 origin = ivec2(slot % columns, slot / columns) * int(p.shore_page_extent);
	ivec2 index = origin + (at % cells) * int(p.shore_samples_in_cell) + ivec2(2);
	vec2 ground = imageLoad(shore_detail_ground, index).rg;
	if (ground.g >= 10000.0 || ground.g - ground.r < 0.15 || abs(ground.r - p.sea_datum) > 0.65) return false;
	// A raised deck can occupy several coarse cells. Continue the closest
	// connected sea level underneath it, where the accurate ground clips it.
	for (int distance = 2; distance <= 4; ++distance) {
		float sum = 0.0;
		float weight = 0.0;
		for (int side = 0; side < 4; ++side) {
			ivec2 donor = at + offsets[side] * distance;
			if (any(lessThan(donor, ivec2(0))) || any(greaterThanEqual(donor, extent))) continue;
			vec4 bottom = imageLoad(floor_data, donor);
			if (bottom.a == 1.0 || bottom.g <= 0.0 || bottom.b > 0.0) continue;
			float depth = imageLoad(current_water, donor).r;
			float surface = bottom.r + depth;
			if (depth < 0.04 || abs(surface - p.sea_datum) > 0.55) continue;
			float contribution = min(depth, 0.25);
			sum += surface * contribution;
			weight += contribution;
		}
		if (weight > 0.0) {
			float level = sum / weight;
			imageStore(presentation, at, vec4(level, level - bed.r, 0.0, BACKED_SHORE_FLAG));
			return true;
		}
	}
	return false;
}

// Store the level and signed water depth on the simulation lattice.
void write_levels(ivec2 at, ivec2 extent, vec4 bed, vec4 water) {
	float level_here = bed.r + water.r;
	if (write_wall_contact(at, bed, level_here)) return;
	float sea = smoothstep(0.1, 0.9, bed.g) * float(bed.b == 0.0);
	// A wet/dry cell switch should not turn into a half-metre step in the
	// render mesh. Continue the nearby backed water level over the thin film
	// and let its intersection with the same bed set the visible contact.
	if (bed.a == 0.0 && abs(bed.r - p.sea_datum) < 0.75 && water.r < 0.60) {
		float weighted_level = 0.0;
		float total = 0.0;
		for (int z = -2; z <= 2; ++z) {
			for (int x = -2; x <= 2; ++x) {
				ivec2 neighbor = at + ivec2(x, z);
				if (any(lessThan(neighbor, ivec2(0))) || any(greaterThanEqual(neighbor, extent))) continue;
				float depth = imageLoad(current_water, neighbor).r;
				if (depth <= 0.04) continue;
				vec4 bottom = imageLoad(floor_data, neighbor);
				if (bottom.a == 1.0) continue;
				float weight = smoothstep(0.04, 0.16, depth) * exp(-float(x * x + z * z) / 4.5);
				weighted_level += (bottom.r + depth) * weight;
				total += weight;
			}
		}
		if (total == 0.0 && water.r <= WET_CONTACT) {
			if (write_coastal_deck_contact(at, extent, bed)) return;
			imageStore(presentation, at, vec4(bed.r - WET_CONTACT, UNSUPPORTED_DRY_DEPTH, 0.0, sea));
			return;
		}
		float local_level = mix(level_here - 0.10, weighted_level / max(total, 0.0001),
			smoothstep(0.0, 0.30, total));
		float level = mix(local_level, level_here, smoothstep(0.24, 0.60, water.r));
		float signed_depth = level - bed.r;
		// Water and the lasting mark agree even when a wave ends between nodes.
		remember_wet_trace(at, signed_depth);
		imageStore(presentation, at, vec4(level, signed_depth, max(signed_depth, 0.0), sea + BACKED_SHORE_FLAG));
		return;
	}
	if (bed.a == 0.0 && abs(bed.r - p.sea_datum) < 0.75) remember_wet_trace(at, water.r);
	if (bed.a != 1.0 && water.r > WET_CONTACT) {
		float shore_support = abs(level_here - p.sea_datum) <= 0.55 ? BACKED_SHORE_FLAG : 0.0;
		imageStore(presentation, at, vec4(level_here, water.r, water.r, sea + shore_support));
		return;
	}
	// Give shoreline triangles a dry endpoint at the level of adjacent water.
	// The signed depth clips the triangle before it climbs the bank.
	float level_sum = 0.0;
	float weight_sum = 0.0;
	for (int z = -1; z <= 1; ++z) {
		for (int x = -1; x <= 1; ++x) {
			if (x == 0 && z == 0) continue;
			ivec2 neighbor = at + ivec2(x, z);
			if (any(lessThan(neighbor, ivec2(0))) || any(greaterThanEqual(neighbor, extent))) continue;
			vec4 bottom = imageLoad(floor_data, neighbor);
			float depth = imageLoad(current_water, neighbor).r;
			if (bottom.a == 1.0 || depth <= WET_CONTACT) continue;
			float weight = min(depth, 0.25) * (x * z == 0 ? 1.0 : 0.6);
			level_sum += (bottom.r + depth) * weight;
			weight_sum += weight;
		}
	}
	float level = weight_sum > 0.0 ? level_sum / weight_sum : bed.r;
	if (weight_sum == 0.0 && write_coastal_deck_contact(at, extent, bed)) return;
	// Keep the dry endpoint just below the bed even when a neighboring
	// crest runs higher, so the wet front stops at zero physical depth.
	level = min(level, bed.r - WET_CONTACT);
	// The fine shore pass may refine a wet edge, but it needs a water level
	// from an actual wet cell. An unsupported dry vertex follows the land.
	float signed_depth = weight_sum > 0.0 ? level - bed.r : UNSUPPORTED_DRY_DEPTH;
	float shore_support = weight_sum > 0.0 && bed.a == 0.0 && abs(level - p.sea_datum) <= 0.55 ? BACKED_SHORE_FLAG : 0.0;
	imageStore(presentation, at, vec4(level, signed_depth, 0.0, shore_support));
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (p.pass_id > 3.5) {
		update_detail_moisture(at);
		return;
	}
	ivec2 extent = imageSize(floor_data);
	if (any(greaterThanEqual(at, extent))) return;
	vec4 floor_here = imageLoad(floor_data, at);
	vec4 previous = imageLoad(current_water, at);
	if (p.pass_id > 1.5) {
		if (p.pass_id > 2.5) {
			vec4 profile = imageLoad(starting_profile, at);
			if (profile.a > 0.5) {
				if (write_wall_contact(at, floor_here, floor_here.r + previous.r)) return;
				imageStore(presentation, at, profile);
				return;
			}
		}
		write_levels(at, extent, floor_here, previous);
		return;
	}
	bool land = floor_here.a < 0.5;
	if (p.pass_id < 0.5) {
		vec4 flux = vec4(0.0);
		if (floor_here.a != 1.0 && previous.r > 0.000002) {
			vec4 last_flux = imageLoad(discharge, at);
			vec4 crests = imageLoad(barrier_data, at);
			float level = floor_here.r + previous.r;
			float head_here = level + (p.contact_strength > 0.0 ? contact_pressure(at) : 0.0);
			// Keep channel and shore resistance. Bottom drag attenuates less in deeper sea water.
			float ocean_depth = floor_here.b == 0.0 ? floor_here.g : 0.0;
			float drag = mix(1.65, 0.38, smoothstep(0.55, 2.8, ocean_depth));
			vec2 response = vec2(1.0);
			if (p.tuned_region_physics > 0.5) {
				uint region = imageLoad(water_region_ids, at).r;
				response = imageLoad(water_region_physics, ivec2(int(region), 0)).rg;
			}
			float retention = exp(-p.dt * drag * response.y);
			float acceleration = 9.81 * response.x * response.x;
			for (int i = 0; i < 4; ++i) {
				ivec2 there = at + offsets[i];
				if (any(lessThan(there, ivec2(0))) || any(greaterThanEqual(there, extent))) continue;
				vec4 bed = imageLoad(floor_data, there);
				if (!land && bed.a > 0.5) continue;
				float crest = max(bed.r, crests[i]);
				if (abs(bed.a - 1.0) < 0.5 || level <= crest) continue;
				float other_level = bed.r + imageLoad(current_water, there).r;
				if (p.contact_strength > 0.0 && bed.a < 0.5) other_level += contact_pressure(there);
				float section = min(previous.r, level - crest) * p.dx;
				float head = head_here - max(crest, other_level);
				flux[i] = clamp(last_flux[i] * retention + p.dt * acceleration / p.dx * section * head,
					0.0, section * 5.0);
			}
			float total = dot(flux, vec4(1.0));
			flux *= min(1.0, previous.r * p.dx * p.dx / max(total * p.dt, 0.000001));
		}
		imageStore(discharge, at, flux);
		return;
	}
	if (!land) {
		float level = floor_here.g;
		if (floor_here.a > 1.5) level += wind_elevation(at, extent, level);
		imageStore(next_water, at, vec4(max(level, 0.0), 0.0, 0.0, 0.0));
		return;
	}
	vec4 outgoing = imageLoad(discharge, at);
	float outgoing_total = dot(outgoing, vec4(1.0));
	vec4 incoming = vec4(0.0);
	float carried_bubbles = 0.0;
	float drop = 0.0;
	for (int i = 0; i < 4; ++i) {
		ivec2 there = at + offsets[i];
		if (any(lessThan(there, ivec2(0))) || any(greaterThanEqual(there, extent))) continue;
		incoming[i] = imageLoad(discharge, there)[i ^ 1];
		if (incoming[i] > 0.0001) {
			vec4 other = imageLoad(current_water, there);
			carried_bubbles += incoming[i] * other.a;
			drop = max(drop, imageLoad(floor_data, there).r - floor_here.r);
		}
	}
	float added = dot(incoming, vec4(1.0));
	float time_to_depth = p.dt / (p.dx * p.dx);
	float next_depth = max(0.0, previous.r + (added - outgoing_total) * time_to_depth);
	float supply = min(p.source_rate * floor_here.b * time_to_depth, max(0.0, p.source_level - floor_here.r - next_depth));
	next_depth += supply;
	vec4 net = outgoing - incoming;
	vec2 velocity = clamp(0.5 * (net.xz - net.yw) / (max(next_depth, 0.035) * p.dx), vec2(-5.0), vec2(5.0));
	float bubbles = (max(0.0, previous.r - outgoing_total * time_to_depth) * previous.a + carried_bubbles * time_to_depth)
		/ max(next_depth, 0.003);
	float breaking = smoothstep(0.04, 0.24, drop) * smoothstep(0.35, 2.4, length(velocity));
	// A depth-limited breaker injects air as the positive crest runs onshore.
	float still_depth = floor_here.g;
	if (p.wave_amplitude[2] > 0.0 && floor_here.b == 0.0 && still_depth > 0.025 && still_depth < 1.1) {
		float crest = next_depth - still_depth;
		float crest_to_depth = crest / max(still_depth, 0.12);
		float onshore = dot(velocity, vec2(offsets[int(p.wave_edge)]));
		float shoaling = smoothstep(0.15, 0.48, crest_to_depth)
			* smoothstep(0.14, 0.70, onshore) * (1.0 - smoothstep(0.72, 1.1, still_depth));
		breaking = max(breaking, shoaling);
	}
	bubbles = max(bubbles * exp(-p.dt * 1.2), breaking * 0.72);
	imageStore(next_water, at, vec4(next_depth, velocity, bubbles));
}
