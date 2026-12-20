extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Rig overhaul (Patrick 2026-12-15): directional crouch/prone
## BlendSpace2Ds at measured natives, sprint enter/stop latch,
## jump start/land phases, prone facing consistency, remote
## consistency, foot-slide arithmetic at game speeds.

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _bone(anim: CharacterAnimation, bone_name: String) -> Vector3:
	return anim.skeleton.get_bone_global_pose(
		anim.skeleton.find_bone(bone_name)).origin

func _drive(anim: CharacterAnimation, frames: int, speed: float,
		state: int, dir: Vector2 = Vector2(0, 1)) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, false, dir)
		await get_tree().physics_frame

func test_overhaul_libraries_and_clips_present() -> void:
	var anim := _make_anim()
	assert_true(anim.has_rig_overhaul(), "cinevva+authored libs, crouch/prone 2D built")
	for clip in ["cinevva/sprint_enter", "cinevva/crouch_enter", "cinevva/crouch_exit",
			"cinevva/jump_start", "cinevva/jump_land",
			"authored/prone_crawl_forward", "authored/prone_crawl_backward",
			"authored/prone_crawl_left", "authored/prone_crawl_right",
			"authored/sprint_stop", "authored/sprint_stop_left",
			"authored/sprint_stop_right",
			"rigfix/crouch_fwd", "rigfix/crouch_fwd_left", "rigfix/crouch_back_right",
			"rigfix/ProneHold", "rigfix/ProneEntry", "rigfix/ProneExit",
			"rigfix/JumpStartFixed", "rigfix/JumpLandFixed"]:
		assert_true(anim.anim_library_has(clip), "clip present: " + clip)
		var a: Animation = anim.anim_player.get_animation(clip)
		assert_gt(a.get_track_count(), 40, clip + " has full-body tracks")
	# walk_to_sprint is genuinely missing from the Cinevva GLB: not faked.
	assert_false(anim.anim_library_has("cinevva/walk_to_sprint"),
		"walk_to_sprint absent (missing source, never faked)")

func test_crouch_blendspace_8way_points() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root
	var alive: AnimationNodeBlendTree = life.get_node("Alive")
	var space: AnimationNodeBlendSpace2D = alive.get_node("CrouchLocomotion")
	assert_not_null(space, "CrouchLocomotion is BlendSpace2D")
	assert_true(space.sync, "crouch gaits phase-synced")
	assert_eq(space.get_blend_point_count(), 9, "idle centre + 8 directions")
	var positions := {}
	for i in range(space.get_blend_point_count()):
		positions[space.get_blend_point_name(i)] = space.get_blend_point_position(i)
	assert_eq(positions["extra/Crouch_Idle"], Vector2.ZERO, "idle at centre")
	assert_almost_eq((positions["rigfix/crouch_fwd"] as Vector2).y, 0.50, 0.01, "fwd native")
	assert_almost_eq((positions["rigfix/crouch_back"] as Vector2).y, -0.57, 0.01, "back native")
	assert_almost_eq((positions["rigfix/crouch_left"] as Vector2).x, -0.27, 0.01, "left native (blend x- = left)")
	assert_almost_eq((positions["rigfix/crouch_right"] as Vector2).x, 0.21, 0.01, "right native")
	assert_lt((positions["rigfix/crouch_fwd_left"] as Vector2).x, 0.0, "fwd-left diagonal x-")
	assert_gt((positions["rigfix/crouch_back_right"] as Vector2).x, 0.0, "back-right diagonal x+")

