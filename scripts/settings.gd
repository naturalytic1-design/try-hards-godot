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

# 0 = Low, 1 = Medium, 2 = High. Default Medium MAX on every device,
# flagship included (perf emergency 2026-12-23: auto-High ran 8 FPS
# on a flagship — native res + SSAO/glow + 2K textures + occlusion
# + native viewmodel). High (0.85 scale + SSAO/glow) is a player
# opt-in in Settings, never an auto/default start.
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
var volume := 1.0 # 0.0-1.0, Master bus volume
# Audio split (Patrick 2026-12-20 Phase 8): Music = ambient loop,
# SFX = gameplay (shots/steps/impacts), Voice = UI + announcer
# stingers (no spoken voice lines exist yet — the bus is real and
# routed, the slider moves those sounds today). Footstep boost
# lifts enemy steps on their own bus (0 = off, preserves levels).
var music_volume := 1.0
var sfx_volume := 1.0
var voice_volume := 1.0
var footstep_boost := 0.0 # 0.0-1.0, up to +12 dB on enemy steps
const HIP_FOV_MIN := 65.0
const HIP_FOV_MAX := 120.0 # Patrick 2026-12-13: slider must reach 120 (was capped 90 = default, felt locked)
var hip_fov := 90.0 # 65-120 world hip FOV; viewmodel SubViewport camera keeps its own 56, does not lock this
var graphics := GRAPHICS_MEDIUM # LIVE level (adaptive may step it down for the session)
# The player's saved level. Adaptive step-downs move `graphics`
# only; save() persists this, so a mid-match step-down can never
# leak into the saved setting when any other slider saves.
# -1 = never set (save falls back to `graphics`).
var graphics_persist := -1
var frame_rate := 60 # 30/45/60/90/120 (90/120 need a 90/120 Hz screen)
const FRAME_RATES := [30, 45, 60, 90, 120]
# Render-res override (Phase 8): 0 = AUTO (graphics tier scale),
# else 0.4-1.0 world 3D scale overriding the tier, persisted.
var render_scale_override := 0.0
# Effects quality (Phase 8): -1 = AUTO (follow graphics tier),
# else 0/1/2 particle budget independent of the tier.
const EFFECTS_AUTO := -1
var effects_quality := EFFECTS_AUTO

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
var shadow_distance := 50.0 # 40-60 m capped (sun baked; manual slider only rules with adaptive off)
var animation_rate := 0 # 0 full / 1 half / 2 quarter (animation LOD)
var adaptive_quality := true # step graphics down when fps sags
# Intelligent Movement assists (Patrick 2026-12-19, BO6-style gaps).
# Defaults preserve Patrick's rules exactly: sprint/mantle assists
# OFF (tap-toggle sprint + jump+forward mantle stand), crouch
# assist ON (slide ends crouched, as before), corner slice ON.
var training_bot_count := 4 # lobby stepper (Patrick 2026-12-19): bots in Training Ground, 0-20, default 4 = old behaviour
var selected_map := 0 # lobby MAP selector (2026-12-21): MapCatalog.MapId, 0 = Container Yard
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
# Sensitivity depth (Patrick 2026-12-20 Phase 3). FIXED (default)
# is the exact pre-Phase-3 linear gain. SPEED scales gain with how
# fast the thumb/gyro is moving; DISTANCE scales it with how far
# the current stroke/turn has travelled. Strength 0 = fixed even
# in SPEED/DISTANCE; 1.0 is the tuned curve, 2.0 is double effect.
const ACCEL_FIXED := 0
const ACCEL_SPEED := 1
const ACCEL_DISTANCE := 2
var accel_curve := ACCEL_FIXED
var accel_strength := 1.0 # 0.0-2.0
var gyro_deadzone := 0.02 # rad/s, = FeelGyroAim's old fixed deadzone
# CODM-parity depth (2026-12-21 settings audit): vertical look gain
# + invert-Y for touch/mouse, reverse gyro axes. Defaults are the
# exact old behaviour (1.0x, no inversion anywhere).
var vertical_sensitivity := 1.0 # 0.5-2.0, pitch-only look multiplier
var invert_look_y := false # drag up = look down (flight-stick style)
var gyro_invert_x := false # reverse gyro yaw
var gyro_invert_y := false # reverse gyro pitch
var brightness := 1.0 # 0.7-1.3 world exposure (device choice, not in share codes)
var gyro_calibration := Vector3.ZERO # still-device offset captured by calibration, subtracted before deadzone
var ads_fov_sync := false # OFF (current): ADS world FOV fixed 55. ON: ADS FOV scales with hip FOV at the 55/90 ratio
var profile_slots: Array = [{}, {}, {}] # 3 layout+sens snapshots (snapshot_dict form); {} = empty
# Health system (Patrick 2026-12-20 Phase 4): REGEN (default,
# CODM-style delay+rate) / PLATES (BS-style armour plates, no
# regen) / BOTH / OFF (no healing at all). Regen is the default
# because it needs no pickups or inventory to work in every mode
# (training, LAN, bots) and matches the CODM side of the game;
# plates are opt-in depth. Downed/bleed/revive ride on top in
# every mode where a reviver exists (see PlayerCombat).
const HEALTH_REGEN := 0
const HEALTH_PLATES := 1
const HEALTH_BOTH := 2
const HEALTH_OFF := 3
var health_mode := HEALTH_REGEN
# Suppression + screen shake (Patrick 2026-12-20 Phase 5).
# Intensity 1.0 = tuned default, 0 = OFF, up to 1.5 for players
# who want it heavier. Shake covers explosion / near-miss /
# damage / landing trauma; suppression is the near-miss vignette
# + crack + spread penalty.
var shake_intensity := 1.0 # 0.0-1.5
var suppression_intensity := 1.0 # 0.0-1.5, 0 = off
# Equipment (Patrick 2026-12-20 Phase 6): CTRL-page cycle that
# switches the carried kind live (loadout sets the spawn kind);
# arc preview is the dotted throw trajectory while cooking.
var equipment_type := 0 # Grenade.Kind, FRAG default
var arc_preview := true
# Killcam (Patrick 2026-12-20 Phase 7): killer-POV replay during
# the respawn wait. Default ON (the feature); respawn timing is
# never delayed by it, SKIP returns to the death cam.
var killcam_enabled := true
# Crosshair / hitmarker / damage numbers (Phase 8). Defaults are
# the exact pre-Phase-8 look: white, size 1, no extra gap, dot +
# outline on, classic morph hitmarker, accumulated numbers size 1.
# No yellow in the palette (Patrick: banned colour).
const CROSSHAIR_COLOR_NAMES := ["WHITE", "CYAN", "GREEN", "ORANGE", "RED", "MAGENTA"]
const CROSSHAIR_COLORS := [
	Color(1, 1, 1), Color(0.0, 0.9, 1.0), Color(0.3, 1.0, 0.4),
	Color(1.0, 0.55, 0.1), Color(1.0, 0.2, 0.2), Color(1.0, 0.35, 0.9),
]
var crosshair_color_idx := 0
var crosshair_size := 1.0 # 0.5-2.0 tick length scale
var crosshair_gap := 0.0 # 0-12 extra px of centre gap
var crosshair_dot := true
var crosshair_outline := true
const HITMARKER_CLASSIC := 0 # + morphs to X/star (current)
const HITMARKER_X := 1 # X only, no star ticks
const HITMARKER_PLUS := 2 # stays +, colour flash only
const HITMARKER_OFF := 3 # no hitmarker (crosshair still shows)
var hitmarker_style := HITMARKER_CLASSIC
const DMG_ACCUMULATED := 0 # Blood Strike stack (current default)
const DMG_CLASSIC := 1 # one number per hit
const DMG_OFF := 2
var damage_number_style := DMG_ACCUMULATED
var damage_number_size := 1.0 # 0.6-1.6 font scale
var crosshair_opacity := 1.0 # 0.2-1.0 idle+hit mark alpha
var crosshair_thickness := 1.0 # 0.5-2.0 tick width scale
# BO6 wave 3 settings completeness (CODM parity). Defaults are the
# exact pre-wave behaviour: weapon FOV 69 = viewmodel VM_FOV,
# minimap north-up, standard layout preset.
const WEAPON_FOV_MIN := 55.0
const WEAPON_FOV_MAX := 85.0
var weapon_fov := 69.0 # gun-only FOV (CODM "weapon FOV"), ADS keeps -17 step
var minimap_rotate := false # false north-up (current) / true rotate with player
var layout_preset := FeelHudLayout.PRESET_STANDARD # last applied preset id

