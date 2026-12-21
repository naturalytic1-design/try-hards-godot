## Patrick 2026-12-17 balance pass: bots drastically less toxic,
## weapon damage body ~10 / head ~20 at 100 HP, balanced against
## fire rate per gun type (faster guns lower per-shot, slower
## higher, close-range body TTK ~0.9-1.2 s for every gun).
##
##   gun    rpm  mode  body  head  STK b/h  TTK b/h (close, all hit)
##   MP5    800  auto   13  19.5    8/6    0.53 / 0.38 s
##   AK     600  auto   15  22.5    7/5    0.60 / 0.40 s
##   Glock  462  semi   16  25.6    7/4    0.78 / 0.39 s
##   1911   353  semi   24    36    5/3    0.68 / 0.34 s
## (Wave 3 TTK retune 2026-12-21: class identity, see
## test_ttk_balance.gd. Bots share GunData, so bot TTK on the
## player drops the same way; bot reaction/accuracy unchanged.)
## The 1911's 15 is the floor for its 7-round mag to kill on body
## shots without a reload (7 x 15 = 105); its head mult is x1.5 so
## the headshot stays ~20 instead of 30.
extends GutTest

func _stk(damage: float) -> int:
	return int(ceil(100.0 / damage - 0.0001))

func test_gun_damage_balanced_against_fire_rate() -> void:
	# kind -> [rpm, body, head, body STK, head STK, body TTK, head TTK]
	var expected := {
		WeaponDefs.WeaponKind.MP5: [800.0, 13.0, 19.5, 8, 6, 0.53, 0.38],
		WeaponDefs.WeaponKind.AK: [600.0, 15.0, 22.5, 7, 5, 0.60, 0.40],
		WeaponDefs.WeaponKind.GLOCK: [461.54, 16.0, 25.6, 7, 4, 0.78, 0.39],
		WeaponDefs.WeaponKind.COLT1911: [352.94, 24.0, 36.0, 5, 3, 0.68, 0.34],
	}
	for kind in expected:
		var gun := GunData.load_for_kind(kind)
		var e: Array = expected[kind]
		assert_almost_eq(gun.rpm, float(e[0]), 0.1, "%s rpm" % gun.display_name)
		assert_almost_eq(gun.damage_for(0.0, "torso", false), float(e[1]), 0.001,
			"%s close body damage" % gun.display_name)
		assert_almost_eq(gun.damage_for(0.0, "head", false), float(e[2]), 0.001,
			"%s close head damage" % gun.display_name)
		assert_eq(_stk(gun.damage_for(0.0, "torso", false)), int(e[3]),
			"%s body STK" % gun.display_name)
		assert_eq(_stk(gun.damage_for(0.0, "head", false)), int(e[4]),
			"%s head STK" % gun.display_name)
		var interval := gun.interval_secs()
		assert_almost_eq(float(int(e[3]) - 1) * interval, float(e[5]), 0.01,
			"%s body TTK" % gun.display_name)
		assert_almost_eq(float(int(e[4]) - 1) * interval, float(e[6]), 0.01,
			"%s head TTK" % gun.display_name)
		# One mag always kills on body shots at close range.
		assert_gte(gun.mag_size, int(e[3]),
			"%s mag covers body STK" % gun.display_name)
		gut.p("%s: %.0f rpm body %.1f head %.1f STK %d/%d TTK %.2f/%.2fs" % [
			gun.display_name, gun.rpm, float(e[1]), float(e[2]),
			int(e[3]), int(e[4]), float(e[5]), float(e[6])])

func test_bots_drastically_less_toxic() -> void:
	var easy := BotDifficulty.tier_data(BotDifficulty.Tier.EASY)
	assert_almost_eq(float(easy["reaction_secs"]), 1.8, 0.001, "easy reaction base")
	assert_almost_eq(float(easy["aim_error_deg"]), 2.6, 0.001, "easy aim error sigma")
	assert_eq(int(easy["burst_rounds"]), 2, "easy 2-round bursts")
	assert_almost_eq(float(easy["burst_pause_secs"]), 2.4, 0.001, "easy long burst pause")
	assert_almost_eq(float(easy["turn_rate_deg"]), 90.0, 0.001, "easy slow turn")
	assert_eq(int(easy["cover_use"]), 0, "easy never plays cover")
	assert_almost_eq(float(easy["fire_range_m"]), 25.0, 0.001, "easy short fire range")
	assert_almost_eq(float(easy["lead_factor"]), 0.0, 0.001, "easy no lead")
	assert_lt(float(easy["strafe_mag"]), 0.5, "easy slow strafe pressure")
	assert_lt(float(easy["seek_mag"]), 0.85, "easy never sprint-chases")
	# Recognition floor: even point-blank vs a sprinter, no tier
	# engages inside 0.65 s; EASY needs ~0.76 s there.
	for tier in [BotDifficulty.Tier.EASY, BotDifficulty.Tier.NORMAL,
			BotDifficulty.Tier.HARD]:
		var d := BotDifficulty.tier_data(tier)
		var delay := BotDifficulty.recognition_delay(
			float(d["reaction_secs"]), 2.0, 7.0)
		assert_gte(delay, 0.65, "%s recognition floor" % d["name"])
	assert_between(BotDifficulty.recognition_delay(1.8, 2.0, 7.0),
		0.72, 0.82, "easy point-blank vs sprinter ~0.76 s")
	# Every spawned bot is EASY (Patrick: can't even shoot them).
	for spec in BotSpawner.BOTS:
		assert_eq(int(spec[3]), BotDifficulty.Tier.EASY,
			"spawner fields EASY bots only")

func test_flash_and_tracer_do_not_block_screen() -> void:
	# Patrick 2026-12-17: muzzle flash blocking screen, reduce
	# drastically; tracer as thin as possible but visible.
	assert_lte(TracerPool.TRACER_THICKNESS, 0.005, "tracer <= 5 mm")
	assert_lte(EffectsManager.TRACER_THICKNESS, 0.005, "internal tracer <= 5 mm")
	assert_lte(EffectsManager.FLASH_QUAD_SIZE, 0.10, "world flash quad cut from 0.30")
	assert_lte(EffectsManager.FLASH_VISIBLE_SECS, 0.04, "world flash brief")
	assert_lte(TryHardsViewmodel.FLASH_QUAD_SIZE, 0.07, "viewmodel flash cut from 0.22")
	assert_lte(TryHardsViewmodel.FLASH_CORE_SIZE, 0.03, "viewmodel flash core cut from 0.09")
	assert_lte(TryHardsViewmodel.FLASH_VISIBLE_SECS, 0.03, "viewmodel flash brief")

func test_hitbox_capsules_tight_to_mesh() -> void:
	# Limbs/head slimmer than torso so arms don't eat chest shots;
	# zone priority itself is proven in test_world_model_step4
	# (centre-chest ray resolves "chest", not "limb").
	assert_lt(float(Hitboxes.DEFS["upperarm_l"][1]),
		float(Hitboxes.DEFS["spine_03"][1]) * 0.4, "arm capsule slim vs chest")
	assert_lte(float(Hitboxes.DEFS["Head"][1]), 0.12, "head capsule tight")
	assert_gte(float(Hitboxes.DEFS["spine_03"][1]), 0.19, "chest stays generous")
	assert_eq(ShotPipeline.ZONE_RANK["head"], 3, "head top priority")
	assert_gt(ShotPipeline.ZONE_RANK["chest"], ShotPipeline.ZONE_RANK["limb"],
		"chest beats limb on the same ray")
