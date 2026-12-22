## Movement BUILD 11 (Stream A) tests — the COD Movement in Godot 4
## feel port: Quake friction/accel, sprint/tac camera tilt, 3 s tac
## stamina + HUD bar. Speed spec is NOT re-tested here for its own
## sake — these tests pin that the FEEL changes never move the caps
## (walk 4.8 / sprint 5.5 / tac 7.0) while proving the new behaviour:
##   - stamina drains over exactly 3 s of tac sprint, refills when
##     not tac sprinting, forces a drop to normal sprint at 0, and
##     locks tac out until the pool refills past half
##   - camera tilt is bounded (2 deg sprint / 3.5 deg tac / 8 deg
##     slide), returns to exactly 0 when the sprint ends, and is
##     zeroed under ADS
##   - speed caps hold in every state, including through a reversal
##     and the air clamp; releasing the stick actually stops the
##     player now (the old move_toward never decelerated at zero
##     input — a sprinter glided at 5.5 m/s forever)
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

var _floor: StaticBody3D

func before_each() -> void:
	# A floor so is_on_floor() is true for the movement tests.
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func after_each() -> void:
	_floor = null

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _make_movement_with_rig() -> PlayerMovement:
	# Same as _make_movement, plus the view rig + camera main.gd
	# builds, so the tilt tests can assert the rig's real roll and
	# not just the _camera_roll number.
	var m := _make_movement()
	var rig := Node3D.new()
	rig.name = "ViewRig"
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	rig.add_child(cam)
	m.add_child(rig)
	# _ready already ran on add_child_autofree with view_rig null,
	# so point the rig at the camera by hand (mirrors _ready).
	m.view_rig = rig
	m._camera = cam
	return m

func _make_combat(movement: PlayerMovement) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.movement = movement
	add_child_autofree(c)
	return c

func _step_movement(m: PlayerMovement, frames: int = 120) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

func _start_tac_sprint(m: PlayerMovement) -> void:
	# The tac input: sprint held + full stick deflection.
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)

func _reach_slide(m: PlayerMovement) -> void:
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5 before the slide")
	m.crouch_pressed = true
	_step_movement(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "setup: slide started")

# --- (a) Tac-sprint stamina: 3 s pool ---

func test_tac_stamina_drains_over_3_seconds() -> void:
	# 1 s of tac sprint costs exactly a third of the pool; 3 s
	# empties it (COD tac_sprint_duration = 3, GameConfig
	# TAC_STAMINA_SECS = 3.0 — not the old 4.0).
	var m := _make_movement()
	await get_tree().physics_frame
	_start_tac_sprint(m)
	_step_movement(m, 60)
	assert_true(m.is_tac_sprinting, "tac sprinting after 1 s")
	assert_almost_eq(m.stamina, 2.0 / 3.0, 0.05, "1 s of tac sprint costs a third of the pool (stamina %.3f)" % m.stamina)
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "…at tac speed 7.0 while the pool lasts")
	# 182 frames, not 180: float accumulation leaves the pool a
	# hair above 0.0 at exactly 180 frames, so the drain finishes
	# on frame 181 — and the pool starts refilling the moment tac
	# stops, so one frame of regen (~0.006) is already back.
	_step_movement(m, 122)
	assert_almost_eq(m.stamina, 0.0, 0.02, "3 s of tac sprint empties the pool")
	assert_false(m.is_tac_sprinting, "tac sprint stops at 0 stamina")
	assert_true(m._stamina_locked_out, "…and locks tac out until the pool refills past half")

func test_tac_stamina_forced_drop_to_sprint_at_zero() -> void:
	# At 0 the player drops to NORMAL sprint (5.5), not to a walk
	# and not to a stop — the forced drop is a gear down, not a stall.
	var m := _make_movement()
	await get_tree().physics_frame
	_start_tac_sprint(m)
	_step_movement(m, 182) # see the drain test: 182, not 180 (float edge + instant regen)
	assert_almost_eq(m.stamina, 0.0, 0.02, "setup: pool empty")
	_step_movement(m, 30)
	assert_false(m.is_tac_sprinting, "still not tac sprinting with sprint held at 0 stamina")
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "…but still sprinting at 5.5, not walking or stopped")

