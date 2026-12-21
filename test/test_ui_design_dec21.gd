## UI design pass v2 (Patrick 2026-12-21, Worker 5/6): condensed
## display face, black/orange/cyan palette lock, kill banner plate,
## killfeed relation colours. Guards the "writing trash" regression:
## no mono display font, no green/yellow accents sneaking back.
extends GutTest

func test_display_font_is_condensed_not_mono() -> void:
	assert_true(TryHardsUiKit.DISPLAY_FONT.resource_path.contains("BarlowCondensed"),
		"lobby/menus/killfeed display face is condensed grotesque")
	assert_true(PickupList.FONT_BOLD.resource_path.contains("BarlowCondensed"))
	assert_true(TryHardsUiKit.MONO_FONT.resource_path.contains("JetBrainsMono"),
		"mono kept only for code-like text")

func test_pickup_accents_palette_locked() -> void:
	for kind in ["weapon", "armour", "equipment"]:
		var c := PickupList.accent_for({"kind": kind})
		assert_false(c.g > 0.6 and c.b < 0.5, "%s accent is not green" % kind)
		assert_false(c.r > 0.8 and c.g > 0.7, "%s accent is not yellow" % kind)
	assert_eq(PickupList.accent_for({"kind": "weapon"}), PickupList.ORANGE)
	assert_eq(PickupList.accent_for({"kind": "armour"}), PickupList.CYAN)
	assert_eq(PickupList.accent_for({"kind": "equipment"}), PickupList.CYAN)

func test_kill_banner_plate_and_victim() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	fx.kill_confirm("BOT-3")
	assert_true(fx.is_kill_confirm_visible())
	var label: Label = fx.get_node(
		"KillConfirmLayer/KillConfirmRoot/KillRow/KillConfirm") as Label
	assert_eq(label.text, "ELIMINATED")
	var victim: Label = fx.get_node(
		"KillConfirmLayer/KillConfirmRoot/KillRow/KillVictim") as Label
	assert_eq(victim.text, "BOT-3")
	assert_true(victim.get_theme_color("font_color").b > 0.8,
		"victim reads cyan, palette-locked")
	assert_not_null(fx.get_node_or_null("KillConfirmLayer/KillConfirmRoot/KillPlate"),
		"slanted backing plate exists")

func test_killfeed_relation_edge_colours() -> void:
	var feed := KillFeed.new()
	add_child_autofree(feed)
	feed.setup(1.0)
	feed.add_kill("YOU", "BOT-3", true)
	feed.add_kill("BOT-2", "YOU", false)
	assert_eq(feed.entry_count(), 2)
	assert_eq(feed.entry_texts()[0], "BOT-2  >  YOU")
	var plates := feed.get_children()
	assert_eq(plates.size(), 2, "one backed plate per entry")
	for p in plates:
		assert_gt((p as Control).custom_minimum_size.x, 50.0,
			"plate hugs its text, never zero-width")
		assert_gt((p as Control).custom_minimum_size.y, 20.0)
