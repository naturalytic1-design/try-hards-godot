## GameConfig — every tunable number in one place.
## Port of Unity Assets/Scripts/Game/GameConfig.cs (which ported wz-rust/src/config.rs).
## Warzone-retuned speeds: walk 4.8, sprint 5.5, tac sprint 7.0.
##
## ENGINE-SPEC §2 deviation record (Step 1, spec §0: keep existing
## project constants unless a measurement says otherwise): the
## §2 table's starting values (walk 4.0 / sprint 5.8 / tac 6.6 /
## crouch 2.2 / prone 1.1, slide decay to 0 over 0.8 s, capsule
## crouch 1.2 / prone 0.5, camera stand 1.6 / crouch 1.1 / prone
## 0.35, mantle 0.45 s) are NOT adopted — Patrick's Warzone tuning
## below (walk 4.8 / sprint 5.5 / tac 7.0 / crouch 2.5 / prone 2.0,
## slide 1.2 s hold-speed, capsule crouch 1.34 / prone 0.68,
## camera 1.7 / 1.2 / 0.5, mantle 0.5-0.65 s) is the tuned game.
## §2 values adopted in Step 1 where the behaviour was missing:
## coyote 0.08 s, landing dip/slow thresholds, slide capsule 0.9 m,
## ADS move multiplier 0.55.
class_name GameConfig
extends RefCounted

const GAME_TITLE := "Try Hards"
const PACKAGE_NAME := "com.tryhards.game"
const MIN_SDK_VERSION := 26
const TARGET_SDK_VERSION := 36 # Play Store requires 36 for new apps since 31 Aug 2026

# --- Player ---
const MAX_HEALTH := 100.0
const WALK_SPEED := 4.8 # ~87% stick deflection
const STICK_SPRINT_THRESHOLD := 0.88 # remapped stick magnitude at/above which the ground state is SPRINT (push to edge = sprint; past-edge 1.15 = tac). External tuning adopted 2026-12-13, was 0.9 inline.
const RUN_SPEED := 5.5 # full-deflection sprint
const TAC_SPRINT_SPEED := 7.0 # any direction
const KNIFE_SPEED_SCALE := 1.1
const CROUCH_WALK_SPEED := 2.5
const JUMP_HEIGHT := 1.8
const GRAVITY := 29.0
const DEFAULT_FOV := 90.0 # 2026-12-11: raised 80 -> 90 as a measured step toward Blood Strike's 100-120 (BS-FPV-STUDY.md); the viewmodel renders at its own 77 via the E19 clip shader, so this is the WORLD hip FOV. Final FOV call needs a phone test.
const KILL_HEIGHT := -15.0

# --- FOV kick ---
const FOV_KICK_SPRINT_DEG := 5.0
const FOV_KICK_TAC_DEG := 8.0
const FOV_KICK_SLIDE_DEG := 10.0
const FOV_KICK_RATE := 8.0

# --- Tac-sprint stamina: ONE shared pool for tac sprint + slide ---
# BUILD 11 (Stream A): 3 s max tac sprint, matching the COD Movement in
# Godot 4 reference (MovementData.tac_sprint_duration = 3). Was 4.0.
# Slide still costs 0.25 of the pool (now 0.75 s of tac time).
const TAC_STAMINA_SECS := 3.0
const TAC_STAMINA_REGEN_SECS := 3.0 # full refill in 3 s (COD drains and refills symmetrically)
const SLIDE_STAMINA_COST := 0.25
const TAC_STAMINA_LOCKOUT_RELEASE := 0.5
const TAC_SPRINT_RECOVERY_SECS := 0.3
const TOUCH_AIM_GAIN := 2.0

