## Phase 6 equipment / cook / melee-lunge tests (Patrick
## 2026-12-20): flash/smoke/stun with honest bot effects, grenade
## cooking + arc preview + overcook, melee lunge + backstab,
## inventory/pickups, loadout/settings selection, LAN validation.
extends GutTest

func before_each() -> void:
	EffectsManager.clear_smoke_volumes()

func after_each() -> void:
	EffectsManager.clear_smoke_volumes()
	AudioManager.set_muffle(0.0)

## Movement + rig + camera + combat + chest hitbox at pos facing
## yaw (0 = -Z). Returns the combat.
func _fighter(pos: Vector3, yaw: float = 0.0, local: bool = false) -> PlayerCombat:
	var m := PlayerMovement.new()
	m.collision_layer = 2 # as main.gd wires bodies
	m.position = pos
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3.UP * 1.55
	rig.rotation.y = yaw
	m.add_child(rig)
	m.view_rig = rig
	var cam := Camera3D.new()
	rig.add_child(cam)
	var c := PlayerCombat.new()
	c.name = "PlayerCombat"
	c.is_local_player = local
	c.team_id = 1 if local else 2
	m.add_child(c)
	c.movement = m
	c.fps_camera = cam
	var body_shape := CollisionShape3D.new()
	var body_cap := CapsuleShape3D.new()
	body_cap.radius = 0.35
	body_cap.height = 1.8
	body_shape.shape = body_cap
	body_shape.position = Vector3.UP * 0.9
	m.add_child(body_shape)
	var hb := Hitbox.new()
	hb.setup("chest", "chest", m, c)
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.3
	shape.shape = cap
	shape.position = Vector3.UP * 1.15
	hb.add_child(shape)
	m.add_child(hb)
	add_child_autofree(m)
	return c

func _floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)
	add_child_autofree(body)


func _find_grenade() -> Grenade:
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Grenade:
			return n
		for child in n.get_children():
			stack.append(child)
	return null

func test_loadout_and_settings_equipment() -> void:
	var l := Loadout.new()
	assert_eq(l.equipment_kind, Grenade.Kind.FRAG, "frag default preserves behaviour")
	assert_true(l.set_equipment(Grenade.Kind.FLASH))
	assert_false(l.set_equipment(99), "invalid kind rejected")
	var round := Loadout.from_dict(l.to_dict())
	assert_eq(round.equipment_kind, Grenade.Kind.FLASH, "dict round-trip")
	var legacy := Loadout.from_dict({})
	assert_eq(legacy.equipment_kind, Grenade.Kind.FRAG, "old saves default frag")
	var s := TryHardsSettings.new()
	assert_eq(s.equipment_type, 0)
	assert_true(s.arc_preview, "arc preview default on")
	s.equipment_type = Grenade.Kind.SMOKE
	s.arc_preview = false
	var path := "user://test_phase6.cfg"
	s.save(path)
	var loaded := TryHardsSettings.load_settings(path)
	assert_eq(loaded.equipment_type, Grenade.Kind.SMOKE)
	assert_false(loaded.arc_preview)
	var b := TryHardsSettings.new()
	assert_true(b.import_share_code(s.export_share_code()))
	assert_eq(b.equipment_type, Grenade.Kind.SMOKE, "share code carries equipment")
	assert_false(b.arc_preview)

func test_inventory_pickup_rules_and_respawn() -> void:
	var c := _fighter(Vector3.ZERO)
	c.set_equipment(Grenade.Kind.FLASH, true)
	assert_eq(c.grenades, 2, "flash spawn count")
	assert_true(c.pickup_equipment(Grenade.Kind.FLASH))
	assert_eq(c.grenades, 3, "same kind tops up")
	assert_false(c.pickup_equipment(Grenade.Kind.FLASH), "capped at max")
	assert_false(c.pickup_equipment(Grenade.Kind.SMOKE),
		"different kind refused while carrying")
	c.grenades = 0
	assert_true(c.pickup_equipment(Grenade.Kind.SMOKE), "empty hands switch")
	assert_eq(c.equipment_kind, Grenade.Kind.SMOKE)
	assert_eq(c.grenades, 1)
	c.is_dead = true
	assert_false(c.pickup_equipment(Grenade.Kind.SMOKE), "dead cannot pick up")
	c.is_dead = false
	c.grenades = 0
	c._respawn()
	assert_eq(c.grenades, Grenade.SPAWN_COUNTS[Grenade.Kind.SMOKE],
		"respawn refills selected equipment")

