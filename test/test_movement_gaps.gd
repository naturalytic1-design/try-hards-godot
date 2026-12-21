## Movement-gap tests — Phase 1 audit for gaps #8, #9, #4.
## Proves the four named behaviours headless against the CURRENT state
## machine. Tests for genuinely-missing transitions are written first
## and marked pending() (GUT: written, not run, suite stays green) so
## Phase 2 flips them to live assertions instead of faking a pass.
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

func _make_combat(movement: PlayerMovement) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.movement = movement
	add_child_autofree(c)
	return c

func _step_movement(m: PlayerMovement, frames: int = 120) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

func _capsule_height(m: PlayerMovement) -> float:
	var shape: CollisionShape3D = m.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null or not (shape.shape is CapsuleShape3D):
		return -1.0
	return (shape.shape as CapsuleShape3D).height

## A ledge in front of the player (who faces -Z): a pillar whose front
## face is at z = -0.6 (inside MANTLE_REACH 0.9) plus a thin overhang
## slab whose top is flush with the pillar top and reaches 0.3 m toward
## the player. The overhang matters: _try_mantle's downward ray fires at
## the face's z, which is the top face's front edge on a plain box — the
## slab puts solid top under that ray. Without it the ray can miss on
## the edge and the mantle test would be flaky, not wrong.
## `depth` is how far the ledge extends north (deep ledges let a jump
## land on top instead of overshooting the far edge).
func _add_ledge(height: float, depth: float = 2.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var pillar := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(4.0, height, depth)
	pillar.shape = pbox
	pillar.position = Vector3(0.0, height / 2.0, -0.6 - depth / 2.0)
	body.add_child(pillar)
	var slab := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(4.0, 0.08, depth + 0.3)
	slab.shape = sbox
	slab.position = Vector3(0.0, height - 0.04, -0.3 - (depth + 0.3) / 2.0)
	body.add_child(slab)
	add_child_autofree(body)
	return body

## Sprint until the player is at full sprint speed, then tap Crouch:
## the real slide entry. Leaves the player sliding.
func _reach_slide(m: PlayerMovement) -> void:
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5 before the slide")
	m.crouch_pressed = true
	_step_movement(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "setup: slide started")
	assert_gt(m.speed, 6.0, "setup: slide starts above sprint speed")

## Slide, then let the 1.2 s slide timer expire: the real CROUCH entry.
func _reach_crouch(m: PlayerMovement) -> void:
	_reach_slide(m)
	var landed := false
	for i in range(150):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.CROUCH:
			landed = true
			break
	assert_true(landed, "setup: slide ended in CROUCH")

# --- (a) Prone ---

func test_prone_drop_shot_lowers_eye_height_and_profile() -> void:
	var m := _make_movement()
	await get_tree().physics_frame # settle on the floor
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "drop-shot drops straight to prone")
	_step_movement(m, 30)
	assert_almost_eq(m._eye_height, GameConfig.PRONE_VIEW_HEIGHT, 0.05, "prone eye height eases to 0.5 m")
	assert_almost_eq(_capsule_height(m), 0.68, 0.05, "prone capsule shrinks to 0.68 m — a low profile, not a crouch")

func test_prone_moves_at_prone_speed() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.drop_shot()
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.PRONE_SPEED, 0.3, "prone crawls at 2.0 m/s")

func test_prone_entry_from_crouch_via_drop_shot() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_crouch(m)
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "drop-shot from CROUCH lands in PRONE")
	_step_movement(m, 30)
	assert_almost_eq(m._eye_height, GameConfig.PRONE_VIEW_HEIGHT, 0.05, "prone eye height from crouch too")

func test_prone_entry_from_dive_landing() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	# Hold Crouch 0.25 s mid-slide = dive.
	m.crouch_held = true
	_step_movement(m, 20)
	assert_eq(m.current_pose, PlayerMovement.Pose.DIVE, "holding Crouch mid-slide dives")
	# Release Crouch before landing, or the landing becomes a G-slide.
	m.crouch_held = false
	var landed := false
	for i in range(120):
		m._physics_process(1.0 / 60.0)
		if m.is_on_floor():
			landed = true
			break
	assert_true(landed, "the dive lands")
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "a dive landing ends prone")

