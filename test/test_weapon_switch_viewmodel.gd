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

## Drive the back-swing to completion (0.5-0.65s at 60fps).
func _finish_swing() -> void:
	for i in 45:
		if not _variant.is_swapping():
			break
		_variant._pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)

func _assert_holding(vid: String) -> void:
	assert_eq(_variant._weapon_id, vid)
	# Mega low5k retrofit (2026-12-21): mega_ak is a modular
	# procedural class base; AK74U rig is empty-rig fallback only.
	assert_false(_variant._using_ak)
	assert_false(_variant._ak_rig.visible, "AK74U fallback hidden")
	assert_true(_variant._mod_rig.visible, "modular rig visible")
	assert_eq(_variant._mod_rig.weapon_viewmodel_id, vid)

func test_loadout_weapon_resource_equips_each_gun() -> void:
	# Exactly what main._apply_loadout passes: tuned WeaponResource.
	var cases := {
		WeaponDefs.WeaponKind.AK: "mega_ak",
		WeaponDefs.WeaponKind.MP5: "mp5a5",
		WeaponDefs.WeaponKind.GLOCK: "madson_d9",
		WeaponDefs.WeaponKind.COLT1911: "colt_1911",
		WeaponDefs.WeaponKind.MEGA_AR: "mega_ar",
		WeaponDefs.WeaponKind.SHORT_CARBINE: "short_carbine",
		WeaponDefs.WeaponKind.SERVICE_PISTOL: "service_pistol",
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
	_assert_holding("mp5a5")
	_combat.swap_weapon()
	_finish_swing()
	await wait_frames(2)
	_assert_holding("colt_1911")
	_combat.swap_weapon()
	_finish_swing()
	await wait_frames(2)
	_assert_holding("mp5a5")

func test_swap_to_ak_and_back() -> void:
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.AK
	loadout.secondary_kind = WeaponDefs.WeaponKind.GLOCK
	_combat.apply_loadout(loadout)
	_variant.set_weapon(_combat.tuned_resources[_combat.current_weapon])
	_assert_holding("mega_ak")
	_combat.swap_weapon()
	_finish_swing()
	await wait_frames(2)
	_assert_holding("madson_d9")
	_combat.swap_weapon()
	_finish_swing()
	await wait_frames(2)
	_assert_holding("mega_ak")

func test_swap_swings_from_back_fire_locked_ads_cancelled() -> void:
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.AK
	loadout.secondary_kind = WeaponDefs.WeaponKind.GLOCK
	_combat.apply_loadout(loadout)
	_variant.set_weapon(_combat.tuned_resources[_combat.current_weapon])
	_assert_holding("mega_ak")
	_variant.set_ads(true)
	_variant._pivot.set_stance(ViewmodelController.StanceState.SPRINT)
	_combat.swap_weapon()
	# Swinging: old gun still in hand, ADS cancelled, fire locked.
	assert_true(_variant.is_swapping(), "swing running")
	assert_false(_variant.is_ads(), "ADS cancelled on swap")
	assert_eq(_combat.weapon_state, PlayerCombat.WeaponState.SWAPPING)
	assert_between(_combat._draw_timer, 0.5, 0.65, "fire lock = swing duration")
	_assert_holding("mega_ak") # not changed on the spot
	# Mid-holster: gun slung UP/back over shoulder, muzzle back.
	for i in 9:
		_variant._pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
	assert_gt(_variant._pivot.position.y, _variant._pivot.hip_position.y + 0.03,
		"gun swung up over shoulder mid-swap, not down")
	# Protected centre: the arc stays right of the crosshair, so
	# pitch is capped vs the old centre-sweeping swing.
	assert_gt(_variant._pivot.rotation_degrees.x, 20.0,
		"muzzle rotated up/back over shoulder")
	assert_gt(_variant._pivot.position.x, _variant._pivot.hip_position.x + 0.08,
		"gun swung right past shoulder toward back")
	_finish_swing()
	assert_false(_variant.is_swapping(), "swing finished")
	_assert_holding("madson_d9")
	# Sprint stance respected after draw settles.
	for i in 30:
		_variant._pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
	# Sprint stance is a hip-relative offset now (was absolute,
	# which raised the gun through the protected centre).
	assert_almost_eq(_variant._pivot.rotation_degrees.y,
		_variant._pivot.hip_rotation_deg.y + 23.0, 3.0,
		"sprint stance yaw after swap")

## ONE-HAND back draw (Patrick 2026-12-13: only right hand draws;
## left hand goes DOWN as gun comes from back, comes back UP to
## hold the front as gun settles).
func test_swap_one_hand_left_drops_then_regrips_front() -> void:
	var loadout := Loadout.new()
	loadout.primary_kind = WeaponDefs.WeaponKind.MP5
	loadout.secondary_kind = WeaponDefs.WeaponKind.COLT1911
	_combat.apply_loadout(loadout)
	_variant.set_weapon(_combat.tuned_resources[_combat.current_weapon])
	_assert_holding("mp5a5")
	var rig = _variant._mod_rig
	rig.auto_advance = false
	rig.set_process(false)
	rig.force_clip("idle")
	rig.advance(0.0)
	var grip_y: float = rig.palm_rig_pos("L").y
	assert_lt(rig.palm_error_to("L", "left_support"), 0.01,
		"left hand on front grip before swap")
	_combat.swap_weapon()
	# Mid-draw (~65%): release full, left palm DOWN off the gun.
	for i in 24:
		_variant._pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
		_variant.apply_swap_left_release()
		if rig.visible:
			rig.advance(1.0 / 60.0)
	assert_true(_variant.is_swapping(), "still swinging mid-draw")
	assert_almost_eq(_variant._pivot.swap_left_release(), 1.0, 0.01,
		"left hand fully released mid-draw")
	assert_almost_eq(rig.swap_left_release, 1.0, 0.01,
		"release weight reached modular rig")
	assert_gt(rig.palm_error_to("L", "left_support"), 0.12,
		"left palm OFF front grip mid-draw (right hand only)")
	assert_lt(rig.palm_rig_pos("L").y, grip_y - 0.10,
		"left hand dropped DOWN during draw")
	# Settle: release ramps back, left rises UP to front grip.
	for i in 40:
		_variant._pivot.update_viewmodel(1.0 / 60.0, Vector2.ZERO, Vector2.ZERO, false, true)
		_variant.apply_swap_left_release()
		if rig.visible:
			rig.advance(1.0 / 60.0)
	assert_false(_variant.is_swapping(), "swing finished")
	_assert_holding("colt_1911")
	assert_almost_eq(_variant._pivot.swap_left_release(), 0.0, 0.01,
		"left hand re-gripped at settle")
	assert_lt(rig.palm_error_to("L", "left_support"), 0.01,
		"left palm back UP on front grip after settle")
