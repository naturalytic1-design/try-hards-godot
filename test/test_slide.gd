## Slide fidelity tests (BUILD 11, Stream C) — the Warzone slide:
## one hand on the floor, weapon in the other hand, body low, with a
## real drop-in (Start) and a push-up cancel (Exit) around the hold —
## not one frozen weaponless hold that fades into a run.
## The driver is rig-profiled (Cinevva 72-joint vs UAL 65-joint) but
## these tests run on the UAL rig only: Stream B has already moved
## the shared BlendEngine locomotion points and the crouch branch to
## UAL clip names, so the retiring Cinevva rig no longer builds a
## working tree (its locomotion space is empty and the tree errors).
## The Cinevva slide profile is kept in the driver for the swap, but
## it is not testable here — do not re-add Cinevva tests until the
## driver supports that rig again.
## UAL slide data (measured 2026-12-06, probe_ual2_trk.gd):
## hold pelvis 0.048 m, left hand 0.009 m (floor), right hand 0.44 m
## (up, grip source = extra/Pistol_Aim_Neutral), feet forward.
## Omni: the slide clip is direction-agnostic — the same sequence
## plays for forward / left / right / backwards slides, with the
## character facing the slide direction (the 2D blend carries it).
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

var _floor: StaticBody3D

func before_each() -> void:
	# A floor so is_on_floor() is true for the movement tests.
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

## UAL (current) rig harness — the UAL2 GLB; setup() loads Stream B's
## merged UAL library itself as the "extra" library, so no caller
## libraries are passed.
func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual2-standard.glb")
	assert_not_null(rig_scene, "the UAL2 rig GLB loads")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene)
	return anim

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _drive(anim: CharacterAnimation, speed: float, state: int, frames: int, move_dir: Vector2 = Vector2(0.0, 1.0)) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, false, move_dir)
		await get_tree().physics_frame

func _bone_y(anim: CharacterAnimation, bone: String) -> float:
	var idx: int = anim.skeleton.find_bone(bone)
	if idx < 0:
		return -999.0
	return anim.skeleton.get_bone_global_pose(idx).origin.y

func _rotation_track(anim: Animation, bone: String) -> int:
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and str(anim.track_get_path(t)).ends_with(":" + bone):
			return t
	return -1

func _has_mesh_descendant(node: Node) -> bool:
	for child in node.get_children():
		if child is MeshInstance3D:
			return true
		if _has_mesh_descendant(child):
			return true
	return false

# --- Rig profile detection ---
func test_rig_profile_detected() -> void:
	var anim := _make_anim()
	assert_eq(anim.rig_profile(), CharacterAnimation.RigProfile.UAL, "the UAL2 rig detects as UAL")

# --- The slide-fix clips exist and carry the grip pose on the right arm ---
func test_slide_fix_clips_exist_with_grip_arm() -> void:
	var anim := _make_anim()
	assert_true(anim.anim_player.has_animation("slidefix/SlideStartFixed"), "the fixed drop-in clip is registered")
	assert_true(anim.anim_player.has_animation("slidefix/SlideHoldFixed"), "the fixed hold clip is registered")
	assert_true(anim.anim_player.has_animation("slidefix/SlideExitFixed"), "the fixed cancel clip is registered")
	assert_true(anim._has_slide_start, "the driver knows the start clip")
	assert_true(anim._has_slide_exit, "the driver knows the exit clip")
	# The right arm in the fixed hold is the pistol-aim grip pose,
	# not the authored fling-out: compare the upperarm rotation track
	# against the profile's grip source.
	var grip: Animation = anim.anim_player.get_animation("extra/Pistol_Aim_Neutral")
	var fixed: Animation = anim.anim_player.get_animation("slidefix/SlideHoldFixed")
	var grip_track := _rotation_track(grip, "upperarm_r")
	var fixed_track := _rotation_track(fixed, "upperarm_r")
	assert_true(grip_track >= 0 and fixed_track >= 0, "both clips have an upperarm_r rotation track")
	var grip_q: Quaternion = grip.track_get_key_value(grip_track, 0)
	var fixed_q: Quaternion = fixed.track_get_key_value(fixed_track, 0)
	assert_true(grip_q.is_equal_approx(fixed_q), "the fixed hold's upperarm_r IS the grip pose")
	# And the hold loops, so a slide outlasting the clip never freezes.
	assert_eq(fixed.loop_mode, Animation.LOOP_LINEAR, "the fixed hold loops")

