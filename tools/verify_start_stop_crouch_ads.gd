extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Verify (Patrick 2026-12-19): start/stop clips exist + move,
## crouch L/R contact speeds, ADS aim grip distances while
## strafing. Run:
##   godot --headless --path . res://tools/verify_start_stop_crouch_ads.tscn

var anim: CharacterAnimation

func _ready() -> void:
	anim = CharacterAnimation.new()
	add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	await get_tree().physics_frame
	_inventory()
	await _ads_grip()
	await _crouch_drive()
	await _grip_over_time()
	_clip_motion()
	get_tree().quit()

func _inventory() -> void:
	var player: AnimationPlayer = anim.anim_player
	for lib_name in player.get_animation_library_list():
		var lib: AnimationLibrary = player.get_animation_library(lib_name)
		for clip in lib.get_animation_list():
			var low: String = clip.to_lower()
			if "enter" in low or "stop" in low or "start" in low or "crouch" in low:
				var a: Animation = lib.get_animation(clip)
				print("[CLIP] ", lib_name, "/", clip, " len=", snappedf(a.length, 0.001),
					" tracks=", a.get_track_count(), " loop=", a.loop_mode)
	print("[FLAGS] sprint_enter=", anim.get("_has_sprint_enter"),
		" sprint_stop=", anim.get("_has_sprint_stop"),
		" shooter=", anim.get("_has_shooter"), " ads=", anim.get("_has_ads"))

func _bone(bn: String) -> Vector3:
	# World space: get_bone_global_pose is SKELETON space and the GLB
	# skeleton node carries a rotated global basis, so comparing the
	# raw origin to marker global_position read a phantom 8-10 cm
	# hand-to-grip offset in ADS/hip strafe (hands offset laterally
	# from the skeleton origin) while ADS idle/fwd read 0-5 mm.
	# World-corrected, every state reads 0-2 mm, matching the
	# analytic CharacterAnimation.hand_marker_distances().
	return anim.skeleton.global_transform \
		* anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone(bn)).origin

func _ads_grip() -> void:
	# ADS strafe left/right + ADS idle: hand_l to foregrip marker,
	# hand_r to grip marker, muzzle height vs hand height.
	for spec in [["ADS_IDLE", 0.0, Vector2(0, 1)], ["ADS_LEFT", 2.0, Vector2(-1, 0)],
			["ADS_RIGHT", 2.0, Vector2(1, 0)], ["ADS_FWD", 2.0, Vector2(0, 1)],
			["HIP_LEFT", 2.0, Vector2(-1, 0)], ["HIP_RIGHT", 2.0, Vector2(1, 0)]]:
		var ads: bool = String(spec[0]).begins_with("ADS")
		for i in range(90):
			anim.drive_remote(float(spec[1]), CharacterAnimation.RemoteState.MOVE, ads, spec[2])
			await get_tree().physics_frame
		var grip: Marker3D = anim.get("_grip_marker")
		var fore: Marker3D = anim.get("_foregrip_marker")
		var muzzle: Marker3D = anim.get("_muzzle_marker")
		var hl := _bone("hand_l")
		var hr := _bone("hand_r")
		print("[GRIP] ", spec[0],
			" hand_l->foregrip=", snappedf(hl.distance_to(fore.global_position), 0.001),
			" hand_r->grip=", snappedf(hr.distance_to(grip.global_position), 0.001),
			" hands_spread=", snappedf(hl.distance_to(hr), 0.001),
			" muzzle=", muzzle.global_position, " hand_l=", hl, " hand_r=", hr)

func _crouch_drive() -> void:
	for spec in [["CROUCH_LEFT", Vector2(-1, 0)], ["CROUCH_RIGHT", Vector2(1, 0)],
			["CROUCH_FWD", Vector2(0, 1)]]:
		for i in range(90):
			anim.drive_remote(1.5, CharacterAnimation.RemoteState.CROUCH, false, spec[1])
			await get_tree().physics_frame
		print("[CROUCH] ", spec[0], " pelvis=", _bone("pelvis"),
			" foot_l=", _bone("foot_l"), " foot_r=", _bone("foot_r"))

