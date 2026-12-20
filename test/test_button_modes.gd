## Button-mode tests (Patrick 2026-12-20 Phase 2): fire hip/ADS/
## hybrid + left fire, ADS tap/hold/hybrid, joystick fixed/
## floating/follow + deadzone, crouch/prone tap/hold + hide prone,
## auto-fire cone, quick switch, fast/split throw, sprint sens
## persistence, reload-interrupts-ADS. Defaults = old behaviour.
extends GutTest

const DT := 1.0 / 60.0

func test_defaults_preserve_current_behaviour() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.fire_mode, TryHardsSettings.FIRE_HYBRID)
	assert_false(s.left_fire)
	assert_eq(s.ads_mode, TryHardsSettings.ADS_HOLD)
	assert_eq(s.joystick_mode, TryHardsSettings.JOY_FLOATING)
	assert_almost_eq(s.stick_deadzone, TouchUI.STICK_DEADZONE, 0.001)
	assert_eq(s.crouch_mode, TryHardsSettings.BTN_HOLD)
	assert_eq(s.prone_mode, TryHardsSettings.BTN_HOLD)
	assert_true(s.hide_prone, "no prone button by default, as before")
	assert_false(s.auto_fire)
	assert_false(s.quick_switch)
	assert_false(s.fast_throw)
	assert_false(s.split_throw)
	assert_almost_eq(s.sprint_sensitivity, 1.0, 0.001)
	assert_false(s.reload_interrupts_ads, "reload kept ADS before Phase 2")

func test_settings_roundtrip_all_modes() -> void:
	var s := TryHardsSettings.new()
	s.fire_mode = TryHardsSettings.FIRE_ADS
	s.left_fire = true
	s.ads_mode = TryHardsSettings.ADS_HYBRID
	s.joystick_mode = TryHardsSettings.JOY_FOLLOW
	s.stick_deadzone = 0.22
	s.crouch_mode = TryHardsSettings.BTN_TAP
	s.prone_mode = TryHardsSettings.BTN_TAP
	s.hide_prone = false
	s.auto_fire = true
	s.quick_switch = true
	s.fast_throw = true
	s.split_throw = true
	s.sprint_sensitivity = 1.4
	s.reload_interrupts_ads = true
	var path := "user://test_button_modes.cfg"
	s.save(path)
	var l := TryHardsSettings.load_settings(path)
	assert_eq(l.fire_mode, TryHardsSettings.FIRE_ADS)
	assert_true(l.left_fire)
	assert_eq(l.ads_mode, TryHardsSettings.ADS_HYBRID)
	assert_eq(l.joystick_mode, TryHardsSettings.JOY_FOLLOW)
	assert_almost_eq(l.stick_deadzone, 0.22, 0.001)
	assert_eq(l.crouch_mode, TryHardsSettings.BTN_TAP)
	assert_eq(l.prone_mode, TryHardsSettings.BTN_TAP)
	assert_false(l.hide_prone)
	assert_true(l.auto_fire and l.quick_switch and l.fast_throw and l.split_throw)
	assert_almost_eq(l.sprint_sensitivity, 1.4, 0.001)
	assert_true(l.reload_interrupts_ads)

func _make_ui(s: TryHardsSettings) -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.settings = s
	ui._refresh_conditional_buttons()
	return ui

func test_conditional_buttons_hidden_by_default_shown_when_enabled() -> void:
	var s := TryHardsSettings.new()
	var ui := _make_ui(s)
	assert_false((ui._hud_buttons["FIRE_L"] as Button).visible)
	assert_false((ui._hud_buttons["PRONE"] as Button).visible)
	assert_false((ui._hud_buttons["THROW"] as Button).visible)
	s.left_fire = true
	s.hide_prone = false
	s.split_throw = true
	ui._refresh_conditional_buttons()
	assert_true((ui._hud_buttons["FIRE_L"] as Button).visible)
	assert_true((ui._hud_buttons["PRONE"] as Button).visible)
	assert_true((ui._hud_buttons["THROW"] as Button).visible)
	# HUD-editor movable like every other button.
	assert_true(ui.move_hud_button("PRONE", Vector2(0, 200)))
	assert_true(FeelHudLayout.is_known("FIRE_L"))

