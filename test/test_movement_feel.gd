## Movement-feel pass (2026-12-15): momentum curves, sprint vs tac,
## slide decay/steer/slope, jump arc, gait footsteps, audio shaping.
## Pure-function tests where possible; parent controls (sprint toggle,
## crouch-slide, triple-tap dive, auto-mantle) are covered elsewhere
## and must keep passing unchanged.
extends GutTest

const DT := 1.0 / 60.0
const FWD := Vector3(0, 0, -1)

func _run_core(vel: Vector3, wish: Vector3, target: float, frames: int,
		accel_mult: float, friction: float, grip: float) -> Vector3:
	for i in frames:
		vel = PlayerMovement.cod_core(vel, wish, target, DT, true,
			accel_mult, friction, grip)
	return vel

func test_sprint_bursts_faster_than_tac_ramp() -> void:
	# Distinct feel: sprint is quick off the line to 5.5; tac is a
	# heavy ramp that only wins at the top end (7.0).
	var sprint := _run_core(Vector3.ZERO, FWD, GameConfig.RUN_SPEED, 12,
		GameConfig.MOVE_SPRINT_ACCEL_MULT, GameConfig.FRICTION_SPRINT,
		GameConfig.GRIP_SPRINT)
	var tac := _run_core(Vector3.ZERO, FWD, GameConfig.TAC_SPRINT_SPEED, 12,
		GameConfig.MOVE_TAC_ACCEL_MULT, GameConfig.FRICTION_TAC,
		GameConfig.GRIP_TAC)
	assert_gt(sprint.length() / GameConfig.RUN_SPEED,
		tac.length() / GameConfig.TAC_SPRINT_SPEED,
		"sprint reaches a larger fraction of its top speed early (%.2f vs %.2f)"
		% [sprint.length(), tac.length()])
	var tac_full := _run_core(Vector3.ZERO, FWD, GameConfig.TAC_SPRINT_SPEED, 180,
		GameConfig.MOVE_TAC_ACCEL_MULT, GameConfig.FRICTION_TAC,
		GameConfig.GRIP_TAC)
	assert_between(tac_full.length(), 6.7, 7.01,
		"tac still settles at 7.0 (%.2f)" % tac_full.length())

func test_burst_curve_beats_linear_start() -> void:
	# First frames accelerate harder than the base rate alone.
	var vel := PlayerMovement.cod_core(Vector3.ZERO, FWD, 5.5, DT, true,
		GameConfig.MOVE_SPRINT_ACCEL_MULT, GameConfig.FRICTION_SPRINT,
		GameConfig.GRIP_SPRINT)
	var linear := GameConfig.MOVE_ACCEL * GameConfig.MOVE_SPRINT_ACCEL_MULT * DT * 5.5
	assert_gt(vel.length(), linear * 1.2,
		"burst start %.3f > linear %.3f" % [vel.length(), linear])

func test_pivot_brake_reversal_beats_coast() -> void:
	# Reversing at sprint speed kills forward momentum faster than
	# releasing the stick (pivot plant).
	# Frames for forward momentum (z<0) to die: pivot plant vs coast.
	var coast_frames := 0
	var vel := Vector3(0, 0, -5.5)
	while vel.z < -0.1 and coast_frames < 120:
		vel = PlayerMovement.cod_core(vel, Vector3.ZERO, 0.0, DT, true,
			1.0, GameConfig.FRICTION_SPRINT, GameConfig.GRIP_SPRINT)
		coast_frames += 1
	var pivot_frames := 0
	vel = Vector3(0, 0, -5.5)
	while vel.z < -0.1 and pivot_frames < 120:
		vel = PlayerMovement.cod_core(vel, -FWD, 5.5, DT, true,
			GameConfig.MOVE_SPRINT_ACCEL_MULT, GameConfig.FRICTION_SPRINT,
			GameConfig.GRIP_SPRINT)
		pivot_frames += 1
	assert_lt(pivot_frames, coast_frames,
		"pivot kills forward momentum in %d frames vs coast %d"
		% [pivot_frames, coast_frames])
	assert_between(pivot_frames, 4, 20,
		"pivot reversal is planted, not instant (%d frames)" % pivot_frames)

