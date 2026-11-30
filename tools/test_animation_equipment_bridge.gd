extends SceneTree
## Canonical inventory transactions + real player/visual adapter, without a world/UI.
const Preview=preload("res://addons/animation_workshop/preview.gd")
const Profile=preload("res://addons/animation_workshop/profile.gd")
const Runtime=preload("res://scripts/ember_animation_runtime.gd")
const Visual=preload("res://scripts/ember_hoshi_visual.gd")
const Body=preload("res://scripts/ember_world_item_3d.gd")
var errors:Array[String]=[]
func _initialize():run.call_deferred()
func check(ok:bool,text:String):
	if not ok:errors.append(text);push_error(text)
func run():
	var state:=EmberExploreState.new();state.persistence_enabled=false;state.restore_enabled=false
	var items:={"qa_staff":{"id":"qa_staff","nameRu":"Посох","kind":"weapon_jrpg","atk":4,"stackMax":99},"qa_sword":{"id":"qa_sword","nameRu":"Меч","kind":"weapon_jrpg","atk":5,"stackMax":99}}
	state._item_definitions_cache=items;state._item_definitions_cache_ready=true
	state.party=EmberPartyState.new_game(items);state._sync_compatibility_from_party();state.inventory={"qa_staff":1,"qa_sword":1}
	var lib:AnimationLibrary=load("res://content/animation_workshop/hoshi.tres").duplicate(true)
	var profile:=Profile.read(lib);profile.items.staff.equipment_item="qa_staff";profile.pickup_action="wave"
	profile.loadout={"staff":{"grip":"right","holster":"back"}}
	lib.set_meta(Profile.META,profile)
	var stage:=Preview.new();root.add_child(stage);check(stage.open(lib).is_empty(),"fixture opens")
	stage.assignments.clear_items();stage.assignments.get_parent().remove_child(stage.assignments);stage.assignments.free()
	var rt:=Runtime.new();stage.skeleton.add_child(rt);check(rt.configure(lib,stage.avatar).is_empty(),"runtime config");rt.active=false
	var player:=EmberPlayer.new();player.progress_state=state
	var visual:=Visual.new();visual.actor=player;visual.skeleton=stage.skeleton;visual.animation_runtime=rt;visual.animation_profile=profile
	player._hoshi_visual=visual
	state.progress_changed.connect(player._sync_animation_equipment)
	player._sync_animation_equipment();check(not player.play_assigned_animation(&"staff_draw").is_empty(),"bag item is not equipped")
	check(state.equip_item_for_member("protagonist","qa_staff").ok,"canonical equip")
	check(player.play_assigned_animation(&"staff_draw").is_empty(),"canonical equipped item can draw")
	var inventory:=state.inventory.duplicate(true);var equipment:Dictionary=state.party.protagonist.equipment.duplicate(true)
	rt._process_modification_with_delta(lib.get_animation("staff_draw").get_marker_time(&"grip")+.001)
	check(rt.active_id=="staff" and state.inventory==inventory and state.party.protagonist.equipment==equipment,"grip is visual only")
	check(state.equip_item_for_member("protagonist","qa_sword").ok,"canonical replacement")
	check(rt.active_id.is_empty() and rt.mounts.staff.node.visible,"replaced staff stowed, still owned in bag")
	check(not player.play_assigned_animation(&"staff_cast").is_empty(),"old weapon action blocked")
	rt._process_modification_with_delta(1.)
	# Actual world pickup path calls the player only after the owner commits.
	state.world_items={"qa_pickup":{"itemId":"qa_staff","count":1,"mapId":"landscape_compact"}}
	var body:=Body.new();body.progress_state=state;body.pickup_id="qa_pickup";body.item_id="qa_staff"
	var target:=Node.new();target.name="Pickup";body.add_child(target)
	var before:int=state.inventory.get("qa_staff",0)
	body.take(player)
	check(state.inventory.get("qa_staff",0)==before+1,"pickup grants exactly once")
	check(rt.actions.size()==1 and str(rt.actions[0].id)=="wave","success starts opted-in gesture")
	body.take(player)
	check(state.inventory.get("qa_staff",0)==before+1 and rt.actions.size()==1,"repeated pickup grants/emits nothing")
	player.set_meta("ember_carried_item","fixture");rt.cancel();rt._process_modification_with_delta(1.)
	check(not visual.play_pickup_feedback().is_empty() and rt.actions.is_empty(),"busy hands skip feedback, not inventory commit")
	player.remove_meta("ember_carried_item")
	check(state.equip_item_for_member("protagonist","qa_staff").ok,"reequip for occupied transition")
	check(player.play_assigned_animation(&"staff_draw").is_empty(),"draw before interaction")
	rt._process_modification_with_delta(lib.get_animation("staff_draw").get_marker_time(&"grip")+.001)
	player.set_meta("ember_carried_item","fixture");rt.set_context(&"stand",visual.animation_action_occupied())
	check(rt.active_id.is_empty() and state.party.protagonist.equipment.weapon=="qa_staff","interaction reserves hands and safely stows presentation only")
	player.remove_meta("ember_carried_item")
	var before_reload:=state.combat_party_snapshot();var snapshot:=state.inventory.duplicate(true)
	player._sync_animation_equipment();check(state.combat_party_snapshot()==before_reload and state.inventory==snapshot,"visual resync does not mutate owner")
	rt.profile.items.staff.equipment_item = "staff"
	visual.sync_animation_equipment({"weapon": "lamplighter_staff"})
	check(rt.equipped_item == "lamplighter_staff" and rt.equipped_visual == "staff"
		and rt.mounts.staff.node.visible and not rt.item_action("staff", "equip").is_empty(),
		"new staff uses its base model and draw without replacing the gameplay ID")
	visual.sync_animation_equipment({"weapon": "river_guard_sword"})
	check(rt.equipped_item == "river_guard_sword" and rt.equipped_visual == "sword"
		and rt.mounts.sword.node.visible and not rt.item_action("sword", "equip").is_empty(),
		"new sword uses its base model and draw without replacing the gameplay ID")
	player.free();visual.free();state.free();stage.queue_free();await process_frame
	print("ANIMATION_EQUIPMENT_BRIDGE ","PASS" if errors.is_empty() else "FAIL",errors);quit(0 if errors.is_empty() else 1)
