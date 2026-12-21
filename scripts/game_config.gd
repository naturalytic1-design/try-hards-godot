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

# --- FOV kick (WZ feel pass 2026-12-21) ---
# Magnitudes unchanged (sprint +5 / tac +8 already in the subtle
# band); the EASE changed. Was linear move_toward at 8 deg/s:
# sprint took 0.63 s to arrive and slide (+10 over a 0.95 s slide)
# peaked at +7.6 as the slide ENDED. Now exponential damping
# (frame-rate independent): attack 10/s = 93% of sprint kick in
# 0.25 s, release 6/s settles without a snap. Slide is an entry
# PUNCH: target starts at +10 and decays (3/s) to a +6 sustain,
# chased at 20/s, so realised peak is ~+8.8-9.2 in the first
# 0.1 s and ~+6.4 by slide end — speed read, not cartoon FOV.
const FOV_KICK_SPRINT_DEG := 5.0
const FOV_KICK_TAC_DEG := 8.0
const FOV_KICK_SLIDE_DEG := 10.0 # slide-entry punch peak target
const FOV_KICK_SLIDE_SUSTAIN_DEG := 6.0
const FOV_KICK_SLIDE_PUNCH_DECAY := 3.0 # punch term exp decay /s
const FOV_KICK_ATTACK_RATE := 10.0 # exp-damp rate /s, sprint/tac
const FOV_KICK_SLIDE_ATTACK_RATE := 20.0 # exp-damp rate /s, slide
const FOV_KICK_RELEASE_RATE := 6.0 # exp-damp rate /s back to 0/ADS
const FOV_KICK_RATE := 8.0 # legacy viewmodel.gd mirror only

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
const MOVE_AIR_ACCEL_MULT := 0.5 # air control: 50% of ground accel (0.45-0.55 band); total air speed is capped in cod_core so strafing cannot gain speed
const MOVE_SPRINT_ACCEL_MULT := 0.7 # sprint burst: quick to 5.5, tight stop
const MOVE_TAC_ACCEL_MULT := 0.42 # tac: heavy ramp to 7.0, momentum carries (distinct feel, 2026-12-15 feel pass)
# Momentum curves (clean-room): accel bursts off the line then tapers
# to the base rate at target; reversing into the wish brakes harder
# (pivot); grounded lateral grip bleeds sideways momentum on a
# direction change (tac widest arc, walk/crouch tightest). Air: none.
const MOVE_BURST := 0.4 # extra accel fraction at rest, tapering to 0 at target speed
const MOVE_PIVOT_BRAKE := 1.8 # extra friction fraction when wish opposes velocity
const GRIP_IDLE := 9.0 # lateral-momentum bleed rate /s, grounded only
const GRIP_WALK := 9.0
const GRIP_SPRINT := 5.5
const GRIP_TAC := 3.8
const GRIP_CROUCH := 10.0
const GRIP_PRONE := 8.0

# --- Omnimovement directional multipliers (sprint/tac only) ---
# Sprint/tac work in EVERY direction; the multiplier keys off
# dot(wish_dir, camera_forward): forward 1.0, pure strafe 0.95,
# pure backpedal 0.92, diagonals interpolate (fwd-diag ~0.985,
# back-diag ~0.929). Diagonal stick magnitude is clamped to 1
# before this, so diagonal is never sqrt(2) fast.
const OMNI_FORWARD_MULT := 1.0
const OMNI_STRAFE_MULT := 0.95
const OMNI_BACK_MULT := 0.92

# --- Per-state accel / friction ---
# Accel coefficient: accel_speed = ACCEL * delta * target_speed
# (projected, addspeed-clamped). Friction: ground speed drop =
# max(speed, MOVE_DEACCEL) * FRICTION * delta. Air friction is 0
# (momentum preserved); slide friction is near-zero (hold-speed).
const ACCEL_IDLE := 10.0
const ACCEL_WALK := 10.0
const ACCEL_SPRINT := 7.0 # = MOVE_ACCEL * MOVE_SPRINT_ACCEL_MULT
const ACCEL_TAC := 4.2 # = MOVE_ACCEL * MOVE_TAC_ACCEL_MULT
const ACCEL_CROUCH := 12.0 # snappy crouch ramp (0.25 s crouch-walk window before prone)
const ACCEL_PRONE := 9.0
const ACCEL_AIR := 5.0 # = MOVE_ACCEL * MOVE_AIR_ACCEL_MULT (0.5)
const ACCEL_DOWNED := 9.0
const FRICTION_IDLE := 6.0 # release-stick stop is decisive
const FRICTION_WALK := 3.5
const FRICTION_SPRINT := 3.4 # sprint stops tight
const FRICTION_TAC := 2.6 # tac carries momentum on release
const FRICTION_CROUCH := 4.0 # accel/friction must beat MOVE_DEACCEL/target or crouch can never reach 2.5
const FRICTION_PRONE := 4.5 # same constraint at prone target 2.0
const FRICTION_AIR := 0.0
const FRICTION_DOWNED := 4.5
const FRICTION_SLIDE := 0.15