# --- The tree has all three slide OneShots on the engine's fade times ---
func test_slide_oneshots_in_tree() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	for node_name in ["SlideShot", "SlideStartShot", "SlideExitShot"]:
		assert_true(alive.has_node(node_name), "the %s OneShot is in the tree" % node_name)
		var shot: AnimationNodeOneShot = alive.get_node(node_name) as AnimationNodeOneShot
		assert_almost_eq(shot.fadein_time, BlendEngine.FADE_IN_TRANSIENT, 0.001, "%s fadein is the engine's value" % node_name)
		assert_almost_eq(shot.fadeout_time, BlendEngine.FADE_OUT_TRANSIENT, 0.001, "%s fadeout is the engine's value" % node_name)

# --- The phase machine walks Hold -> Exit -> None ---
# The fresh slide (Patrick 2026-12-20, 1697daf) is one clip carrying
# its own anticipation/drop into the hold, so entry lands in HOLD
# directly — there is no separate START phase on this rig any more
# (test_fresh_jump.gd asserts the same). START remains only for the
# legacy slidefix path when no fresh clip is present.
func test_slide_phase_sequence() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fresh_slide, "setup: the fresh slide clip is wired")
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.NONE, "no slide before entry")
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 5)
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "fresh entry goes straight to the hold (drop-in is inside the clip)")
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 60)
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "the hold sustains through the slide")
	# Cancel: the exit clip (0.50 s + 0.25 s fadeout) plays, then clears.
	await _drive(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 5)
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.EXIT, "leaving the slide fires the push-up cancel")
	await _drive(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 60)
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.NONE, "the exit finishes and the phase clears")

# --- The hold pose: low body, left hand down, right (weapon) hand up ---
func test_slide_hold_pose() -> void:
	var anim := _make_anim()
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 65)
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "setup: in the hold")
	assert_true(_bone_y(anim, "pelvis") < 0.25, "the body is low (pelvis %.2f)" % _bone_y(anim, "pelvis"))
	assert_true(_bone_y(anim, "hand_l") < 0.2, "the left hand is on the floor (%.2f)" % _bone_y(anim, "hand_l"))
	assert_true(_bone_y(anim, "hand_r") > 0.3, "the right hand is UP holding the weapon (%.2f)" % _bone_y(anim, "hand_r"))

# --- The cancel pushes the body back up (hips rise, no one-frame pop) ---
func test_slide_cancel_pushes_up() -> void:
	var anim := _make_anim()
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 65)
	assert_true(_bone_y(anim, "pelvis") < 0.4, "setup: low in the hold")
	var max_step := 0.0
	var prev: float = _bone_y(anim, "pelvis")
	# The exit clip (0.50 s) + its 0.25 s fadeout is exactly 0.75 s =
	# 45 frames, so reading the pelvis at 45 frames samples the exact
	# end of the fade — in the full batch it lands on the 0.80 boundary
	# (pre-existing: same 0.80 miss in Stream H's own batch-h run, while
	# the slide-only run passed). The sibling phase test already waits
	# 60 frames for the exit to clear; wait the same 60 here so the
	# damped locomotion blend has settled before asserting "back up".
	# The max_step assertion below still guards against a one-frame pop.
	for i in range(60):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
		var y: float = _bone_y(anim, "pelvis")
		max_step = maxf(max_step, absf(y - prev))
		prev = y
	assert_true(_bone_y(anim, "pelvis") > 0.8, "after the cancel the hips are back up (%.2f)" % _bone_y(anim, "pelvis"))
	assert_lt(max_step, 0.3, "the push-up rises gradually (max one-frame step %.3f)" % max_step)

# --- A jump out of the cancel is not masked by the exit clip ---
func test_slide_cancel_into_jump_cancels_exit() -> void:
	var anim := _make_anim()
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 10)
	await _drive(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 2)
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.EXIT, "setup: in the exit")
	anim.drive_remote(5.0, CharacterAnimation.RemoteState.JUMP)
	await get_tree().physics_frame
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.NONE, "the jump cancels the exit instead of being masked by it")

