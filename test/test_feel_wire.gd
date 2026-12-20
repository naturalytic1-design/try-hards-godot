## Feel wiring tests — the TouchUI wiring for the feel systems (gap #8).
## Covers, through the real TouchUI (not the standalone feel nodes):
## damage numbers + crosshair pulse on confirmed hits (local + remote),
## per-scope sensitivity applied to look input and persisted, gyro
## toggle states + gyro rotating the rig, aim assist ADS-only and off
## when toggled off, HUD layout move/resize persisted, adaptive
## quality tiers, and the settings-panel controls for all of it.
## Run headless (one file, ~seconds):
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=res://test/test_feel_wire.gd -gexit
extends GutTest

const STEP := 1.0 / 60.0
const TEST_CFG := "user://test_feel_wire.cfg"

var _touch: TouchUI


func before_each() -> void:
	_touch = TouchUI.new()
	add_child_autofree(_touch)


func after_each() -> void:
	_touch = null


func _settings() -> TryHardsSettings:
	var s := TryHardsSettings.new()
	s.scope_sens["sniper"] = 0.5
	s.scope_sens["x8"] = 0.35
	s.camera_sensitivity = 1.2
	s.firing_sensitivity = 0.8
	return s


func _make_rig() -> Dictionary:
	# Mirrors test_ui._make_combat: movement with a capsule shape and
	# combat both in the tree (add_child_autofree), so no orphans leak.
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	m.add_child(rig)
	m.view_rig = rig
	add_child_autofree(m)
	var c := PlayerCombat.new()
	c.movement = m
	add_child_autofree(c)
	_touch.movement = m
	_touch.combat = c
	return {"movement": m, "rig": rig, "combat": c}

## ENGINE-SPEC Step 1: look delta rides the InputFrame and the sim
## applies it on its tick, so a look assertion steps producer+sim
## once (same radians, same sensitivity math, one tick later).
func _step_look(ctx: Dictionary) -> void:
	_touch._physics_process(STEP)
	(ctx["movement"] as PlayerMovement)._physics_process(STEP)


## TouchUI normalises drag px to the 1080 reference height so
## sensitivity is aspect-independent; expectations include it.
func _aspect_factor() -> float:
	var vp_h: float = _touch.get_viewport().get_visible_rect().size.y
	return clampf(1080.0 / vp_h, 0.7, 1.3) if vp_h > 1.0 else 1.0


# --- 1. Damage numbers + crosshair pulse ---

func test_damage_number_on_confirmed_hit() -> void:
	_touch._on_hit_confirmed(34.0, false, false)
	assert_eq(_touch.damage_numbers.active_count(), 1, "one number live after a confirmed hit")
	assert_eq(_touch.damage_numbers.total_spawned(), 1, "spawned once")
	# The number shows the damage dealt, at the crosshair (the combat
	# signal carries no hit position — see show_hit_feedback).
	var labels: Array[Node] = _touch.damage_numbers.find_children("DamageNumber*", "Label", false, false)
	var shown: Array[String] = []
	for l in labels:
		if (l as Label).visible:
			shown.append((l as Label).text)
	assert_eq(shown, ["34"], "number shows the damage dealt")


func test_damage_number_kill_and_headshot_styling() -> void:
	_touch._on_hit_confirmed(50.0, false, true)
	var labels: Array[Node] = _touch.damage_numbers.find_children("DamageNumber*", "Label", false, false)
	var kill_label: Label = null
	for l in labels:
		if (l as Label).visible:
			kill_label = l as Label
	assert_not_null(kill_label, "kill number is visible")
	assert_eq(kill_label.get_theme_color("font_color"), FeelDamageNumbers.COL_KILL, "kill number is red")
	assert_eq(kill_label.get_theme_font_size("font_size"), FeelDamageNumbers.KILL_SIZE, "kill number is bigger")
	_touch._on_hit_confirmed(22.0, true, false)
	var head_label: Label = null
	for l in labels:
		if (l as Label).visible and (l as Label).text == "22":
			head_label = l as Label
	assert_not_null(head_label, "headshot number is visible")
	assert_eq(head_label.get_theme_color("font_color"), FeelDamageNumbers.COL_HEADSHOT, "headshot number is orange-red, not gold")


