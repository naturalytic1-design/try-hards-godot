extends Node3D
## Reproduce Patrick bug: changing guns still holds only AK.
## Real game path: main._apply_loadout passes WeaponResource
## (tuned_resources) to CodVmVariant.set_weapon; in-game swap emits
## combat.weapon_changed which setup() connects only to _play_draw.
func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var combat := PlayerCombat.new()
	add_child(combat)
	var variant := CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(combat, null, null, cam)
	variant.set_process(false)
	print("PROBE initial using_ak=", variant._using_ak,
		" ak_vis=", variant._ak_rig.visible, " mod_vis=", variant._mod_rig.visible)
	for kind in [WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.MP5,
			WeaponDefs.WeaponKind.GLOCK, WeaponDefs.WeaponKind.COLT1911]:
		# exactly what main._apply_loadout passes
		var res: WeaponResource = WeaponResource.load_for_kind(kind)
		print("PROBE kind=", kind, " res.viewmodel_id=", res.get("viewmodel_id"),
			" weapon_id=", res.weapon_id)
		variant.set_weapon(res)
		print("PROBE  after set_weapon(WeaponResource): using_ak=", variant._using_ak,
			" weapon_id=", variant._weapon_id,
			" ak_vis=", variant._ak_rig.visible,
			" mod_vis=", variant._mod_rig.visible,
			" mod_gun=", variant._mod_rig.weapon_viewmodel_id)
	# in-game swap path: combat swap emits weapon_changed
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.MP5
	loadout.secondary_kind = WeaponDefs.WeaponKind.GLOCK
	combat.apply_loadout(loadout)
	variant.set_weapon(combat.tuned_resources[combat.current_weapon])
	print("PROBE loadout MP5 primary: combat=", combat.current_weapon,
		" using_ak=", variant._using_ak, " mod_gun=", variant._mod_rig.weapon_viewmodel_id,
		" ak_vis=", variant._ak_rig.visible, " mod_vis=", variant._mod_rig.visible)
	combat.swap_weapon()
	await get_tree().process_frame
	print("PROBE after swap_weapon: combat=", combat.current_weapon,
		" using_ak=", variant._using_ak, " mod_gun=", variant._mod_rig.weapon_viewmodel_id,
		" ak_vis=", variant._ak_rig.visible, " mod_vis=", variant._mod_rig.visible)
	get_tree().quit()
