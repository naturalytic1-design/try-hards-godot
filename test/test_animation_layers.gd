## Animation layers tests — ENGINE-SPEC §3/§5/§10 (Step 2).
## Covers: 0 unresolved tracks across every loaded library, explicit
## blend times, root motion off, retargeted rifle Layer B clips +
## OneShots, tac-sprint blend point, ladder clip, Layer C pitch
## aim-offset / lean / flinch (measured bone displacement), hand IK
## distances + reload disable/0.1 s re-enable, foot slide < 3 cm/step
## at walk and sprint, viewmodel pose table == approved constants
## with hip/ADS/sprint GunRoot transforms unchanged, inspect plays
## and fire cancels it (§4).
## Run headless (batch dir symlink, see test_blend_engine header):
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://.gut-batch -gexit
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const STEP := 1.0 / 60.0

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func _alive(anim: CharacterAnimation) -> AnimationNodeBlendTree:
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	return life.get_node("Alive") as AnimationNodeBlendTree

func _drive(anim: CharacterAnimation, frames: int, speed: float = 0.0,
		state: int = CharacterAnimation.RemoteState.IDLE, ads: bool = false,
		pitch: float = 0.0, lean: float = 0.0) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, ads, Vector2(0.0, 1.0), pitch, lean)
		await get_tree().physics_frame

func _bone_pos(anim: CharacterAnimation, bone_name: String) -> Vector3:
	var idx: int = anim.skeleton.find_bone(bone_name)
	return anim.skeleton.get_bone_global_pose(idx).origin

# --- §10: 0 unresolved animation tracks ---
func test_zero_unresolved_tracks() -> void:
	var anim := _make_anim()
	var player: AnimationPlayer = anim.anim_player
	var root_node: Node = player.get_node(player.root_node)
	var unresolved: Array[String] = []
	var checked := 0
	for lib_name in player.get_animation_library_list():
		var lib: AnimationLibrary = player.get_animation_library(lib_name)
		for clip_name in lib.get_animation_list():
			var clip: Animation = lib.get_animation(clip_name)
			for t in range(clip.get_track_count()):
				checked += 1
				var path: NodePath = clip.track_get_path(t)
				var node: Node = root_node.get_node_or_null(NodePath(path.get_concatenated_names()))
				if node == null:
					unresolved.append("%s/%s track %d: node %s" % [lib_name, clip_name, t, path])
					continue
				if path.get_subname_count() > 0 and node is Skeleton3D:
					var bone: String = path.get_subname(0)
					if (node as Skeleton3D).find_bone(bone) < 0:
						unresolved.append("%s/%s track %d: bone %s" % [lib_name, clip_name, t, bone])
	print("[STEP2] unresolved tracks: %d (checked %d tracks in %d libraries)" % [
		unresolved.size(), checked, player.get_animation_library_list().size()])
	for u in unresolved.slice(0, 10):
		print("[STEP2]   unresolved: ", u)
	assert_eq(unresolved.size(), 0, "0 unresolved animation tracks (§10)")

