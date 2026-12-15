## ENGINE-SPEC Step 1 tests: §1 InputFrame seam + §2 movement state
## machine, verified per §10 (measured numbers printed as [STEP1]).
## The sim is driven PURELY by injected InputFrames here — no touch
## events, no Input singleton, no legacy field pokes (except where
## the adapter itself is the thing under test).
## Run: godot --headless --path . -s addons/gut/gut_cmdln.gd \
##   -gdir=res://test -gtest=res://test/test_input_state_machine.gd -gexit
extends GutTest

const DT := 1.0 / 60.0
var _floor: StaticBody3D
var _tick := 0

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)
	_tick = 0

func after_each() -> void:
	_floor = null
	for child in get_children():
		if child is Grenade:
			child.free()

func _make_movement(with_rig: bool = false) -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	if with_rig:
		var rig := Node3D.new()
		rig.name = "ViewRig"
		var cam := Camera3D.new()
		cam.name = "Camera3D"
		rig.add_child(cam)
		m.add_child(rig)
		m.view_rig = rig
		m._camera = cam
	add_child_autofree(m)
	return m

func _make_combat(m: PlayerMovement) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	return c

func _frame(move: Vector2 = Vector2.ZERO, buttons: int = 0,
		pressed: int = 0, look: Vector2 = Vector2.ZERO,
		released: int = 0) -> InputFrame:
	_tick += 1
	return InputFrame.new(_tick, move, look, buttons, pressed, released)

## One sim tick from one injected frame (movement, then combat —
## the tree order the game runs: parent body before combat child).
func _step(m: PlayerMovement, frame: InputFrame, c: PlayerCombat = null) -> void:
	m.enqueue_input(frame)
	m._physics_process(DT)
	if c != null:
		c._physics_process(DT)

func _step_n(m: PlayerMovement, n: int, move: Vector2 = Vector2.ZERO,
		buttons: int = 0, c: PlayerCombat = null) -> void:
	for i in range(n):
		_step(m, _frame(move, buttons), c)

func _settle(m: PlayerMovement) -> void:
	# Land + clear the landing re-jump holdoff before measuring.
	_step_n(m, 40)

# --- InputFrame struct ---

func test_input_frame_fields_edges_and_wire_roundtrip() -> void:
	var f := InputFrame.new(42, Vector2(0.5, 1.0), Vector2(0.1, -0.2),
		InputFrame.Btn.JUMP | InputFrame.Btn.FIRE,
		InputFrame.Btn.FIRE, InputFrame.Btn.ADS)
	assert_eq(f.tick, 42)
	assert_true(f.is_held(InputFrame.Btn.JUMP))
	assert_false(f.is_held(InputFrame.Btn.CROUCH))
	assert_true(f.was_pressed(InputFrame.Btn.FIRE))
	assert_true(f.was_released(InputFrame.Btn.ADS))
	var back := InputFrame.from_dict(f.to_dict())
	assert_eq(back.tick, 42)
	assert_eq(back.move, f.move)
	assert_eq(back.look_delta, f.look_delta)
	assert_eq(back.buttons, f.buttons)
	assert_eq(back.pressed, f.pressed)
	assert_eq(back.released, f.released)
	var held := f.held_only(43)
	assert_eq(held.buttons, f.buttons, "held reuse keeps buttons")
	assert_eq(held.pressed, 0, "held reuse clears edges")
	assert_eq(held.look_delta, Vector2.ZERO, "held reuse clears look")

func test_input_queue_ring_cap_drops_oldest() -> void:
	var m := _make_movement()
	for i in range(PlayerMovement.INPUT_QUEUE_CAP + 10):
		m.enqueue_input(InputFrame.new(i))
	assert_eq(m.queued_input_count(), PlayerMovement.INPUT_QUEUE_CAP)
	assert_eq(m.dropped_input_frames, 10)

# --- Sim driven purely by injected frames ---

