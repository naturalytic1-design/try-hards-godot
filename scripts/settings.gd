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

# --- Feel stream (gap #8): additive fields, all with defaults that
# preserve the old behaviour exactly. The wiring that READS them
# (viewmodel/combat/movement/main) lands after the prototype is
# verified; this file only owns the data + persistence.
const GYRO_OFF := 0
const GYRO_ADS_ONLY := 1
const GYRO_ALL := 2
# Scope keys for per-scope sensitivity (CODM's scope list, §3 — our
# own multiplier values, NOT CODM's; CODM publishes no numbers).
const SCOPE_KEYS: Array[String] = ["standard", "red_dot", "ads", "tactical", "sniper", "x3", "x4", "x6", "x8"]
const SCOPE_LABELS := {
	"standard": "STANDARD", "red_dot": "RED DOT", "ads": "ADS",
	"tactical": "TACTICAL SCOPE", "sniper": "SNIPER SCOPE",
	"x3": "3x SCOPE", "x4": "4x SCOPE", "x6": "6x SCOPE", "x8": "8x SCOPE",
}
# Our own defaults: higher zoom = lower sensitivity (standard 1.0x
# down to 0.35x at 8x). ADS 0.75x matches the existing COBRA/viewmodel
# fallback, so the default ADS feel is unchanged.
const DEFAULT_SCOPE_SENS := {
	"standard": 1.0, "red_dot": 0.9, "ads": 0.75, "tactical": 0.6,
	"sniper": 0.5, "x3": 0.55, "x4": 0.5, "x6": 0.4, "x8": 0.35,
}
# Gyro per-scope multipliers default to 1.0 (the global gyro slider
# is the gain; per-scope is a fine tune, not a second gain stage).
const DEFAULT_GYRO_SCOPE_SENS := {
	"standard": 1.0, "red_dot": 1.0, "ads": 1.0, "tactical": 1.0,
	"sniper": 1.0, "x3": 1.0, "x4": 1.0, "x6": 1.0, "x8": 1.0,
}

var look_sensitivity := 1.0 # 0.5–2.0, multiplies the aim gain
var volume := 1.0 # 0.0–1.0, Master bus volume (UI stream: no sound is
# played yet — no AudioStreamPlayers exist — but the slider persists
# and drives the Master bus now, so sound lands at the right level
# when the Gun/Play streams add it).
const HIP_FOV_MIN := 65.0
const HIP_FOV_MAX := 120.0 # Patrick 2026-12-13: slider must reach 120 (was capped 90 = default, felt locked)
var hip_fov := 90.0 # 65-120 world hip FOV; viewmodel SubViewport camera keeps its own 56, does not lock this
var graphics := GRAPHICS_MEDIUM
var frame_rate := 60 # 30, 45 or 60 (CODM: separate from graphics)