func test_damage_number_hidden_when_toggle_off() -> void:
	var s := _settings()
	s.damage_numbers = false
	_touch.apply_feel_settings(s)
	_touch._on_hit_confirmed(34.0, false, false)
	assert_eq(_touch.damage_numbers.active_count(), 0, "toggle off: no number")
	assert_true(_touch._hitmarker.visible, "toggle off: the hitmarker still shows")


func test_damage_number_fades_out() -> void:
	_touch._on_hit_confirmed(34.0, false, false)
	assert_eq(_touch.damage_numbers.active_count(), 1, "live right after the hit")
	# Accumulated number holds through its 1.2 s stack window, then
	# fades on the normal lifetime (2026-12-20).
	for i in range(150):
		_touch.damage_numbers._process(STEP)
	assert_eq(_touch.damage_numbers.active_count(), 0, "gone after stack window + lifetime")


func test_remote_hit_shows_damage_number() -> void:
	# The client path: the server confirmation arrives async (main
	# calls this from remote_hit_confirmed) — same feedback as local.
	_touch.show_remote_hit_confirmed(27.0, false, false)
	assert_eq(_touch.damage_numbers.active_count(), 1, "remote hit shows a number")
	assert_true(_touch._hitmarker.visible, "remote hit shows the hitmarker")


func test_crosshair_morphs_to_x_and_pulses_on_hit() -> void:
	# Patrick 2026-12-17: "+" becomes X/star on hit, pulses, settles back.
	assert_eq(_touch._crosshair.morph, 0.0, "idle crosshair is +")
	_touch._on_hit_confirmed(34.0, false, false)
	_touch._crosshair._process(0.08) # past the 0.07 morph snap
	assert_true(_touch._crosshair.is_morphed(), "crosshair morphed to X/star on hit")
	_touch._process(0.35) # pulse life over -> clear_hit
	_touch._crosshair._process(0.08)
	assert_eq(_touch._crosshair.morph, 0.0, "crosshair settles back to +")
	assert_eq(_touch._crosshair.scale, Vector2.ONE, "scale settles back")


# --- 2. Per-scope sensitivity ---

func test_per_scope_sensitivity_applied_to_look() -> void:
	var ctx := _make_rig()
	var rig: Node3D = ctx["rig"]
	var combat: PlayerCombat = ctx["combat"]
	var s := _settings()
	_touch.apply_feel_settings(s)
	_touch.look_sensitivity = 1.0
	# Hipfire: standard 1.0 x camera 1.2. 100 px at LOOK_SENS_RAD * 2.0 gain.
	combat.is_ads = false
	_touch._apply_look_delta(Vector2(100, 0), TouchUI.LOOK_SENS_RAD * 2.0)
	_step_look(ctx)
	assert_almost_eq(rig.rotation.y, -100.0 * TouchUI.LOOK_SENS_RAD * 2.0 * 1.2 * _aspect_factor(), 0.001, "hipfire uses standard x camera")
	# ADS: ads scope value (0.75) x ADS FOV compensation (0.72).
	rig.rotation = Vector3.ZERO
	combat.is_ads = true
	_touch._apply_look_delta(Vector2(100, 0), TouchUI.LOOK_SENS_RAD * 2.0)
	_step_look(ctx)
	assert_almost_eq(rig.rotation.y, -100.0 * TouchUI.LOOK_SENS_RAD * 2.0 * 1.2 * 0.75 * TouchUI.ADS_FOV_COMP * _aspect_factor(), 0.001, "ADS uses ads scope x FOV comp")
	assert_eq(_touch.current_scope_key(), "ads", "scope key is ads while ADS")
	combat.is_ads = false
	assert_eq(_touch.current_scope_key(), "standard", "scope key is standard at hipfire")


func test_firing_sensitivity_replaces_camera_while_firing() -> void:
	var ctx := _make_rig()
	var rig: Node3D = ctx["rig"]
	var s := _settings()
	_touch.apply_feel_settings(s)
	_touch.look_sensitivity = 1.0
	_touch._fire_held = true
	_touch._apply_look_delta(Vector2(100, 0), TouchUI.LOOK_SENS_RAD * 2.0)
	_step_look(ctx)
	assert_almost_eq(rig.rotation.y, -100.0 * TouchUI.LOOK_SENS_RAD * 2.0 * 0.8 * _aspect_factor(), 0.001, "firing sensitivity replaces camera while the trigger is held")
	_touch._fire_held = false
	rig.rotation = Vector3.ZERO
	_touch._apply_look_delta(Vector2(100, 0), TouchUI.LOOK_SENS_RAD * 2.0)
	_step_look(ctx)
	assert_almost_eq(rig.rotation.y, -100.0 * TouchUI.LOOK_SENS_RAD * 2.0 * 1.2 * _aspect_factor(), 0.001, "camera sensitivity returns when not firing")


