## Movement Phase 2 tests — the transitions Phase 1 proved missing, now
## live, plus the exit paths and speed checks the gap tests do not cover.
## The 8 Phase 1 gap tests were flipped to live assertions in
## test_movement_gaps.gd; this file covers what they do not:
##   - every new state exits cleanly (no stuck states)
##   - speeds per state (prone crawl slower than crouch-walk)
##   - the full low-pose tour in one run (stand -> crouch -> prone ->
##     stand -> slide -> slide-cancel -> stand)
##   - the drop-shot guard (no-op from SLIDE) and the prone recoil value
## Run headless:
##   godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://test \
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

func _step_movement(m: PlayerMovement, frames: int = 120) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

func _reach_slide(m: PlayerMovement) -> void:
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5 before the slide")
	m.crouch_pressed = true
	_step_movement(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "setup: slide started")

func _reach_crouch(m: PlayerMovement) -> void:
	_reach_slide(m)
	var landed := false
	for i in range(150):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.CROUCH:
			landed = true
			break
	assert_true(landed, "setup: slide ended in CROUCH")

## Same ledge builder as test_movement_gaps.gd: pillar front face at
## z = -0.6 (inside MANTLE_REACH 0.9) plus an overhang slab so the
## downward ray finds solid top at the face's z.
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

func _climb_until_standing(m: PlayerMovement, max_frames: int = 90) -> bool:
	for i in range(max_frames):
		m._physics_process(1.0 / 60.0)
		if m.current_pose == PlayerMovement.Pose.STAND:
			return true
	return false

# --- (a) Prone exits ---

func test_prone_exits_on_crouch_tap_after_drop_shot() -> void:
	# Drop-shot prone is STICKY (release does not stand you up), but a
	# fresh Crouch tap exits to CROUCH, and releasing Crouch then stands
	# the player up. No stuck states.
	var m := _make_movement()
	await get_tree().physics_frame
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "setup: prone via drop-shot")
	m.crouch_held = false
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "releasing Crouch does NOT stand up a drop-shot prone (sticky)")
	# A fresh Crouch tap exits prone to CROUCH — but only for one frame
	# when Crouch is not held (the CROUCH branch stands the player up
	# on release), so assert after exactly one frame.
	m.crouch_pressed = true
	m._physics_process(1.0 / 60.0)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "a fresh Crouch tap exits prone to crouch")
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "releasing Crouch from crouch stands the player up")
	_step_movement(m, 30)
	assert_almost_eq(m._eye_height, GameConfig.STAND_VIEW_HEIGHT, 0.05, "eye height is back to 1.7 m standing")

func test_hold_entered_prone_exits_on_release() -> void:
	# Prone entered by HOLDING Crouch (crouch -> prone) exits on release:
	# PRONE -> CROUCH on release, then CROUCH -> STAND the next frames.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_crouch(m)
	m.crouch_held = true
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "setup: prone by holding Crouch")
	# Release exits to CROUCH for exactly one frame (the CROUCH branch
	# stands the player up on release), so assert after one frame.
	m.crouch_held = false
	m._physics_process(1.0 / 60.0)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "releasing Crouch exits hold-entered prone to crouch")
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "…and then to standing")

func test_crouch_release_stands_up() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	m.crouch_held = true
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "setup: crouched")
	m.crouch_held = false
	_step_movement(m, 5)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "releasing Crouch stands the player up")

func test_prone_crawl_slower_than_crouch_walk() -> void:
	# Speeds per state: prone 2.0 < crouch-walk 2.5 < walk 4.8.
	# Two fresh players: the crouch-walk one starts at speed 0 (a
	# sprinting player never bleeds off speed with zero stick input —
	# pre-existing quirk, the decel step scales with target speed — so
	# reusing the sprinter would never get under the 5.0 crouch gate).
	var m := _make_movement()
	await get_tree().physics_frame
	m.drop_shot()
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	var prone_speed: float = m.speed
	assert_almost_eq(prone_speed, GameConfig.PRONE_SPEED, 0.3, "prone crawls at 2.0 m/s")
	var c := _make_movement()
	c.global_position = Vector3(10.0, 0.0, 10.0) # clear of m: two capsules at one origin fling each other apart
	await get_tree().physics_frame
	# Hold Crouch + move together for 10 frames: crouched, not yet prone
	# (the 0.25 s hold is 15 frames), and the speed converges to 2.5 by
	# ~frame 5 (0.58 m/s per frame toward 2.5).
	c.crouch_held = true
	c.move_input = Vector2(0.0, 1.0)
	_step_movement(c, 10)
	assert_eq(c.current_pose, PlayerMovement.Pose.CROUCH, "setup: crouched")
	assert_almost_eq(c.speed, GameConfig.CROUCH_WALK_SPEED, 0.3, "crouch-walk is 2.5 m/s")
	assert_lt(prone_speed, c.speed, "prone crawl (%.2f) is slower than crouch-walk (%.2f)" % [prone_speed, c.speed])

func test_prone_ads_recoil_mult_value() -> void:
	var m := _make_movement()
	assert_almost_eq(m.prone_ads_recoil_mult, GameConfig.PRONE_ADS_RECOIL_MULT, 0.001, "the exposed multiplier matches the config const")
	assert_almost_eq(m.prone_ads_recoil_mult, 0.6, 0.001, "prone ADS recoil is 0.6x — the steadiest pose")