# --- Feel stream fields (all new, additive) ---
var damage_numbers := true # floating damage numbers on confirmed hits
var damage_accumulated := true # Blood Strike-style: spray stacks into one growing number
var haptics := true # vibration tick on hit / stronger on headshot+kill
# Aim assist tiers (Patrick 2026-12-20, Blood Strike mechanism):
# 0 OFF / 1 EXPERT (light) / 2 BEGINNER (heavy, = old defaults).
const ASSIST_OFF := 0
const ASSIST_EXPERT := 1
const ASSIST_BEGINNER := 2
var aim_assist_tier := ASSIST_BEGINNER
var aim_assist := true # ADS-only aim assist (magnet + snap)
var aim_assist_magnet_deg := 8.0 # tracking-slowdown window, degrees
var aim_assist_slowdown := 0.5 # look gain inside the magnet window
var aim_assist_snap_deg := 3.0 # snap window, degrees
var scope_sens: Dictionary = DEFAULT_SCOPE_SENS.duplicate() # per-scope look multiplier
var camera_sensitivity := 1.0 # 0.5–2.0, look gain (camera)
var firing_sensitivity := 0.85 # 0.5–2.0, look gain while firing
var gyro_mode := GYRO_OFF # 0 off / 1 ADS-only / 2 all
var gyro_sensitivity := 1.0 # 0.1–3.0, global gyro gain
var gyro_scope_sens: Dictionary = DEFAULT_GYRO_SCOPE_SENS.duplicate()
var hud_layout: Dictionary = {} # FeelHudLayout overrides; {} = defaults
var shadow_distance := 80.0 # 40–100 m; adaptive scales 80 -> 50
var animation_rate := 0 # 0 full / 1 half / 2 quarter (animation LOD)
var adaptive_quality := true # step graphics down when fps sags
# Intelligent Movement assists (Patrick 2026-12-19, BO6-style gaps).
# Defaults preserve Patrick's rules exactly: sprint/mantle assists
# OFF (tap-toggle sprint + jump+forward mantle stand), crouch
# assist ON (slide ends crouched, as before), corner slice ON.
var training_bot_count := 4 # lobby stepper (Patrick 2026-12-19): bots in Training Ground, 0-20, default 4 = old behaviour
var sprint_assist := false # any stick push sprints (walk unreachable)
var mantle_assist := false # running into a ledge mantles (no jump)
var crouch_assist := true # slide/dive end crouched if crouch held
var corner_slice := true # hip-only weapon yaw near corners
var perf_overlay := true # on-device FPS/draw-call overlay (Patrick 2026-12-19, FPS 12-15 hunt)
# Lean/peek (Patrick 2026-12-20 Phase 1). HOLD = lean while the
# button is down (keyboard Z/X + bots already work this way);
# TAP = tap to toggle, tap same side again to straighten, tap the
# other side to switch. peek_ads ON (default) lets lean work while
# ADS; OFF suppresses lean while ADS is held.
const LEAN_HOLD := 0
const LEAN_TAP := 1
var lean_mode := LEAN_HOLD
var peek_ads := true
# Button modes (Patrick 2026-12-20 Phase 2). Every default below
# preserves the pre-Phase-2 behaviour exactly; modes are opt-in.
# FIRE button: HIP = fire drops ADS and hip-fires, ADS = fire
# auto-engages ADS while held, HYBRID = fires as-is (current).
const FIRE_HIP := 0
const FIRE_ADS := 1
const FIRE_HYBRID := 2
var fire_mode := FIRE_HYBRID
var left_fire := false # extra FIRE_L button, left side
# ADS button: TAP toggle / HOLD (current) / HYBRID (tap toggles,
# hold = hold-to-ADS, release drops).
const ADS_TAP := 0
const ADS_HOLD := 1
const ADS_HYBRID := 2
var ads_mode := ADS_HOLD
# Joystick: FIXED home base / FLOATING base lands under thumb
# (current custom stick) / FOLLOW base chases thumb past tac edge.
const JOY_FIXED := 0
const JOY_FLOATING := 1
const JOY_FOLLOW := 2
var joystick_mode := JOY_FLOATING
var stick_deadzone := 0.14 # 0.02-0.35 of travel (= TouchUI.STICK_DEADZONE)
# Crouch/prone buttons: TAP toggle / HOLD (current crouch).
const BTN_TAP := 0
const BTN_HOLD := 1
var crouch_mode := BTN_HOLD
var prone_mode := BTN_HOLD
var hide_prone := true # no PRONE button (current); crouch-hold still prones
var auto_fire := false # hip auto-fire when crosshair is on an enemy
var quick_switch := false # tap weapon panel to swap + half swap draw time
var fast_throw := false # grenade tap throws at full power instantly
var split_throw := false # separate THROW quick-throw button beside charge NADES
var sprint_sensitivity := 1.0 # 0.5-2.0 look gain while sprinting/tac
var reload_interrupts_ads := false # ON: starting a reload drops ADS (current: stays)

## Apply an assist tier preset to the magnet/slowdown/snap values.
## BEGINNER keeps the pre-tier defaults exactly (no feel change for
## existing players); EXPERT is the lighter tracking assist.
func apply_assist_tier(tier: int) -> void:
	aim_assist_tier = clampi(tier, ASSIST_OFF, ASSIST_BEGINNER)
	match aim_assist_tier:
		ASSIST_OFF:
			aim_assist = false
		ASSIST_EXPERT:
			aim_assist = true
			aim_assist_magnet_deg = 6.0
			aim_assist_slowdown = 0.65
			aim_assist_snap_deg = 2.0
		_:
			aim_assist = true
			aim_assist_magnet_deg = 8.0
			aim_assist_slowdown = 0.5
			aim_assist_snap_deg = 3.0