# --- Quake-style accel / friction (BUILD 11, Stream A) ---
# Port of the COD Movement in Godot 4 MovementData values (MIT, see
# SOURCES.md): ground friction is a speed-dependent drop, acceleration
# is an addspeed-clamped push along the wish direction, air accel is a
# fraction of ground accel. Speeds are NOT changed by these — the
# addspeed clamp caps every state at its target speed (walk 4.8 /
# sprint 5.5 / tac 7.0).
const MOVE_ACCEL := 10.0 # base_accel: accel rate = MOVE_ACCEL * target_speed
const MOVE_FRICTION := 3.5 # base_friction: ground drop = speed * MOVE_FRICTION
const MOVE_DEACCEL := 3.0 # base_deaccel: friction floor at low speed
const MOVE_AIR_ACCEL_MULT := 0.3 # base_air_accel: air accel is 30% of ground
const MOVE_SPRINT_ACCEL_MULT := 0.7 # sprint_accel_mult: sprint ramps slower
const MOVE_TAC_ACCEL_MULT := 0.5 # tac_sprint_accel_mult: tac ramps slowest

# --- Camera roll / tilt (BUILD 11, Stream A) ---
# Slide roll is pre-existing (8 deg); sprint/tac tilt is the COD
# reference's camera tilt during sprinting, kept subtle and bounded.
const CAMERA_ROLL_SLIDE_DEG := 8.0
const CAMERA_TILT_SPRINT_DEG := 2.0
const CAMERA_TILT_TAC_DEG := 3.5
const CAMERA_ROLL_RATE := 30.0 # deg/s toward the target roll

# --- Bunny hop / air ---
const BHOP_ENABLED := true
const BHOP_MAX_SPEED := 8.0
const BHOP_LAND_SLOW_SECS := 0.35

# --- Slide ---
const SLIDE_MIN_SPEED := 5.0
const SLIDE_SPEED_BOOST := 1.1 # start at 6.6 m/s
const SLIDE_SECS := 1.2
const SLIDE_MAX_UPHILL_GRADE := 0.35
const SLIDE_COOLDOWN_SECS := 0.4
const SLIDE_STEER := 0.15
const BACK_SLIDE_SPEED_SCALE := 1.0
const SIDE_SLIDE_SPEED_SCALE := 1.0

# --- YY weapon-swap cancel: NO separate YY button. Rapid double-tap of SWAP. ---
const YY_WINDOW_MS := 200.0
const YY_COOLDOWN_SECS := 0.5
const YY_FIRE_DELAY_SECS := 0.25
const YY_REPEAT_SECS := 0.15

# --- Mantle ---
const MANTLE_MAX_HEIGHT := 1.4
const MANTLE_MED_HEIGHT := 1.1
const MANTLE_MIN_HEIGHT := 0.7
const MANTLE_REACH := 0.9
const MANTLE_CLIMB_SECS := 0.5 # scripted climb, low ledge (<= 1.1 m) — pull up, then swing over
const MANTLE_CLIMB_SECS_TALL := 0.65 # scripted climb, med ledge (> 1.1 m)
const CLIP_BLEND_SECS := 0.12
const TRANSITION_BLEND_SECS := 0.08
const TRANSITION_SECS := 7.0 / 24.0

# --- Pose heights (eye) ---
const STAND_VIEW_HEIGHT := 1.7
const CROUCH_VIEW_HEIGHT := 1.2
const SLIDE_VIEW_HEIGHT := 0.7
const PRONE_VIEW_HEIGHT := 0.5
const POSE_HEIGHT_LERP_SECS := 0.15
const PRONE_SPEED := 2.0
const PRONE_ADS_RECOIL_MULT := 0.6 # prone ADS is the steadiest pose (CODM); combat/viewmodel read it via PlayerMovement.prone_ads_recoil_mult — applying it lives in player_combat.gd / viewmodel.gd (lead)
const CROUCH_TO_PRONE_SECS := 0.25 # hold Crouch this long while crouched to drop to prone (so a slide-end tap does not instantly prone the player)

# --- Dive ---
const DIVE_HOLD_SECS := 0.25
const DIVE_UP_SPEED := 3.5
const DIVE_FORWARD_BOOST := 1.5
const DIVE_COOLDOWN_SECS := 0.4

# --- G-slide ---
const GSLIDE_BOOST := 1.38
const GSLIDE_MIN_AIR_SECS := 0.15

