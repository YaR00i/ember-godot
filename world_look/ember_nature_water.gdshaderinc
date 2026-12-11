#include "res://world_look/ember_nature_wind.gdshaderinc"

global uniform sampler2D ember_nature_mirror : filter_linear, repeat_disable;
global uniform mat4 ember_nature_mirror_clip;
global uniform vec4 ember_nature_mirror_plane; // height, fade height, weight, view distance

// A local planar capture supplies object silhouettes; the caller retains sky at its edges.
vec4 ember_nature_reflection(vec3 at, vec3 normal_world, vec3 camera_at) {
	if (ember_nature_mirror_plane.z <= 0.0) return vec4(0.0);
	float height = ember_nature_mirror_plane.x;
	float distance_fade = 1.0 - smoothstep(ember_nature_mirror_plane.w * 0.56,
		ember_nature_mirror_plane.w, distance(at, camera_at));
	float plane_fade = 1.0 - smoothstep(0.08, ember_nature_mirror_plane.y, abs(at.y - height));
	if (plane_fade * distance_fade <= 0.0) return vec4(0.0);
	vec4 projected = ember_nature_mirror_clip * vec4(at.x, height, at.z, 1.0);
	if (projected.w <= 0.0) return vec4(0.0);
	vec2 uv = projected.xy / projected.w * vec2(0.5, -0.5) + 0.5;
	uv += normal_world.xz * vec2(0.017, 0.023);
	vec2 edge = smoothstep(vec2(0.0), vec2(0.13), min(uv, 1.0 - uv));
	float weight = edge.x * edge.y * plane_fade * distance_fade * ember_nature_mirror_plane.z;
	if (weight <= 0.0) return vec4(0.0);
	vec4 reflection = textureLod(ember_nature_mirror, uv, 0.0);
	return vec4(reflection.rgb, reflection.a * weight);
}

// Continuous crossing bright ridges in world space, filtered before they become subpixel.
float ember_nature_caustic(vec2 at, float time, float depth, float footprint) {
	vec2 drift = ember_nature_heading() * time * 0.17;
	vec2 p = (at - drift) * 6.0;
	float a = sin(p.x + sin(p.y * 0.73 + time * 0.63) * 1.7);
	float b = sin(p.y * 0.88 - p.x * 0.28 + sin(p.x * 0.77 - time * 0.57));
	float ridge = 1.0 - smoothstep(0.06, 0.29, abs(a + b * 0.67));
	return ridge * smoothstep(0.025, 0.13, depth) * (1.0 - smoothstep(0.55, 1.75, depth))
		* (1.0 - smoothstep(0.05, 0.20, footprint));
}