# --- (b) Mantle completion ---

func test_mantle_completes_within_duration() -> void:
	# The climb takes ~0.5 s on a low ledge and the MANTLE pose is
	# visible mid-climb (it persists across frames — a teleport would
	# never show MANTLE at all).
	var m := _make_movement()
	_add_ledge(1.0)
	await get_tree().physics_frame
	_step_movement(m, 2)
	assert_true(m._try_mantle(), "the mantle starts")
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.MANTLE, "10 frames in, still climbing (MANTLE persists)")
	assert_gt(m.global_position.y, 0.0, "…and already rising off the ground")
	assert_true(_climb_until_standing(m, 60), "the mantle completes well within 60 frames")
	assert_almost_eq(m.global_position.y, 1.0, 0.15, "on the 1.0 m ledge top")
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "standing, not stuck in a pose")

func test_mantle_no_stuck_state_after_completion() -> void:
	# After a mantle the player can move, jump and crouch normally —
	# the climb leaves no stale timers or poses behind.
	var m := _make_movement()
	_add_ledge(1.3)
	await get_tree().physics_frame
	_step_movement(m, 2)
	assert_true(m._try_mantle(), "setup: mantle starts")
	assert_true(_climb_until_standing(m), "setup: mantle completes")
	# Right after the mantle the player is standing still on the ledge
	# (the climb zeroes velocity), so crouching works at once — no
	# stale pose or timer left behind.
	m.crouch_held = true
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "…and can still crouch afterwards")
	m.crouch_held = false
	_step_movement(m, 5)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "…and stand back up")
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 60)
	assert_gt(m.speed, 4.0, "…and walk away from the ledge at speed %.2f" % m.speed)

func test_mantle_refuses_when_no_ledge() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_movement(m, 2)
	assert_false(m._try_mantle(), "no ledge ahead: no mantle starts")
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "still standing on open ground")

# --- (c) Slide-cancel ---

func test_slide_cancel_to_sprint_keeps_momentum() -> void:
	# The cancel never drops the player below sprint speed: the slide
	# starts at 6.6, the cancel stands them up, and tac sprint (sprint
	# held) carries them at 7.0 — no crouch-walk dip in between.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	var slide_speed: float = m.speed
	assert_gt(slide_speed, 6.0, "setup: sliding above sprint speed")
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	var min_speed := 99.0
	for i in range(30):
		m._physics_process(1.0 / 60.0)
		min_speed = minf(min_speed, m.speed)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "the cancel stands the player up")
	assert_gt(min_speed, GameConfig.RUN_SPEED - 0.3, "speed never dipped below sprint during the cancel (min %.2f)" % min_speed)
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "…and settles at tac sprint while sprint is held")

func test_slide_cancel_requires_sprint_input() -> void:
	# Without sprint input the slide runs its full 1.2 s and ends in
	# CROUCH (then the player stands up on release) — the cancel is an
	# input, not automatic.
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "30 frames in with no sprint input, still sliding")

# --- (d) Drop-shot ---

func test_drop_shot_from_slide_is_noop() -> void:
	# Documented guard: drop_shot() only fires from STAND/CROUCH.
	# Firing + Crouch mid-slide does not yank the player to prone —
	# the slide continues (the slide -> crouch -> drop-shot path exists
	# via the slide end).
	var m := _make_movement()
	await get_tree().physics_frame
	_reach_slide(m)
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "drop-shot from SLIDE is a no-op — the slide continues")
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "still sliding 10 frames later")

func test_drop_shot_from_crouch_keeps_velocity_damped() -> void:
	# The drop kills most of the forward speed (velocity x 0.3) — the
	# stop-and-drop, not a slide into prone.
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 60)
	var before: float = m.speed
	m.drop_shot()
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "setup: prone via drop-shot")
	# m.speed is one frame stale after a direct drop_shot() call (it is
	# recomputed in _physics_process), so assert on the velocity itself.
	var after: float = Vector2(m.velocity.x, m.velocity.z).length()
	assert_lt(after, before * 0.5, "the drop damps speed (%.2f -> %.2f)" % [before, after])

# --- No-stuck-states tour ---

func test_low_pose_tour_no_stuck_states() -> void:
	# The whole low-pose graph in one run: stand -> crouch (hold) ->
	# prone (hold longer) -> stand (sprint) -> slide -> slide-cancel
	# (sprint) -> stand. Every transition lands, nothing sticks.
	var m := _make_movement()
	await get_tree().physics_frame
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "tour: starts standing")
	m.crouch_held = true
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.CROUCH, "tour: hold Crouch -> crouch")
	_step_movement(m, 20)
	assert_eq(m.current_pose, PlayerMovement.Pose.PRONE, "tour: keep holding -> prone")
	m.crouch_held = false
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "tour: sprint from prone -> stand")
	m.sprint_held = false
	_step_movement(m, 90)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "tour: sprinting at 5.5")
	m.crouch_pressed = true
	_step_movement(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "tour: Crouch tap at speed -> slide")
	m.sprint_held = true
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "tour: sprint mid-slide -> cancel to stand")
	_step_movement(m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND, "tour: still standing 30 frames later — no stuck pose")