# --- The rifle prop rides the hand_r_wep weapon bone ---
# cdc62c1 moved the prop off hand_r onto the appended hand_r_wep
# socket bone (identity rest, parented to hand_r) so grip-offset
# correction never fights the hand pose; test_tps_weapon_hold.gd
# asserts the same socket.
func test_rifle_prop_attached() -> void:
	var anim := _make_anim()
	assert_true(anim.has_rifle_prop(), "the rifle prop is attached")
	var attach := anim._rifle_prop
	assert_not_null(attach, "the attachment node exists")
	assert_eq(attach.bone_idx, anim.skeleton.find_bone("hand_r_wep"), "it rides the hand_r_wep weapon bone")
	assert_eq(anim.skeleton.get_bone_parent(attach.bone_idx), anim.skeleton.find_bone("hand_r"), "the weapon bone is parented to hand_r")
	assert_true(_has_mesh_descendant(attach), "the prop carries a real rifle mesh, not an empty node")
	# The prop stays attached through the slide.
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 65)
	assert_true(anim.has_rifle_prop(), "the prop is still attached mid-slide")

# --- Omni: the slide is direction-agnostic (left + backwards) ---
func test_slide_omni_lateral_and_backwards() -> void:
	var anim := _make_anim()
	# Left slide: the same phase machine, the same low hold.
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 5, Vector2(-1.0, 0.0))
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "left slide: fresh entry goes straight to the hold")
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 60, Vector2(-1.0, 0.0))
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "left slide: the hold sustains")
	assert_true(_bone_y(anim, "pelvis") < 0.25, "left slide: the body is low (pelvis %.2f)" % _bone_y(anim, "pelvis"))
	assert_true(_bone_y(anim, "hand_l") < 0.2, "left slide: the left hand is on the floor (%.2f)" % _bone_y(anim, "hand_l"))
	assert_true(_bone_y(anim, "hand_r") > 0.3, "left slide: the right hand is UP (%.2f)" % _bone_y(anim, "hand_r"))
	await _drive(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 65, Vector2(-1.0, 0.0))
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.NONE, "left slide: the cancel clears")
	# Backwards slide: same again, facing the travel direction.
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 5, Vector2(0.0, -1.0))
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "backwards slide: fresh entry goes straight to the hold")
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 60, Vector2(0.0, -1.0))
	assert_eq(anim.current_slide_phase(), CharacterAnimation.SlidePhase.HOLD, "backwards slide: the hold sustains")
	assert_true(_bone_y(anim, "pelvis") < 0.25, "backwards slide: the body is low (pelvis %.2f)" % _bone_y(anim, "pelvis"))

# --- Stream D interface: slide_progress 0..1 on the movement ---
func test_slide_progress_interface() -> void:
	var m := _make_movement()
	assert_false(m.is_sliding, "setup: not sliding")
	assert_almost_eq(m.slide_progress, 0.0, 0.001, "setup: progress is 0 when not sliding")
	m.move_input = Vector2(0.0, 1.0)
	for i in range(120):
		m._physics_process(1.0 / 60.0)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting before the slide")
	m.crouch_pressed = true
	for i in range(2):
		m._physics_process(1.0 / 60.0)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "setup: slide started")
	assert_true(m.is_sliding, "is_sliding is true mid-slide")
	assert_almost_eq(m.slide_progress, 0.0, 0.05, "progress starts at 0")
	# Halfway is derived from the tuned duration (SLIDE_SECS 0.95 s,
	# was 1.2 s), not a hardcoded frame count: 2 frames already ran
	# above, so run the rest of the half.
	var half_frames := int(round(GameConfig.SLIDE_SECS * 30.0)) - 2
	for i in range(half_frames):
		m._physics_process(1.0 / 60.0)
	assert_almost_eq(m.slide_progress, 0.5, 0.06, "progress is ~0.5 halfway through the slide")
	for i in range(60):
		m._physics_process(1.0 / 60.0)
	assert_false(m.is_sliding, "the slide ends on its timer")
	assert_almost_eq(m.slide_progress, 0.0, 0.001, "progress returns to 0 when the slide ends")