# --- §10: explicit blend times + root motion off ---
func test_explicit_blend_times_and_no_root_motion() -> void:
	var anim := _make_anim()
	var allowed: Array = BlendEngine.TRANSITION_TIMES.values()
	var alive := _alive(anim)
	var oneshots := 0
	for node_name in alive.get_node_list():
		var node: AnimationNode = alive.get_node(node_name)
		if node is AnimationNodeOneShot:
			oneshots += 1
			var shot := node as AnimationNodeOneShot
			assert_gt(shot.fadein_time, 0.0, "%s fadein explicit > 0" % node_name)
			assert_gt(shot.fadeout_time, 0.0, "%s fadeout explicit > 0" % node_name)
			assert_true(_in_times(allowed, shot.fadein_time),
				"%s fadein %.2f is a BlendEngine transition time" % [node_name, shot.fadein_time])
			assert_true(_in_times(allowed, shot.fadeout_time),
				"%s fadeout %.2f is a BlendEngine transition time" % [node_name, shot.fadeout_time])
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var transitions := 0
	for i in range(life.get_transition_count()):
		var tr: AnimationNodeStateMachineTransition = life.get_transition(i)
		transitions += 1
		assert_true(_in_times(allowed, tr.xfade_time),
			"transition %s->%s xfade %.2f is a BlendEngine time" % [
				life.get_transition_from(i), life.get_transition_to(i), tr.xfade_time])
	print("[STEP2] explicit blend times: %d OneShots, %d state transitions, all in BlendEngine table" % [
		oneshots, transitions])
	assert_gt(oneshots, 8, "the OneShot chain exists")
	# Root motion off (§3): no root-motion track on the tree, and the
	# locomotion clips are in-place (pelvis horizontal travel ~0).
	assert_eq(str(anim.anim_tree.root_motion_track), "", "root motion track unset (off)")
	for clip_name in ["extra/Walk", "extra/Sprint", "rifle/tac_sprint", "rifle/ladder_up"]:
		var clip: Animation = anim.anim_player.get_animation(clip_name)
		assert_not_null(clip, "%s loaded" % clip_name)
		var travel := _pelvis_horizontal_travel(clip)
		print("[STEP2] %s pelvis horizontal travel %.3f m" % [clip_name, travel])
		assert_lt(travel, 0.10, "%s is in-place (root motion off)" % clip_name)

func _in_times(allowed: Array, value: float) -> bool:
	for v in allowed:
		if absf(float(v) - value) < 0.001:
			return true
	return false

func _pelvis_horizontal_travel(clip: Animation) -> float:
	for t in range(clip.get_track_count()):
		if clip.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not str(clip.track_get_path(t)).ends_with(":pelvis"):
			continue
		var n: int = clip.track_get_key_count(t)
		if n < 2:
			return 0.0
		var a: Vector3 = clip.track_get_key_value(t, 0)
		var b: Vector3 = clip.track_get_key_value(t, n - 1)
		return Vector2(b.x - a.x, b.z - a.z).length()
	return 0.0

# --- Layer B: retargeted rifle clips + OneShots + tac/ladder ---
func test_rifle_layer_b_clips_and_oneshots() -> void:
	var anim := _make_anim()
	for clip_name in ["rifle/rifle_ads_idle", "rifle/rifle_ads_walk", "rifle/rifle_hipfire",
			"rifle/rifle_reload", "rifle/rifle_swap", "rifle/knife_swing",
			"rifle/grenade_throw", "rifle/tac_sprint", "rifle/ladder_up",
			"rifle/ladder_down", "rifle/dive"]:
		assert_true(anim.anim_library_has(clip_name), "%s retargeted clip loaded" % clip_name)
	var alive := _alive(anim)
	for node_name in ["FireShot", "ReloadShot", "ReloadRifleShot", "SwapShot",
			"KnifeShot", "GrenadeShot", "DiveShot", "LadderShot"]:
		assert_true(alive.has_node(node_name), "%s OneShot built" % node_name)
	# Fire fade is the §3 0.04 s.
	var fire_shot := alive.get_node("FireShot") as AnimationNodeOneShot
	assert_almost_eq(fire_shot.fadein_time, 0.04, 0.001, "fire fade-in 0.04 s (§3)")
	# Tac-sprint Blend2 branch (not a BlendSpace point: gait mixing
	# at sprint speed slid feet 21 cm/step, measured).
	assert_true(alive.has_node("TacBlend"), "tac-sprint Blend2 branch built")
	assert_true(alive.has_node("TacSprint"), "tac-sprint clip node built")
	# ADS branch feeds the rifle ads clips.
	var ads_space := alive.get_node("AdsLocomotion") as AnimationNodeBlendSpace1D
	var ads_clip: String = (ads_space.get_blend_point_node(0) as AnimationNodeAnimation).animation
	assert_eq(ads_clip, "kevin/kevin_rifle_aim", "ADS branch plays Kevin Iglesias rifle aim (retargeted 2026-12-13)")
	print("[STEP2] Layer B: rifle clips + 8 OneShots + tac branch built, ADS plays Kevin aim")
	# Ladder drive: hands reach up (climb pose), pelvis stays in place.
	await _drive(anim, 10)
	var idle_hand_y: float = maxf(_bone_pos(anim, "hand_l").y, _bone_pos(anim, "hand_r").y)
	await _drive(anim, 45, 0.0, CharacterAnimation.RemoteState.LADDER)
	var ladder_hand_y: float = maxf(_bone_pos(anim, "hand_l").y, _bone_pos(anim, "hand_r").y)
	print("[STEP2] ladder: max hand height idle %.3f -> ladder %.3f m" % [idle_hand_y, ladder_hand_y])
	assert_gt(ladder_hand_y, idle_hand_y + 0.15, "ladder clip raises hands to climb")

