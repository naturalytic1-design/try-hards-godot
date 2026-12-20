extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## WZ pack (Patrick 2026-12-16): profile helpers, semantic manifest
## resolution against the loaded libraries, profile transition
## timings/fades in the built tree, priority order, pivot /
## walk-to-sprint / sprint-stop-180 / land-variant / dive-recover
## wiring, and reload untouched (clip + fades unchanged).

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _drive(anim: CharacterAnimation, frames: int, speed: float,
		state: int, dir: Vector2 = Vector2(0, 1), ads: bool = false) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, ads, dir)
		await get_tree().physics_frame

func test_profile_helpers() -> void:
	assert_almost_eq(WZAnimationProfile.smooth01(0.0), 0.0, 0.001)
	assert_almost_eq(WZAnimationProfile.smooth01(1.0), 1.0, 0.001)
	assert_almost_eq(WZAnimationProfile.smoother01(0.5), 0.5, 0.001)
	# transition_weight: full in the middle, faded at both ends.
	assert_almost_eq(WZAnimationProfile.transition_weight(0.31, 0.62, 0.10, 0.14), 1.0, 0.001)
	assert_lt(WZAnimationProfile.transition_weight(0.02, 0.62, 0.10, 0.14), 0.5)
	assert_lt(WZAnimationProfile.transition_weight(0.60, 0.62, 0.10, 0.14), 0.5)
	# stride_rate clamp band.
	assert_almost_eq(WZAnimationProfile.stride_rate(2.55, 2.55), 1.0, 0.001)
	assert_almost_eq(WZAnimationProfile.stride_rate(7.0, 2.55),
		WZAnimationProfile.MAX_LOCOMOTION_RATE, 0.001, "stride rate capped")
	assert_almost_eq(WZAnimationProfile.stride_rate(0.5, 2.55),
		WZAnimationProfile.MIN_LOCOMOTION_RATE, 0.001, "stride rate floored")
	assert_almost_eq(BlendEngine.wz_stride_rate(7.0, 2.55),
		WZAnimationProfile.MAX_LOCOMOTION_RATE, 0.001)
	# sprint weight + bank cap + direction damp convergence.
	assert_almost_eq(WZAnimationProfile.sprint_weight(3.0, 3.0, 5.5), 0.0, 0.001)
	assert_almost_eq(WZAnimationProfile.sprint_weight(5.5, 3.0, 5.5), 1.0, 0.001)
	assert_lte(absf(WZAnimationProfile.bank_target(9.0, 7.0)),
		WZAnimationProfile.MAX_BANK_RADIANS + 0.001, "bank capped ~11.5 deg")
	assert_almost_eq(WZAnimationProfile.bank_target(9.0, 0.0), 0.0, 0.001,
		"bank scales to zero at idle")
	var damped := BlendEngine.wz_damp_direction(Vector2.ZERO, Vector2(1, 0), 0.5)
	assert_gt(damped.x, 0.9, "direction damp converges at response 10/s")
	# Priority order: death > mantle > dive > slide > prone >
	# land > sprint transition > crouch > locomotion > upper body.
	assert_gt(BlendEngine.wz_priority("death"), BlendEngine.wz_priority("mantle"))
	assert_gt(BlendEngine.wz_priority("dive"), BlendEngine.wz_priority("slide"))
	assert_gt(BlendEngine.wz_priority("slide"), BlendEngine.wz_priority("prone_transition"))
	assert_gt(BlendEngine.wz_priority("jump_land"), BlendEngine.wz_priority("sprint_transition"))
	assert_gt(BlendEngine.wz_priority("locomotion"), BlendEngine.wz_priority("upper_body_action"))
	assert_true(BlendEngine.wz_can_interrupt("locomotion", "dive"))
	assert_false(BlendEngine.wz_can_interrupt("dive", "locomotion"))
	# BlendEngine literal copies stay equal to the profile.
	for pair in [["sprint_enter", BlendEngine.WZ_SPRINT_ENTER],
			["sprint_stop", BlendEngine.WZ_SPRINT_STOP],
			["walk_to_sprint", BlendEngine.WZ_WALK_TO_SPRINT],
			["pivot_90", BlendEngine.WZ_PIVOT_90],
			["pivot_180", BlendEngine.WZ_PIVOT_180],
			["crouch_enter", BlendEngine.WZ_CROUCH_ENTER],
			["jump_land_heavy", BlendEngine.WZ_JUMP_LAND_HEAVY]]:
		var prof: Dictionary = WZAnimationProfile.get_transition(pair[0])
		assert_almost_eq(float(pair[1]["duration"]), float(prof["duration"]), 0.001, pair[0] + " duration")
		assert_almost_eq(float(pair[1]["fade_in"]), float(prof["fade_in"]), 0.001, pair[0] + " fade_in")
		assert_almost_eq(float(pair[1]["fade_out"]), float(prof["fade_out"]), 0.001, pair[0] + " fade_out")