func test_fire_modes_and_left_fire() -> void:
	var s := TryHardsSettings.new()
	var ui := _make_ui(s)
	# Hybrid (default): fire as-is, ADS untouched.
	ui._ads_on = true
	(ui._hud_buttons["FIRE"] as Button).button_down.emit()
	assert_eq(ui.fire_ads_bits(), InputFrame.Btn.FIRE | InputFrame.Btn.ADS)
	# HIP: firing drops ADS.
	s.fire_mode = TryHardsSettings.FIRE_HIP
	assert_eq(ui.fire_ads_bits(), InputFrame.Btn.FIRE)
	# ADS: firing auto-engages ADS even from hip.
	s.fire_mode = TryHardsSettings.FIRE_ADS
	ui._ads_on = false
	assert_eq(ui.fire_ads_bits(), InputFrame.Btn.FIRE | InputFrame.Btn.ADS)
	(ui._hud_buttons["FIRE"] as Button).button_up.emit()
	assert_eq(ui.fire_ads_bits(), 0, "release fire drops auto-ADS")
	# Left fire button fires too.
	(ui._hud_buttons["FIRE_L"] as Button).button_down.emit()
	assert_true(ui.fire_ads_bits() & InputFrame.Btn.FIRE != 0)

func test_ads_tap_hold_hybrid() -> void:
	var s := TryHardsSettings.new()
	var ui := _make_ui(s)
	# Hold (default).
	ui._ads_button(true)
	assert_true(ui._ads_on)
	ui._ads_button(false)
	assert_false(ui._ads_on)
	# Tap toggle.
	s.ads_mode = TryHardsSettings.ADS_TAP
	ui._ads_button(true); ui._ads_button(false)
	assert_true(ui._ads_on, "tap toggles ADS on")
	ui._ads_button(true); ui._ads_button(false)
	assert_false(ui._ads_on, "tap toggles ADS off")
	# Hybrid: quick tap toggles, long hold drops on release.
	s.ads_mode = TryHardsSettings.ADS_HYBRID
	ui._mode_time = 10.0
	ui._ads_button(true)
	ui._mode_time = 10.1
	ui._ads_button(false)
	assert_true(ui._ads_on, "hybrid quick tap = toggle on")
	ui._ads_button(true)
	ui._mode_time = 10.2
	ui._ads_button(false)
	assert_false(ui._ads_on, "hybrid quick tap again = toggle off")
	ui._ads_button(true)
	assert_true(ui._ads_on)
	ui._mode_time = 11.0
	ui._ads_button(false)
	assert_false(ui._ads_on, "hybrid long hold release drops ADS")

func test_crouch_prone_tap_hold() -> void:
	var s := TryHardsSettings.new()
	s.hide_prone = false
	var ui := _make_ui(s)
	# Hold (default).
	(ui._hud_buttons["CROUCH"] as Button).button_down.emit()
	assert_true(ui.crouch_bit())
	(ui._hud_buttons["CROUCH"] as Button).button_up.emit()
	assert_false(ui.crouch_bit())
	(ui._hud_buttons["PRONE"] as Button).button_down.emit()
	assert_true(ui.prone_bit())
	(ui._hud_buttons["PRONE"] as Button).button_up.emit()
	assert_false(ui.prone_bit())
	# Tap toggles.
	s.crouch_mode = TryHardsSettings.BTN_TAP
	s.prone_mode = TryHardsSettings.BTN_TAP
	(ui._hud_buttons["CROUCH"] as Button).button_down.emit()
	(ui._hud_buttons["CROUCH"] as Button).button_up.emit()
	assert_true(ui.crouch_bit(), "crouch tap toggles on")
	(ui._hud_buttons["PRONE"] as Button).button_down.emit()
	(ui._hud_buttons["PRONE"] as Button).button_up.emit()
	assert_true(ui.prone_bit(), "prone tap toggles on")
	# Hide prone suppresses the bit entirely.
	s.hide_prone = true
	assert_false(ui.prone_bit())

func test_joystick_modes_and_deadzone() -> void:
	# Deadzone parameter: default unchanged, smaller = earlier response.
	assert_eq(TouchUI.stick_vector(Vector2(0.1, 0)), Vector2.ZERO)
	assert_ne(TouchUI.stick_vector(Vector2(0.1, 0), 0.05), Vector2.ZERO)
	var s := TryHardsSettings.new()
	var ui := _make_ui(s)
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	# Floating (default): base lands under the thumb anywhere left.
	ui._begin_stick(Vector2(vp.x * 0.2, vp.y * 0.3), 1)
	assert_eq(ui._stick_touch, 1)
	assert_eq(ui._stick_centre, Vector2(vp.x * 0.2, vp.y * 0.3))
	ui._end_stick()
	# Fixed: press far from home is refused; press on home grabs,
	# centre stays home even when the thumb lands off-centre.
	s.joystick_mode = TryHardsSettings.JOY_FIXED
	ui._begin_stick(Vector2(vp.x * 0.2, vp.y * 0.3), 1)
	assert_eq(ui._stick_touch, -1, "fixed stick ignores off-base press")
	var home: Vector2 = ui._to_screen(ui._stick_base_pos)
	ui._begin_stick(home + Vector2(40, 0), 1)
	assert_eq(ui._stick_touch, 1)
	assert_eq(ui._stick_centre, home, "fixed centre is home")
	ui._end_stick()
	# Follow: base chases the thumb past the tac edge.
	s.joystick_mode = TryHardsSettings.JOY_FOLLOW
	var start := Vector2(vp.x * 0.2, vp.y * 0.7)
	ui._begin_stick(start, 1)
	var far := start + Vector2(ui._stick_radius_px * 2.0, 0)
	ui._update_stick(far)
	assert_gt(ui._stick_centre.x, start.x, "follow base chases thumb")
	assert_almost_eq((far - ui._stick_centre).length() / ui._stick_radius_px,
		TouchUI.STICK_TAC, 0.02, "deflection pinned at tac edge")
	ui._end_stick()

