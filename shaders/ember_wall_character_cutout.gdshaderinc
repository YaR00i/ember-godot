uniform vec4 actors[4];
uniform vec4 wall_color : source_color = vec4(1.0);
uniform sampler2D wall_texture : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 texture_scale = vec3(1.0);
uniform vec3 texture_offset = vec3(0.0);
uniform float triplanar_sharpness = 1.0;
uniform bool world_triplanar = false;
uniform bool vertex_color = false;
uniform float wall_roughness = 0.85;
uniform float wall_specular = 0.5;
uniform float wall_metallic = 0.0;

#ifndef TRANSPARENT_WALL
instance uniform vec3 wall_half_size = vec3(0.0);
#endif

const float EDGE_PATTERN[16] = { 0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0 };

// Negative inside the union of the party's camera cutouts.
float cutout_distance(vec3 world, vec3 camera) {
	float distance = 1000.0;
	for (int i = 0; i < 4; i++) {
		float radius = actors[i].w;
		if (radius <= 0.0) {
			continue;
		}
		vec3 to_camera = camera - actors[i].xyz;
		float ray_length = length(to_camera);
		vec3 direction = to_camera / max(ray_length, 0.001);
		vec3 delta = world - actors[i].xyz;
		float along = dot(delta, direction);
		vec3 lateral = delta - direction * along;
		vec3 up = vec3(0.0, 1.0, 0.0) - direction * direction.y;
		float height = clamp(dot(lateral, up) / max(dot(up, up), 0.001), -radius * 0.92, radius * 0.92);
		float side = length(lateral - up * height) - radius * 0.97;
		float ends = max(radius * 0.22 - along, along - ray_length);
		distance = min(distance, max(side, ends));
	}
	return distance;
}

#ifndef TRANSPARENT_WALL
float wall_exit(vec3 position, vec3 ray, vec3 half_size) {
	vec3 safe_ray = mix(min(ray, vec3(-0.00001)), max(ray, vec3(0.00001)), greaterThanEqual(ray, vec3(0.0)));
	vec3 far_planes = (sign(safe_ray) * half_size - position) / safe_ray;
	return max(0.0, min(far_planes.x, min(far_planes.y, far_planes.z)));
}

// Find the first place where the view ray reaches solid material inside the wall.
float section_depth(vec3 world, vec3 ray, vec3 camera, float limit) {
	const int SAMPLES = 12;
	float previous = 0.0;
	for (int i = 1; i <= SAMPLES; i++) {
		float next = limit * float(i) / float(SAMPLES);
		if (cutout_distance(world + ray * next, camera) >= 0.0) {
			for (int j = 0; j < 6; j++) {
				float middle = (previous + next) * 0.5;
				if (cutout_distance(world + ray * middle, camera) < 0.0) {
					previous = middle;
				} else {
					next = middle;
				}
			}
			return next;
		}
		previous = next;
	}
	return -1.0;
}

vec3 section_normal(vec3 world, vec3 camera) {
	const vec2 EPSILON = vec2(0.002, 0.0);
	vec3 gradient = vec3(
		cutout_distance(world + EPSILON.xyy, camera) - cutout_distance(world - EPSILON.xyy, camera),
		cutout_distance(world + EPSILON.yxy, camera) - cutout_distance(world - EPSILON.yxy, camera),
		cutout_distance(world + EPSILON.yyx, camera) - cutout_distance(world - EPSILON.yyx, camera)
	);
	return -normalize(gradient);
}
#endif

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float section = 0.0;
#ifndef TRANSPARENT_WALL
	// The original mesh still writes its own depth in the shadow pass.
	DEPTH = FRAGCOORD.z;
#endif
	if (!IN_SHADOW_PASS) {
		float distance = cutout_distance(world, CAMERA_POSITION_WORLD);
#ifndef TRANSPARENT_WALL
		if (wall_half_size.x > 0.0) {
			if (distance < 0.0) {
				vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
				mat3 to_local = inverse(mat3(MODEL_MATRIX));
				float limit = wall_exit(to_local * (world - NODE_POSITION_WORLD), to_local * ray, wall_half_size);
				float depth = section_depth(world, ray, CAMERA_POSITION_WORLD, limit);
				if (depth < 0.0) {
					discard;
				}
				world += ray * depth;
				vec4 view_position = VIEW_MATRIX * vec4(world, 1.0);
				vec4 clip = PROJECTION_MATRIX * view_position;
				DEPTH = (clip.z / clip.w - CLIP_SPACE_FAR) / (1.0 - CLIP_SPACE_FAR);
				NORMAL = normalize(mat3(VIEW_MATRIX) * section_normal(world, CAMERA_POSITION_WORLD));
				LIGHT_VERTEX = view_position.xyz;
				section = 1.0;
			}
		} else
#endif
		{
			float coverage = smoothstep(-0.018, 0.018, distance);
			ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
			if (coverage < (EDGE_PATTERN[cell.x + cell.y * 4] + 0.5) / 16.0) {
				discard;
			}
		}
	}

	vec4 texel = texture(wall_texture, UV * texture_scale.xy + texture_offset.xy);
	if (world_triplanar) {
		vec3 projected = world * texture_scale + texture_offset;
		vec3 weights = pow(abs(normalize(mat3(INV_VIEW_MATRIX) * NORMAL)), vec3(triplanar_sharpness));
		weights /= max(dot(weights, vec3(1.0)), 0.001);
		texel = texture(wall_texture, projected.zy * vec2(-1.0, -1.0)) * weights.x
			+ texture(wall_texture, projected.xz) * weights.y
			+ texture(wall_texture, projected.xy * vec2(1.0, -1.0)) * weights.z;
	}
	vec3 finish = wall_color.rgb * texel.rgb * (vertex_color ? COLOR.rgb : vec3(1.0));
	ALBEDO = mix(finish, mix(finish, wall_color.rgb, 0.65) * 0.82, section);
	ROUGHNESS = wall_roughness;
	SPECULAR = wall_specular;
	METALLIC = wall_metallic;
#ifdef TRANSPARENT_WALL
	ALPHA = wall_color.a * texel.a;
#endif
}