func test_manifest_resolves() -> void:
	var anim := _make_anim()
	assert_true(anim.has_wz_pack(), "wz library + pivot/dive-recover/heavy-land nodes built")
	var required := WZAnimationProfile.get_required_clips()
	assert_eq(required.size(), 55, "manifest covers every required clip")
	var missing: Array[String] = []
	for semantic in required:
		var actual := WZAnimationProfile.manifest_clip(semantic)
		if actual == "":
			missing.append(semantic)
		else:
			assert_true(anim.anim_library_has(actual),
				"%s -> %s resolves in loaded libraries" % [semantic, actual])
	# Run diagonals filled by the WZ full-body expansion
	# (2026-12-16); every manifest clip now resolves.
	missing.sort()
	assert_eq(missing, [], "manifest fully resolved")
	for clip in ["wz/walk_to_sprint", "wz/sprint_stop_180",
			"wz/pivot_left_90", "wz/pivot_right_90",
			"wz/pivot_left_180", "wz/pivot_right_180",
			"wz/ads_diagonal_forward_left", "wz/ads_diagonal_forward_right",
			"wz/ads_diagonal_back_left", "wz/ads_diagonal_back_right",
			"wz/dive_recover", "wz/jump_land_light", "wz/jump_land_heavy",
			"wz/tactical_sprint_loop"]:
		assert_true(anim.anim_library_has(clip), "wz clip present: " + clip)
		var a: Animation = anim.anim_player.get_animation(clip)
		assert_gt(a.get_track_count(), 40, clip + " full-body tracks")
	# Loop modes: diagonals + tac loop; transients one-shot.
	assert_eq(anim.anim_player.get_animation("wz/ads_diagonal_forward_left").loop_mode,
		Animation.LOOP_LINEAR)
	assert_eq(anim.anim_player.get_animation("wz/tactical_sprint_loop").loop_mode,
		Animation.LOOP_LINEAR)
	assert_eq(anim.anim_player.get_animation("wz/pivot_left_90").loop_mode,
		Animation.LOOP_NONE)
	# Profile durations on authored clips.
	assert_almost_eq(anim.anim_player.get_animation("wz/walk_to_sprint").length, 0.46, 0.01)
	assert_almost_eq(anim.anim_player.get_animation("wz/pivot_left_90").length, 0.42, 0.01)
	assert_almost_eq(anim.anim_player.get_animation("wz/sprint_stop_180").length, 0.62, 0.01)
	assert_almost_eq(anim.anim_player.get_animation("wz/jump_land_light").length, 0.34, 0.01)
	assert_almost_eq(anim.anim_player.get_animation("wz/jump_land_heavy").length, 0.58, 0.01)

