// L1 octahedral impostor: the last LOD made by ScatterLayer "Generate LODs". A flat card that always faces the
// camera and shows the object as it was baked from the three nearest of views x views directions, blended.
// Albedo and object-space normals were captured, so the card is lit and shadowed like a mesh.
// oct_encode, oct_decode and frame_basis must match src/core/auto_lod.h (the baker).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_atlas : filter_linear_mipmap, repeat_disable;
uniform float views = 12.0; // views per side of the atlas
uniform bool hemisphere = true; // only views from above and the side were baked
uniform vec3 center = vec3(0.0); // object space
uniform float radius = 1.0; // half the width of one view (m, object space)
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float backlight : hint_range(0.0, 1.0) = 0.0; // light shining through from behind (leaves); set by the baker from the materials

varying vec2 uv_a;
varying vec2 uv_b;
varying vec2 uv_c;
varying flat vec2 frame_a;
varying flat vec2 frame_b;
varying flat vec2 frame_c;
varying vec3 weights;

vec2 oct_encode(vec3 n) {
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	vec2 p = n.xz;
	if (hemisphere) return vec2(p.x + p.y, p.x - p.y);
	if (n.y < 0.0) p = (1.0 - abs(p.yx)) * vec2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
	return p;
}

vec3 oct_decode(vec2 e) {
	vec2 p = hemisphere ? vec2(0.5 * (e.x + e.y), 0.5 * (e.x - e.y)) : e;
	vec3 n = vec3(p.x, 1.0 - abs(p.x) - abs(p.y), p.y);
	if (n.y < 0.0) {
		if (hemisphere) n.y = 0.0;
		else {
			float t = -n.y;
			n.x += n.x >= 0.0 ? -t : t;
			n.z += n.z >= 0.0 ? -t : t;
		}
	}
	return normalize(n);
}

void frame_basis(vec3 d, out vec3 x, out vec3 y) {
	vec3 up = abs(d.y) > 0.999 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
	x = normalize(cross(up, d));
	y = cross(d, x);
}

// where object-space point p, seen along v, lands in view `frame` (0..1, y down)
vec2 frame_uv(vec3 p, vec3 v, vec2 frame) {
	vec3 d = oct_decode((frame + 0.5) / views * 2.0 - 1.0);
	vec3 x, y;
	frame_basis(d, x, y);
	vec3 h = p - center;
	float dv = dot(v, d);
	h -= v * dot(h, d) / (abs(dv) > 0.001 ? dv : 0.001); // slide along the line of sight onto the view's plane
	return vec2(dot(h, x), -dot(h, y)) / (2.0 * radius) + 0.5;
}

void vertex() {
	mat4 inv = inverse(MODEL_MATRIX);
	vec3 v;
	bool ortho = PROJECTION_MATRIX[3][3] != 0.0; // the sun's shadow pass (or an orthographic camera)
	if (ortho) v = (inv * vec4(INV_VIEW_MATRIX[2].xyz, 0.0)).xyz;
	else v = (inv * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz - center;
	v = normalize(v);
	// the card faces the camera. For the sun's shadows it faces the sun and sits a radius further away from it: the
	// shadow on the ground stays where it is, but the card no longer cuts through the visible one (which would
	// shadow half of it along a straight line)
	vec3 bx, by;
	frame_basis(v, bx, by);
	VERTEX = center - (ortho ? v * radius : vec3(0.0)) + (bx * VERTEX.x + by * VERTEX.y) * radius;
	NORMAL = v;
	// the three views around this direction, and how much of each
	vec3 lv = v;
	if (hemisphere && lv.y < 0.0) lv = normalize(vec3(lv.x, 0.0, lv.z) + vec3(0.0, 1e-4, 0.0));
	vec2 g = (oct_encode(lv) * 0.5 + 0.5) * views - 0.5;
	vec2 base = floor(g);
	vec2 f = g - base;
	if (f.x + f.y < 1.0) {
		frame_a = base; frame_b = base + vec2(1.0, 0.0); frame_c = base + vec2(0.0, 1.0);
		weights = vec3(1.0 - f.x - f.y, f.x, f.y);
	} else {
		frame_a = base + vec2(1.0); frame_b = base + vec2(0.0, 1.0); frame_c = base + vec2(1.0, 0.0);
		weights = vec3(f.x + f.y - 1.0, 1.0 - f.x, 1.0 - f.y);
	}
	frame_a = clamp(frame_a, vec2(0.0), vec2(views - 1.0));
	frame_b = clamp(frame_b, vec2(0.0), vec2(views - 1.0));
	frame_c = clamp(frame_c, vec2(0.0), vec2(views - 1.0));
	vec3 p = VERTEX + (ortho ? v * radius : vec3(0.0)); // the point on the card through the centre
	uv_a = frame_uv(p, v, frame_a);
	uv_b = frame_uv(p, v, frame_b);
	uv_c = frame_uv(p, v, frame_c);
}

// outside the view: its colour at the border (so blending doesn't darken), but transparent
vec4 fetch(sampler2D tex, vec2 frame, vec2 uv) {
	vec4 t = texture(tex, (frame + clamp(uv, vec2(0.0), vec2(1.0))) / views);
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) t.a = 0.0;
	return t;
}

void fragment() {
	vec4 col = fetch(albedo_atlas, frame_a, uv_a) * weights.x + fetch(albedo_atlas, frame_b, uv_b) * weights.y + fetch(albedo_atlas, frame_c, uv_c) * weights.z;
	vec3 n = fetch(normal_atlas, frame_a, uv_a).rgb * weights.x + fetch(normal_atlas, frame_b, uv_b).rgb * weights.y + fetch(normal_atlas, frame_c, uv_c).rgb * weights.z;
	n = normalize(n * 2.0 - 1.0 + vec3(0.0, 1e-5, 0.0)); // weights add up to 1
	ALBEDO = col.rgb;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = roughness_value;
	BACKLIGHT = col.rgb * backlight;
}
