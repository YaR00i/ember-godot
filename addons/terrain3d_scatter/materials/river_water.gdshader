// Terrain3D Scatter (E1, P3): default river water for TerrainPath meshes with mesh_type "Water surface".
//
// What makes it look like water:
//   - light is absorbed with the distance it travels through the water (Beer-Lambert, per colour: red goes first),
//     so shallow water is clear and shows the bed, deep water turns green-blue and dark;
//   - the bed is seen refracted through the waves (screen texture), never objects above the surface;
//   - Fresnel: reflections of the sky and surroundings (Godot's own: sky, reflection probes, SSR) take over at
//     grazing angles, the water is see-through when you look down into it;
//   - two layers of wave normals flow with the current, faster in the middle than at the banks, without the stretching
//     of a plain scroll;
//   - foam carried by the current: solid where the water breaks, lace and threads as it thins, milky water under it;
//   - caustics flickering on the bed in shallow water.
//
// Two levels of settings:
//   - the uniforms below are the defaults, shared by every river using this material (river_water.tres);
//   - each TerrainPath adjusts its own river through instance uniforms (its "Water" group): a colour preset and
//     multipliers (1 = this material's value), so rivers can differ without copies of the material.
// The mesh tells the shader where the water goes (CUSTOM0: flow direction in UV2 space, speed factor, steepness), so
// the flow follows the path either way and, after a simulation, the simulated current.
//
// Needs the Forward+ or Mobile renderer (depth and screen textures).
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

group_uniforms colour;
/** How fast each colour is absorbed, per metre travelled through the water (red, green, blue). */
uniform vec3 absorption = vec3(0.42, 0.11, 0.075);
/** Light scattered back by particles in the water: the colour deep water turns to. */
uniform vec3 scatter_color : source_color = vec3(0.035, 0.11, 0.095);
/** Sediment: 0 clear mountain stream, 1 typical river, 3 muddy. Shortens how far you see and strengthens the scatter. */
uniform float turbidity : hint_range(0.0, 4.0) = 0.8;

group_uniforms waves;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
/** Metres per tile of the large waves. */
uniform float wave_scale_a = 7.0;
/** Metres per tile of the small ripples. */
uniform float wave_scale_b = 1.6;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.65;
/** Speed of the current in the middle of the river, metres per second. */
uniform float flow_speed = 0.9;
/** Speed at the banks, as a fraction of flow_speed. */
uniform float edge_speed : hint_range(0.0, 1.0) = 0.3;
/** Seconds per flow cycle (shorter = less distortion, longer = less visible pulsing). */
uniform float flow_cycle = 1.6;
/** How much faster (and rougher) the water gets on steep stretches. */
uniform float steep_speedup : hint_range(0.0, 4.0) = 1.5;
/** The fastest the waves and foam are moved (m/s); faster water shows as more whitewater and choppier waves instead. They are
moved at fixed speeds (0, 0.8, 2.2 and 6 m/s) blended by the local speed, so fast water no longer tears the pattern into
streaks and needs no low limit. */
uniform float max_flow_speed : hint_range(0.5, 10.0) = 8.0;

group_uniforms surface;
uniform float roughness : hint_range(0.0, 1.0) = 0.025;
/** How far the bed is shifted by the waves (screen space). */
uniform float refraction : hint_range(0.0, 0.2) = 0.035;
/** Metres of depth over which the water fades in where it meets the ground. */
uniform float shore_fade = 0.12;

group_uniforms foam;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 foam_color : source_color = vec3(0.88, 0.9, 0.88);
/** Depth (m) below which foam forms. */
uniform float foam_depth = 0.3;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.55;
/** Metres per tile of the foam pattern. */
uniform float foam_scale = 2.5;
/** Whitewater on rapids (steep or fast water). */
uniform float rapids_foam : hint_range(0.0, 1.0) = 0.6;
/** Foam cells (a cellular noise, dark at the cells' borders): the lace foam tears into. Without it the foam noise is used. */
uniform sampler2D foam_lace : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
/** How much foam on sloping water is drawn out into streaks along the current (m). On flat water it is bubbles. */
uniform float foam_streak : hint_range(0.0, 3.0) = 1.0;
/** How fast water falls down steep faces (its strands are about 4 to 7 m/s at 1). */
uniform float fall_speed : hint_range(0.0, 3.0) = 1.0;
/** How milky the water gets under whitewater. */
uniform float aeration : hint_range(0.0, 1.0) = 0.8;

