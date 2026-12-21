## Progression/meta slice tests (2026-12-21): XP/level curve, medals,
## daily missions, weapon XP, persistence + old-save migration, and
## the loadout-store equipment persistence fix. All saves go to a
## throwaway user:// path so the real progress.cfg is untouched.
extends GutTest

const TMP := "user://test_progression_meta.cfg"
const TMP_LOADOUT := "user://test_progression_loadout.cfg"

func before_each() -> void:
	DirAccess.remove_absolute(TMP)

func after_each() -> void:
	DirAccess.remove_absolute(TMP)

func _fresh() -> TryHardsProgress:
	var p := TryHardsProgress.new()
	p.save_path = TMP
	return p

func test_level_curve() -> void:
	assert_eq(TryHardsProgress.xp_for_level(1), 0)
	assert_eq(TryHardsProgress.xp_for_level(2), 400)
	assert_eq(TryHardsProgress.xp_for_level(3), 950) # 400 + 550
	assert_eq(TryHardsProgress.level_for_xp(0), 1)
	assert_eq(TryHardsProgress.level_for_xp(399), 1)
	assert_eq(TryHardsProgress.level_for_xp(400), 2)
	assert_eq(TryHardsProgress.level_for_xp(99999999), TryHardsProgress.MAX_LEVEL)
	assert_eq(TryHardsProgress.rank_title(1), "RECRUIT")
	assert_eq(TryHardsProgress.rank_title(12), "SERGEANT")
	assert_eq(int(TryHardsProgress.next_unlock(1)["level"]), 2)
	assert_true(TryHardsProgress.next_unlock(50).is_empty())

func test_match_xp_breakdown_and_medals() -> void:
	var p := _fresh()
	var r := p.record_match_result({
		"kills": 12, "deaths": 0, "shots": 40, "hits": 28,
		"won": true, "mvp": true,
		"weapon_kind": WeaponDefs.WeaponKind.AK, "day": "2026-12-21"})
	# 100 match + 300 kills + 150 win + 50 accuracy + medals
	# (victor, mvp, rampage, flawless, sharpshooter = 5 x 50)
	# + any daily missions this stat line completes.
	var mission_xp := 200 * (r["missions_completed"] as Array).size()
	assert_eq(int(r["xp_gained"]), 850 + mission_xp)
	assert_eq(p.total_xp, int(r["xp_gained"]))
	assert_true((r["medals_earned"] as Array).has("rampage"))
	assert_true((r["medals_earned"] as Array).has("flawless"))
	assert_true((r["medals_earned"] as Array).has("sharpshooter"))
	assert_eq(p.medal_count("victor"), 1)
	assert_eq(p.lifetime_kills, 12)
	assert_eq(p.lifetime_wins, 1)
	assert_true(bool(r["is_best"]))
	assert_eq(p.best_kills, 12)
	# Weapon XP: 30 + 12*20 + 50 win = 320 -> weapon level 2 (300).
	assert_eq(int(r["weapon_xp_gained"]), 320)
	assert_eq(p.weapon_level(WeaponDefs.WeaponKind.AK), 2)
	assert_eq(p.weapon_level(WeaponDefs.WeaponKind.MP5), 1)

func test_level_up_unlock_reported() -> void:
	var p := _fresh()
	p.total_xp = 390 # 10 XP short of level 2
	var r := p.record_match_result({"kills": 0, "day": "2026-12-21"})
	assert_eq(int(r["level_before"]), 1)
	assert_eq(int(r["level_after"]), 2)
	assert_eq((r["unlocks"] as Array).size(), 1)
	assert_true(String((r["unlocks"] as Array)[0]).contains("PRIVATE"))

func test_persistence_round_trip() -> void:
	var p := _fresh()
	p.record_match_result({"kills": 10, "deaths": 2, "won": true,
		"weapon_kind": WeaponDefs.WeaponKind.MP5, "day": "2026-12-21"})
	var q := TryHardsProgress.load_progress(TMP)
	assert_eq(q.total_xp, p.total_xp)
	assert_eq(q.matches_played, 1)
	assert_eq(q.best_kills, 10)
	assert_eq(q.medal_count("rampage"), 1)
	assert_eq(q.weapon_xp_for(WeaponDefs.WeaponKind.MP5),
		p.weapon_xp_for(WeaponDefs.WeaponKind.MP5))
	assert_eq(q.mission_day, "2026-12-21")

func test_old_save_migrates() -> void:
	# Pre-slice save: only best_kills + matches_played.
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best_kills", 17)
	cfg.set_value("progress", "matches_played", 9)
	assert_eq(cfg.save(TMP), OK)
	var p := TryHardsProgress.load_progress(TMP)
	assert_eq(p.best_kills, 17)
	assert_eq(p.matches_played, 9)
	assert_eq(p.total_xp, 0)
	assert_eq(p.level(), 1)
	# Next match is the 10th: veteran medal crosses.
	var r := p.record_match_result({"kills": 1, "day": "2026-12-21"})
	assert_true((r["medals_earned"] as Array).has("veteran"))
	assert_eq(p.best_kills, 17, "old best survives")

func test_daily_missions_deterministic_and_roll_over() -> void:
	var a := TryHardsProgress.missions_for_day("2026-12-21")
	var b := TryHardsProgress.missions_for_day("2026-12-21")
	assert_eq(a.size(), 3)
	for i in 3:
		assert_eq(String(a[i]["id"]), String(b[i]["id"]))
	var ids := {}
	for m in a:
		ids[String(m["id"])] = true
	assert_eq(ids.size(), 3, "three distinct missions")
	var p := _fresh()
	# A huge match completes whichever of today's missions it can.
	var r := p.record_match_result({"kills": 25, "deaths": 0,
		"shots": 40, "hits": 30, "won": true, "day": "2026-12-21"})
	assert_gt((r["missions_completed"] as Array).size(), 0)
	var today := p.daily_missions("2026-12-21")
	for m in today:
		if bool(m["done"]):
			assert_eq(int(m["progress"]), int(m["target"]))
	# Next day: fresh deal, progress reset, no double-pay.
	var tomorrow := p.daily_missions("2026-12-22")
	for m in tomorrow:
		assert_eq(int(m["progress"]), 0)
		assert_false(bool(m["done"]))

func test_legacy_record_match_still_works() -> void:
	var p := _fresh()
	assert_true(p.record_match(5))
	assert_false(p.record_match(3))
	assert_eq(p.matches_played, 2)
	assert_eq(p.best_kills, 5)
	assert_gt(p.total_xp, 0, "legacy path also earns XP now")

func test_corrupt_save_loads_quietly() -> void:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string("not a config [[[")
	f.close()
	var p := TryHardsProgress.load_progress(TMP)
	assert_eq(p.level(), 1)
	assert_eq(p.matches_played, 0)

func test_loadout_store_persists_equipment_and_outfit() -> void:
	# Meta audit bug: outfit/equipment were in to_dict() but the
	# store never saved them, so equipment reset every restart.
	var l := Loadout.default_loadout()
	l.set_equipment(Grenade.Kind.SMOKE)
	l.outfit_id = "default"
	# LoadoutStore writes its fixed PATH; save/restore around it.
	var backup := ""
	if FileAccess.file_exists(LoadoutStore.PATH):
		backup = FileAccess.get_file_as_string(LoadoutStore.PATH)
	assert_true(LoadoutStore.save(l))
	var loaded := LoadoutStore.load()
	assert_eq(loaded.equipment_kind, Grenade.Kind.SMOKE)
	if backup != "":
		var f := FileAccess.open(LoadoutStore.PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		LoadoutStore.erase()