func test_tac_stamina_regens_when_not_tac_sprinting() -> void:
	# Release the sprint input and the pool refills: a third back
	# after 1 s, full after 3 s (regen 3 s, symmetric with the drain).
	var m := _make_movement()
	await get_tree().physics_frame
	_start_tac_sprint(m)
	_step_movement(m, 60)
	assert_almost_eq(m.stamina, 2.0 / 3.0, 0.05, "setup: a third drained")
	m.sprint_held = false
	_step_movement(m, 60)
	assert_almost_eq(m.stamina, 1.0, 0.03, "1 s off tac refills the third — pool full again")
	assert_false(m.is_tac_sprinting, "not tac sprinting with sprint released")

func test_tac_stamina_does_not_drain_without_tac() -> void:
	# The pool drains ONLY while tac sprinting: sprint held at half
	# stick (a walk, not a tac) costs nothing, and neither does a
	# full stick without the sprint input.
	var m := _make_movement()
	await get_tree().physics_frame
	m.sprint_held = true
	m.move_input = Vector2(0.0, 0.5)
	_step_movement(m, 60)
	assert_almost_eq(m.stamina, 1.0, 0.01, "sprint held at half stick: no drain")
	assert_false(m.is_tac_sprinting, "…and not tac sprinting")
	m.sprint_held = false
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 60)
	assert_almost_eq(m.stamina, 1.0, 0.01, "full stick without the sprint input: no drain either")
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "…just sprinting at 5.5")

func test_tac_stamina_lockout_until_half_refill() -> void:
	# Empty the pool, keep holding tac: at 1 s of refill (a third
	# back) tac is still locked out; at 2 s (two thirds back, past
	# the 0.5 release line) tac engages again.
	var m := _make_movement()
	await get_tree().physics_frame
	_start_tac_sprint(m)
	_step_movement(m, 185)
	assert_true(m._stamina_locked_out, "setup: locked out at 0")
	_step_movement(m, 60)
	assert_almost_eq(m.stamina, 1.0 / 3.0, 0.05, "1 s of refill: a third back")
	assert_false(m.is_tac_sprinting, "…still locked out below half")
	_step_movement(m, 60)
	assert_true(m.is_tac_sprinting, "2 s of refill: past half, tac engages again")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "…and back at tac speed 7.0")

func test_knife_out_tac_is_unlimited() -> void:
	# Pre-existing rule, pinned: knife out = unlimited tac sprint,
	# the pool never drains.
	var m := _make_movement()
	await get_tree().physics_frame
	m.knife_out = true
	_start_tac_sprint(m)
	_step_movement(m, 240)
	assert_almost_eq(m.stamina, 1.0, 0.01, "4 s of tac sprint with the knife out costs nothing")
	assert_true(m.is_tac_sprinting, "…and still tac sprinting")

# --- (b) Camera tilt: bounded, returns to zero, ADS zeroes it ---

func test_sprint_tilt_bounds_and_return_to_zero() -> void:
	# Sprint leans the camera 2 deg and no more; releasing the
	# stick eases it back to exactly 0 — the roll never sticks.
	var m := _make_movement_with_rig()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 30)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5")
	assert_almost_eq(m._camera_roll, GameConfig.CAMERA_TILT_SPRINT_DEG, 0.3, "sprint leans the camera 2 deg")
	assert_almost_eq(rad_to_deg(m.view_rig.rotation.z), GameConfig.CAMERA_TILT_SPRINT_DEG, 0.3, "…on the rig itself, not just the number")
	m.move_input = Vector2.ZERO
	_step_movement(m, 30)
	assert_almost_eq(m._camera_roll, 0.0, 0.05, "the roll returns to exactly 0 when the sprint ends")
	assert_almost_eq(rad_to_deg(m.view_rig.rotation.z), 0.0, 0.05, "…on the rig too")

