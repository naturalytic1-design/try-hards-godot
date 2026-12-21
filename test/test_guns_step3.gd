## ENGINE-SPEC §4/§10 Step 3 tests: GunData, weapon SM, shot
## pipeline, effects pooling, reload rescale, SMG export-safe loader.
extends GutTest

const AK := WeaponDefs.WeaponKind.AK
const MP5 := WeaponDefs.WeaponKind.MP5
const GLOCK := WeaponDefs.WeaponKind.GLOCK

func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	add_child_autofree(m)
	return m

func _make_combat() -> PlayerCombat:
	var c := PlayerCombat.new()
	c.movement = _make_movement()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	add_child_autofree(cam)
	c.fps_camera = cam
	add_child_autofree(c)
	return c

func _big_mag_gun(kind: int, mag: int = 500) -> GunData:
	var g := GunData.load_for_kind(kind).duplicate() as GunData
	g.mag_size = mag
	return g

func _step(c: PlayerCombat, secs: float) -> void:
	var t := 0.0
	while t < secs:
		c._process(1.0 / 60.0)
		t += 1.0 / 60.0

# --- GunData schema / migration ---

func test_gun_data_migrated_values() -> void:
	var ak := GunData.load_for_kind(AK)
	assert_eq(ak.mag_size, 30)
	assert_almost_eq(ak.base_damage, 15.0, 0.001) # TTK Wave 3 (merge 2026-12-21)
	assert_almost_eq(ak.rpm, 600.0, 0.001)
	assert_almost_eq(ak.reload_tactical_secs, 2.3, 0.001)
	assert_almost_eq(ak.reload_empty_secs, 2.9, 0.001)
	assert_eq(ak.category, GunData.Category.AR)
	var mp5 := GunData.load_for_kind(MP5)
	assert_almost_eq(mp5.rpm, 800.0, 0.001)
	assert_eq(mp5.category, GunData.Category.SMG)
	var glock := GunData.load_for_kind(GLOCK)
	assert_eq(glock.mag_size, 20)
	assert_eq(glock.default_fire_mode(), GunData.FireMode.SEMI)
	assert_eq(glock.category, GunData.Category.PISTOL)
	for kind in [AK, MP5, GLOCK]:
		var g := GunData.load_for_kind(kind)
		assert_eq(g.validate().size(), 0, "%s validates: %s" % [g.display_name, g.validate()])
		assert_not_null(g.fire_near, "%s has fire audio" % g.display_name)
		assert_eq(g.attachment_slots.size(), 6, "%s has 6 attachment slots" % g.display_name)

func test_falloff_matches_table_at_3_distances() -> void:
	var ak := GunData.load_for_kind(AK)
	# Wave 3 falloff table: full to 20m, 0.93 at 35m, 0.85 at 50m.
	assert_almost_eq(ak.damage_at(0.0), 15.0, 0.01, "0m full damage")
	assert_almost_eq(ak.damage_at(20.0), 15.0, 0.01, "20m still full")
	assert_almost_eq(ak.damage_at(45.0), 15.0 * 0.8767, 0.01, "45m anchor")
	# Zone x armor multipliers (unit-level, zone parameter).
	assert_almost_eq(ak.damage_for(0.0, "head", false), 22.5, 0.01, "head x1.5")
	assert_almost_eq(ak.damage_for(0.0, "limb", false), 15.0, 0.01, "limb x1")
	assert_almost_eq(ak.damage_for(0.0, "torso", true), 15.0 * 0.85, 0.01, "armor x0.85")
	assert_almost_eq(ak.damage_for(0.0, "head", true), 22.5 * 0.85, 0.01, "head+armor")

func test_adding_a_gun_is_data_only() -> void:
	# §0: a new .tres loads, validates and fires with no code change.
	var g := GunData.new()
	g.gun_id = "test_blaster"
	g.display_name = "Test Blaster"
	g.category = GunData.Category.LMG
	g.rpm = 750.0
	g.mag_size = 60
	g.base_damage = 18.0
	g.falloff_table = PackedVector2Array([Vector2(0, 1), Vector2(30, 0.7)])
	g.recoil_pattern_pitch_deg = PackedFloat32Array([0.2, 0.25])
	g.recoil_pattern_yaw_deg = PackedFloat32Array([0.01, -0.01])
	assert_eq(g.validate().size(), 0, "new gun validates")
	var path := "user://test_blaster.tres"
	assert_eq(ResourceSaver.save(g, path), OK)
	var loaded := GunData.load_path(path)
	assert_not_null(loaded)
	var c := _make_combat()
	c.tuned_guns[AK] = loaded
	c.ammo_in_mag = loaded.mag_size
	c.try_fire(true, true)
	assert_eq(c.ammo_in_mag, 59, "new gun fires from data alone")
	assert_eq(c.shots, 1)