# --- Directional lean (Patrick 2026-12-19, gap 1) ---
func test_slide_lean_and_camera_roll_directional() -> void:
	# Roll formula: proportional, not binary sign.
	assert_almost_eq(PlayerMovement.slide_camera_roll_deg(Vector2(1, 0)), 8.0, 0.01, "right slide rolls full +8")
	assert_almost_eq(PlayerMovement.slide_camera_roll_deg(Vector2(-1, 0)), -8.0, 0.01, "left slide rolls full -8")
	assert_almost_eq(PlayerMovement.slide_camera_roll_deg(Vector2(0, 1)), 2.8, 0.01, "forward slide keeps small baseline cant")
	assert_almost_eq(PlayerMovement.slide_camera_roll_deg(Vector2(0, -1)), -2.8, 0.01, "back slide rolls the other way")
	assert_true(PlayerMovement.slide_camera_roll_deg(Vector2(-0.707, 0.707)) < -3.0, "forward-left diagonal leans left")
	# Lean vector from a real slide (camera yaw 0: forward -Z, right +X).
	var m := _make_movement()
	assert_eq(m.slide_lean, Vector2.ZERO, "no lean when not sliding")
	m.move_input = Vector2(1.0, 0.0) # stick right
	for i in range(120):
		m._physics_process(1.0 / 60.0)
	m.crouch_pressed = true
	for i in range(2):
		m._physics_process(1.0 / 60.0)
	assert_true(m.is_sliding, "setup: right slide started")
	assert_almost_eq(m.slide_lean.x, 1.0, 0.05, "right slide lean.x is +1")
	assert_almost_eq(m.slide_lean.y, 0.0, 0.05, "right slide lean.y is 0")

func test_slide_stance_directional() -> void:
	var vm := ViewmodelController.new()
	add_child_autofree(vm)
	vm.set_stance(ViewmodelController.StanceState.SLIDE)
	vm.set_slide_lean(Vector2(0, 1)) # forward: authored pose unchanged
	var fwd: Array = vm._stance_target()
	assert_eq(fwd[1], vm.hip_rotation_deg + Vector3(2, 8, -14), "forward slide keeps authored cant")
	vm.set_slide_lean(Vector2(1, 0)) # right: harder cant, shifted right
	var right: Array = vm._stance_target()
	assert_true(right[1].z < fwd[1].z - 5.0, "right slide cants harder")
	assert_true(right[0].x > fwd[0].x, "right slide shifts gun right")
	vm.set_slide_lean(Vector2(-1, 0)) # left: uprights, shifted left
	var left: Array = vm._stance_target()
	assert_true(left[1].z > fwd[1].z + 5.0, "left slide uprights the gun")
	assert_true(left[0].x < fwd[0].x, "left slide shifts gun left")
	vm.set_slide_lean(Vector2(0, -1)) # back: pitch differs from forward
	var back: Array = vm._stance_target()
	assert_true(absf(back[1].x - fwd[1].x) > 5.0, "back slide pitch reads different")

# --- Airborne end (Patrick 2026-12-19, gap 2) ---
func test_slide_ends_airborne_off_ledge() -> void:
	var m := _make_movement()
	m.move_input = Vector2(0.0, 1.0)
	for i in range(120):
		m._physics_process(1.0 / 60.0)
	m.crouch_pressed = true
	for i in range(2):
		m._physics_process(1.0 / 60.0)
	assert_true(m.is_sliding, "setup: slide started on the floor")
	# Slide off a ledge: no floor under the body any more.
	m.global_position = Vector3(m.global_position.x, 6.0, m.global_position.z)
	for i in range(30): # 0.5 s: past coyote grace, inside slide timer
		m._physics_process(1.0 / 60.0)
	assert_false(m.is_sliding, "slide ends airborne instead of riding the timer")
	assert_eq(m.state, PlayerMovement.State.AIR, "airborne slide-end lands in AIR, not crouch")
	assert_true(Vector2(m.velocity.x, m.velocity.z).length() > 3.5,
		"momentum kept through the airborne end (%.2f)" % Vector2(m.velocity.x, m.velocity.z).length())