func test_dive_capsule_shrinks_to_prone_height_and_restores() -> void:
	# Dive is AIR + _diving: eye height already dropped to prone,
	# but the movement capsule stayed 1.8 m through the dive
	# (triage-close-bs8). It must shrink to the prone height only
	# while diving and restore on exit.
	var m := _make_movement()
	await get_tree().physics_frame
	m.global_position.y = 6.0
	assert_almost_eq(_capsule_height(m), 1.8, 0.01, "stand capsule 1.8 m")
	# Plain AIR (jump) is not a dive: capsule stays stand height.
	assert_true(m.request_state(PlayerMovement.State.AIR))
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "AIR, not diving")
	assert_almost_eq(_capsule_height(m), 1.8, 0.01,
		"non-diving AIR keeps the 1.8 m capsule")
	# Diving: capsule eases to prone height, bottom anchored at the
	# body origin (shape y = height/2), so shrinking never pushes
	# the body up or into the floor.
	m.current_pose = PlayerMovement.Pose.DIVE
	_step_movement(m, 20)
	assert_eq(m.current_pose, PlayerMovement.Pose.DIVE, "still diving")
	assert_false(m.is_on_floor(), "still airborne while diving")
	assert_almost_eq(_capsule_height(m), 0.68,
		0.05, "dive capsule shrinks to prone height 0.68 m")
	var shape: CollisionShape3D = m.get_node("CollisionShape3D")
	assert_almost_eq(shape.position.y, _capsule_height(m) / 2.0, 0.01,
		"capsule bottom stays at body origin while shrinking")
	# Exit dive (stand): capsule restores to stand height. (The
	# real dive exit lands prone, which keeps 0.68 — see
	# test_prone_entry_from_dive_landing + prone capsule test.)
	m.current_pose = PlayerMovement.Pose.STAND
	_step_movement(m, 30)
	assert_almost_eq(_capsule_height(m), 1.8, 0.05,
		"capsule restores to 1.8 m after dive exit")

func test_drop_shot_fires_while_shooting() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	await get_tree().physics_frame
	assert_eq(c.ammo_in_mag, 30, "AK starts with a full 30-round mag")
	# Firing + Crouch held: the shot still fires AND the player drops.
	m.crouch_held = true
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 29, "the drop-shot still fires exactly one round")
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "firing + Crouch drops to prone")
	# A second shot still fires from prone — the drop does not jam the gun.
	c._fire_timer = 0.0
	c.try_fire(true)
	assert_eq(c.ammo_in_mag, 28, "a second shot fires from prone")
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "still prone after the second shot")

# --- (b) Mantle / climb ---

func test_mantle_onto_ledge_in_range() -> void:
	var m := _make_movement()
	_add_ledge(1.3)
	await get_tree().physics_frame # register the ledge before the raycast
	_step_movement(m, 2)
	# The mantle is a SCRIPTED climb, not a teleport: _try_mantle starts
	# it (pose MANTLE), the body interpolates up and over, and the player
	# stands on the ledge when the climb completes (~0.65 s for a 1.3 m
	# med ledge). Mid-climb the player is still rising, not on top.
	assert_true(m._try_mantle(), "the mantle starts on a 1.3 m ledge in range")
	assert_eq(m.current_pose, PlayerMovement.Pose.MANTLE, "the climb is a real pose that persists across frames")
	assert_lt(m.global_position.y, 0.5, "one frame in, the player is still at the base — no teleport")
	var done := false
	for i in range(90):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.STAND:
			done = true
			break
	assert_true(done, "the mantle completes and the player stands")
	assert_almost_eq(m.global_position.y, 1.3, 0.15, "mantle climbs onto the 1.3 m ledge top")
	assert_almost_eq(m.velocity.length(), 0.0, 0.01, "the mantle zeroes velocity on arrival")
	_step_movement(m, 30)
	assert_almost_eq(m.global_position.y, 1.3, 0.2, "the player stays on the ledge, does not fall through")

