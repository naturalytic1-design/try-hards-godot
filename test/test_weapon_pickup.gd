## Weapon pickup (Patrick 2026-12-21): dead player/bot drops
## gun+ammo, USE tap swaps, swapped-out gun drops in place.
## Run: godot --headless -d -s addons/gut/gut_cmdln.gd \
##   -gtest=res://test/test_weapon_pickup.gd -gexit
extends GutTest

func _combat() -> PlayerCombat:
	var c := PlayerCombat.new()
	add_child_autofree(c)
	return c

func test_pickup_swaps_gun_and_ammo() -> void:
	var c := _combat()
	c.current_weapon = WeaponDefs.WeaponKind.AK
	c.ammo_in_mag = 7
	c.reserve_ammo = 40
	var dropped := c.pickup_weapon(WeaponDefs.WeaponKind.GPMG, 55, 120)
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.GPMG)
	assert_eq(c.ammo_in_mag, 55)
	assert_eq(c.reserve_ammo, 120)
	assert_eq(int(dropped["kind"]), WeaponDefs.WeaponKind.AK)
	assert_eq(int(dropped["mag"]), 7)
	assert_eq(int(dropped["reserve"]), 40)

func test_same_kind_tops_up_reserve_no_swap() -> void:
	var c := _combat()
	c.current_weapon = WeaponDefs.WeaponKind.AK
	c.reserve_ammo = 10
	var dropped := c.pickup_weapon(WeaponDefs.WeaponKind.AK, 30, 25)
	assert_true(dropped.is_empty())
	assert_eq(c.reserve_ammo, 35)
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.AK)

func test_dead_cannot_pickup() -> void:
	var c := _combat()
	c.is_dead = true
	assert_true(c.pickup_weapon(WeaponDefs.WeaponKind.GPMG, 10, 10).is_empty())

func test_pickup_node_swap_becomes_old_gun() -> void:
	var c := _combat()
	c.current_weapon = WeaponDefs.WeaponKind.MP5
	c.ammo_in_mag = 12
	c.reserve_ammo = 30
	var p := WeaponPickup.new()
	p.setup(WeaponDefs.WeaponKind.PUMP_SHOTGUN, 4, 18)
	add_child_autofree(p)
	assert_true(p.prompt_text().contains("4/18"))
	assert_true(p.try_swap(c))
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.PUMP_SHOTGUN)
	assert_eq(c.ammo_in_mag, 4)
	assert_eq(p.weapon_kind, WeaponDefs.WeaponKind.MP5)
	assert_eq(p.ammo_in_mag, 12)
	assert_eq(p.reserve_ammo, 30)

func test_death_drops_gun_with_ammo() -> void:
	var c := _combat()
	c.current_weapon = WeaponDefs.WeaponKind.CHASSIS_SNIPER
	c.ammo_in_mag = 3
	c.reserve_ammo = 9
	c._drop_weapon_pickup()
	var drops := get_tree().get_nodes_in_group("weapon_pickups")
	assert_gt(drops.size(), 0)
	var found := false
	for d in drops:
		var p := d as WeaponPickup
		if p.weapon_kind == WeaponDefs.WeaponKind.CHASSIS_SNIPER \
				and p.ammo_in_mag == 3 and p.reserve_ammo == 9:
			found = true
		p.queue_free()
	assert_true(found, "sniper drop with 3/9 ammo on the ground")

func test_net_server_drop_and_pickup_validation() -> void:
	var net: Node = load("res://scripts/net_manager.gd").new()
	add_child_autofree(net)
	var id: int = net._server_register_drop(2,
		WeaponDefs.WeaponKind.GPMG, 999, 9999, Vector3.ZERO)
	assert_gt(id, 0)
	var drop: Dictionary = net._weapon_drops[id]
	assert_lte(int(drop["mag"]), 101, "mag clamped server-side")
	assert_true(net._server_weapon_pickup(2, id,
		WeaponDefs.WeaponKind.AK, 20, 60, Vector3.ZERO))
	assert_eq(int(net._weapon_drops[id]["kind"]),
		WeaponDefs.WeaponKind.AK)
	assert_false(net._server_weapon_pickup(2, 9999,
		WeaponDefs.WeaponKind.AK, 20, 60, Vector3.ZERO))
