## QA probe (BUILD 10 Integrate): PLAY applies the menu's loadout to
## combat and the viewmodel. Runs as a SCENE (normal main loop, so the
## AudioManager autoload exists — a `-s` SceneTree script cannot
## compile autoload-dependent game code).
## Run:  godot --headless out/qa_probe_loadout.tscn
## Prints PASS/FAIL per check, then quits. Exit 0 always (read the
## markers); a FAIL line means the wiring is broken.
extends Node

var _failed := 0

func _check(cond: bool, label: String) -> void:
	if cond:
		print("[QA-PROBE] PASS ", label)
	else:
		_failed += 1
		print("[QA-PROBE] FAIL ", label)

func _ready() -> void:
	print("[QA-PROBE] start")
	var scene: PackedScene = load("res://main.tscn")
	var main: Node = scene.instantiate()
	add_child(main)
	print("[QA-PROBE] main ready")
	var menu: MenuController = main.get_node("MenuController") as MenuController
	var combat: PlayerCombat = main.get_node("Player/PlayerCombat") as PlayerCombat
	var viewmodel: Node = main.find_child("Viewmodel", true, false) as Node
	# The loadout the player picked in the menu: MP5 primary with an
	# extended mag, AK secondary with hollow point.
	menu.loadout.set_primary(WeaponDefs.WeaponKind.MP5)
	menu.loadout.set_secondary(WeaponDefs.WeaponKind.AK)
	menu.loadout.set_attachment(WeaponDefs.WeaponKind.MP5, "ammo", "extended_mag")
	menu.loadout.set_attachment(WeaponDefs.WeaponKind.AK, "ammo", "hollow_point")
	print("[QA-PROBE] loadout set: MP5 primary + extended mag, AK secondary + hollow point")
	menu.on_play_pressed()
	print("[QA-PROBE] play pressed")
	_check(combat.current_weapon == WeaponDefs.WeaponKind.MP5, "combat starts on the loadout primary (MP5)")
	_check(combat.previous_weapon == WeaponDefs.WeaponKind.AK, "combat secondary is the loadout secondary (AK)")
	_check(combat.ammo_in_mag == 40, "combat starts with the tuned 40-round MP5 mag (got %d)" % combat.ammo_in_mag)
	_check(is_equal_approx(combat._def()["damage"], 24.0), "MP5 damage is stock 24 (no damage attachment)")
	_check(is_equal_approx(combat._def()["reload_secs"], 2.0 * 1.08), "MP5 reload is tuned 2.0*1.08")
	_check(viewmodel != null, "viewmodel exists")
	if viewmodel != null:
		_check(viewmodel.tuned_resources.has(WeaponDefs.WeaponKind.MP5), "viewmodel holds the tuned MP5 resource")
		_check(viewmodel.tuned_resources.has(WeaponDefs.WeaponKind.AK), "viewmodel holds the tuned AK resource")
		_check(viewmodel._weapon != null and is_equal_approx(viewmodel._weapon.damage, 24.0), "viewmodel shows the tuned MP5")
	# Swap to the AK: the tuned secondary must come with it.
	print("[QA-PROBE] pre-swap viewmodel._weapon.damage=%s tuned_keys=%s connected=%s" % [str(viewmodel._weapon.damage if viewmodel._weapon != null else -1), str(viewmodel.tuned_resources.keys()), str(combat.weapon_changed.is_connected(Callable(viewmodel, "_on_combat_weapon_changed")))])
	combat.swap_weapon()
	print("[QA-PROBE] post-swap viewmodel._weapon.damage=%s" % str(viewmodel._weapon.damage if viewmodel._weapon != null else -1))
	print("[QA-PROBE] swapped")
	_check(combat.current_weapon == WeaponDefs.WeaponKind.AK, "swap goes to the AK")
	_check(combat.ammo_in_mag == 30, "swapped AK starts with a full 30-round mag (got %d)" % combat.ammo_in_mag)
	_check(is_equal_approx(combat._def()["damage"], 34.0 * 1.08), "swapped AK damage is the tuned hollow-point value")
	if viewmodel != null:
		_check(viewmodel._weapon != null and is_equal_approx(viewmodel._weapon.damage, 34.0 * 1.08), "viewmodel shows the tuned AK after the swap")
	if _failed == 0:
		print("[QA-PROBE] ALL CHECKS PASSED")
	else:
		print("[QA-PROBE] %d CHECK(S) FAILED" % _failed)
	get_tree().quit()