## Apply a finger-count layout preset: replaces the custom HUD
## layout with the preset's overrides and shows/hides left FIRE to
## match. STANDARD restores the shipped layout exactly. Profile
## slots remain the recovery path for a hand-tuned layout.
func apply_layout_preset(preset: int) -> void:
	layout_preset = clampi(preset, FeelHudLayout.PRESET_STANDARD,
		FeelHudLayout.PRESET_PRO)
	var layout := FeelHudLayout.new()
	var spec := FeelHudLayout.preset_overrides(layout_preset)
	for name in spec:
		var row: Array = spec[name]
		layout.set_button(String(name), row[0], float(row[1]), float(row[2]))
	hud_layout = layout.to_dict()
	left_fire = FeelHudLayout.preset_wants_left_fire(layout_preset)

func crosshair_color() -> Color:
	return CROSSHAIR_COLORS[clampi(crosshair_color_idx, 0,
		CROSSHAIR_COLORS.size() - 1)]

## Style is the source of truth; the legacy bools mirror it for
## existing readers (panel toggles, TouchUI).
func set_damage_number_style(style: int) -> void:
	damage_number_style = clampi(style, DMG_ACCUMULATED, DMG_OFF)
	damage_numbers = damage_number_style != DMG_OFF
	damage_accumulated = damage_number_style == DMG_ACCUMULATED

