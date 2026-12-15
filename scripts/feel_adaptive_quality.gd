## FeelAdaptiveQuality — adaptive quality scaling, pure logic (gap #8f).
##
## Graphics Quality and Frame Rate are SEPARATE settings (CODM
## playbook §8: a steady 40–60 FPS beats a spiky 120). The adaptive
## scaler watches the average FPS over a window and steps the
## graphics level down when the phone cannot hold the target, and
## back up only after sustained good windows — so one bad window
## (a loading hitch) never ratchets the game down, and one good
## window never bounces it back up. Pure logic: no Engine, no
## viewport, no tree — unit-testable headless.
##
## Levels: 0 Low / 1 Medium / 2 High (TryHardsSettings constants).
## Step-down threshold is 45 fps (main.gd's existing rule); step-up
## needs 3 consecutive windows at >= 95% of target fps.
## The scaler never saves anything: like main.gd's session-only
## step-down, the player's saved level is untouched.
##
## WIRING: main._apply_settings() calls apply_level(level, sun, viewport,
## shadow_override) at startup and on every settings change — that is
## the single place a graphics level becomes MSAA / render scale /
## shadow state. main's adaptive step-down (fps sag, session-only,
## honours settings.adaptive_quality) re-runs _apply_settings().
## evaluate()'s step-UP half is deliberately not wired: it could raise
## the level above the player's saved choice.
class_name FeelAdaptiveQuality
extends RefCounted

const STEP_DOWN_FPS := 45.0 # below this, step down (main.gd's rule)
const STEP_UP_WINDOWS := 3 # consecutive good windows before stepping up
const SHADOW_DISTANCES := [50.0, 65.0, 80.0] # Low/Med/High (CODM: 80 -> 50)
const ANIMATION_RATES := [2, 1, 0] # Low/Med/High: 2 = quarter rate, 0 = full
# Per-level rendering profile (2019 low-end phone is the Medium target):
# Low trades resolution + shadows + MSAA for fill-rate; Medium keeps
# native res + MSAA 2x with 2 shadow cascades (the engine default is
# PSSM-4 at 100 m — 4 shadow passes over the whole arena, the single
# biggest avoidable cost found in the audit); High is the old look.
const MSAA_LEVELS := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const RENDER_SCALES := [0.75, 1.0, 1.0] # 3D scale; HUD canvas unaffected
const SHADOWS_ON := [false, true, true]
const SHADOW_MODES := [DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
	DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
	DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS]
const SHADOW_ATLAS_SIZES := [512, 1024, 2048] # directional atlas (runtime-settable)
const POSITIONAL_ATLAS_SIZES := [512, 1024, 2048] # no positional shadow lights today; cap anyway
const SOFT_SHADOW_QUALITY := [RenderingServer.SHADOW_QUALITY_HARD,
	RenderingServer.SHADOW_QUALITY_HARD,
	RenderingServer.SHADOW_QUALITY_SOFT_LOW]

var _good_windows := 0 # consecutive windows at >= 95% of target

func reset() -> void:
	_good_windows = 0

## One window's verdict: the graphics level to run next. Returns the
## current level when nothing should change.
func evaluate(avg_fps: float, level: int, target_fps: int) -> int:
	level = clampi(level, 0, 2)
	if avg_fps < STEP_DOWN_FPS and level > 0:
		_good_windows = 0
		return level - 1
	if avg_fps >= float(target_fps) * 0.95 and level < 2:
		_good_windows += 1
		if _good_windows >= STEP_UP_WINDOWS:
			_good_windows = 0
			return level + 1
	else:
		_good_windows = 0
	return level

## Shadow distance (m) for a level: Low 50, Medium 65, High 80.
static func shadow_distance_for(level: int) -> float:
	return SHADOW_DISTANCES[clampi(level, 0, 2)]

## The full rendering profile for a level (pure data, testable).
static func profile_for(level: int) -> Dictionary:
	var l := clampi(level, 0, 2)
	return {
		"msaa": MSAA_LEVELS[l],
		"render_scale": RENDER_SCALES[l],
		"shadows": SHADOWS_ON[l],
		"shadow_mode": SHADOW_MODES[l],
		"shadow_distance": SHADOW_DISTANCES[l],
		"shadow_atlas": SHADOW_ATLAS_SIZES[l],
		"positional_atlas": POSITIONAL_ATLAS_SIZES[l],
		"soft_shadow_quality": SOFT_SHADOW_QUALITY[l],
		"animation_rate": ANIMATION_RATES[l],
	}


## Apply one graphics level to the live scene, all runtime-safe (the
## directional shadow atlas IS settable live via RenderingServer —
## no restart needed): viewport MSAA + 3D render scale + positional
## atlas, sun shadow on/off + cascade splits + max distance, atlas
## size + soft-shadow filter quality. `shadow_distance_override` > 0
## is the player's manual GFX slider (settings.shadow_distance, used
## when adaptive quality is off); -1 lets the level rule. Returns the
## animation LOD for the level (0 full / 1 half / 2 quarter) — no anim
## consumer exists yet, so the rate is returned, not applied here.
static func apply_level(level: int, sun: DirectionalLight3D,
		viewport: Viewport = null, shadow_distance_override: float = -1.0) -> int:
	var profile := profile_for(level)
	if viewport != null:
		viewport.msaa_3d = profile["msaa"]
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale = profile["render_scale"]
		viewport.positional_shadow_atlas_size = profile["positional_atlas"]
	if sun != null:
		sun.shadow_enabled = profile["shadows"]
		sun.directional_shadow_mode = profile["shadow_mode"]
		sun.directional_shadow_max_distance = shadow_distance_override \
			if shadow_distance_override > 0.0 else profile["shadow_distance"]
	RenderingServer.directional_shadow_atlas_set_size(profile["shadow_atlas"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		profile["soft_shadow_quality"])
	RenderingServer.positional_soft_shadow_filter_set_quality(
		profile["soft_shadow_quality"])
	return profile["animation_rate"]

## Animation LOD for a level: Low 2 (quarter rate), Medium 1 (half), High 0 (full).
static func animation_rate_for(level: int) -> int:
	return ANIMATION_RATES[clampi(level, 0, 2)]

## Is this fps good enough to hold the target (no step-down)?
static func holds_target(avg_fps: float) -> bool:
	return avg_fps >= STEP_DOWN_FPS