func test_sim_driven_purely_by_injected_frames() -> void:
	var m := _make_movement(true)
	var c := _make_combat(m)
	await get_tree().physics_frame
	_settle(m)
	assert_eq(m.state, PlayerMovement.State.IDLE, "settles to IDLE")
	# Move: full stick forward = sprint, no touch/Input involved.
	_step_n(m, 120, Vector2(0.0, 1.0))
	print("[STEP1] injected-frame sprint speed=%.3f state=%s pos_z=%.2f" % [
		m.speed, m.state_name(), m.global_position.z])
	assert_eq(m.state, PlayerMovement.State.SPRINT)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, GameConfig.RUN_SPEED * 0.05)
	assert_lt(m.global_position.z, -5.0, "body actually travelled forward")
	# Look: frame look_delta rotates the rig (yaw -= x, pitch -= y).
	var yaw0: float = m.view_rig.rotation.y
	_step(m, _frame(Vector2.ZERO, 0, 0, Vector2(0.25, 0.1)))
	assert_almost_eq(m.view_rig.rotation.y, yaw0 - 0.25, 0.001, "look yaw from frame")
	assert_almost_eq(m.view_rig.rotation.x, -0.1, 0.001, "look pitch from frame")
	# Buttons: FIRE held+edge fires through combat's frame consumer.
	_settle(m)
	var ammo0: int = c.ammo_in_mag
	_step(m, _frame(Vector2.ZERO, InputFrame.Btn.FIRE,
		InputFrame.Btn.FIRE), c)
	assert_eq(c.ammo_in_mag, ammo0 - 1, "FIRE button in frame fired one round")
	# JUMP button leaves the ground.
	_step(m, _frame(Vector2.ZERO, InputFrame.Btn.JUMP,
		InputFrame.Btn.JUMP), c)
	assert_eq(m.state, PlayerMovement.State.AIR, "jump enters AIR")
	assert_gt(m.velocity.y, 3.0, "jump vertical speed %.2f" % m.velocity.y)

func test_edges_fire_once_not_while_held() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_settle(m)
	_step_n(m, 120, Vector2(0.0, 1.0)) # sprint 5.5
	# One crouch-tap edge starts exactly one slide; holding the
	# button (no new edge) must not restart it after it ends.
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.CROUCH,
		InputFrame.Btn.CROUCH))
	assert_eq(m.state, PlayerMovement.State.SLIDE, "tap at sprint speed slides")
	_step_n(m, 90, Vector2(0.0, 1.0), InputFrame.Btn.SLIDE)
	assert_ne(m.state, PlayerMovement.State.SLIDE,
		"held crouch without a fresh edge does not re-slide")

# --- §10 state speeds (game's kept table, within 5%) ---

