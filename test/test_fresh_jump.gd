## Fresh jump clips (Patrick 2026-12-20): approved Blender
## jump-in-place + running jump replace the UAL jump chain,
## selected by horizontal speed; other locomotion untouched.
extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func test_fresh_library_has_only_fresh_clips() -> void:
	var lib := SharedAnimLibraries.shared_library("fresh")
	assert_not_null(lib, "fresh jump library loads")
	var names := lib.get_animation_list()
	assert_eq(names.size(), 14, "only the fourteen fresh clips")
	assert_true(lib.has_animation("Jump_InPlace"))
	assert_true(lib.has_animation("Jump_Running"))
	assert_true(lib.has_animation("BunnyHop_Sideways"))
	assert_true(lib.has_animation("Slide_Fresh"))
	assert_true(lib.has_animation("Sprint_Fresh"))
	assert_true(lib.has_animation("TacSprint_Fresh"))
	assert_true(lib.has_animation("Crouch_Fresh"))
	assert_true(lib.has_animation("Slide_Sustain_Fresh"))
	assert_true(lib.has_animation("Slide_Recover_Fresh"))
	assert_true(lib.has_animation("Idle_Fresh"))
	assert_true(lib.has_animation("Dive_Fresh"))
	assert_between(lib.get_animation("Dive_Fresh").length, 0.7, 0.9, "dive 24f@30fps ~0.8s")
	assert_true(lib.has_animation("Prone_Idle_Fresh"))
	assert_true(lib.has_animation("Prone_Crawl_Fresh"))
	assert_true(lib.has_animation("Mantle_Fresh"))
	for n in ["Sprint_Fresh", "TacSprint_Fresh", "Crouch_Fresh", "Slide_Sustain_Fresh", "Idle_Fresh", "Prone_Idle_Fresh", "Prone_Crawl_Fresh"]:
		assert_eq(lib.get_animation(n).loop_mode, Animation.LOOP_LINEAR, "%s loops" % n)
	assert_between(lib.get_animation("Slide_Fresh").length, 0.55, 0.7, "slide 18f@30fps")
	assert_between(lib.get_animation("Slide_Sustain_Fresh").length, 0.05, 0.15, "sustain segment")
	assert_between(lib.get_animation("Slide_Recover_Fresh").length, 0.1, 0.25, "recover segment")
	assert_between(lib.get_animation("Idle_Fresh").length, 2.3, 2.5, "idle 72f@30fps loop")
	for n in names:
		var a := lib.get_animation(n)
		if n in ["Slide_Sustain_Fresh", "Slide_Recover_Fresh",
				"Prone_Idle_Fresh", "Prone_Crawl_Fresh"]:
			continue
		if n != "Idle_Fresh":
			assert_between(a.length, 0.4, 1.2, "%s game timing" % n)
		assert_gt(a.get_track_count(), 30, "%s full-body tracks" % n)

func test_fresh_idle_wired_at_blendspace_centre() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fresh_idle, "fresh idle wired")
	assert_true(anim.anim_player.has_animation("fresh/Idle_Fresh"))
	# Standing still: pelvis stays at standing height, feet planted
	# (ankle travel tiny) while the weight shift moves the pelvis.
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	var pelvis: int = anim.skeleton.find_bone("pelvis")
	var foot_l: int = anim.skeleton.find_bone("foot_l")
	var foot_r: int = anim.skeleton.find_bone("foot_r")
	var px: Array[float] = []
	var fl: Array[Vector3] = []
	var fr: Array[Vector3] = []
	for i in range(150):
		anim.anim_tree.advance(1.0 / 30.0)
		px.append(anim.skeleton.get_bone_global_pose(pelvis).origin.x)
		fl.append(anim.skeleton.get_bone_global_pose(foot_l).origin)
		fr.append(anim.skeleton.get_bone_global_pose(foot_r).origin)
	assert_between(anim.skeleton.get_bone_global_pose(pelvis).origin.y, 0.8, 1.0,
		"pelvis at standing height")
	assert_gt(px.max() - px.min(), 0.008, "weight shift moves pelvis (%.3f)" % (px.max() - px.min()))
	assert_lt(px.max() - px.min(), 0.05, "weight shift stays subtle")
	for feet in [fl, fr]:
		var lo: Vector3 = feet[0]
		var hi: Vector3 = feet[0]
		for pp in feet:
			lo = lo.min(pp)
			hi = hi.max(pp)
		assert_lt((hi - lo).length(), 0.03, "foot planted, travel %.3f" % (hi - lo).length())

func test_fresh_jump_nodes_wired_and_selected_by_speed() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fresh_jump_inplace, "in-place OneShot wired")
	assert_true(anim._has_fresh_jump_running, "running OneShot wired")
	assert_true(anim.anim_player.has_animation("fresh/Jump_InPlace"))
	assert_true(anim.anim_player.has_animation("fresh/Jump_Running"))
	anim.play_jump(0.0)
	assert_eq(anim._last_fresh_jump, "inplace", "standing jump = in-place clip")
	anim.play_jump(5.5)
	assert_eq(anim._last_fresh_jump, "running", "sprint jump = running clip")
	anim.play_jump(1.0)
	assert_eq(anim._last_fresh_jump, "inplace", "walk jump = in-place clip")