func test_mantle_refuses_ledge_above_max() -> void:
	var m := _make_movement()
	_add_ledge(1.5)
	await get_tree().physics_frame
	_step_movement(m, 2)
	var before: Vector3 = m.global_position
	m._try_mantle()
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "a 1.5 m ledge does not mantle")
	assert_almost_eq(m.global_position.y, before.y, 0.05, "a 1.5 m ledge leaves the player on the ground")
	_step_movement(m, 30)
	assert_almost_eq(m.global_position.y, before.y, 0.1, "still on the ground after settling")

func test_mantle_refuses_wall_above_jump() -> void:
	var m := _make_movement()
	_add_ledge(2.0)
	await get_tree().physics_frame
	_step_movement(m, 2)
	var before: Vector3 = m.global_position
	m._try_mantle()
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "a 2.0 m wall does not mantle")
	assert_almost_eq(m.global_position.y, before.y, 0.05, "a 2.0 m wall leaves the player on the ground")

func test_mantle_integration_jump_onto_ledge() -> void:
	# Walk into the 1.3 m ledge holding jump + forward: the player
	# either jumps over the top (1.3 m < jump height 1.8 m) or lands at
	# the base and mantles in the 0.35 s post-landing window — either
	# way they end up on top. Poll every frame and release input the
	# moment they are up, so they do not walk off the far edge. (The
	# direct _try_mantle test proves the mantle function itself; this
	# one proves the ledge is climbable end to end.)
	var m := _make_movement()
	_add_ledge(1.3, 5.4)
	m.global_position = Vector3(0.0, 0.0, 1.5)
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	m.jump_held = true
	var on_top := false
	for i in range(240):
		m._physics_process(1.0 / 60.0)
		# High AND grounded: y > 1.0 alone also fires mid-jump over open
		# floor (the apex is 1.8), which would release input while the
		# player is still flying and strand them short of the ledge.
		if m.global_position.y > 1.0 and m.is_on_floor():
			on_top = true
			break
	assert_true(on_top, "the player gets on top of the 1.3 m ledge while holding jump + forward")
	m.move_input = Vector2.ZERO
	m.jump_held = false
	_step_movement(m, 30)
	assert_gt(m.global_position.y, 1.0, "the player stays on top of the ledge, got y = %.2f" % m.global_position.y)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "standing on the ledge, not stuck in a pose")


func test_mantle_integration_too_high_wall_blocks() -> void:
	var m := _make_movement()
	_add_ledge(2.0, 5.4)
	m.global_position = Vector3(0.0, 0.0, 1.5)
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	m.jump_held = true
	var max_y := 0.0
	for i in range(240):
		m._physics_process(1.0 / 60.0)
		max_y = maxf(max_y, m.global_position.y)
	m.move_input = Vector2.ZERO
	m.jump_held = false
	_step_movement(m, 30)
	assert_lt(m.global_position.y, 0.5, "a 2.0 m wall is above jump height — the player stays on the ground, got y = %.2f" % m.global_position.y)
	assert_lt(max_y, 1.9, "the player never gets near the 2.0 m top (max y %.2f — jump apex is 1.8)" % max_y)


# --- (c) Slide-cancel ---

## Hold Jump until the hop actually fires: the jump block can be eaten
## on the jump frame itself (is_on_floor() true after move_and_slide —
## floor snap 0.5 — so the landing branch runs and zeroes
## _vertical_speed; seen in the harness). Holding Jump is the designed
## input anyway (hold Jump = auto re-jump on landing), so wait for the
## rise instead of assuming the first frame fires.
func _jump_until_airborne(m: PlayerMovement, max_frames: int = 90) -> bool:
	m.jump_held = true
	for i in range(max_frames):
		m._physics_process(1.0 / 60.0)
		if m.global_position.y > 0.3:
			return true
	return false

