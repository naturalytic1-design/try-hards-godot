## Stream C Phase 2 — tac-sprint gate + tac->slide edge-trigger regressions.
## Phase 1 found both bugs in the input path, not in the movement math:
##   (1) Tac gate: external joystick full push clamps past STICK_TAC
##       (1.15) but the feed required strictly greater, so sprint_held
##       was never true from the touch stick. Fix: >= in the feed.
##   (2) Slide-cancel: the level-triggered cancel ran in the same
##       _physics_process as the slide start, so a slide started with
##       sprint held was cancelled in its first frame (stamina charged,
##       pose never SLIDE). Fix: the cancel fires on a FRESH sprint
##       press only (edge-triggered in PlayerMovement).
## These tests pin both fixes through the REAL TouchUI feed (a 500 px
## drag up from the stick base, exactly as a thumb does it) and the
## real SLIDE button handler — not by poking sprint_held directly.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit-stream-c-phase2.xml -gexit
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

func _make_ui(m: PlayerMovement, c: PlayerCombat) -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.wire_player(m, c, null)
	return ui

## Drive one physics frame through the real TouchUI feed, then the
## movement — the same order the running game applies them in.
func _step_ui(ui: TouchUI, m: PlayerMovement, frames: int = 1) -> void:
	for i in range(frames):
		ui._physics_process(1.0 / 60.0)
		m._physics_process(1.0 / 60.0)

func _step_movement(m: PlayerMovement, frames: int = 1) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

## A thumb dragging straight up from the stick base, far past the
## edge — the exact input a player gives for tac sprint.
func _full_stick_up(ui: TouchUI) -> void:
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	var centre := Vector2(vp.x * 0.25, vp.y * 0.7) # inside joystick area
	_stick_drag(ui, centre, centre + Vector2(0.0, -500.0))
## Drive the external joystick: press at `from`, drag to `to`, poll.
func _stick_drag(ui: TouchUI, from: Vector2, to: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = from
	ui._joystick._input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = to
	ui._joystick._input(drag)
	ui._poll_joystick()


# --- (1) Tac gate: full-deflection stick engages tac sprint ---

func test_full_stick_engages_tac_sprint_through_touch_ui() -> void:
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := _make_ui(m, c)
	await get_tree().physics_frame
	_full_stick_up(ui)
	# The clamp lands the stick just PAST the tac edge (STICK_TAC +
	# 0.01): clamping to exactly the edge left float32 rounding
	# landing 1 ulp below it, which the feed read as "not tac".
	assert_almost_eq(ui._stick.length(), TouchUI.STICK_TAC + 0.01, 0.002,
		"setup: the clamp leaves the stick just past STICK_TAC (%.4f)" % ui._stick.length())
	ui._physics_process(1.0 / 60.0)
	assert_true(m.sprint_held, "full-deflection stick sets sprint_held (the old > gate never did)")
	_step_ui(ui, m, 120) # 2 s of tac sprint
	assert_true(m.is_tac_sprinting, "tac sprinting after 2 s on the stick")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3,
		"full-stick tac sprint runs at 7.0 m/s (speed %.2f)" % m.speed)
	assert_almost_eq(m.stamina, 1.0 / 3.0, 0.05,
		"2 s of tac sprint drains two thirds of the pool (stamina %.3f)" % m.stamina)

func test_below_edge_stick_does_not_tac_sprint() -> void:
	# The boundary is real, not "any full stick": a stick at 1.0
	# (full sprint, below the 1.15 edge) must stay a plain sprint.
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := _make_ui(m, c)
	await get_tree().physics_frame
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	var centre := Vector2(vp.x * 0.25, vp.y * 0.7)
	_stick_drag(ui, centre, centre + Vector2(0.0, -ui._scale * TouchUI.JOYSTICK_RADIUS))
	assert_almost_eq(ui._stick.length(), 1.0, 0.01,
		"setup: the drag leaves the stick at 1.0 (%.3f)" % ui._stick.length())
	ui._physics_process(1.0 / 60.0)
	assert_false(m.sprint_held, "a 1.0 stick does not set sprint_held")
	_step_ui(ui, m, 120)
	assert_false(m.is_tac_sprinting, "…and never tac sprints")
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3,
		"below-edge stick caps at sprint 5.5 (speed %.2f)" % m.speed)
	assert_almost_eq(m.stamina, 1.0, 0.01, "…with no stamina drain")

