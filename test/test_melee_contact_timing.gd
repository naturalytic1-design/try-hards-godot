## Melee damage timing (triage item 6): damage applies at swing
## CONTACT (FpvUpperLayers.MELEE_CONTACT_AT of the swing), never
## at swing start. Slash 0.4 s -> contact 0.168 s; stab 1.0 s ->
## 0.42 s; lunge hit waits for max(arrival 0.13 s, contact).
extends GutTest

func _fighter(pos: Vector3, yaw: float = 0.0, local: bool = false) -> PlayerCombat:
	var m := PlayerMovement.new()
	m.collision_layer = 2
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

func test_contact_delay_matches_swing_curve() -> void:
	assert_almost_eq(
		PlayerCombat.melee_contact_delay(GameConfig.KNIFE_SLASH_SECS),
		0.168, 0.001, "slash contact at 42% of 0.4 s")
	assert_almost_eq(
		PlayerCombat.melee_contact_delay(GameConfig.KNIFE_STAB_SECS),
		0.42, 0.001, "stab contact at 42% of 1.0 s")
	assert_almost_eq(FpvUpperLayers.melee_curve(
		FpvUpperLayers.MELEE_CONTACT_AT), 1.0, 0.001,
		"swing curve peaks at the contact fraction")

func test_slash_damage_waits_for_contact() -> void:
	var attacker := _fighter(Vector3.ZERO, 0.0, true)
	var victim := _fighter(Vector3(0, 0, -1.2), PI) # faces attacker
	await get_tree().physics_frame
	await get_tree().physics_frame
	attacker.knife_slash()
	assert_almost_eq(victim.health, 100.0, 0.1,
		"slash deals no damage at swing start")
	attacker._tick_pending_melee(0.1) # still in windup/strike
	assert_almost_eq(victim.health, 100.0, 0.1,
		"slash deals no damage before contact (0.1 s < 0.168 s)")
	attacker._tick_pending_melee(0.1) # crosses contact
	assert_almost_eq(victim.health,
		100.0 - GameConfig.KNIFE_SLASH_DAMAGE, 0.1,
		"slash damage lands at/after contact")

func test_stab_damage_waits_for_contact() -> void:
	var attacker := _fighter(Vector3.ZERO, 0.0, true)
	var victim := _fighter(Vector3(0, 0, -1.2), PI)
	await get_tree().physics_frame
	await get_tree().physics_frame
	attacker.knife_stab()
	assert_almost_eq(victim.health, 100.0, 0.1,
		"stab deals no damage at swing start")
	attacker._tick_pending_melee(0.4) # just before 0.42 s contact
	assert_almost_eq(victim.health, 100.0, 0.1,
		"stab deals no damage before contact")
	attacker._tick_pending_melee(0.05)
	assert_almost_eq(victim.health,
		100.0 - GameConfig.KNIFE_STAB_DAMAGE, 0.1,
		"stab damage (65) lands at/after contact")

func test_lunge_hit_waits_for_contact_not_just_arrival() -> void:
	var attacker := _fighter(Vector3.ZERO, 0.0, true)
	var victim := _fighter(Vector3(0, 0, -2.6), 0.0) # back to attacker
	await get_tree().physics_frame
	await get_tree().physics_frame
	attacker.knife_slash()
	assert_eq(attacker.lunge_count, 1, "setup: lunge pulled")
	attacker.movement.global_position = Vector3(0, 0, -1.4)
	await get_tree().physics_frame
	# Old lunge delay (0.13 s) alone must not land the hit: swing
	# contact is 0.168 s.
	attacker._tick_pending_melee(PlayerCombat.MELEE_LUNGE_HIT_DELAY_SECS)
	assert_almost_eq(victim.health, 100.0, 0.1,
		"lunge arrival before contact deals no damage")
	attacker._tick_pending_melee(0.05)
	assert_almost_eq(victim.health,
		100.0 - GameConfig.KNIFE_SLASH_DAMAGE * 2.0, 0.1,
		"lunge backstab x2 lands at contact")