func test_per_scope_sensitivity_persists_across_reload() -> void:
	var s := _settings()
	s.save(TEST_CFG)
	var loaded := TryHardsSettings.load_settings(TEST_CFG)
	assert_eq(FeelSensitivity.scope_value(loaded, "sniper"), 0.5, "sniper value survives save/load")
	assert_eq(FeelSensitivity.scope_value(loaded, "x8"), 0.35, "8x value survives save/load")
	assert_eq(FeelSensitivity.scope_value(loaded, "standard"), 1.0, "standard stays 1.0")
	assert_almost_eq(
		FeelSensitivity.multiplier(loaded, "sniper", true, false),
		0.5 * 1.2, 0.001, "reloaded sniper x camera differs from standard")
	assert_almost_eq(
		FeelSensitivity.multiplier(loaded, "standard", false, false),
		1.0 * 1.2, 0.001, "reloaded standard x camera")
	assert_true(
		FeelSensitivity.multiplier(loaded, "sniper", true, false) < FeelSensitivity.multiplier(loaded, "standard", false, false),
		"per-scope values differ per scope after reload — not one global number")


# --- 3. Gyroscope aim ---

func test_gyro_toggle_states() -> void:
	var s := _settings()
	s.gyro_mode = TryHardsSettings.GYRO_OFF
	_touch.apply_feel_settings(s)
	assert_eq(_touch.gyro_aim.mode, TryHardsSettings.GYRO_OFF, "OFF syncs from settings")
	assert_false(_touch.gyro_aim.is_active(true), "OFF: never active")
	assert_false(_touch.gyro_aim.is_active(false), "OFF: never active, hipfire too")
	s.gyro_mode = TryHardsSettings.GYRO_ADS_ONLY
	_touch.apply_feel_settings(s)
	assert_false(_touch.gyro_aim.is_active(false), "ADS-only: inactive at hipfire")
	assert_true(_touch.gyro_aim.is_active(true), "ADS-only: active while ADS")
	s.gyro_mode = TryHardsSettings.GYRO_ALL
	_touch.apply_feel_settings(s)
	assert_true(_touch.gyro_aim.is_active(false), "ALL: active at hipfire")
	assert_true(_touch.gyro_aim.is_active(true), "ALL: active while ADS")
	s.gyro_mode = TryHardsSettings.GYRO_ALL
	s.save(TEST_CFG)
	assert_eq(TryHardsSettings.load_settings(TEST_CFG).gyro_mode, TryHardsSettings.GYRO_ALL, "gyro mode persists")


func test_gyro_delta_rotates_rig_when_on() -> void:
	var ctx := _make_rig()
	var rig: Node3D = ctx["rig"]
	var s := _settings()
	s.gyro_mode = TryHardsSettings.GYRO_ALL
	s.gyro_sensitivity = 1.0
	_touch.apply_feel_settings(s)
	_touch.gyro_aim.inject_gyro(Vector3(0.5, 0.0, 0.0))
	_touch._apply_gyro_delta(STEP)
	_step_look(ctx)
	assert_true(rig.rotation.x > 0.0005, "gyro pitch moves the rig while gyro is on")
	_touch.gyro_aim.clear_simulated()
	_touch.gyro_aim.reset()


func test_gyro_delta_ignored_when_off() -> void:
	var ctx := _make_rig()
	var rig: Node3D = ctx["rig"]
	var s := _settings()
	s.gyro_mode = TryHardsSettings.GYRO_OFF
	_touch.apply_feel_settings(s)
	_touch.gyro_aim.inject_gyro(Vector3(0.5, 0.5, 0.0))
	_touch._apply_gyro_delta(STEP)
	_step_look(ctx)
	assert_eq(rig.rotation, Vector3.ZERO, "gyro off: the rig never moves")
	_touch.gyro_aim.clear_simulated()
	_touch.gyro_aim.reset()


# --- 4. Aim assist ---

