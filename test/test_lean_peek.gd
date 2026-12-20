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

# --- Lean wall clamp: peek must stop short of a wall face, both
# sides, hip and ADS; clear side keeps the full 0.34 m peek. ---

func _add_wall(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1 # world
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child_autofree(body)
	return body

## Movement on a floor with a head-height wall whose face sits
## `face_x` to the right (negative = left). Capsule radius 0.2 so
## the body itself clears a face the 0.34 m peek would cross —
## the head-height protrusion / door-frame case the clamp exists
## for (a full-height wall keeps the 0.4 m capsule, and with it
## the eye, further out; the ray still caps the near-plane gap).
func _make_clamp_scene(face_x: float) -> PlayerMovement:
	_add_wall(Vector3(0, -0.5, 0), Vector3(20, 1, 20)) # floor, top y=0
	_add_wall(Vector3(face_x + signf(face_x) * 0.05, 1.7, 0),
		Vector3(0.1, 0.6, 4)) # head-height wall, face at face_x
	var m := PlayerMovement.new()
	m.collision_layer = 2
	m.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.2
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	m.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	m.add_child(rig)
	m.view_rig = rig
	add_child_autofree(m)
	return m

func _lean_ticks(m: PlayerMovement, btn: int, ticks: int, start: int) -> void:
	for i in ticks:
		m.enqueue_input(InputFrame.new(start + i, Vector2.ZERO,
			Vector2.ZERO, btn, 0, 0))
		m._physics_process(DT)

func test_lean_wall_clamp_right_hip_and_ads() -> void:
	var m := _make_clamp_scene(0.25)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_lean_ticks(m, InputFrame.Btn.LEAN_RIGHT, 30, 1)
	assert_almost_eq(m.lean_amount, 1.0, 0.01, "input lean is full")
	# Face at 0.25, clearance 0.09: camera stops at ~0.16, never
	# the unclamped 0.34 that would put it inside the wall.
	assert_almost_eq(m.camera_offset.x,
		0.25 - GameConfig.LEAN_WALL_CLEARANCE_M, 0.02,
		"hip peek clamped short of the wall face")
	assert_lt(m.lean_clamp_factor, 0.6, "clamp factor engaged")
	assert_lt(m.camera_roll_deg, GameConfig.LEAN_ROLL_DEG * 0.75,
		"roll clamps with travel, not full 7 deg into the wall")
	# ADS: peek is ADS-exempt, so the clamp must hold there too.
	m.ads_active = true
	_lean_ticks(m, InputFrame.Btn.LEAN_RIGHT, 30, 100)
	assert_almost_eq(m.camera_offset.x,
		0.25 - GameConfig.LEAN_WALL_CLEARANCE_M, 0.02,
		"ADS peek clamped short of the wall face")

func test_lean_wall_clamp_left_and_clear_side_full_peek() -> void:
	var m := _make_clamp_scene(-0.25)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_lean_ticks(m, InputFrame.Btn.LEAN_LEFT, 30, 1)
	assert_almost_eq(m.camera_offset.x,
		-(0.25 - GameConfig.LEAN_WALL_CLEARANCE_M), 0.02,
		"left peek clamped short of the wall face")
	# Switch to the clear side: full peek returns (no sticky clamp).
	_lean_ticks(m, InputFrame.Btn.LEAN_RIGHT, 40, 100)
	assert_almost_eq(m.camera_offset.x, GameConfig.LEAN_OFFSET_M, 0.02,
		"clear side keeps the full 0.34 m peek")
	assert_almost_eq(m.lean_clamp_factor, 1.0, 0.01)

func test_lean_wall_clamp_releases_when_wall_clears() -> void:
	var m := _make_clamp_scene(0.25)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_lean_ticks(m, InputFrame.Btn.LEAN_RIGHT, 30, 1)
	assert_lt(m.camera_offset.x, 0.2, "setup: clamped")
	# Step back from the wall (face now 0.25 + 1.0 away): the
	# clamp eases out and the full peek returns without re-press.
	m.global_position += Vector3(-1.0, 0, 0)
	_lean_ticks(m, InputFrame.Btn.LEAN_RIGHT, 40, 100)
	assert_almost_eq(m.camera_offset.x, GameConfig.LEAN_OFFSET_M, 0.02,
		"full peek returns once the wall clears")

func test_lean_offset_travels_camera_right_when_yawed() -> void:
	# Regression: rig offset was written body-local while look yaws
	# the rig alone, so at spawn yaw (90 deg, facing west) a right
	# lean shifted the camera backward. The rig must move along
	# camera-right in world space.
	var m := _make_clamp_scene(5.0) # wall far away: no clamp
	m.view_rig.rotation.y = PI / 2.0 # facing -X, right hand = -Z
	await get_tree().physics_frame
	await get_tree().physics_frame
	_lean_ticks(m, InputFrame.Btn.LEAN_RIGHT, 30, 1)
	var rig_local: Vector3 = m.view_rig.position
	assert_almost_eq(rig_local.z, -GameConfig.LEAN_OFFSET_M, 0.02,
		"right lean moves rig toward camera-right (-Z at this yaw)")
	assert_almost_eq(rig_local.x, 0.0, 0.02,
		"no backward/forward drift from the peek")
