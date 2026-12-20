## Phase 5 suppression / aim-punch / screen-shake tests
## (Patrick 2026-12-20): near-miss suppression with decay + spread
## penalty + crack + overlay, directional aim punch scaled by
## damage/weapon/headshot/ADS, trauma shake from explosion /
## near-miss / damage / landing with settings intensity + off.
extends GutTest

func _combat(local: bool = true) -> PlayerCombat:
	var c := PlayerCombat.new()
	c.is_local_player = local
	add_child_autofree(c)
	return c

func _movement_with_rig() -> PlayerMovement:
	var m := PlayerMovement.new()
	var rig := Node3D.new()
	rig.name = "ViewRig"
	m.add_child(rig)
	m.view_rig = rig
	add_child_autofree(m)
	return m

func test_settings_defaults_persist_and_share() -> void:
	var s := TryHardsSettings.new()
	assert_almost_eq(s.shake_intensity, 1.0, 0.001, "shake default on")
	assert_almost_eq(s.suppression_intensity, 1.0, 0.001, "suppression default on")
	s.shake_intensity = 0.0
	s.suppression_intensity = 1.5
	var path := "user://test_phase5.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_almost_eq(loaded.shake_intensity, 0.0, 0.001, "shake off persists")
	assert_almost_eq(loaded.suppression_intensity, 1.5, 0.001)
	var b := TryHardsSettings.new()
	assert_true(b.import_share_code(s.export_share_code()), "share code carries phase 5")
	assert_almost_eq(b.shake_intensity, 0.0, 0.001)
	assert_almost_eq(b.suppression_intensity, 1.5, 0.001)

func test_segment_closest_geometry() -> void:
	var near := PlayerCombat.segment_point_closest(
		Vector3(0, 1.55, 0), Vector3(0, 1.55, -20), Vector3(0.6, 1.55, -10))
	assert_almost_eq(float(near["dist"]), 0.6, 0.001)
	assert_almost_eq(float(near["t"]), 0.5, 0.001)
	var behind := PlayerCombat.segment_point_closest(
		Vector3.ZERO, Vector3(0, 0, -20), Vector3(0.3, 0, 5))
	assert_almost_eq(float(behind["t"]), 0.0, 0.001, "behind shooter clamps to muzzle")

func test_near_miss_builds_decays_and_off() -> void:
	var c := _combat()
	var added := c.register_near_miss(0.3, Vector3(0, 1.55, 5))
	assert_gt(added, 0.4, "close pass adds real suppression")
	assert_gt(c.suppression, 0.4)
	assert_eq(c.near_miss_count, 1)
	# Far pass: outside radius, nothing.
	assert_almost_eq(c.register_near_miss(3.0), 0.0, 0.001)
	# Hold then decay to zero.
	var peak := c.suppression
	c.tick_suppression(0.2)
	assert_almost_eq(c.suppression, peak, 0.001, "hold before decay")
	c.tick_suppression(1.0)
	assert_lt(c.suppression, peak, "decays after hold")
	c.tick_suppression(5.0)
	assert_almost_eq(c.suppression, 0.0, 0.001, "fully decays")
	# Settings off: no suppression at all.
	c.suppression_intensity = 0.0
	assert_almost_eq(c.register_near_miss(0.1), 0.0, 0.001, "intensity 0 = off")
	assert_almost_eq(c.suppression, 0.0, 0.001)
	c.add_suppression(0.5)
	assert_almost_eq(c.suppression, 0.0, 0.001, "explosion suppression also off")

func test_suppression_spread_penalty_ads_braces() -> void:
	var c := _combat()
	var base := c.current_spread_deg()
	c.suppression = 1.0
	assert_almost_eq(c.current_spread_deg() - base,
		PlayerCombat.SUPPRESSION_SPREAD_DEG, 0.01, "full suppression hip penalty")
	c.is_ads = true
	assert_almost_eq(c.suppression_spread_deg(),
		PlayerCombat.SUPPRESSION_SPREAD_DEG * 0.5, 0.01, "ADS braces at half")

func test_shooter_notifies_nearby_victim_not_hit_victim() -> void:
	var shooter := _combat(false)
	shooter.global_position = Vector3(0, 0, 0)
	var victim := _combat()
	victim.global_position = Vector3(0.7, 0, -10) # eye 0.7m off the line
	var far := _combat(false)
	far.global_position = Vector3(6, 0, -10)
	shooter._notify_near_misses(Vector3(0, 1.55, 0), Vector3(0, 1.55, -30), null)
	assert_gt(victim.suppression, 0.0, "nearby victim suppressed")
	assert_almost_eq(far.suppression, 0.0, 0.001, "far combatant untouched")
	assert_almost_eq(shooter.suppression, 0.0, 0.001, "shooter never self-suppresses")
	# The combatant actually hit takes damage, not near-miss.
	var hit_victim := _combat(false)
	hit_victim.global_position = Vector3(0.4, 0, -12)
	var body := CharacterBody3D.new()
	add_child_autofree(body)
	hit_victim.reparent(body)
	shooter._notify_near_misses(Vector3(0, 1.55, 0), Vector3(0, 1.55, -30), body)
	assert_almost_eq(hit_victim.suppression, 0.0, 0.001, "hit victim excluded")

