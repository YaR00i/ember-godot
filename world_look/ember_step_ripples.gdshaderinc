// Foot plants and bow contacts share the water surface's normal and foam.
uniform int ember_step_count = 0;
uniform vec4 ember_step_area;
uniform vec4 ember_step_marks[8];
uniform vec4 ember_step_motion[8];
uniform vec2 ember_step_heading[8];

// Compact crest profile with a zero slope and continuous edge. Its derivative
// is used by refraction and lighting, while the top can carry foam.
float ember_contact_crest(float offset) {
	float profile = max(0.0, 1.0 - offset * offset);
	return profile * profile;
}

vec3 ember_bow_wave(vec2 away, vec2 heading, vec4 mark, float spread, float age) {
	vec2 across = vec2(-heading.y, heading.x);
	float forward = dot(away, heading);
	float side = dot(away, across);
	float run = max(-forward, 0.0);
	float growth = age * spread;
	float wake_end = min(3.0, mark.z * 1.5 + 2.6 * age);
	float envelope = smoothstep(0.014, 0.14, age) * (1.0 - smoothstep(0.53, 2.45, age))
		* (1.0 - smoothstep(wake_end * 0.52, wake_end, run));
	if (envelope < 0.001) return vec3(0.0);

	// A rounded bow joins two diverging flanks. After release the crest
	// drifts with the water and loses the part that touched the bow first.
	float nose = max(forward, 0.0);
	vec2 half_ellipse = vec2(side, nose * 0.92);
	float distance = length(half_ellipse);
	float reach = mark.z * 0.55 + growth + run * 0.30;
	float width = 0.13 + age * 0.066;
	float edge = distance - reach;
	if (edge > width || edge < -width * 2.65) return vec3(0.0);
	float curl = sin(run * 5.3 + side * 4.1 + mark.x * 2.1 + mark.y) * min(0.085, age * 0.10);
	float front = (edge + curl) / width;
	float followed = (front + 1.36) * 0.82;
	float crest = ember_contact_crest(front);
	float after = ember_contact_crest(followed);
	float strength = envelope * mark.w;
	vec2 gradient = (across * side + heading * nose * 0.8464) / max(distance, 0.04);
	gradient += heading * (0.30 * smoothstep(0.0, 0.20, run));
	float slope = (front * crest * 1.94 - followed * after * 0.54) * strength;

	float fragment = sin(run * 13.2 + side * 5.4 + mark.x * 1.7)
		+ 0.47 * sin(run * 23.8 - side * 11.6 + mark.y * 1.8);
	float segments = smoothstep(-0.25, 0.85, fragment);
	float fresh = (1.0 - smoothstep(0.18, 0.90, age)) * (1.0 - smoothstep(0.26, 0.72, run));
	float caught = crest * mix(segments * 0.59, 0.88, fresh);
	float stretched = after * smoothstep(0.24, 0.93, fragment) * 0.20
		* smoothstep(0.19, 0.65, run) * (1.0 - smoothstep(0.75, 2.12, age));
	return vec3(gradient * slope, max(caught, stretched) * strength);
}

vec4 ember_step_wave(vec2 world, float clock) {
	vec4 wave = vec4(0.0);
	if (ember_step_count == 0 || any(lessThan(world, ember_step_area.xy))
			|| any(greaterThan(world, ember_step_area.zw))) return wave;
	for (int index = 0; index < ember_step_count; index++) {
		vec4 mark = ember_step_marks[index];
		vec4 motion = ember_step_motion[index];
		float age = clock - motion.z;
		bool wake = motion.w < 0.0;
		float lifetime = wake ? 2.45 : 1.24;
		if (age < 0.0 || age >= lifetime) continue;
		vec2 away = world - mark.xy - motion.xy * age;
		vec2 heading = ember_step_heading[index];
		if (wake) {
			vec3 bow = ember_bow_wave(away, heading, mark, -motion.w, age);
			wave.xy += bow.xy;
			wave.z = max(wave.z, bow.z);
			continue;
		}

		float reach = mark.z * 0.38 + motion.w * age;
		if (dot(away, away) > (reach + 0.45) * (reach + 0.45)) continue;
		float distance = length(away);
		vec2 radial = away / max(distance, 0.04);
		float ahead = dot(radial, heading);
		float sideways = dot(radial, vec2(-heading.y, heading.x));
		float whole_ring = reach * (1.0 + 0.16 * ahead + 0.045 * sideways * sin(mark.x * 3.9 + mark.y));
		float width = mix(0.14, 0.24, age / lifetime);
		float front = (distance - whole_ring) / width;
		float followed = (front + 1.43) * 0.84;
		float life = smoothstep(0.0, 0.078, age) * (1.0 - smoothstep(0.35, lifetime, age));
		float strength = mark.w * life * (0.74 + 0.26 * abs(sideways));
		float crest = ember_contact_crest(front);
		float after = ember_contact_crest(followed);
		wave.xy += radial * (front * crest * 1.95 - followed * after * 0.69) * strength;

		// The foot first pushes a short bright arc, then fragments on the
		// front and a few thin remnants separate on the trailing surface.
		float arc = sin(ahead * 5.3 + sideways * 4.6 + mark.x * 2.7 + mark.y)
			+ 0.47 * sin(sideways * 14.3 - ahead * 9.1 + mark.y * 1.8);
		float fresh = (1.0 - smoothstep(0.08, 0.35, age)) * smoothstep(-0.87, 0.25, ahead);
		float foam_segments = smoothstep(mix(-0.81, 0.12, 1.0 - fresh), 0.94, arc);
		float striking = mix(0.31, 0.81, 1.0 - smoothstep(0.18, 0.86, age));
		float ring_foam = crest * foam_segments * striking;
		float trail_foam = after * smoothstep(0.33, 1.20, arc) * 0.23
			* smoothstep(0.11, 0.29, age) * (1.0 - smoothstep(0.55, 1.04, age));
		wave.z = max(wave.z, max(ring_foam, trail_foam) * strength);
		float foot_tap = 1.0 - smoothstep(mark.z * 0.50, mark.z + 0.14, length(world - mark.xy));
		wave.w = max(wave.w, foot_tap * (1.0 - smoothstep(0.26, 0.75, age)));
	}
	wave.xy /= max(1.0, length(wave.xy) / 0.82);
	return wave;
}
