shader_type fog;

uniform vec3 canopy_center;
uniform vec3 sun_direction = vec3(-0.4, 0.55, -0.5);
uniform float shaft_span = 2.8;
uniform float shaft_reach = 12.0;
uniform float canopy_ground;
uniform float shaft_density = 0.09;
uniform vec4 fog_tint : source_color = vec4(1.0);

float shaft(vec3 offset, float width) {
	vec3 axis = normalize(sun_direction);
	float along = -dot(offset, axis);
	vec3 radial = offset + along * axis;
	float radius = width + max(0.0, along) * 0.038;
	float core = 1.0 - smoothstep(radius * 0.30, radius, length(radial));
	return core * smoothstep(0.0, 1.3, along) * (1.0 - smoothstep(shaft_reach * 0.72, shaft_reach, along));
}

void fog() {
	vec3 side = normalize(vec3(sun_direction.z, 0.0, -sun_direction.x));
	vec3 position = WORLD_POSITION - canopy_center;
	float shafts = shaft(position + side * shaft_span * 0.59, 0.69);
	shafts = max(shafts, shaft(position - side * shaft_span * 0.13, 0.42) * 0.82);
	shafts = max(shafts, shaft(position - side * shaft_span * 0.78, 0.53) * 0.66);
	float height = smoothstep(0.04, 0.48, WORLD_POSITION.y - canopy_ground);
	float edge = 1.0 - smoothstep(0.43, 0.49, max(abs(UVW.x - 0.5), abs(UVW.z - 0.5)));
	DENSITY = shafts * shaft_density * height * edge;
	ALBEDO = fog_tint.rgb;
	EMISSION = vec3(0.0);
}