## Older code/tests write the legacy bools directly; if they
## disagree with the style, the bools were written last and win.
func _sync_damage_style_from_bools() -> void:
	var desired := DMG_OFF if not damage_numbers else \
		(DMG_ACCUMULATED if damage_accumulated else DMG_CLASSIC)
	if desired != damage_number_style:
		damage_number_style = desired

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
		s.graphics_persist = s.graphics
		return s
	s.look_sensitivity = clampf(float(cfg.get_value("controls", "look_sensitivity", 1.0)), 0.5, 2.0)
	s.volume = clampf(float(cfg.get_value("audio", "volume", 1.0)), 0.0, 1.0)
	s.music_volume = clampf(float(cfg.get_value("audio", "music_volume", 1.0)), 0.0, 1.0)
	s.sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)
	s.voice_volume = clampf(float(cfg.get_value("audio", "voice_volume", 1.0)), 0.0, 1.0)
	s.footstep_boost = clampf(float(cfg.get_value("audio", "footstep_boost", 0.0)), 0.0, 1.0)
	s.hip_fov = clampf(float(cfg.get_value("controls", "hip_fov", 90.0)), HIP_FOV_MIN, HIP_FOV_MAX)
	# Missing key (old/partial file): device tier, not fixed Medium.
	# Guarded: get_value's default would probe the device every load.
	s.graphics = clampi(int(cfg.get_value("graphics", "level", GRAPHICS_MEDIUM))
		if cfg.has_section_key("graphics", "level")
		else FeelAdaptiveQuality.detect_auto_level(), GRAPHICS_LOW, GRAPHICS_HIGH)
	s.graphics_persist = s.graphics
	var fps_saved := int(cfg.get_value("graphics", "frame_rate", 60))
	s.frame_rate = 30
	for fps in FRAME_RATES:
		if fps_saved >= fps:
			s.frame_rate = fps
	var rs_saved := float(cfg.get_value("graphics", "render_scale_override", 0.0))
	s.render_scale_override = 0.0 if rs_saved <= 0.0 else clampf(rs_saved, 0.4, 1.0)
	s.effects_quality = clampi(int(cfg.get_value("graphics", "effects_quality", EFFECTS_AUTO)), EFFECTS_AUTO, 2)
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
	s.shadow_distance = clampf(float(cfg.get_value("graphics", "shadow_distance", 50.0)), 40.0, 60.0)
	s.animation_rate = clampi(int(cfg.get_value("graphics", "animation_rate", 0)), 0, 2)
	s.adaptive_quality = bool(cfg.get_value("graphics", "adaptive_quality", true))
	s.training_bot_count = clampi(int(cfg.get_value("training", "bot_count", 4)), 0, 20)
	s.selected_map = clampi(int(cfg.get_value("training", "map", 0)), 0, 1)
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
	s.accel_curve = clampi(int(cfg.get_value("sensitivity", "accel_curve", ACCEL_FIXED)), ACCEL_FIXED, ACCEL_DISTANCE)
	s.accel_strength = clampf(float(cfg.get_value("sensitivity", "accel_strength", 1.0)), 0.0, 2.0)
	s.gyro_deadzone = clampf(float(cfg.get_value("gyro", "deadzone", 0.02)), 0.0, 0.20)
	s.vertical_sensitivity = clampf(float(cfg.get_value("sensitivity", "vertical", 1.0)), 0.5, 2.0)
	s.invert_look_y = bool(cfg.get_value("controls", "invert_look_y", false))
	s.gyro_invert_x = bool(cfg.get_value("gyro", "invert_x", false))
	s.gyro_invert_y = bool(cfg.get_value("gyro", "invert_y", false))
	s.brightness = clampf(float(cfg.get_value("graphics", "brightness", 1.0)), 0.7, 1.3)
	s.gyro_calibration = Vector3(
		clampf(float(cfg.get_value("gyro", "cal_x", 0.0)), -1.0, 1.0),
		clampf(float(cfg.get_value("gyro", "cal_y", 0.0)), -1.0, 1.0),
		clampf(float(cfg.get_value("gyro", "cal_z", 0.0)), -1.0, 1.0))
	s.ads_fov_sync = bool(cfg.get_value("controls", "ads_fov_sync", false))
	s.health_mode = clampi(int(cfg.get_value("health", "mode", HEALTH_REGEN)), HEALTH_REGEN, HEALTH_OFF)
	s.shake_intensity = clampf(float(cfg.get_value("feel", "shake_intensity", 1.0)), 0.0, 1.5)
	s.suppression_intensity = clampf(float(cfg.get_value("feel", "suppression_intensity", 1.0)), 0.0, 1.5)
	s.equipment_type = clampi(int(cfg.get_value("equipment", "type", 0)), 0, 3)
	s.arc_preview = bool(cfg.get_value("equipment", "arc_preview", true))
	s.killcam_enabled = bool(cfg.get_value("feel", "killcam_enabled", true))
	s.crosshair_color_idx = clampi(int(cfg.get_value("hud", "crosshair_color_idx", 0)), 0, CROSSHAIR_COLORS.size() - 1)
	s.crosshair_size = clampf(float(cfg.get_value("hud", "crosshair_size", 1.0)), 0.5, 2.0)
	s.crosshair_gap = clampf(float(cfg.get_value("hud", "crosshair_gap", 0.0)), 0.0, 12.0)
	s.crosshair_dot = bool(cfg.get_value("hud", "crosshair_dot", true))
	s.crosshair_outline = bool(cfg.get_value("hud", "crosshair_outline", true))
	s.hitmarker_style = clampi(int(cfg.get_value("hud", "hitmarker_style", HITMARKER_CLASSIC)), HITMARKER_CLASSIC, HITMARKER_OFF)
	s.damage_number_size = clampf(float(cfg.get_value("hud", "damage_number_size", 1.0)), 0.6, 1.6)
	s.crosshair_opacity = clampf(float(cfg.get_value("hud", "crosshair_opacity", 1.0)), 0.2, 1.0)
	s.crosshair_thickness = clampf(float(cfg.get_value("hud", "crosshair_thickness", 1.0)), 0.5, 2.0)
	s.weapon_fov = clampf(float(cfg.get_value("controls", "weapon_fov", 69.0)), WEAPON_FOV_MIN, WEAPON_FOV_MAX)
	s.minimap_rotate = bool(cfg.get_value("hud", "minimap_rotate", false))
	s.layout_preset = clampi(int(cfg.get_value("hud", "layout_preset", 0)), 0, 3)
	if cfg.has_section_key("hud", "damage_number_style"):
		s.set_damage_number_style(int(cfg.get_value("hud", "damage_number_style", DMG_ACCUMULATED)))
	else:
		# Migrate the pre-Phase-8 bools.
		s.set_damage_number_style(DMG_OFF if not s.damage_numbers
			else (DMG_ACCUMULATED if s.damage_accumulated else DMG_CLASSIC))
	for i in 3:
		var slot: Variant = cfg.get_value("profiles", "slot_%d" % i, {})
		s.profile_slots[i] = slot.duplicate(true) if slot is Dictionary else {}
	s.apply_volume()
	# PERF EMERGENCY migration (2026-12-23, one-time): saves from
	# before the safe-default cap may hold auto-detected High /
	# 90-120 FPS / native render override / High effects — the
	# exact stack that ran 8 FPS on a flagship. First load on the
	# fixed build caps them to the safe default (Medium, 60 FPS,
	# <=0.85 render, <=Medium effects, <=50 m shadow). save()
	# writes the flag, so a player who deliberately re-raises
	# High afterwards keeps it on later loads.
	if not cfg.has_section_key("graphics", "perf_safe_default_v1"):
		s.graphics = mini(s.graphics, GRAPHICS_MEDIUM)
		s.graphics_persist = s.graphics
		s.frame_rate = mini(s.frame_rate, 60)
		if s.render_scale_override > 0.85:
			s.render_scale_override = 0.85
		if s.effects_quality > GRAPHICS_MEDIUM:
			s.effects_quality = GRAPHICS_MEDIUM
		s.shadow_distance = minf(s.shadow_distance, 50.0)
	s.apply_brightness()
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
	TryHardsAudioManager.ensure_buses()
	_set_bus("Master", volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	_set_bus("Voice", voice_volume)
	# Footsteps bus sends to SFX; its gain IS the boost (+12 dB max).
	var foot := AudioServer.get_bus_index("Footsteps")
	if foot >= 0:
		AudioServer.set_bus_volume_db(foot, footstep_boost * 12.0)

## World exposure follows the saved brightness on every tier
## (tonemap exposure, no post-pass cost on Low). Safe before the
## world environment exists: GraphicsAAA stores the value and
## make_world_environment/apply_level re-assert it.
func apply_brightness() -> void:
	GraphicsAAA.set_brightness(brightness)

## Factory reset (CODM parity): every value back to its default,
## EXCEPT the 3 profile slots — a reset must not destroy the
## layouts the player saved to recover with. Graphics returns to
## the device auto tier, exactly like a first run.
func reset_to_defaults() -> void:
	var fresh := TryHardsSettings.new()
	var kept_slots: Array = profile_slots.duplicate(true)
	for prop in get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			set(prop["name"], fresh.get(prop["name"]))
	profile_slots = kept_slots
	graphics = FeelAdaptiveQuality.detect_auto_level()
	graphics_persist = graphics
	apply_volume()
	apply_brightness()

static func _set_bus(bus_name: String, value: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus,
			-80.0 if value <= 0.001 else linear_to_db(value))

func save(path: String = PATH) -> void:
	_sync_damage_style_from_bools()
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "voice_volume", voice_volume)
	cfg.set_value("audio", "footstep_boost", footstep_boost)
	cfg.set_value("controls", "hip_fov", hip_fov)
	cfg.set_value("graphics", "level", graphics_persist if graphics_persist >= 0 else graphics)
	cfg.set_value("graphics", "perf_safe_default_v1", true) # safe-default migration done; explicit High after this sticks
	cfg.set_value("graphics", "frame_rate", frame_rate)
	cfg.set_value("graphics", "render_scale_override", render_scale_override)
	cfg.set_value("graphics", "effects_quality", effects_quality)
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
	cfg.set_value("training", "map", clampi(selected_map, 0, 1))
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
	cfg.set_value("sensitivity", "accel_curve", accel_curve)
	cfg.set_value("sensitivity", "accel_strength", accel_strength)
	cfg.set_value("gyro", "deadzone", gyro_deadzone)
	cfg.set_value("sensitivity", "vertical", vertical_sensitivity)
	cfg.set_value("controls", "invert_look_y", invert_look_y)
	cfg.set_value("gyro", "invert_x", gyro_invert_x)
	cfg.set_value("gyro", "invert_y", gyro_invert_y)
	cfg.set_value("graphics", "brightness", brightness)
	cfg.set_value("gyro", "cal_x", gyro_calibration.x)
	cfg.set_value("gyro", "cal_y", gyro_calibration.y)
	cfg.set_value("gyro", "cal_z", gyro_calibration.z)
	cfg.set_value("controls", "ads_fov_sync", ads_fov_sync)
	cfg.set_value("health", "mode", health_mode)
	cfg.set_value("feel", "shake_intensity", shake_intensity)
	cfg.set_value("feel", "suppression_intensity", suppression_intensity)
	cfg.set_value("equipment", "type", equipment_type)
	cfg.set_value("equipment", "arc_preview", arc_preview)
	cfg.set_value("feel", "killcam_enabled", killcam_enabled)
	cfg.set_value("hud", "crosshair_color_idx", crosshair_color_idx)
	cfg.set_value("hud", "crosshair_size", crosshair_size)
	cfg.set_value("hud", "crosshair_gap", crosshair_gap)
	cfg.set_value("hud", "crosshair_dot", crosshair_dot)
	cfg.set_value("hud", "crosshair_outline", crosshair_outline)
	cfg.set_value("hud", "hitmarker_style", hitmarker_style)
	cfg.set_value("hud", "damage_number_style", damage_number_style)
	cfg.set_value("hud", "damage_number_size", damage_number_size)
	cfg.set_value("hud", "crosshair_opacity", crosshair_opacity)
	cfg.set_value("hud", "crosshair_thickness", crosshair_thickness)
	cfg.set_value("controls", "weapon_fov", weapon_fov)
	cfg.set_value("hud", "minimap_rotate", minimap_rotate)
	cfg.set_value("hud", "layout_preset", layout_preset)
	for i in 3:
		cfg.set_value("profiles", "slot_%d" % i, profile_slots[i] if i < profile_slots.size() else {})
	cfg.save(path)