func test_slide_cancel_jump_keeps_momentum() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	# Jump mid-slide cancels the slide AND stands the player up: the
	# jump block calls _end_slide() (-> CROUCH) and then _stand_up()
	# (the second if re-reads the pose it just set). Implicit, but the
	# outcome is the BO6 one — a standing bunny hop, not a crouch hop.
	assert_true(_jump_until_airborne(m), "the slide-cancel hop fires")
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "the cancel stands the player up")
	assert_gt(m.global_position.y, 0.3, "the cancel is a bunny hop — the player is airborne")
	assert_gt(m.speed, 5.0, "the hop keeps slide momentum (speed %.2f, sprint is 5.5)" % m.speed)
	m.jump_held = false

func test_slide_cancel_landing_keeps_sprint_speed() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	assert_true(_jump_until_airborne(m), "the slide-cancel hop fires")
	m.jump_held = false
	# Step until the hop lands; the landing clamp caps horizontal
	# velocity at sprint speed. (m.speed is one frame stale after the
	# clamp — the velocity itself is what the clamp touches — so assert
	# on the velocity, not on m.speed.)
	var landed := false
	var land_vel := 0.0
	for i in range(120):
		m._physics_process(1.0 / 60.0)
		if m.is_on_floor():
			landed = true
			land_vel = Vector2(m.velocity.x, m.velocity.z).length()
			break
	assert_true(landed, "the slide-cancel hop lands")
	assert_almost_eq(land_vel, GameConfig.RUN_SPEED, 0.3, "landing clamps horizontal velocity to sprint 5.5")
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "the player lands standing, not crouched")
	# …and stays at sprint speed: the cancel put the player back on
	# their feet, so there is no crouch-walk decay.
	_step_movement(m, 30)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "30 frames later the player is still sprinting at 5.5")

func test_slide_end_timer_stands_player_up() -> void:
	# The slide timer expiring used to leave the player stuck crouched
	# (crouch-walk 2.5 m/s, no way out except jumping) — the Phase 1 gap.
	# Now releasing Crouch stands the player up: the slide ends in
	# CROUCH for one frame, then the low-pose block stands them up.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_crouch(m)
	_step_movement(m, 5)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "after a slide ends on its timer the player stands back up instead of staying crouched")
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 60)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "60 frames of sprinting after a slide end leaves the player standing")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "…and sprinting at tac speed (sprint_held is the tac input), not crouch-walking at 2.5")

func test_slide_cancel_into_ads() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	await get_tree().physics_frame
	_reach_slide(m)
	# ADS press mid-slide CANCELS the slide (omnimovement core
	# rule); ADS itself stays engaged through the cancel.
	c.toggle_ads(true)
	assert_true(c.is_ads, "ADS engages while sliding")
	_step_movement(m, 10)
	assert_ne(m.current_pose, PlayerMovement.Pose.SLIDE, "ADS press cancels the slide")
	assert_true(c.is_ads, "ADS survives the slide-cancel")
	# Jump-cancel out of the slide: ADS survives the cancel.
	assert_true(_jump_until_airborne(m), "the cancel hop fires")
	assert_gt(m.global_position.y, 0.3, "the cancel hops")
	assert_true(c.is_ads, "ADS is still engaged after the slide-cancel")
	m.jump_held = false

func test_gap_stand_to_crouch_on_hold() -> void:
	# Phase 2: live. Hold Crouch only briefly (10 frames) — holding it
	# a full 0.25 s while crouched drops to prone (see the next test),
	# so a long hold here would end PRONE, not CROUCH.
	var m := _make_movement()
	await get_tree().physics_frame
	m.crouch_held = true
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "holding CROUCH at low speed crouches")
	assert_almost_eq(m._eye_height, GameConfig.CROUCH_VIEW_HEIGHT, 0.1, "crouched eye height is 1.2 m")