func test_tac_sprint_tilt_is_3_5_degrees() -> void:
	# Tac sprint leans further (3.5 deg) but stays bounded — the
	# tilt is subtle, never a slide roll.
	var m := _make_movement_with_rig()
	await get_tree().physics_frame
	_start_tac_sprint(m)
	_step_movement(m, 30)
	assert_true(m.is_tac_sprinting, "setup: tac sprinting")
	assert_almost_eq(m._camera_roll, GameConfig.CAMERA_TILT_TAC_DEG, 0.3, "tac sprint leans the camera 3.5 deg")
	assert_lt(m._camera_roll, GameConfig.CAMERA_ROLL_SLIDE_DEG, "…well under the 8 deg slide roll")

func test_tilt_zeroed_under_ads() -> void:
	# ADS zeroes the sprint/tac tilt: the tilt must never fight
	# the ADS camera. Sprint first (roll 2 deg), then ADS on — the
	# roll eases back to 0 while still sprinting.
	var m := _make_movement_with_rig()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 30)
	assert_almost_eq(m._camera_roll, GameConfig.CAMERA_TILT_SPRINT_DEG, 0.3, "setup: sprint tilt is on")
	m.ads_active = true
	_step_movement(m, 30)
	assert_almost_eq(m._camera_roll, 0.0, 0.05, "ADS zeroes the sprint tilt")
	# And tac sprint + ADS: no tilt at all, even mid-tac.
	m.ads_active = false
	_start_tac_sprint(m)
	_step_movement(m, 10)
	m.ads_active = true
	_step_movement(m, 30)
	assert_almost_eq(m._camera_roll, 0.0, 0.05, "ADS zeroes the tac tilt too")

func test_slide_roll_unchanged_at_8_degrees() -> void:
	# The tilt work must not touch the slide roll: a slide still
	# rolls the camera 8 deg.
	var m := _make_movement_with_rig()
	await get_tree().physics_frame
	_reach_slide(m)
	_step_movement(m, 10)
	assert_almost_eq(m._camera_roll, GameConfig.CAMERA_ROLL_SLIDE_DEG, 0.3, "a slide still rolls the camera 8 deg")

# --- (c) Speed caps in every state (feel must never move the spec) ---

func test_speed_caps_walk_sprint_tac() -> void:
	# Walk 4.8 at 87% stick, sprint 5.5 at full stick, tac 7.0 with
	# the sprint input — the three spec speeds, under the new accel.
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 0.87)
	_step_movement(m, 60)
	assert_almost_eq(m.speed, GameConfig.WALK_SPEED, 0.3, "walk is 4.8 m/s at 87% stick")
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 60)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "sprint is 5.5 m/s at full stick")
	_start_tac_sprint(m)
	_step_movement(m, 60)
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "tac sprint is 7.0 m/s")
	# And the caps are caps: 5 s at full tac never creeps past 7.0.
	_step_movement(m, 240)
	assert_lte(m.speed, GameConfig.TAC_SPRINT_SPEED + 0.3, "5 s of tac sprint never exceeds 7.0 (speed %.2f)" % m.speed)

func test_speed_caps_crouch_and_prone() -> void:
	# Crouch-walk 2.5, prone crawl 2.0 — the low poses keep their caps.
	var m := _make_movement()
	await get_tree().physics_frame
	m.crouch_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "setup: crouched")
	# Assert at 10 frames, not 70: holding Crouch 0.25 s while
	# crouched drops to prone (by design), so a longer hold would
	# measure the prone crawl (2.0), not the crouch-walk (2.5).
	assert_almost_eq(m.speed, GameConfig.CROUCH_WALK_SPEED, 0.3, "crouch-walk is 2.5 m/s")
	var p := _make_movement()
	p.global_position = Vector3(10.0, 0.0, 10.0)
	await get_tree().physics_frame
	p.drop_shot()
	p.move_input = Vector2(0.0, 1.0)
	_step_movement(p, 120)
	assert_almost_eq(p.speed, GameConfig.PRONE_SPEED, 0.3, "prone crawl is 2.0 m/s")

