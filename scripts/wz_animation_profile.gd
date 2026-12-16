## WZAnimationProfile
## Data-driven timing and motion helpers for the Try Hards third-person character.
## This is an additive profile. It does not replace CharacterAnimation or BlendEngine.
class_name WZAnimationProfile
extends RefCounted

const VERSION := "1.0.0"

# Transition timings are target values for authored clips and AnimationTree
# OneShot/Blend2 fades. Clip playback speed must be measured against the
# imported clip's native cadence, not guessed from its filename.
const TRANSITIONS := {
    "sprint_enter": {"duration": 0.62, "fade_in": 0.10, "fade_out": 0.14},
    "sprint_stop": {"duration": 0.78, "fade_in": 0.08, "fade_out": 0.18},
    "sprint_stop_left": {"duration": 0.78, "fade_in": 0.08, "fade_out": 0.18},
    "sprint_stop_right": {"duration": 0.78, "fade_in": 0.08, "fade_out": 0.18},
    "walk_to_sprint": {"duration": 0.46, "fade_in": 0.09, "fade_out": 0.12},
    "pivot_90": {"duration": 0.42, "fade_in": 0.08, "fade_out": 0.12},
    "pivot_180": {"duration": 0.62, "fade_in": 0.10, "fade_out": 0.16},
    "slide_enter": {"duration": 0.30, "fade_in": 0.10, "fade_out": 0.18},
    "slide_exit": {"duration": 0.42, "fade_in": 0.10, "fade_out": 0.16},
    "dive": {"duration": 0.92, "fade_in": 0.14, "fade_out": 0.20},
    "jump_start": {"duration": 0.22, "fade_in": 0.08, "fade_out": 0.10},
    "jump_land_light": {"duration": 0.34, "fade_in": 0.08, "fade_out": 0.12},
    "jump_land_heavy": {"duration": 0.58, "fade_in": 0.10, "fade_out": 0.18},
    "crouch_enter": {"duration": 0.38, "fade_in": 0.10, "fade_out": 0.12},
    "crouch_exit": {"duration": 0.34, "fade_in": 0.10, "fade_out": 0.12},
    "prone_enter": {"duration": 0.82, "fade_in": 0.30, "fade_out": 0.14},
    "prone_exit": {"duration": 0.78, "fade_in": 0.12, "fade_out": 0.16},
    "ads_enter": {"duration": 0.18, "fade_in": 0.08, "fade_out": 0.10},
    "ads_exit": {"duration": 0.16, "fade_in": 0.08, "fade_out": 0.10},
}

# Clip manifest: these are desired semantic names. Agent must map each name
# to a verified imported clip or create/retarget it. Never silently alias a
# missing directional clip to an unrelated forward clip.
const REQUIRED_CLIPS := {
    "locomotion": [
        "idle_rifle_low_ready",
        "walk_forward",
        "walk_backward",
        "walk_left",
        "walk_right",
        "run_forward",
        "run_backward",
        "run_left",
        "run_right",
        "run_forward_left",
        "run_forward_right",
        "run_back_left",
        "run_back_right",
    ],
    "sprint": [
        "sprint_enter",
        "sprint_loop",
        "sprint_stop",
        "sprint_stop_left",
        "sprint_stop_right",
        "sprint_stop_180",
        "tactical_sprint_loop",
        "walk_to_sprint",
    ],
    "combat_movement": [
        "ads_idle",
        "ads_walk_forward",
        "ads_walk_backward",
        "ads_strafe_left",
        "ads_strafe_right",
        "ads_diagonal_forward_left",
        "ads_diagonal_forward_right",
        "pivot_left_90",
        "pivot_right_90",
        "pivot_left_180",
        "pivot_right_180",
    ],
    "stance": [
        "crouch_enter",
        "crouch_exit",
        "crouch_idle",
        "crouch_forward",
        "crouch_backward",
        "crouch_left",
        "crouch_right",
        "prone_enter",
        "prone_hold",
        "prone_crawl_forward",
        "prone_crawl_backward",
        "prone_crawl_left",
        "prone_crawl_right",
        "prone_exit",
    ],
    "traversal": [
        "jump_start",
        "jump_air_loop",
        "jump_land_light",
        "jump_land_heavy",
        "slide_enter",
        "slide_loop",
        "slide_exit",
        "dive",
        "dive_recover",
    ],
}

