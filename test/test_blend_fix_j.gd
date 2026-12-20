## Blend-fix tests — BUILD 11, Stream J (Patrick: "the blending was not
## good enough", 2026-12-07; diagnosis out/b11-blend-diagnosis.md).
## Focused batch: the new BlendEngine constants, the clip-played
## prone/death/respawn wiring in CharacterAnimation, and the reel driver
## fixes (out/b11_blended_reel.gd). The reel tests instantiate the real
## reel scene headless and drive its methods directly — no rendering, no
## frames saved (the reel skips the save when the display server is
## headless, and the test parks _frame at 9000 so a stray save could never
## overwrite the real render frames 1..1846).
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://.gut-batch-j
##     -gexit   (with this file symlinked into .gut-batch-j)
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

const BONES := ["pelvis", "thigh_l", "thigh_r",
	"upperarm_l", "upperarm_r", "spine_02"]

var _floor: StaticBody3D

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func after_each() -> void:
	_floor = null

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	assert_not_null(extra, "the extra library loads")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func _bone_idx(anim: CharacterAnimation, bone_name: String) -> int:
	return anim.skeleton.find_bone(bone_name)

func _pos_diffs(series: Array) -> Array:
	var d := []
	for i in range(series.size() - 1):
		d.append((series[i + 1] as Vector3 - series[i] as Vector3).length())
	return d

func _rot_diffs(series: Array) -> Array:
	var d := []
	for i in range(series.size() - 1):
		var q1: Quaternion = series[i]
		var q2: Quaternion = series[i + 1]
		var angle: float = 2.0 * acos(clampf(absf(q1.dot(q2)), 0.0, 1.0))
		d.append(rad_to_deg(angle))
	return d

func _max_of(d: Array) -> float:
	var m := 0.0
	for v in d:
		m = maxf(m, float(v))
	return m

func _second_max_of(d: Array) -> float:
	var m1 := 0.0
	var m2 := 0.0
	for v in d:
		var f: float = float(v)
		if f > m1:
			m2 = m1
			m1 = f
		elif f > m2:
			m2 = f
	return m2

## Pop report for one transition (same metric as test_blend_engine.gd):
## worst bone, worst pop ratio (max / second-max single-frame delta).
## CLEAN if ratio < 3.0 and no single-frame jump over the caps.
func _report(transition: String, samples: Dictionary, pos_cap: float = 0.5, rot_cap: float = 45.0) -> Array:
	var worst_ratio := 0.0
	var worst_bone := ""
	var worst_max := 0.0
	var worst_kind := ""
	for b in BONES:
		var pd: Array = _pos_diffs(samples[b]["pos"])
		var rd: Array = _rot_diffs(samples[b]["rot"])
		for kind in ["pos", "rot"]:
			var d: Array = pd if kind == "pos" else rd
			if d.size() < 3:
				continue
			var mx: float = _max_of(d)
			var second: float = _second_max_of(d)
			var floor_v: float = 0.005 if kind == "pos" else 0.5
			var ratio: float = mx / maxf(second, floor_v)
			if ratio > worst_ratio:
				worst_ratio = ratio
				worst_bone = b
				worst_max = mx
				worst_kind = kind
	var cap: float = pos_cap if worst_kind == "pos" else rot_cap
	var clean: bool = worst_ratio < 3.0 and worst_max < cap
	print("[BLEND-J] %-28s worst=%s(%s) max_delta=%.3f pop_ratio=%.2f %s" % [transition, worst_bone, worst_kind, worst_max, worst_ratio, "CLEAN" if clean else "POP"])
	return [clean, worst_ratio, worst_max]

func _sample_bones(anim: CharacterAnimation) -> Dictionary:
	var samples := {}
	for b in BONES:
		samples[b] = {"pos": [], "rot": []}
		# Series start: current pose before the switch.
		var idx: int = _bone_idx(anim, b)
		if idx < 0:
			continue
		var pose: Transform3D = anim.skeleton.get_bone_global_pose(idx)
		(samples[b]["pos"] as Array).append(pose.origin)
		(samples[b]["rot"] as Array).append(pose.basis.get_rotation_quaternion())
	return samples

func _append_bones(anim: CharacterAnimation, samples: Dictionary) -> void:
	for b in BONES:
		var idx: int = _bone_idx(anim, b)
		if idx < 0:
			continue
		var pose: Transform3D = anim.skeleton.get_bone_global_pose(idx)
		(samples[b]["pos"] as Array).append(pose.origin)
		(samples[b]["rot"] as Array).append(pose.basis.get_rotation_quaternion())

# --- Area 1: BlendEngine constants (the transition table) ---