# --- Layer C: pitch aim-offset + lean + flinch (measured) ---
func test_layer_c_pitch_lean_flinch() -> void:
	var anim := _make_anim()
	await _drive(anim, 10)
	# Forward sign from the toes (skeleton space).
	var toe_forward: float = signf(_bone_pos(anim, "ball_l").z - _bone_pos(anim, "foot_l").z)
	if toe_forward == 0.0:
		toe_forward = 1.0
	var head_neutral: Vector3 = _bone_pos(anim, "Head")
	# Look fully up (+89 deg): spine bends back, head moves opposite
	# the toe-forward direction and the bend caps at AIM_PITCH_MAX.
	await _drive(anim, 5, 0.0, CharacterAnimation.RemoteState.IDLE, false, deg_to_rad(89.0))
	anim.additive_driver._process_modification()
	var head_up: Vector3 = _bone_pos(anim, "Head")
	var bend_up: float = anim.additive_driver.aim_bend()
	# Look fully down.
	await _drive(anim, 5, 0.0, CharacterAnimation.RemoteState.IDLE, false, deg_to_rad(-89.0))
	anim.additive_driver._process_modification()
	var head_down: Vector3 = _bone_pos(anim, "Head")
	print("[STEP2] pitch offset: bend@+89deg=%.3f rad (cap %.2f), head z neutral %.3f up %.3f down %.3f (toe fwd sign %.0f)" % [
		bend_up, BlendEngine.AIM_PITCH_MAX, head_neutral.z, head_up.z, head_down.z, toe_forward])
	assert_almost_eq(bend_up, BlendEngine.AIM_PITCH_MAX, 0.001, "aim bend caps at 1.0 rad")
	assert_lt((head_up.z - head_neutral.z) * toe_forward, -0.05,
		"looking up bends spine back (head opposite forward)")
	assert_gt((head_down.z - head_neutral.z) * toe_forward, 0.05,
		"looking down bends spine forward")
	# Lean right: head moves toward the character's right (hand_r side).
	var right_sign: float = signf(_bone_pos(anim, "hand_r").x - _bone_pos(anim, "hand_l").x)
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE, false, 0.0, 1.0)
	anim.additive_driver._process_modification()
	var head_lean: Vector3 = _bone_pos(anim, "Head")
	print("[STEP2] lean right: head x neutral %.3f -> lean %.3f (right sign %.0f), lean=%.2f" % [
		head_neutral.x, head_lean.x, right_sign, anim.additive_driver.lean()])
	assert_gt((head_lean.x - head_neutral.x) * right_sign, 0.03,
		"lean right rolls spine toward character right (<=12 deg)")
	# Flinch: triggers, peaks, decays inside 0.15 s.
	await _drive(anim, 20)
	anim.play_flinch(1.0)
	anim.additive_driver.tick(0.075) # envelope peak
	var peak: float = anim.additive_driver.flinch_amount()
	anim.additive_driver._process_modification()
	var head_flinch: Vector3 = _bone_pos(anim, "Head")
	anim.additive_driver.tick(0.10) # past 0.15 s total
	var after: float = anim.additive_driver.flinch_amount()
	print("[STEP2] flinch: peak envelope %.2f, after 0.175 s %.2f, head moved %.3f m" % [
		peak, after, head_flinch.distance_to(head_neutral)])
	assert_gt(peak, 0.9, "flinch peaks mid-envelope")
	assert_almost_eq(after, 0.0, 0.001, "flinch decays by 0.15 s")
	assert_gt(head_flinch.distance_to(head_neutral), 0.01, "flinch moves the torso")

