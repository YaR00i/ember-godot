// One powder finish for the authored ground, mesh paint, and battle silhouette.
uniform vec3 snow_color : source_color = vec3(0.94, 0.96, 0.985);
uniform vec3 snow_shadow : source_color = vec3(0.78, 0.84, 0.91);
uniform sampler2D snow_grain : source_color, filter_linear_mipmap, repeat_enable;
uniform float snow_unit = 16.0;
uniform float snow_period = 1.6;
uniform float snow_depth_m = 0.30;
uniform float snow_grain_m = 0.018;

float ember_snow_mass(float amount) {
	return smoothstep(0.12, 0.70, amount) * amount;
}

float ember_snow_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031,0.11369,0.13787));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

float ember_snow_noise(vec2 position) {
	vec2 cell = floor(position);
	vec2 f = fract(position);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = vec4(ember_snow_hash(cell),ember_snow_hash(cell+vec2(1,0)),ember_snow_hash(cell+vec2(0,1)),ember_snow_hash(cell+vec2(1,1)));
	return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y);
}

float ember_snow_powder(float amount, vec3 world_position, vec3 world_normal) {
	vec3 metres = world_position / max(snow_unit,0.001);
	// World-anchored groups and warped grain coordinates break up the uniform
	// lattice. No TIME/camera seed: repaint, save and reopen retain the pattern.
	vec3 warp = vec3(ember_snow_noise(metres.yz*9.1+17.2),
		ember_snow_noise(metres.zx*7.3+9.7),ember_snow_noise(metres.xy*8.7-11.1))-vec3(0.5);
	vec3 p = (metres + warp*0.045) / max(snow_grain_m,0.001);
	float groups = smoothstep(0.25,0.75,ember_snow_noise(metres.xz*3.1+vec2(11.7,3.2))*0.6
		+ember_snow_noise(metres.xy*2.3+21.1)*0.4);
	vec3 weights = pow(abs(world_normal), vec3(4.0));
	weights /= max(dot(weights,vec3(1.0)),0.0001);
	vec3 grains = vec3(ember_snow_noise(p.yz),ember_snow_noise(p.xz),ember_snow_noise(p.xy));
	float grain = 0.5 + (dot(grains,weights)-0.5) * inversesqrt(max(dot(weights,weights),0.0001));
	float threshold = mix(0.86, 0.22, smoothstep(0.0, 0.68, amount));
	threshold = clamp(threshold+(0.5-groups)*0.48*(1.0-smoothstep(0.55,0.82,amount)),0.08,0.96);
	float aa = max(fwidth(grain-threshold),0.025);
	float resolved = 1.0 - smoothstep(0.25, 0.90, max(length(dFdx(p)), length(dFdy(p))));
	// Preserve average coverage once individual grains become subpixel. Merely
	// widening the threshold by fwidth(noise) still aliases at noise extrema.
	float average = 1.0 - smoothstep(0.22, 0.90, threshold);
	float powder = mix(average, smoothstep(threshold-aa, threshold+aa, grain), resolved);
	return mix(powder, 1.0, smoothstep(0.55, 0.72, amount));
}

vec3 ember_snow_colour(vec3 world_position) {
	vec2 p = world_position.xz / max(snow_unit, 0.001);
	float drift = ember_snow_noise(p * 2.1) * 0.65 + ember_snow_noise(p * 5.3 + vec2(17.0)) * 0.35;
	vec3 grain = texture(snow_grain, p / snow_period).rgb;
	return mix(snow_shadow, snow_color, 0.72 + drift * 0.28) * mix(vec3(1.0), grain, 0.5);
}

float ember_snow_coverage(float mask, vec3 world_normal, vec3 world_position) {
	float upward = smoothstep(-0.18, 0.72, world_normal.y);
	float drift = ember_snow_noise(world_position.xz / max(snow_unit,0.001) * 8.0);
	float amount = clamp(mask * upward + (drift - 0.5) * 0.13 * sin(mask * PI), 0.0, 1.0);
	return smoothstep(0.005, 0.04, amount) * ember_snow_powder(amount, world_position, world_normal);
}
