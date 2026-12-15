## Garbaj controller integration (Patrick order 2026-12-11): the
## Garbaj FPS.gd movement core (MIT) inside the Step 1 InputFrame +
## 13-state architecture, render_tick seam, and the movement x
## weapon ability-arbitration matrix. §10 numbers printed [GARBAJ].
extends GutTest

const DT := 1.0 / 60.0
var _floor: StaticBody3D
var _tick := 0
var _spawn_x := 0.0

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
	_spawn_x = 0.0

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
	_spawn_x += 15.0
	m.position = Vector3(-30.0 + fmod(_spawn_x, 61.0), 0.0, 20.0)
	add_child_autofree(m)
	return m

func _make_combat(m: PlayerMovement) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	return c

func _frame(move: Vector2 = Vector2.ZERO, buttons: int = 0,
		pressed: int = 0, released: int = 0) -> InputFrame:
	_tick += 1
	return InputFrame.new(_tick, move, Vector2.ZERO, buttons,
		pressed, released, _tick)

func _step(m: PlayerMovement, frame: InputFrame,
		c: PlayerCombat = null) -> void:
	m.enqueue_input(frame)
	m._physics_process(DT)
	if c != null:
		c._physics_process(DT)

func _step_n(m: PlayerMovement, n: int, move: Vector2 = Vector2.ZERO,
		buttons: int = 0, c: PlayerCombat = null) -> void:
	for i in range(n):
		_step(m, _frame(move, buttons), c)

# --- §10 measured speeds (Patrick tuning table + spec table) ---

func test_measured_state_speeds() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 40)
	_step_n(m, 180, Vector2(0.0, 0.87)) # walk deflection
	var walk := m.speed
	_step_n(m, 180, Vector2(0.0, 1.0))
	var sprint := m.speed
	_step_n(m, 120, Vector2(0.0, 1.0), InputFrame.Btn.SPRINT)
	var tac := m.speed
	print("[GARBAJ] walk=%.3f sprint=%.3f tac=%.3f (table 4.8/5.5/7.0, spec 4.0/5.8/6.6)"
		% [walk, sprint, tac])
	assert_almost_eq(walk, 4.8, 4.8 * 0.05, "walk within 5% of table")
	assert_almost_eq(sprint, 5.5, 5.5 * 0.05, "sprint within 5%")
	assert_almost_eq(tac, 7.0, 7.0 * 0.05, "tac within 5%")

	var c := _make_movement()
	await get_tree().physics_frame
	_step_n(c, 40)
	_step_n(c, 10, Vector2(0.0, 1.0), InputFrame.Btn.CROUCH)
	var crouch := c.speed
	print("[GARBAJ] crouch=%.3f (table 2.5, spec 2.2)" % crouch)
	assert_almost_eq(crouch, 2.5, 2.5 * 0.05, "crouch within 5%")

	var p := _make_movement()
	await get_tree().physics_frame
	_step_n(p, 40)
	p.drop_shot()
	_step_n(p, 240, Vector2(0.0, 1.0))
	print("[GARBAJ] prone=%.3f (table 2.0, spec 1.1)" % p.speed)
	assert_almost_eq(p.speed, 2.0, 2.0 * 0.05, "prone within 5%")

func test_measured_slide_and_mantle_timing() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 40)
	_step_n(m, 180, Vector2(0.0, 1.0))
	_step(m, _frame(Vector2(0.0, 1.0), 0, InputFrame.Btn.SLIDE))
	assert_eq(m.state, PlayerMovement.State.SLIDE, "slide entered")
	var entry_speed := m.speed
	var ticks := 0
	while m.state == PlayerMovement.State.SLIDE and ticks < 300:
		_step(m, _frame(Vector2(0.0, 1.0)))
		ticks += 1
	print("[GARBAJ] slide entry=%.3f hold=%.3f s exit_speed=%.3f (spec decay-to-0 0.8 s, tuned hold 1.2 s)"
		% [entry_speed, float(ticks) * DT, m.speed])
	assert_almost_eq(float(ticks) * DT, GameConfig.SLIDE_SECS, 0.1,
		"slide hold matches tuned SLIDE_SECS")

# --- Garbaj core properties ---

func test_cod_movement_core_constants() -> void:
	# TheHyper-Dev CoD movement core replaced Garbaj (Patrick 2026-12-15).
	assert_eq(GameConfig.MOVE_ACCEL, 10.0, "CoD base accel")
	assert_eq(GameConfig.MOVE_AIR_ACCEL_MULT, 0.5, "air control accel mult (0.45-0.55 band)")
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 40)
	# One tick from rest at full stick (sprint target 5.5):
	# projected accel = MOVE_ACCEL*0.7*5.5*dt.
	_step(m, _frame(Vector2(0.0, 1.0)))
	print("[GARBAJ] first-tick speed=%.3f accel=%.1f direction=%s gravity_vec=%s"
		% [m.speed, m.accel, str(m.direction), str(m.gravity_vec)])
	assert_almost_eq(m.speed, 10.0 * 0.7 * 5.5 * DT, 0.05,
		"first tick is the CoD projected-accel step, not a velocity set")
	assert_eq(m.accel, GameConfig.MOVE_ACCEL * GameConfig.MOVE_SPRINT_ACCEL_MULT, "sprint accel selected")