func test_fade_in_heavy_is_in_band_and_distinct() -> void:
	# Knockback-class only: 0.15-0.20 s, clearly longer than the 0.08 s
	# action/transient band it replaces for this clip class.
	assert_gte(BlendEngine.FADE_IN_HEAVY, 0.15, "FADE_IN_HEAVY is at least 0.15 s")
	assert_lte(BlendEngine.FADE_IN_HEAVY, 0.20, "FADE_IN_HEAVY is at most 0.20 s")
	assert_gt(BlendEngine.FADE_IN_HEAVY, BlendEngine.FADE_IN_TRANSIENT, "heavy is longer than the 0.08 s transient band")
	assert_gt(BlendEngine.FADE_IN_HEAVY, BlendEngine.FADE_IN_ACTION, "heavy is longer than the 0.08 s action band")
	assert_almost_eq(BlendEngine.FADE_IN_HEAVY, 0.17, 0.001, "FADE_IN_HEAVY is 0.17 s")

func test_fade_in_prone_entry_is_in_band() -> void:
	# 0.35-0.50 s: 7-10 frames at 20 fps to morph out of the sprint pose.
	assert_gte(BlendEngine.FADE_IN_PRONE_ENTRY, 0.35, "prone entry fade-in is at least 0.35 s")
	assert_lte(BlendEngine.FADE_IN_PRONE_ENTRY, 0.50, "prone entry fade-in is at most 0.50 s")
	assert_almost_eq(BlendEngine.FADE_IN_PRONE_ENTRY, 0.35, 0.001, "FADE_IN_PRONE_ENTRY is 0.35 s")

func test_prone_blend_rate_matches_entry_clip() -> void:
	# The crawl space ramps 0 -> 1 over ~0.9 s, matching the rig-
	# overhaul entry/exit pose chain — the clip, not the blend,
	# does the visible lie-down.
	assert_almost_eq(BlendEngine.PRONE_BLEND_RATE * 0.9, 1.0, 0.05, "PRONE_BLEND_RATE ramps the crawl space over the entry-clip length")
	assert_lt(BlendEngine.PRONE_BLEND_RATE, BlendEngine.CROUCH_LERP_RATE, "prone ramps far slower than the 10/s crouch rate")

func test_lying_getup_xfades_are_short_same_pose_joins() -> void:
	# Both joins are between poses that already match (lying -> lying,
	# standing -> standing), so 0.10 s only covers the small pose
	# difference — nothing like the 0.25 s lying <-> standing melt.
	assert_almost_eq(BlendEngine.XFADE_LYING, 0.10, 0.001, "XFADE_LYING is 0.10 s")
	assert_almost_eq(BlendEngine.XFADE_GETUP, 0.10, 0.001, "XFADE_GETUP is 0.10 s")
	assert_lt(BlendEngine.XFADE_LYING, BlendEngine.XFADE_DEATH, "lying join is shorter than the death crossfade")

# --- Area 2: game tree wiring ---

func test_prone_entry_shot_uses_long_fadein() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_not_null(alive, "Alive blend tree exists")
	var entry: AnimationNodeOneShot = alive.get_node("ProneEntryShot") as AnimationNodeOneShot
	assert_not_null(entry, "ProneEntryShot exists")
	assert_almost_eq(entry.fadein_time, BlendEngine.FADE_IN_PRONE_ENTRY, 0.001, "prone entry fades in over 0.35 s, not 0.08 s")
	var exit_shot: AnimationNodeOneShot = alive.get_node("ProneExitShot") as AnimationNodeOneShot
	assert_not_null(exit_shot, "ProneExitShot exists")
	assert_almost_eq(exit_shot.fadein_time, BlendEngine.FADE_IN_TRANSIENT, 0.001, "prone exit keeps the 0.08 s fade-in (lying -> lying is already clean)")

func test_respawn_travels_to_respawn_then_auto_advances_to_alive() -> void:
	var anim := _make_anim()
	for i in range(80):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.DEAD)
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Dead", "dead holds before respawn")
	anim.play_respawn()
	for i in range(10):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Respawn", "respawn travels to the Respawn state, not straight to Alive")
	assert_false(anim.is_dead(), "the character is getting up, not dead")
	# LayToIdle is 1.53 s (92 physics frames); the AUTO transition fires
	# at clip end. 110 frames leaves margin for the 0.10 s get-up xfade.
	for i in range(110):
		await get_tree().physics_frame
	assert_eq(anim.current_tree_state(), "Alive", "Respawn auto-advances to Alive when the get-up clip ends")

