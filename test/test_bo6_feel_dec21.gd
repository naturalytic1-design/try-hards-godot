## BO6 feel pass (2026-12-21, worker 2/6): sprint-break on
## fire/ADS press, tac sprint-to-fire differential, multi-kill
## medals + headshot kill-confirm line, inspect cancel blend.
## Audit first: landing dip, slide camera roll, damage direction,
## footstep audio, per-gun ADS/sprint-out data and the ELIMINATED
## banner already existed — these were the missing/weak parts.
extends GutTest

const DT := 1.0 / 60.0
var _floor: StaticBody3D

func before_each() -> void:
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
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0.0, GameConfig.STAND_VIEW_HEIGHT, 0.0)
	m.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	m.view_rig = rig
	add_child_autofree(m)
	return m

func _step(m: PlayerMovement, move: Vector2, buttons: int = 0,
		pressed: int = 0) -> void:
	m.enqueue_input(InputFrame.new(0, move, Vector2.ZERO, buttons, pressed))
	m._physics_process(DT)

func _step_n(m: PlayerMovement, n: int, move: Vector2,
		buttons: int = 0) -> void:
	for i in range(n):
		_step(m, move, buttons)

# --- 1. Sprint-break -------------------------------------------------

func test_fire_press_breaks_sprint_and_latches() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 90, Vector2(0.0, 0.4), InputFrame.Btn.SPRINT_BTN)
	assert_eq(m.state, PlayerMovement.State.SPRINT, "sprinting first")
	# Fire press while the sprint toggle is still ON: sprint breaks.
	_step(m, Vector2(0.0, 0.4),
		InputFrame.Btn.SPRINT_BTN | InputFrame.Btn.FIRE,
		InputFrame.Btn.FIRE)
	assert_true(m.sprint_broken, "fire press latches sprint-break")
	_step_n(m, 90, Vector2(0.0, 0.4),
		InputFrame.Btn.SPRINT_BTN | InputFrame.Btn.FIRE)
	assert_ne(m.state, PlayerMovement.State.SPRINT,
		"stays broken while sprint input held")
	assert_lt(m.speed, GameConfig.RUN_SPEED - 0.5,
		"walk pace after break (%.2f)" % m.speed)
	# Cycle the sprint input off/on: sprint re-engages.
	_step_n(m, 5, Vector2(0.0, 0.4), 0)
	assert_false(m.sprint_broken, "latch clears when sprint released")
	_step_n(m, 90, Vector2(0.0, 0.4), InputFrame.Btn.SPRINT_BTN)
	assert_eq(m.state, PlayerMovement.State.SPRINT, "fresh press re-sprints")

func test_ads_press_breaks_tac_sprint() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	# Stick past edge + SPRINT bit = tac.
	_step_n(m, 90, Vector2(0.0, 1.0), InputFrame.Btn.SPRINT)
	assert_eq(m.state, PlayerMovement.State.TAC_SPRINT, "tac first")
	_step(m, Vector2(0.0, 1.0),
		InputFrame.Btn.SPRINT | InputFrame.Btn.ADS, InputFrame.Btn.ADS)
	assert_true(m.sprint_broken, "ADS press latches sprint-break")
	_step_n(m, 60, Vector2(0.0, 1.0),
		InputFrame.Btn.SPRINT | InputFrame.Btn.ADS)
	assert_ne(m.state, PlayerMovement.State.TAC_SPRINT, "tac broken")
	assert_ne(m.state, PlayerMovement.State.SPRINT, "no fallthrough sprint")

func test_no_sprint_no_latch() -> void:
	var m := _make_movement()
	await get_tree().physics_frame
	_step_n(m, 30, Vector2(0.0, 0.4), 0)
	_step(m, Vector2(0.0, 0.4), InputFrame.Btn.FIRE, InputFrame.Btn.FIRE)
	assert_false(m.sprint_broken, "fire while walking latches nothing")

# --- 2. Tac sprint-to-fire differential ------------------------------

func test_sprint_out_secs_differential() -> void:
	assert_almost_eq(PlayerCombat.sprint_out_secs(0.18, false), 0.18, 0.001,
		"regular sprint-out = gun data")
	assert_almost_eq(PlayerCombat.sprint_out_secs(0.18, true),
		0.18 * 1.6 + 0.04, 0.001, "tac sprint-out = 1.6x + 40ms")
	assert_gt(PlayerCombat.sprint_out_secs(0.12, true),
		PlayerCombat.sprint_out_secs(0.12, false),
		"tac always slower, even on pistols")

