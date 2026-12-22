## Flagship sound wave (Patrick 2026-12-22): real CC0 layered
## recordings replace synth shotguns/impacts/steps/UI/equipment;
## distinct sniper/marksman/LMG/bullpup fire, 4 footstep variants
## per surface incl. gravel, glass impacts, map ambience, medal
## ladder, breathing loops. Headless: streams load, state records,
## nothing plays (silence rule).
extends GutTest

var _am: TryHardsAudioManager


func before_each() -> void:
	_am = TryHardsAudioManager.new()
	add_child_autofree(_am)


func test_all_flagship_streams_load() -> void:
	assert_true(_am.streams_loaded(), "every gun/action/surface/impact stream loads")


func test_distinct_class_guns() -> void:
	for gun_id in ["sniper", "marksman", "lmg", "smg_bullpup",
			"pump_shotgun", "mag_shotgun", "semi_shotgun"]:
		assert_not_null(_am._gun_streams.get("fire_" + gun_id), gun_id + " fire")
		assert_not_null(_am._gun_streams.get("fire_" + gun_id + "_far"), gun_id + " far")
		assert_not_null(_am._gun_streams.get("reload_" + gun_id), gun_id + " reload")
	assert_ne(_am._gun_streams["fire_sniper"], _am._gun_streams["fire_ak47"],
		"sniper no longer aliases AK")
	assert_ne(_am._gun_streams["fire_lmg"], _am._gun_streams["fire_ak47"],
		"LMG no longer aliases AK")
	assert_ne(_am._gun_streams["fire_smg_bullpup"], _am._gun_streams["fire_mp5"],
		"bullpup no longer aliases MP5")


func test_four_footstep_variants_each_surface() -> void:
	for surf in TryHardsAudioManager.SURFACES:
		var variants: Array = _am._surface_streams[surf]
		assert_eq(variants.size(), 4, surf + " has 4 variants")
		for s in variants:
			assert_not_null(s, surf + " variant loads")
	assert_true("gravel" in TryHardsAudioManager.SURFACES, "gravel surface")
	assert_eq(FootstepSurface.normalize("gravel_path"), "gravel")


func test_glass_impact_and_real_equipment() -> void:
	assert_eq(TryHardsAudioManager.impact_surface("window_glass"), "glass")
	for kind in ["explosion_frag", "flash_pop", "smoke_hiss", "stun_thump",
			"suppressed_shot", "ui_error", "heartbeat", "near_miss_crack"]:
		assert_not_null(_am._action_streams.get(kind), kind + " real recording loads")
	assert_true(_am.suppressed_stream() is AudioStreamOggVorbis,
		"suppressed is a recording, not synth WAV")


func test_medal_ladder_and_breath_state() -> void:
	_am.play_medal(0)
	assert_eq(_am.last_action, "medal_stinger")
	_am.play_medal(2)
	assert_eq(_am.last_action, "medal_rare_stinger")
	assert_eq(_am.last_medal_tier, 2)
	_am.set_breath("sprint")
	assert_eq(_am.breath_kind(), "sprint")
	_am.set_breath("")
	assert_eq(_am.breath_kind(), "")


func test_map_ambience_paths() -> void:
	for key in ["container_yard", "dry_dock", "lobby"]:
		var path: String = TryHardsAudioManager.AMBIENCE_PATHS[key]
		assert_true(ResourceLoader.exists(path), key + " ambience exists")
	_am.start_ambient_for("dry_dock")
	_am.stop_ambient()


func test_ui_flagship_kinds() -> void:
	for kind in ["hover", "open", "close", "toggle", "deploy", "error"]:
		assert_true(_am.play_ui(kind), "ui " + kind)


func test_wz_remix_gun_tails_controlled() -> void:
	# WZ remix (2026-12-22): crack+body+mech+controlled tail.
	# No near gun rings past ~1.05 s (sniper longest), far guns
	# capped ~1.2 s; auto guns end inside 0.75 s so full-auto
	# strings do not stack reverb wash.
	for gun_id in ["ak47", "mp5", "smg_bullpup", "lmg", "glock",
			"colt1911", "pump_shotgun", "mag_shotgun",
			"semi_shotgun", "marksman", "sniper"]:
		var near_s: float = _am._gun_streams["fire_" + gun_id].get_length()
		var far_s: float = _am._gun_streams["fire_" + gun_id + "_far"].get_length()
		assert_true(near_s < 1.05, "%s near tail %.3fs" % [gun_id, near_s])
		assert_true(far_s < 1.22, "%s far tail %.3fs" % [gun_id, far_s])
	for gun_id in ["ak47", "mp5", "smg_bullpup", "lmg"]:
		var auto_s: float = _am._gun_streams["fire_" + gun_id].get_length()
		assert_true(auto_s < 0.78, "%s auto tail %.3fs" % [gun_id, auto_s])
