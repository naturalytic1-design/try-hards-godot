## Mega shotguns (Patrick 2026-12-21): pump / mag / semi wired
## end to end — GunData, pellets, pump cycle, tube shell reload,
## cancel table, loadout, FPV rig profiles/grips/parts.
extends GutTest

const KINDS := [WeaponDefs.WeaponKind.PUMP_SHOTGUN,
	WeaponDefs.WeaponKind.MAG_SHOTGUN,
	WeaponDefs.WeaponKind.SEMI_SHOTGUN]
const VIDS := ["pump_shotgun", "mag_shotgun", "semi_shotgun"]


func test_gundata_registered_and_valid() -> void:
	for kind in KINDS:
		var gun := GunData.load_for_kind(kind)
		assert_not_null(gun, "kind %d" % kind)
		assert_eq(gun.category, GunData.Category.SHOTGUN)
		assert_eq(gun.validate(), [], gun.display_name)
		assert_gt(gun.pellet_count, 1, gun.display_name)
		assert_eq(gun.default_fire_mode(), GunData.FireMode.SEMI)
	var pump := GunData.load_for_kind(WeaponDefs.WeaponKind.PUMP_SHOTGUN)
	assert_eq(pump.cycle_action, "pump")
	assert_eq(pump.reload_style, "shell")
	assert_eq(GunData.load_for_kind(
		WeaponDefs.WeaponKind.SEMI_SHOTGUN).reload_style, "shell")
	assert_eq(GunData.load_for_kind(
		WeaponDefs.WeaponKind.MAG_SHOTGUN).reload_style, "mag")


func test_pellet_damage_bands() -> void:
	# Point-blank all-pellets body damage: pump one-taps, semi/mag
	# nearly; by 25 m every shotgun is a tickle (falloff identity).
	var pump := GunData.load_for_kind(WeaponDefs.WeaponKind.PUMP_SHOTGUN)
	assert_gte(pump.base_damage * pump.pellet_count, 100.0,
		"pump point-blank one-tap")
	for kind in KINDS:
		var gun := GunData.load_for_kind(kind)
		assert_lt(gun.damage_at(25.0) * gun.pellet_count, 30.0,
			gun.display_name + " 25m all-pellets")
		assert_lt(gun.damage_for(0.0, "head", false), 100.0,
			gun.display_name + " single pellet head not one-tap")


func test_resolve_pellets_deterministic_cone() -> void:
	var gun := GunData.load_for_kind(WeaponDefs.WeaponKind.PUMP_SHOTGUN)
	var ctx := {"origin": Vector3.ZERO, "basis": Basis.IDENTITY,
		"spread_deg": 0.0, "ads": false, "seed_value": 42,
		"space": null, "range_m": 100.0}
	var a := ShotPipeline.resolve_pellets(gun, ctx)
	var b := ShotPipeline.resolve_pellets(gun, ctx)
	assert_eq(a.size(), gun.pellet_count)
	var dirs := {}
	for i in a.size():
		assert_eq(a[i]["direction"], b[i]["direction"],
			"pellet %d deterministic" % i)
		dirs[str(a[i]["direction"])] = true
		# Cone: every pellet inside hip cone + state spread.
		var ang := rad_to_deg(Vector3.FORWARD.angle_to(a[i]["direction"]))
		assert_lte(ang, gun.pellet_spread_hip_deg * 1.42 + 0.01)
	assert_gt(dirs.size(), 4, "pellets actually spread")
	ctx["ads"] = true
	var ads := ShotPipeline.resolve_pellets(gun, ctx)
	var max_ang := 0.0
	for r in ads:
		max_ang = maxf(max_ang,
			rad_to_deg(Vector3.FORWARD.angle_to(r["direction"])))
	assert_lte(max_ang, gun.pellet_spread_ads_deg * 1.42 + 0.01,
		"ADS cone tighter")