# --- RPM §10 ---

func test_rpm_auto_within_2_percent() -> void:
	var c := _make_combat()
	c.tuned_guns[AK] = _big_mag_gun(AK)
	c.ammo_in_mag = 500
	var t := 0.0
	c.try_fire(true, true)
	while t < 5.0:
		c._process(1.0 / 60.0)
		c.try_fire(true, false)
		t += 1.0 / 60.0
	var measured_rpm := float(c.shots - 1) / 5.0 * 60.0 # intervals, excl. t=0 shot
	gut.p("AK auto: %d shots/5s = %.1f rpm (data 600)" % [c.shots, measured_rpm])
	assert_almost_eq(measured_rpm, 600.0, 12.0, "rpm within 2%")

func test_rpm_semi_and_burst() -> void:
	var c := _make_combat()
	c.current_weapon = GLOCK
	c.tuned_guns[GLOCK] = _big_mag_gun(GLOCK)
	c.ammo_in_mag = 500
	c.fire_mode = GunData.FireMode.SEMI
	# Held trigger, one press: exactly one shot.
	c.try_fire(true, true)
	_step(c, 1.0)
	c.try_fire(true, false)
	assert_eq(c.shots, 1, "semi held = 1 shot")
	# Pressing on cadence for 5 s: 60/0.13 = 461.5 rpm.
	c.shots = 0
	var t := 0.0
	while t < 5.0:
		c.try_fire(true, true)
		c._process(1.0 / 60.0)
		t += 1.0 / 60.0
	var semi_rpm := float(c.shots - 1) / 5.0 * 60.0
	gut.p("Glock semi: %d shots/5s = %.1f rpm (data 461.5)" % [c.shots, semi_rpm])
	assert_almost_eq(semi_rpm, 461.5, 9.3, "semi rpm within 2%")
	# Burst: one press = burst_count shots on cadence.
	var c2 := _make_combat()
	c2.tuned_guns[AK] = _big_mag_gun(AK)
	c2.ammo_in_mag = 500
	assert_true(c2.set_fire_mode(GunData.FireMode.BURST))
	c2.try_fire(true, true)
	_step(c2, 0.5)
	assert_eq(c2.shots, 3, "one burst press = 3 shots")
	_step(c2, 1.0)
	assert_eq(c2.shots, 3, "burst does not continue without re-press")

# --- Recoil pattern / spread ---

func test_recoil_pattern_deterministic_and_recovers() -> void:
	var ak := GunData.load_for_kind(AK)
	var run1: Array = []
	var run2: Array = []
	for i in 10:
		run1.append(ak.recoil_offset_for_shot(i))
		run2.append(ak.recoil_offset_for_shot(i))
	assert_eq(run1, run2, "pattern repeats identically")
	# Same seed through the pipeline = same ray.
	var ctx := {"origin": Vector3.ZERO, "basis": Basis.IDENTITY,
		"recoil_offset_deg": Vector2(1.5, 0.2), "spread_deg": 0.25,
		"seed_value": 4242, "space": null}
	var r1 := ShotPipeline.resolve_shot(ak, ctx)
	var r2 := ShotPipeline.resolve_shot(ak, ctx)
	assert_eq(r1["direction"], r2["direction"], "seeded shot ray identical")
	# Recovery: accumulated offset decays at the data rate.
	var c := _make_combat()
	c.tuned_guns[AK] = _big_mag_gun(AK)
	c.ammo_in_mag = 500
	for i in 5:
		c.try_fire(true, i == 0)
		c._process(ak.interval_secs())
	var peak: float = c._recoil_offset.length()
	assert_gt(peak, 1.0, "spray accumulated %.2f deg" % peak)
	_step(c, peak / ak.recoil_recovery_deg_per_sec + 0.1)
	assert_almost_eq(c._recoil_offset.length(), 0.0, 0.01, "recoil fully recovered")
	assert_eq(c._shot_index, 0, "spray index reset after recovery")

func test_spread_bloom_and_penalties() -> void:
	var ak := GunData.load_for_kind(AK)
	var hip := ak.spread_deg(false, false, false, false, 0.0)
	assert_almost_eq(hip, 0.25, 0.001, "hip base")
	assert_almost_eq(ak.spread_deg(false, true, false, false, 0.0), 4.5, 0.001, "moving = old spread_moving")
	assert_almost_eq(ak.spread_deg(false, false, true, false, 0.0), 9.0, 0.001, "airborne = old spread_airborne")
	assert_almost_eq(ak.spread_deg(true, false, false, false, 0.0), 0.075, 0.001, "ADS base")
	# Bloom grows per shot and recovers.
	var c := _make_combat()
	c.tuned_guns[AK] = _big_mag_gun(AK)
	c.ammo_in_mag = 500
	for i in 5:
		c.try_fire(true, i == 0)
		c._process(ak.interval_secs())
	assert_almost_eq(c._bloom_deg, 5.0 * ak.bloom_per_shot_deg, 0.001, "bloom after 5 shots")
	_step(c, 1.0)
	assert_lt(c._bloom_deg, 5.0 * ak.bloom_per_shot_deg, "bloom recovers")