func test_air_speed_clamped_at_bhop_max() -> void:
	# A dive off a slide throws the player forward at 6.6 + 1.5 =
	# 8.1 m/s in the air — the BHOP_MAX_SPEED clamp (8.0) holds it.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	m.crouch_held = true
	var dived := false
	for i in range(30):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.DIVE:
			dived = true
			break
	assert_true(dived, "setup: holding Crouch mid-slide dives")
	_step_movement(m, 10)
	assert_almost_eq(m.speed, GameConfig.BHOP_MAX_SPEED, 0.15, "air speed clamps at the 8.0 bhop max (speed %.2f)" % m.speed)

func test_speed_cap_holds_through_reversal() -> void:
	# Sprint forward, then yank the stick backwards: the player
	# turns around without ever exceeding the sprint cap — the
	# Quake accel adds along the new wish direction while friction
	# bleeds the old one, it never sums them.
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5")
	m.move_input = Vector2(0.0, -1.0)
	var max_speed := 0.0
	for i in range(30):
		m._physics_process(1.0 / 60.0)
		max_speed = maxf(max_speed, m.speed)
	assert_lte(max_speed, GameConfig.RUN_SPEED + 0.3, "the reversal never exceeds the sprint cap (max %.2f)" % max_speed)
	assert_gt(m.velocity.z, 0.0, "…and the player is actually moving backwards now")

# --- (d) Friction + accel feel ---

func test_release_stick_stops_the_player() -> void:
	# The fixed glide quirk: sprint, release the stick, and friction
	# stops the player — under 0.5 m/s within 1 s, essentially still
	# within 2 s. The old move_toward never decelerated at zero
	# input, so a sprinter glided at 5.5 m/s forever.
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5")
	m.move_input = Vector2.ZERO
	_step_movement(m, 60)
	assert_lt(m.speed, 0.5, "1 s after releasing the stick the player is under 0.5 m/s (speed %.2f)" % m.speed)
	_step_movement(m, 60)
	assert_lt(m.speed, 0.05, "2 s after releasing the stick the player has stopped (speed %.2f)" % m.speed)

func test_accel_reaches_walk_speed_fast() -> void:
	# Responsive, not floaty: from standstill the player is past
	# 4.5 m/s within 0.25 s of pushing the stick.
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 15)
	assert_gt(m.speed, 4.5, "0.25 s after pushing the stick the player is past 4.5 m/s (speed %.2f)" % m.speed)

# --- (f) Omni movement: sprint / tac sprint in ANY direction ---
# BO6 omnimovement, per the BUILD 11 omni task (Patrick, 2026-12-06):
# sprint and tac sprint must work strafing left/right and backwards,
# not just forward. There is NO forward-only gate in this code —
# want_tac keys off stick magnitude (wish_mag > 0.9) and sprint_held
# keys off stick magnitude (past the edge) or Shift, both direction
# blind — and these tests pin that, so a future forward gate cannot
# creep back in. (The COD reference Movement.cs DID gate its sprint
# key on forward input; our port deliberately does not.)

func test_tac_sprint_works_strafing_left() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.sprint_held = true
	m.move_input = Vector2(-1.0, 0.0) # strafe left, full deflection
	_step_movement(m, 60)
	assert_true(m.is_tac_sprinting, "tac sprint engages strafing left")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED * GameConfig.OMNI_STRAFE_MULT, 0.3, "strafe-left tac sprint is 7.0 x 0.95")
	assert_lt(m.velocity.x, -6.0, "…moving left (velocity.x %.2f), not forward" % m.velocity.x)
	assert_almost_eq(m.velocity.z, 0.0, 0.5, "…with no forward drift")
	assert_almost_eq(m.stamina, 2.0 / 3.0, 0.05, "…and the pool drains the same strafing as forward")