# --- Camera roll / tilt (BUILD 11, Stream A) ---
# Slide roll is pre-existing (8 deg); sprint/tac tilt is the COD
# reference's camera tilt during sprinting, kept subtle and bounded.
const CAMERA_ROLL_SLIDE_DEG := 8.0
# Directional slide lean (Patrick 2026-12-19, gap 1): camera roll
# is proportional to the slide direction in camera space instead
# of a binary sign — lateral slides roll full, forward keeps a
# small baseline cant, backward rolls the other way. Weights:
# roll = SLIDE_DEG * clamp(lateral*LAT_W + forward*FWD_W, -1, 1).
const SLIDE_LEAN_LAT_W := 1.15
const SLIDE_LEAN_FWD_W := 0.35
const CAMERA_TILT_SPRINT_DEG := 2.0
const CAMERA_TILT_TAC_DEG := 3.5
const CAMERA_ROLL_RATE := 45.0 # deg/s toward the target roll

# --- Layered camera offsets (PlayerMovement.camera_offset) ---
# Additive on top of pose eye height; every layer eases back to
# ZERO when its state ends (no permanent offset), ADS zeroes all
# layers (stable aim), reduced-motion scales them by
# REDUCED_MOTION_SCALE. Local space: y down-negative, z negative =
# forward lean. Landing layer is (0, -landing_dip, 0).
const CAM_OFFSET_SPRINT := Vector3(0.0, -0.04, -0.05)
const CAM_OFFSET_TAC := Vector3(0.0, -0.06, -0.07)
const CAM_OFFSET_SLIDE := Vector3(0.0, -0.08, -0.03)
const CAM_OFFSET_DIVE := Vector3(0.0, -0.12, -0.08)
const CAM_OFFSET_RATE := 1.2 # m/s the offset vector eases toward its target
const CAM_PITCH_SLIDE_DEG := 3.0 # exposed pitch layer (consumer-applied; rig pitch is look-owned)
const CAM_PITCH_DIVE_DEG := 6.0
# Lean/peek (Patrick 2026-12-20 Phase 1): camera shifts sideways
# around cover + rolls into the lean. Exempt from the ADS layer
# zeroing (peek+ADS is the point); reduced-motion still scales it.
const LEAN_OFFSET_M := 0.34 # lateral camera shift at full lean
const LEAN_ROLL_DEG := 7.0 # camera roll at full lean (right = +)
const LEAN_RATE := 6.0 # lean_amount units/s toward lean_target
# Lean wall clamp: a ray from the eye along the peek segment stops
# the camera this far short of a wall face (camera near is 0.05, so
# 0.09 keeps the near plane out of the geometry at glancing angles).
const LEAN_WALL_CLEARANCE_M := 0.09
const LEAN_CLAMP_RELEASE_RATE := 3.0 # clamp factor/s easing back out when the wall clears (clamping IN is instant)
const REDUCED_MOTION_SCALE := 0.25 # offset/roll/FOV-kick/dip scale when reduced motion is on

# --- Bunny hop / air ---
const BHOP_ENABLED := true
const BHOP_MAX_SPEED := 8.0
const BHOP_LAND_SLOW_SECS := 0.35

# --- Slide ---
const SLIDE_MIN_SPEED := 5.0
const SLIDE_SPEED_BOOST := 1.1 # start at 6.6 m/s
const SLIDE_SECS := 0.95 # omni slide duration (0.8-1.1 s band); was 1.2
const SLIDE_ENTRY_SPEED := 7.15 # RUN_SPEED * SLIDE_SPEED_BOOST + 1.1, in stick direction
const SLIDE_MAX_UPHILL_GRADE := 0.35
const SLIDE_COOLDOWN_SECS := 0.4
const SLIDE_STEER := 0.15 # legacy blend weight (kept for readers)
const SLIDE_END_SPEED := 4.4 # flat slide decays entry 7.15 -> this by timer end
const SLIDE_STEER_RATE := 1.7 # rad/s the slide direction can bend toward the stick
const SLIDE_STEER_MAX_DEG := 100.0 # stick past this cannot reverse a slide
const SLIDE_SLOPE_ACCEL := 9.0 # m/s^2 per unit downhill grade (sin of slope)
const SLIDE_MIN_END_SPEED := 3.2 # uphill slide slower than this ends early
const BACK_SLIDE_SPEED_SCALE := 1.0
const SIDE_SLIDE_SPEED_SCALE := 1.0

