## Blood Strike hit-system + gun-feel tests (Patrick 2026-12-20).
## Accumulated damage, haptics gating, directional arcs, assist
## tiers, firing-sens default, camera recoil kick/recovery, bloom
## crosshair gap.
extends GutTest

const STEP := 1.0 / 60.0

func test_accumulated_stacks_same_target() -> void:
	var dn := FeelDamageNumbers.new()
	add_child_autofree(dn)
	var l := dn.show_accumulated(Vector2(960, 470), 10.0, false, false, "bot-1")
	assert_eq(l.text, "10")
	l = dn.show_accumulated(Vector2(960, 470), 10.0, false, false, "bot-1")
	assert_eq(l.text, "20", "spray stacks into one growing number")
	l = dn.show_accumulated(Vector2(960, 470), 20.0, false, true, "bot-1")
	assert_eq(l.text, "40")
	assert_eq(dn.active_count(), 1, "one label, not a flood")
	assert_almost_eq(dn.accumulated_total(), 40.0, 0.001)

func test_accumulated_resets_on_switch_kill_and_window() -> void:
	var dn := FeelDamageNumbers.new()
	add_child_autofree(dn)
	dn.show_accumulated(Vector2.ZERO, 30.0, false, false, "bot-1")
	var l := dn.show_accumulated(Vector2.ZERO, 8.0, false, false, "bot-2")
	assert_eq(l.text, "8", "target switch resets the stack")
	l = dn.show_accumulated(Vector2.ZERO, 92.0, true, false, "bot-2")
	assert_eq(l.text, "100", "kill shows final total")
	assert_almost_eq(dn.accumulated_total(), 0.0, 0.001, "stack cleared after kill")
	dn.show_accumulated(Vector2.ZERO, 10.0, false, false, "bot-3")
	for i in int(FeelDamageNumbers.ACCUM_WINDOW_SECS / STEP) + 2:
		dn._process(STEP)
	assert_almost_eq(dn.accumulated_total(), 0.0, 0.001, "window expiry resets")
	l = dn.show_accumulated(Vector2.ZERO, 10.0, false, false, "bot-3")
	assert_eq(l.text, "10", "fresh stack after window")

func test_directional_arcs_stack_and_fade() -> void:
	var ind := DamageDirectionIndicator.new()
	add_child_autofree(ind)
	ind.show_hit(0.0, 10.0) # ahead
	ind.show_hit(PI / 2.0, 22.0) # right, heavier
	assert_eq(ind.arc_count(), 2, "crossfire shows two arcs")
	ind.show_hit(0.1, 10.0) # same bearing refreshes
	assert_eq(ind.arc_count(), 2, "same bearing refreshes, no duplicate")
	for i in int(DamageDirectionIndicator.LIFETIME_SECS / STEP) + 2:
		ind._process(STEP)
	assert_eq(ind.arc_count(), 0, "arcs fade out")
	assert_false(ind.is_showing())

func test_assist_tiers_and_firing_default() -> void:
	var s := TryHardsSettings.new()
	assert_almost_eq(s.firing_sensitivity, 0.85, 0.001,
		"firing sens defaults slightly below camera")
	assert_eq(s.aim_assist_tier, TryHardsSettings.ASSIST_BEGINNER)
	s.apply_assist_tier(TryHardsSettings.ASSIST_EXPERT)
	assert_true(s.aim_assist)
	assert_almost_eq(s.aim_assist_magnet_deg, 6.0, 0.001)
	assert_almost_eq(s.aim_assist_snap_deg, 2.0, 0.001)
	s.apply_assist_tier(TryHardsSettings.ASSIST_OFF)
	assert_false(s.aim_assist, "OFF tier disables assist")
	s.apply_assist_tier(TryHardsSettings.ASSIST_BEGINNER)
	assert_true(s.aim_assist)
	assert_almost_eq(s.aim_assist_magnet_deg, 8.0, 0.001,
		"BEGINNER = pre-tier defaults, no feel change")
	assert_true(s.haptics and s.damage_accumulated, "new toggles default on")