# --- ENGINE-SPEC §2 additions (Step 1) ---
const COYOTE_SECS := 0.08 # jump still fires this long after leaving a ledge; AIR state after it
const ADS_MOVE_MULT := 0.55 # ADS target-speed multiplier (was missing: ADS never slowed movement)
const SLIDE_CAPSULE_HEIGHT := 0.9 # slide capsule shrink (was missing: slide kept stand height)
const LANDING_DIP_MIN_FALL := 6.0 # fall speed (m/s) that triggers the landing camera dip
const LANDING_DIP_DEPTH := 0.08 # metres the camera dips at the envelope peak
const LANDING_DIP_SECS := 0.2 # dip envelope duration
const LANDING_SLOW_FALL := 12.0 # fall speed (m/s) that also clamps landing speed to walk
const LADDER_CLIMB_SPEED := 3.0 # vertical climb at full stick
const LADDER_STRAFE_SPEED := 1.5 # lateral shuffle along the ladder
const DOWNED_CRAWL_SPEED := 2.0 # downed crawl (= prone speed; BR revive is Step 6)

# --- Animation: banking lean + step matching ---
const BANK_TURN_GAIN := 0.12
const BANK_STRAFE_GAIN := 0.03
const BANK_MAX := 0.22
const BANK_SMOOTH := 8.0
const STEP_RATE_MIN := 0.5
const STEP_RATE_MAX := 3.0 # tac sprint 7.0 / Sprint native 2.72 = 2.57 must fit; see below
# Native clip speeds — MEASURED from the GLBs (tools/measure_clip_speeds.py,
# docs/clip-speeds.md, 2026-12-03), NOT the Unity placeholders. Every
# locomotion clip is in-place (no root motion); speed = step x cadence.
# Cinevva clips drive the BlendSpace: Walking 1.20, Running 2.34, Sprint
# 2.72. Tac sprint has no own BlendSpace point; RunFast (fastest cinevva
# run clip, 3.86) is its visual. Strafe = mean of full16 strafe_left
# 0.99 / strafe_right 1.06. Crouch = cinevva Crouch Forward 0.50. ADS =
# cinevva Walk Forward 0.79.
const NATIVE_WALK := 1.20
const NATIVE_RUN := 2.34
const NATIVE_SPRINT := 2.72
const NATIVE_TAC_SPRINT := 3.86
const NATIVE_STRAFE := 1.03
const NATIVE_CROUCH_WALK := 0.50
const NATIVE_ADS_WALK := 0.79
const FOOT_SOLE_DROP := 0.09

# --- Combat ---
const SHOT_RANGE := 250.0
const RESPAWN_DELAY_SECS := 0.0 # 0 = instant, as shipped
const GRENADE_FUSE_SECS := 2.5
const GRENADE_RADIUS := 7.0
const GRENADE_DAMAGE := 98.0
const KNIFE_SLASH_DAMAGE := 50.0
const KNIFE_SLASH_SECS := 0.4
const KNIFE_STAB_DAMAGE := 65.0
const KNIFE_STAB_SECS := 1.0
const KNIFE_REACH := 1.8

# --- Arena ---
const ARENA_HALF := 36.0 # walled courtyard, 72 m across
const PLATFORM_HEIGHT := 2.6

# --- Loading / match-start budgets ---
const ASSET_LOAD_TIMEOUT_SECS := 60.0 # Review F4: the warm-up safety net. Was 5.0, but one character preload (load + instantiate a rig GLB) takes seconds under software rendering, so a 5 s wall-clock deadline starved the warm-up at 1/8 files. On a phone the whole warm-up is 8 frames (<1 s), so 60 s never triggers there — it only stops a truly stuck load from hanging the menu.
const BOT_SPAWN_STAGGER_SECS := 0.0
const MAX_SPAWNS_PER_FRAME := 1
const HITCH_LOG_MS := 25.0

# --- Match ---
const MATCH_LENGTH_SECS := 300.0 # 5:00, as the Unity HUD timer