func test_state_speeds_within_5_percent() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_settle(m)
	_step_n(m, 30)
	print("[STEP1] IDLE speed=%.3f" % m.speed)
	assert_eq(m.state, PlayerMovement.State.IDLE)
	assert_almost_eq(m.speed, 0.0, 0.05)
	# WALK: 87% stick = 4.8 (the Warzone walk point).
	_step_n(m, 120, Vector2(0.0, 0.87))
	print("[STEP1] WALK speed=%.3f target=4.800" % m.speed)
	assert_eq(m.state, PlayerMovement.State.WALK)
	assert_almost_eq(m.speed, GameConfig.WALK_SPEED, GameConfig.WALK_SPEED * 0.05)
	# SPRINT: full stick = 5.5.
	_step_n(m, 120, Vector2(0.0, 1.0))
	print("[STEP1] SPRINT speed=%.3f target=5.500" % m.speed)
	assert_eq(m.state, PlayerMovement.State.SPRINT)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, GameConfig.RUN_SPEED * 0.05)
	# TAC_SPRINT: sprint button + full stick = 7.0.
	_step_n(m, 90, Vector2(0.0, 1.0), InputFrame.Btn.SPRINT)
	print("[STEP1] TAC_SPRINT speed=%.3f target=7.000" % m.speed)
	assert_eq(m.state, PlayerMovement.State.TAC_SPRINT)
	assert_true(m.is_tac_sprinting)
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED,
		GameConfig.TAC_SPRINT_SPEED * 0.05)
	# CROUCH_WALK: hold crouch at low speed, then push stick = 2.5.
	# Measured inside the hold window: holding Crouch 0.25 s total
	# drops to prone (existing design), so crouch-walk is the
	# ~0.25 s between crouch entry and prone entry.
	_step_n(m, 60) # stop
	_step_n(m, 5, Vector2.ZERO, InputFrame.Btn.CROUCH)
	assert_eq(m.state, PlayerMovement.State.CROUCH_IDLE)
	_step_n(m, 10, Vector2(0.0, 1.0), InputFrame.Btn.CROUCH)
	print("[STEP1] CROUCH_WALK speed=%.3f target=2.500" % m.speed)
	assert_eq(m.state, PlayerMovement.State.CROUCH_WALK)
	assert_almost_eq(m.speed, GameConfig.CROUCH_WALK_SPEED,
		GameConfig.CROUCH_WALK_SPEED * 0.05)
	# PRONE: keep holding crouch 0.25 s more, crawl = 2.0.
	_step_n(m, 30, Vector2.ZERO, InputFrame.Btn.CROUCH)
	assert_eq(m.state, PlayerMovement.State.PRONE)
	_step_n(m, 90, Vector2(0.0, 1.0), InputFrame.Btn.CROUCH)
	print("[STEP1] PRONE speed=%.3f target=2.000" % m.speed)
	assert_almost_eq(m.speed, GameConfig.PRONE_SPEED, GameConfig.PRONE_SPEED * 0.05)

func test_ads_move_multiplier_applies() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	await get_tree().physics_frame
	_settle(m)
	_step_n(m, 120, Vector2(0.0, 1.0))
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.2, "setup sprint")
	# ADS button in frame -> combat confirms -> signal -> movement.
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.ADS,
		InputFrame.Btn.ADS), c)
	assert_true(c.is_ads, "combat ADS from frame button")
	assert_true(m.ads_active, "ads_changed signal reached movement")
	_step_n(m, 120, Vector2(0.0, 1.0), InputFrame.Btn.ADS, c)
	var want: float = GameConfig.RUN_SPEED * GameConfig.ADS_MOVE_MULT
	print("[STEP1] ADS sprint speed=%.3f target=%.3f (5.5 x 0.55)" % [m.speed, want])
	assert_almost_eq(m.speed, want, want * 0.05)
	# Release ADS: speed returns.
	_step(m, _frame(Vector2(0.0, 1.0), 0, 0, Vector2.ZERO,
		InputFrame.Btn.ADS), c)
	assert_false(c.is_ads)
	assert_false(m.ads_active)
	_step_n(m, 120, Vector2(0.0, 1.0), 0, c)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, GameConfig.RUN_SPEED * 0.05)

# --- Slide measured (§10; kept 1.2 s hold-speed, deviation noted) ---

func test_slide_measured_entry_duration_capsule() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_settle(m)
	# Below entry threshold: walk 4.8 + tap = no slide.
	_step_n(m, 120, Vector2(0.0, 0.87))
	_step(m, _frame(Vector2(0.0, 0.87), InputFrame.Btn.SLIDE,
		InputFrame.Btn.SLIDE))
	assert_ne(m.state, PlayerMovement.State.SLIDE,
		"no slide below %.1f m/s entry threshold" % GameConfig.SLIDE_MIN_SPEED)
	# Sprint + tap = slide at 7.15 entry speed.
	_step_n(m, 120, Vector2(0.0, 1.0))
	assert_gt(m.speed, GameConfig.SLIDE_MIN_SPEED, "setup above threshold")
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.SLIDE,
		InputFrame.Btn.SLIDE))
	assert_eq(m.state, PlayerMovement.State.SLIDE)
	var entry_speed: float = m.speed
	# Measure duration + speed at spec's 0.8 s decay point + capsule.
	var ticks := 0
	var speed_at_08 := -1.0
	var capsule_mid := -1.0
	while m.state == PlayerMovement.State.SLIDE and ticks < 180:
		_step(m, _frame(Vector2(0.0, 1.0)))
		ticks += 1
		if ticks == 48:
			speed_at_08 = m.speed
			var shape := m.get_node("CollisionShape3D") as CollisionShape3D
			capsule_mid = (shape.shape as CapsuleShape3D).height
	var duration: float = float(ticks + 1) * DT
	print("[STEP1] slide entry=%.3f m/s duration=%.3f s speed@0.8s=%.3f capsule=%.3f m (spec decay-to-0@0.8s NOT adopted; kept 1.2 s hold-speed)" % [
		entry_speed, duration, speed_at_08, capsule_mid])
	assert_almost_eq(entry_speed, 7.15, 0.4, "slide entry boost speed")
	assert_almost_eq(duration, GameConfig.SLIDE_SECS, 0.1, "slide duration")
	assert_gt(speed_at_08, 5.0, "hold-speed slide still fast at 0.8 s (deviation)")
	assert_almost_eq(capsule_mid, GameConfig.SLIDE_CAPSULE_HEIGHT, 0.05,
		"slide capsule shrinks to 0.9 m")