func test_fresh_jump_moves_pelvis() -> void:
	var anim := _make_anim()
	var hips: int = anim.skeleton.find_bone("pelvis")
	assert_gt(hips, -1, "pelvis bone exists")
	anim.play_jump(0.0)
	var ys: Array[float] = []
	for i in range(70):
		await get_tree().physics_frame
		ys.append(anim.skeleton.get_bone_global_pose(hips).origin.y)
	var lo: float = ys.min()
	var hi: float = ys.max()
	assert_gt(hi - lo, 0.25, "pelvis travels crouch->peak (%.2f..%.2f)" % [lo, hi])

func test_bunny_and_slide_wired() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fresh_bunny, "bunny OneShot wired")
	assert_true(anim._has_fresh_slide, "fresh slide OneShot wired")
	anim.play_jump(5.5, 5.0, 1.0)
	assert_eq(anim._last_fresh_jump, "bunny", "sideways airborne = bunny hop")
	anim.play_jump(5.5, 1.0, 5.0)
	assert_eq(anim._last_fresh_jump, "running", "forward airborne = running jump")
	anim._update_slide_phases(true, 7.0)
	assert_eq(anim.current_slide_phase(), 2, "fresh slide enters HOLD directly")
	anim._update_slide_phases(false, 0.0)
	assert_eq(anim.current_slide_phase(), 3, "slide exit phase")
	assert_eq(anim._last_slide_exit, "recover", "slow exit = fresh recover segment")

func test_fresh_locomotion_wired() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fresh_sprint, "fresh sprint branch wired")
	assert_true(anim._has_fresh_tac, "fresh tac gait wired")
	assert_true(anim._has_fresh_crouch, "fresh crouch fwd wired")
	assert_true(anim._has_fresh_sustain, "slide sustain loop wired")
	assert_true(anim._has_fresh_recover, "slide recover wired")
	assert_eq(String(anim._crouch_points()[1][0]), "fresh/Crouch_Fresh",
		"crouch fwd point is fresh clip")
	# Sprint gate ramps in at sprint state, out at walk.
	for i in range(30):
		anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
		anim.anim_tree.advance(1.0 / 20.0)
	assert_gt(anim._sprint_blend, 0.9, "sprint blend on at 5.5 m/s")
	for i in range(30):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
		anim.anim_tree.advance(1.0 / 20.0)
	assert_lt(anim._sprint_blend, 0.1, "sprint blend off at walk")

func test_slide_lean_weight_curve() -> void:
	# Ease-out in, speed-scaled floor 0.6, wobble in core, fast out.
	assert_almost_eq(CharacterAnimation.slide_lean_weight(0.0, 7.15), 0.0, 0.001)
	assert_between(CharacterAnimation.slide_lean_weight(0.3, 7.15), 0.94, 1.06,
		"core weight ~1 at max speed")
	assert_between(CharacterAnimation.slide_lean_weight(0.3, 1.0), 0.56, 0.64,
		"slow slide weight floors at 0.6 scale")
	assert_almost_eq(CharacterAnimation.slide_lean_weight(0.5, 7.15, 0.15), 0.0, 0.001,
		"exit ease-out done by 0.15 s")
	assert_gt(CharacterAnimation.slide_lean_weight(0.08, 7.15),
		CharacterAnimation.slide_lean_weight(0.02, 7.15), "ramps in")

func test_slide_hand_skid_weight_curve() -> void:
	# Support hand on gun in anticipation, leaves during drop,
	# full skid through core+sustain, back on recovery.
	assert_almost_eq(CharacterAnimation.slide_hand_skid_weight(0.0), 0.0, 0.001)
	assert_almost_eq(CharacterAnimation.slide_hand_skid_weight(0.10), 0.0, 0.001,
		"still on gun at drop start")
	assert_between(CharacterAnimation.slide_hand_skid_weight(0.15), 0.4, 0.6,
		"halfway down mid-drop")
	assert_almost_eq(CharacterAnimation.slide_hand_skid_weight(0.20), 1.0, 0.001,
		"full skid at core f6")
	assert_almost_eq(CharacterAnimation.slide_hand_skid_weight(0.45), 1.0, 0.001,
		"full skid through sustain")
	assert_between(CharacterAnimation.slide_hand_skid_weight(0.5, 0.075), 0.4, 0.6,
		"halfway back mid-recovery")
	assert_almost_eq(CharacterAnimation.slide_hand_skid_weight(0.5, 0.15), 0.0, 0.001,
		"back on gun by recovery end")
func test_fresh_dive_wired() -> void:
	var anim := _make_anim()
	assert_true(anim._has_dive, "DiveShot wired")
	assert_true(anim._has_fresh_dive, "fresh dive clip selected")
	assert_true(anim.anim_player.has_animation("fresh/Dive_Fresh"))
	anim.play_dive()