# --- Reload / ammo exactness ---

func test_reload_tactical_empty_chambered_reserve() -> void:
	var c := _make_combat()
	c.ammo_in_mag = 10
	c.start_reload()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.RELOADING)
	_step(c, 2.3)
	assert_eq(c.ammo_in_mag, 30, "tactical reload restores mag")
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.READY)
	# Empty reload uses the empty time.
	c.ammo_in_mag = 0
	c.start_reload()
	_step(c, 2.3)
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.RELOADING, "empty reload still running at tactical time")
	_step(c, 0.7)
	assert_eq(c.ammo_in_mag, 30, "empty reload restores mag")
	# Chambered round + finite reserve.
	var g := _big_mag_gun(AK, 30)
	g.chambered_round = true
	g.reserve_cap = 25
	c.tuned_guns[AK] = g
	c.ammo_in_mag = 1
	c.reserve_ammo = 25
	c.start_reload()
	_step(c, 2.3)
	assert_eq(c.ammo_in_mag, 26, "chambered: 1 + 25 from reserve (mag+1 capped by reserve)")
	assert_eq(c.reserve_ammo, 0, "reserve drained exactly")
	c.ammo_in_mag = 0
	c.start_reload()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.READY, "no reserve = no reload")

func test_reload_interrupt_restores_magazine_exactly() -> void:
	var c := _make_combat()
	c.ammo_in_mag = 7
	c.start_reload()
	_step(c, 0.5) # before mag-seat (1.84 s)
	c.swap_weapon()
	assert_eq(int(c.ammo_by_weapon[AK]), 7, "swap interrupt: mag exactly as before, no free ammo")
	_step(c, 3.0)
	assert_eq(int(c.ammo_by_weapon[AK]), 7, "no late refill after interrupt")

# --- Weapon SM ---

func test_weapon_state_machine_gates() -> void:
	var c := _make_combat()
	# Reloading: fire rejected.
	c.ammo_in_mag = 5
	c.start_reload()
	c.try_fire(true, true)
	assert_eq(c.shots, 0, "no fire while RELOADING")
	_step(c, 2.3)
	# Swapping: fire rejected.
	c.swap_weapon()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.SWAPPING)
	c.try_fire(true, true)
	assert_eq(c.shots, 0, "no fire while SWAPPING")
	_step(c, 1.0)
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.READY)
	# Sprint lowers; fire rejected; sprint-out delay after.
	c.movement.state = PlayerMovement.State.SPRINT
	c._process(1.0 / 60.0)
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.SPRINTING_LOWERED)
	c.try_fire(true, true)
	assert_eq(c.shots, 0, "no fire while SPRINTING_LOWERED")
	c.movement.state = PlayerMovement.State.IDLE
	c._process(1.0 / 60.0)
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.READY)
	c.try_fire(true, true)
	assert_eq(c.shots, 0, "sprint-out time blocks immediate fire")
	_step(c, c.current_gun().sprint_out_time_secs + 0.05)
	c.try_fire(true, true)
	assert_eq(c.shots, 1, "fire after sprint-out")
	# Inspect: fire press cancels and the shot fires (§4).
	c.try_fire(false)
	_step(c, 0.2)
	c.start_inspect()
	assert_eq(c.weapon_state, PlayerCombat.WeaponState.INSPECTING)
	c.cancel_inspect()
	c.try_fire(true, true)
	assert_eq(c.shots, 2, "fire after inspect cancel")

func test_damage_dealt_signal_and_zone_pipeline() -> void:
	# Pipeline zone/armor resolution with override (Step 4 plug-in).
	var ak := GunData.load_for_kind(AK)
	var r := ShotPipeline.resolve_shot(ak, {
		"origin": Vector3.ZERO, "basis": Basis.IDENTITY,
		"spread_deg": 0.0, "seed_value": 1, "space": null})
	assert_false(bool(r["hit"]), "no space = no hit, direction still resolved")
	assert_eq(ShotPipeline.resolve_zone(null, "head"), "head")
	assert_eq(ShotPipeline.resolve_zone(null, ""), "torso")
	assert_true(ShotPipeline.resolve_armored(null, 50.0))
	assert_false(ShotPipeline.resolve_armored(null, 0.0))

