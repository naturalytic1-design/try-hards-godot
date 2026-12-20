## Phase 4 health tests (Patrick 2026-12-20): regen (default) +
## armour plates + BOTH/OFF modes, bleeding/downed/revive (bots +
## LAN server), blood decals pooled/capped, low-HP heartbeat/
## desaturation/vignette. No yellow anywhere in hit feedback.
extends GutTest

func _combat(mode: int = TryHardsSettings.HEALTH_REGEN) -> PlayerCombat:
	var c := PlayerCombat.new()
	add_child_autofree(c)
	c.set_health_mode(mode, true)
	return c

func test_default_mode_is_regen_and_persists() -> void:
	var s := TryHardsSettings.new()
	assert_eq(s.health_mode, TryHardsSettings.HEALTH_REGEN,
		"regen default: works everywhere, no inventory needed")
	s.health_mode = TryHardsSettings.HEALTH_BOTH
	var path := "user://test_phase4_health.cfg"
	s.save(path)
	assert_eq(TryHardsSettings.load_settings(path).health_mode,
		TryHardsSettings.HEALTH_BOTH)
	# Share code carries the mode too.
	var b := TryHardsSettings.new()
	assert_true(b.import_share_code(s.export_share_code()))
	assert_eq(b.health_mode, TryHardsSettings.HEALTH_BOTH)

func test_regen_delay_then_rate() -> void:
	var c := _combat()
	c.apply_damage(60.0, false, Vector3.ZERO)
	assert_almost_eq(c.health, 40.0, 0.01)
	c.tick_health(3.9)
	assert_almost_eq(c.health, 40.0, 0.01, "no regen inside the delay")
	c.tick_health(0.2) # crosses 4s delay
	var after_delay := c.health
	assert_gt(after_delay, 40.0, "regen starts after delay")
	c.tick_health(1.0)
	assert_almost_eq(c.health, after_delay + PlayerCombat.REGEN_RATE, 0.6)
	c.tick_health(10.0)
	assert_almost_eq(c.health, GameConfig.MAX_HEALTH, 0.01, "caps at full")
	# New damage restarts the delay.
	c.apply_damage(50.0, false, Vector3.ZERO)
	c.tick_health(3.0)
	assert_almost_eq(c.health, 50.0, 0.01)

func test_plates_absorb_use_pickup_and_no_regen() -> void:
	var c := _combat(TryHardsSettings.HEALTH_PLATES)
	assert_almost_eq(c.armor, PlayerCombat.PLATE_ARMOR, 0.01, "spawn armour")
	assert_eq(c.plates_carried, 2)
	c.apply_damage(30.0, false, Vector3.ZERO)
	assert_almost_eq(c.armor, 20.0, 0.01, "armour absorbs first")
	assert_almost_eq(c.health, 100.0, 0.01)
	c.apply_damage(50.0, false, Vector3.ZERO)
	assert_almost_eq(c.armor, 0.0, 0.01)
	assert_almost_eq(c.health, 70.0, 0.01, "overflow hits health")
	c.tick_health(10.0)
	assert_almost_eq(c.health, 70.0, 0.01, "PLATES mode: no regen")
	# Plate up: channel, then armour restored, inventory spent.
	assert_true(c.use_plate())
	c.tick_health(PlayerCombat.PLATE_USE_SECS - 0.1)
	assert_almost_eq(c.armor, 0.0, 0.01, "still channelling")
	c.tick_health(0.2)
	assert_almost_eq(c.armor, PlayerCombat.PLATE_ARMOR, 0.01)
	assert_eq(c.plates_carried, 1)
	# Damage interrupts the channel.
	assert_true(c.use_plate())
	c.apply_damage(5.0, false, Vector3.ZERO)
	c.tick_health(2.0)
	assert_eq(c.plates_carried, 1, "interrupted plate not consumed")
	# Pickup cap.
	c.plates_carried = PlayerCombat.MAX_PLATES_CARRIED
	assert_false(c.pickup_plate(), "carry cap")
	c.plates_carried = 0
	assert_true(c.pickup_plate())
	assert_eq(c.plates_carried, 1)

func test_both_and_off_modes() -> void:
	var both := _combat(TryHardsSettings.HEALTH_BOTH)
	assert_true(both.regen_enabled() and both.plates_enabled())
	both.armor = 0.0
	both.apply_damage(40.0, false, Vector3.ZERO)
	both.tick_health(6.0)
	assert_gt(both.health, 60.0, "BOTH regens")
	var off := _combat(TryHardsSettings.HEALTH_OFF)
	assert_false(off.regen_enabled() or off.plates_enabled())
	assert_almost_eq(off.armor, 0.0, 0.01)
	off.apply_damage(40.0, false, Vector3.ZERO)
	off.tick_health(10.0)
	assert_almost_eq(off.health, 60.0, 0.01, "OFF: no healing")
	assert_false(off.use_plate())

