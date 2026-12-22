## Flagship HUD pass (Patrick 2026-12-22): every touch button carries
## a unique SVG pictogram (lean/prone/use/ping/throw included), the
## palette is black/orange/cyan with no yellow or green anywhere in
## the health/stamina readouts, backing plates exist behind the
## score/health/ammo clusters, and the pickup list lives in the left
## information column clear of the action cluster.
extends GutTest

func _make_ui() -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui)
	return ui

func test_every_action_button_has_unique_icon() -> void:
	var ui := _make_ui()
	for key in ["FIRE", "JUMP", "ADS", "CROUCH", "KNIFE", "RLD", "SWAP",
			"NADES", "SPRINT", "LEAN_L", "LEAN_R", "PRONE", "USE",
			"THROW", "PING"]:
		var btn: Button = ui._hud_buttons[key]
		assert_not_null(btn, "HUD has a %s button" % key)
		assert_not_null(btn.icon, "%s carries an SVG icon" % key)
		assert_eq(btn.text, "", "%s shows no text label" % key)
	# THROW no longer shares the NADES pictogram.
	assert_ne(ui._hud_buttons["THROW"].icon, ui._hud_buttons["NADES"].icon,
		"THROW and NADES have distinct icons")
	assert_ne(ui._hud_buttons["LEAN_L"].icon, ui._hud_buttons["LEAN_R"].icon,
		"lean sides have mirrored icons")

func test_new_icons_load_with_art() -> void:
	for name in ["lean_l", "lean_r", "prone", "use", "ping", "throw"]:
		var tex: Texture2D = load("res://assets/ui/icons/%s.svg" % name)
		assert_not_null(tex, "%s.svg loads" % name)
		assert_eq(tex.get_width(), 128, "%s is 128 px" % name)
		var img := tex.get_image()
		var painted := 0
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.05:
					painted += 1
		assert_true(painted > 100, "%s has visible art (%d px)" % [name, painted])

func test_no_yellow_or_green_in_vitals() -> void:
	var ui := _make_ui()
	ui._on_health_changed(100.0)
	assert_almost_eq(ui._health_bar.color.b, 1.0, 0.01,
		"full health reads cyan, not green")
	ui._on_health_changed(20.0)
	assert_true(ui._health_bar.color.r > 0.9 and ui._health_bar.color.g < 0.5,
		"low health reads orange")
	ui._on_health_changed(10.0)
	assert_true(ui._health_bar.color.g < 0.3, "critical health reads red")
	# Stamina: ice-white available, red locked out — never amber.
	assert_true(ui._stamina_bar.color.g > 0.9 and ui._stamina_bar.color.b > 0.9,
		"stamina starts ice-white, not amber")

func test_cluster_plates_and_ammo_pips() -> void:
	var ui := _make_ui()
	assert_not_null(ui._ammo_plate, "ammo cluster has a backing plate")
	ui._on_ammo_changed(6, 30)
	assert_almost_eq(ui._ammo_plate.pips_frac, 0.2, 0.001,
		"ammo pips track the magazine fraction")
	assert_true(ui._ammo_label.get_theme_color("font_color").r > 0.9,
		"low ammo label turns orange/red")

func test_pickup_list_in_left_column() -> void:
	var ui := _make_ui()
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	assert_true(ui._pickup_list.position.x < vp.x * 0.25,
		"pickup list anchors in the left information column")
	assert_true(ui._pickup_list.position.y > vp.y * 0.35,
		"pickup list sits below the kill feed, clear of SCORE/FIRE")

func test_score_button_clear_of_fire() -> void:
	var ui := _make_ui()
	var score_rect := Rect2(ui._scoreboard_button.position, ui._scoreboard_button.size)
	var fire: Button = ui._hud_buttons["FIRE"]
	var fire_rect := Rect2(fire.position, fire.size)
	assert_false(score_rect.intersects(fire_rect),
		"SCORE button no longer hides under FIRE")