func test_projectile_drop() -> void:
	var pts := ShotPipeline.projectile_points(Vector3.ZERO, Vector3.FORWARD,
		100.0, 9.8, 100.0)
	var last: Vector3 = pts[pts.size() - 1]
	gut.p("projectile 100m @100m/s drop = %.2f m" % -last.y)
	assert_lt(last.y, -4.0, "gravity drop over 100 m")
	assert_gt(last.y, -6.0, "drop matches 0.5*g*t^2 = 4.9 m")

# --- Effects pooling ---

func test_pool_no_instantiation_during_fire() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	var c := _make_combat()
	c.effects = fx
	c.tuned_guns[AK] = _big_mag_gun(AK)
	c.ammo_in_mag = 500
	var before: int = fx.allocated_nodes
	var children_before: int = fx.find_children("*", "", true, false).size()
	for i in 60:
		c.try_fire(true, i == 0)
		c._process(0.1)
		fx._process(0.1)
	assert_eq(c.shots, 60)
	assert_eq(fx.allocated_nodes, before, "allocation count flat during sustained fire")
	assert_eq(fx.find_children("*", "", true, false).size(), children_before,
		"no nodes instantiated during fire")
	var sizes := fx.pool_sizes()
	assert_gt(int(sizes["decal"]), 0, "decal pool exists")
	assert_gt(int(sizes["casing"]), 0, "casing pool exists")
	gut.p("pools: %s allocated=%d" % [sizes, fx.allocated_nodes])

# --- SMG export-safe loader (2026-12-11 bug) ---

func test_load_smg_rig_export_safe_path() -> void:
	var rig := TryHardsViewmodel.load_smg_rig()
	assert_not_null(rig, "SMG rig loads (PackedScene in export, raw GLB in source tree)")
	if rig != null:
		var meshes := rig.find_children("*", "MeshInstance3D", true, false)
		assert_eq(meshes.size(), 4, "SMG rig has 4 meshes, got %d" % meshes.size())
		var skels := rig.find_children("*", "Skeleton3D", true, false)
		assert_eq(skels.size(), 1, "one skeleton")
		assert_eq((skels[0] as Skeleton3D).get_bone_count(), 83, "83 bones")
		assert_gte((skels[0] as Skeleton3D).find_bone("PBody_058"), 0, "PBody bone present")
		var players := rig.find_children("*", "AnimationPlayer", true, false)
		assert_eq(players.size(), 1, "one animation player")
		var clips := (players[0] as AnimationPlayer).get_animation_list()
		assert_eq(clips.size(), 8, "8 clips")
		assert_not_null(rig.find_child("Object_96", true, false), "spare mag node present")
		rig.free()
	assert_true(
		ResourceLoader.exists(TryHardsViewmodel.SMG_RIG_PATH, "PackedScene")
			or FileAccess.file_exists(TryHardsViewmodel.SMG_RIG_PATH),
		"SMG rig reachable via imported PackedScene (export) or raw file (source tree)")

func test_marker_contract_and_reload_rescale() -> void:
	var vm := TryHardsViewmodel.new()
	add_child_autofree(vm)
	assert_eq(GunData.missing_markers(vm).size(), 0,
		"viewmodel carries all §4 markers: %s" % [GunData.missing_markers(vm)])
	assert_not_null(vm.eject_port, "EjectPort marker wired")
	# Reload clip rescale: 3.948 s clip -> 2.3 s data time.
	if vm._smg_active and vm._smg_player != null:
		var clip_len: float = vm._smg_player.get_animation(
			TryHardsViewmodel.SMG_CLIP_RELOAD_FAST).length
		var speed := vm.reload_clip_speed(TryHardsViewmodel.SMG_CLIP_RELOAD_FAST, 2.3)
		gut.p("Reload_fast %.3fs rescaled to 2.3s at speed %.3f" % [clip_len, speed])
		assert_almost_eq(clip_len / speed, 2.3, 0.001, "clip plays in reload window")
		vm.play_reload(2.3)
		vm.advance_smg(2.3 * 0.8) # mag-seat fraction
		var pos: float = vm._smg_player.current_animation_position
		gut.p("clip pos at mag-seat time = %.3f / %.3f (%.0f%%)" % [pos, clip_len, pos / clip_len * 100.0])
		assert_gte(pos, clip_len * 0.79, "mag-seat frame reached within reload window")
		vm.advance_smg(2.3 * 0.2 + 0.05)
		assert_false(vm._smg_player.is_playing() and
			vm._smg_player.current_animation == TryHardsViewmodel.SMG_CLIP_RELOAD_FAST,
			"reload clip finished inside window, no snap")
