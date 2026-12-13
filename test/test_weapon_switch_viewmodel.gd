## Weapon switch changes the held gun (Patrick 2026-12-13: "when I
## change the guns it still holding only the AK"). Root cause was
## two breaks: WeaponResource had no viewmodel_id, so
## CodVmVariant.set_weapon String(null)-errored and aborted before
## rig visibility changed; and weapon_changed only played draw.
## These tests drive the REAL game paths: main._apply_loadout's
## WeaponResource and combat.swap_weapon's signal.
extends GutTest

var _cam: Camera3D
var _combat: PlayerCombat
var _variant: CodVmVariant

func before_each() -> void:
	_cam = Camera3D.new()
	add_child_autofree(_cam)
	_combat = PlayerCombat.new()
	add_child_autofree(_combat)
	_variant = CodVmVariant.new()
	_cam.add_child(_variant)
	_variant.setup(_combat, null, null, _cam)
	_variant.set_process(false)
	await wait_frames(2)

func _assert_holding(vid: String) -> void:
	assert_eq(_variant._weapon_id, vid)
	if vid == "mega_ak":
		assert_true(_variant._using_ak)
		assert_true(_variant._ak_rig.visible, "AK rig visible")
		assert_false(_variant._mod_rig.visible, "modular rig hidden")
	else:
		assert_false(_variant._using_ak)
		assert_false(_variant._ak_rig.visible, "AK rig hidden")
		assert_true(_variant._mod_rig.visible, "modular rig visible")
		assert_eq(_variant._mod_rig.weapon_viewmodel_id, vid)

func test_loadout_weapon_resource_equips_each_gun() -> void:
	# Exactly what main._apply_loadout passes: tuned WeaponResource.
	var cases := {
		WeaponDefs.WeaponKind.AK: "mega_ak",
		WeaponDefs.WeaponKind.MP5: "car15",
		WeaponDefs.WeaponKind.GLOCK: "madson_d9",
		WeaponDefs.WeaponKind.COLT1911: "colt_1911",
	}
	for kind in cases:
		var res: WeaponResource = WeaponResource.load_for_kind(kind)
		assert_eq(res.viewmodel_id, cases[kind], "kind %d" % kind)
		_variant.set_weapon(res)
		_assert_holding(cases[kind])

func test_in_game_swap_changes_held_gun() -> void:
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.MP5
	loadout.secondary_kind = WeaponDefs.WeaponKind.COLT1911
	_combat.apply_loadout(loadout)
	_variant.set_weapon(_combat.tuned_resources[_combat.current_weapon])
	_assert_holding("car15")
	_combat.swap_weapon()
	await wait_frames(2)
	_assert_holding("colt_1911")
	_combat.swap_weapon()
	await wait_frames(2)
	_assert_holding("car15")

func test_swap_to_ak_and_back() -> void:
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.AK
	loadout.secondary_kind = WeaponDefs.WeaponKind.GLOCK
	_combat.apply_loadout(loadout)
	_variant.set_weapon(_combat.tuned_resources[_combat.current_weapon])
	_assert_holding("mega_ak")
	_combat.swap_weapon()
	await wait_frames(2)
	_assert_holding("madson_d9")
	_combat.swap_weapon()
	await wait_frames(2)
	_assert_holding("mega_ak")