func test_tree_fades_from_profile() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root
	var alive: AnimationNodeBlendTree = life.get_node("Alive")
	for spec in [["SprintEnterShot", BlendEngine.WZ_SPRINT_ENTER],
			["SprintStopShot", BlendEngine.WZ_SPRINT_STOP],
			["WalkToSprintShot", BlendEngine.WZ_WALK_TO_SPRINT],
			["PivotLeft90Shot", BlendEngine.WZ_PIVOT_90],
			["PivotRight180Shot", BlendEngine.WZ_PIVOT_180],
			["CrouchEnterShot", BlendEngine.WZ_CROUCH_ENTER],
			["CrouchExitShot", BlendEngine.WZ_CROUCH_EXIT],
			["JumpStartShot", BlendEngine.WZ_JUMP_START],
			["JumpLandShot", BlendEngine.WZ_JUMP_LAND_LIGHT],
			["JumpLandHeavyShot", BlendEngine.WZ_JUMP_LAND_HEAVY],
			["DiveShot", BlendEngine.WZ_DIVE]]:
		var shot: AnimationNodeOneShot = alive.get_node(spec[0])
		assert_not_null(shot, spec[0] + " exists")
		assert_almost_eq(shot.fadein_time, float(spec[1]["fade_in"]), 0.001, spec[0] + " fade_in")
		assert_almost_eq(shot.fadeout_time, float(spec[1]["fade_out"]), 0.001, spec[0] + " fade_out")
	# ADS space carries the authored diagonal points.
	var ads_space: AnimationNodeBlendSpace2D = alive.get_node("AdsLocomotion")
	assert_eq(ads_space.get_blend_point_count(), 9, "ADS idle/fwd/back/strafe + 4 diagonals")
	# Reload untouched: same clips, same fades as before the pack.
	var reload_shot: AnimationNodeOneShot = alive.get_node("ReloadShot")
	assert_almost_eq(reload_shot.fadein_time, BlendEngine.FADE_IN_RELOAD, 0.001)
	assert_almost_eq(reload_shot.fadeout_time, BlendEngine.FADE_OUT_ACTION, 0.001)
	assert_eq((alive.get_node("Reload") as AnimationNodeAnimation).animation, "Pistol_Reload")
	assert_eq((alive.get_node("ReloadRifle") as AnimationNodeAnimation).animation,
		"kevin/kevin_rifle_reload")

func test_walk_to_sprint_and_stop_180() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# Walk, then sprint: walk_to_sprint transition fires.
	await _drive(anim, 30, 4.8, move)
	await _drive(anim, 5, 5.5, move)
	assert_true(anim.sprint_enter_active(), "sprint transition active from walk")
	# Sprint forward, then reverse direction and halt: stop-180.
	await _drive(anim, 60, 5.5, move, Vector2(0, 1))
	await _drive(anim, 5, 1.0, move, Vector2(0, -1))
	assert_eq(anim.last_sprint_stop_variant(), "sprint_stop_180",
		"reversal at sprint end plays sprint_stop_180")

func test_pivot_fires_on_direction_change() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	await _drive(anim, 30, 3.0, move, Vector2(0, 1))
	await _drive(anim, 5, 3.0, move, Vector2(1, 0))
	assert_true(anim.pivot_active(), "90 deg direction change fires a pivot")
	assert_eq(anim.last_pivot(), "pivot_right_90", "right turn pivots right")
	# No refire while holding the new direction.
	await _drive(anim, 90, 3.0, move, Vector2(1, 0))
	assert_false(anim.pivot_active(), "pivot does not refire on held direction")

func test_pivot_fires_on_gradual_reversal() -> void:
	# Stick reversal: travel direction rotates gradually frame to
	# frame (velocity turn), never jumping >1.15 rad in one frame.
	# Latched reference heading must still fire the pivot; a slow
	# turn over ~2 s must not.
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	await _drive(anim, 30, 3.0, move, Vector2(0, 1))
	for i in range(18):
		var a := -PI * 0.5 * float(i + 1) / 18.0
		await _drive(anim, 1, 3.0, move, Vector2(-sin(a), cos(a)))
	assert_true(anim.pivot_active(), "gradual 90 deg reversal fires pivot")
	var anim2 := _make_anim()
	await _drive(anim2, 30, 3.0, move, Vector2(0, 1))
	for i in range(120):
		var a2 := -PI * 0.5 * float(i + 1) / 120.0
		await _drive(anim2, 1, 3.0, move, Vector2(-sin(a2), cos(a2)))
	assert_false(anim2.pivot_active(), "slow turn does not fire pivot")