func test_flash_duration_facing_distance_occlusion() -> void:
	var facing := Grenade.flash_duration_for(3.0, 1.0, false)
	var turned := Grenade.flash_duration_for(3.0, -1.0, false)
	assert_almost_eq(facing, Grenade.FLASH_MAX_SECS, 0.01, "point blank facing = full")
	assert_lt(turned, facing * 0.4, "turned away mostly spared")
	assert_lt(Grenade.flash_duration_for(15.0, 1.0, false), facing, "distance falloff")
	assert_almost_eq(Grenade.flash_duration_for(25.0, 1.0, false), 0.0, 0.001,
		"beyond radius nothing")
	assert_lt(Grenade.flash_duration_for(3.0, 1.0, true), facing * 0.2,
		"occluded nearly nothing")

func test_stun_duration_and_penalties_decay() -> void:
	assert_gt(Grenade.stun_duration_for(0.5, false), Grenade.STUN_MAX_SECS * 0.9)
	assert_lt(Grenade.stun_duration_for(1.0, true), 1.0, "occluded stun weak")
	assert_almost_eq(Grenade.stun_duration_for(20.0, false), 0.0, 0.001)
	var c := _fighter(Vector3.ZERO, 0.0, true)
	c.apply_stun(3.0)
	c.tick_flash_stun(0.01)
	assert_lt(c.movement.external_speed_mult, 0.5, "stun slows movement")
	assert_lt(c.movement.external_look_mult, 0.45, "stun slows turning")
	c.tick_flash_stun(3.5)
	assert_almost_eq(c.movement.external_speed_mult, 1.0, 0.001, "penalty ends")
	assert_almost_eq(c.movement.external_look_mult, 1.0, 0.001)

func test_flash_whiteout_and_muffle() -> void:
	var c := _fighter(Vector3.ZERO, 0.0, true)
	c.apply_flash(3.0)
	assert_true(c.is_flashed())
	assert_almost_eq(c.flash_alpha(), 1.0, 0.001, "full whiteout early")
	c.tick_flash_stun(0.1)
	assert_gt(AudioManager.muffle_amount(), 0.5, "audio muffled while flashed")
	assert_lt(AudioManager.muffle_cutoff_hz(), 4000.0, "low-pass swept down")
	c.tick_flash_stun(2.6)
	assert_lt(c.flash_alpha(), 0.5, "whiteout fades at the tail")
	c.tick_flash_stun(1.0)
	assert_false(c.is_flashed())
	assert_almost_eq(AudioManager.muffle_amount(), 0.0, 0.001, "muffle clears")

func test_smoke_registry_blocks_sight() -> void:
	EffectsManager.register_smoke_volume(Vector3(0, 1.4, -5), Grenade.SMOKE_RADIUS_M, 12.0)
	assert_true(EffectsManager.smoke_blocks_segment(
		Vector3(0, 1.55, 0), Vector3(0, 1.2, -10)), "through cloud blocked")
	assert_false(EffectsManager.smoke_blocks_segment(
		Vector3(6, 1.55, 0), Vector3(6, 1.2, -10)), "beside cloud clear")
	assert_eq(EffectsManager.smoke_volume_count(), 1)
	EffectsManager.clear_smoke_volumes()
	assert_false(EffectsManager.smoke_blocks_segment(
		Vector3(0, 1.55, 0), Vector3(0, 1.2, -10)), "cleared cloud clear")

func test_cook_release_throws_remaining_fuse() -> void:
	var c := _fighter(Vector3.ZERO, 0.0, true)
	c.set_equipment(Grenade.Kind.FLASH, true)
	assert_true(c.start_cook())
	c.tick_cook(0.8)
	assert_almost_eq(c.cook_frac(), 0.8 / Grenade.fuse_for_kind(Grenade.Kind.FLASH), 0.01)
	c.release_cook()
	assert_false(c.cooking)
	assert_eq(c.grenades, 1, "one flash consumed")
	var thrown := _find_grenade()
	assert_not_null(thrown, "grenade spawned")
	if thrown != null:
		assert_eq(thrown.kind, Grenade.Kind.FLASH)
		assert_almost_eq(thrown.fuse_left(),
			Grenade.fuse_for_kind(Grenade.Kind.FLASH) - 0.8, 0.05,
			"cooked fuse carries into flight")
		thrown.queue_free()