func test_slide_cancel_jump_keeps_momentum_into_air() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_settle(m)
	_step_n(m, 120, Vector2(0.0, 1.0))
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.SLIDE,
		InputFrame.Btn.SLIDE))
	assert_eq(m.state, PlayerMovement.State.SLIDE)
	_step_n(m, 10, Vector2(0.0, 1.0))
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.JUMP,
		InputFrame.Btn.JUMP))
	assert_eq(m.state, PlayerMovement.State.AIR, "slide-cancel jump -> AIR")
	assert_gt(m.speed, 5.0, "momentum kept (%.2f)" % m.speed)

# --- Mantle measured ---

func _add_ledge(height: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, height, 2.0)
	shape.shape = box
	shape.position = Vector3(0.0, height / 2.0, -1.6)
	body.add_child(shape)
	add_child_autofree(body)

func test_mantle_completes_measured() -> void:
	var m := _make_movement()
	_add_ledge(1.0) # low ledge: 0.5 s climb (spec table 0.45, kept tuning)
	await get_tree().physics_frame
	_settle(m)
	var ticks := 0
	var saw_mantle := false
	for i in range(120):
		_step(m, _frame(Vector2.ZERO, InputFrame.Btn.JUMP,
			InputFrame.Btn.JUMP if i == 0 else 0))
		if m.state == PlayerMovement.State.MANTLE:
			saw_mantle = true
			ticks += 1
		elif saw_mantle:
			break
	print("[STEP1] mantle low ledge climb=%.3f s end_y=%.2f state=%s" % [
		float(ticks) * DT, m.global_position.y, m.state_name()])
	assert_true(saw_mantle, "mantle state entered")
	assert_almost_eq(float(ticks) * DT, GameConfig.MANTLE_CLIMB_SECS, 0.08)
	assert_almost_eq(m.global_position.y, 1.0, 0.15, "ends standing on the ledge")

# --- Coyote + landing dip/slow (§2 new behaviours) ---

func _make_edge_floor() -> void:
	# Replace the big floor with one ending at z = -2.
	_floor.queue_free()
	await get_tree().physics_frame
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 10.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 3.0) # z from -2 to 8
	_floor.add_child(shape)
	add_child_autofree(_floor)

func test_coyote_jump_inside_window() -> void:
	await _make_edge_floor()
	var m := _make_movement()
	await get_tree().physics_frame
	_settle(m)
	var airborne := 0
	var jumped := false
	for i in range(240):
		var buttons := 0
		if airborne >= 3: # ~0.05 s after leaving the edge (< 0.08)
			buttons = InputFrame.Btn.JUMP
		_step(m, _frame(Vector2(0.0, 1.0), buttons,
			InputFrame.Btn.JUMP if airborne == 3 else 0))
		if not m.is_on_floor():
			airborne += 1
		if m.velocity.y > 3.0:
			jumped = true
			break
	print("[STEP1] coyote jump at airborne_tick=%d vy=%.2f" % [airborne, m.velocity.y])
	assert_true(jumped, "jump fired inside the 0.08 s coyote window")

