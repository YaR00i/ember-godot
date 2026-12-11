shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D earth_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float road_length = 1.0;
uniform float half_width = 1.94;
uniform float wheel_offset = 0.94;

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float variation(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0)), blend.x), blend.y);
}

float track(float side, float station, float lane) {
	float sample_offset = 11.0 + lane * 5.2;
	float center = lane * wheel_offset + (variation(vec2(station * 0.27, sample_offset)) - 0.5) * 0.19;
	float width = mix(0.47, 0.83, variation(vec2(station * 0.16, sample_offset + 2.6)));
	float wear = 1.0 - smoothstep(0.08, width, abs(side - center));
	float growth = smoothstep(0.57, 0.88, variation(vec2(station * 0.31 + side * 0.76, sample_offset + 7.3)));
	return wear * (1.0 - growth * 0.39);
}

void fragment() {
	float side = UV.x;
	float station = UV.y;
	float noise = variation(vec2(side, station) * vec2(2.9, 0.71));
	float outline = abs(side) / half_width + (noise - 0.5) * 0.17;
	float shoulder = 1.0 - smoothstep(0.69, 0.98, outline);
	float end_fade = smoothstep(0.0, 0.58, station) * (1.0 - smoothstep(road_length - 2.7, road_length, station));
	float wear = max(track(side, station, -1.0), track(side, station, 1.0));
	float deposits = 0.46 * sin(station * 0.94 + side * 2.4)
		+ 0.34 * sin(station * 1.77 - side * 1.81 + 3.9)
		+ 0.20 * sin(station * 0.37 - side * 3.6 + 1.1);
	float stones = smoothstep(-0.02, 0.74, deposits) * mix(0.35, 0.89, wear);

	vec2 uv = UV * vec2(0.58, 0.53);
	vec3 earth = texture(earth_texture, uv).rgb;
	vec3 gravel = texture(gravel_texture, uv * vec2(1.14, 0.93)).rgb;
	float base_coverage = mix(0.36, 0.53, noise);
	ALBEDO = mix(earth * mix(1.10, 0.86, wear), gravel * 1.07, stones);
	ROUGHNESS = 0.94;
	ALPHA = shoulder * end_fade * mix(base_coverage, 0.94, wear);
}