func test_gap_crouch_to_prone_on_hold() -> void:
	# Phase 2: live.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_crouch(m)
	m.crouch_held = true
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "holding CROUCH while crouched drops to prone")

func test_gap_slide_cancel_to_sprint() -> void:
	# Phase 2: live. sprint_held is the TAC-sprint input in this
	# codebase (full stick alone is sprint 5.5), so the cancel lands in
	# a tac sprint at 7.0 — back on feet at sprint speed or better.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "sprinting mid-slide cancels back to standing")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "and the player is back at sprint speed (tac 7.0 while sprint is held)")

func test_gap_stand_up_after_slide_ends() -> void:
	# Phase 2: live. sprint_held is the tac input, so the speed after
	# standing up is tac 7.0, not plain sprint 5.5.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_crouch(m)
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "sprinting after a slide end stands the player up")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "and the player is back at sprint speed (tac 7.0 while sprint is held)")

func test_gap_prone_stand_up_on_sprint() -> void:
	# Phase 2: live. sprint_held is the tac input, so the speed after
	# standing up is tac 7.0, not plain sprint 5.5.
	var m := _make_movement()
	await get_tree().physics_frame
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "setup: prone")
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "sprinting from prone stands the player up")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "and the player is back at sprint speed (tac 7.0 while sprint is held)")

func test_gap_mantle_low_ledge() -> void:
	# Phase 2: live. The mantle is a scripted climb now, not a
	# teleport: _try_mantle starts it (pose MANTLE), the climb runs
	# ~0.5 s for a 1.0 m low ledge, then the player stands on top.
	var m := _make_movement()
	_add_ledge(1.0)
	await get_tree().physics_frame
	_step_movement(m, 2)
	assert_true(m._try_mantle(), "the mantle starts on a 1.0 m ledge")
	assert_eq(m.current_pose, PlayerMovement.Pose.MANTLE, "the climb is a real pose, not a teleport")
	var done := false
	for i in range(90):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.STAND:
			done = true
			break
	assert_true(done, "the mantle completes")
	assert_almost_eq(m.global_position.y, 1.0, 0.15, "mantle works on a 1.0 m ledge (inside the documented 0.7–1.4 m window)")

func test_gap_mantle_on_first_jump_press() -> void:
	# Phase 2: live. The first jump press at a ledge mantles instead of
	# jumping: no jump impulse fires (velocity.y stays ~0), the MANTLE
	# pose starts at once, and the scripted climb puts the player on
	# top — the old test asserted a teleport (y > 1.0 after one frame);
	# the climb takes ~0.65 s for a 1.3 m med ledge.
	var m := _make_movement()
	_add_ledge(1.3)
	await get_tree().physics_frame
	_step_movement(m, 2)
	m.jump_held = true
	m._physics_process(1.0 / 60.0)
	assert_eq(m.current_pose, PlayerMovement.Pose.MANTLE, "the first jump press at a ledge starts the mantle, not a jump")
	assert_lt(absf(m.velocity.y), 0.5, "a mantle fires no jump impulse (velocity.y %.2f)" % m.velocity.y)
	var done := false
	for i in range(90):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.STAND:
			done = true
			break
	assert_true(done, "the mantle completes")
	assert_almost_eq(m.global_position.y, 1.3, 0.15, "the player ends up on the 1.3 m ledge top")
	m.jump_held = false

func test_gap_prone_ads_recoil_mult() -> void:
	# Phase 2: live. Movement only EXPOSES the multiplier; applying it
	# to spread/recoil lives in player_combat.gd / viewmodel.gd (lead).
	var m := _make_movement()
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "setup: prone")
	var mult: Variant = m.get("prone_ads_recoil_mult")
	assert_not_null(mult, "the prone ADS recoil multiplier exists on the movement")
	assert_lt(float(mult), 1.0, "prone ADS recoil is reduced, not full (mult %.2f)" % float(mult))