func test_crouch_direction_helper_and_drive() -> void:
	# Direction helper: native in direction + Vector2 blend position.
	var pts := CharacterAnimation.CROUCH_POINTS_2D
	assert_almost_eq(BlendEngine.direction_native(pts, Vector2(0, 1)), 0.50, 0.02, "fwd native")
	assert_almost_eq(BlendEngine.direction_native(pts, Vector2(-1, 0)), 0.27, 0.02, "left native")
	assert_almost_eq(BlendEngine.direction_native(pts, Vector2(1, 1).normalized()),
		0.49, 0.03, "fwd-right diagonal native")
	var pos := BlendEngine.blend_position_for_velocity(pts, Vector2(-1.8, 1.8))
	assert_lt(pos.x, 0.0, "fwd-left velocity blends x-")
	assert_gt(pos.y, 0.0, "fwd-left velocity blends y+")
	assert_almost_eq(pos.length(), 0.48, 0.03, "clamped to diagonal native")
	# direction_change: signed pivot angle, 0 without steering info.
	assert_almost_eq(BlendEngine.direction_change(Vector2(0, 1), Vector2(1, 0)),
		-PI / 2.0, 0.01, "forward -> right is -90 deg in blend space")
	assert_almost_eq(BlendEngine.direction_change(Vector2.ZERO, Vector2(1, 0)),
		0.0, 0.001, "no prev direction, no pivot")
	# Driven: crouch strafe-left plays x- blend pos, pelvis low.
	var anim := _make_anim()
	await _drive(anim, 40, 2.5, CharacterAnimation.RemoteState.CROUCH, Vector2(-1, 0))
	assert_lt(anim.current_crouch_pos().x, -0.15, "crouch-left blend pos x-")
	assert_almost_eq(anim.current_crouch_pos().y, 0.0, 0.05, "pure strafe, no fwd bleed")
	assert_lt(_bone(anim, "pelvis").y, 0.65, "crouched pelvis low while strafing")

func test_crouch_diagonals_recentered() -> void:
	var anim := _make_anim()
	# Raw diagonal pelvis means sit up to 0.24 m off centre; the
	# rigfix copies must sit on the Crouch_Idle mean so the 8-way
	# blend does not shift the body.
	for clip in ["rigfix/crouch_fwd_left", "rigfix/crouch_fwd_right",
			"rigfix/crouch_back_left", "rigfix/crouch_back_right",
			"rigfix/crouch_left", "rigfix/crouch_right"]:
		var mean: Vector2 = anim._pelvis_world_mean_xz(
			anim.anim_player.get_animation(clip))
		assert_almost_eq(mean.x, 0.035, 0.03, clip + " pelvis x recentered")
		assert_almost_eq(mean.y, -0.281, 0.03, clip + " pelvis z recentered")