# --- Profile slots + share codes (Phase 3) ---
# A snapshot is every control/sensitivity/feel value + the HUD
# layout: what a player copies between phones. Graphics level,
# frame rate, volume and training bot count are device choices and
# deliberately NOT in the snapshot (importing a code must not
# tank a weaker phone's graphics).
const SNAPSHOT_VERSION := 1
const SHARE_PREFIX := "TH1."

func snapshot_dict() -> Dictionary:
	_sync_damage_style_from_bools()
	return {
		"v": SNAPSHOT_VERSION,
		"look_sensitivity": look_sensitivity, "hip_fov": hip_fov,
		"damage_numbers": damage_numbers, "damage_accumulated": damage_accumulated,
		"haptics": haptics, "aim_assist_tier": aim_assist_tier,
		"aim_assist": aim_assist, "aim_assist_magnet_deg": aim_assist_magnet_deg,
		"aim_assist_slowdown": aim_assist_slowdown, "aim_assist_snap_deg": aim_assist_snap_deg,
		"scope_sens": scope_sens.duplicate(), "camera_sensitivity": camera_sensitivity,
		"firing_sensitivity": firing_sensitivity, "gyro_mode": gyro_mode,
		"gyro_sensitivity": gyro_sensitivity, "gyro_scope_sens": gyro_scope_sens.duplicate(),
		"gyro_deadzone": gyro_deadzone,
		"vertical_sensitivity": vertical_sensitivity,
		"invert_look_y": invert_look_y,
		"gyro_invert_x": gyro_invert_x, "gyro_invert_y": gyro_invert_y,
		"gyro_calibration": [gyro_calibration.x, gyro_calibration.y, gyro_calibration.z],
		"hud_layout": hud_layout.duplicate(true),
		"lean_mode": lean_mode, "peek_ads": peek_ads, "fire_mode": fire_mode,
		"left_fire": left_fire, "ads_mode": ads_mode, "joystick_mode": joystick_mode,
		"stick_deadzone": stick_deadzone, "crouch_mode": crouch_mode,
		"prone_mode": prone_mode, "hide_prone": hide_prone, "auto_fire": auto_fire,
		"quick_switch": quick_switch, "fast_throw": fast_throw, "split_throw": split_throw,
		"sprint_sensitivity": sprint_sensitivity,
		"reload_interrupts_ads": reload_interrupts_ads,
		"accel_curve": accel_curve, "accel_strength": accel_strength,
		"ads_fov_sync": ads_fov_sync, "health_mode": health_mode,
		"shake_intensity": shake_intensity,
		"suppression_intensity": suppression_intensity,
		"equipment_type": equipment_type, "arc_preview": arc_preview,
		"killcam_enabled": killcam_enabled,
		"crosshair_color_idx": crosshair_color_idx,
		"crosshair_size": crosshair_size, "crosshair_gap": crosshair_gap,
		"crosshair_dot": crosshair_dot,
		"crosshair_outline": crosshair_outline,
		"hitmarker_style": hitmarker_style,
		"damage_number_style": damage_number_style,
		"damage_number_size": damage_number_size,
		"crosshair_opacity": crosshair_opacity,
		"crosshair_thickness": crosshair_thickness,
		"weapon_fov": weapon_fov, "minimap_rotate": minimap_rotate,
		"layout_preset": layout_preset,
		"sprint_assist": sprint_assist, "mantle_assist": mantle_assist,
		"crouch_assist": crouch_assist, "corner_slice": corner_slice,
	}