func test_cod_air_accel_and_momentum() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 40)
	_step_n(m, 180, Vector2(0.0, 1.0), InputFrame.Btn.SPRINT)
	_step(m, _frame(Vector2(0.0, 1.0), InputFrame.Btn.JUMP,
		InputFrame.Btn.JUMP))
	_step_n(m, 5, Vector2(0.0, 1.0))
	print("[GARBAJ] air accel=%.1f air speed=%.3f gravity_vec.y=%.3f"
		% [m.accel, m.speed, m.gravity_vec.y])
	assert_eq(m.accel, GameConfig.MOVE_ACCEL * GameConfig.MOVE_AIR_ACCEL_MULT, "air accel selected airborne")
	assert_gt(m.speed, 6.0, "tac momentum survives into the air")

# --- render_tick seam ---

func test_render_tick_round_trip() -> void:
	var f := InputFrame.new(42, Vector2(0.5, 1.0), Vector2(0.1, -0.2),
		InputFrame.Btn.FIRE, InputFrame.Btn.FIRE, 0, 40)
	assert_eq(f.render_tick, 40, "render_tick stored")
	var back := InputFrame.from_dict(f.to_dict())
	assert_eq(back.render_tick, 40, "render_tick survives wire round-trip")
	assert_eq(back.tick, 42)
	assert_eq(f.held_only(43).render_tick, 40,
		"held-only reuse keeps the render tick it was rendered at")
	assert_eq(f.duplicate_frame().render_tick, 40)
	# Default: a producer that does not stamp gets render_tick == tick.
	assert_eq(InputFrame.new(7).render_tick, 7, "default render_tick = tick")
	print("[GARBAJ] render_tick round-trip ok (tick=42 render_tick=40)")

# --- Ability arbitration matrix (movement x weapon) ---

func _combat_in_state(state: int) -> Array:
	var m := _make_movement()
	var c := _make_combat(m)
	m._force_state(state)
	return [m, c]

func test_arbitration_hands_busy_states_lock_weapon() -> void:
	# Mantle / ladder / downed / dead: no fire, reload, swap, ADS,
	# inspect, knife — hands (or life) are otherwise occupied.
	for state in [PlayerMovement.State.MANTLE, PlayerMovement.State.LADDER,
			PlayerMovement.State.DOWNED, PlayerMovement.State.DEAD]:
		var pair := _combat_in_state(state)
		var c: PlayerCombat = pair[1]
		c.ammo_in_mag = 5
		assert_false(c.can_fire(), "no fire in %s" % PlayerMovement.State.keys()[state])
		c.start_reload()
		assert_ne(c.weapon_state, PlayerCombat.WeaponState.RELOADING,
			"no reload start in %s" % PlayerMovement.State.keys()[state])
		var before: int = c.current_weapon
		c.swap_weapon()
		assert_eq(c.current_weapon, before,
			"no swap in %s" % PlayerMovement.State.keys()[state])
		c.toggle_ads(true)
		assert_false(c.is_ads, "no ADS in %s" % PlayerMovement.State.keys()[state])
		c.start_inspect()
		assert_ne(c.weapon_state, PlayerCombat.WeaponState.INSPECTING,
			"no inspect in %s" % PlayerMovement.State.keys()[state])

func test_arbitration_sprint_fire_and_ads() -> void:
	# Sprint/tac: gun lowered — can_fire false even before the
	# _process sprint-lowered pass runs (physics/process race).
	for state in [PlayerMovement.State.SPRINT, PlayerMovement.State.TAC_SPRINT]:
		var pair := _combat_in_state(state)
		var c: PlayerCombat = pair[1]
		assert_false(c.can_fire(),
			"no fire while %s" % PlayerMovement.State.keys()[state])
	# Slide + ADS and slide + fire stay legal (documented tuning);
	# prone + swap stays legal; air + fire legal.
	for state in [PlayerMovement.State.SLIDE, PlayerMovement.State.PRONE,
			PlayerMovement.State.AIR, PlayerMovement.State.WALK]:
		var pair := _combat_in_state(state)
		var c: PlayerCombat = pair[1]
		assert_true(c.can_fire(),
			"fire legal in %s" % PlayerMovement.State.keys()[state])
	var pair := _combat_in_state(PlayerMovement.State.PRONE)
	var pc: PlayerCombat = pair[1]
	var before: int = pc.current_weapon
	pc.swap_weapon()
	assert_ne(pc.current_weapon, before, "prone swap legal")

func test_arbitration_ads_drops_entering_tac_and_returns() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	await get_tree().physics_frame
	_step_n(m, 40, Vector2.ZERO, 0, c)
	# ADS held while walking: ADS on.
	_step_n(m, 30, Vector2(0.0, 0.87), InputFrame.Btn.ADS, c)
	assert_true(c.is_ads, "ADS on while walking")
	# Keep ADS held, push into tac sprint: ADS must drop.
	_step_n(m, 60, Vector2(0.0, 1.0),
		InputFrame.Btn.ADS | InputFrame.Btn.SPRINT, c)
	assert_eq(m.state, PlayerMovement.State.TAC_SPRINT, "tac entered")
	assert_false(c.is_ads, "ADS dropped on tac entry (button still held)")
	# Ease off to walk, ADS still held: ADS returns without re-press.
	_step_n(m, 60, Vector2(0.0, 0.87), InputFrame.Btn.ADS, c)
	assert_true(c.is_ads, "ADS returns when tac ends, button still held")

func test_arbitration_reload_cancelled_by_mantle() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	await get_tree().physics_frame
	_step_n(m, 40, Vector2.ZERO, 0, c)
	c.ammo_in_mag = 5
	c.start_reload()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.RELOADING,
		"reload started standing")
	m._force_state(PlayerMovement.State.MANTLE)
	c._process(DT) # arbitration pass
	assert_ne(c.weapon_state, PlayerCombat.WeaponState.RELOADING,
		"mantle cancels the reload (hands on the ledge)")
	assert_eq(c.ammo_in_mag, 5, "cancel restores mag exactly, no free ammo")