func test_plate_pickup_node() -> void:
	var c := _combat(TryHardsSettings.HEALTH_PLATES)
	c.plates_carried = 0
	var body := CharacterBody3D.new()
	add_child_autofree(body)
	c.reparent(body)
	var pickup := ArmourPlatePickup.new()
	add_child_autofree(pickup)
	assert_true(pickup.try_pickup(body), "walk-over grants a plate")
	assert_eq(c.plates_carried, 1)
	assert_false(pickup.is_available(), "taken until respawn")
	assert_false(pickup.try_pickup(body))
	# REGEN mode: pickup refuses (no plate inventory).
	var r := _combat(TryHardsSettings.HEALTH_REGEN)
	var body2 := CharacterBody3D.new()
	add_child_autofree(body2)
	r.reparent(body2)
	var pickup2 := ArmourPlatePickup.new()
	add_child_autofree(pickup2)
	assert_false(pickup2.try_pickup(body2))

func test_downed_bleed_revive_and_bleed_out() -> void:
	var victim := _combat()
	victim.can_be_downed = true
	victim.team_id = 1
	var medic := _combat()
	medic.team_id = 1
	medic.global_position = Vector3(1.5, 0, 0)
	var killed := victim.apply_damage(150.0, false, Vector3.ZERO)
	assert_false(killed, "downed is not a kill yet")
	assert_true(victim.is_downed)
	assert_false(victim.is_dead)
	assert_almost_eq(victim.bleed_left, PlayerCombat.BLEED_SECS, 0.01)
	# Bleed ticks down; revive channel pauses bleed and revives.
	victim.tick_health(5.0)
	assert_almost_eq(victim.bleed_left, 15.0, 0.01)
	assert_true(medic.can_revive(victim))
	var revived := false
	for i in 40:
		revived = medic.revive_tick(0.1) or revived
		victim.tick_health(0.1)
	assert_true(revived, "hold-to-revive completes")
	assert_false(victim.is_downed)
	assert_almost_eq(victim.health, PlayerCombat.REVIVE_HEALTH, 0.01)
	# Down again, nobody revives: bleed-out kills.
	victim.apply_damage(150.0, false, Vector3.ZERO)
	assert_true(victim.is_downed)
	victim.tick_health(PlayerCombat.BLEED_SECS + 1.0)
	assert_true(victim.is_dead, "bleed-out death")
	# Massive overkill = instant death, no downed.
	var v2 := _combat()
	v2.can_be_downed = true
	assert_true(v2.apply_damage(999.0, false, Vector3.ZERO))
	assert_true(v2.is_dead and not v2.is_downed)
	# Finishing damage burns bleed fast.
	var v3 := _combat()
	v3.can_be_downed = true
	v3.apply_damage(150.0, false, Vector3.ZERO)
	assert_true(v3.apply_damage(200.0, false, Vector3.ZERO), "finished")
	assert_true(v3.is_dead)
	# No reviver context (can_be_downed false): instant death as before.
	var v4 := _combat()
	assert_true(v4.apply_damage(150.0, false, Vector3.ZERO))
	assert_true(v4.is_dead)

func test_bot_medic_and_downed_crawl_think() -> void:
	var bot := BotController.new()
	add_child_autofree(bot)
	await get_tree().process_frame
	assert_true(bot.combat.is_bot_medic)
	assert_true(bot.combat.can_be_downed)
	assert_eq(bot.combat.team_id, 2)
	# Downed bot brain crawls (move frame, no fire).
	bot.combat.apply_damage(150.0, false, Vector3.ZERO)
	assert_true(bot.combat.is_downed)
	var frame := bot._health_think(0.016)
	assert_not_null(frame, "downed bot health brain owns the tick")
	assert_eq(frame.buttons & InputFrame.Btn.FIRE, 0, "downed bot cannot fire")
	# Medic bot channels USE beside a downed player.
	var bot2 := BotController.new()
	add_child_autofree(bot2)
	await get_tree().process_frame
	var player := _combat()
	player.team_id = 1
	player.can_be_downed = true
	player.global_position = bot2.global_position + Vector3(1.5, 0, 0)
	bot2.add_opponent(player, player, "local")
	player.apply_damage(150.0, false, Vector3.ZERO)
	assert_true(player.is_downed)
	var frame2 := bot2._health_think(0.016)
	assert_not_null(frame2)
	assert_true(frame2.buttons & InputFrame.Btn.USE != 0,
		"medic bot holds USE to revive the player")

func test_blood_decals_pooled_capped_dark_red() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	await get_tree().process_frame
	assert_eq(fx.pool_sizes()["blood"], EffectsManager.BLOOD_DECAL_POOL_SIZE)
	var body := Node3D.new()
	add_child_autofree(body)
	fx.blood_decal(Vector3(0, 1, 0), Vector3.FORWARD, body)
	fx.blood_decal(Vector3(0, 1, -2), Vector3.BACK) # wall
	assert_eq(fx.active_blood_decals(), 2)
	for i in 60:
		fx.blood_decal(Vector3(i, 1, 0), Vector3.UP)
	assert_lte(fx.active_blood_decals(), EffectsManager.BLOOD_DECAL_POOL_SIZE,
		"pool cap holds under spam")
	# Material is dark red, never yellow.
	var d := fx._blood_pool[0] as MeshInstance3D
	var mat := (d.mesh as QuadMesh).material as StandardMaterial3D
	var tex := mat.albedo_texture as ImageTexture
	var img := tex.get_image()
	var px := img.get_pixel(32, 32)
	assert_lt(px.g, 0.2, "no yellow/green channel in blood")
	assert_lt(px.b, 0.2)