func test_coyote_jump_outside_window_rejected() -> void:
	await _make_edge_floor()
	var m := _make_movement()
	await get_tree().physics_frame
	_settle(m)
	var airborne := 0
	for i in range(240):
		var buttons := InputFrame.Btn.JUMP if airborne >= 12 else 0
		_step(m, _frame(Vector2(0.0, 1.0), buttons,
			InputFrame.Btn.JUMP if airborne == 12 else 0))
		if not m.is_on_floor():
			airborne += 1
		if airborne > 20:
			break
	print("[STEP1] late jump rejected vy=%.2f state=%s" % [m.velocity.y, m.state_name()])
	assert_lt(m.velocity.y, 0.0, "no jump 0.2 s after the edge")
	assert_eq(m.state, PlayerMovement.State.AIR)

func _drop_test(height: float, vx: float) -> Dictionary:
	var m := _make_movement(true)
	await get_tree().physics_frame
	# Distinct x per drop so sequential bodies never overlap.
	m.global_position = Vector3(height * 10.0, 0.0, 0.0)
	_settle(m)
	m.global_position = Vector3(height * 10.0, height, 0.0)
	m.velocity = Vector3(vx, 0.0, 0.0)
	var max_dip := 0.0
	var landed := false
	var land_speed := 0.0
	for i in range(240):
		_step(m, _frame())
		max_dip = maxf(max_dip, m.landing_dip)
		if m.is_on_floor() and i > 2:
			landed = true
			land_speed = m.speed
			# keep stepping to catch the dip peak after touchdown
			for j in range(15):
				_step(m, _frame())
				max_dip = maxf(max_dip, m.landing_dip)
			break
	return {"m": m, "max_dip": max_dip, "landed": landed, "land_speed": land_speed}

func test_landing_dip_thresholds_and_slow() -> void:
	# Small drop: fall ~4.2 m/s < 6 -> no dip.
	var small: Dictionary = await _drop_test(0.55, 0.0)
	print("[STEP1] drop 0.55m fall=%.2f dip=%.3f" % [
		(small["m"] as PlayerMovement).last_landing_fall_speed, small["max_dip"]])
	assert_true(small["landed"])
	assert_almost_eq(float(small["max_dip"]), 0.0, 0.001, "no dip below 6 m/s")
	# Medium drop: fall ~7.6 m/s -> dip 0.08, no walk clamp.
	var med: Dictionary = await _drop_test(1.0, 5.4)
	var mm := med["m"] as PlayerMovement
	print("[STEP1] drop 1.0m fall=%.2f dip=%.3f speed=%.2f" % [
		mm.last_landing_fall_speed, med["max_dip"], mm.speed])
	assert_gt(mm.last_landing_fall_speed, GameConfig.LANDING_DIP_MIN_FALL)
	assert_almost_eq(float(med["max_dip"]), GameConfig.LANDING_SOFT_DIP_DEPTH, 0.015,
		"soft-tier dip peaks at 0.05 m")
	assert_eq(mm.landing_tier, 1, "medium drop is the soft tier")
	# Big drop: fall ~13.2 m/s > 12 -> dip + clamp to walk speed.
	var big: Dictionary = await _drop_test(3.0, 7.0)
	var bm := big["m"] as PlayerMovement
	print("[STEP1] drop 3.0m fall=%.2f dip=%.3f land_speed=%.2f" % [
		bm.last_landing_fall_speed, big["max_dip"], big["land_speed"]])
	assert_gt(bm.last_landing_fall_speed, GameConfig.LANDING_SLOW_FALL)
	assert_almost_eq(float(big["max_dip"]), GameConfig.LANDING_HARD_DIP_DEPTH, 0.02, "hard-tier dip peaks at 0.14 m")
	assert_eq(bm.landing_tier, 2, "big drop is the hard tier")
	assert_almost_eq(float(big["land_speed"]), GameConfig.WALK_SPEED, 0.3,
		"hard landing clamps to walk speed")