group_uniforms caustics;
uniform float caustics : hint_range(0.0, 3.0) = 0.7;
/** Metres per tile of the caustic pattern on the bed. */
uniform float caustics_scale = 2.2;
group_uniforms;

// --- per river (TerrainPath "Water" group). Multipliers: 1 = the material's value. Colours: x < 0 = the material's.
instance uniform float flow_speed_mult = 1.0;
/** Degrees: turns the current against the river's direction (cross-currents in bends). */
instance uniform float flow_turn = 0.0;
instance uniform float wave_strength_mult = 1.0;
instance uniform float wave_size_mult = 1.0;
instance uniform float foam_mult = 1.0;
instance uniform float rapids_mult = 1.0;
instance uniform float refraction_mult = 1.0;
instance uniform float reflectivity_mult = 1.0;
instance uniform float caustics_mult = 1.0;
instance uniform float shore_mult = 1.0;
instance uniform vec3 river_absorption = vec3(-1.0);
instance uniform vec3 river_scatter = vec3(-1.0); // linear colour
instance uniform float river_turbidity = -1.0;
instance uniform float debug_view = 0.0;

// live interaction (set by the addon): r wave height, g foam. The texture repeats every live_size metres of the world, so a
// wave stays where it is however the camera moves; live_rect is the part of the world it holds now.
uniform sampler2D live_tex : filter_linear, repeat_enable, hint_default_black;
uniform float live_size = 1.0;
uniform vec2 live_reach = vec2(25.0, 60.0); // m: around the camera, ahead of it
uniform vec4 live_rect = vec4(0.0); // corner x, z (m), size (m), 1 when there is something

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec4 flow_data; // xy flow direction (UV2 space), z speed factor (< 0: simulated speed in m/s, negated), w steepness 0..1
varying vec4 sim_data; // x foam 0..1, y depth (m, simulated meshes)

void vertex() {
	flow_data = CUSTOM0;
	sim_data = CUSTOM1;
}

// View-space position of the opaque scene behind the water at screen position p_uv.
vec3 scene_view(vec2 p_uv, mat4 p_inv_proj) {
	float d = texture(depth_tex, p_uv).r;
	vec4 v = p_inv_proj * vec4(p_uv * 2.0 - 1.0, d, 1.0); // Forward+ / Mobile NDC
	return v.xyz / v.w;
}