# Animation state priority. Higher priority owns the full body. Upper-body
# actions should remain filtered to spine_01 and above unless explicitly noted.
const PRIORITY := {
    "death": 100,
    "mantle": 90,
    "dive": 85,
    "slide": 80,
    "prone_transition": 75,
    "jump_land": 70,
    "jump_air": 65,
    "sprint_transition": 55,
    "crouch_transition": 50,
    "locomotion": 20,
    "upper_body_action": 10,
}

# Native speeds must be measured on the final UAL rig using stance-foot
# contact travel. These values are starting targets, not claims about
# current clip measurements.
const TARGET_NATIVE_SPEEDS := {
    "walk_forward": 1.05,
    "walk_backward": 0.95,
    "run_forward": 2.55,
    "run_backward": 2.10,
    "run_left": 2.35,
    "run_right": 2.35,
    "sprint_loop": 3.20,
    "tactical_sprint_loop": 4.60,
}

const MAX_LOCOMOTION_RATE := 1.65
const MIN_LOCOMOTION_RATE := 0.72
const MAX_BANK_RADIANS := 0.20 # about 11.5 degrees
const BANK_RESPONSE := 9.0
const BODY_YAW_RESPONSE := 12.0
const DIRECTION_BLEND_RESPONSE := 10.0
const WEAPON_COUNTER_ROTATION := 0.55
const WEAPON_BOB_SCALE := 0.35
const HEAD_STABILIZATION := 0.72

static func smooth01(value: float) -> float:
    var x := clampf(value, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)

static func smoother01(value: float) -> float:
    var x := clampf(value, 0.0, 1.0)
    return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)

static func transition_weight(elapsed: float, duration: float, fade_in: float = 0.0,
        fade_out: float = 0.0) -> float:
    if duration <= 0.0:
        return 1.0
    var t := clampf(elapsed / duration, 0.0, 1.0)
    var weight := 1.0
    if fade_in > 0.0:
        weight = minf(weight, smooth01(elapsed / fade_in))
    if fade_out > 0.0:
        weight = minf(weight, smooth01((duration - elapsed) / fade_out))
    return clampf(weight, 0.0, 1.0)

static func stride_rate(world_speed: float, native_speed: float) -> float:
    if native_speed <= 0.001:
        return 1.0
    return clampf(world_speed / native_speed,
        MIN_LOCOMOTION_RATE, MAX_LOCOMOTION_RATE)

static func sprint_weight(speed: float, sprint_start: float, sprint_full: float) -> float:
    if sprint_full <= sprint_start:
        return 0.0
    return smooth01((speed - sprint_start) / (sprint_full - sprint_start))

static func bank_target(yaw_rate: float, speed: float) -> float:
    # Turn lean scales with movement speed and saturates. The caller applies
    # exponential smoothing and distributes the roll across spine bones.
    var speed_factor := clampf(speed / 6.5, 0.0, 1.0)
    return clampf(-yaw_rate * 0.035 * speed_factor,
        -MAX_BANK_RADIANS, MAX_BANK_RADIANS)

static func damp_vector(current: Vector2, target: Vector2, response: float,
        delta: float) -> Vector2:
    var alpha := 1.0 - exp(-maxf(response, 0.0) * maxf(delta, 0.0))
    return current.lerp(target, alpha)

static func damp_angle(current: float, target: float, response: float,
        delta: float) -> float:
    var alpha := 1.0 - exp(-maxf(response, 0.0) * maxf(delta, 0.0))
    return lerp_angle(current, target, alpha)

static func get_transition(name: String) -> Dictionary:
    return TRANSITIONS.get(name, {"duration": 0.25, "fade_in": 0.08, "fade_out": 0.12})

static func get_required_clips() -> Array[String]:
    var result: Array[String] = []
    for family in REQUIRED_CLIPS.values():
        for clip_name in family:
            result.append(String(clip_name))
    return result

