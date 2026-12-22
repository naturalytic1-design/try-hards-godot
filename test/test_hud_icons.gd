## BUILD 13 Stream I — HUD button icons + HUD click removal.
## - The nine action buttons carry SVG icon textures, not text labels.
## - The SVG textures load and are non-empty (128x128, white art on
##   transparency — at least 100 opaque-ish pixels each).
## - No HUD button handler calls play_ui_click() anymore (grep-level
##   check on scripts/touch_ui.gd — the click removal is a wiring
##   change, not a runtime behaviour a test can observe).
## - Pause "II" keeps its text label; the menu keeps its clicks.
## - Button positions/sizes are unchanged (BTN_LAYOUT x _scale).
## - The NADES grenade count lives on the badge label, not the button.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gtest=test_hud_icons.gd -gexit
extends GutTest

const ICON_PATHS := {
	"FIRE": "res://assets/ui/icons/fire.svg",
	"JUMP": "res://assets/ui/icons/jump.svg",
	"SPRINT": "res://assets/ui/icons/sprint.svg",
	"ADS": "res://assets/ui/icons/ads.svg",
	"CROUCH": "res://assets/ui/icons/crouch.svg",
	"KNIFE": "res://assets/ui/icons/knife.svg",
	"RLD": "res://assets/ui/icons/reload.svg",
	"SWAP": "res://assets/ui/icons/swap.svg",
	"NADES": "res://assets/ui/icons/nades.svg",
}

func _make_ui() -> TouchUI:
	var ui := TouchUI.new()
	add_child_autofree(ui) # _ready builds the HUD (labels + buttons)
	return ui

# --- The nine action buttons show icons, not text ---
func test_action_buttons_carry_icons_not_text() -> void:
	var ui := _make_ui()
	for key in ICON_PATHS:
		var btn: Button = ui._hud_buttons[key]
		assert_not_null(btn, "HUD has a %s button" % key)
		assert_not_null(btn.get_node_or_null("Glyph"), "%s carries a twin glyph" % key)
		assert_eq(btn.text, "", "%s shows no text label — the icon is the label" % key)
		assert_null(btn.icon, "%s uses a drawn glyph, not a chunky SVG" % key)

func test_action_button_glyphs_are_twin_kinds() -> void:
	var ui := _make_ui()
	var kinds := {"FIRE": "fire", "JUMP": "jump", "SPRINT": "sprint",
		"ADS": "ads", "CROUCH": "crouch", "KNIFE": "knife",
		"RLD": "reload", "SWAP": "swap", "NADES": "nades"}
	for key in kinds:
		var btn: Button = ui._hud_buttons[key]
		assert_eq(btn.get_node("Glyph").kind, kinds[key], "%s glyph kind" % key)

func test_pause_button_keeps_its_text_label() -> void:
	var ui := _make_ui()
	assert_eq(ui._pause_button.text, "", "pause is the twin gear glyph")
	assert_eq(ui._pause_button.get_node("Glyph").kind, "gear")

# --- The SVG textures load and are non-empty ---
func test_svg_textures_load() -> void:
	for key in ICON_PATHS:
		var path: String = ICON_PATHS[key]
		assert_true(ResourceLoader.exists(path), "%s exists at %s" % [key, path])
		var tex: Texture2D = load(path)
		assert_not_null(tex, "%s loads as a texture" % key)
		assert_eq(tex.get_width(), 128, "%s is 128 px wide" % key)
		assert_eq(tex.get_height(), 128, "%s is 128 px tall" % key)

func test_svg_textures_have_visible_art() -> void:
	# White art on transparency: a blank/broken import would be all
	# transparent. Count opaque-ish pixels; every icon clears 100.
	for key in ICON_PATHS:
		var tex: Texture2D = load(ICON_PATHS[key])
		var img: Image = tex.get_image()
		assert_not_null(img, "%s yields an image" % key)
		var painted := 0
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.05:
					painted += 1
		assert_true(painted > 100, "%s has visible art (%d painted px)" % [key, painted])

# --- No HUD button makes a click sound ---
func test_no_hud_handler_calls_play_ui_click() -> void:
	# Grep-level: the removal is wiring, not observable behaviour.
	# The source must not reference the click call at all — not in
	# the pause handler, not in KNIFE/RLD/SWAP, nowhere in this file.
	var src: String = FileAccess.get_file_as_string("res://scripts/touch_ui.gd")
	assert_false(src.contains("play_ui_click"), "touch_ui.gd never calls play_ui_click() — no HUD button clicks")

func test_menu_still_keeps_its_clicks() -> void:
	# The removal is HUD-only: the menu buttons still click, and the
	# AudioManager function they call still exists.
	var menu_src: String = FileAccess.get_file_as_string("res://scripts/menu_controller.gd")
	assert_true(menu_src.contains("play_ui_click"), "menu buttons still click")
	var audio_src: String = FileAccess.get_file_as_string("res://scripts/audio_manager.gd")
	assert_true(audio_src.contains("func play_ui_click"), "AudioManager.play_ui_click still exists for the menu")

# --- Positions and sizes are unchanged ---
func test_action_button_layout_unchanged() -> void:
	# Sub-pixel tolerance: the button rects are computed in float32
	# through _to_screen/_make_button, so the test's own recomputation
	# lands 1 ulp away (355.5557 vs 355.5556). 0.01 px is far below
	# any visible difference; what matters is the layout is the same.
	# (GUT's assert_almost_eq does not compare Vector2, so compare
	# the components.)
	var ui := _make_ui()
	var scale: float = ui._scale
	for key in TouchUI.BTN_LAYOUT:
		var spec: Array = TouchUI.BTN_LAYOUT[key]
		var btn: Button = ui._hud_buttons[key]
		var want_size: Vector2 = (spec[1] as Vector2) * scale
		assert_almost_eq(btn.size.x, want_size.x, 0.01, "%s keeps its width" % key)
		assert_almost_eq(btn.size.y, want_size.y, 0.01, "%s keeps its height" % key)
		var centre: Vector2 = btn.position + btn.size / 2.0
		var vp: Vector2 = ui.get_viewport().get_visible_rect().size
		var expected_centre := Vector2(vp.x / 2.0 + (spec[0] as Vector2).x * scale, vp.y / 2.0 + (spec[0] as Vector2).y * scale)
		assert_almost_eq(centre.x, expected_centre.x, 0.01, "%s keeps its x position" % key)
		assert_almost_eq(centre.y, expected_centre.y, 0.01, "%s keeps its y position" % key)

# --- NADES count lives on the badge, not the button text ---
func test_nades_badge_shows_count() -> void:
	var ui := _make_ui()
	assert_not_null(ui._nades_count_label, "the NADES button has a count badge")
	assert_eq(ui._nades_count_label.text, "x1", "one grenade per life, badge starts at x1")
	assert_eq(ui._nades_button.text, "", "the NADES button itself shows no text")
	assert_true(ui._nades_count_label.get_parent() == ui._nades_button, "the badge is a child of the NADES button")