// Foam at p_pos (metres): x streaks (noise averaged along the current, so it draws out along it without turning the
// pattern), y lace (cell walls at two sizes, bent by the streaks so they don't look tiled).
vec3 foam_pattern(vec2 p_pos, vec2 p_dir, float p_stretch) {
	// turned against the grid and bent a little over a few metres, so the noise's tiles don't line up into rows of dots
	const mat2 R1 = mat2(vec2(0.799, 0.602), vec2(-0.602, 0.799));
	const mat2 R2 = mat2(vec2(0.391, -0.921), vec2(0.921, 0.391));
	const mat2 R3 = mat2(vec2(-0.669, 0.743), vec2(-0.743, -0.669));
	p_pos += (vec2(textureLod(foam_noise, p_pos / 37.0, 2.0).r, textureLod(foam_noise, p_pos.yx / 43.0 + 0.3, 2.0).r) - 0.5) * 3.0;
	float s1 = 0.0;
	float s2 = 0.0;
	float s3 = 0.0;
	for (int k = 0; k < 6; k++) {
		vec2 q = p_pos + p_dir * (float(k) - 2.5) * p_stretch * 0.42;
		s1 += texture(foam_noise, R1 * q / (foam_scale * 4.1)).r;
		s2 += texture(foam_noise, R2 * q / (foam_scale * 1.9)).r;
		s3 += texture(foam_noise, R3 * (p_pos + p_dir * (float(k) - 2.5) * p_stretch * 0.12) / (foam_scale * 0.47)).r;
	}
	float s = clamp((s1 * 0.4 + s2 * 0.35 + s3 * 0.25) / 6.0 * 3.2 - 1.1, 0.0, 1.0);
	float rolls = clamp((s2 * 0.45 + s3 * 0.55) / 6.0 * 3.0 - 1.0, 0.0, 1.0);
	vec2 bend = (vec2(s, texture(foam_noise, p_pos.yx / (foam_scale * 0.9)).r) - 0.5) * 0.3;
	float fine;
	float coarse;
	if (textureSize(foam_lace, 0).x < 8) { // an older material
		coarse = texture(foam_noise, p_pos / foam_scale + bend).r;
		fine = texture(foam_noise, p_pos / (foam_scale * 0.37) + bend).r;
	} else {
		coarse = 1.0 - texture(foam_lace, p_pos / foam_scale + bend).r;
		fine = 1.0 - texture(foam_lace, p_pos / (foam_scale * 0.37) + bend * 1.7).r;
	}
	float grain = texture(foam_noise, p_pos / (foam_scale * 0.17) + bend).r; // bubbles: breaks the edges up
	return vec3(s, clamp(coarse * 0.5 + fine * 0.35 + grain * 0.3 - 0.05, 0.0, 1.0), rolls * 0.6 + grain * 0.4);
}

// Foam on water that lies flat: rafts of small bubbles, the same in every direction. (Drawn out along the current, as on a
// slope, it traces every eddy: an oil painting.) x where the rafts are, y the bubbles' walls.
vec2 foam_bubbles(vec2 p_pos) {
	const mat2 R1 = mat2(vec2(0.799, 0.602), vec2(-0.602, 0.799));
	const mat2 R2 = mat2(vec2(0.391, -0.921), vec2(0.921, 0.391));
	float a = texture(foam_noise, R1 * p_pos / (foam_scale * 1.7)).r;
	float b = texture(foam_noise, R2 * p_pos / (foam_scale * 0.55) + 0.3).r;
	float c = texture(foam_noise, R1 * p_pos / (foam_scale * 0.19) + 0.7).r;
	float raft = clamp((a * 0.42 + b * 0.38 + c * 0.2 - 0.5) * 2.0 + 0.5, 0.0, 1.0);
	float walls;
	// too small to see from far away: a plain grey there, not a shimmer
	float px = length(fwidth(p_pos));
	if (textureSize(foam_lace, 0).x < 8) { // an older material
		walls = smoothstep(0.45, 0.75, texture(foam_noise, p_pos / (foam_scale * 0.11)).r);
	} else {
		vec2 q = p_pos + (vec2(b, c) - 0.5) * 0.15;
		vec3 cell = vec3(texture(foam_lace, R2 * q / (foam_scale * 0.72)).r, texture(foam_lace, R1 * q / (foam_scale * 0.31)).r, texture(foam_lace, R2 * q / (foam_scale * 0.14) + 0.4).r); // bubbles of 10, 4 and 2 cm
		vec3 wall = 1.0 - smoothstep(vec3(0.02), vec3(0.22, 0.28, 0.34), cell);
		vec3 seen = 1.0 - smoothstep(vec3(0.02, 0.01, 0.005), vec3(0.06, 0.03, 0.015), vec3(px));
		wall = mix(vec3(0.4), wall, seen);
		// the small ones gather where the raft is thick
		walls = clamp(wall.x * 0.55 + wall.y * 0.6 * smoothstep(0.3, 0.6, raft) + wall.z * 0.6 * smoothstep(0.45, 0.8, raft), 0.0, 1.0);
	}
	return vec2(raft, walls);
}

