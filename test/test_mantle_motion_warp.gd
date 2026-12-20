## Fresh mantle + motion warp (Patrick 2026-12-20): Mantle_Fresh
## is wired ONLY for the one warp-validated case (1.10 m ledge,
## head-on <= 5 deg). Other heights/angles keep ClimbUp_1m and
## the default scripted climb — no generalising.
extends GutTest

# Offset validated case: face 0.85 m ahead (authored 0.60),
# plant centre 0.10 m lateral of the start root.
const FROM := Vector3.ZERO
const FWD := Vector3(0, 0, -1)
const NORMAL := Vector3(0, 0, 1)
const PLANT := Vector3(0.10, 1.14, -1.03) # 0.18 inset past face z=-0.85
const LANDING := Vector3(0.10, 1.10, -1.55)

func _warp() -> Dictionary:
	return MantleMotionWarp.try_build(FROM, LANDING, FWD, NORMAL, 1.10, PLANT)

func test_validated_case_warps_plant_exactly() -> void:
	var w := _warp()
	assert_false(w.is_empty(), "validated case builds")
	var unwarped := FROM + FWD * MantleMotionWarp.PLANT_ANCHOR_FWD \
			+ Vector3.UP * MantleMotionWarp.PLANT_ANCHOR_H
	gut.p("unwarped plant error %.3f m" % unwarped.distance_to(PLANT))
	assert_almost_eq(unwarped.distance_to(PLANT), 0.269, 0.002,
			"unwarped palms miss by 0.269 m in this offset case")
	gut.p("warped plant error %.4f m" % MantleMotionWarp.plant_world(w).distance_to(PLANT))
	assert_almost_eq(MantleMotionWarp.plant_world(w).distance_to(PLANT), 0.0, 0.0001,
			"warped palms land exactly on the ledge top")
	assert_almost_eq((w["corr_plant"] as Vector3).length(), 0.269, 0.002,
			"plant correction magnitude")
	# Correction holds through the whole plant window.
	for s in [MantleMotionWarp.PLANT_S, 0.47, MantleMotionWarp.RELEASE_S]:
		assert_eq(MantleMotionWarp.correction(w, s), w["corr_plant"],
				"correction constant at s=%.3f (hands fixed in world)" % s)

func test_warp_endpoints_exact() -> void:
	var w := _warp()
	assert_almost_eq(MantleMotionWarp.sample(w, 0.0).distance_to(FROM), 0.0, 0.0001,
			"sample(0) = start root")
	assert_almost_eq(MantleMotionWarp.sample(w, 1.0).distance_to(LANDING), 0.0, 0.0001,
			"sample(1) = landing point")
	# Mid-vault root is over the edge and near ledge height.
	var mid := MantleMotionWarp.sample(w, MantleMotionWarp.RELEASE_S)
	gut.p("vault root %s" % str(mid))
	assert_between(mid.y, 0.75, 0.95, "root risen most of the ledge by vault")
	assert_lt(mid.z, -0.85, "root past the face plane by vault")

func test_non_validated_cases_rejected() -> void:
	assert_true(MantleMotionWarp.try_build(FROM, LANDING, FWD, NORMAL,
			1.30, PLANT).is_empty(), "1.30 m ledge: no warp")
	assert_true(MantleMotionWarp.try_build(FROM, LANDING, FWD, NORMAL,
			2.00, PLANT).is_empty(), "container height: no warp")
	assert_true(MantleMotionWarp.try_build(FROM, LANDING, FWD,
			Vector3(0.5, 0, 0.866), 1.10, PLANT).is_empty(),
			"30 deg approach: no warp")
	assert_true(MantleMotionWarp.try_build(FROM, LANDING, FWD, NORMAL,
			1.10, Vector3(0, 1.14, -1.60)).is_empty(),
			"plant correction > 0.35 m: no warp")
	assert_false(MantleMotionWarp.try_build(FROM, LANDING, FWD,
			Vector3(0.05, 0, 0.9987), 1.11, PLANT).is_empty(),
			"within tolerance (2.9 deg, 1.11 m): warp")

func test_fresh_mantle_clip_and_wiring() -> void:
	var lib: AnimationLibrary = load(
			"res://assets/characters/fresh_jump_library_ual.res") as AnimationLibrary
	assert_true(lib.has_animation("Mantle_Fresh"), "Mantle_Fresh in fresh library")
	var clip := lib.get_animation("Mantle_Fresh")
	gut.p("Mantle_Fresh len %.3f s tracks %d" % [clip.length, clip.get_track_count()])
	assert_between(clip.length, 0.63, 0.70, "f1-f20 @ 30 fps")
	assert_gt(clip.get_track_count(), 30, "full-body tracks")
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	if rig_scene == null: # fresh worktree: no import cache yet
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		assert_eq(doc.append_from_file(
				"res://assets/characters/character-ual-standard.glb", state), OK)
		rig_scene = PackedScene.new()
		assert_eq(rig_scene.pack(doc.generate_scene(state)), OK)
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.res") as AnimationLibrary
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	assert_true(anim._has_fresh_mantle, "FreshMantleShot wired")
	assert_true(anim.anim_player.has_animation("fresh/Mantle_Fresh"))
	anim.play_mantle(false, true)
	assert_eq(anim._last_mantle_clip, "fresh", "warped case = fresh clip")
	anim.play_mantle(true, false)
	assert_eq(anim._last_mantle_clip, "climbup", "tall/unwarped = ClimbUp_1m")
	anim.play_mantle(false, false)
	assert_eq(anim._last_mantle_clip, "climbup", "low unwarped = ClimbUp_1m")