func test_aim_punch_direction_weapon_ads_headshot() -> void:
	var ak := WeaponDefs.WeaponKind.AK
	var front := PlayerCombat.aim_punch_for(25.0, ak, false, false, 1.0, 0.0)
	assert_gt(front.x, 0.8, "front hit punches up")
	assert_almost_eq(front.y, 0.0, 0.001)
	var back := PlayerCombat.aim_punch_for(25.0, ak, false, false, -1.0, 0.0)
	assert_lt(back.x, -0.5, "back hit punches down")
	var right := PlayerCombat.aim_punch_for(25.0, ak, false, false, 0.0, 1.0)
	assert_lt(right.y, -0.5, "hit from right yaws away (left)")
	var left := PlayerCombat.aim_punch_for(25.0, ak, false, false, 0.0, -1.0)
	assert_gt(left.y, 0.5, "hit from left yaws away (right)")
	var ads := PlayerCombat.aim_punch_for(25.0, ak, false, true, 1.0, 0.0)
	assert_lt(ads.length(), front.length() * 0.6, "ADS braces vs hip")
	var head := PlayerCombat.aim_punch_for(25.0, ak, true, false, 1.0, 0.0)
	assert_gt(head.length(), front.length(), "headshot punches harder")
	var glock := PlayerCombat.aim_punch_for(25.0, WeaponDefs.WeaponKind.GLOCK, false, false, 1.0, 0.0)
	assert_lt(glock.length(), front.length(), "pistol punches less than rifle")
	var nade := PlayerCombat.aim_punch_for(25.0, WeaponDefs.WeaponKind.GRENADE, false, false, 1.0, 0.0)
	assert_gt(nade.length(), front.length(), "explosive punches hardest")
	var small := PlayerCombat.aim_punch_for(5.0, ak, false, false, 1.0, 0.0)
	var big := PlayerCombat.aim_punch_for(60.0, ak, false, false, 1.0, 0.0)
	assert_gt(big.length(), small.length(), "scales with damage")

func test_damage_kicks_look_and_shakes() -> void:
	var m := _movement_with_rig()
	var c := _combat()
	c.movement = m
	c.global_position = Vector3.ZERO
	var before := AudioManager.near_miss_crack_count
	c.apply_damage(25.0, false, Vector3(0, 1.55, -6), WeaponDefs.WeaponKind.AK)
	assert_gt(c.flinch_kick_deg, 0.5, "aim punch recorded")
	assert_gt(m.view_rig.rotation.x, 0.0, "front hit kicked pitch up")
	assert_gt(m.trauma, 0.0, "damage feeds screen shake")
	assert_eq(AudioManager.near_miss_crack_count, before, "damage is not a crack")
	# Near-miss crack fires for the local player.
	c.register_near_miss(0.2, Vector3(0, 1.55, -6))
	assert_eq(AudioManager.near_miss_crack_count, before + 1, "crack on near miss")

func test_trauma_shake_decays_and_intensity_off() -> void:
	var m := _movement_with_rig()
	m.add_trauma(0.8)
	assert_almost_eq(m.trauma, 0.8, 0.001)
	m.tick_shake(0.016)
	assert_true(m.shake_offset.length() > 0.0 or absf(m.shake_roll_deg) > 0.0,
		"trauma produces camera offset/roll")
	var amp1 := m.shake_offset.length() + absf(m.shake_roll_deg)
	for i in 30:
		m.tick_shake(0.05)
	assert_almost_eq(m.trauma, 0.0, 0.001, "trauma fully decays")
	assert_almost_eq(m.shake_offset.length(), 0.0, 0.001, "offset returns to zero")
	assert_almost_eq(m.shake_roll_deg, 0.0, 0.001)
	assert_gt(amp1, 0.0)
	# Slider at 0 = shake off entirely.
	m.shake_intensity = 0.0
	m.add_trauma(1.0)
	assert_almost_eq(m.trauma, 0.0, 0.001, "intensity 0 = off")
	# Half intensity halves the feed.
	m.shake_intensity = 0.5
	m.add_trauma(0.8)
	assert_almost_eq(m.trauma, 0.4, 0.001)

func test_explosion_shake_and_suppression_falloff() -> void:
	var near_c := _combat()
	near_c.movement = _movement_with_rig()
	near_c.global_position = Vector3(3, 0, 0)
	near_c.movement.global_position = Vector3(3, 0, 0)
	var far_c := _combat(false)
	far_c.movement = _movement_with_rig()
	far_c.global_position = Vector3(30, 0, 0)
	far_c.movement.global_position = Vector3(30, 0, 0)
	var g := Grenade.new()
	add_child_autofree(g)
	g.global_position = Vector3.ZERO
	g._explode()
	assert_gt(near_c.movement.trauma, 0.3, "near blast shakes hard")
	assert_gt(near_c.suppression, 0.0, "near blast suppresses")
	assert_almost_eq(far_c.movement.trauma, 0.0, 0.001, "far blast no shake")
	assert_almost_eq(far_c.suppression, 0.0, 0.001)

func test_suppression_overlay_follows_combat() -> void:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	var c := _combat()
	ui.wire_player(null, c)
	c.suppression = 0.8
	ui._tick_suppression_overlay()
	assert_gt(ui._suppression_vignette.modulate.a, 0.5, "vignette visible suppressed")
	assert_gt(ui._suppression_wash.color.a, 0.0, "blur-lite wash visible")
	c.suppression = 0.0
	ui._tick_suppression_overlay()
	assert_almost_eq(ui._suppression_vignette.modulate.a, 0.0, 0.001, "clears with decay")