# --- Transition table ---

func test_transition_table_rejects_illegal() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	var S := PlayerMovement.State
	# Legal cluster moves.
	assert_true(m.request_state(S.WALK))
	assert_true(m.request_state(S.SPRINT))
	assert_true(m.request_state(S.TAC_SPRINT))
	assert_true(m.request_state(S.SLIDE))
	# Illegal from SLIDE.
	assert_false(m.request_state(S.MANTLE), "SLIDE->MANTLE rejected")
	assert_false(m.request_state(S.LADDER), "SLIDE->LADDER rejected")
	assert_false(m.request_state(S.PRONE), "SLIDE->PRONE rejected")
	assert_eq(m.state, S.SLIDE, "rejected requests change nothing")
	assert_true(m.request_state(S.AIR))
	assert_false(m.request_state(S.MANTLE), "AIR->MANTLE rejected (grounded only)")
	assert_true(m.request_state(S.PRONE))
	assert_false(m.request_state(S.TAC_SPRINT), "PRONE->TAC rejected (stand first)")
	assert_false(m.request_state(S.SLIDE), "PRONE->SLIDE rejected")
	assert_true(m.request_state(S.CROUCH_IDLE))
	assert_true(m.request_state(S.LADDER))
	assert_false(m.request_state(S.SLIDE), "LADDER->SLIDE rejected")
	assert_false(m.request_state(S.PRONE), "LADDER->PRONE rejected")
	assert_true(m.request_state(S.IDLE))
	# DOWNED narrow exits.
	assert_true(m.enter_downed())
	assert_false(m.request_state(S.SPRINT), "DOWNED->SPRINT rejected")
	assert_false(m.request_state(S.SLIDE), "DOWNED->SLIDE rejected")
	assert_false(m.request_state(S.LADDER), "DOWNED->LADDER rejected")
	assert_true(m.revive(), "DOWNED->IDLE revive legal")
	assert_true(m.enter_downed())
	assert_true(m.request_state(S.DEAD), "DOWNED->DEAD bleed-out legal")
	# DEAD only respawns.
	assert_false(m.request_state(S.SLIDE), "DEAD->SLIDE rejected")
	assert_false(m.request_state(S.WALK), "DEAD->WALK rejected")
	assert_false(m.request_state(S.DOWNED), "DEAD->DOWNED rejected")
	assert_true(m.request_state(S.IDLE), "DEAD->IDLE respawn legal")
	# Table covers all 13 states.
	assert_eq(PlayerMovement.TRANSITIONS.size(), 13)

func test_state_changed_signal_fires() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	var seen: Array = []
	m.state_changed.connect(func(a: int, b: int) -> void: seen.append([a, b]))
	m.request_state(PlayerMovement.State.WALK)
	m.request_state(PlayerMovement.State.WALK) # no-op, no signal
	m.request_state(PlayerMovement.State.SPRINT)
	assert_eq(seen.size(), 2)
	assert_eq(seen[0], [PlayerMovement.State.IDLE, PlayerMovement.State.WALK])

# --- DOWNED / DEAD via combat signals ---

func test_downed_crawl_no_fire_revive() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	await get_tree().physics_frame
	_settle(m)
	assert_true(m.enter_downed())
	assert_false(c.can_fire(), "downed cannot fire")
	_step_n(m, 90, Vector2(0.0, 1.0),
		InputFrame.Btn.SPRINT | InputFrame.Btn.JUMP, c)
	print("[STEP1] DOWNED crawl speed=%.3f state=%s" % [m.speed, m.state_name()])
	assert_eq(m.state, PlayerMovement.State.DOWNED, "sprint/jump cannot exit downed")
	assert_almost_eq(m.speed, GameConfig.DOWNED_CRAWL_SPEED,
		GameConfig.DOWNED_CRAWL_SPEED * 0.1)
	assert_true(m.revive())
	assert_eq(m.state, PlayerMovement.State.IDLE)