func test_auto_fire_cone() -> void:
	var aim := Vector3(0, 0, -1)
	assert_true(TouchUI.auto_fire_target(aim, [Vector3(0.01, 0, -1).normalized()]))
	assert_false(TouchUI.auto_fire_target(aim, [Vector3(0.5, 0, -1).normalized()]),
		"off-crosshair enemy does not auto-fire")
	assert_false(TouchUI.auto_fire_target(aim, []))

func test_grenade_speed_fast_throw() -> void:
	assert_almost_eq(PlayerCombat.grenade_speed(0.0), 8.0, 0.001)
	assert_almost_eq(PlayerCombat.grenade_speed(1.0), 22.0, 0.001)
	assert_almost_eq(PlayerCombat.grenade_speed(0.0, true), 22.0, 0.001,
		"fast throw: tap = full power")

func _make_combat() -> PlayerCombat:
	var m := PlayerMovement.new()
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	return c

func test_reload_interrupts_ads_toggle() -> void:
	var c := _make_combat()
	c.ammo_in_mag = 5
	c.reserve_ammo = 90
	c.is_ads = true
	c.start_reload()
	assert_true(c.is_ads, "default: reload keeps ADS")
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.RELOADING)
	var c2 := _make_combat()
	c2.ammo_in_mag = 5
	c2.reserve_ammo = 90
	c2.is_ads = true
	c2.reload_interrupts_ads = true
	c2.start_reload()
	assert_false(c2.is_ads, "reload cuts ADS when enabled")

func test_quick_switch_halves_draw() -> void:
	var c := _make_combat()
	c.swap_weapon()
	var normal: float = c._draw_timer
	assert_between(normal, 0.5, 0.65)
	var c2 := _make_combat()
	c2.quick_switch = true
	c2.swap_weapon()
	assert_almost_eq(c2._draw_timer, normal * 0.5, 0.05,
		"quick switch halves swap draw time")

func test_prone_button_and_crouch_tap_sim() -> void:
	# Real floor so is_on_floor() is honest.
	var floor_body := StaticBody3D.new()
	var fshape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	fshape.shape = box
	fshape.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fshape)
	add_child_autofree(floor_body)
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	m.add_child(shape)
	m.position = Vector3(0, 0.1, 0)
	add_child_autofree(m)
	m.prone_button_enabled = true
	m.crouch_tap_mode = true
	var tick := 0
	# Settle on the floor.
	for i in 20:
		tick += 1
		m.enqueue_input(InputFrame.new(tick, Vector2.ZERO, Vector2.ZERO, 0, 0, 0))
		await get_tree().physics_frame
	# Crouch toggled on: crouches and does NOT auto-prone.
	for i in 60:
		tick += 1
		m.enqueue_input(InputFrame.new(tick, Vector2.ZERO, Vector2.ZERO,
			InputFrame.Btn.CROUCH, 0, 0))
		await get_tree().physics_frame
	assert_true(m.state in [PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK],
		"tap crouch stays crouched, no auto-prone (state %d)" % m.state)
	# Prone button: goes prone; release exits to crouch.
	for i in 10:
		tick += 1
		m.enqueue_input(InputFrame.new(tick, Vector2.ZERO, Vector2.ZERO,
			InputFrame.Btn.PRONE, 0, 0))
		await get_tree().physics_frame
	assert_eq(m.state, PlayerMovement.State.PRONE, "prone button prones")
	for i in 10:
		tick += 1
		m.enqueue_input(InputFrame.new(tick, Vector2.ZERO, Vector2.ZERO,
			InputFrame.Btn.CROUCH, 0, 0))
		await get_tree().physics_frame
	assert_true(m.state in [PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK],
		"prone release exits to crouch (state %d)" % m.state)