# --- Layer C: hand IK distances + reload disable/blend ---
func test_hand_ik_distances_and_reload_disable() -> void:
	var anim := _make_anim()
	# ADS pose, IK weights ramp in over 0.1 s of drive ticks.
	await _drive(anim, 40, 0.0, CharacterAnimation.RemoteState.IDLE, true)
	var weights: Vector2 = anim.ik_weights()
	var before: Vector2 = anim.hand_marker_distances()
	anim.hand_ik_driver._process_modification()
	var after: Vector2 = anim.hand_marker_distances()
	print("[STEP2] hand IK (ADS): weights R/L=%.2f/%.2f, dist before R=%.3f L=%.3f -> after R=%.3f L=%.3f m" % [
		weights.x, weights.y, before.x, before.y, after.x, after.y])
	assert_almost_eq(weights.x, 1.0, 0.01, "right IK weight full in carry pose")
	assert_almost_eq(weights.y, 1.0, 0.01, "left IK weight full in carry pose")
	assert_lt(after.x, 0.03, "right hand on Grip marker (<3 cm)")
	assert_lt(after.y, 0.05, "left hand on Foregrip marker (<5 cm)")
	assert_lt(after.y, before.y, "IK closes the left hand-to-foregrip gap")
	# Reload: left IK releases (weight -> 0 over 0.1 s), right stays.
	anim.play_reload(true, 2.3)
	await _drive(anim, 3, 0.0, CharacterAnimation.RemoteState.IDLE, true) # 0.05 s
	var mid: Vector2 = anim.ik_weights()
	await _drive(anim, 6, 0.0, CharacterAnimation.RemoteState.IDLE, true) # +0.10 s
	var released: Vector2 = anim.ik_weights()
	print("[STEP2] reload IK: left weight mid=%.2f released=%.2f, right=%.2f" % [
		mid.y, released.y, released.x])
	assert_lt(mid.y, 0.6, "left IK blending out during reload")
	assert_almost_eq(released.y, 0.0, 0.01, "left IK off during reload (§3)")
	assert_almost_eq(released.x, 1.0, 0.01, "right IK stays on Grip during reload")
	# Inspect also releases the left hand; clearing re-enables in 0.1 s.
	anim.set_inspecting(true)
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE, true)
	# (reload hold still running; end it by ticking past its duration)
	await _drive(anim, 140, 0.0, CharacterAnimation.RemoteState.IDLE, true)
	assert_almost_eq(anim.ik_weights().y, 0.0, 0.01, "left IK off while inspecting")
	anim.set_inspecting(false)
	await _drive(anim, 3, 0.0, CharacterAnimation.RemoteState.IDLE, true)
	var re_mid: float = anim.ik_weights().y
	await _drive(anim, 6, 0.0, CharacterAnimation.RemoteState.IDLE, true)
	print("[STEP2] IK re-enable: left weight mid=%.2f full=%.2f (0.1 s blend)" % [
		re_mid, anim.ik_weights().y])
	assert_between(re_mid, 0.2, 0.8, "left IK re-enables over ~0.1 s, not instantly")
	assert_almost_eq(anim.ik_weights().y, 1.0, 0.01, "left IK back on after inspect")

