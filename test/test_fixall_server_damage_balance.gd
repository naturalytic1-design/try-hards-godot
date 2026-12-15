## Fix-all tasks 4+6: server damage validation (client claims are
## never trusted) and the 4-gun balance pass vs 100 HP.
##
## BALANCE TABLE (100 HP, shots-to-kill body/head; falloff applied):
##   gun    base  head x  close (0 m)      30 m
##   AK     34.0  1.6     34.0/54.4  3/2   32.0/51.2  4/2
##   MP5    24.0  1.7     24.0/40.8  5/3   14.7/25.1  7/4
##   Glock  22.0  1.9     22.0/41.8  5/3   15.0/28.5  7/4
##   1911   34.0  1.7     34.0/57.8  3/2   24.8/42.1  5/3
## No gun one-tap headshots at ANY range (max head damage is the
## 1911's 57.8 at 0 m; falloff only lowers it). Before this pass the
## AK inherited GunData's silent defaults (34 x 4.0 = 136, one-tap)
## because ak47.tres stated neither field, and the 1911 did
## 34 x 3.0 = 102 (also one-tap). Body damage/STK is unchanged.
extends GutTest

var _net: TryHardsNetManager = null

func before_each() -> void:
	_net = TryHardsNetManager.new()
	add_child_autofree(_net)

func after_each() -> void:
	if _net != null:
		_net.stop_match()
		_net = null

func _stk(damage: float) -> int:
	return int(ceil(100.0 / damage - 0.0001))

# --- Task 6: balance ---

func test_balance_table_no_one_tap_headshot() -> void:
	# kind -> [base, head_mult, close body STK, close head STK,
	#          30m body STK, 30m head STK]
	var expected := {
		WeaponDefs.WeaponKind.AK: [34.0, 1.6, 3, 2, 4, 2],
		WeaponDefs.WeaponKind.MP5: [24.0, 1.7, 5, 3, 7, 4],
		WeaponDefs.WeaponKind.GLOCK: [22.0, 1.9, 5, 3, 7, 4],
		WeaponDefs.WeaponKind.COLT1911: [34.0, 1.7, 3, 2, 5, 3],
	}
	for kind in expected:
		var gun := GunData.load_for_kind(kind)
		var e: Array = expected[kind]
		assert_almost_eq(gun.base_damage, float(e[0]), 0.001,
			"%s base damage" % gun.display_name)
		assert_almost_eq(gun.headshot_mult, float(e[1]), 0.001,
			"%s headshot mult" % gun.display_name)
		assert_eq(_stk(gun.damage_for(0.0, "torso", false)), int(e[2]),
			"%s close body STK" % gun.display_name)
		assert_eq(_stk(gun.damage_for(0.0, "head", false)), int(e[3]),
			"%s close head STK" % gun.display_name)
		assert_eq(_stk(gun.damage_for(30.0, "torso", false)), int(e[4]),
			"%s 30m body STK" % gun.display_name)
		assert_eq(_stk(gun.damage_for(30.0, "head", false)), int(e[5]),
			"%s 30m head STK" % gun.display_name)
		for dist in [0.0, 5.0, 10.0, 30.0, 60.0, 100.0, 250.0]:
			assert_lt(gun.damage_for(dist, "head", false), 100.0,
				"%s headshot at %dm is not a one-tap" % [gun.display_name, int(dist)])
		gut.p("%s: base %.1f head x%.1f close %.1f/%.1f (%d/%d) 30m %.1f/%.1f (%d/%d)" % [
			gun.display_name, gun.base_damage, gun.headshot_mult,
			gun.damage_for(0.0, "torso", false), gun.damage_for(0.0, "head", false),
			_stk(gun.damage_for(0.0, "torso", false)), _stk(gun.damage_for(0.0, "head", false)),
			gun.damage_for(30.0, "torso", false), gun.damage_for(30.0, "head", false),
			_stk(gun.damage_for(30.0, "torso", false)), _stk(gun.damage_for(30.0, "head", false))])

func test_every_gun_tres_states_damage_explicitly() -> void:
	# GunData defaults must never be silently used for damage: each
	# shipped .tres states base_damage + headshot_mult in the file.
	for kind in GunData.GUN_PATHS:
		var path: String = GunData.GUN_PATHS[kind]
		var text := FileAccess.get_file_as_string(path)
		assert_true(text.contains("base_damage ="),
			"%s states base_damage explicitly" % path)
		assert_true(text.contains("headshot_mult ="),
			"%s states headshot_mult explicitly" % path)
	# And the defaults themselves are safe/loud, not the old 34 x4.
	var bare := GunData.new()
	assert_eq(bare.base_damage, 0.0, "default base_damage is 0 (validate fails loudly)")
	assert_eq(bare.headshot_mult, 1.0, "default headshot_mult is 1.0 (no silent bonus)")
	assert_true(bare.validate().has("base_damage <= 0"),
		"a gun omitting base_damage fails validation")