func test_aim_assist_ads_only() -> void:
	var s := _settings()
	_touch.apply_feel_settings(s)
	var aim := Vector3(0, 0, -1)
	# Target 5 deg off: inside the 8 deg magnet window, outside the
	# 3 deg snap window — pure slowdown, no snap nudge.
	var target := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(5.0))
	var raw := Vector2(0.1, 0.0)
	var ads: Vector2 = _touch.assist_look_delta(aim, raw, [target], true)
	assert_almost_eq(ads.x, 0.1 * lerpf(0.5, 1.0, 5.0 / 8.0), 0.001, "ADS: look slows near a target")
	var hip: Vector2 = _touch.assist_look_delta(aim, raw, [target], false)
	assert_eq(hip, raw, "hipfire: assist never applies (ADS-only)")


func test_aim_assist_off_when_toggled_off() -> void:
	var s := _settings()
	s.aim_assist = false
	_touch.apply_feel_settings(s)
	assert_false(_touch.aim_assist.enabled, "toggle off syncs to the assist")
	var aim := Vector3(0, 0, -1)
	var target := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(2.0))
	var raw := Vector2(0.1, 0.0)
	assert_eq(_touch.assist_look_delta(aim, raw, [target], true), raw, "toggled off: ADS delta passes through")
	s.aim_assist = true
	s.save(TEST_CFG)
	assert_true(TryHardsSettings.load_settings(TEST_CFG).aim_assist, "aim assist toggle persists")


func test_aim_assist_inert_without_target_dirs() -> void:
	# No combat.visible_target_dirs yet (Integrate step): the assist
	# passes input through unchanged instead of guessing targets.
	var ctx := _make_rig()
	var rig: Node3D = ctx["rig"]
	var s := _settings()
	_touch.apply_feel_settings(s)
	_touch.look_sensitivity = 1.0
	(ctx["combat"] as PlayerCombat).is_ads = true
	_touch._apply_look_delta(Vector2(100, 0), TouchUI.LOOK_SENS_RAD * 2.0)
	_step_look(ctx)
	assert_almost_eq(rig.rotation.y, -100.0 * TouchUI.LOOK_SENS_RAD * 2.0 * 1.2 * 0.75 * TouchUI.ADS_FOV_COMP * _aspect_factor(), 0.001, "no target dirs: look is the plain per-scope value")


# --- 5. Custom HUD layout ---

func test_hud_layout_move_and_resize_persist() -> void:
	var s := _settings()
	_touch.apply_feel_settings(s)
	assert_true(_touch.move_hud_button("FIRE", Vector2(100, -100)), "FIRE moves")
	assert_eq(_touch.hud_layout.button_rect("FIRE")["pos"], Vector2(100, -100), "override records the new position")
	assert_true(_touch.resize_hud_button("FIRE", 1.5), "FIRE resizes")
	var btn: Button = _touch._hud_buttons["FIRE"]
	assert_almost_eq(btn.size.x, 200.0 * 1.5 * _touch._scale, 0.01, "button grows to 1.5x")
	assert_almost_eq(btn.size.y, 200.0 * 1.5 * _touch._scale, 0.01, "button grows to 1.5x")
	assert_false(_touch.move_hud_button("NOPE", Vector2.ZERO), "unknown buttons are refused")
	# Persist: save the layout dict, reload, same rect.
	s.hud_layout = _touch.hud_layout.to_dict()
	s.save(TEST_CFG)
	var loaded := TryHardsSettings.load_settings(TEST_CFG)
	var rect: Dictionary = FeelHudLayout.from_dict(loaded.hud_layout).button_rect("FIRE")
	assert_eq(rect["pos"], Vector2(100, -100), "moved position survives save/load")
	assert_almost_eq(float(rect["size"].x), 300.0, 0.01, "resized size survives save/load")


func test_hud_layout_applies_on_rebuild() -> void:
	var s := _settings()
	s.hud_layout = {"JUMP": {"pos": [0.0, 0.0], "scale": 1.0, "opacity": 0.5}}
	_touch.apply_feel_settings(s) # rebuilds the HUD from the override
	var btn: Button = _touch._hud_buttons["JUMP"]
	assert_eq(btn.modulate.a, 0.5, "saved opacity applies on rebuild")
	_touch.settings = null # detach: reset's save is a no-op, the real settings file is untouched
	_touch.reset_hud_layout()
	assert_false(_touch.hud_layout.has_override("JUMP"), "reset drops the override")
	assert_eq(_touch.hud_layout.button_rect("JUMP")["pos"], Vector2(540.0, -360.0), "reset restores the default position")


