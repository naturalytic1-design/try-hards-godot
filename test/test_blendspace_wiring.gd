extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## BlendSpace wiring (Worker 8/10, 2026-12-20; bs8 folded into the
## shared container triage-close-bs8, 2026-12-21): harvested WZ
## 8-dir samples + fresh gaits in shared prefix "bs8",
## BlendSpace2D speed x direction for walk/run/sprint/crouch/slide,
## additive lean Add2 with per-bone spine filters. Source bank is
## read-only: 86 clips before and after.

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load(
		"res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func _alive(anim: CharacterAnimation) -> AnimationNodeBlendTree:
	return (anim.anim_tree.tree_root as AnimationNodeStateMachine) \
		.get_node("Alive")

func _point_names(space: AnimationNodeBlendSpace2D) -> Array:
	var names: Array = []
	for i in range(space.get_blend_point_count()):
		names.append(String(space.get_blend_point_name(i)))
	return names

func _drive(anim: CharacterAnimation, frames: int, speed: float,
		state: int, dir: Vector2 = Vector2(0, 1),
		lean: float = 0.0) -> void:
	for i in range(frames):
		anim.drive_remote(speed, state, false, dir, 0.0, lean)
		await get_tree().physics_frame

func test_harvest_inventory_and_shared_library() -> void:
	var bank: AnimationLibrary = load(
		"res://assets/characters/wz_fullbody_library_ual.res")
	assert_eq(bank.get_animation_list().size(), 86,
		"source bank untouched (86 clips, nothing deleted)")
	var bs8: AnimationLibrary = SharedAnimLibraries.shared_library("bs8")
	assert_not_null(bs8, "bs8 prefix in shared container")
	assert_false(ResourceLoader.exists(
		"res://assets/characters/blendspace_library_ual.res"),
		"loose bs8 file folded away")
	var bs8fix: AnimationLibrary = SharedAnimLibraries.derived_library("bs8fix|1")
	assert_not_null(bs8fix, "bs8fix|1 baked in derived container")
	if bs8fix != null:
		assert_eq(bs8fix.get_animation_list().size(), 24,
			"24 grip-fixed bs8 copies baked (no startup re-solve)")
	assert_eq(bs8.get_animation_list().size(), 49,
		"49 harvested samples (walk/run/sprint/slide 8 + crouch 9"
		+ " + fresh 5 + lean 3)")
	for clip in ["WZ_Walk_Diagonal_Fwd_Left", "WZ_Run_Left",
			"WZ_Sprint_Right", "WZ_Sprint_Backward",
			"WZ_Crouch_Diagonal_Back_Right", "WZ_Slide_Left",
			"Sprint_Fresh", "Crouch_Fresh", "Slide_Fresh",
			"lean_left", "lean_neutral", "lean_right"]:
		assert_true(bs8.has_animation(clip), "sample named: " + clip)
	# Lean samples are spine-chain only (5 rotation tracks).
	assert_eq(bs8.get_animation("lean_right").get_track_count(), 5,
		"lean clip = 5 spine-chain tracks")
	var anim_a := _make_anim()
	var anim_b := _make_anim()
	assert_true(anim_a.has_blendspace(), "bs8 + LeanAdd built")
	assert_true(anim_a.anim_player.get_animation_library("bs8") \
		== anim_b.anim_player.get_animation_library("bs8"),
		"one shared AnimationLibrary instance across characters")
	assert_true(anim_a.anim_library_has(
		"bs8fix/WZ_Walk_Diagonal_Fwd_Left"), "grip-fixed walk diag")
	assert_true(anim_a.anim_library_has("bs8fix/WZ_Slide_Left"),
		"grip-fixed slide sample")

func test_blendspace_points_named() -> void:
	var anim := _make_anim()
	var alive := _alive(anim)
	var loco_names := " ".join(_point_names(
		alive.get_node("Locomotion")))
	for clip in ["WZ_Walk_Diagonal_Fwd_Left",
			"WZ_Walk_Diagonal_Fwd_Right",
			"WZ_Walk_Diagonal_Back_Left",
			"WZ_Walk_Diagonal_Back_Right",
			"WZ_Run_Diagonal_Fwd_Left"]:
		assert_true(loco_names.contains(clip),
			"locomotion point: " + clip)
	var sprint_space: AnimationNodeBlendSpace2D = \
		alive.get_node("SprintLocomotion")
	var sprint_names := " ".join(_point_names(sprint_space))
	for clip in ["fresh/Sprint_Fresh",
			"WZ_Sprint_Diagonal_Fwd_Left",
			"WZ_Sprint_Diagonal_Fwd_Right",
			"WZ_Sprint_Left", "WZ_Sprint_Right"]:
		assert_true(sprint_names.contains(clip),
			"sprint point: " + clip)
	assert_false(sprint_names.contains("Backward"),
		"backward sprint harvested only, unwired")
	var crouch_names := " ".join(_point_names(
		alive.get_node("CrouchLocomotion")))
	assert_true(crouch_names.contains("fresh/Crouch_Fresh"),
		"crouch forward = fresh")
	assert_true(crouch_names.contains("WZ_Crouch_Diagonal_Forward_Left"),
		"crouch diagonal = harvested sample")
	var slide_space: AnimationNodeBlendSpace2D = \
		alive.get_node("SlideLocomotion")
	assert_eq(slide_space.get_blend_point_count(), 9,
		"slide: fresh fwd + centre + 7 harvested directions")
	var slide_names := " ".join(_point_names(slide_space))
	for clip in ["fresh/Slide_Fresh", "WZ_Slide_Left",
			"WZ_Slide_Right", "WZ_Slide_Backward"]:
		assert_true(slide_names.contains(clip), "slide point: " + clip)
	# Additive lean: Add2 + per-bone spine filters only.
	var lean_add: AnimationNodeAdd2 = alive.get_node("LeanAdd")
	assert_true(lean_add.filter_enabled, "LeanAdd filters enabled")
	assert_eq(lean_add.filters.size(), 5,
		"per-bone filters = spine chain only")
	for f in lean_add.filters:
		assert_true(f.contains("spine_") or f.contains("neck_01")
			or f.contains(":Head"), "lean filter bone: " + f)
	var lean_space: AnimationNodeBlendSpace1D = \
		alive.get_node("LeanSpace")
	assert_eq(lean_space.get_blend_point_count(), 3,
		"lean left/neutral/right points")

func test_drive_blend_positions() -> void:
	var anim := _make_anim()
	var move := CharacterAnimation.RemoteState.MOVE
	# Diagonal sprint: blend pos on the sprint ring, branch on.
	await _drive(anim, 60, 5.5, move, Vector2(0.707, 0.707))
	assert_almost_eq(anim.current_sprint_pos().length(), 2.96, 0.05,
		"sprint blend pos at ring radius")
	assert_gt(anim.current_sprint_pos().x, 1.5,
		"sprint blend pos diagonal right")
	# Strafe sprint now uses the sprint ring (WZ_Sprint_Right).
	await _drive(anim, 60, 5.5, move, Vector2(1, 0))
	assert_almost_eq(anim.current_sprint_pos().x, 2.96, 0.05,
		"strafe sprint blend pos = right point")
	# Crouch diagonal drives the 8-way crouch space.
	await _drive(anim, 60, 2.0, CharacterAnimation.RemoteState.CROUCH,
		Vector2(-0.707, 0.707))
	assert_lt(anim.current_crouch_pos().x, -0.1,
		"crouch blend pos left-diagonal")
	assert_gt(anim.current_crouch_pos().y, 0.1,
		"crouch blend pos forward-diagonal")
	# Sideways slide (TPV audit 2026-12-24): travel dir latched
	# left, but the blend pos stays on the fresh FORWARD sample —
	# the mesh yaws to travel and the harvested directional
	# samples sink the pelvis to 0.046 m (fresh: 0.235 m) before
	# the forward sustain morphs it back up.
	await _drive(anim, 40, 6.6, CharacterAnimation.RemoteState.SLIDE,
		Vector2(-1, 0))
	assert_almost_eq(anim.current_slide_dir().x, -1.0, 0.01,
		"slide travel dir latched left")
	var pelvis := anim.skeleton.get_bone_global_pose(
		anim.skeleton.find_bone("pelvis")).origin
	assert_between(pelvis.y, 0.12, 0.55,
		"sideways slide low but not sunk (pelvis %.2f)" % pelvis.y)
	await _drive(anim, 30, 0.0, CharacterAnimation.RemoteState.IDLE)

func test_additive_lean_moves_head_not_feet() -> void:
	var anim := _make_anim()
	var idle := CharacterAnimation.RemoteState.IDLE
	await _drive(anim, 60, 0.0, idle, Vector2(0, 1), 0.0)
	var head_i := anim.skeleton.find_bone("Head")
	var foot_i := anim.skeleton.find_bone("foot_l")
	var head0 := anim.skeleton.get_bone_global_pose(head_i).origin
	var foot0 := anim.skeleton.get_bone_global_pose(foot_i).origin
	await _drive(anim, 90, 0.0, idle, Vector2(0, 1), 1.0)
	assert_almost_eq(anim.current_lean_pos(), 1.0, 0.01,
		"lean blend pos reaches +1")
	var head1 := anim.skeleton.get_bone_global_pose(head_i).origin
	var foot1 := anim.skeleton.get_bone_global_pose(foot_i).origin
	assert_lt(head1.x - head0.x, -0.03,
		"lean right moves head toward character right (-X): %.3f"
		% (head1.x - head0.x))
	assert_lt(absf(foot1.x - foot0.x), 0.02,
		"per-bone filter: foot untouched by lean")
	await _drive(anim, 90, 0.0, idle, Vector2(0, 1), -1.0)
	var head2 := anim.skeleton.get_bone_global_pose(head_i).origin
	assert_gt(head2.x - head0.x, 0.03,
		"lean left moves head +X: %.3f" % (head2.x - head0.x))
