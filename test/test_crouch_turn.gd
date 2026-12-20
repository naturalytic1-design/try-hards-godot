extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Crouch transitions + procedural turn-in-place (Patrick 2026-12-20).
## Findings fixed: crouch height double-driven (OneShot + CrouchBlend
## ramp at once), slide->crouch on the generic transient crossfade
## (recover rises to 0.70 m, overshoots crouch 0.47 m, falls back),
## turn-in-place discrete clips with the root rotating underneath.
## Measured world pelvis heights (tools/crouch_turn_showcase probe):
## stand 0.877, crouch idle 0.47, enter 0.875->0.442, slide core
## 0.29, recover 0.30->0.70 over 0.167 s.
## Run: godot --headless -d -s addons/gut/gut_cmdln.gd \
##   -gtest=res://test/test_crouch_turn.gd -gexit

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func _pelvis_y(anim: CharacterAnimation) -> float:
	var idx: int = anim.skeleton.find_bone("pelvis")
	return anim.skeleton.get_bone_global_pose(idx).origin.y

func _drive(anim: CharacterAnimation, speed: float, state: int, frames: int,
		turn_rate: float = 0.0) -> Array:
	var ys: Array = []
	for i in range(frames):
		anim.drive_remote(speed, state, false, Vector2(0, 1), 0.0, 0.0, 0, turn_rate)
		await get_tree().physics_frame
		ys.append(_pelvis_y(anim))
	return ys

# --- Pure BlendEngine plans / turn math ---

func test_height_plans_one_channel() -> void:
	var enter: Dictionary = BlendEngine.crouch_height_plan("enter")
	var exit_: Dictionary = BlendEngine.crouch_height_plan("exit")
	# Blend holds through the OneShot fade-in (shot owns height),
	# then arrives under the mask before the shot fades out.
	assert_almost_eq(float(enter["delay"]), float(BlendEngine.WZ_CROUCH_ENTER["fade_in"]), 0.001,
		"enter blend hold = shot fade-in")
	assert_almost_eq(float(exit_["delay"]), float(BlendEngine.WZ_CROUCH_EXIT["fade_in"]), 0.001,
		"exit blend hold = shot fade-in")
	assert_lt(float(enter["delay"]) + 3.0 * float(enter["smooth"]),
		float(BlendEngine.WZ_CROUCH_ENTER["duration"]) + float(enter["fade_out"]),
		"enter blend home before fade-out ends")
	assert_lt(float(exit_["delay"]) + 3.0 * float(exit_["smooth"]),
		float(BlendEngine.WZ_CROUCH_EXIT["duration"]) + float(exit_["fade_out"]),
		"exit blend home before fade-out ends")
	var s2c: Dictionary = BlendEngine.crouch_height_plan("slide_to_crouch")
	var s2s: Dictionary = BlendEngine.crouch_height_plan("slide_to_stand")
	assert_lt(float(s2c["recover_secs"]), float(s2s["recover_secs"]),
		"slide->crouch fades recover at crouch height, not clip end")
	assert_lt(float(s2c["fade_out"]), float(s2s["fade_out"]),
		"slide->crouch crossfade is tuned shorter than slide->stand")
	assert_lt(3.0 * float(s2c["smooth"]), float(s2c["recover_secs"]) + float(s2c["fade_out"]),
		"slide->crouch blend home before crossfade ends")

func test_turn_step_threshold_and_settle() -> void:
	var dt := 1.0 / 60.0
	var residual := 0.0
	var stepping := false
	# Slow yaw 0.5 rad/s for 0.5 s: residual 0.25, no stepping.
	for i in range(30):
		var r: Array = BlendEngine.turn_step(residual, stepping, 0.5, true, dt)
		residual = r[0]; stepping = r[1]
	assert_almost_eq(residual, 0.25, 0.02, "residual integrates yaw")
	assert_false(stepping, "below threshold: feet planted")
	assert_almost_eq(BlendEngine.turn_spine_comp(residual), residual, 0.001,
		"spine comp carries the residual below threshold")
	# Fast yaw past threshold: stepping, correction bounded.
	var saw_stepping := false
	var max_residual := 0.0
	for i in range(48): # 0.8 s at 1.96 rad/s = 90 deg
		var r: Array = BlendEngine.turn_step(residual, stepping, 1.96, true, dt)
		residual = r[0]; stepping = r[1]
		saw_stepping = saw_stepping or stepping
		max_residual = maxf(max_residual, absf(residual))
	assert_true(saw_stepping, "past threshold: stepping")
	assert_lt(max_residual, 1.2, "correction bounds the lag during a 90 deg turn")
	# Yaw stops: settles home, stepping ends.
	for i in range(120):
		var r: Array = BlendEngine.turn_step(residual, stepping, 0.0, true, dt)
		residual = r[0]; stepping = r[1]
	assert_almost_eq(residual, 0.0, 0.001, "residual settles home")
	assert_false(stepping, "stepping ends at home")
	# Ineligible: residual decays, never steps.
	var r2: Array = BlendEngine.turn_step(0.8, true, 2.0, false, dt)
	assert_false(r2[1], "ineligible: no stepping")
	assert_lt(absf(float(r2[0])), 0.8, "ineligible: residual decays")

# --- Crouch enter/exit: one height channel ---