func test_prone_hold_arrives_with_entry_clip() -> void:
	var anim := _make_anim()
	for i in range(15):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		await get_tree().physics_frame
	for i in range(100):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
		await get_tree().physics_frame
	assert_gt(anim.current_prone_blend(), 0.95, "prone hold is fully in after the entry clip (blend %.2f)" % anim.current_prone_blend())
	var idx: int = _bone_idx(anim, "pelvis")
	assert_lt(anim.skeleton.get_bone_global_pose(idx).origin.y, 0.2, "the body is lying flat once the hold takes over")

func test_sprint_to_prone_no_pop() -> void:
	# The reel's defect #2 (peak 14.45, x72 vs idle): the entry started
	# from a mid-sprint pose. The game entry now fades in over 0.35 s
	# while the hold ramps at 0.65/s — the lie-down must spread over
	# frames, not snap in one.
	var anim := _make_anim()
	for i in range(15):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	var samples := _sample_bones(anim)
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
		await get_tree().physics_frame
		_append_bones(anim, samples)
	var r: Array = _report("sprint->prone", samples)
	assert_true(bool(r[0]), "sprint->prone blends without a pop (ratio %.2f, max %.3f)" % [r[1], r[2]])

# --- Area 3: reel driver fixes (real scene, driven directly) ---

func _make_reel() -> Node:
	var scene: PackedScene = load("res://out/b11_blended_reel.tscn")
	assert_not_null(scene, "the reel scene loads")
	var reel: Node = scene.instantiate()
	# Test hooks: a single long sprint segment (no quit risk — 60 s is
	# 1200 _process calls and the test makes ~15), never quit the tree.
	reel._test_mode = true
	reel._test_segs = [["10  RUN", 60.0, "loco", {"speed": 6.0}]]
	# Park _frame past the real render so a stray save (if the headless
	# viewport ever did hand back a texture) could never overwrite the
	# real frames 1..1846.
	reel._frame = 9000
	add_child_autofree(reel)
	return reel

func test_reel_step_rates_match_game() -> void:
	# Pure statics: the rate the reel sets every frame.
	var ReelScript = load("res://out/b11_blended_reel.gd")
	assert_almost_eq(ReelScript.step_rate_for(6.0, Vector2(0.0, 6.0)), 1.0, 0.01, "sprint plays at ~1x (stance-speed natives, 2026-12-11)")
	assert_almost_eq(ReelScript.step_rate_for(2.0, Vector2(0.0, 2.0)), 1.0, 0.01, "walk plays at 1x")
	assert_almost_eq(ReelScript.step_rate_for(0.0, Vector2.ZERO), GameConfig.STEP_RATE_MIN, 0.001, "idle clamps to the step-rate floor, like the game")
	assert_almost_eq(ReelScript.crouch_rate_for(1.0, true), 1.0 / 0.58, 0.01, "crouch walk plays at ~1.72x")
	assert_almost_eq(ReelScript.crouch_rate_for(1.0, false), 1.0, 0.001, "not crouched: rate 1.0")