static func load_settings(path: String = PATH) -> TryHardsSettings:
	var s := TryHardsSettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		# First run: CODM-style device auto-select (player can override).
		s.graphics = FeelAdaptiveQuality.detect_auto_level()
		return s
	s.look_sensitivity = clampf(float(cfg.get_value("controls", "look_sensitivity", 1.0)), 0.5, 2.0)
	s.volume = clampf(float(cfg.get_value("audio", "volume", 1.0)), 0.0, 1.0)
	s.hip_fov = clampf(float(cfg.get_value("controls", "hip_fov", 90.0)), HIP_FOV_MIN, HIP_FOV_MAX)
	s.graphics = clampi(int(cfg.get_value("graphics", "level", GRAPHICS_MEDIUM)), GRAPHICS_LOW, GRAPHICS_HIGH)
	var fps_saved := int(cfg.get_value("graphics", "frame_rate", 60))
	s.frame_rate = 60 if fps_saved >= 60 else (45 if fps_saved >= 45 else 30)
	s.damage_numbers = bool(cfg.get_value("feel", "damage_numbers", true))
	s.damage_accumulated = bool(cfg.get_value("feel", "damage_accumulated", true))
	s.haptics = bool(cfg.get_value("feel", "haptics", true))
	s.aim_assist_tier = clampi(int(cfg.get_value("feel", "aim_assist_tier", ASSIST_BEGINNER)), ASSIST_OFF, ASSIST_BEGINNER)
	s.aim_assist = bool(cfg.get_value("feel", "aim_assist", true))
	s.aim_assist_magnet_deg = clampf(float(cfg.get_value("feel", "aim_assist_magnet_deg", 8.0)), 2.0, 20.0)
	s.aim_assist_slowdown = clampf(float(cfg.get_value("feel", "aim_assist_slowdown", 0.5)), 0.1, 1.0)
	s.aim_assist_snap_deg = clampf(float(cfg.get_value("feel", "aim_assist_snap_deg", 3.0)), 0.0, 10.0)
	s.scope_sens = _load_scope_dict(cfg, "sensitivity", DEFAULT_SCOPE_SENS)
	s.camera_sensitivity = clampf(float(cfg.get_value("sensitivity", "camera", 1.0)), 0.5, 2.0)
	s.firing_sensitivity = clampf(float(cfg.get_value("sensitivity", "firing", 0.85)), 0.5, 2.0)
	s.gyro_mode = clampi(int(cfg.get_value("gyro", "mode", GYRO_OFF)), GYRO_OFF, GYRO_ALL)
	s.gyro_sensitivity = clampf(float(cfg.get_value("gyro", "sensitivity", 1.0)), 0.1, 3.0)
	s.gyro_scope_sens = _load_scope_dict(cfg, "gyro", DEFAULT_GYRO_SCOPE_SENS)
	s.hud_layout = _load_hud_layout(cfg)
	s.shadow_distance = clampf(float(cfg.get_value("graphics", "shadow_distance", 80.0)), 40.0, 100.0)
	s.animation_rate = clampi(int(cfg.get_value("graphics", "animation_rate", 0)), 0, 2)
	s.adaptive_quality = bool(cfg.get_value("graphics", "adaptive_quality", true))
	s.training_bot_count = clampi(int(cfg.get_value("training", "bot_count", 4)), 0, 20)
	s.sprint_assist = bool(cfg.get_value("movement", "sprint_assist", false))
	s.mantle_assist = bool(cfg.get_value("movement", "mantle_assist", false))
	s.crouch_assist = bool(cfg.get_value("movement", "crouch_assist", true))
	s.corner_slice = bool(cfg.get_value("movement", "corner_slice", true))
	s.perf_overlay = bool(cfg.get_value("graphics", "perf_overlay", true))
	s.lean_mode = clampi(int(cfg.get_value("controls", "lean_mode", LEAN_HOLD)), LEAN_HOLD, LEAN_TAP)
	s.peek_ads = bool(cfg.get_value("controls", "peek_ads", true))
	s.fire_mode = clampi(int(cfg.get_value("controls", "fire_mode", FIRE_HYBRID)), FIRE_HIP, FIRE_HYBRID)
	s.left_fire = bool(cfg.get_value("controls", "left_fire", false))
	s.ads_mode = clampi(int(cfg.get_value("controls", "ads_mode", ADS_HOLD)), ADS_TAP, ADS_HYBRID)
	s.joystick_mode = clampi(int(cfg.get_value("controls", "joystick_mode", JOY_FLOATING)), JOY_FIXED, JOY_FOLLOW)
	s.stick_deadzone = clampf(float(cfg.get_value("controls", "stick_deadzone", 0.14)), 0.02, 0.35)
	s.crouch_mode = clampi(int(cfg.get_value("controls", "crouch_mode", BTN_HOLD)), BTN_TAP, BTN_HOLD)
	s.prone_mode = clampi(int(cfg.get_value("controls", "prone_mode", BTN_HOLD)), BTN_TAP, BTN_HOLD)
	s.hide_prone = bool(cfg.get_value("controls", "hide_prone", true))
	s.auto_fire = bool(cfg.get_value("controls", "auto_fire", false))
	s.quick_switch = bool(cfg.get_value("controls", "quick_switch", false))
	s.fast_throw = bool(cfg.get_value("controls", "fast_throw", false))
	s.split_throw = bool(cfg.get_value("controls", "split_throw", false))
	s.sprint_sensitivity = clampf(float(cfg.get_value("controls", "sprint_sensitivity", 1.0)), 0.5, 2.0)
	s.reload_interrupts_ads = bool(cfg.get_value("controls", "reload_interrupts_ads", false))
	s.apply_volume()
	return s

