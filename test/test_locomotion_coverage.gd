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
	# Step-match native (TPV audit 2026-12-24): beyond the hull the
	# rate divisor is the CONTACT native (ankle stance velocity),
	# not the stride average — stride-rate skated 22 cm/step at
	# walk 4.8. Inside the hull it matches blended_native_2d.
	assert_almost_eq(BlendEngine.step_match_native_2d(Vector2(0, 4.8)), 3.00, 0.01, "forward step-match = run contact native")
	assert_almost_eq(BlendEngine.step_match_native_2d(Vector2(0, -4.8)), 2.53, 0.01, "back step-match = run-back contact native")
	assert_almost_eq(BlendEngine.step_match_native_2d(Vector2(0, 0.87)), 0.87, 0.01, "inside hull step-match = blend magnitude")
	assert_almost_eq(4.8 / BlendEngine.step_match_native_2d(Vector2(0, 4.8)), 1.60, 0.01, "walk rate plants foot, not 1.91 blur")

func test_turn_in_place_is_procedural() -> void:
	# Patrick 2026-12-20: discrete bs_turn OneShots retired (root
	# rotated under a fixed-length clip). Residual + threshold +
	# root correction + spine comp + shuffle instead.
	var anim := _make_anim()
	var life: AnimationNodeStateMachine = anim.anim_tree.tree_root as AnimationNodeStateMachine
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	assert_false(alive.has_node("TurnLeftShot"), "no discrete turn OneShot in tree")
	assert_false(alive.has_node("TurnRightShot"), "no discrete turn OneShot in tree")

func test_turn_in_place_steps_only_when_still_and_past_threshold() -> void:
	var anim := _make_anim()
	# Slow yaw while still: residual builds, feet planted, no step.
	for i in range(30):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false, Vector2(0, 1), 0.0, 0.0, 0, 0.5)
		await get_tree().physics_frame
	assert_gt(anim.turn_residual(), 0.1, "residual accumulates on slow idle yaw")
	assert_false(anim.turn_stepping(), "below threshold the feet stay planted")
	# Keep yawing past the threshold: stepping + root correction.
	for i in range(60):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false, Vector2(0, 1), 0.0, 0.0, 0, 2.0)
		await get_tree().physics_frame
	assert_true(anim.turn_stepping() or absf(anim.turn_residual()) < BlendEngine.TURN_THRESHOLD_RAD,
		"past threshold the root corrects (stepping or caught up)")
	# Yaw stops: residual settles home.
	for i in range(90):
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false, Vector2(0, 1), 0.0, 0.0, 0, 0.0)
		await get_tree().physics_frame
	assert_almost_eq(anim.turn_residual(), 0.0, 0.05, "residual settles after yaw stops")
	assert_false(anim.turn_stepping(), "stepping ends at home")
	# Moving fast: locomotion covers turning, no residual build-up.
	for i in range(30):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE, false, Vector2(0, 1), 0.0, 0.0, 0, 2.0)
		await get_tree().physics_frame
	assert_almost_eq(anim.turn_residual(), 0.0, 0.05, "no turn residual while moving")
	assert_false(anim.turn_stepping(), "no stepping while moving")

func test_step_rate_plants_feet_at_game_speeds() -> void:
	var anim := _make_anim()
	for i in range(50):
		anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
		await get_tree().physics_frame
	# clip stance speed = contact native 3.00 x rate ~= body 4.8
	# (TPV audit 2026-12-24; stride native 2.51 over-sped the clip)
	assert_almost_eq(BlendEngine.RUN_CONTACT_NATIVE * anim.current_step_rate(), 4.8, 0.4, "stance foot planted at walk speed")