# --- Task 4: server validation ---

## Host with shooter peer 7 at origin and target peer 8 10 m ahead.
func _setup_duel() -> void:
	assert_eq(_net.host_match("Host"), OK, "host first")
	var shooter := _net._add_remote_player(7, "Shooter")
	var target := _net._add_remote_player(8, "Target")
	shooter.set_state_direct(Vector3.ZERO, 0.0, 0.0)
	target.set_state_direct(Vector3(0.0, 0.0, -10.0), 0.0, 0.0)
	_net._update_registry_state(7, Vector3.ZERO, 0.0, 0.0,
		WeaponDefs.WeaponKind.AK)
	_net._update_registry_state(8, Vector3(0.0, 0.0, -10.0), 0.0, 0.0,
		WeaponDefs.WeaponKind.AK)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

func _gun_claim(hit_pos: Vector3, origin := Vector3(0.0, 1.6, 0.0)) -> Dictionary:
	return {"kind": "gun", "origin": origin, "hit_position": hit_pos,
		"zone": "head"}

func _health(peer_id: int) -> float:
	return float(_net.get_player_info(peer_id)["health"])

func test_forged_max_damage_headshot_is_capped_and_downgraded() -> void:
	await _setup_duel()
	# Client claims 9999 damage + headshot; geometry is a torso hit
	# at 10 m with an AK. Server recomputes ~33.3 torso, no headshot.
	var claim := _gun_claim(Vector3(0.0, 1.2, -10.0))
	var verdict := _net.validate_damage_request(8, 9999.0, true, 7, claim, 100000)
	assert_true(bool(verdict["ok"]), "legit geometry passes: %s" % verdict["reason"])
	assert_false(bool(verdict["headshot"]),
		"claimed headshot downgraded: server ray found torso")
	var ak := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	assert_almost_eq(float(verdict["damage"]),
		ak.damage_for(Vector3(0.0, 1.6, 0.0).distance_to(Vector3(0.0, 1.2, -10.0)),
			String(verdict["zone"]), false), 0.01,
		"damage recomputed from equipped GunData + falloff, claim ignored")
	assert_lt(float(verdict["damage"]), 40.0, "forged 9999 capped to AK torso")
	var killed := _net._handle_damage_request(8, 9999.0, true, 7, claim, 100000)
	assert_false(killed, "capped hit does not kill")
	assert_almost_eq(_health(8), 100.0 - float(verdict["damage"]), 0.01,
		"health drops by the server number only")

func test_legit_headshot_applies_at_head_multiplier() -> void:
	await _setup_duel()
	var claim := _gun_claim(Vector3(0.0, 1.62, -10.0))
	var verdict := _net.validate_damage_request(8, 54.4, true, 7, claim, 100000)
	assert_true(bool(verdict["ok"]), "head geometry passes: %s" % verdict["reason"])
	assert_true(bool(verdict["headshot"]), "server ray/fallback confirms head")
	assert_gt(float(verdict["damage"]), 45.0, "head damage at 10m AK")
	assert_lt(float(verdict["damage"]), 100.0, "still not a one-tap")