# --- §10: foot slide < 3 cm/step at walk and sprint ---
## Method (approximate, stated): drive the rig at the game speed,
## sample both feet in skeleton space each physics frame, add the
## body's travel (speed x t along toe-forward) to get world foot
## positions, and average the horizontal world displacement over
## each stance segment (foot near its lowest height). A perfectly
## step-matched clip gives ~0; the 3 cm bar is per step.
func test_foot_slide_walk_and_sprint() -> void:
	var anim := _make_anim()
	for speed in [GameConfig.WALK_SPEED, GameConfig.RUN_SPEED]:
		var slide: float = await _measure_foot_slide(anim, speed)
		print("[STEP2] foot slide at %.1f m/s: %.1f cm/step" % [speed, slide * 100.0])
		assert_lt(slide, 0.03, "foot slide < 3 cm/step at %.1f m/s (§10)" % speed)

func _measure_foot_slide(anim: CharacterAnimation, speed: float) -> float:
	# Tree-sampled contact-point slide: drive at the game speed,
	# sample ball_l/ball_r (toe contact point) every physics frame,
	# find stance segments (ball near ground), and measure world
	# displacement over the core of stance (middle 50%, extrapolated
	# to full stance). World = local + body travel at game speed.
	# Method note: stance timing/displacement from the ball bone;
	# ankle timing over-reads (ankle accelerates over the toe).
	# Authored natives are stance contact speeds (Walk 0.98,
	# Jog 5.88, Sprint 8.85, measured 2026-12-11), so rate ~1.0 at
	# game speeds and slide should be centimetre-scale.
	await _drive(anim, 60, speed, CharacterAnimation.RemoteState.MOVE)
	var samples: Array = [] # [t, ball_l, ball_r]
	for i in range(240):
		anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		samples.append([float(i) / 60.0, _bone_pos(anim, "ball_l"), _bone_pos(anim, "ball_r")])
	var slides: Array[float] = []
	for side in [1, 2]:
		var min_y := 999.0
		for row in samples:
			min_y = minf(min_y, (row[side] as Vector3).y)
		var stance_start := -1
		for i in range(samples.size()):
			var in_stance: bool = (samples[i][side] as Vector3).y < min_y + 0.04
			if in_stance and stance_start < 0:
				stance_start = i
			elif (not in_stance or i == samples.size() - 1) and stance_start >= 0:
				var stance_end: int = i - 1 if not in_stance else i
				var count: int = stance_end - stance_start + 1
				if count >= 4:
					var a: int = stance_start + count / 4
					var b: int = stance_end - count / 4
					if b > a:
						var pa: Vector3 = samples[a][side]
						var pb: Vector3 = samples[b][side]
						var ta: float = samples[a][0]
						var tb: float = samples[b][0]
						var world_a := Vector2(pa.x, pa.z + speed * ta) # toe fwd +Z
						var world_b := Vector2(pb.x, pb.z + speed * tb)
						var stance_secs: float = samples[stance_end][0] - samples[stance_start][0]
						slides.append(world_a.distance_to(world_b) / (tb - ta) * stance_secs)
				stance_start = -1
	print("[STEP2] foot slide debug speed=%.1f segments=%d rate=%.2f blend=%s" % [
		speed, slides.size(), anim.current_step_rate(), str(anim.current_blend_vector())])
	if slides.is_empty():
		return 999.0
	var total := 0.0
	for v in slides:
		total += v
	return total / float(slides.size())

# --- §5 pose table == approved constants; transforms unchanged ---
func _make_viewmodel() -> TryHardsViewmodel:
	var camera := Camera3D.new()
	camera.fov = 80.0
	add_child_autofree(camera)
	var vm := TryHardsViewmodel.new()
	camera.add_child(vm)
	vm.setup(null, null, FeelPreset.new(), camera)
	for i in range(60):
		vm._process(STEP) # spawn draw finishes, hip pose settles
	return vm