func test_prone_crawl_blendspace_and_facing() -> void:
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root
	var alive: AnimationNodeBlendTree = life.get_node("Alive")
	var space: AnimationNodeBlendSpace2D = alive.get_node("ProneLocomotion")
	assert_not_null(space, "ProneLocomotion is BlendSpace2D")
	assert_eq(space.get_blend_point_count(), 5, "hold centre + 4 crawl directions")
	# Entry -> hold: head toward +Z (same facing as the crawl, no flip).
	await _drive(anim, 90, 0.0, CharacterAnimation.RemoteState.PRONE)
	assert_gt(_bone(anim, "Head").z, _bone(anim, "pelvis").z + 0.3,
		"prone hold head +Z of pelvis (belly-down, crawl facing)")
	assert_lt(_bone(anim, "pelvis").y, 0.25, "prone pelvis flat")
	# Crawl forward / left / back drive the Vector2 blend pos.
	await _drive(anim, 40, 2.0, CharacterAnimation.RemoteState.PRONE, Vector2(0, 1))
	assert_gt(anim.current_prone_pos().y, 0.3, "crawl fwd blend y+")
	assert_gt(_bone(anim, "Head").z, _bone(anim, "pelvis").z,
		"still head +Z while crawling (no body flip)")
	await _drive(anim, 40, 2.0, CharacterAnimation.RemoteState.PRONE, Vector2(-1, 0))
	assert_lt(anim.current_prone_pos().x, -0.2, "crawl left blend x-")
	await _drive(anim, 40, 2.0, CharacterAnimation.RemoteState.PRONE, Vector2(0, -1))
	assert_lt(anim.current_prone_pos().y, -0.25, "crawl back blend y-")
	# Exit returns to standing, head up.
	await _drive(anim, 90, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_gt(_bone(anim, "pelvis").y, 0.7, "prone exit stands the body up")

func test_sprint_enter_stop_latch_and_variants() -> void:
	var anim := _make_anim()
	await _drive(anim, 20, 4.8, CharacterAnimation.RemoteState.MOVE)
	assert_false(anim.sprint_enter_active(), "no sprint enter at walk speed")
	await _drive(anim, 5, 5.5, CharacterAnimation.RemoteState.MOVE)
	assert_true(anim.sprint_enter_active(), "sprint enter fires on sprint start")
	assert_eq(anim.sprint_transition(), CharacterAnimation.SprintTransition.ENTER,
		"latch in ENTER")
	await _drive(anim, 60, 5.5, CharacterAnimation.RemoteState.MOVE)
	assert_false(anim.sprint_enter_active(), "enter clip finished, not refired")
	# Sprint -> halt: braking stop fires once.
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_eq(anim.last_sprint_stop_variant(), "sprint_stop",
		"forward sprint stops with the centre variant")
	# Lateral sprint -> halt picks the step-out variant.
	var anim2 := _make_anim()
	await _drive(anim2, 40, 5.5, CharacterAnimation.RemoteState.MOVE, Vector2(-1, 0))
	await _drive(anim2, 30, 0.0, CharacterAnimation.RemoteState.IDLE, Vector2(-1, 0))
	assert_eq(anim2.last_sprint_stop_variant(), "sprint_stop_left",
		"leftward sprint stops with the left step-out")
	var anim3 := _make_anim()
	await _drive(anim3, 40, 5.5, CharacterAnimation.RemoteState.MOVE, Vector2(1, 0))
	await _drive(anim3, 30, 0.0, CharacterAnimation.RemoteState.IDLE, Vector2(1, 0))
	assert_eq(anim3.last_sprint_stop_variant(), "sprint_stop_right",
		"rightward sprint stops with the right step-out")
	# Sprint -> walk is NOT a stop.
	var anim4 := _make_anim()
	await _drive(anim4, 40, 5.5, CharacterAnimation.RemoteState.MOVE)
	await _drive(anim4, 40, 4.8, CharacterAnimation.RemoteState.MOVE)
	assert_eq(anim4.last_sprint_stop_variant(), "", "sprint->walk plays no stop clip")

func test_jump_start_air_land_phases() -> void:
	var anim := _make_anim()
	await _drive(anim, 10, 4.8, CharacterAnimation.RemoteState.MOVE)
	anim.drive_remote(4.8, CharacterAnimation.RemoteState.JUMP)
	assert_eq(anim.jump_phase(), CharacterAnimation.JumpPhase.START,
		"takeoff phase on jump entry")
	await _drive(anim, 40, 4.8, CharacterAnimation.RemoteState.JUMP)
	assert_eq(anim.jump_phase(), CharacterAnimation.JumpPhase.AIR,
		"airborne hold after takeoff clip")
	# Landing: recovery clip, not instant idle.
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	assert_eq(anim.jump_phase(), CharacterAnimation.JumpPhase.LAND,
		"landing recovery phase")
	assert_true(anim.jump_land_active(), "land clip playing")
	await _drive(anim, 80, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_eq(anim.jump_phase(), CharacterAnimation.JumpPhase.GROUNDED,
		"recovery finished -> grounded")
	assert_false(anim.jump_land_active(), "land clip done")
	# Sprinting out of a landing blends to locomotion early.
	var anim2 := _make_anim()
	await _drive(anim2, 10, 5.5, CharacterAnimation.RemoteState.JUMP)
	anim2.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
	assert_true(anim2.jump_land_active(), "land recovery on sprint landing")
	await _drive(anim2, 30, 5.5, CharacterAnimation.RemoteState.MOVE)
	assert_false(anim2.jump_land_active(),
		"sprint-out cancels recovery after the dip reads")

func test_foot_slide_arithmetic_at_game_speeds() -> void:
	# Clip ground speed = native x capped rate; slide = body - clip.
	# Crouch fwd: 2.5 m/s body, native 0.50, rate cap 3.2.
	var crouch_rate := clampf(2.5 / 0.50, 0.5, CharacterAnimation.CROUCH_RATE_MAX)
	assert_almost_eq(2.5 - 0.50 * crouch_rate, 0.9, 0.01,
		"crouch fwd foot slide 0.9 m/s at game speed (cap-bound, documented)")
	# Crouch strafe-left: native 0.27, same cap.
	var strafe_rate := clampf(2.5 / 0.27, 0.5, CharacterAnimation.CROUCH_RATE_MAX)
	assert_almost_eq(2.5 - 0.27 * strafe_rate, 1.64, 0.02,
		"crouch strafe slide larger (slow native, cap-bound)")
	# Prone crawl fwd: 2.0 m/s body, native 0.50, cap 2.6.
	var prone_rate := clampf(2.0 / 0.50, 0.6, CharacterAnimation.PRONE_RATE_MAX)
	assert_almost_eq(2.0 - 0.50 * prone_rate, 0.7, 0.01,
		"prone crawl hand/foot slide 0.7 m/s at game speed")
	# Below the cap the rate step-matches exactly (no slide).
	assert_almost_eq(1.0 / BlendEngine.direction_native(
		CharacterAnimation.CROUCH_POINTS_2D, Vector2(0, 1)) * 0.50, 1.0, 0.04,
		"slow crouch step-matches")

func test_remote_consistency_same_inputs_same_pose() -> void:
	var a := _make_anim()
	var b := _make_anim()
	for i in range(50):
		a.drive_remote(2.5, CharacterAnimation.RemoteState.CROUCH, false, Vector2(-0.7, 0.7))
		b.drive_remote(2.5, CharacterAnimation.RemoteState.CROUCH, false, Vector2(-0.7, 0.7))
		await get_tree().physics_frame
	assert_almost_eq(a.current_crouch_pos().x, b.current_crouch_pos().x, 0.001,
		"remote crouch blend pos deterministic")
	assert_almost_eq(_bone(a, "pelvis").y, _bone(b, "pelvis").y, 0.02,
		"remote crouch pelvis matches")
	for i in range(60):
		a.drive_remote(2.0, CharacterAnimation.RemoteState.PRONE, false, Vector2(0, 1))
		b.drive_remote(2.0, CharacterAnimation.RemoteState.PRONE, false, Vector2(0, 1))
		await get_tree().physics_frame
	assert_almost_eq(a.current_prone_pos().y, b.current_prone_pos().y, 0.001,
		"remote prone blend pos deterministic")
	assert_almost_eq(_bone(a, "Head").z, _bone(b, "Head").z, 0.02,
		"remote prone head matches")

func test_tac_posture_distinct_from_sprint() -> void:
	var anim := _make_anim()
	await _drive(anim, 50, 5.5, CharacterAnimation.RemoteState.MOVE)
	var sprint_posture: float = anim.additive_driver.posture_pitch()
	await _drive(anim, 50, 7.0, CharacterAnimation.RemoteState.MOVE)
	var tac_posture: float = anim.additive_driver.posture_pitch()
	assert_almost_eq(sprint_posture, 0.0, 0.02, "sprint posture neutral")
	assert_gt(tac_posture, 0.1, "tac hunch posture engaged (not timescale-only)")

func test_transients_do_not_override_slide_or_reload() -> void:
	var anim := _make_anim()
	await _drive(anim, 40, 5.5, CharacterAnimation.RemoteState.MOVE)
	anim.drive_remote(6.6, CharacterAnimation.RemoteState.SLIDE)
	assert_false(anim.sprint_enter_active(), "slide cancels sprint enter")
	assert_false(anim.sprint_stop_active(), "no sprint stop into a slide")
	await _drive(anim, 40, 6.6, CharacterAnimation.RemoteState.SLIDE)
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE)
	assert_eq(anim.last_sprint_stop_variant(), "",
		"slide exit to idle plays no sprint stop")
	# Reload is untouched by the overhaul (Patrick): same clip,
	# timing and hold; it sits above the sprint-enter legs.
	var anim2 := _make_anim()
	anim2.play_reload(true, 2.0)
	await _drive(anim2, 5, 5.5, CharacterAnimation.RemoteState.MOVE)
	assert_true(anim2.is_reloading_anim(),
		"reload hold unchanged while sprint-enter legs play")