# --- (2) Tac -> slide survives (the same-frame cancel is gone) ---

func test_tac_slide_survives_more_than_one_frame() -> void:
	# The Phase 1 probe: sprint held + full stick for 2 s (tac at
	# 7.0, stamina 0.333), SLIDE tap, 1 frame -> stamina 0.333->0.078
	# (the slide STARTED and charged) but pose STAND (the cancel ate
	# it in the same frame). After the fix the pose must be SLIDE.
	var m := _make_movement()
	var c := _make_combat(m)
	var ui := _make_ui(m, c)
	await get_tree().physics_frame
	_full_stick_up(ui)
	_step_ui(ui, m, 120)
	assert_true(m.is_tac_sprinting, "setup: tac sprinting at 7.0")
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3, "setup: at tac speed")
	assert_almost_eq(m.stamina, 1.0 / 3.0, 0.05, "setup: stamina a third left (%.3f)" % m.stamina)
	var before_slide: float = m.stamina
	ui._on_slide_pressed() # the real SLIDE button handler
	_step_ui(ui, m, 1)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE,
		"the tac->slide is SLIDE after its starting frame (was STAND: same-frame cancel)")
	assert_true(m.is_sliding, "is_sliding is true")
	assert_almost_eq(m.stamina, before_slide - GameConfig.SLIDE_STAMINA_COST, 0.03,
		"the slide charged its 0.25 cost exactly once (stamina %.3f)" % m.stamina)
	# And it STAYS sliding: 30 frames in (half the 1.2 s slide) the
	# held sprint must not have cancelled it.
	_step_ui(ui, m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE,
		"30 frames in with sprint still held, still sliding")
	_step_ui(ui, m, 30)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE,
		"60 frames in with sprint still held, still sliding")
	# The slide ends on its 1.2 s timer (72 frames), not on the sprint.
	_step_ui(ui, m, 20)
	assert_false(m.is_sliding, "the slide ends on its timer after ~1.2 s")

func test_tac_slide_survives_movement_level() -> void:
	# Same as above, but with sprint_held set directly (the keyboard
	# / Shift path): the edge trigger lives in PlayerMovement, so it
	# must hold there too, not only through the TouchUI feed.
	var m := _make_movement()
	await get_tree().physics_frame
	m.sprint_held = true
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_true(m.is_tac_sprinting, "setup: tac sprinting")
	m.crouch_pressed = true
	_step_movement(m, 1)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE,
		"slide started with sprint held is SLIDE after 1 frame")
	_step_movement(m, 60)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE,
		"still SLIDE 60 frames later with sprint held")

# --- (3) A FRESH sprint press mid-slide still cancels ---

func test_fresh_sprint_press_mid_slide_still_cancels() -> void:
	# The edge trigger must preserve the documented cancel: slide
	# started WITHOUT sprint, then sprint pressed fresh -> stand up
	# at tac speed. (This is the existing Phase 2 cancel test's
	# scenario, pinned here so the edge change cannot silently
	# remove the cancel altogether.)
	var m := _make_movement()
	await get_tree().physics_frame
	m.move_input = Vector2(0.0, 1.0)
	_step_movement(m, 120)
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3, "setup: sprinting at 5.5")
	m.crouch_pressed = true
	_step_movement(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "setup: slide started")
	_step_movement(m, 10)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "setup: still sliding 10 frames in")
	m.sprint_held = true # the FRESH press, after the slide started
	_step_movement(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.STAND,
		"a fresh sprint press mid-slide cancels to stand")
	_step_movement(m, 30)
	assert_almost_eq(m.speed, GameConfig.TAC_SPRINT_SPEED, 0.3,
		"…and tac sprint carries on at 7.0 after the cancel")