func test_pivot_signal_single_source() -> void:
	# Patrick 2026-12-19 pivot desync: pivot_signal() is the ONE
	# envelope camera roll reads. It must be >0 only while a
	# pivot-family clip actually plays, and exactly 0 when the
	# trigger is suppressed (busy) or the clip has ended — the old
	# movement-side velocity-vs-stick read leaned the camera into
	# pivots the body never played.
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	assert_almost_eq(anim.pivot_signal(), 0.0, 0.001, "no signal at rest")
	# 90 deg direction change at walk speed: clip fires, signal rises.
	await _drive(anim, 30, 3.0, move, Vector2(0, 1))
	await _drive(anim, 8, 3.0, move, Vector2(1, 0))
	assert_true(anim.pivot_active(), "pivot clip playing")
	assert_gt(anim.pivot_signal(), 0.05, "signal cues the playing pivot")
	assert_lte(anim.pivot_signal(), 1.0, "signal bounded 0..1")
	# Held direction: clip ends, signal returns to exactly 0.
	await _drive(anim, 90, 3.0, move, Vector2(1, 0))
	assert_false(anim.pivot_active(), "pivot ended")
	assert_almost_eq(anim.pivot_signal(), 0.0, 0.001,
		"signal 0 after clip ends (no stale lean)")
	# Busy suppression: same direction change in ADS plays no
	# pivot, so the signal (and therefore camera lean) stays 0.
	var anim2 := _make_anim()
	await _drive(anim2, 30, 3.0, move, Vector2(0, 1))
	await _drive(anim2, 8, 3.0, move, Vector2(1, 0), true)
	assert_false(anim2.pivot_active(), "ADS suppresses pivot clip")
	assert_almost_eq(anim2.pivot_signal(), 0.0, 0.001,
		"suppressed pivot = no camera lean cue")
	# Sprint-stop-180 is pivot-family: reversal halt cues lean too.
	var anim3 := _make_anim()
	await _drive(anim3, 60, 5.5, move, Vector2(0, 1))
	await _drive(anim3, 8, 1.0, move, Vector2(0, -1))
	assert_eq(anim3.last_sprint_stop_variant(), "sprint_stop_180")
	assert_gt(anim3.pivot_signal(), 0.05,
		"stop-180 clip cues the lean while it plays")
	await _drive(anim3, 90, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_almost_eq(anim3.pivot_signal(), 0.0, 0.001,
		"stop-180 signal clears after the clip")

func test_land_variants_and_dive_recover() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# Short jump -> light landing.
	await _drive(anim, 20, 4.8, CharacterAnimation.RemoteState.JUMP)
	await _drive(anim, 3, 4.8, move)
	assert_true(anim.jump_land_active(), "light landing active")
	assert_false(anim.jump_land_heavy_active(), "short airtime is not heavy")
	await _drive(anim, 60, 0.0, CharacterAnimation.RemoteState.IDLE)
	# Long fall -> heavy landing.
	await _drive(anim, 80, 4.8, CharacterAnimation.RemoteState.JUMP)
	await _drive(anim, 3, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_true(anim.jump_land_heavy_active(), "long airtime plays heavy landing")
	await _drive(anim, 80, 0.0, CharacterAnimation.RemoteState.IDLE)
	# Dive ending standing -> dive_recover; dive -> prone -> none.
	await _drive(anim, 30, 5.0, CharacterAnimation.RemoteState.DIVE)
	await _drive(anim, 3, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_true(anim.dive_recover_active(), "dive ending standing recovers")
	await _drive(anim, 80, 0.0, CharacterAnimation.RemoteState.IDLE)
	await _drive(anim, 30, 5.0, CharacterAnimation.RemoteState.DIVE)
	await _drive(anim, 3, 0.0, CharacterAnimation.RemoteState.PRONE)
	assert_false(anim.dive_recover_active(), "dive into prone does not stand up")

func test_additive_head_and_weapon_counter() -> void:
	var anim := _make_anim()
	var drv := anim.additive_driver
	drv.set_lean(1.0)
	drv.set_posture_pitch(0.16)
	for i in range(60):
		drv.tick(1.0 / 60.0)
	var stab := drv.head_stabilization()
	assert_lt(stab.y, 0.0, "head counter-rolls against lean")
	assert_lt(stab.x, 0.0, "head counter-pitches against posture hunch")
	drv.set_sway(0.08)
	for i in range(60):
		drv.tick(1.0 / 60.0)
	assert_lt(drv.weapon_counter_yaw(), 0.0, "weapon counter-yaws against sway")
	assert_almost_eq(absf(drv.weapon_counter_yaw()),
		absf(drv.sway()) * WZAnimationProfile.WEAPON_COUNTER_ROTATION, 0.001)
