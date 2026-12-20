## Lean/peek tests (Patrick 2026-12-20 Phase 1): HUD lean buttons
## fit the right cluster without overlapping or moving existing
## buttons, hold/tap modes resolve, peek+ADS suppression, settings
## persistence, HUD-editor movability, and the sim camera peek
## (lateral offset + roll, ADS-exempt).
extends GutTest

const DT := 1.0 / 60.0

func test_lean_buttons_fit_cluster_without_overlap() -> void:
	assert_true(TouchUI.BTN_LAYOUT.has("LEAN_L"))
	assert_true(TouchUI.BTN_LAYOUT.has("LEAN_R"))
	# Existing buttons keep their exact pre-Phase-1 positions.
	assert_eq(TouchUI.BTN_LAYOUT["FIRE"][0], Vector2(770, -360))
	assert_eq(TouchUI.BTN_LAYOUT["JUMP"][0], Vector2(540, -360))
	assert_eq(TouchUI.BTN_LAYOUT["ADS"][0], Vector2(770, -140))
	assert_eq(TouchUI.BTN_LAYOUT["CROUCH"][0], Vector2(540, -140))
	assert_eq(TouchUI.BTN_LAYOUT["SPRINT"][0], Vector2(330, 80))
	var names: Array = TouchUI.BTN_LAYOUT.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Array = TouchUI.BTN_LAYOUT[names[i]]
			var b: Array = TouchUI.BTN_LAYOUT[names[j]]
			var ra := Rect2(a[0] - a[1] / 2.0, a[1])
			var rb := Rect2(b[0] - b[1] / 2.0, b[1])
			assert_false(ra.intersects(rb),
				"%s must not overlap %s" % [names[i], names[j]])

func test_lean_settings_defaults_and_roundtrip() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.lean_mode, TryHardsSettings.LEAN_HOLD, "default hold = keyboard/bot semantics")
	assert_true(s.peek_ads, "peek+ADS on by default")
	s.lean_mode = TryHardsSettings.LEAN_TAP
	s.peek_ads = false
	var path := "user://test_lean_settings.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_eq(loaded.lean_mode, TryHardsSettings.LEAN_TAP)
	assert_false(loaded.peek_ads)

func _make_ui(s: TryHardsSettings) -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.settings = s
	return ui

func test_lean_hold_and_tap_resolution() -> void:
	var s := TryHardsSettings.new()
	var ui := _make_ui(s)
	assert_true(ui._hud_buttons.has("LEAN_L"), "lean buttons built")
	assert_true(ui._hud_buttons.has("LEAN_R"))
	assert_eq(ui.lean_side(), 0)
	(ui._hud_buttons["LEAN_R"] as Button).button_down.emit()
	assert_eq(ui.lean_side(), 1, "hold mode: down = lean right")
	(ui._hud_buttons["LEAN_R"] as Button).button_up.emit()
	assert_eq(ui.lean_side(), 0, "hold mode: release straightens")
	# Tap mode: toggle, switch side, straighten.
	s.lean_mode = TryHardsSettings.LEAN_TAP
	(ui._hud_buttons["LEAN_L"] as Button).button_down.emit()
	(ui._hud_buttons["LEAN_L"] as Button).button_up.emit()
	assert_eq(ui.lean_side(), -1, "tap toggles lean on")
	(ui._hud_buttons["LEAN_R"] as Button).button_down.emit()
	(ui._hud_buttons["LEAN_R"] as Button).button_up.emit()
	assert_eq(ui.lean_side(), 1, "tap other side switches")
	(ui._hud_buttons["LEAN_R"] as Button).button_down.emit()
	(ui._hud_buttons["LEAN_R"] as Button).button_up.emit()
	assert_eq(ui.lean_side(), 0, "tap same side straightens")

func test_peek_ads_suppression() -> void:
	var s := TryHardsSettings.new()
	var ui := _make_ui(s)
	(ui._hud_buttons["LEAN_R"] as Button).button_down.emit()
	ui._ads_held = true
	assert_eq(ui.lean_side(), 1, "peek+ADS on: lean works in ADS")
	s.peek_ads = false
	assert_eq(ui.lean_side(), 0, "peek+ADS off: ADS suppresses lean")
	ui._ads_held = false
	assert_eq(ui.lean_side(), 1, "hip lean unaffected")

func test_lean_buttons_hud_editor_movable() -> void:
	var ui := _make_ui(TryHardsSettings.new())
	assert_true(FeelHudLayout.is_known("LEAN_L"))
	assert_true(ui.move_hud_button("LEAN_L", Vector2(100, -200)))
	assert_eq(ui.hud_layout.button_rect("LEAN_L")["pos"], Vector2(100, -200))
	assert_true(ui.resize_hud_button("LEAN_R", 1.5))
	assert_eq((ui.hud_layout.button_rect("LEAN_R")["size"] as Vector2), Vector2(180, 180))

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func test_sim_camera_peek_offset_and_roll() -> void:
	var m := _make_movement()
	for i in 30:
		m.enqueue_input(InputFrame.new(i + 1, Vector2.ZERO, Vector2.ZERO,
			InputFrame.Btn.LEAN_RIGHT, 0, 0))
		m._physics_process(DT)
	assert_almost_eq(m.lean_amount, 1.0, 0.01, "lean eases to full")
	assert_almost_eq(m.camera_offset.x, GameConfig.LEAN_OFFSET_M, 0.02,
		"camera shifts right around cover")
	assert_gt(m.camera_roll_deg, 3.0, "camera rolls into the lean")
	# ADS must not zero the peek (peek+ADS is the point).
	m.ads_active = true
	for i in 30:
		m.enqueue_input(InputFrame.new(100 + i, Vector2.ZERO, Vector2.ZERO,
			InputFrame.Btn.LEAN_RIGHT, 0, 0))
		m._physics_process(DT)
	assert_almost_eq(m.camera_offset.x, GameConfig.LEAN_OFFSET_M, 0.02,
		"peek offset survives ADS")
	# Release: eases back to centre.
	for i in 30:
		m.enqueue_input(InputFrame.new(200 + i, Vector2.ZERO, Vector2.ZERO, 0, 0, 0))
		m._physics_process(DT)
	assert_almost_eq(m.lean_amount, 0.0, 0.01)
	assert_almost_eq(m.camera_offset.x, 0.0, 0.02, "camera recentres")