func test_settings_roundtrip_new_fields() -> void:
	var s := TryHardsSettings.new()
	s.haptics = false
	s.damage_accumulated = false
	s.apply_assist_tier(TryHardsSettings.ASSIST_EXPERT)
	var path := "user://test_bs_settings.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_false(loaded.haptics)
	assert_false(loaded.damage_accumulated)
	assert_eq(loaded.aim_assist_tier, TryHardsSettings.ASSIST_EXPERT)

func test_haptic_gating() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.settings = TryHardsSettings.new()
	ui._haptic(false, false)
	assert_eq(ui.last_haptic_ms, 14, "body tick")
	ui._haptic(true, false)
	assert_eq(ui.last_haptic_ms, 14, "throttled inside 50ms")
	ui._haptic_cooldown = 0.0
	ui._haptic(true, false)
	assert_eq(ui.last_haptic_ms, 28, "headshot stronger")
	ui._haptic(false, true)
	assert_eq(ui.last_haptic_ms, 45, "kill strongest, bypasses throttle")
	ui.settings.haptics = false
	ui._haptic_cooldown = 0.0
	ui._haptic(false, true)
	assert_eq(ui.last_haptic_ms, 45, "toggle off = no haptic")

func test_camera_recoil_kick_and_recovery() -> void:
	var m := PlayerMovement.new()
	var rig := Node3D.new()
	rig.name = "ViewRig"
	m.add_child(rig)
	m.view_rig = rig
	add_child_autofree(m)
	assert_true(m.add_recoil_kick(0.42, 0.05), "kick applied with view rig")
	assert_almost_eq(rad_to_deg(m._look_target.y), 0.42, 0.01,
		"camera pitches up by the pattern step")
	# Recovery: 60% comes back after the delay, 40% stays (pull-down).
	for i in 120:
		m._update_recoil_recovery(STEP)
	assert_almost_eq(rad_to_deg(m._look_target.y), 0.42 * 0.4, 0.02,
		"partial recovery leaves residual climb")
	var bare := PlayerMovement.new()
	add_child_autofree(bare)
	assert_false(bare.add_recoil_kick(0.42, 0.0),
		"no view rig = no kick (ray keeps full offset)")

func test_bloom_crosshair_gap() -> void:
	var h := Hitmarker.new()
	add_child_autofree(h)
	h.set_bloom_px(12.0)
	assert_almost_eq(h.bloom_px, 12.0, 0.001)
	h.set_bloom_px(99.0)
	assert_almost_eq(h.bloom_px, 30.0, 0.001, "gap capped")

func test_gun_kick_actually_moves_gun() -> void:
	# Patrick 2026-12-20: old impulse peaked at 0.41 deg / 6 mm.
	var c := ViewmodelController.new()
	add_child_autofree(c)
	c.add_shot_recoil(1.25) # AK scale
	var peak_pitch := 0.0
	var peak_back := 0.0
	for i in 30:
		c.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
		peak_pitch = maxf(peak_pitch, c._rot_spring.x)
		peak_back = maxf(peak_back, c._pos_spring.z)
	assert_gt(peak_pitch, 2.0, "AK kick pitches gun >2 deg, was 0.4")
	assert_gt(peak_back, 0.025, "AK kick drives gun back >25 mm, was 6")
	# Settles back near zero (spring overshoot recovery, no drift).
	for i in 120:
		c.update_viewmodel(STEP, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_lt(absf(c._rot_spring.x), 0.2, "kick recovers to rest")
	assert_lt(absf(c._pos_spring.z), 0.005, "position recovers to rest")

func test_no_yellow_box_flash() -> void:
	# Patrick 2026-12-20: solid yellow flash quad = giant yellow box.
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	var quad := fx._flash_pool[0].get_child(0) as MeshInstance3D
	var mat := quad.material_override as StandardMaterial3D
	assert_not_null(mat.albedo_texture, "flash quad carries star texture, not solid")
	assert_lt(mat.albedo_color.g, 0.65, "flash is orange, not yellow")
	assert_eq(mat.blend_mode, BaseMaterial3D.BLEND_MODE_ADD)
	var spark := fx._spark_pool[0]
	var smat := (spark.mesh as QuadMesh).material as StandardMaterial3D
	assert_not_null(smat.albedo_texture, "impact particles are soft round, not squares")