func test_cancel_table_pump() -> void:
	assert_false(bool(ActionCancel.resolve("fire", ["pump"])["allowed"]),
		"fire blocked while pumping")
	assert_false(bool(ActionCancel.resolve("inspect", ["pump"])["allowed"]))
	for action in ["swap", "melee", "reload", "tac_sprint", "death"]:
		assert_true((ActionCancel.resolve(action, ["pump"])["cancels"]
			as Array).has("pump"), action + " cancels pump")
	assert_true(bool(ActionCancel.resolve("ads", ["pump"])["allowed"]),
		"ADS pump stays legal")
	assert_true(bool(ActionCancel.resolve("slide", ["pump"])["allowed"]),
		"slide pump stays legal")


func test_loadout_accepts_shotguns() -> void:
	var l := Loadout.default_loadout()
	for kind in KINDS:
		assert_true(Loadout.is_gun_kind(kind))
		assert_true(l.set_primary(kind))
		assert_eq(l.primary_kind, kind)
		assert_not_null(l.effective_gun_data(kind))
	var ui_kinds: Array = LoadoutUI.GUN_KINDS
	for kind in KINDS:
		assert_true(ui_kinds.has(kind), "loadout UI lists kind %d" % kind)
		assert_true(LoadoutUI.WEAPON_NAMES.has(kind))


func _combat_with(kind: int) -> PlayerCombat:
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	var l := Loadout.default_loadout()
	l.set_primary(kind)
	l.set_secondary(WeaponDefs.WeaponKind.GLOCK)
	combat.apply_loadout(l)
	return combat


func test_pump_cycle_after_shot() -> void:
	var combat := _combat_with(WeaponDefs.WeaponKind.PUMP_SHOTGUN)
	combat._set_weapon_state(PlayerCombat.WeaponState.READY)
	var ammo0 := combat.ammo_in_mag
	combat.try_fire(true, true)
	assert_eq(combat.ammo_in_mag, ammo0 - 1, "one shell spent")
	assert_true(combat.is_pumping(), "pump rack started")
	assert_false(combat.can_fire(), "fire locked during pump")
	combat._process(0.6)
	assert_false(combat.is_pumping(), "pump finished")
	# Melee cancels a pump in flight (table).
	combat.try_fire(true, true)
	assert_true(combat.is_pumping())
	combat.knife_slash()
	assert_false(combat.is_pumping(), "melee cancels pump")


func test_shell_reload_feeds_and_interrupts() -> void:
	var combat := _combat_with(WeaponDefs.WeaponKind.SEMI_SHOTGUN)
	combat.ammo_in_mag = 2
	combat._set_weapon_state(PlayerCombat.WeaponState.READY)
	combat.start_reload()
	assert_eq(combat.weapon_state, PlayerCombat.WeaponState.RELOADING)
	combat._process(0.51) # one shell interval (0.5 s)
	assert_eq(combat.ammo_in_mag, 3, "one shell fed")
	assert_eq(combat.weapon_state, PlayerCombat.WeaponState.RELOADING)
	# Fire interrupts the feed and shoots what is loaded.
	combat.try_fire(true, true)
	assert_eq(combat.ammo_in_mag, 2, "interrupt shot fired")
	assert_ne(combat.weapon_state, PlayerCombat.WeaponState.RELOADING)


func test_empty_pump_reload_chambers() -> void:
	var combat := _combat_with(WeaponDefs.WeaponKind.PUMP_SHOTGUN)
	combat.ammo_in_mag = 0
	combat._needs_chamber_by_weapon[combat.current_weapon] = true
	combat._set_weapon_state(PlayerCombat.WeaponState.EMPTY)
	combat.start_reload()
	# Feed the whole tube (6 x 0.55 s), then the chamber pump runs.
	for i in 40:
		combat._process(0.1)
		if combat.is_pumping():
			break
	assert_eq(combat.ammo_in_mag, 6, "tube full")
	assert_true(combat.is_pumping(), "chamber pump after empty reload")
	combat._process(0.6)
	assert_false(combat._needs_chamber(), "chambered")