func test_reel_driver_fixes() -> void:
	var reel: Node = _make_reel()
	var life: AnimationNodeStateMachine = (reel._tree.tree_root as AnimationNodeStateMachine)
	assert_not_null(life, "the reel Life machine exists")
	# No Prone state: get_node("Prone") on a missing state logs an engine
	# error, so the absence is checked through the transition graph
	# instead (the old design's Prone state only existed with its
	# Alive <-> Prone transitions) plus the positive state checks below.
	assert_not_null(life.get_node("Alive"), "Alive state exists")
	assert_not_null(life.get_node("Dead"), "Dead state exists")
	assert_not_null(life.get_node("Respawn"), "Respawn state exists")
	var has_dead_alive := false
	var has_dead_respawn := false
	var has_respawn_alive_auto := false
	var mentions_prone := false
	for i in range(life.get_transition_count()):
		var f: String = life.get_transition_from(i)
		var t: String = life.get_transition_to(i)
		if f == "Prone" or t == "Prone":
			mentions_prone = true
		if f == "Dead" and t == "Alive":
			has_dead_alive = true
		if f == "Dead" and t == "Respawn":
			has_dead_respawn = true
		if f == "Respawn" and t == "Alive" and life.get_transition(i).advance_mode == AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO and life.get_transition(i).switch_mode == AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END:
			has_respawn_alive_auto = true
	assert_false(has_dead_alive, "no direct Dead -> Alive transition (the melt)")
	assert_false(mentions_prone, "no transition mentions a Prone state (the old travel design is gone)")
	assert_true(has_dead_respawn, "Dead -> Respawn exists")
	assert_true(has_respawn_alive_auto, "Respawn -> Alive auto-advances at clip end (AUTO + AT_END)")
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_not_null(alive.get_node("ProneBlend"), "ProneBlend branch exists (game parity)")
	assert_not_null(alive.get_node("CrouchTimeScale"), "CrouchTimeScale node exists (game parity)")
	var knockback: AnimationNodeOneShot = alive.get_node("KnockbackShot") as AnimationNodeOneShot
	assert_almost_eq(knockback.fadein_time, BlendEngine.FADE_IN_HEAVY, 0.001, "knockback fades in over FADE_IN_HEAVY (0.17 s)")
	var mantle: AnimationNodeOneShot = alive.get_node("MantleShot") as AnimationNodeOneShot
	assert_almost_eq(mantle.fadein_time, BlendEngine.FADE_IN_MANTLE, 0.001, "mantle uses the game's fade-in (0.10 s)")
	assert_almost_eq(mantle.fadeout_time, BlendEngine.FADE_OUT_MANTLE, 0.001, "mantle uses the game's fade-out (0.20 s)")
	var entry: AnimationNodeOneShot = alive.get_node("ProneEntryShot") as AnimationNodeOneShot
	assert_almost_eq(entry.fadein_time, BlendEngine.FADE_IN_PRONE_ENTRY, 0.001, "reel prone entry fades in over 0.35 s")

	# Warm-up: the first _process call saves nothing and advances nothing.
	assert_eq(reel._frame, 9000, "no frames saved before _process runs")
	reel._process(0.05)
	assert_eq(reel._frame, 9000, "warm-up call saves no frame (frame 1 was black)")
	assert_eq(reel._seg_elapsed, 0.0, "warm-up call advances no segment time")
	reel._process(0.05)
	assert_eq(reel._frame, 9001, "second call saves frame 1 (a real rendered frame)")
	# TimeScale IS driven now: after the blend damps to sprint, the rate
	# is 6.0 / 3.01 ~ 1.99. The blend moves 0.6/frame, so 10 advancing
	# calls reach 6.0; 12 calls leave margin.
	for i in range(12):
		reel._process(0.05)
	var rate: float = float(reel._tree.get("parameters/Alive/TimeScale/scale"))
	assert_almost_eq(rate, 1.0, 0.05, "TimeScale is set like the game (sprint rate %.2f)" % rate)
	var crouch_rate: float = float(reel._tree.get("parameters/Alive/CrouchTimeScale/scale"))
	assert_almost_eq(crouch_rate, 1.0, 0.001, "crouch rate is 1.0 when not crouched")

	# Box: _seg_start on the LAND -> RUN segment must NOT hide it.
	reel._seg_start(["7  LAND -> RUN", 1.0, "loco", {"speed": 6.0}])
	assert_true(reel._box.visible, "the ledge box stays visible after the mantle section")

	# Yaw reset: the 167 deg walk_box turn must not leak into OMNI.
	var ReelScript = load("res://out/b11_blended_reel.gd")
	reel._yaw = ReelScript.BASE_YAW + 2.9
	reel._yaw_target = ReelScript.BASE_YAW + 2.9
	reel._seg_start(["9  RESPAWN -> IDLE", 1.5, "respawn", {}])
	assert_almost_eq(reel._yaw_target, ReelScript.BASE_YAW, 0.001, "respawn resets the yaw target to BASE_YAW")
	assert_true(reel._yaw_active, "the yaw reset is active (the value eases, never snaps)")

	# Turn segments allow a full settle: a 180 deg turn needs 0.7 s of
	# yaw (4.5 rad/s) and 1.2 s of camera (2.5 rad/s).
	var segs: Array = ReelScript.SEGS
	for s in segs:
		if String(s[2]) == "turn":
			assert_gte(float(s[1]), 1.3, "turn segment '%s' is long enough to settle (%.1f s)" % [String(s[0]), float(s[1])])
	# The 180 deg turn back to forward starts during the exit sprint
	# before 360 FLOW, not at the opening of SPRINT FORWARD.
	var found := false
	for s in segs:
		if String(s[0]) == "OMNI  SLIDE EXIT -> SPRINT" and float(s[1]) == 1.0 and (s[3] as Dictionary).has("yaw"):
			found = true
	assert_true(found, "an OMNI SLIDE EXIT -> SPRINT segment carries yaw 0.0 (turn starts early)")

	# Clean up any stray parked frames (headless should save none).
	var dir := DirAccess.open("res://out/b11_blended_frames")
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if fname.begins_with("frame_9"):
				dir.remove(fname)
			fname = dir.get_next()
		dir.list_dir_end()