func test_combat_tac_exit_sets_longer_timer() -> void:
	var m := _make_movement()
	var c := PlayerCombat.new()
	c.movement = m
	var cam := Camera3D.new()
	add_child_autofree(cam)
	c.fps_camera = cam
	add_child_autofree(c)
	await get_tree().physics_frame
	var base: float = c.current_gun().sprint_out_time_secs
	# Regular sprint exit.
	m.state = PlayerMovement.State.SPRINT
	c._update_sprint_lowered()
	m.state = PlayerMovement.State.WALK
	c._update_sprint_lowered()
	assert_almost_eq(c._sprint_out_timer, base, 0.001,
		"regular exit timer = gun sprint-out")
	assert_false(c.can_fire(), "fire gated during sprint-out")
	# Tac sprint exit.
	c._sprint_out_timer = 0.0
	m.state = PlayerMovement.State.TAC_SPRINT
	c._update_sprint_lowered()
	m.state = PlayerMovement.State.WALK
	c._update_sprint_lowered()
	assert_almost_eq(c._sprint_out_timer, base * 1.6 + 0.04, 0.001,
		"tac exit timer carries the differential")

# --- 3. Multi-kill medals + headshot line ----------------------------

func test_medal_names_and_streak_window() -> void:
	assert_eq(EffectsManager.medal_for_streak(1), "", "single kill: no medal")
	assert_eq(EffectsManager.medal_for_streak(2), "DOUBLE KILL")
	assert_eq(EffectsManager.medal_for_streak(3), "TRIPLE KILL")
	# Merge dedupe 2026-12-21: names are RewardLayer's (single
	# source) — 4 QUAD, 5 FURY, 6+ chain keeps FURY.
	assert_eq(EffectsManager.medal_for_streak(4), "QUAD KILL")
	assert_eq(EffectsManager.medal_for_streak(5), "FURY KILL")
	assert_eq(EffectsManager.medal_for_streak(6), "FURY KILL")
	assert_eq(EffectsManager.medal_for_streak(4),
		String(RewardLayer.MEDALS["quad_kill"]["title"]),
		"banner medal name = RewardLayer title")
	assert_eq(EffectsManager.streak_next(2, 3.9), 3, "inside window chains")
	assert_eq(EffectsManager.streak_next(2, 4.1), 1, "outside window restarts")

func test_kill_confirm_medal_and_headshot_lines() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await get_tree().process_frame
	fx.kill_confirm("BotA", true)
	assert_eq(fx.kill_streak(), 1)
	assert_eq(fx.kill_confirm_sub_text(), "HEADSHOT",
		"lone headshot kill calls itself out")
	fx.kill_confirm("BotB", false)
	assert_eq(fx.kill_streak(), 2, "chained kill inside window")
	assert_eq(fx.kill_confirm_sub_text(), "DOUBLE KILL",
		"medal line replaces headshot line")
	assert_true(fx.is_kill_confirm_visible(), "banner up")
	# No yellow anywhere in the banner palette.
	for col in [EffectsManager.KILL_MEDAL_COLOR,
			EffectsManager.KILL_HEADSHOT_COLOR]:
		assert_false(col.r > 0.8 and col.g > 0.8 and col.b < 0.3,
			"banner colour is not yellow: %s" % col)

# --- 4. Inspect cancel blend ------------------------------------------

func test_inspect_interrupt_blends_not_snaps() -> void:
	var vm := CodVmVariant.new()
	add_child_autofree(vm)
	await get_tree().process_frame
	vm._anim_state = CodVmVariant.AnimState.INSPECT
	vm._interrupt_to_idle()
	assert_almost_eq(vm.last_interrupt_blend,
		CodVmVariant.ONESHOT_BLEND_SECS, 0.001,
		"inspect cancel crossfades")
	vm._anim_state = CodVmVariant.AnimState.RELOAD
	vm._interrupt_to_idle()
	assert_almost_eq(vm.last_interrupt_blend, 0.0, 0.001,
		"reload interrupt stays hard (timing-critical)")