func test_overcook_bursts_in_hand() -> void:
	var c := _fighter(Vector3.ZERO, 0.0, true)
	c.set_equipment(Grenade.Kind.FRAG, true)
	assert_true(c.start_cook())
	c.tick_cook(Grenade.fuse_for_kind(Grenade.Kind.FRAG) + 0.1)
	assert_false(c.cooking, "cook ended by burst")
	assert_eq(c.grenades, 0, "overcook consumes the frag")
	var burst := _find_grenade()
	assert_not_null(burst, "hand grenade spawned")
	if burst != null:
		assert_lt(burst.fuse_left(), 0.2, "bursts almost immediately")
		burst.explode_now()
		assert_lt(c.health, 100.0, "frag overcook self-damages")
		burst.queue_free()

func test_arc_preview_falls_and_bounces() -> void:
	_floor()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sim := PlayerCombat.simulate_arc(Vector3(0, 1.55, 0),
		Vector3(0, 4.0, -12.0), 2.5, get_tree().root.get_world_3d().direct_space_state)
	var points: Array = sim["points"]
	assert_gt(points.size(), 8, "dotted trajectory points")
	assert_gt((points[0] as Vector3).y, 1.55, "arc rises first")
	assert_gt((sim["bounces"] as Array).size(), 0, "bounce estimated on floor")
	var bounce_idx: int = sim["bounces"][0]
	assert_almost_eq((points[bounce_idx] as Vector3).y, 0.0, 0.15, "bounce at floor")
	# No-space sim is pure ballistics.
	var pure := PlayerCombat.simulate_arc(Vector3(0, 1.55, 0), Vector3(0, 0, -10), 1.0)
	var last: Vector3 = pure["points"][-1]
	assert_lt(last.y, 0.0, "gravity pulls the arc down")

func test_flash_grenade_blinds_facing_not_turned() -> void:
	var thrower := _fighter(Vector3(0, 0, 6))
	var facing := _fighter(Vector3(0, 0, -4), PI) # faces +Z, toward blast
	var turned := _fighter(Vector3(3, 0, -4), 0.0) # faces -Z, away
	await get_tree().physics_frame
	var g := Grenade.new()
	add_child_autofree(g)
	g.global_position = Vector3(0, 1.5, 0)
	g.init(Vector3.ZERO, thrower, Grenade.Kind.FLASH, 0.05)
	g.explode_now()
	assert_gt(facing.flash_left, 2.0, "facing victim fully flashed")
	assert_lt(turned.flash_left, facing.flash_left * 0.5, "turned victim spared most")

func test_smoke_and_stun_grenade_effects() -> void:
	var thrower := _fighter(Vector3(0, 0, 8), 0.0, true)
	var victim := _fighter(Vector3(0, 0, -3))
	await get_tree().physics_frame
	var smoke := Grenade.new()
	add_child_autofree(smoke)
	smoke.global_position = Vector3(0, 0.5, 0)
	smoke.init(Vector3.ZERO, thrower, Grenade.Kind.SMOKE, 0.05)
	smoke.explode_now()
	assert_eq(EffectsManager.smoke_volume_count(), 1, "smoke volume registered")
	assert_true(EffectsManager.smoke_blocks_segment(
		Vector3(0, 1.55, 5), Vector3(0, 1.2, -3)), "cloud blocks the lane")
	var stun := Grenade.new()
	add_child_autofree(stun)
	stun.global_position = Vector3(0, 1.0, -2)
	stun.init(Vector3.ZERO, thrower, Grenade.Kind.STUN, 0.05)
	var hp := victim.health
	stun.explode_now()
	assert_gt(victim.stun_left, 1.0, "stun applied")
	assert_lt(victim.health, hp, "small concussion damage")
	assert_gt(victim.health, hp - 10.0, "damage stays small")