func test_shot_through_wall_rejected_thin_cover_penetrates() -> void:
	await _setup_duel()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 1.0) # 1 m thick >> AK penetration 0.2
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 1.5, -5.0)
	add_child_autofree(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var claim := _gun_claim(Vector3(0.0, 1.2, -10.0))
	var verdict := _net.validate_damage_request(8, 9999.0, true, 7, claim, 100000)
	assert_false(bool(verdict["ok"]), "through-wall claim rejected")
	assert_eq(String(verdict["reason"]), "occluded_thick_cover")
	_net._handle_damage_request(8, 9999.0, true, 7, claim, 100000)
	assert_eq(_health(8), 100.0, "no damage through the wall")
	# Thin cover (0.1 m < AK penetration 0.2) penetrates at x0.6.
	box.size = Vector3(4.0, 3.0, 0.1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	verdict = _net.validate_damage_request(8, 34.0, false, 7, claim, 100000)
	assert_true(bool(verdict["ok"]),
		"thin-cover penetration passes: %s" % verdict["reason"])
	var ak := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	assert_almost_eq(float(verdict["damage"]),
		ak.damage_for(10.01, String(verdict["zone"]), false)
			* ak.penetration_damage_mult, 0.5,
		"penetrated damage reduced by penetration_damage_mult")

func test_too_far_and_forged_origin_rejected() -> void:
	await _setup_duel()
	# Target teleported 300 m away server-side: claim is out of range.
	var target := _net._players_root.get_node("8") as PlayerSync
	target.set_state_direct(Vector3(0.0, 0.0, -300.0), 0.0, 0.0)
	_net._update_registry_state(8, Vector3(0.0, 0.0, -300.0), 0.0, 0.0)
	await get_tree().physics_frame
	var verdict := _net.validate_damage_request(8, 9999.0, true, 7,
		_gun_claim(Vector3(0.0, 1.2, -300.0)), 100000)
	assert_false(bool(verdict["ok"]), "300m claim rejected")
	assert_eq(String(verdict["reason"]), "out_of_range")
	# Forged origin next to the target (shooter is at origin).
	target.set_state_direct(Vector3(0.0, 0.0, -10.0), 0.0, 0.0)
	_net._update_registry_state(8, Vector3(0.0, 0.0, -10.0), 0.0, 0.0)
	await get_tree().physics_frame
	verdict = _net.validate_damage_request(8, 9999.0, true, 7,
		_gun_claim(Vector3(0.0, 1.2, -10.0), Vector3(0.0, 1.6, -9.0)), 100000)
	assert_false(bool(verdict["ok"]), "teleported-origin claim rejected")
	assert_eq(String(verdict["reason"]), "origin_too_far_from_shooter")
	# Bare forged numbers with no geometry do nothing.
	verdict = _net.validate_damage_request(8, 9999.0, true, 7, {}, 100000)
	assert_false(bool(verdict["ok"]), "geometry-less claim rejected")
	assert_eq(_health(8), 100.0, "target untouched by all forgeries")

func test_rate_limit_per_gun_interval() -> void:
	await _setup_duel()
	var claim := _gun_claim(Vector3(0.0, 1.2, -10.0))
	_net._handle_damage_request(8, 34.0, false, 7, claim, 100000)
	var hp_after_first := _health(8)
	assert_lt(hp_after_first, 100.0, "first legit hit applies")
	# AK interval is 100 ms: a claim 10 ms later is spam.
	var verdict := _net.validate_damage_request(8, 34.0, false, 7, claim, 100010)
	assert_false(bool(verdict["ok"]), "second claim inside fire interval rejected")
	assert_eq(String(verdict["reason"]), "rate_limited")
	_net._handle_damage_request(8, 34.0, false, 7, claim, 100010)
	assert_eq(_health(8), hp_after_first, "rate-limited claim deals no damage")
	# After the interval (with jitter grace) legit fire applies again.
	_net._handle_damage_request(8, 34.0, false, 7, claim, 100150)
	assert_lt(_health(8), hp_after_first, "hit after the interval applies")

func test_equipped_gun_caps_damage_not_claimed_gun() -> void:
	await _setup_duel()
	# Server tracks the shooter holding a Glock (state/swap packet);
	# claiming AK damage still caps to Glock numbers + Glock rate.
	_net._update_registry_weapon(7, WeaponDefs.WeaponKind.GLOCK)
	var claim := _gun_claim(Vector3(0.0, 1.2, -10.0))
	claim["weapon_kind"] = WeaponDefs.WeaponKind.AK # advisory, ignored
	var verdict := _net.validate_damage_request(8, 9999.0, false, 7, claim, 100000)
	assert_true(bool(verdict["ok"]), "glock geometry passes")
	var glock := GunData.load_for_kind(WeaponDefs.WeaponKind.GLOCK)
	assert_almost_eq(float(verdict["damage"]),
		glock.damage_for(10.01, String(verdict["zone"]), false), 0.5,
		"capped to server-tracked equipped Glock")
	assert_eq(int(verdict["interval_msec"]),
		int(round(glock.interval_secs() * 1000.0)),
		"rate limit uses the equipped gun's interval")

func test_identity_dead_and_spawn_protection() -> void:
	await _setup_duel()
	var claim := _gun_claim(Vector3(0.0, 1.2, -10.0))
	# Unknown shooter (identity comes from the RPC sender; a sender
	# the server does not roster cannot deal damage).
	var verdict := _net.validate_damage_request(8, 34.0, false, 999, claim, 100000)
	assert_false(bool(verdict["ok"]), "unknown shooter rejected")
	# Direct RPC call with no sender is untrusted even with legit
	# geometry and a named shooter argument.
	var sync := _net._players_root.get_node("7") as PlayerSync
	sync._rpc_damage_request(8, 9999.0, true, 7, claim)
	assert_eq(_health(8), 100.0, "sender-less RPC applies nothing")
	# Dead target takes no further damage.
	(_net._players[8] as Dictionary)["health"] = 0.0
	verdict = _net.validate_damage_request(8, 34.0, false, 7, claim, 100000)
	assert_false(bool(verdict["ok"]), "dead target rejected")
	assert_eq(String(verdict["reason"]), "target_dead")
	(_net._players[8] as Dictionary)["health"] = 100.0
	# Spawn-protected target (real respawn flow) takes no damage.
	var mc := MatchController.new()
	add_child_autofree(mc)
	mc.add_player("8", "Target", false)
	mc.add_local_player("YOU")
	mc.start_match()
	mc.record_death("8", WeaponDefs.WeaponKind.AK)
	var remaining := 3.5
	while remaining > 0.0:
		var dt := minf(remaining, 0.1)
		mc._process(dt)
		remaining -= dt
	assert_true(mc.is_spawn_protected("8"), "respawn grants protection")
	_net.match_controller = mc
	verdict = _net.validate_damage_request(8, 34.0, false, 7, claim, 100000)
	assert_false(bool(verdict["ok"]), "spawn-protected target rejected")
	assert_eq(String(verdict["reason"]), "spawn_protected")

func test_client_cannot_heal_itself_via_health_report() -> void:
	await _setup_duel()
	(_net._players[7] as Dictionary)["health"] = 40.0
	assert_false(_net._handle_report_health(7, 100.0),
		"health report cannot heal")
	assert_eq(_health(7), 40.0)
	assert_false(_net._handle_respawned(7), "alive player cannot respawn-heal")
	assert_false(_net._handle_report_health(7, 10.0, 100000),
		"bare self-damage report with no tracked grenade is rejected")
	assert_eq(_health(7), 40.0)
	# With a server-tracked grenade in its explosion window, the
	# self-damage report applies (shooter 7 is at the origin).
	var grenade_id := _net.register_grenade_throw(7,
		Vector3(0.0, 1.4, 0.0), Vector3(0.0, 2.0, -8.0), 100000)
	assert_gt(grenade_id, 0, "throw registers with the server")
	assert_true(_net._handle_report_health(7, 10.0, 102500),
		"tracked-grenade self-damage report applies")
	assert_eq(_health(7), 10.0)
	(_net._players[7] as Dictionary)["health"] = 0.0
	assert_true(_net._handle_respawned(7), "dead player may respawn")
	assert_eq(_health(7), 100.0)

func test_melee_and_explosive_claims_bounded() -> void:
	await _setup_duel()
	var target := _net._players_root.get_node("8") as PlayerSync
	target.set_state_direct(Vector3(0.0, 0.0, -1.2), PI, 0.0)
	_net._update_registry_state(8, Vector3(0.0, 0.0, -1.2), PI, 0.0)
	await get_tree().physics_frame
	# Forged 9999 knife slash caps to the real 50 (facing the
	# attacker, so no server backstab bonus).
	var verdict := _net.validate_damage_request(8, 9999.0, false, 7,
		{"kind": "melee", "hit_position": Vector3(0.0, 1.2, -1.2),
			"melee_stab": false}, 100000)
	assert_true(bool(verdict["ok"]), "melee in reach passes: %s" % verdict["reason"])
	assert_almost_eq(float(verdict["damage"]), GameConfig.KNIFE_SLASH_DAMAGE,
		0.001, "melee damage recomputed, claim ignored")
	# A bare explosive claim (no tracked grenade) is forged: rejected.
	verdict = _net.validate_damage_request(8, 9999.0, false, 7,
		{"kind": "other", "blast_position": Vector3(0.0, 0.0, -1.2)}, 100000)
	assert_false(bool(verdict["ok"]), "untracked explosive claim rejected")
	assert_eq(String(verdict["reason"]), "untracked_grenade")
	# The same blast naming a server-tracked grenade (thrown by 7 at
	# t=100000, fuse ends 102500) caps at grenade falloff.
	var grenade_id := _net.register_grenade_throw(7,
		Vector3(0.0, 1.4, 0.0), Vector3(0.0, 2.0, -8.0), 100000)
	assert_gt(grenade_id, 0, "throw registers with the server")
	verdict = _net.validate_damage_request(8, 9999.0, false, 7,
		{"kind": "other", "blast_position": Vector3(0.0, 0.0, -1.2),
			"grenade_id": grenade_id}, 102500)
	assert_true(bool(verdict["ok"]), "tracked explosive passes: %s" % verdict["reason"])
	assert_lt(float(verdict["damage"]), GameConfig.GRENADE_DAMAGE,
		"explosive damage capped below grenade centre damage")
	assert_gt(float(verdict["damage"]), 80.0, "point-blank blast still hurts")

func test_offline_sync_path_still_applies_locally() -> void:
	# No match: bots/offline keep the direct path (report_gun_hit
	# falls back to local apply_damage).
	var s := PlayerSync.new()
	s.peer_id = 7
	s.is_local = false
	add_child_autofree(s)
	assert_false(s.report_gun_hit(30.0, false, Vector3.ZERO,
		Vector3(0.0, 1.2, -5.0), "torso"), "offline hit does not kill")
	assert_eq(s.health, 70.0, "offline damage applies locally")
	assert_true(s.apply_damage(80.0, false), "offline lethal hit kills")
	assert_eq(s.health, 0.0)