func test_pose_table_matches_approved_poses() -> void:
	var table: ViewmodelPoseTable = ViewmodelPoseTable.load_default()
	for state_name in ["hip", "walk", "sprint", "tac_sprint", "slide",
			"ads", "reload", "inspect", "pistol", "swap"]:
		assert_false(table.pose(state_name).is_empty(), "pose table has %s" % state_name)
		assert_true(table.pose(state_name).has("position"), "%s has position" % state_name)
		assert_true(table.pose(state_name).has("rotation"), "%s has rotation" % state_name)
		assert_true(table.pose(state_name).has("fov_delta"), "%s has fov_delta" % state_name)
		assert_true(table.pose(state_name).has("lerp_rate"), "%s has lerp_rate" % state_name)
	assert_eq(table.pose_position("hip", Vector3.ZERO), TryHardsViewmodel.HIP_POS, "hip pos == approved HIP_POS")
	assert_almost_eq(table.pose_rotation("hip", Vector3.ZERO).y, TryHardsViewmodel.HIP_YAW, 0.0001, "hip yaw == approved")
	assert_eq(table.pose_position("ads", Vector3.ZERO), TryHardsViewmodel.ADS_POS, "ADS pos == approved ADS_POS")
	assert_eq(table.pose_rotation("ads", Vector3.ZERO), TryHardsViewmodel.ADS_ROT_EULER, "ADS rot == approved")
	assert_eq(table.pose_position("pistol", Vector3.ZERO), TryHardsViewmodel.HIP_POS, "pistol == hip (same SMG rig)")
	assert_almost_eq(table.pose_fov_delta("sprint", 0.0), GameConfig.FOV_KICK_SPRINT_DEG, 0.001, "sprint FOV kick matches GameConfig")
	assert_almost_eq(table.pose_fov_delta("tac_sprint", 0.0), GameConfig.FOV_KICK_TAC_DEG, 0.001, "tac FOV kick matches")
	assert_almost_eq(table.pose_fov_delta("slide", 0.0), GameConfig.FOV_KICK_SLIDE_DEG, 0.001, "slide FOV kick matches")

	# GunRoot transforms before/after refactor are the approved ones:
	# hip at HIP_POS + HIP_YAW, ADS at ADS_POS + ADS_ROT_EULER,
	# sprint-lower sunk 0.90 m below hip (BS rig muzzle clears frame) with 0.30 pitch.
	var vm := _make_viewmodel()
	var hip_pos: Vector3 = vm._gun_root.position
	var hip_rot: Vector3 = vm._gun_root.rotation
	print("[STEP2] pose hip: pos=%s rot=%s" % [str(hip_pos), str(hip_rot)])
	assert_almost_eq(hip_pos.x, TryHardsViewmodel.HIP_POS.x, 0.01, "hip GunRoot x unchanged")
	assert_almost_eq(hip_pos.y, TryHardsViewmodel.HIP_POS.y, 0.01, "hip GunRoot y unchanged (breath +-4mm)")
	assert_almost_eq(hip_pos.z, TryHardsViewmodel.HIP_POS.z, 0.01, "hip GunRoot z unchanged")
	assert_almost_eq(hip_rot.y, TryHardsViewmodel.HIP_YAW, 0.02, "hip GunRoot yaw unchanged")
	vm.set_ads(true)
	for i in range(90):
		vm._process(STEP)
	var ads_pos: Vector3 = vm._gun_root.position
	var ads_rot: Vector3 = vm._gun_root.rotation
	print("[STEP2] pose ads: pos=%s rot=%s" % [str(ads_pos), str(ads_rot)])
	assert_almost_eq(ads_pos.x, TryHardsViewmodel.ADS_POS.x, 0.01, "ADS GunRoot x unchanged (sight centred)")
	assert_almost_eq(ads_pos.y, TryHardsViewmodel.ADS_POS.y, 0.01, "ADS GunRoot y unchanged")
	assert_almost_eq(ads_pos.z, TryHardsViewmodel.ADS_POS.z, 0.01, "ADS GunRoot z unchanged")
	assert_almost_eq(ads_rot.x, TryHardsViewmodel.ADS_ROT_EULER.x, 0.02, "ADS GunRoot pitch unchanged")
	assert_almost_eq(ads_rot.z, TryHardsViewmodel.ADS_ROT_EULER.z, 0.02, "ADS GunRoot roll unchanged")
	vm.set_ads(false)
	for i in range(90):
		vm._process(STEP)
	# Sprint-lower: drive the blend to full via the movement flag path
	# is covered by test_viewmodel_states; here force the blend var to
	# measure the pose-table offset exactly.
	vm._sprint_blend = 1.0
	vm._tac_blend = 1.0
	vm._process(STEP)
	var sprint_pos: Vector3 = vm._gun_root.position
	print("[STEP2] pose sprint: pos=%s (hip y %.3f -> sprint y %.3f, blend %.3f)" % [
		str(sprint_pos), TryHardsViewmodel.HIP_POS.y, sprint_pos.y, vm._sprint_blend])
	# One forced step: the spring (target 0 — no movement flag in
	# this fixture) decays the blend to ~0.973 before the transform
	# reads it, so the sink is 0.90 * blend, not the full 0.90.
	# The old 0.45 m sink hid this inside the 0.02 tolerance; the
	# full 0.90 m at blend 1.0 is the real tac-sprint path, covered
	# by test_viewmodel_states via is_tac_sprinting.
	assert_gt(vm._sprint_blend, 0.95, "sprint blend near full after forced step")
	assert_almost_eq(sprint_pos.y,
		TryHardsViewmodel.HIP_POS.y - 0.9 * vm._sprint_blend, 0.02,
		"sprint hides gun 0.90 m below hip at full blend")