func test_tac_sprint_works_backwards() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.sprint_held = true
	m.move_input = Vector2(0.0, -1.0) # pull the stick DOWN = sprint backwards
	_step_movement(m, 60)
	assert_true(m.is_tac_sprinting, "tac sprint engages backwards")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED * GameConfig.OMNI_BACK_MULT, 0.3, "backwards tac sprint is 7.0 x 0.92")
	assert_gt(m.velocity.z, 6.0, "…moving backwards (velocity.z %.2f)" % m.velocity.z)
	assert_almost_eq(m._camera_roll, GameConfig.CAMERA_TILT_TAC_DEG, 0.3, "…and the tac tilt leans the same backwards as forward")

func test_tac_sprint_works_strafing_right() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.sprint_held = true
	m.move_input = Vector2(1.0, 0.0) # strafe right, full deflection
	_step_movement(m, 60)
	assert_true(m.is_tac_sprinting, "tac sprint engages strafing right")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED * GameConfig.OMNI_STRAFE_MULT, 0.3, "strafe-right tac sprint is 7.0 x 0.95")
	assert_gt(m.velocity.x, 6.0, "…moving right (velocity.x %.2f)" % m.velocity.x)

func test_sprint_works_strafing_and_backwards() -> void:
	# Plain sprint (no tac input) is omni too: full stick sideways
	# or backwards is 5.5 m/s in that direction.
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(-1.0, 0.0)
	_step_movement(m, 60)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED * GameConfig.OMNI_STRAFE_MULT, 0.3, "strafe-left sprint is 5.5 x 0.95")
	assert_lt(m.velocity.x, -4.5, "…moving left")
	m.move_input = Vector2(0.0, -1.0)
	_step_movement(m, 60)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED * GameConfig.OMNI_BACK_MULT, 0.3, "backwards sprint is 5.5 x 0.92")
	assert_gt(m.velocity.z, 4.5, "…moving backwards")

# --- (e) HUD: stamina bar + ADS feed ---

func test_stamina_bar_tracks_movement_stamina() -> void:
	# The HUD bar exists and its width follows the pool: full at
	# 1.0, half at 0.5, empty at 0.0.
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	assert_not_null(ui._stamina_bar, "the stamina bar exists on the HUD")
	m.stamina = 1.0
	ui._process(0.016)
	var full_w: float = ui._stamina_bar.size.x
	assert_gt(full_w, 100.0, "the bar is wide at full stamina (%.0f px)" % full_w)
	m.stamina = 0.5
	ui._process(0.016)
	assert_almost_eq(ui._stamina_bar.size.x, full_w * 0.5, 2.0, "the bar is half wide at half stamina")
	m.stamina = 0.0
	ui._process(0.016)
	assert_almost_eq(ui._stamina_bar.size.x, 0.0, 0.5, "the bar is empty at 0 stamina")
	# Red below the lockout line, ice-white above it (no amber/yellow).
	m.stamina = 0.25
	ui._process(0.016)
	assert_almost_eq(ui._stamina_bar.color.r, 0.9, 0.05, "below half the bar reads red")
	m.stamina = 0.75
	ui._process(0.016)
	assert_almost_eq(ui._stamina_bar.color.g, 0.94, 0.05, "above half the bar reads ice-white")

func test_touch_ui_feeds_ads_state_to_movement() -> void:
	# The TouchUI physics feed carries combat.is_ads into
	# movement.ads_active, which is what zeroes the tilt under ADS.
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	c.toggle_ads(true)
	assert_true(c.is_ads, "setup: ADS is on")
	ui._physics_process(1.0 / 60.0)
	assert_true(m.ads_active, "the HUD feed sets ads_active while ADS is on")
	c.toggle_ads(false)
	ui._physics_process(1.0 / 60.0)
	assert_false(m.ads_active, "…and clears it when ADS ends")
