## TryHardsSettings — Depth 2: the settings panel's data.
## One small object: the values, load/save to user://settings.cfg
## (so they survive restarts), and the defaults. main.gd applies them
## to the viewport/sun/viewmodel/touch UI; the panel edits them.
## CUT HINT: delete this file + scripts/settings_panel.gd, the SETTINGS
## button in menu_controller._build_menu, main._apply_settings() +
## main._adaptive_quality(), and the look_sensitivity / hip_fov_override
## hooks (their defaults preserve the old behaviour exactly).
class_name TryHardsSettings
extends RefCounted

const PATH := "user://settings.cfg"

# 0 = Low, 1 = Medium, 2 = High. Default Medium: the target phone is a
# 2019 low-end device, and High (MSAA 4x) is a guess until the phone test.
const GRAPHICS_LOW := 0
const GRAPHICS_MEDIUM := 1
const GRAPHICS_HIGH := 2

var look_sensitivity := 1.0 # 0.5–2.0, multiplies the aim gain
var volume := 1.0 # 0.0–1.0, Master bus volume (UI stream: no sound is
# played yet — no AudioStreamPlayers exist — but the slider persists
# and drives the Master bus now, so sound lands at the right level
# when the Gun/Play streams add it).
var hip_fov := 80.0 # 70–90, hip field of view (ADS stays 60)
var graphics := GRAPHICS_MEDIUM
var frame_rate := 60 # 30 or 60

static func load_settings() -> TryHardsSettings:
	var s := TryHardsSettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return s # first run: defaults
	s.look_sensitivity = clampf(float(cfg.get_value("controls", "look_sensitivity", 1.0)), 0.5, 2.0)
	s.volume = clampf(float(cfg.get_value("audio", "volume", 1.0)), 0.0, 1.0)
	s.hip_fov = clampf(float(cfg.get_value("controls", "hip_fov", 80.0)), 70.0, 90.0)
	s.graphics = clampi(int(cfg.get_value("graphics", "level", GRAPHICS_MEDIUM)), GRAPHICS_LOW, GRAPHICS_HIGH)
	s.frame_rate = 60 if int(cfg.get_value("graphics", "frame_rate", 60)) >= 60 else 30
	s.apply_volume()
	return s

## The Master bus follows the saved volume, so a restart restores the
## level the player picked (and the panel's live edits apply at once).
## Kept here, not in main._apply_settings, so the UI stream owns it
## end to end and main.gd needs no change.
func apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, -80.0 if volume <= 0.001 else linear_to_db(volume))

func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("controls", "hip_fov", hip_fov)
	cfg.set_value("graphics", "level", graphics)
	cfg.set_value("graphics", "frame_rate", frame_rate)
	cfg.save(PATH)