func test_lateral_grip_tac_wider_arc_than_walk() -> void:
	# 90-degree direction change grounded: walk grips tight (sideways
	# momentum bleeds), tac carries a wide arc.
	var walk := _run_core(Vector3(0, 0, -4.8), Vector3.RIGHT, 4.8, 20,
		1.0, GameConfig.FRICTION_WALK, GameConfig.GRIP_WALK)
	var tac := _run_core(Vector3(0, 0, -7.0), Vector3.RIGHT, 7.0, 20,
		GameConfig.MOVE_TAC_ACCEL_MULT, GameConfig.FRICTION_TAC,
		GameConfig.GRIP_TAC)
	assert_lt(absf(walk.z) / 4.8, absf(tac.z) / 7.0,
		"walk sheds lateral fraction faster (%.2f vs %.2f)" % [walk.z, tac.z])
	# Air: no grip — momentum preserved.
	var air := Vector3(0, 0, -7.0)
	for i in 20:
		air = PlayerMovement.cod_core(air, Vector3.RIGHT, 5.5, DT, false,
			GameConfig.MOVE_AIR_ACCEL_MULT)
	assert_between(air.length(), 6.8, 7.2,
		"air steer preserves total momentum (%.2f)" % air.length())
	assert_gt(air.x, 1.0, "air strafe actually turns velocity (x=%.2f)" % air.x)

func test_slide_speed_decays() -> void:
	assert_almost_eq(PlayerMovement.slide_speed_at(0.0, 7.15), 7.15, 0.01)
	var mid := PlayerMovement.slide_speed_at(GameConfig.SLIDE_SECS * 0.5, 7.15)
	assert_between(mid, 5.2, 6.4, "mid-slide decayed (%.2f)" % mid)
	assert_almost_eq(PlayerMovement.slide_speed_at(GameConfig.SLIDE_SECS, 7.15),
		GameConfig.SLIDE_END_SPEED, 0.01)

func test_gravity_arc_asymmetry() -> void:
	assert_eq(PlayerMovement.gravity_mult_for(5.0), 1.0, "rising: base gravity")
	assert_gt(PlayerMovement.gravity_mult_for(-5.0), 1.0, "falling: snappier")
	assert_lt(PlayerMovement.gravity_mult_for(0.0), 1.0, "apex hang")

func test_stride_gait_table() -> void:
	var S := PlayerMovement.State
	assert_eq(PlayerMovement.stride_for_state(S.SLIDE, 7.0), 0.0, "slide silent")
	assert_eq(PlayerMovement.stride_for_state(S.PRONE, 2.0), 0.0,
		"prone silent (no crawl clip — no fake steps)")
	assert_gt(PlayerMovement.stride_for_state(S.TAC_SPRINT, 7.0),
		PlayerMovement.stride_for_state(S.WALK, 4.8), "tac stride longer")
	assert_gt(PlayerMovement.stride_for_state(S.WALK, 4.8),
		PlayerMovement.stride_for_state(S.CROUCH_WALK, 2.5), "walk > crouch stride")
	# Cadence sanity: tac footfalls 2.4-3.2 /s.
	var cadence := 7.0 / PlayerMovement.stride_for_state(S.TAC_SPRINT, 7.0)
	assert_between(cadence, 2.4, 3.2, "tac cadence %.2f/s" % cadence)

func test_footstep_audio_shaping() -> void:
	assert_gt(TryHardsAudioManager.footstep_pitch("footstep_sprint", "concrete", true),
		TryHardsAudioManager.footstep_pitch("footstep_crouch", "concrete", true),
		"sprint steps brighter than crouch")
	assert_gt(TryHardsAudioManager.footstep_pitch("footstep_walk", "metal", true),
		TryHardsAudioManager.footstep_pitch("footstep_walk", "dirt", true),
		"metal brighter than dirt")
	assert_lt(TryHardsAudioManager.footstep_volume_db("footstep_crouch"),
		TryHardsAudioManager.footstep_volume_db("footstep_sprint"),
		"crouch quieter than sprint")

func test_grip_table_ordering() -> void:
	var S := PlayerMovement.State
	assert_gt(PlayerMovement.grip_for_state(S.WALK, true, false),
		PlayerMovement.grip_for_state(S.SPRINT, true, false))
	assert_gt(PlayerMovement.grip_for_state(S.SPRINT, true, false),
		PlayerMovement.grip_for_state(S.TAC_SPRINT, true, true))
	assert_eq(PlayerMovement.grip_for_state(S.AIR, false, false), 0.0)