func test_mag_shotgun_mag_reload() -> void:
	var combat := _combat_with(WeaponDefs.WeaponKind.MAG_SHOTGUN)
	combat.ammo_in_mag = 1
	combat._set_weapon_state(PlayerCombat.WeaponState.READY)
	combat.start_reload()
	assert_eq(combat.weapon_state, PlayerCombat.WeaponState.RELOADING)
	for i in 30:
		combat._process(0.1)
	assert_eq(combat.ammo_in_mag, 8, "magazine refilled")
	assert_false(combat.is_pumping(), "mag gun never pumps")


func test_rig_profiles_grips_and_parts() -> void:
	var rig := TryHardsFpvBsRig.new()
	add_child_autofree(rig)
	await wait_frames(3)
	assert_true(rig.active, "rig built")
	for vid in VIDS:
		assert_true(rig.set_weapon_viewmodel(vid), vid)
		assert_true(rig.pose_data_loaded, vid + " own pose JSON")
		assert_almost_eq(rig.hp_sight.y, 0.175, 0.004, vid + " sight line")
		assert_lt(rig.hp_tip.z, -0.45, vid + " muzzle forward")
		assert_lt(rig.contact_left_support.z, -0.2,
			vid + " support hand on forend")
		var entry: Dictionary = rig._weapon_roots[vid]
		var meshes := (entry["root"] as Node).find_children(
			"*", "MeshInstance3D", true, false)
		assert_gt(meshes.size(), 0, vid + " model visible meshes")
	# Moving parts exist as named nodes, reparented into the
	# mag/charge part rigs that carry the clip offsets.
	var pump_charge: Node = rig._weapon_roots["pump_shotgun"]["charge"]
	assert_not_null(pump_charge.find_child("pump", true, false),
		"pump forend part")
	var mag_mag: Node = rig._weapon_roots["mag_shotgun"]["mag"]
	assert_not_null(mag_mag.find_child("magazine", true, false),
		"box magazine part")
	var mag_charge: Node = rig._weapon_roots["mag_shotgun"]["charge"]
	assert_not_null(mag_charge.find_child("charge", true, false),
		"mag bolt part")
	var semi_charge: Node = rig._weapon_roots["semi_shotgun"]["charge"]
	assert_not_null(semi_charge.find_child("charge", true, false),
		"semi bolt part")
	# Pump clip racks the forend and the support hand rides it.
	assert_true(rig.set_weapon_viewmodel("pump_shotgun"))
	rig.force_clip("pump")
	for i in 17: # ~0.28 s: forend fully back
		rig.advance(1.0 / 60.0)
	assert_gt(rig.charge_offset.z, 0.06, "forend racked back")
	var support: Vector3 = rig._interaction_targets["left_support"]
	assert_almost_eq(support.z,
		rig.contact_left_support.z + rig.charge_offset.z, 0.02,
		"support palm rides the pump")
	for i in 30:
		rig.advance(1.0 / 60.0)
	assert_almost_eq(rig.charge_offset.z, 0.0, 0.01, "forend seated")
	# Shell reload: left palm actually reaches the loading port
	# at the feed phase (transit weight held at zero there).
	rig.force_clip("shell_reload", 1.0 / 0.55)
	for i in 17:
		rig.advance(1.0 / 60.0)
	assert_lt(rig.palm_contact_errors().y, 0.01,
		"shell feed palm on port")
	assert_gt(rig.clip_length("shell_reload"), 0.0)
	assert_gt(rig.clip_length("inspect"), 0.0)
	assert_gt(rig.clip_length("draw"), 0.0)


func test_glb_tris_under_5k_and_markers() -> void:
	for vid in VIDS:
		var prof := TryHardsFpvBsRig.weapon_profile(vid)
		var scene: Node3D = TryHardsViewmodel.load_glb_scene(prof["path"])
		assert_not_null(scene, vid)
		var tris := 0
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			for surf in mesh.get_surface_count():
				tris += mesh.surface_get_arrays(surf)[Mesh.ARRAY_INDEX].size() / 3
		assert_lt(tris, 5000, vid + " under 5k tris (%d)" % tris)
		assert_eq(GunData.missing_markers(scene), [],
			vid + " marker contract")
		scene.queue_free()