// Falling water on a steep face, at p_h metres across it and p_y metres up: torn sheets, strands in them and fine threads, at
// different speeds, all running straight down.
float fall_strands(float p_h, float p_y, float p_t) {
	float bend = (texture(foam_noise, vec2(p_h / 11.0, (p_y + p_t * 2.5) / 34.0)).r - 0.5) * 0.5;
	float h = p_h + bend;
	float sheets = texture(foam_noise, vec2(h / 4.0, (p_y + p_t * 4.2) / 31.0)).r;
	float strands = texture(foam_noise, vec2(h / 1.1 + 0.37, (p_y + p_t * 5.6) / 21.0)).r;
	float threads = texture(foam_noise, vec2(h / 0.42 + 0.11, (p_y + p_t * 7.0) / 9.0)).r;
	float spray = texture(foam_noise, vec2(h / 0.9, (p_y + p_t * 6.3) / 2.1)).r;
	return clamp((sheets * 0.28 + strands * 0.32 + threads * 0.26 + spray * 0.14 - 0.5) * 2.7 + 0.5, 0.0, 1.0);
}

// A normal map moved along p_flow (uv units per cycle) in two phases half a cycle apart, crossfaded, so the speed
// may change across the river without the pattern stretching forever. Returns -1..1.
// the foam streak pattern moved by p_flow over the cycle p_t (two phases crossfaded, then restored to full contrast)
vec3 streak_moved(vec2 p_uv, vec2 p_flow, float p_t, vec2 p_dir, float p_stretch) {
	float p0 = fract(p_t), p1 = fract(p_t + 0.5);
	float w0 = 1.0 - abs(1.0 - 2.0 * p0);
	vec3 pat = mix(foam_pattern(p_uv - p_flow * p1 + vec2(3.7, 6.1), p_dir, p_stretch), foam_pattern(p_uv - p_flow * p0, p_dir, p_stretch), w0);
	return clamp((pat - 0.5) / max(0.5, sqrt(w0 * w0 + (1.0 - w0) * (1.0 - w0))) + 0.5, 0.0, 1.0); // crossfading flattens it half way
}

// the bubbles moved by p_flow over the cycle p_t: (phase a raft, wall, phase b raft, wall)
vec4 bubbles_moved(vec2 p_uv, vec2 p_flow, float p_t) {
	return vec4(foam_bubbles(p_uv - p_flow * fract(p_t)), foam_bubbles(p_uv - p_flow * fract(p_t + 0.5) + vec2(3.7, 6.1)));
}

vec3 flow_normal(sampler2D p_tex, vec2 p_uv, vec2 p_flow, float p_t, float p_scale) {
	float p0 = fract(p_t);
	float p1 = fract(p_t + 0.5);
	float w0 = 1.0 - abs(1.0 - 2.0 * p0); // 0 when phase 0 jumps back, 1 half a cycle later
	vec3 n0 = texture(p_tex, (p_uv - p_flow * p0) / p_scale).rgb;
	vec3 n1 = texture(p_tex, (p_uv - p_flow * p1) / p_scale + vec2(0.37, 0.61)).rgb;
	return mix(n1, n0, w0) * 2.0 - 1.0;
}