func test_death_and_respawn_via_combat_signals() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	c.respawn_delay_secs = 0.0
	await get_tree().physics_frame
	_settle(m)
	_step_n(m, 60, Vector2(0.0, 1.0))
	assert_eq(m.state, PlayerMovement.State.SPRINT)
	c.apply_damage(500.0, false)
	assert_true(c.is_dead)
	assert_eq(m.state, PlayerMovement.State.DEAD,
		"died signal drove movement to DEAD")
	var pos: Vector3 = m.global_position
	_step_n(m, 30, Vector2(0.0, 1.0), InputFrame.Btn.JUMP, c)
	assert_almost_eq(m.global_position.z, pos.z, 0.05,
		"dead body ignores move input")
	c._process(0.1) # respawn timer fires -> respawned signal
	assert_false(c.is_dead)
	assert_eq(m.state, PlayerMovement.State.IDLE,
		"respawned signal drove movement back to IDLE")

# --- Ladder ---

func _make_ladder_scene() -> PlayerMovement:
	# Block: south face z=-2.32, top y=2.0 (like the neon cover).
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 2.0, 3.36)
	shape.shape = box
	shape.position = Vector3(0.0, 1.0, -4.0)
	body.add_child(shape)
	add_child_autofree(body)
	var ladder := LadderVolume.create(
		Vector3(0.0, 1.1, -1.95), Vector3(1.0, 2.2, 0.8), Vector3(0.0, 0.0, -1.0))
	add_child_autofree(ladder)
	var m := _make_movement()
	m.global_position = Vector3(0.0, 0.0, -1.6)
	return m

func test_ladder_grab_climb_top_exit() -> void:
	var m := _make_ladder_scene()
	await get_tree().physics_frame
	_settle(m)
	m.global_position = Vector3(0.0, 0.0, -1.6)
	var saw_ladder := false
	var climb_vy := 0.0
	var ticks := 0
	for i in range(240):
		_step(m, _frame(Vector2(0.0, 1.0)))
		ticks += 1
		if m.state == PlayerMovement.State.LADDER:
			saw_ladder = true
			climb_vy = maxf(climb_vy, m.velocity.y)
		if saw_ladder and m.is_on_floor() and m.global_position.y > 1.8:
			break
	print("[STEP1] ladder climb_vy=%.2f end_y=%.2f state=%s ticks=%d" % [
		climb_vy, m.global_position.y, m.state_name(), ticks])
	assert_true(saw_ladder, "pushing toward the ladder grabs it")
	assert_almost_eq(climb_vy, GameConfig.LADDER_CLIMB_SPEED, 0.3,
		"climb speed 3.0 m/s")
	assert_almost_eq(m.global_position.y, 2.0, 0.2, "top exit lands on the block")
	assert_ne(m.state, PlayerMovement.State.LADDER, "exited the ladder at the top")

func test_ladder_jump_detach_and_crouch_drop() -> void:
	var m := _make_ladder_scene()
	await get_tree().physics_frame
	_settle(m)
	m.global_position = Vector3(0.0, 0.0, -1.6)
	for i in range(30):
		_step(m, _frame(Vector2(0.0, 1.0)))
		if m.state == PlayerMovement.State.LADDER and m.global_position.y > 0.5:
			break
	assert_eq(m.state, PlayerMovement.State.LADDER, "setup: climbing")
	_step(m, _frame(Vector2.ZERO, InputFrame.Btn.JUMP,
		InputFrame.Btn.JUMP))
	assert_eq(m.state, PlayerMovement.State.AIR, "jump detaches from ladder")
	assert_gt(m.velocity.y, 2.0, "jump-off vertical speed")
	assert_gt(m.velocity.z, 0.5, "jump-off pushes away from the wall")

# --- TouchUI producer -> frame -> sim ---