func test_low_hp_feedback() -> void:
	var s := TryHardsSettings.new()
	var ui := TouchUI.new()
	add_child_autofree(ui)
	ui.settings = s
	var c := _combat()
	ui.combat = c
	c.health = 20.0
	var beats_before: int = AudioManager.heartbeat_count
	ui._tick_low_hp(0.016)
	assert_gt(GraphicsAAA.low_hp_desaturation(), 0.2, "desaturates at low HP")
	assert_gt(ui._lowhp_vignette.modulate.a, 0.0, "vignette pulses on")
	ui._heartbeat_left = 0.0
	ui._tick_low_hp(0.016)
	assert_gt(AudioManager.heartbeat_count, beats_before, "heartbeat plays")
	c.health = 100.0
	ui._tick_low_hp(0.016)
	assert_almost_eq(GraphicsAAA.low_hp_desaturation(), 0.0, 0.001,
		"full HP restores the grade")
	assert_almost_eq(ui._lowhp_vignette.modulate.a, 0.0, 0.001)
	# Armour HUD + USE button context.
	c.set_health_mode(TryHardsSettings.HEALTH_PLATES, true)
	s.health_mode = TryHardsSettings.HEALTH_PLATES
	ui._tick_low_hp(0.016)
	assert_true(ui._armor_bar.visible, "armour bar in plates mode")
	assert_true(ui._use_button_wanted(), "USE shown in plates mode")

func test_lan_server_health_regen_downed_revive_plates() -> void:
	var net := TryHardsNetManager.new()
	add_child_autofree(net)
	net.state = TryHardsNetManager.NetState.HOSTING
	net.health_mode = TryHardsSettings.HEALTH_BOTH
	net._players[1] = {"peer_id": 1, "name": "host", "position": Vector3.ZERO,
		"yaw": 0.0, "pitch": 0.0, "health": 100.0, "kills": 0, "team": 1,
		"armor": 50.0, "plates": 2, "downed": false, "bleed_left": 0.0,
		"last_damage_msec": -100000, "last_attacker": 0,
		"revive_progress": 0.0, "revive_by": 0, "revive_heartbeat_msec": -100000,
		"last_plate_msec": -100000}
	net._players[2] = (net._players[1] as Dictionary).duplicate()
	(net._players[2] as Dictionary)["peer_id"] = 2
	(net._players[2] as Dictionary)["position"] = Vector3(1.5, 0, 0)
	net._players[3] = (net._players[1] as Dictionary).duplicate()
	(net._players[3] as Dictionary)["peer_id"] = 3 # 3+ players: downed/revive exists
	# Armour absorbs on the server.
	assert_false(net._apply_damage_authoritative(2, 30.0, false, 1))
	assert_almost_eq(float(net._players[2]["armor"]), 20.0, 0.01)
	assert_almost_eq(float(net._players[2]["health"]), 100.0, 0.01)
	# Lethal -> downed (teammate exists), not killed.
	assert_false(net._apply_damage_authoritative(2, 150.0, false, 1))
	assert_true(bool(net._players[2]["downed"]))
	# Revive heartbeat + server channel.
	assert_true(net._handle_revive_hold(1, 2))
	for i in 40:
		net._handle_revive_hold(1, 2)
		net._tick_server_health(0.1)
	assert_false(bool(net._players[2]["downed"]), "server revive completes")
	assert_almost_eq(float(net._players[2]["health"]),
		PlayerCombat.REVIVE_HEALTH, 0.01)
	# Regen on server after delay.
	(net._players[2] as Dictionary)["last_damage_msec"] = Time.get_ticks_msec() - 10000
	net._tick_server_health(1.0)
	assert_almost_eq(float(net._players[2]["health"]),
		PlayerCombat.REVIVE_HEALTH + PlayerCombat.REGEN_RATE, 0.6)
	# Plate claim validated + granted.
	(net._players[2] as Dictionary)["armor"] = 0.0
	assert_true(net._handle_plate_used(2))
	assert_almost_eq(float(net._players[2]["armor"]), PlayerCombat.PLATE_ARMOR, 0.01)
	assert_false(net._handle_plate_used(2), "rate-limited second claim")
	# Bleed-out credits the last attacker.
	net._apply_damage_authoritative(2, 150.0, false, 1)
	assert_true(bool(net._players[2]["downed"]))
	(net._players[2] as Dictionary)["bleed_left"] = 0.05
	net._tick_server_health(0.1)
	assert_false(bool(net._players[2]["downed"]))
	assert_eq(int(net._players[1]["kills"]), 1, "bleed-out kill credited")
