## TTK balance (Wave 3, 2026-12-21): class-identity time-to-kill
## vs 100 HP (GameConfig.MAX_HEALTH), all shots hit, torso unless
## stated. TTK = (shots_to_kill - 1) * interval; shotguns assume
## every pellet lands (per-pellet base_damage x pellet_count).
##
## Audit that forced this: AK and MP5 both sat at 0.90 s close TTK
## (flat, no class identity) and bolt-sniper headshots dealt
## 84/90 < 100, so a sniper headshot never killed.
##
## Targets (CODM/BO6-shaped, scaled to this game's 100 HP):
##   SMG     fastest auto close (0.47-0.53 s), steep falloff:
##           slower than every AR by 30 m (0.85-1.00 s).
##   AR      mid-range anchor 0.56-0.60 s, holds to 30 m.
##   LMG     slowest auto close (0.64 s) but flat falloff + 100
##           mag: best auto TTK at 60 m, sustained identity.
##   Shotgun one-shot close (full pellets), two by 10 m, dead
##           past ~20 m.
##   Sniper  bolt headshot one-shots at every range (to 200 m);
##           chest leaves 8-12 HP. Marksman: 3 body / 2 head.
##   Pistol  viable close (0.60-0.78 s), falloff kills range.
## This supersedes the 2026-12-17 "no one-tap headshot" rule for
## bolt snipers only; every other gun's single headshot stays
## well under 100 (asserted below).
extends GutTest

const HP := 100.0

func _stk(damage: float) -> int:
	return int(ceil(HP / damage - 0.0001))

## Torso TTK at a distance, all pellets landing.
func _ttk(gun: GunData, dist_m: float) -> float:
	var per_shot := gun.damage_for(dist_m, "torso", false) \
		* float(gun.pellet_count)
	return float(_stk(per_shot) - 1) * gun.interval_secs()

func _guns_in(category: int) -> Array:
	var out: Array = []
	for kind in GunData.GUN_PATHS:
		var gun := GunData.load_for_kind(kind)
		if int(gun.category) == category:
			out.append(gun)
	return out

func test_all_17_guns_present() -> void:
	assert_eq(GunData.GUN_PATHS.size(), 17, "17 guns registered")

func test_smg_fastest_close_slowest_at_30m() -> void:
	var smgs := _guns_in(GunData.Category.SMG)
	assert_eq(smgs.size(), 4, "4 SMGs (MP5 + 3 mega)")
	for smg in smgs:
		assert_between(_ttk(smg, 0.0), 0.40, 0.55,
			"%s close TTK in SMG band" % smg.display_name)
		assert_gt(_ttk(smg, 30.0), 0.80,
			"%s falloff bites by 30m" % smg.display_name)
		for ar in _guns_in(GunData.Category.AR):
			assert_lt(_ttk(smg, 0.0), _ttk(ar, 0.0),
				"%s beats %s close" % [smg.display_name, ar.display_name])
			assert_gt(_ttk(smg, 30.0), _ttk(ar, 30.0),
				"%s loses to %s at 30m" % [smg.display_name, ar.display_name])

func test_ar_mid_range_anchor() -> void:
	var ars := _guns_in(GunData.Category.AR)
	assert_eq(ars.size(), 3, "3 ARs (AK, Mega AR, Short Carbine)")
	for ar in ars:
		assert_between(_ttk(ar, 0.0), 0.55, 0.65,
			"%s close TTK in AR band" % ar.display_name)
		assert_lte(_ttk(ar, 30.0), _ttk(ar, 0.0) + 0.16,
			"%s holds TTK to 30m" % ar.display_name)

func test_lmg_sustained_not_fastest() -> void:
	var lmgs := _guns_in(GunData.Category.LMG)
	assert_eq(lmgs.size(), 1, "1 LMG (GPMG)")
	var lmg: GunData = lmgs[0]
	assert_between(_ttk(lmg, 0.0), 0.60, 0.70, "GPMG close TTK")
	assert_gte(lmg.mag_size, 75, "GPMG sustained mag")
	for ar in _guns_in(GunData.Category.AR):
		assert_gt(_ttk(lmg, 0.0), _ttk(ar, 0.0),
			"GPMG slower than %s close" % ar.display_name)
	assert_lt(_ttk(lmg, 60.0), 0.80, "GPMG flat falloff at 60m")
	for smg in _guns_in(GunData.Category.SMG):
		assert_lt(_ttk(lmg, 60.0), _ttk(smg, 60.0),
			"GPMG beats %s at 60m" % smg.display_name)