# --- YY weapon-swap cancel: NO separate YY button. Rapid double-tap of SWAP. ---
const YY_WINDOW_MS := 200.0
const YY_COOLDOWN_SECS := 0.5
const YY_FIRE_DELAY_SECS := 0.25
const YY_REPEAT_SECS := 0.15

# --- Mantle ---
const MANTLE_MAX_HEIGHT := 2.2 # neon containers/caravans top at 2.0 m — 1.4 made them unclimbable (Patrick 2026-12-15)
const MANTLE_MED_HEIGHT := 1.1
const MANTLE_MIN_HEIGHT := 0.7
const MANTLE_REACH := 1.1
const MANTLE_PROBE_HEIGHTS := [0.35, 0.55, 0.8, 1.05, 1.25, 1.5, 1.85] # forward face rays, low->high
const MANTLE_TOP_OFFSETS := [0.3, 0.5, 0.7] # downward ledge-top rays past the face, near->far
const MANTLE_CLEARANCE_HEIGHT := 1.8 # headroom ray above the landing point; blocked top rejects the mantle
const MANTLE_CLIMB_SECS := 0.5 # scripted climb, low ledge (<= 1.1 m) — pull up, then swing over
const MANTLE_CLIMB_SECS_TALL := 0.65 # scripted climb, med ledge (> 1.1 m)
const MANTLE_CLIMB_SECS_CONTAINER := 0.9 # container top (~2.0 m): longer pull-up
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
const PRONE_ADS_RECOIL_MULT := 0.6 # prone ADS is the steadiest pose (CODM); applied via PlayerMovement.recoil_pose_mult in player_combat.gd (camera+ray) and cod_vm_variant.gd (visual kick)
const CROUCH_TO_PRONE_SECS := 0.25 # hold Crouch this long while crouched to drop to prone (so a slide-end tap does not instantly prone the player)

# --- Dive ---
const DIVE_HOLD_SECS := 0.25
const DIVE_TRIPLE_TAP_SECS := 0.5 # each JUMP tap within this of the previous; third tap airborne dives (Patrick 2026-12-15)
const DIVE_UP_SPEED := 3.5
const DIVE_FORWARD_BOOST := 1.5
const DIVE_COOLDOWN_SECS := 0.4
const DIVE_LAUNCH_SPEED := 6.8 # minimum horizontal launch speed, in stick direction
const DIVE_MAX_SPEED := 8.0 # dive launch cap (= BHOP_MAX_SPEED)

# --- G-slide ---
const GSLIDE_BOOST := 1.38
const GSLIDE_MIN_AIR_SECS := 0.15

# --- ENGINE-SPEC §2 additions (Step 1) ---
const COYOTE_SECS := 0.12 # jump still fires this long after leaving a ledge; AIR state after it (was 0.08)
const JUMP_BUFFER_SECS := 0.12 # jump pressed this long before landing still fires on touchdown (bhop)
const ADS_MOVE_MULT := 0.55 # ADS target-speed multiplier (was missing: ADS never slowed movement)
const SLIDE_CAPSULE_HEIGHT := 0.9 # slide capsule shrink (was missing: slide kept stand height)
const PRONE_CAPSULE_HEIGHT := 0.68 # prone/downed/dead capsule; dive (AIR+diving) uses it too (was missing: dive kept stand height 1.8)
const LANDING_DIP_MIN_FALL := 6.0 # legacy alias of the soft-tier threshold
const LANDING_DIP_DEPTH := 0.05 # legacy alias of the soft-tier dip depth
const LANDING_DIP_SECS := 0.18 # legacy alias of the soft-tier dip duration
const LANDING_SLOW_FALL := 12.0 # legacy alias of the hard-tier threshold
# Landing tiers by fall speed: soft = dip only, momentum kept to
# sprint cap; hard = deeper/longer dip + clamp to walk + re-jump
# holdoff. Below soft: no dip, no clamp beyond sprint cap.
const LANDING_SOFT_MIN_FALL := 6.0
const LANDING_SOFT_DIP_DEPTH := 0.07 # metres, envelope peak
const LANDING_SOFT_DIP_SECS := 0.18
const LANDING_HARD_MIN_FALL := 12.0
const LANDING_HARD_DIP_DEPTH := 0.18
const LANDING_HARD_DIP_SECS := 0.32
const LANDING_HARD_SLOW_SECS := 0.45 # re-jump holdoff after a hard landing
const FALL_GRAVITY_MULT := 1.3 # falling is snappier than rising (jump arc asymmetry)
const APEX_GRAVITY_MULT := 0.85 # brief hang near apex (|vy| < APEX_BAND)
const APEX_BAND := 1.5 # m/s vertical speed band around apex
const JUMP_CUT_MULT := 0.55 # releasing Jump while rising cuts vy to this (variable height; bhop hold unaffected)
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
