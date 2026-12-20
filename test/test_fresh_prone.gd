## Fresh prone (2026-12-20): Blender-keyed prone idle + ONE crawl
## cycle replace the authored 4-direction prone variants. Backward
## is the same cycle time-reversed, strafe is the same cycle plus
## additive spine roll — blend/additive principle, no variant clips.
extends GutTest

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func test_fresh_prone_clips_in_library() -> void:
	var lib: AnimationLibrary = SharedAnimLibraries.shared_library("fresh")
	assert_not_null(lib, "fresh library loads")
	for n in ["Prone_Idle_Fresh", "Prone_Crawl_Fresh"]:
		assert_true(lib.has_animation(n), "%s in fresh library" % n)
		var a := lib.get_animation(n)
		assert_eq(a.loop_mode, Animation.LOOP_LINEAR, "%s loops" % n)
		assert_gt(a.get_track_count(), 30, "%s full-body tracks" % n)
	assert_between(lib.get_animation("Prone_Idle_Fresh").length, 1.8, 2.2,
		"idle 60f@30fps breathing loop")
	assert_between(lib.get_animation("Prone_Crawl_Fresh").length, 1.4, 1.8,
		"crawl 48f@30fps cycle")

func test_prone_points_are_one_crawl_clip() -> void:
	var anim := _make_anim()
	assert_true(anim._has_fresh_prone, "fresh prone branch wired")
	assert_true(anim.anim_player.has_animation("fresh/Prone_Idle_Fresh"))
	assert_true(anim.anim_player.has_animation("fresh/Prone_Crawl_Fresh"))
	var pts := anim._prone_points()
	assert_eq(String(pts[0][0]), "fresh/Prone_Idle_Fresh", "centre = fresh idle")
	for i in range(1, pts.size()):
		assert_eq(String(pts[i][0]), "fresh/Prone_Crawl_Fresh",
			"direction %d reuses the one crawl clip" % i)

func test_prone_idle_is_flat_and_low() -> void:
	var anim := _make_anim()
	var hips: int = anim.skeleton.find_bone("pelvis")
	var head: int = anim.skeleton.find_bone("Head")
	for i in range(90):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
		anim.anim_tree.advance(1.0 / 20.0)
	var pelvis_y: float = anim.skeleton.get_bone_global_pose(hips).origin.y
	var head_y: float = anim.skeleton.get_bone_global_pose(head).origin.y
	assert_lt(pelvis_y, 0.35, "pelvis flat on the ground (%.2f)" % pelvis_y)
	assert_lt(head_y, 0.55, "head low, prone not kneeling (%.2f)" % head_y)
	assert_gt(anim.current_prone_blend(), 0.9, "prone blend fully on")

func test_crawl_forward_positive_backward_reversed() -> void:
	var anim := _make_anim()
	for i in range(30):
		anim.drive_remote(0.5, CharacterAnimation.RemoteState.PRONE,
			false, Vector2(0.0, 1.0))
		anim.anim_tree.advance(1.0 / 20.0)
	assert_gt(anim._prone_rate, 0.5, "forward crawl plays forward")
	assert_gt(anim.current_prone_pos().y, 0.2, "blend pos forward")
	for i in range(30):
		anim.drive_remote(0.4, CharacterAnimation.RemoteState.PRONE,
			false, Vector2(0.0, -1.0))
		anim.anim_tree.advance(1.0 / 20.0)
	assert_lt(anim._prone_rate, -0.5,
		"backward crawl = same clip time-reversed (%.2f)" % anim._prone_rate)

func test_prone_strafe_adds_additive_roll() -> void:
	var anim := _make_anim()
	for i in range(60):
		anim.drive_remote(0.35, CharacterAnimation.RemoteState.PRONE,
			false, Vector2(1.0, 0.0))
		anim.anim_tree.advance(1.0 / 20.0)
	assert_not_null(anim.additive_driver, "additive driver present")
	# Roll rides the lean channel: LeanAdd Add2 owns it when wired
	# (driver fed 0, no double), else the additive driver does.
	var roll: float = anim._lean_pos if anim._has_lean_add \
		else anim.additive_driver.lean()
	assert_gt(roll, 0.2,
		"strafe rolls spine into the move (%.2f)" % roll)
	assert_gt(anim._prone_rate, 0.0, "strafe keeps crawl playing forward")