func test_shotgun_one_shot_close_dead_far() -> void:
	var shotguns := _guns_in(GunData.Category.SHOTGUN)
	assert_eq(shotguns.size(), 3, "3 shotguns")
	for sg in shotguns:
		var close: float = sg.damage_for(0.0, "torso", false) \
			* float(sg.pellet_count)
		assert_gte(close, HP,
			"%s one-shots close, full pellets (%.0f)" % [sg.display_name, close])
		var at_10: float = sg.damage_for(10.0, "torso", false) \
			* float(sg.pellet_count)
		assert_lt(at_10, HP, "%s needs 2 shots by 10m" % sg.display_name)
		assert_gte(at_10 * 2.0, HP, "%s 2 shots kill at 10m" % sg.display_name)
		var at_25: float = sg.damage_for(25.0, "torso", false) \
			* float(sg.pellet_count)
		assert_lt(at_25, 30.0, "%s tickle at 25m" % sg.display_name)

func test_bolt_sniper_head_one_shot_every_range() -> void:
	for kind in [WeaponDefs.WeaponKind.CHASSIS_SNIPER,
			WeaponDefs.WeaponKind.WOOD_SNIPER]:
		var gun := GunData.load_for_kind(kind)
		assert_true(gun.bolt_action, gun.display_name + " bolt")
		for dist in [0.0, 30.0, 60.0, 100.0, 200.0]:
			assert_gte(gun.damage_for(dist, "head", false), HP,
				"%s head one-shots at %dm" % [gun.display_name, int(dist)])
		# Chest is NOT a one-shot: 8-12 HP left, swap/follow-up.
		assert_between(gun.damage_for(0.0, "chest", false), 80.0, 99.0,
			gun.display_name + " chest near-kill, not one-shot")
	# Armored headshot still kills close (armor_mult 0.85).
	var chassis := GunData.load_for_kind(
		WeaponDefs.WeaponKind.CHASSIS_SNIPER)
	assert_gte(chassis.damage_for(0.0, "head", true), HP,
		"chassis armored headshot kills close")

func test_marksman_three_body_two_head() -> void:
	var gun := GunData.load_for_kind(WeaponDefs.WeaponKind.BATTLE_MARKSMAN)
	assert_eq(_stk(gun.damage_for(0.0, "torso", false)), 3,
		"marksman 3 body shots")
	assert_eq(_stk(gun.damage_for(0.0, "head", false)), 2,
		"marksman 2 headshots, no one-tap")
	assert_between(_ttk(gun, 0.0), 0.35, 0.45, "marksman body TTK")

func test_no_non_sniper_one_tap_headshot() -> void:
	for kind in GunData.GUN_PATHS:
		var gun := GunData.load_for_kind(kind)
		if gun.bolt_action:
			continue
		assert_lt(gun.damage_for(0.0, "head", false), 60.0,
			"%s single headshot far from one-tap" % gun.display_name)

func test_pistols_viable_close_weak_far() -> void:
	var pistols := _guns_in(GunData.Category.PISTOL)
	assert_eq(pistols.size(), 3, "3 pistols")
	for p in pistols:
		assert_between(_ttk(p, 0.0), 0.55, 0.85,
			"%s close TTK" % p.display_name)
		assert_gt(_ttk(p, 30.0), _ttk(p, 0.0),
			"%s falloff by 30m" % p.display_name)

func test_no_flat_ttk_across_classes() -> void:
	# The audit failure: AK == MP5 == 0.90 s. Close TTKs must now
	# spread across classes.
	var ak := GunData.load_for_kind(WeaponDefs.WeaponKind.AK)
	var mp5 := GunData.load_for_kind(WeaponDefs.WeaponKind.MP5)
	assert_lt(_ttk(mp5, 0.0), _ttk(ak, 0.0) - 0.05,
		"MP5 clearly faster than AK close")
	var seen := {}
	for kind in GunData.GUN_PATHS:
		var gun := GunData.load_for_kind(kind)
		if gun.pellet_count > 1 or gun.bolt_action:
			continue
		seen[snappedf(_ttk(gun, 0.0), 0.01)] = true
	assert_gte(seen.size(), 6,
		"at least 6 distinct close TTKs among single-projectile guns")