void fragment() {
	// --- the current: from the mesh (along the path, reversed, or simulated); older meshes without it flow along UV2.y
	vec2 fdir = flow_data.xy;
	float fspeed = flow_data.z;
	float steep = clamp(flow_data.w, 0.0, 1.0);
	bool simulated = fspeed < 0.0; // P4: the real speed per vertex (already slower at the banks, faster on slopes)
	if (dot(fdir, fdir) < 1e-4) {
		fdir = vec2(0.0, 1.0);
		fspeed = 1.0;
		steep = 0.0;
		simulated = false;
	}
	fdir = normalize(fdir);
	float turn = radians(flow_turn);
	fdir = vec2(fdir.x * cos(turn) - fdir.y * sin(turn), fdir.x * sin(turn) + fdir.y * cos(turn));
	float speed = simulated ? -fspeed * flow_speed_mult :
							  flow_speed * flow_speed_mult * fspeed * mix(edge_speed, 1.0, COLOR.a) * (1.0 + steep * steep_speedup);
	// Speed bands: the waves and foam are moved at fixed speeds (0, 0.8, 2.2 and 6 m/s) and each place blends the two
	// nearest its own speed. Within a band everything moves together, so fast water (chutes, below a fall) moves fast
	// without the streaks a speed that changes from pixel to pixel tears into a moving pattern.
	float vis = min(speed, max_flow_speed);
	float band = vis < 0.8 ? vis / 0.8 : (vis < 2.2 ? 1.0 + (vis - 0.8) / 1.4 : 2.0 + min(1.0, (vis - 2.2) / 3.8));
	int band0 = min(int(band), 2);
	float band_w = clamp(band - float(band0), 0.0, 1.0);
	const float BANDS[4] = float[](0.0, 0.8, 2.2, 6.0);
	vec2 flow = fdir * BANDS[band0] * flow_cycle;
	vec2 flow_b = fdir * BANDS[band0 + 1] * flow_cycle;
	float t = TIME / flow_cycle;

	// --- waves
	float wsize = max(0.05, wave_size_mult);
	vec3 na = flow_normal(normal_a, UV2, flow, t, wave_scale_a * wsize);
	vec3 nb = flow_normal(normal_b, UV2, flow * 1.25, t + 0.25, wave_scale_b * wsize);
	if (band_w > 0.01) { // between two speed bands
		na = mix(na, flow_normal(normal_a, UV2, flow_b, t, wave_scale_a * wsize), band_w);
		nb = mix(nb, flow_normal(normal_b, UV2, flow_b * 1.25, t + 0.25, wave_scale_b * wsize), band_w);
	}
	vec3 n = normalize(vec3(na.xy + nb.xy * (0.6 + steep * 0.8), na.z * nb.z)); // whiteout blend; choppier on rapids
	float dist = length(VERTEX);
	float far = clamp(dist / 250.0, 0.0, 1.0);
	n = normalize(mix(n, vec3(0.0, 0.0, 1.0), far * 0.75)); // calmer far away: no shimmering
	// --- live interaction: waves around the player and others
	vec3 geo_n = NORMAL;
	vec4 live = vec4(0.0);
	vec2 live_tilt = vec2(0.0); // along TANGENT, BINORMAL
	if (live_rect.w > 0.0) {
		vec2 lp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
		vec2 le = (lp - live_rect.xy) / live_rect.z;
		le = min(le, 1.0 - le);
		float lw = smoothstep(0.0, 0.06, min(le.x, le.y));
		// how far: live_reach.y within 70 degrees of where the camera looks, live_reach.x from 110 degrees on
		vec2 to = lp - CAMERA_POSITION_WORLD.xz;
		vec2 look = -INV_VIEW_MATRIX[2].xz;
		float ld = length(to);
		float front = smoothstep(-0.34, 0.34, dot(to / max(ld, 0.001), look / max(length(look), 0.001))) * length(look);
		float reach = mix(live_reach.x, max(live_reach.x, live_reach.y), front);
		lw *= 1.0 - smoothstep(reach * 0.85, reach, ld);
		if (lw > 0.0) {
			vec2 luv = lp / live_size;
			float lt = 1.0 / float(textureSize(live_tex, 0).x);
			vec2 lh = textureLod(live_tex, luv, 0.0).rg;
			vec2 slope = vec2(textureLod(live_tex, luv + vec2(lt, 0.0), 0.0).r - textureLod(live_tex, luv - vec2(lt, 0.0), 0.0).r, textureLod(live_tex, luv + vec2(0.0, lt), 0.0).r - textureLod(live_tex, luv - vec2(0.0, lt), 0.0).r) / (2.0 * lt * live_size);
			live = vec4(lh, slope) * lw;
			vec3 lg = (VIEW_MATRIX * vec4(live.b, 0.0, live.a, 0.0)).xyz * 1.5;
			live_tilt = vec2(dot(lg, TANGENT), dot(lg, BINORMAL));
			NORMAL = normalize(NORMAL - lg * (FRONT_FACING ? 1.0 : -1.0));
		}
	}
	vec3 nv = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z); // view space, for Fresnel

	// --- depth of the water under this pixel, measured at right angles to the water surface (not straight down): on a
	// river running down a slope, seen from below, the ground behind a pixel is higher than the pixel itself, so a
	// height difference reads 0 there. The geometric normal (before the waves), turned to face up (back faces too).
	vec3 surf_n = normalize((INV_VIEW_MATRIX * vec4(geo_n, 0.0)).xyz);
	if (surf_n.y < 0.0) surf_n = -surf_n;
	vec3 surf_v = VERTEX;
	vec3 surf_w = (INV_VIEW_MATRIX * vec4(surf_v, 1.0)).xyz;
	vec3 bed_v = scene_view(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 bed_w = (INV_VIEW_MATRIX * vec4(bed_v, 1.0)).xyz;
	float depth_here = max(0.0, dot(surf_w - bed_w, surf_n));

	// --- refraction: the bed shifted by the waves, less in very shallow water and far away
	vec2 ruv = SCREEN_UV + (n.xy - live_tilt * 1.2) * refraction * refraction_mult * clamp(depth_here * 1.5, 0.0, 1.0) / (1.0 + dist * 0.04);
	vec3 rbed_v = scene_view(ruv, INV_PROJECTION_MATRIX);
	if (rbed_v.z > surf_v.z - 0.01) { // that pixel is in front of the water (a rock above it): don't refract it in
		ruv = SCREEN_UV;
		rbed_v = bed_v;
	}
	vec3 rbed_w = (INV_VIEW_MATRIX * vec4(rbed_v, 1.0)).xyz;
	float rdepth = max(0.0, dot(surf_w - rbed_w, surf_n));
	// light goes down to the bed and back up along the view ray
	float path = max(0.0, length(rbed_v) - length(surf_v)) + rdepth;
	vec3 bed = textureLod(screen_tex, ruv, 0.0).rgb;

	// --- caustics on the bed (two drifting noise layers; bright where they meet), shallow water only
	vec2 cuv = rbed_w.xz / caustics_scale;
	float c1 = texture(foam_noise, cuv + vec2(TIME * 0.045, TIME * 0.03)).r;
	float c2 = texture(foam_noise, cuv * 1.37 - vec2(TIME * 0.035, -TIME * 0.05)).r;
	float caus = pow(1.0 - abs(c1 - c2), 10.0);
	bed *= 1.0 + caustics * caustics_mult * caus * exp(-rdepth * 0.9) * clamp(rdepth * 4.0, 0.0, 1.0);

	// --- absorption and scattering (per colour): the river's preset, or this material's colour
	vec3 absorb = river_absorption.x >= 0.0 ? river_absorption : absorption;
	vec3 scat = river_scatter.x >= 0.0 ? river_scatter : scatter_color;
	float turb = river_turbidity >= 0.0 ? river_turbidity : turbidity;
	vec3 sigma = absorb * (1.0 + turb);
	vec3 trans = exp(-sigma * path);
	vec3 inscatter = scat * (1.0 + turb * 0.6) * (1.0 - trans);

	// live waves: light shines through the crests, the troughs are darker
	inscatter *= clamp(1.0 + live.r * 3.0, 0.6, 1.6);
	bed *= clamp(1.0 + live.r * 1.5, 0.75, 1.3);

	// --- foam. Where it is comes from the water's own motion, per vertex of the mesh:
	//  - agitated (CUSTOM1.z): where the water is torn up right here (flow above critical, converging flow, strong shear,
	//    drops). This is fresh whitewater: dense, and it sits on the steep faces of the waves the normal maps draw, so it
	//    breaks with them instead of lying over the rapid as a blanket;
	//  - carried (CUSTOM1.x): the solver's foam, made where the water broke and carried by the current, fading. It thins
	//    into lace and threads downstream and collects between the waves.
	// Fixed-level water has no simulation: its steep stretches are agitated and what trails behind them is carried.
	// Everything below moves with exactly the same current and cycle as the waves (flow, t), so the foam rides on them.
	float shallow = 1.0 - smoothstep(0.0, foam_depth, depth_here);
	float amount = rapids_mult * rapids_foam / 0.6;
	float agitated = simulated ? sim_data.z : smoothstep(0.05, 0.3, steep) * 0.65;
	float carried = simulated ? sim_data.x : max(sim_data.x, agitated * 0.6);
	agitated = clamp(agitated * amount, 0.0, 1.0);
	carried = clamp((1.0 - pow(1.0 - clamp(carried, 0.0, 1.0), 2.0)) * amount, 0.0, 1.0);
	// the waves' faces: how steep the surface the normal maps draw is here (the same samples as the lighting)
	float crest = smoothstep(0.1, 0.42, length(na.xy + nb.xy * (0.6 + steep * 0.8)));
	float cover = max(carried * mix(0.7, 1.0, 1.0 - crest), agitated * mix(0.3, 1.0, crest));
	float lap = shallow * clamp(foam_amount * foam_mult, 0.0, 1.0) * mix(0.25, 0.8, smoothstep(0.15, 2.0, speed)) * mix(0.55, 1.15, crest);
	cover = max(cover, clamp(live.g, 0.0, 1.0) * 0.8 * min(foam_mult, 1.5));
	float total = 1.0 - (1.0 - cover) * (1.0 - lap);
	// steep faces are drawn as falling water instead: mapped from the side (from above there is nothing to make strands
	// of, whatever falls is squeezed into a point)
	float face = smoothstep(0.88, 0.66, surf_n.y); // about 28 to 49 degrees
	float foam = 0.0;
	float foam_body = 0.0; // its relief
	// how much of a slope it is: 0 flat (bubbles) .. 1 from about 20 degrees (foam drawn out down it)
	float slope = smoothstep(0.985, 0.94, surf_n.y);
	if (total > 0.02 && face < 0.99 && slope > 0.01) {
		// moved by exactly the current, speed bands and cycle of the waves: the foam rides on them
		float stretch = foam_streak * clamp(0.5 + speed * 0.5, 0.5, 2.4);
		vec3 pat = streak_moved(UV2, flow, t, fdir, stretch);
		if (band_w > 0.01) pat = mix(pat, streak_moved(UV2, flow_b, t, fdir, stretch), band_w);
		// much foam is clumps and rolls, thin foam is lace
		float h = mix(pat.x * 0.45 + pat.y * 0.55, pat.x * 0.62 + pat.z * 0.38, smoothstep(0.12, 0.45, total));
		h += 0.22 * agitated * (crest - 0.5); // fresh whitewater gathers on the waves' faces, lace lies between them
		float edge = mix(0.2, 0.3, total);
		float limit = mix(0.84, 0.28, total);
		foam = smoothstep(limit, limit + edge, h);
		foam *= foam * mix(0.65, 0.95, total); // soft into the water, dense in the middle
		foam = max(foam, smoothstep(limit - 0.28, limit + 0.15, h) * 0.28 * smoothstep(0.1, 0.6, total)); // a veil of bubbles around it
		foam_body = foam * (0.35 + 0.65 * h);
	}
	if (total > 0.02 && face < 0.99 && slope < 0.99) {
		// the same current, speed bands and cycle as the waves, so the bubbles drift with them
		float w0 = 1.0 - abs(1.0 - 2.0 * fract(t));
		vec4 bub = bubbles_moved(UV2, flow, t);
		if (band_w > 0.01) bub = mix(bub, bubbles_moved(UV2, flow_b, t), band_w);
		vec2 pa = bub.xy, pb = bub.zw;
		// each phase is cut on its own and then faded, so bubbles form and pop instead of blurring
		float limit = mix(0.88, 0.04, pow(total, 0.75));
		vec2 raft = smoothstep(limit - 0.14, limit + 0.5, vec2(pa.x, pb.x)); // soft: foam thins out, it has no outline
		vec2 wall = vec2(pa.y, pb.y);
		// thin: the open walls of the bubbles; thick: they close up, still grainy
		vec2 fa = raft * mix(wall, vec2(0.55) + 0.45 * wall, raft * raft * smoothstep(0.3, 0.95, total));
		float flat_foam = mix(fa.y, fa.x, w0) * mix(0.75, 0.9, total);
		flat_foam = max(flat_foam, mix(raft.y, raft.x, w0) * 0.1); // a little haze of the smallest ones
		float flat_body = flat_foam * (0.45 + 0.55 * mix(wall.y, wall.x, w0));
		foam = mix(flat_foam, foam, slope);
		foam_body = mix(flat_body, foam_body, slope);
	}
	if (face > 0.01) {
		float amount = clamp(rapids_mult * rapids_foam / 0.6, 0.0, 1.5);
		vec2 side = pow(abs(surf_n.xz), vec2(3.0)) + 1e-5; // seen along x or along z, blended between
		side /= side.x + side.y;
		float ft = TIME * fall_speed * clamp(flow_speed_mult, 0.2, 1.6);
		float f = fall_strands(surf_w.z, surf_w.y, ft) * side.x + fall_strands(surf_w.x + 13.7, surf_w.y, ft) * side.y;
		float white = smoothstep(0.62 - 0.5 * min(1.0, amount), 1.0 - 0.28 * min(1.0, amount), f + 0.12 * cover);
		float ff = clamp(amount, 0.0, 1.0) * (0.42 + 0.58 * white); // torn white over milky water
		foam = mix(foam, ff, face);
		foam_body = mix(foam_body, ff * (0.25 + 0.75 * f), face);
		cover = max(cover, face * min(1.0, amount));
	}
	foam = clamp(foam, 0.0, 1.0) * (1.0 - far * 0.4 * (1.0 - face));
	n = normalize(mix(n, vec3(0.0, 0.0, 1.0), face * 0.8)); // the waves are mapped from above too
	// water full of air under and around the foam: milky, the bed doesn't show through
	float air = smoothstep(0.1, 0.9, cover) * aeration;
	inscatter = mix(inscatter, mix(scat * 2.5 + vec3(0.05), foam_color, 0.22), air * 0.45);
	trans *= 1.0 - air * 0.6;

	// --- Fresnel (F0 of water = 0.02): what isn't reflected is the light coming out of the water
	float ndv = clamp(dot(nv, VIEW), 0.0, 1.0);
	float fres = clamp((0.02 + 0.98 * pow(1.0 - ndv, 5.0)) * reflectivity_mult, 0.0, 1.0);

	EMISSION = bed * trans * (1.0 - fres) * (1.0 - foam); // already lit: the scene behind, seen through the water
	ALBEDO = mix(inscatter, foam_color * mix(0.7, 1.0, foam_body), foam); // lit by the sun and sky like any surface
	METALLIC = 0.0;
	SPECULAR = clamp(0.25 * reflectivity_mult, 0.0, 1.0); // F0 0.02 at 1
	ROUGHNESS = mix(roughness + far * 0.04 + steep * 0.08 + air * 0.15, 0.9, foam);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength * wave_strength_mult * (1.0 - foam * 0.6) * (1.0 + steep * 0.5);
	ALPHA = clamp(depth_here / max(0.001, shore_fade * shore_mult), 0.0, 1.0); // soft where it meets the ground
	// whitewater isn't see-through, however thin the water and soft the shore are
	ALPHA = max(ALPHA, max(foam, air * 0.85) * clamp(depth_here / 0.05, 0.0, 1.0));

	int dbg = int(debug_view + 0.5);
	if (dbg > 0) { // the river's debug view: what the mesh tells the shader
		vec3 c = vec3(0.0);
		if (dbg == 1) c = vec3(fdir * 0.5 + 0.5, 0.15);
		else if (dbg == 2) { float k = clamp(speed / 4.0, 0.0, 1.0); c = mix(vec3(0.0, 0.1, 0.6), mix(vec3(0.1, 0.8, 0.2), vec3(1.0, 0.2, 0.0), clamp(k * 2.0 - 1.0, 0.0, 1.0)), clamp(k * 2.0, 0.0, 1.0)); }
		else if (dbg == 3) c = mix(vec3(0.7, 0.95, 1.0), vec3(0.0, 0.05, 0.45), clamp((simulated ? sim_data.y : depth_here) / 2.0, 0.0, 1.0));
		else if (dbg == 4) c = vec3(foam);
		else c = vec3(steep, 0.2 * (1.0 - steep), 0.0);
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		EMISSION = c;
		ALPHA = 1.0;
	}
}