## Per-scope dictionaries: only known keys are read, every value is
## clamped to 0.1–2.0, missing keys fall back to the defaults — an old
## settings file (or a hand-edited one) can never break the load.
static func _load_scope_dict(cfg: ConfigFile, section: String, defaults: Dictionary) -> Dictionary:
	var out: Dictionary = defaults.duplicate()
	for key in SCOPE_KEYS:
		if cfg.has_section_key(section, "scope_" + key):
			out[key] = clampf(float(cfg.get_value(section, "scope_" + key, defaults[key])), 0.1, 2.0)
	return out

static func _load_hud_layout(cfg: ConfigFile) -> Dictionary:
	var raw: Variant = cfg.get_value("hud_layout", "overrides", {})
	if raw is Dictionary:
		return FeelHudLayout.from_dict(raw).to_dict()
	return {}

## The Master bus follows the saved volume, so a restart restores the
## level the player picked (and the panel's live edits apply at once).
## Kept here, not in main._apply_settings, so the UI stream owns it
## end to end and main.gd needs no change.
func apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, -80.0 if volume <= 0.001 else linear_to_db(volume))

func save(path: String = PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("controls", "hip_fov", hip_fov)
	cfg.set_value("graphics", "level", graphics)
	cfg.set_value("graphics", "frame_rate", frame_rate)
	cfg.set_value("feel", "damage_numbers", damage_numbers)
	cfg.set_value("feel", "damage_accumulated", damage_accumulated)
	cfg.set_value("feel", "haptics", haptics)
	cfg.set_value("feel", "aim_assist_tier", aim_assist_tier)
	cfg.set_value("feel", "aim_assist", aim_assist)
	cfg.set_value("feel", "aim_assist_magnet_deg", aim_assist_magnet_deg)
	cfg.set_value("feel", "aim_assist_slowdown", aim_assist_slowdown)
	cfg.set_value("feel", "aim_assist_snap_deg", aim_assist_snap_deg)
	for key in SCOPE_KEYS:
		cfg.set_value("sensitivity", "scope_" + key, float(scope_sens.get(key, DEFAULT_SCOPE_SENS[key])))
	cfg.set_value("sensitivity", "camera", camera_sensitivity)
	cfg.set_value("sensitivity", "firing", firing_sensitivity)
	cfg.set_value("gyro", "mode", gyro_mode)
	cfg.set_value("gyro", "sensitivity", gyro_sensitivity)
	for key in SCOPE_KEYS:
		cfg.set_value("gyro", "scope_" + key, float(gyro_scope_sens.get(key, DEFAULT_GYRO_SCOPE_SENS[key])))
	cfg.set_value("hud_layout", "overrides", hud_layout)
	cfg.set_value("graphics", "shadow_distance", shadow_distance)
	cfg.set_value("graphics", "animation_rate", animation_rate)
	cfg.set_value("graphics", "adaptive_quality", adaptive_quality)
	cfg.set_value("training", "bot_count", clampi(training_bot_count, 0, 20))
	cfg.set_value("movement", "sprint_assist", sprint_assist)
	cfg.set_value("movement", "mantle_assist", mantle_assist)
	cfg.set_value("movement", "crouch_assist", crouch_assist)
	cfg.set_value("movement", "corner_slice", corner_slice)
	cfg.set_value("graphics", "perf_overlay", perf_overlay)
	cfg.set_value("controls", "lean_mode", lean_mode)
	cfg.set_value("controls", "peek_ads", peek_ads)
	cfg.set_value("controls", "fire_mode", fire_mode)
	cfg.set_value("controls", "left_fire", left_fire)
	cfg.set_value("controls", "ads_mode", ads_mode)
	cfg.set_value("controls", "joystick_mode", joystick_mode)
	cfg.set_value("controls", "stick_deadzone", stick_deadzone)
	cfg.set_value("controls", "crouch_mode", crouch_mode)
	cfg.set_value("controls", "prone_mode", prone_mode)
	cfg.set_value("controls", "hide_prone", hide_prone)
	cfg.set_value("controls", "auto_fire", auto_fire)
	cfg.set_value("controls", "quick_switch", quick_switch)
	cfg.set_value("controls", "fast_throw", fast_throw)
	cfg.set_value("controls", "split_throw", split_throw)
	cfg.set_value("controls", "sprint_sensitivity", sprint_sensitivity)
	cfg.set_value("controls", "reload_interrupts_ads", reload_interrupts_ads)
	cfg.save(path)
