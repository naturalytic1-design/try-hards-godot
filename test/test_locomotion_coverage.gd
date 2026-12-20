extends GutTest

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Locomotion coverage audit (Patrick 2026-12-15, Animation Shopee
## locomotion-set article): blend points at measured clip natives,
## step-match rates plant feet at game speeds, banked run-back and
## turn-in-place clips wired. Measured natives:
## tools/locomotion_coverage_probe.gd; matrix docs/locomotion-coverage.md.

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, extra, null)
	return anim

func test_native_caps_at_direction_top() -> void:
	# Beyond the hull native caps at the clip's measured native, so
	# rate = speed/native rises instead of feet sliding at rate 1.
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, 4.8)), 2.51, 0.01, "forward native caps at bs_rifle_run 2.51")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, -4.8)), 2.17, 0.01, "back native caps at bs_run_back 2.17")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(3.0, 0)), 2.75, 0.01, "strafe native caps at mirrored fast-strafe native")
	assert_almost_eq(BlendEngine.blended_native_2d(Vector2(0, 0.87)), 0.87, 0.01, "inside hull native = blend magnitude")

func test_turn_clips_wired() -> void:
	var anim := _make_anim()
	assert_true(anim.has_turn_clips(), "bs_turn_left/right45 OneShots built")

func test_turn_in_place_fires_only_when_still_and_yawing() -> void:
	var anim := _make_anim()
	# Fast yaw while still: fires (cooldown starts).
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false, Vector2(0, 1), 0.0, 0.0, 0, 2.0)
	assert_gt(float(anim.get("_turn_cooldown")), 0.0, "turn clip fired on fast idle yaw")
	# Moving fast: locomotion covers turning, no fire after cooldown reset.
	anim.set("_turn_cooldown", 0.0)
	anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE, false, Vector2(0, 1), 0.0, 0.0, 0, 2.0)
	assert_eq(float(anim.get("_turn_cooldown")), 0.0, "no turn clip while moving")
	# Slow yaw: no fire.
	anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false, Vector2(0, 1), 0.0, 0.0, 0, 0.3)
	assert_eq(float(anim.get("_turn_cooldown")), 0.0, "no turn clip on slow yaw")

func test_step_rate_plants_feet_at_game_speeds() -> void:
	var anim := _make_anim()
	for i in range(50):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	# clip ground speed = native 2.51 x rate ~= body 4.8 (no slide)
	assert_almost_eq(2.51 * anim.current_step_rate(), 4.8, 0.4, "stance foot planted at walk speed")
