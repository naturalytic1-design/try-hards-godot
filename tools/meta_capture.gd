extends Node
## Progression/meta proof renders (2026-12-21): the real LoadoutUI
## (with the level/XP/weapon-level/daily-missions strip) and the real
## MatchEndUI (XP breakdown + medals + level-up), fed by a real
## TryHardsProgress recorded from seeded match stat lines — no mock
## text. Saves go to a throwaway user:// path.
##   xvfb-run godot --path . --resolution 1920x1080 res://tools/meta_capture.tscn
## Writes res://out/meta/01-loadout-progression.png and
## 02-match-end-progression.png, then quits.

func _ready() -> void:
	get_window().size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/meta"))
	# Seed a believable history through the real recording path.
	var progress := TryHardsProgress.new()
	progress.save_path = "user://meta_capture_progress.cfg"
	for i in 6:
		progress.record_match_result({
			"kills": 9 + i, "deaths": 3, "shots": 60, "hits": 30,
			"won": i % 2 == 0, "mvp": i == 4,
			"weapon_kind": WeaponDefs.WeaponKind.AK})
	var report := progress.record_match_result({
		"kills": 14, "deaths": 0, "shots": 44, "hits": 31,
		"won": true, "mvp": true,
		"weapon_kind": WeaponDefs.WeaponKind.AK})
	print("[meta-capture] LV %d %s XP %d medals %d report %s" % [
		progress.level(), progress.title(), progress.total_xp,
		progress.total_medals(), str(report["xp_gained"])])

	var loadout := Loadout.default_loadout()
	loadout.set_attachment(loadout.primary_kind, "optic", "red_dot")
	loadout.toggle_perk("lightweight")
	var ui := LoadoutUI.new()
	add_child(ui)
	ui.setup(loadout, progress)
	ui.show_loadout()
	await _settle()
	_shot("res://out/meta/01-loadout-progression.png")
	ui.hide_loadout()

	var end := MatchEndUI.new()
	add_child(end)
	# Same formatting path as the menu (duplicated minimally here so
	# the capture does not need the whole MenuController).
	var lp := progress.level_progress()
	var lines: Array[String] = []
	lines.append("+%d XP  •  LV %d %s  •  XP %d/%d" % [
		int(report["xp_gained"]), progress.level(), progress.title(), lp.x, lp.y])
	var parts: Array[String] = []
	for label in report["breakdown"]:
		parts.append("%s +%d" % [String(label), int(report["breakdown"][label])])
	lines.append("  •  ".join(parts))
	var medal_names: Array[String] = []
	for id in report["medals_earned"]:
		medal_names.append(String(TryHardsProgress.MEDALS[id]["name"]))
	lines.append("MEDALS: " + "  •  ".join(medal_names))
	end.show_match_end("YOU", [
		{"name": "YOU", "kills": 14, "deaths": 0},
		{"name": "BOT-1", "kills": 7, "deaths": 9},
		{"name": "BOT-2", "kills": 5, "deaths": 11},
		{"name": "BOT-3", "kills": 3, "deaths": 12},
	], true, "DEATHS 0  •  ACCURACY 70%", "\n".join(lines))
	await _settle()
	_shot("res://out/meta/02-match-end-progression.png")
	print("[meta-capture] done")
	get_tree().quit()

func _settle() -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

func _shot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[meta-capture] wrote ", path, " ", img.get_size())
