## Cut-plate icon system (2026-12-22): 64 original SVGs + ui_kit
## registry/helpers. Every icon on disk is registered, loads at
## 128x128 with real painted art, uses only white + orange (palette
## lock: no yellow, no green), and every mode / weapon class /
## settings page / RewardLayer medal resolves to a distinct icon.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=test_ui_icons.gd -gexit
extends GutTest

const ALIAS_PAIRS := [["mode_lan", "wifi"],
	["medal_kill_confirmed", "mode_kill_confirmed"]]

func test_registry_covers_every_svg_on_disk() -> void:
	var dir := DirAccess.open(TryHardsUiKit.ICON_DIR)
	assert_not_null(dir, "icon dir opens")
	var on_disk: Array[String] = []
	for f in dir.get_files():
		if f.ends_with(".svg"):
			on_disk.append(f.trim_suffix(".svg"))
	on_disk.sort()
	assert_eq(TryHardsUiKit.icon_names(), on_disk,
		"registry == SVGs on disk (no orphans, no missing)")
	assert_eq(on_disk.size(), 64, "64-icon flagship set")

func test_every_icon_loads_128_with_art() -> void:
	for icon_name in TryHardsUiKit.icon_names():
		var tex := TryHardsUiKit.icon_texture(icon_name)
		assert_not_null(tex, "%s loads" % icon_name)
		assert_eq(tex.get_width(), 128, "%s is 128 wide" % icon_name)
		assert_eq(tex.get_height(), 128, "%s is 128 tall" % icon_name)
		var img := tex.get_image()
		var painted := 0
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.05:
					painted += 1
		assert_true(painted > 250,
			"%s has chunky visible art (%d px)" % [icon_name, painted])

func test_palette_lock_white_and_orange_only() -> void:
	for icon_name in TryHardsUiKit.icon_names():
		var src := FileAccess.get_file_as_string(
			TryHardsUiKit.icon_path(icon_name)).to_lower()
		assert_true(src.contains('viewbox="0 0 128 128"'),
			"%s uses the uniform 128 viewBox" % icon_name)
		assert_true(src.contains("#ffffff"), "%s has white ink" % icon_name)
		assert_true(src.contains("#ff4d00"),
			"%s carries the orange wedge" % icon_name)
		for banned in ["#ffff00", "#ffeb00", "#00ff", "#0f0", "yellow", "green"]:
			assert_false(src.contains(banned),
				"%s has no banned colour %s" % [icon_name, banned])

func test_icons_are_distinct_shapes() -> void:
	# No two icons share a file body, except the two named aliases
	# (LAN reuses the wifi handsets; the CONFIRMED medal reuses the
	# mode dog tag — same object, same glyph, on purpose).
	var bodies := {}
	for icon_name in TryHardsUiKit.icon_names():
		var body := FileAccess.get_file_as_string(
			TryHardsUiKit.icon_path(icon_name))
		# Strip the comment line: aliases differ only there.
		var lines := body.split("\n")
		var shape := "\n".join(lines.slice(2))
		if bodies.has(shape):
			var pair := [String(bodies[shape]), icon_name]
			pair.sort()
			var known := false
			for alias in ALIAS_PAIRS:
				var sorted_alias: Array = alias.duplicate()
				sorted_alias.sort()
				if pair == sorted_alias:
					known = true
			assert_true(known, "%s duplicates %s" % [pair[0], pair[1]])
		else:
			bodies[shape] = icon_name

func test_every_mode_has_its_own_icon() -> void:
	var seen := {}
	for mode in range(6): # MatchController.GameMode FFA..GUN_GAME
		var icon_name := TryHardsUiKit.mode_icon_name(mode)
		assert_ne(icon_name, "", "mode %d resolves" % mode)
		assert_false(seen.has(icon_name),
			"mode %d icon %s is not shared with another mode" % [mode, icon_name])
		seen[icon_name] = mode
	assert_eq(TryHardsUiKit.mode_icon_name("team_deathmatch"), "mode_tdm")
	assert_eq(TryHardsUiKit.mode_icon_name("training"), "mode_training")
	assert_eq(TryHardsUiKit.mode_icon_name("lan"), "mode_lan")
	assert_eq(TryHardsUiKit.mode_icon_name(99), "", "unknown mode is empty")
	assert_eq(TryHardsUiKit.mode_icon_name("nope"), "")

func test_weapon_classes_resolve() -> void:
	var cases := {
		"ASSAULT RIFLE": "class_ar", "SUBMACHINE GUN": "class_smg",
		"SHOTGUN": "class_shotgun", "SNIPER RIFLE": "class_sniper",
		"MARKSMAN RIFLE": "class_marksman",
		"LIGHT MACHINE GUN": "class_lmg", "PISTOL": "class_pistol",
		"knife": "knife", "grenade": "nades",
	}
	var seen := {}
	for cls in cases:
		var icon_name := TryHardsUiKit.weapon_class_icon_name(cls)
		assert_eq(icon_name, cases[cls], "%s -> %s" % [cls, cases[cls]])
		assert_false(seen.has(icon_name), "%s icon is distinct" % cls)
		seen[icon_name] = cls
	assert_eq(TryHardsUiKit.weapon_class_icon_name("banana"), "")

func test_every_medal_has_an_icon() -> void:
	for medal_id in RewardLayer.MEDALS:
		var icon_name := TryHardsUiKit.medal_icon_name(medal_id)
		assert_ne(icon_name, "", "medal %s resolves" % medal_id)
		assert_not_null(TryHardsUiKit.icon_texture(icon_name),
			"medal %s icon loads" % medal_id)
	assert_eq(TryHardsUiKit.medal_icon_name("nope"), "")

func test_settings_pages_resolve() -> void:
	var seen := {}
	for page in range(9): # SettingsPanel MAIN..LOG
		var icon_name := TryHardsUiKit.settings_icon_name(page)
		assert_ne(icon_name, "", "settings page %d resolves" % page)
		assert_false(seen.has(icon_name), "page %d icon distinct" % page)
		seen[icon_name] = page
	assert_eq(TryHardsUiKit.settings_icon_name("gyro"), "set_gyro")
	assert_eq(TryHardsUiKit.settings_icon_name(99), "")

func test_hud_status_icons_exist() -> void:
	for icon_name in ["fire", "ads", "jump", "crouch", "slide", "sprint",
			"knife", "nades", "reload", "swap", "armour", "ammo",
			"uav", "uav_advanced", "health", "xp"]:
		assert_not_null(TryHardsUiKit.icon_texture(icon_name),
			"%s exists" % icon_name)

func test_helpers_build_controls() -> void:
	var parent := Control.new()
	add_child_autofree(parent)
	var vp := parent.get_viewport()
	var rect := TryHardsUiKit.icon_rect(parent, vp, 1.0, "uav",
		Vector2(100, 50), Vector2(64, 64))
	assert_not_null(rect.texture, "icon_rect carries the texture")
	assert_eq(rect.size, Vector2(64, 64), "icon_rect size in ref px")
	assert_eq(rect.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"icon never eats touches")
	var btn := Button.new()
	parent.add_child(btn)
	TryHardsUiKit.set_button_icon(btn, "mode_hardpoint")
	assert_not_null(btn.icon, "button carries the icon")
	assert_true(btn.expand_icon, "button icon expands")
	assert_null(TryHardsUiKit.icon_texture("does_not_exist"),
		"unknown name is null, not a crash")
	assert_eq(TryHardsUiKit.icon_path("does_not_exist"), "")