static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT

## Validate + apply a snapshot. All-or-nothing: any malformed key
## (wrong type, unknown key, bad version) rejects the whole import
## and leaves current settings untouched. Numbers are clamped to
## the same ranges load_settings uses, so a hand-edited code can
## never push a value outside the sliders' ranges.
func apply_snapshot_dict(d: Dictionary) -> bool:
	if d.is_empty() or int(d.get("v", -1)) != SNAPSHOT_VERSION:
		return false
	var known := snapshot_dict().keys()
	for key in d:
		if not known.has(key):
			return false
	var num_keys := ["look_sensitivity", "hip_fov", "aim_assist_tier",
		"aim_assist_magnet_deg", "aim_assist_slowdown", "aim_assist_snap_deg",
		"camera_sensitivity", "firing_sensitivity", "gyro_mode",
		"gyro_sensitivity", "gyro_deadzone", "vertical_sensitivity",
		"lean_mode", "fire_mode",
		"ads_mode", "joystick_mode", "stick_deadzone", "crouch_mode",
		"prone_mode", "sprint_sensitivity", "accel_curve", "accel_strength",
		"health_mode", "shake_intensity", "suppression_intensity",
		"equipment_type", "crosshair_color_idx", "crosshair_size",
		"crosshair_gap", "hitmarker_style", "damage_number_style",
		"damage_number_size", "crosshair_opacity", "crosshair_thickness",
		"weapon_fov", "layout_preset"]
	for key in num_keys:
		if d.has(key) and (not _is_num(d[key]) or is_nan(float(d[key])) or is_inf(float(d[key]))):
			return false
	var bool_keys := ["damage_numbers", "damage_accumulated", "haptics",
		"aim_assist", "peek_ads", "left_fire", "hide_prone", "auto_fire",
		"quick_switch", "fast_throw", "split_throw", "reload_interrupts_ads",
		"ads_fov_sync", "sprint_assist", "mantle_assist", "crouch_assist",
		"corner_slice", "arc_preview", "killcam_enabled",
		"crosshair_dot", "crosshair_outline", "invert_look_y",
		"gyro_invert_x", "gyro_invert_y", "minimap_rotate"]
	for key in bool_keys:
		if d.has(key) and typeof(d[key]) != TYPE_BOOL:
			return false
	for key in ["scope_sens", "gyro_scope_sens", "hud_layout"]:
		if d.has(key) and not (d[key] is Dictionary):
			return false
	if d.has("gyro_calibration"):
		var cal: Variant = d["gyro_calibration"]
		if not (cal is Array) or (cal as Array).size() != 3:
			return false
		for c in cal:
			if not _is_num(c):
				return false
	# Valid: apply with clamps (missing keys keep current values).
	if d.has("look_sensitivity"): look_sensitivity = clampf(float(d["look_sensitivity"]), 0.5, 2.0)
	if d.has("hip_fov"): hip_fov = clampf(float(d["hip_fov"]), HIP_FOV_MIN, HIP_FOV_MAX)
	if d.has("damage_numbers"): damage_numbers = bool(d["damage_numbers"])
	if d.has("damage_accumulated"): damage_accumulated = bool(d["damage_accumulated"])
	if d.has("haptics"): haptics = bool(d["haptics"])
	if d.has("aim_assist_tier"): apply_assist_tier(int(d["aim_assist_tier"]))
	if d.has("aim_assist"): aim_assist = bool(d["aim_assist"])
	if d.has("aim_assist_magnet_deg"): aim_assist_magnet_deg = clampf(float(d["aim_assist_magnet_deg"]), 2.0, 20.0)
	if d.has("aim_assist_slowdown"): aim_assist_slowdown = clampf(float(d["aim_assist_slowdown"]), 0.1, 1.0)
	if d.has("aim_assist_snap_deg"): aim_assist_snap_deg = clampf(float(d["aim_assist_snap_deg"]), 0.0, 10.0)
	if d.has("scope_sens"):
		for key in SCOPE_KEYS:
			if (d["scope_sens"] as Dictionary).has(key) and _is_num(d["scope_sens"][key]):
				scope_sens[key] = clampf(float(d["scope_sens"][key]), 0.1, 2.0)
	if d.has("camera_sensitivity"): camera_sensitivity = clampf(float(d["camera_sensitivity"]), 0.5, 2.0)
	if d.has("firing_sensitivity"): firing_sensitivity = clampf(float(d["firing_sensitivity"]), 0.5, 2.0)
	if d.has("gyro_mode"): gyro_mode = clampi(int(d["gyro_mode"]), GYRO_OFF, GYRO_ALL)
	if d.has("gyro_sensitivity"): gyro_sensitivity = clampf(float(d["gyro_sensitivity"]), 0.1, 3.0)
	if d.has("gyro_scope_sens"):
		for key in SCOPE_KEYS:
			if (d["gyro_scope_sens"] as Dictionary).has(key) and _is_num(d["gyro_scope_sens"][key]):
				gyro_scope_sens[key] = clampf(float(d["gyro_scope_sens"][key]), 0.1, 2.0)
	if d.has("gyro_deadzone"): gyro_deadzone = clampf(float(d["gyro_deadzone"]), 0.0, 0.20)
	if d.has("vertical_sensitivity"): vertical_sensitivity = clampf(float(d["vertical_sensitivity"]), 0.5, 2.0)
	if d.has("invert_look_y"): invert_look_y = bool(d["invert_look_y"])
	if d.has("gyro_invert_x"): gyro_invert_x = bool(d["gyro_invert_x"])
	if d.has("gyro_invert_y"): gyro_invert_y = bool(d["gyro_invert_y"])
	if d.has("gyro_calibration"):
		var cal2: Array = d["gyro_calibration"]
		gyro_calibration = Vector3(clampf(float(cal2[0]), -1.0, 1.0),
			clampf(float(cal2[1]), -1.0, 1.0), clampf(float(cal2[2]), -1.0, 1.0))
	if d.has("hud_layout"): hud_layout = FeelHudLayout.from_dict(d["hud_layout"]).to_dict()
	if d.has("lean_mode"): lean_mode = clampi(int(d["lean_mode"]), LEAN_HOLD, LEAN_TAP)
	if d.has("peek_ads"): peek_ads = bool(d["peek_ads"])
	if d.has("fire_mode"): fire_mode = clampi(int(d["fire_mode"]), FIRE_HIP, FIRE_HYBRID)
	if d.has("left_fire"): left_fire = bool(d["left_fire"])
	if d.has("ads_mode"): ads_mode = clampi(int(d["ads_mode"]), ADS_TAP, ADS_HYBRID)
	if d.has("joystick_mode"): joystick_mode = clampi(int(d["joystick_mode"]), JOY_FIXED, JOY_FOLLOW)
	if d.has("stick_deadzone"): stick_deadzone = clampf(float(d["stick_deadzone"]), 0.02, 0.35)
	if d.has("crouch_mode"): crouch_mode = clampi(int(d["crouch_mode"]), BTN_TAP, BTN_HOLD)
	if d.has("prone_mode"): prone_mode = clampi(int(d["prone_mode"]), BTN_TAP, BTN_HOLD)
	if d.has("hide_prone"): hide_prone = bool(d["hide_prone"])
	if d.has("auto_fire"): auto_fire = bool(d["auto_fire"])
	if d.has("quick_switch"): quick_switch = bool(d["quick_switch"])
	if d.has("fast_throw"): fast_throw = bool(d["fast_throw"])
	if d.has("split_throw"): split_throw = bool(d["split_throw"])
	if d.has("sprint_sensitivity"): sprint_sensitivity = clampf(float(d["sprint_sensitivity"]), 0.5, 2.0)
	if d.has("reload_interrupts_ads"): reload_interrupts_ads = bool(d["reload_interrupts_ads"])
	if d.has("accel_curve"): accel_curve = clampi(int(d["accel_curve"]), ACCEL_FIXED, ACCEL_DISTANCE)
	if d.has("accel_strength"): accel_strength = clampf(float(d["accel_strength"]), 0.0, 2.0)
	if d.has("ads_fov_sync"): ads_fov_sync = bool(d["ads_fov_sync"])
	if d.has("health_mode"): health_mode = clampi(int(d["health_mode"]), HEALTH_REGEN, HEALTH_OFF)
	if d.has("shake_intensity"): shake_intensity = clampf(float(d["shake_intensity"]), 0.0, 1.5)
	if d.has("suppression_intensity"): suppression_intensity = clampf(float(d["suppression_intensity"]), 0.0, 1.5)
	if d.has("equipment_type"): equipment_type = clampi(int(d["equipment_type"]), 0, 3)
	if d.has("arc_preview"): arc_preview = bool(d["arc_preview"])
	if d.has("killcam_enabled"): killcam_enabled = bool(d["killcam_enabled"])
	if d.has("crosshair_color_idx"): crosshair_color_idx = clampi(int(d["crosshair_color_idx"]), 0, CROSSHAIR_COLORS.size() - 1)
	if d.has("crosshair_size"): crosshair_size = clampf(float(d["crosshair_size"]), 0.5, 2.0)
	if d.has("crosshair_gap"): crosshair_gap = clampf(float(d["crosshair_gap"]), 0.0, 12.0)
	if d.has("crosshair_dot"): crosshair_dot = bool(d["crosshair_dot"])
	if d.has("crosshair_outline"): crosshair_outline = bool(d["crosshair_outline"])
	if d.has("hitmarker_style"): hitmarker_style = clampi(int(d["hitmarker_style"]), HITMARKER_CLASSIC, HITMARKER_OFF)
	if d.has("damage_number_style"): set_damage_number_style(int(d["damage_number_style"]))
	if d.has("damage_number_size"): damage_number_size = clampf(float(d["damage_number_size"]), 0.6, 1.6)
	if d.has("crosshair_opacity"): crosshair_opacity = clampf(float(d["crosshair_opacity"]), 0.2, 1.0)
	if d.has("crosshair_thickness"): crosshair_thickness = clampf(float(d["crosshair_thickness"]), 0.5, 2.0)
	if d.has("sprint_assist"): sprint_assist = bool(d["sprint_assist"])
	if d.has("mantle_assist"): mantle_assist = bool(d["mantle_assist"])
	if d.has("crouch_assist"): crouch_assist = bool(d["crouch_assist"])
	if d.has("corner_slice"): corner_slice = bool(d["corner_slice"])
	if d.has("weapon_fov"): weapon_fov = clampf(float(d["weapon_fov"]), WEAPON_FOV_MIN, WEAPON_FOV_MAX)
	if d.has("minimap_rotate"): minimap_rotate = bool(d["minimap_rotate"])
	if d.has("layout_preset"): layout_preset = clampi(int(d["layout_preset"]), 0, 3)
	return true

