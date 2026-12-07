extends RefCounted
## Queries the active map's water and ground. Useful from both the mode and its tests.

const MIN_DEPTH := 0.34
const SETBACK := 0.26
const TEST_OFFSETS := [0.0, -0.52, 0.52, -1.05, 1.05, -1.57, 1.57, 3.14]

static func runoff_of(water: Node) -> Node3D:
	if not is_instance_valid(water): return null
	return water.get("runoff") as Node3D


static func bank_target(player: CharacterBody3D, water: Node, reach: float, zone: Area3D = null, require_zone := false) -> Dictionary:
	var solver := runoff_of(water)
	if solver == null or not solver.initialized: return {}
	var origin := player.global_position
	var eyes := origin + Vector3.UP * 1.4
	var forward: Vector3 = player.interaction_forward()
	var current: Vector4 = solver.sample_flotation(Vector2(origin.x, origin.z))
	if is_finite(current.x) and current.x > origin.y + SETBACK: return {}
	var zones: Array[Node] = []
	if is_instance_valid(zone): zones.append(zone)
	if zones.is_empty() and require_zone:
		zones = player.get_tree().get_nodes_in_group(&"ember_fishing_zone")
	if require_zone and zones.is_empty(): return {}
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eyes, eyes, 1, [player.get_rid()])
	# Choose the first usable cast in each nearby heading, keeping an open lane
	# through the bank and a short reach for the landing animation.
	for angle: float in TEST_OFFSETS:
		var direction := forward.rotated(Vector3.UP, angle)
		for fraction: float in [0.52, 0.72, 0.94, 0.35]:
			var point := origin + direction * reach * fraction
			var sample: Vector4 = solver.sample_flotation(Vector2(point.x, point.z))
			if not is_finite(sample.x) or sample.w < MIN_DEPTH: continue
			point.y = sample.x
			if point.y > origin.y + 0.22 or point.y < origin.y - 3.8: continue
			query.to = point + Vector3.UP * 0.10
			if not space.intersect_ray(query).is_empty(): continue
			var region: String = water.nature_region_at(point, sample.x)
			var kind := habitat(water, region)
			var accepted: Area3D
			for rule in zones:
				if rule.allows(player, point, sample.w, kind):
					accepted = rule
					break
			if not zones.is_empty() and accepted == null: continue
			return {"point": point, "depth": sample.w, "region": region, "habitat": kind, "zone": accepted}
	return {}


static func habitat(water: Node, region: String) -> String:
	if region == "sea": return "sea"
	var label: Dictionary = water.nature_region_labels.get(region, {})
	return "river" if region == "rivers" or label.get("parent") == "rivers" else "lake"
