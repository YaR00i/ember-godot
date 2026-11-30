uniform vec3 cloud_origin = vec3(0.0);
uniform float cloud_unit = 1.0;
uniform vec2 cloud_offset = vec2(0.0);
uniform float cloud_cover = 0.61;
uniform vec3 cloud_sun_direction = vec3(0.3, 0.8, 0.4);
uniform vec3 cloud_sun_tint = vec3(1.0);
uniform float cloud_daylight = 1.0;

const float CLOUD_BASE_M = 79.0;
const float CLOUD_DEPTH_M = 24.0;

float hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1,0)), f.x),
		mix(hash2(i + vec2(0,1)), hash2(i + vec2(1,1)), f.x), f.y);
}

// The distant cloud field from the flight trial.
float cloud_layer(vec2 p) {
	return noise2(p) * 0.55 + noise2(p * 2.1) * 0.28 + noise2(p * 4.3) * 0.12 + noise2(p * 8.5) * 0.05;
}

float cloud_coverage(vec2 point_m) {
	vec2 p = (point_m - cloud_offset) * vec2(0.014, 0.017) + vec2(5.2, 2.8);
	vec2 billows = vec2(noise2(p * 3.5), noise2(p * 3.5 + 11.7)) - 0.5;
	float edge = mix(0.69, 0.37, cloud_cover);
	return smoothstep(edge - 0.035, edge + 0.105, cloud_layer(p + billows * 0.38));
}

float cloud_sun_occlusion(vec3 point_m) {
	vec2 sun_slope = cloud_sun_direction.xz / max(cloud_sun_direction.y, 0.12);
	vec2 entry = point_m.xz + sun_slope * (CLOUD_BASE_M - point_m.y);
	float low_cloud = cloud_coverage(entry + sun_slope * (CLOUD_DEPTH_M * 0.2));
	float high_cloud = cloud_coverage(entry + sun_slope * (CLOUD_DEPTH_M * 0.65));
	return smoothstep(0.05, 0.56, max(low_cloud, high_cloud));
}