func test_hud_edit_mode_shows_done_button() -> void:
	_touch.set_hud_edit_mode(true)
	assert_true(_touch.hud_edit_mode, "edit mode is on")
	assert_not_null(_touch._edit_done_button, "DONE button appears in edit mode")
	assert_eq(_touch._edit_done_button.text, "DONE — SAVE", "DONE button is labelled")
	_touch.set_hud_edit_mode(false) # no settings attached: save is a no-op
	assert_false(_touch.hud_edit_mode, "edit mode is off")
	assert_null(_touch._edit_done_button, "DONE button is gone after edit mode")


# --- 6. Adaptive quality ---

func test_adaptive_quality_tiers() -> void:
	var aq := FeelAdaptiveQuality.new()
	assert_eq(aq.evaluate(30.0, 2, 60), 1, "30 fps on High steps down to Medium")
	assert_eq(aq.evaluate(30.0, 1, 60), 0, "30 fps on Medium steps down to Low")
	assert_eq(aq.evaluate(30.0, 0, 60), 0, "30 fps on Low stays Low (never below)")
	assert_eq(aq.evaluate(55.0, 1, 60), 1, "55 fps holds Medium (above the 45 step-down)")
	# Step-up needs 3 consecutive good windows at >= 95% of target.
	assert_eq(aq.evaluate(60.0, 0, 60), 0, "first good window: no step-up yet")
	assert_eq(aq.evaluate(60.0, 0, 60), 0, "second good window: still no step-up")
	assert_eq(aq.evaluate(60.0, 0, 60), 1, "third good window: steps up to Medium")
	assert_eq(aq.evaluate(20.0, 1, 60), 0, "one bad window steps back down at once")


func test_adaptive_quality_apply_level() -> void:
	var sun := DirectionalLight3D.new()
	add_child_autofree(sun)
	assert_eq(FeelAdaptiveQuality.apply_level(0, sun), 2, "Low returns the quarter animation rate")
	assert_almost_eq(sun.directional_shadow_max_distance, 50.0, 0.01, "Low shadow distance is 50 m")
	assert_eq(FeelAdaptiveQuality.apply_level(2, sun), 0, "High returns the full animation rate")
	assert_almost_eq(sun.directional_shadow_max_distance, 80.0, 0.01, "High shadow distance is 80 m")
	assert_eq(FeelAdaptiveQuality.apply_level(1, sun), 1, "Medium returns the half animation rate")
	assert_almost_eq(sun.directional_shadow_max_distance, 65.0, 0.01, "Medium shadow distance is 65 m")


func test_graphics_and_frame_rate_persist() -> void:
	var s := _settings()
	s.graphics = TryHardsSettings.GRAPHICS_LOW
	s.frame_rate = 30
	s.save(TEST_CFG)
	var loaded := TryHardsSettings.load_settings(TEST_CFG)
	assert_eq(loaded.graphics, TryHardsSettings.GRAPHICS_LOW, "graphics level persists")
	assert_eq(loaded.frame_rate, 30, "frame rate persists separately from graphics")


# --- 7. Settings panel controls ---

func test_settings_panel_has_hud_edit_button() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(TryHardsSettings.new(), Callable())
	panel.visible = true
	var buttons: Array[Node] = panel.find_children("*", "Button", true, false)
	var texts: Array[String] = []
	for b in buttons:
		texts.append((b as Button).text)
	assert_true(texts.has("EDIT HUD LAYOUT"), "MAIN page has the HUD layout button")


func test_settings_panel_gfx_has_assist_sliders() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.setup(TryHardsSettings.new(), Callable())
	panel.visible = true
	panel._set_page(SettingsPanel.PAGE_GFX)
	var labels: Array[Node] = panel.find_children("*", "Label", true, false)
	var texts: Array[String] = []
	for l in labels:
		texts.append((l as Label).text)
	assert_true(texts.has("ASSIST MAGNET  8.0°"), "GFX page has the magnet slider")
	assert_true(texts.has("ASSIST SLOWDOWN  0.50x"), "GFX page has the slowdown slider")
	assert_true(texts.has("ASSIST SNAP  3.0°"), "GFX page has the snap slider")