# Semantic manifest: REQUIRED_CLIPS name -> actual loaded clip
# ("library/clip") or "" when no verified clip exists yet. Status per
# clip (FOUND / RETARGETED / AUTHORED / NEEDS AUTHORING / BLOCKED)
# lives in docs/wz-animation-coverage.md. Never alias a missing
# directional clip to an unrelated forward clip to fill this table.
const CLIP_MANIFEST := {
    "idle_rifle_low_ready": "kevin/kevin_military_idle",
    "walk_forward": "shooter/bs_walk",
    "walk_backward": "shooter/bs_walk_back",
    "walk_left": "shooter/bs_strafe_left",
    "walk_right": "shooter/bs_strafe_right",
    "run_forward": "shooter/bs_rifle_run",
    "run_backward": "shooter/bs_run_back",
    "run_left": "shooter/bs_strafe_run_left",
    "run_right": "shooter/bs_strafe_run_right",
    "run_forward_left": "wzfullfix/WZ_Run_Diagonal_Fwd_Left",
    "run_forward_right": "wzfullfix/WZ_Run_Diagonal_Fwd_Right",
    "run_back_left": "wzfullfix/WZ_Run_Diagonal_Back_Left",
    "run_back_right": "wzfullfix/WZ_Run_Diagonal_Back_Right",
    "sprint_enter": "wzfix/WZ_Sprint_Enter",
    "sprint_loop": "shooter/bs_rifle_run",
    "sprint_stop": "wzfix/WZ_Sprint_Stop",
    "sprint_stop_left": "authored/sprint_stop_left",
    "sprint_stop_right": "authored/sprint_stop_right",
    "sprint_stop_180": "wz/sprint_stop_180",
    "tactical_sprint_loop": "wz/tactical_sprint_loop",
    "walk_to_sprint": "wz/walk_to_sprint",
    "ads_idle": "shooter/bs_aim_idle",
    "ads_walk_forward": "shooter/bs_walk",
    "ads_walk_backward": "shooter/bs_walk_back",
    "ads_strafe_left": "shooter/bs_strafe_left",
    "ads_strafe_right": "shooter/bs_strafe_right",
    "ads_diagonal_forward_left": "wz/ads_diagonal_forward_left",
    "ads_diagonal_forward_right": "wz/ads_diagonal_forward_right",
    "pivot_left_90": "wz/pivot_left_90",
    "pivot_right_90": "wz/pivot_right_90",
    "pivot_left_180": "wz/pivot_left_180",
    "pivot_right_180": "wz/pivot_right_180",
    "crouch_enter": "cinevva/crouch_enter",
    "crouch_exit": "cinevva/crouch_exit",
    "crouch_idle": "extra/Crouch_Idle",
    "crouch_forward": "rigfix/crouch_fwd",
    "crouch_backward": "rigfix/crouch_back",
    "crouch_left": "rigfix/crouch_left",
    "crouch_right": "rigfix/crouch_right",
    "prone_enter": "rigfix/ProneEntry",
    "prone_hold": "rigfix/ProneHold",
    "prone_crawl_forward": "authored/prone_crawl_forward",
    "prone_crawl_backward": "authored/prone_crawl_backward",
    "prone_crawl_left": "authored/prone_crawl_left",
    "prone_crawl_right": "authored/prone_crawl_right",
    "prone_exit": "rigfix/ProneExit",
    "jump_start": "rigfix/JumpStartFixed",
    "jump_air_loop": "jumpfix/JumpFixed",
    "jump_land_light": "wz/jump_land_light",
    "jump_land_heavy": "wz/jump_land_heavy",
    "slide_enter": "slidefix/SlideStartFixed",
    "slide_loop": "slidefix/SlideHoldFixed",
    "slide_exit": "slidefix/SlideExitFixed",
    "dive": "rifle/dive",
    "dive_recover": "wz/dive_recover",
}

static func manifest_clip(semantic_name: String) -> String:
    return String(CLIP_MANIFEST.get(semantic_name, ""))

static func priority_of(state: String) -> int:
    return int(PRIORITY.get(state, 0))

## A new state may interrupt the active one only at equal-or-higher
## priority (full-body ownership order, WZ doc section 5).
static func can_interrupt(active_state: String, new_state: String) -> bool:
    return priority_of(new_state) >= priority_of(active_state)