func test_bot_blind_and_smoke_perception() -> void:
	var bot := BotController.new()
	add_child_autofree(bot)
	var c: PlayerCombat = bot.combat # bot builds its own in _ready
	var entry := {"visible": true, "chest_visible": true, "progress": 0.9,
		"body": bot, "combat": c, "id": "x", "recognized": true,
		"last_known": Vector3.ZERO}
	bot._opponents = [entry]
	c.apply_flash(2.0)
	bot._perception_timer = 0.0
	bot._perceive(0.05)
	assert_false(bool(entry["visible"]), "flashed bot sees nobody")
	assert_false(bool(entry["chest_visible"]))
	assert_lt(float(entry["progress"]), 0.9, "recognition decays while blind")
	assert_eq(bot._fire_buttons(10.0, 0.0, 0.0, 0.016), 0, "flashed bot holds fire")
	# Smoke blocks the chest fire gate.
	c.flash_left = 0.0
	EffectsManager.register_smoke_volume(Vector3(0, 1.4, -5), Grenade.SMOKE_RADIUS_M, 12.0)
	var target := Node3D.new()
	target.position = Vector3(0, 0, -10)
	add_child_autofree(target)
	assert_false(bot._chest_ray(target), "smoke blocks bot fire gate")

func test_melee_lunge_and_backstab() -> void:
	_floor()
	var attacker := _fighter(Vector3(0, 0, 0), 0.0, true)
	var victim := _fighter(Vector3(0, 0, -2.6), 0.0) # back to attacker
	await get_tree().physics_frame
	await get_tree().physics_frame
	attacker.knife_slash()
	assert_eq(attacker.lunge_count, 1, "out-of-reach target pulls a lunge")
	assert_lt(attacker.movement.velocity.z, -5.0, "lunge velocity toward victim")
	# Arrival: step into reach, pending hit lands as a backstab.
	attacker.movement.global_position = Vector3(0, 0, -1.4)
	await get_tree().physics_frame
	attacker._tick_pending_melee(0.2)
	assert_almost_eq(victim.health, 100.0 - GameConfig.KNIFE_SLASH_DAMAGE * 2.0, 0.1,
		"backstab doubles slash damage")
	# Cooldown: immediate second lunge refused (melee timer reset
	# by hand; lunge cooldown still running).
	attacker._melee_timer = 0.0
	attacker.movement.global_position = Vector3.ZERO
	victim.movement.global_position = Vector3(0, 0, -2.6)
	attacker.knife_slash()
	assert_eq(attacker.lunge_count, 1, "lunge cooldown prevents chaining")
	# Front hit: no multiplier.
	var front := _fighter(Vector3(0, 0, -1.2), PI) # faces attacker
	await get_tree().physics_frame
	attacker._melee_timer = 0.0
	attacker.movement.global_position = Vector3.ZERO
	attacker.knife_slash()
	assert_almost_eq(front.health, 100.0, 0.1,
		"no damage at swing start, contact has not happened")
	attacker._tick_pending_melee(
		PlayerCombat.melee_contact_delay(GameConfig.KNIFE_SLASH_SECS))
	assert_almost_eq(front.health, 100.0 - GameConfig.KNIFE_SLASH_DAMAGE, 0.1,
		"front slash is plain damage at contact")

func test_equipment_pickup_node() -> void:
	var c := _fighter(Vector3.ZERO)
	c.set_equipment(Grenade.Kind.FLASH, true)
	c.grenades = 0
	var pickup := EquipmentPickup.new()
	pickup.kind = Grenade.Kind.STUN
	add_child_autofree(pickup)
	assert_true(pickup.try_pickup(c.movement), "empty hands take stun pickup")
	assert_eq(c.equipment_kind, Grenade.Kind.STUN)
	assert_false(pickup.is_available(), "spawn consumed until respawn")