# --- Inspect plays; fire cancels (§4) ---
func test_inspect_plays_and_fire_cancels() -> void:
	var vm := _make_viewmodel()
	var duration: float = vm.play_inspect()
	print("[STEP2] inspect: duration %.2f s, clip %s, state %d" % [
		duration, vm.inspect_clip_name(), vm.current_state])
	assert_gt(duration, 0.5, "BS inspect clip exists and plays")
	assert_eq(vm.inspect_clip_name(), "inspect", "inspect clip is the BS rig inspect")
	assert_eq(vm.current_state, TryHardsViewmodel.WeaponState.INSPECT, "viewmodel INSPECT state")
	vm.cancel_inspect()
	assert_false(vm.is_inspecting(), "cancel_inspect stops inspect")
	assert_eq(vm.current_state, TryHardsViewmodel.WeaponState.IDLE, "back to IDLE after cancel")

	# Combat level: INSPECT frame starts it, FIRE press cancels and
	# the shot still fires the same tick.
	var movement := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	movement.add_child(shape)
	add_child_autofree(movement)
	var combat := PlayerCombat.new()
	combat.movement = movement
	combat.viewmodel = vm
	add_child_autofree(combat)
	combat.start_inspect()
	assert_true(combat.is_inspecting, "combat inspecting after start_inspect")
	assert_true(vm.is_inspecting(), "viewmodel inspecting")
	var ammo_before: int = combat.ammo_in_mag
	movement.enqueue_input(InputFrame.new(1, Vector2.ZERO, Vector2.ZERO,
		InputFrame.Btn.FIRE, InputFrame.Btn.FIRE, 0))
	movement._physics_process(STEP)
	combat._physics_process(STEP)
	print("[STEP2] fire cancels inspect: inspecting=%s ammo %d->%d" % [
		str(combat.is_inspecting), ammo_before, combat.ammo_in_mag])
	assert_false(combat.is_inspecting, "fire press cancels inspect (§4)")
	assert_eq(combat.ammo_in_mag, ammo_before - 1, "the cancelling shot still fires")