func _grip_over_time() -> void:
	for spec in [["ADS_LEFT", Vector2(-1, 0)], ["ADS_RIGHT", Vector2(1, 0)]]:
		var lo_l := 9.0
		var hi_l := 0.0
		var lo_r := 9.0
		var hi_r := 0.0
		for i in range(180):
			anim.drive_remote(2.0, CharacterAnimation.RemoteState.MOVE, true, spec[1])
			await get_tree().physics_frame
			if i >= 60:
				var dl: float = _bone("hand_l").distance_to((anim.get("_foregrip_marker") as Marker3D).global_position)
				var dr: float = _bone("hand_r").distance_to((anim.get("_grip_marker") as Marker3D).global_position)
				lo_l = minf(lo_l, dl); hi_l = maxf(hi_l, dl)
				lo_r = minf(lo_r, dr); hi_r = maxf(hi_r, dr)
		print("[GRIP-T] ", spec[0], " hand_l ", snappedf(lo_l, 0.001), "..", snappedf(hi_l, 0.001),
			" hand_r ", snappedf(lo_r, 0.001), "..", snappedf(hi_r, 0.001))

func _clip_motion() -> void:
	# Play clips directly on a fresh rig: pelvis/foot travel range
	# proves the clip actually moves (not frozen/dead tracks).
	var rig: Node = load("res://assets/characters/character-ual-standard.glb").instantiate()
	add_child(rig)
	var player: AnimationPlayer = rig.get_node("AnimationPlayer")
	for lib_name in anim.anim_player.get_animation_library_list():
		if lib_name == "":
			continue
		player.add_animation_library(lib_name, anim.anim_player.get_animation_library(lib_name))
	var skel: Skeleton3D = null
	var stack: Array = [rig]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		for c in n.get_children():
			stack.append(c)
	for clip in ["wz/WZ_Sprint_Enter", "wz/WZ_Sprint_Stop", "wz/WZ_Sprint_Stop_Left",
			"wz/WZ_Sprint_Stop_Right", "cinevva/sprint_enter", "authored/sprint_stop",
			"rigfix/crouch_left", "rigfix/crouch_right", "rigfix/crouch_fwd"]:
		player.play(clip)
		var pelvis0: Vector3 = skel.get_bone_global_pose(skel.find_bone("pelvis")).origin
		var foot0: Vector3 = skel.get_bone_global_pose(skel.find_bone("foot_l")).origin
		var pelvis_range := 0.0
		var foot_range := 0.0
		var contact_speeds: Array = []
		var prev_foot := {}
		var steps: int = int(player.current_animation_length * 30.0)
		for i in range(steps):
			player.advance(1.0 / 30.0)
			skel.force_update_all_bone_transforms()
			var pelvis: Vector3 = skel.get_bone_global_pose(skel.find_bone("pelvis")).origin
			pelvis_range = maxf(pelvis_range, pelvis.distance_to(pelvis0))
			for bn in ["foot_l", "foot_r"]:
				var fp: Vector3 = skel.get_bone_global_pose(skel.find_bone(bn)).origin
				if bn == "foot_l":
					foot_range = maxf(foot_range, fp.distance_to(foot0))
				if prev_foot.has(bn) and fp.y < 0.12:
					contact_speeds.append(Vector2(fp.x, fp.z).distance_to(
						Vector2((prev_foot[bn] as Vector3).x, (prev_foot[bn] as Vector3).z)) * 30.0)
				prev_foot[bn] = fp
		contact_speeds.sort()
		var med: float = contact_speeds[contact_speeds.size() / 2] if not contact_speeds.is_empty() else 0.0
		print("[MOTION] ", clip, " pelvis_range=", snappedf(pelvis_range, 0.001),
			" foot_range=", snappedf(foot_range, 0.001),
			" contact_med=", snappedf(med, 0.001))
