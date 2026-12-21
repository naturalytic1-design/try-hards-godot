## WZ pickup list menu (Patrick 2026-12-21): nearby drops
## sorted by distance, tap row claims that exact item, stale /
## out-of-range rows cannot claim (LAN-safe revalidation).
extends GutTest

func _combat() -> PlayerCombat:
	var c := PlayerCombat.new()
	add_child_autofree(c)
	c.global_position = Vector3.ZERO
	return c

func _weapon(kind: int, pos: Vector3) -> WeaponPickup:
	var p := WeaponPickup.new()
	p.setup(kind, 20, 60)
	add_child_autofree(p)
	p.global_position = pos
	return p

func test_collect_sorted_nearest_first_all_kinds() -> void:
	var far_gun := _weapon(WeaponDefs.WeaponKind.GPMG, Vector3(3.0, 0, 0))
	var plate := ArmourPlatePickup.new()
	add_child_autofree(plate)
	plate.global_position = Vector3(1.0, 0, 0)
	var equip := EquipmentPickup.new()
	add_child_autofree(equip)
	equip.global_position = Vector3(2.0, 0, 0)
	var near_gun := _weapon(WeaponDefs.WeaponKind.PUMP_SHOTGUN,
		Vector3(0.5, 0, 0))
	_weapon(WeaponDefs.WeaponKind.AK, Vector3(9.0, 0, 0)) # out of list range
	var entries := PickupList.collect(get_tree(), Vector3.ZERO)
	assert_eq(entries.size(), 4, "only nearby drops listed")
	assert_eq(entries[0]["node"], near_gun)
	assert_eq(entries[1]["node"], plate)
	assert_eq(entries[2]["node"], equip)
	assert_eq(entries[3]["node"], far_gun)
	assert_true(bool(entries[0]["in_range"]))
	assert_false(bool(entries[3]["in_range"]),
		"3m row shown but not tappable until closer")
	assert_true(String(entries[0]["detail"]).contains("AMMO"))

func test_tap_row_swaps_exact_gun_not_nearest() -> void:
	var c := _combat()
	c.current_weapon = WeaponDefs.WeaponKind.AK
	c.ammo_in_mag = 7
	c.reserve_ammo = 40
	_weapon(WeaponDefs.WeaponKind.MP5, Vector3(0.4, 0, 0))
	var wanted := _weapon(WeaponDefs.WeaponKind.GPMG, Vector3(1.5, 0, 0))
	var entries := PickupList.collect(get_tree(), Vector3.ZERO)
	var entry: Dictionary = {}
	for e in entries:
		if e["node"] == wanted:
			entry = e
	assert_true(PickupList.claim(entry, c))
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.GPMG,
		"tapped row wins over nearest drop")
	assert_eq(wanted.weapon_kind, WeaponDefs.WeaponKind.AK,
		"swapped-out gun drops in its place")

func test_stale_and_out_of_range_rows_cannot_claim() -> void:
	var c := _combat()
	c.current_weapon = WeaponDefs.WeaponKind.AK
	var gun := _weapon(WeaponDefs.WeaponKind.GPMG, Vector3(1.0, 0, 0))
	var entries := PickupList.collect(get_tree(), Vector3.ZERO)
	gun.global_position = Vector3(10.0, 0, 0) # moved after listing
	assert_false(PickupList.claim(entries[0], c),
		"out-of-range revalidation blocks stale row")
	assert_eq(c.current_weapon, WeaponDefs.WeaponKind.AK)
	gun.queue_free()
	await get_tree().process_frame
	assert_false(PickupList.claim(entries[0], c),
		"freed drop cannot be claimed")

func test_armour_and_equipment_rows_claim() -> void:
	var c := _combat()
	c.set_health_mode(TryHardsSettings.HEALTH_PLATES, true)
	c.plates_carried = 1
	var plate := ArmourPlatePickup.new()
	add_child_autofree(plate)
	plate.global_position = Vector3(1.5, 0, 0)
	var equip := EquipmentPickup.new()
	equip.kind = c.equipment_kind
	c.grenades = 0
	add_child_autofree(equip)
	equip.global_position = Vector3(1.8, 0, 0)
	var entries := PickupList.collect(get_tree(), Vector3.ZERO)
	assert_eq(entries.size(), 2)
	assert_true(PickupList.claim(entries[0], c))
	assert_eq(c.plates_carried, 2)
	assert_true(PickupList.claim(entries[1], c))
	assert_eq(c.grenades, 1)

func test_list_panel_builds_rows_and_hides_when_empty() -> void:
	var c := _combat()
	var list := PickupList.new()
	add_child_autofree(list)
	list.refresh(c)
	assert_false(list.visible, "no loot, no menu")
	_weapon(WeaponDefs.WeaponKind.GPMG, Vector3(1.0, 0, 0))
	_weapon(WeaponDefs.WeaponKind.MP5, Vector3(2.0, 0, 0))
	list.refresh(c)
	assert_true(list.visible)
	assert_eq(list.entry_count(), 2)
	var rows := list.find_child("Rows", true, false)
	assert_eq(rows.get_child_count(), 2, "one tappable row per drop")

func test_gun_highlight_ring_beam_rim_no_yellow() -> void:
	var p := _weapon(WeaponDefs.WeaponKind.AK, Vector3.ZERO)
	assert_not_null(p.get_node_or_null("LootRing"))
	assert_not_null(p.get_node_or_null("LootBeam"))
	assert_true(WeaponPickup.HIGHLIGHT_COLOR.g < 0.6,
		"orange accent, not yellow")
	p._rebuild_visual()
	assert_eq(p.find_children("LootRing", "", true, false).size(), 1,
		"rebuild does not stack rings")

func test_loot_scatter_tight_and_settles() -> void:
	var item := Node3D.new()
	add_child_autofree(item)
	var toss := LootToss.scatter(item, Vector3.ZERO, 0.0, 99.0)
	assert_lte(toss.target().length(), LootToss.MAX_SCATTER_M,
		"scatter clamped tight around death spot")
	toss._process(LootToss.TOSS_SECS)
	assert_almost_eq(item.global_position.x,
		LootToss.MAX_SCATTER_M, 0.001)

func test_pickup_reach_curve_and_pose() -> void:
	assert_almost_eq(FpvUpperLayers.pickup_curve(0.0), 0.0, 0.001)
	assert_gt(FpvUpperLayers.pickup_curve(0.45), 0.9)
	assert_almost_eq(FpvUpperLayers.pickup_curve(1.0), 0.0, 0.001)
	var pose := FpvUpperLayers.pose_offset(0.0, -1.0, 0.0, false, 0.45)
	assert_lt((pose["pos"] as Vector3).y, -0.05, "hand dips down")
	assert_lt((pose["pos"] as Vector3).z, -0.03, "hand reaches forward")
