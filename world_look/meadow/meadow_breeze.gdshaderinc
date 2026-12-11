#include "res://world_look/ember_nature_wind.gdshaderinc"

// The wind lives in world XZ. Bend each rotated plant along that same direction.
vec2 meadow_local_breeze(mat4 model, float tip) {
	vec2 root = model[3].xz;
	float time = ember_nature_phase(TIME);
	vec2 breeze = ember_nature_breeze(root, time);
	float flutter = sin(time * 3.8 + dot(root, vec2(2.4, 1.7))) * 0.12;
	breeze += vec2(-breeze.y, breeze.x) * flutter;
	return vec2(dot(normalize(model[0].xyz).xz, breeze),
		dot(normalize(model[2].xyz).xz, breeze)) * tip * tip;
}