func test_crouch_enter_blend_holds_during_shot_fadein() -> void:
	var anim := _make_anim()
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 30)
	var ys := await _drive(anim, 0.0, CharacterAnimation.RemoteState.CROUCH, 6)
	# First 0.1 s: OneShot owns height; blend has barely moved
	# (before the fix it ramped at smooth 0.14 from frame one).
	assert_lt(anim.current_crouch_blend(), 0.35,
		"blend holds while enter shot fades in (was double-driven)")
	assert_eq(anim.crouch_height_owner(), "enter", "enter shot owns height")
	ys += await _drive(anim, 0.0, CharacterAnimation.RemoteState.CROUCH, 54)
	assert_almost_eq(anim.current_crouch_blend(), 1.0, 0.05, "blend home after enter")
	assert_almost_eq(_pelvis_y(anim), 0.47, 0.06, "settles at crouch pelvis height")
	var min_y := 9.0
	for y in ys:
		min_y = minf(min_y, float(y))
	assert_gt(min_y, 0.38, "no double-dip below crouch height (min %.3f)" % min_y)

func test_crouch_exit_no_double_rise() -> void:
	var anim := _make_anim()
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.CROUCH, 60)
	var ys := await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 6)
	assert_gt(anim.current_crouch_blend(), 0.65,
		"blend holds while exit shot fades in")
	assert_eq(anim.crouch_height_owner(), "exit", "exit shot owns height")
	ys += await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 54)
	assert_almost_eq(anim.current_crouch_blend(), 0.0, 0.05, "blend released after exit")
	assert_almost_eq(_pelvis_y(anim), 0.88, 0.06, "settles at stand pelvis height")
	var max_y := 0.0
	for y in ys:
		max_y = maxf(max_y, float(y))
	assert_lt(max_y, 0.96, "no double-rise above stand height (max %.3f)" % max_y)

# --- Slide -> crouch tuned crossfade ---

func test_slide_to_crouch_no_overshoot_bounce() -> void:
	var anim := _make_anim()
	await _drive(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 30)
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 66)
	var ys := await _drive(anim, 0.0, CharacterAnimation.RemoteState.CROUCH, 90)
	assert_almost_eq(_pelvis_y(anim), 0.47, 0.07, "slide->crouch settles at crouch height")
	assert_almost_eq(anim.current_crouch_blend(), 1.0, 0.05, "crouch branch home")
	# After the first 0.25 s of exit the pelvis must not rise toward
	# the recover clip's 0.70 m stand-bound end and fall back.
	var max_late := 0.0
	for i in range(15, ys.size()):
		max_late = maxf(max_late, float(ys[i]))
	assert_lt(max_late, 0.60,
		"no recover overshoot bounce (late max %.3f, generic fade hit ~0.65)" % max_late)

func test_slide_to_stand_still_rises() -> void:
	var anim := _make_anim()
	await _drive(anim, 5.5, CharacterAnimation.RemoteState.MOVE, 30)
	await _drive(anim, 6.6, CharacterAnimation.RemoteState.SLIDE, 66)
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 90)
	assert_almost_eq(_pelvis_y(anim), 0.88, 0.07, "slide->stand settles standing")
	assert_almost_eq(anim.current_crouch_blend(), 0.0, 0.05, "crouch branch released")

# --- Turn-in-place wiring ---

func test_turn_spine_comp_and_shuffle() -> void:
	var anim := _make_anim()
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 30)
	# Slow turn: spine comp twists, shuffle stays off.
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 30, 0.5)
	assert_gt(anim.additive_driver.aim_yaw(), 0.1, "spine comp follows residual")
	assert_almost_eq(anim.additive_driver.turn_shuffle_amount(), 0.0, 0.001,
		"no shuffle below threshold")
	# Fast turn past threshold: shuffle on, root correction signed.
	var saw_shuffle := false
	for i in range(48):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false,
			Vector2(0, 1), 0.0, 0.0, 0, 1.96)
		await get_tree().physics_frame
		if absf(anim.additive_driver.turn_shuffle_amount()) > 0.1:
			saw_shuffle = true
	assert_true(saw_shuffle, "shuffle steps while root corrects")
	# Root counter-rotation: anim node yaw lags desired by residual.
	assert_almost_eq(anim.rotation.y, -anim.turn_residual(), 0.02,
		"root correction applied to mesh yaw")
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.IDLE, 120, 0.0)
	assert_almost_eq(anim.turn_residual(), 0.0, 0.05, "turn settles home")
	assert_almost_eq(anim.additive_driver.turn_shuffle_amount(), 0.0, 0.001,
		"shuffle off at home")

func test_crouch_turn_in_place() -> void:
	var anim := _make_anim()
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.CROUCH, 60)
	var saw_stepping := false
	for i in range(48):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.CROUCH, false,
			Vector2(0, 1), 0.0, 0.0, 0, -1.96)
		await get_tree().physics_frame
		saw_stepping = saw_stepping or anim.turn_stepping()
	assert_true(saw_stepping, "crouch turn steps past threshold")
	await _drive(anim, 0.0, CharacterAnimation.RemoteState.CROUCH, 120, 0.0)
	assert_almost_eq(anim.turn_residual(), 0.0, 0.05, "crouch turn settles")
	assert_almost_eq(_pelvis_y(anim), 0.47, 0.07, "still crouched after turn")
