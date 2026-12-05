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
## WIRING (post-prototype, in main.gd _process):
##   var aq := FeelAdaptiveQuality.new()  # one instance, kept on main
##   var new_level: int = aq.evaluate(avg_fps, _settings.graphics, _settings.frame_rate)
##   if new_level != _settings.graphics: _settings.graphics = new_level; _apply_settings()
##   sun.shadow_directional_light_size / shadow distance and the
##   animation rate come from shadow_distance_for(level) /
##   animation_rate_for(level).
class_name FeelAdaptiveQuality
extends RefCounted

const STEP_DOWN_FPS := 45.0 # below this, step down (main.gd's rule)
const STEP_UP_WINDOWS := 3 # consecutive good windows before stepping up
const SHADOW_DISTANCES := [50.0, 65.0, 80.0] # Low/Med/High (CODM: 80 -> 50)
const ANIMATION_RATES := [2, 1, 0] # Low/Med/High: 2 = quarter rate, 0 = full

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

## Animation LOD for a level: Low 2 (quarter rate), Medium 1 (half), High 0 (full).
static func animation_rate_for(level: int) -> int:
	return ANIMATION_RATES[clampi(level, 0, 2)]

## Is this fps good enough to hold the target (no step-down)?
static func holds_target(avg_fps: float) -> bool:
	return avg_fps >= STEP_DOWN_FPS
