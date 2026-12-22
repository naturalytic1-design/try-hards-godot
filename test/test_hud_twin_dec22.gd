## HUD twin pass (Patrick 2026-12-22): generated reference is the
## exact target — circular minimap, compass strip, plain right
## killfeed with [WEAPON] + skull, ELIMINATED +100 notification,
## centre crosshair with diagonal hit star around it, orange
## segmented health / white armour, 28 / reserve ammo cluster,
## thin-ring buttons with twin glyphs + captions, no plates.
extends GutTest

func _make_ui() -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	return ui

func test_twin_button_cluster_positions_and_glyphs() -> void:
	var ui := _make_ui()
	for key in ["FIRE", "JUMP", "ADS", "CROUCH", "RLD", "NADES"]:
		var btn: Button = ui._hud_buttons[key]
		assert_not_null(btn, "HUD has a %s button" % key)
		assert_not_null(btn.get_node_or_null("Glyph"), "%s carries a twin glyph" % key)
		assert_eq(btn.text, "", "%s shows no text label" % key)
	assert_eq(TouchUI.BTN_LAYOUT["FIRE"][0], Vector2(812.0, 163.0), "FIRE bottom-right")
	assert_eq(TouchUI.BTN_LAYOUT["ADS"][0], Vector2(690.0, 8.0), "ADS above cluster")
	assert_eq((ui._hud_buttons["RLD"].get_node("Caption") as Label).text, "RELOAD")
	assert_eq((ui._hud_buttons["CROUCH"].get_node("Caption") as Label).text, "SLIDE")
	assert_eq((ui._hud_buttons["ADS"].get_node("Caption") as Label).text, "ADS")

func test_compass_heading_and_marker() -> void:
	var ui := _make_ui()
	assert_not_null(ui._compass, "compass strip built")
	ui._compass.set_heading(270.0)
	assert_almost_eq(ui._compass.heading_deg, 270.0, 0.01, "west heading")
	assert_eq(ui._compass._label_for(270), "W")
	assert_eq(ui._compass._label_for(315), "NW")
	assert_eq(ui._compass._label_for(330), "330")
	ui.set_compass_marker(330.0)
	assert_almost_eq(ui._compass.marker_deg, 330.0, 0.01, "orange diamond bearing")

func test_circular_minimap_and_location() -> void:
	var ui := _make_ui()
	assert_almost_eq(ui.minimap.size.x, ui.minimap.size.y, 0.01, "minimap is circular (square control)")
	ui.set_map_name("Dry Dock")
	assert_true(ui._location_label.text.contains("Dry Dock"), "location text right of minimap")
	assert_eq(ui._location_under_label.text, "Dry Dock", "location under minimap")

func test_vitals_and_ammo_twin_readout() -> void:
	var ui := _make_ui()
	ui._on_health_changed(100.0)
	assert_eq(ui._health_label.text, "100", "health number only")
	assert_true(ui._health_bar.color.r > 0.9 and ui._health_bar.color.g < 0.55,
		"health segments are twin orange")
	assert_true(ui._armor_bar.visible, "armour segments always read")
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	ui.combat = combat
	combat.reserve_ammo = 120
	ui._on_ammo_changed(28, 30)
	assert_eq(ui._ammo_label.text, "28", "big mag count")
	assert_eq(ui._reserve_label.text, "/ 120", "reserve count beside it")
	ui._update_weapon_label()
	assert_true(ui._weapon_label.text.begins_with("AUTO"), "fire mode first: " + ui._weapon_label.text)
	assert_true(ui._weapon_label.text.contains("[AR]"), "category box: " + ui._weapon_label.text)

func test_counts_and_ping() -> void:
	var ui := _make_ui()
	var combat := PlayerCombat.new()
	add_child_autofree(combat)
	ui.combat = combat
	combat.kills = 12
	ui.set_alive_count(2)
	assert_eq(ui._score_label.text, "2        12", "person alive + skull kills")
	ui.set_ping_ms(28)
	assert_eq(ui._ping_label.text, "Ping 28")
	ui.set_ping_ms(-1)
	assert_false(ui._ping_label.visible, "ping hidden offline")

func test_killfeed_weapon_and_skull_rows() -> void:
	var ui := _make_ui()
	ui.kill_feed_add("VexShadow", "DrkSlayer", true, "AK")
	assert_eq(ui.kill_feed.entry_count(), 1)
	var row: Control = ui.kill_feed.get_child(0)
	assert_not_null(row.get_node_or_null("RichTextLabel") if row.has_node("RichTextLabel") else row.get_child(0),
		"feed row has text")
	var rt := row.get_child(0) as RichTextLabel
	assert_true(rt.text.contains("[AK]"), "weapon bracket in feed: " + rt.text)
	assert_true(rt.text.contains("DrkSlayer"), "victim in feed")

func test_hit_star_around_crosshair_one_centre_element() -> void:
	var hm := Hitmarker.new()
	add_child_autofree(hm)
	hm.set_variant(false, true)
	assert_true(hm.tick_len > 60.0, "diagonal star ticks are reference-scale")
	assert_true(hm.gap > 40.0, "star radiates around the + crosshair")
	assert_eq(Hitmarker.COL_KILL, Color(1, 1, 1, 0.98), "kill star soft white")
	hm.hit_pulse(true)
	assert_true(hm.is_morphed(), "star shows on hit")

func test_eliminated_notification_text() -> void:
	var fx := EffectsManager.new()
	add_child_autofree(fx)
	fx.kill_confirm("DrkSlayer", false)
	var label: Label = fx.get_node(
		"KillConfirmLayer/KillConfirmRoot/KillRow/KillConfirm") as Label
	assert_eq(label.text, "ELIMINATED  +100", "twin kill notification")
	assert_true(fx.is_kill_confirm_visible())