func slot_occupied(i: int) -> bool:
	return i >= 0 and i < profile_slots.size() \
		and profile_slots[i] is Dictionary and not (profile_slots[i] as Dictionary).is_empty()

func save_slot(i: int) -> bool:
	if i < 0 or i >= 3:
		return false
	while profile_slots.size() < 3:
		profile_slots.append({})
	profile_slots[i] = snapshot_dict()
	return true

func load_slot(i: int) -> bool:
	if not slot_occupied(i):
		return false
	return apply_snapshot_dict((profile_slots[i] as Dictionary).duplicate(true))

## Share code: TH1.<base64 json>.<fnv1a hex>. The checksum catches
## a truncated paste before JSON parsing; validation above catches
## everything else. Clipboard-safe (no newlines).
func export_share_code() -> String:
	var json := JSON.stringify(snapshot_dict())
	var body := Marshalls.raw_to_base64(json.to_utf8_buffer())
	return SHARE_PREFIX + body + "." + _checksum(json)

func import_share_code(code: String) -> bool:
	var trimmed := code.strip_edges()
	if not trimmed.begins_with(SHARE_PREFIX):
		return false
	var rest := trimmed.substr(SHARE_PREFIX.length())
	var dot := rest.rfind(".")
	if dot <= 0:
		return false
	var body := rest.substr(0, dot)
	var sum := rest.substr(dot + 1)
	# Charset/length gate first: base64_to_raw logs an engine ERROR
	# on malformed input, and a pasted garbage code is expected
	# user input, not an engine fault.
	if body.length() % 4 != 0:
		return false
	for ch in body:
		if not (ch >= "A" and ch <= "Z" or ch >= "a" and ch <= "z" \
				or ch >= "0" and ch <= "9" or ch == "+" or ch == "/" or ch == "="):
			return false
	var raw := Marshalls.base64_to_raw(body)
	if raw.is_empty():
		return false
	var json := raw.get_string_from_utf8()
	if _checksum(json) != sum:
		return false
	var parsed: Variant = JSON.parse_string(json)
	if not (parsed is Dictionary):
		return false
	return apply_snapshot_dict(parsed)

static func _checksum(text: String) -> String:
	var h := 2166136261
	for b in text.to_utf8_buffer():
		h = (h ^ int(b)) * 16777619 & 0xFFFFFFFF
	return "%08x" % h