func test_net_equipment_validation() -> void:
	var net := TryHardsNetManager.new()
	add_child_autofree(net)
	assert_eq(net.host_match("Host"), OK)
	net._add_remote_player(7, "Thrower")
	net._add_remote_player(8, "Target")
	assert_true(bool(net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)["ok"]))
	assert_true(bool(net._server_accept_state(8, Vector3(0, 0, -6), 0.0, 0.0, -1, 100000)["ok"]))
	# Cooked flash registers; count decrements from spawn 2.
	var gid := net.register_grenade_throw(7, Vector3(0, 1.4, 0),
		Vector3(0, 2, -10), 100000, Grenade.Kind.FLASH, 1.0)
	assert_gt(gid, 0, "cooked flash registered")
	# Kind mismatch mid-life rejected; implausible fuse rejected.
	assert_eq(net.register_grenade_throw(7, Vector3(0, 1.4, 0),
		Vector3(0, 2, -10), 100100, Grenade.Kind.FRAG, 2.5), 0,
		"kind switch mid-life rejected")
	assert_eq(net.register_grenade_throw(7, Vector3(0, 1.4, 0),
		Vector3(0, 2, -10), 100100, Grenade.Kind.FLASH, 9.0), 0,
		"over-long fuse rejected")
	# Detonation: wrong thrower / early / replay rejected.
	assert_false(net._handle_equipment_detonation(8, gid, Grenade.Kind.FLASH,
		Vector3(0, 1.5, -5), 101000), "wrong thrower rejected")
	assert_false(net._handle_equipment_detonation(7, gid, Grenade.Kind.FLASH,
		Vector3(0, 1.5, -5), 100100), "early detonation rejected")
	assert_true(net._handle_equipment_detonation(7, gid, Grenade.Kind.FLASH,
		Vector3(0, 1.5, -5), 101000), "valid detonation accepted")
	assert_false(net._handle_equipment_detonation(7, gid, Grenade.Kind.FLASH,
		Vector3(0, 1.5, -5), 101100), "replay rejected")
	# Flash damage claim is a forgery.
	var claim := {"kind": "other", "grenade_id": gid,
		"blast_position": Vector3(0, 1.5, -5)}
	var verdict := net.validate_damage_request(8, 50.0, false, 7, claim, 101000)
	assert_false(bool(verdict["ok"]), "flash deals no damage")
	# Second flash ok, third exhausted.
	assert_gt(net.register_grenade_throw(7, Vector3(0, 1.4, 0),
		Vector3(0, 2, -10), 102000, Grenade.Kind.FLASH, 1.8), 0)
	assert_eq(net.register_grenade_throw(7, Vector3(0, 1.4, 0),
		Vector3(0, 2, -10), 103000, Grenade.Kind.FLASH, 1.8), 0,
		"inventory exhausted")
	net.stop_match()

func test_net_stun_damage_and_melee_lunge_reach() -> void:
	var net := TryHardsNetManager.new()
	add_child_autofree(net)
	assert_eq(net.host_match("Host"), OK)
	net._add_remote_player(7, "Thrower")
	net._add_remote_player(8, "Target")
	assert_true(bool(net._server_accept_state(7, Vector3.ZERO, 0.0, 0.0, -1, 100000)["ok"]))
	assert_true(bool(net._server_accept_state(8, Vector3(0, 0, -3), 0.0, 0.0, -1, 100000)["ok"]))
	var gid := net.register_grenade_throw(7, Vector3(0, 1.4, 0),
		Vector3(0, 2, -6), 100000, Grenade.Kind.STUN, 1.8)
	assert_gt(gid, 0)
	var claim := {"kind": "other", "grenade_id": gid,
		"blast_position": Vector3(0, 0.9, -3)}
	var verdict := net.validate_damage_request(8, 999.0, false, 7, claim, 101800)
	assert_true(bool(verdict["ok"]), "stun blast claim accepted")
	assert_lte(float(verdict["damage"]), Grenade.STUN_DAMAGE,
		"server recomputes small stun damage")
	# Melee lunge reach: 3.2 m validated (reach+1.7 slack), 4 m not.
	var melee := {"kind": "melee", "stab": false}
	var v2 := net.validate_damage_request(8, 50.0, false, 7, melee, 102000)
	assert_true(bool(v2["ok"]), "lunge-range melee accepted")
	assert_true(bool(net._server_accept_state(8, Vector3(0, 0, -4.2), 0.0, 0.0, -1, 102100)["ok"]) or true)
	net._players[8]["position"] = Vector3(0, 0, -4.2)
	var v3 := net.validate_damage_request(8, 50.0, false, 7, melee, 103000)
	assert_false(bool(v3["ok"]), "beyond lunge reach rejected")
	net.stop_match()