func test_touch_ui_produces_frames_sim_consumes() -> void:
	var m := _make_movement(true)
	var c := _make_combat(m)
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	await get_tree().physics_frame
	# Settle through the producer path.
	for i in range(40):
		ui._physics_process(DT)
		m._physics_process(DT)
		c._physics_process(DT)
	# Full stick up past the tac edge.
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	var centre := Vector2(vp.x * 0.25, vp.y * 0.7) # inside joystick area
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = centre
	ui._on_aim_gui_input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = centre + Vector2(0.0, -500.0)
	ui._on_aim_gui_input(drag)
	ui._physics_process(DT)
	assert_eq(m.queued_input_count(), 1, "producer enqueued exactly one frame")
	var queued: InputFrame = m._input_queue[0]
	print("[STEP1] touch frame tick=%d move=%s buttons=%d" % [
		queued.tick, str(queued.move), queued.buttons])
	assert_gt(queued.tick, 0)
	assert_gt(queued.move.y, 1.0, "stick past edge in frame move")
	assert_true(queued.is_held(InputFrame.Btn.SPRINT),
		"tac request is the SPRINT button bit")
	m._physics_process(DT)
	c._physics_process(DT)
	for i in range(90):
		ui._physics_process(DT)
		m._physics_process(DT)
		c._physics_process(DT)
	assert_eq(m.state, PlayerMovement.State.TAC_SPRINT)
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.35)
	# Look drag accumulates into the next frame, sim applies it.
	var rel := InputEventScreenTouch.new()
	rel.index = 0
	rel.pressed = false
	rel.position = centre
	ui._on_aim_gui_input(rel) # thumb up: stick zeroes
	var yaw0: float = m.view_rig.rotation.y
	ui._apply_aim_delta(Vector2(100.0, 0.0))
	ui._physics_process(DT)
	var look_frame: InputFrame = m._input_queue[0]
	assert_gt(look_frame.look_delta.x, 0.2, "look delta carried in frame (100px touch)")
	m._physics_process(DT)
	assert_lt(m.view_rig.rotation.y, yaw0 - 0.05,
		"sim applied frame look to the rig (yaw %.3f -> %.3f)" % [
			yaw0, m.view_rig.rotation.y])
	# Fire button state -> frame -> combat.
	var ammo0: int = c.ammo_in_mag
	ui._fire_held = true # press edge derived from the held-mask diff
	ui._physics_process(DT)
	m._physics_process(DT)
	c._physics_process(DT)
	ui._fire_held = false
	assert_eq(c.ammo_in_mag, ammo0 - 1, "touch FIRE fired via frame")
	# ADS button -> frame -> combat -> signal -> movement.
	ui._set_ads(true)
	ui._physics_process(DT)
	m._physics_process(DT)
	c._physics_process(DT)
	assert_true(c.is_ads, "touch ADS engaged via frame")
	assert_true(m.ads_active)
	ui._set_ads(false)
	ui._physics_process(DT)
	m._physics_process(DT)
	c._physics_process(DT)
	assert_false(c.is_ads, "touch ADS released via frame")
	# Grenade hold/release -> frame edges -> sim times the hold.
	c.fps_camera = Camera3D.new()
	add_child_autofree(c.fps_camera)
	assert_eq(c.grenades, 1)
	ui._grenade_held = true
	for i in range(10):
		ui._physics_process(DT)
		m._physics_process(DT)
		c._physics_process(DT)
	ui._grenade_held = false
	ui._physics_process(DT)
	m._physics_process(DT)
	c._physics_process(DT)
	assert_eq(c.grenades, 0, "grenade thrown on release edge via frame")
	for node in get_tree().root.find_children("*", "", true, false):
		if is_instance_valid(node) and node is Grenade:
			node.free()

func test_legacy_adapter_still_feeds_sim() -> void:
	# Pre-seam tests poke fields; the adapter turns that into frames.
	var m := _make_movement()
	await get_tree().physics_frame
	for i in range(40):
		m._physics_process(DT)
	m.move_input = Vector2(0.0, 1.0)
	assert_eq(m.move_input, Vector2(0.0, 1.0), "adapter getter round-trips")
	for i in range(120):
		m._physics_process(DT)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3,
		"adapter move_input drives the sim")
	m.move_input = Vector2.ZERO
	for i in range(90):
		m._physics_process(DT)
	assert_lt(m.speed, 0.2, "adapter zero input stops the player")
