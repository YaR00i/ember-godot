// RG: horizontal push. B: weighted height above the observer. A: compression.
global uniform sampler2D ember_plant_motion_field : filter_linear, repeat_disable;
global uniform vec4 ember_plant_motion_area;

vec3 ember_plant_bend(vec3 vertex, mat4 model, float stem) {
	vec3 root = model[3].xyz;
	float uv_scale = ember_plant_motion_area.w;
	if (uv_scale <= 0.0 || stem <= 0.0) {
		return vertex;
	}
	vec2 uv = (root.xz - ember_plant_motion_area.xz) * uv_scale;
	if (any(lessThanEqual(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) {
		return vertex;
	}
	vec4 motion = textureLod(ember_plant_motion_field, uv, 0.0);
	if (motion.a < 0.001) {
		return vertex;
	}
	float root_m = (root.y - ember_plant_motion_area.y) * (uv_scale * 24.0);
	float elevation = abs(root_m - motion.b / max(0.001, motion.a));
	float influence = stem * (1.0 - smoothstep(0.18, 0.62, elevation));
	vec2 local_push = vec2(dot(normalize(model[0].xyz).xz, motion.rg),
		dot(normalize(model[2].xyz).xz, motion.rg));
	vertex.xz += local_push * (vertex.y * influence * 1.24);
	vertex.y *= 1.0 - 0.62 * influence * motion.a;
	return vertex;
}
