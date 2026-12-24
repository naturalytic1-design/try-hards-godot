## PlayerMovement — the movement simulation + state machine.
## ENGINE-SPEC Step 1: §1 InputFrame seam + §2 movement state machine.
##
## CHARACTER CONTROLLER CORE: Call of Duty Movement in Godot 4 by
## TheHyper-Dev (Patrick order 2026-12-15: adapt that repo's
## movement system, ditch ours). Source:
## https://github.com/TheHyper-Dev/Call-of-Duty-Movement-in-Godot-4
## Theirs is C#; cod_core() below is a GDScript port of its
## mechanism (Quake-style ground friction + projected acceleration,
## sprint/tac/air accel multipliers), driven by our InputFrame and
## 13-state machine so our touch joystick, bots, slide,
## mantle, prone and FOV kick keep working. Adaptations are marked
## inline at cod_core(). Floor-snap/look-clamp remnants of the
## previous Garbaj core remain (MIT, credited in CREDITS.md).
##
## MIT License
## Copyright (c) 2024 TheHyper-Dev
## Permission is hereby granted, free of charge, to any person
## obtaining a copy of this software and associated documentation
## files (the "Software"), to deal in the Software without
## restriction, including without limitation the rights to use,
## copy, modify, merge, publish, distribute, sublicense, and/or
## sell copies of the Software, and to permit persons to whom the
## Software is furnished to do so, subject to the following
## conditions: The above copyright notice and this permission
## notice shall be included in all copies or substantial portions
## of the Software.
## THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
## EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
## OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
## NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
## HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
## WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
## FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
## OTHER DEALINGS IN THE SOFTWARE.
##
## INPUT: the sim reads ONLY InputFrame (scripts/input_frame.gd).
## A producer (TouchUI today; bots Step 5, netcode Step 7) enqueues
## one frame per physics tick via enqueue_input(); _physics_process
## consumes exactly one. Look delta arrives inside the frame
## (producer-scaled radians) and is applied to the view rig here —
## look no longer bypasses the sim. The legacy field feed
## (move_input / jump_held / crouch_held / crouch_pressed /
## sprint_held) survives as a compat ADAPTER for tests/tools: the
## setters write into a pending frame, the getters read the latest
## frame. Gameplay code must not use the adapter; TouchUI doesn't.
##
## STATE MACHINE (§2): 13 states, every transition through
## request_state() checked against TRANSITIONS. No code assigns
## `state` directly except _set_state (and the documented legacy
## current_pose/is_tac_sprinting adapter setters). Dive is AIR with
## the _diving flag (the §2 list has no DIVE state); the legacy
## Pose enum is a derived view of state for animation/viewmodel/
## combat readers that predate the state machine.
## DEAD/DOWNED arrive by signal from PlayerCombat (died/respawned/
## ads_changed — state machines talk by signals, §1). DOWNED is a
## real state (crawl, prone capsule/eye, no fire/jump/slide; exits
## only to DEAD or IDLE-revive) but deathmatch flow uses DEAD;
## downed/revive gameplay is BR (Step 6).
## LADDER: grab a LadderVolume by pushing toward it; climb/strafe/
## jump-off/crouch-drop/top-exit are real logic. No ladder-loop
## clip exists in the repo (UAL ClimbUp_1m is the mantle one-shot),
## so the rig shows the standing pose while climbing (Step 2 gap).
##
## Behaviours preserved from the pre-seam sim (Warzone tuning —
## spec §0 keep existing constants; deviation record in
## game_config.gd):
## - BO6 OMNIMOVEMENT: sprint / tac sprint / slide / dive in ANY
##   direction. Sprint/tac carry directional multipliers (forward
##   1.0 / strafe 0.95 / back 0.92, diagonals interpolate; stick
##   magnitude clamped to 1 so diagonal is never sqrt(2) fast).
##   Slide/dive direction = stick direction, NOT camera facing.
## - Walk ~4.8 (87% stick), sprint 5.5 (full deflection), tac 7.0.
## - Slide: speed > 5.0 + crouch tap, starts 7.15 m/s in the stick
##   direction, 0.95 s hold-speed, near-zero friction, downhill
##   gain, steep uphill ends it. Capsule shrinks to 0.9 m (§2).
## - Slide-cancel: jump keeps momentum into a bunny hop; fresh
##   sprint press cancels to sprint; crouch TAP (press+release,
##   hold still dives) cancels to crouch; ADS press cancels the
##   slide (ADS itself survives). ADS already held before the
##   slide does not cancel it.
## - Tac sprint + slide share ONE stamina pool (3 s tac, slide
##   costs 0.25, lockout until half refill, knife out = unlimited).
## - Bunny hop: hold Jump (or press within the 0.12 s jump buffer)
##   = auto re-jump on landing with momentum preserved, capped at
##   BHOP_MAX_SPEED 8.0. Coyote time 0.12 s: jump still fires just
##   after leaving a ledge; AIR state begins after the window.
##   Air control accel is 0.5x ground, total air speed capped at
##   max(entry speed, sprint) so air-strafing cannot gain speed.
## - Landing tiers: soft (fall > 6 m/s) dips camera 0.05 m/0.18 s,
##   momentum kept to sprint cap; hard (fall > 12 m/s) dips
##   0.14 m/0.32 s, clamps to walk, 0.45 s re-jump holdoff.
## - Layered camera: camera_offset (sprint/tac/slide/dive state
##   layer + landing-dip layer) and camera_pitch_offset_deg are
##   exposed; ADS zeroes every layer, reduced_motion scales them
##   by 0.25, and all layers ease back to zero (no permanent
##   offset). Pitch is consumer-applied: rig pitch is look-owned
##   and camera-child rotation is recoil-owned (viewmodel).
## - ADS move multiplier 0.55 (§2, new) on target speed.
## - Dive: hold Crouch 0.25 s mid-slide, or crouch TAP mid-air;
##   launch is in the stick direction (>= 6.8 m/s, cap 8.0),
##   lands prone. Crouch held from before the jump still g-slides.
## - G-slide: jump, hold Crouch through the landing = +38% boost.
## - Mantle: hold Jump near a ledge 0.7-1.4 m toward the stick
##   (camera forward on neutral stick); face probed at 5 heights,
##   ledge top at 3 offsets, headroom checked; scripted 0.5/0.65 s
##   climb, input locked, never a teleport.
## - Drop shot: fire + Crouch drops to prone while still shooting.
## - Low poses: hold Crouch to crouch, hold 0.25 s more to prone,
##   release/sprint to stand; drop-shot/dive prone is sticky.
## - Eye heights stand 1.7 / crouch 1.2 / slide 0.7 / prone 0.5;
##   FOV kick +5 sprint / +8 tac / +10 slide; slide camera roll.
class_name PlayerMovement
extends CharacterBody3D

## §2 states. Order is the spec's list order.
enum State {
	IDLE, WALK, SPRINT, TAC_SPRINT,
	CROUCH_IDLE, CROUCH_WALK,
	SLIDE, PRONE, AIR, MANTLE, LADDER, DOWNED, DEAD,
}

## Legacy pose view (animation/viewmodel/combat/tests). Derived
## from State; never the source of truth.
enum Pose { STAND, CROUCH, SLIDE, PRONE, DIVE, MANTLE }

## Transition table: state -> states it may enter. Anything not
## listed is rejected by request_state(). Ground locomotion
## (IDLE/WALK/SPRINT/TAC_SPRINT) and crouch (CROUCH_IDLE/
## CROUCH_WALK) are clusters; special states (SLIDE/PRONE/MANTLE/
## LADDER) have narrow exits; DOWNED exits only to DEAD or
## IDLE (revive); DEAD exits only to IDLE (respawn).
const TRANSITIONS := {
	State.IDLE: [State.WALK, State.SPRINT, State.TAC_SPRINT,
		State.CROUCH_IDLE, State.CROUCH_WALK, State.SLIDE, State.PRONE,
		State.AIR, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD],
	State.WALK: [State.IDLE, State.SPRINT, State.TAC_SPRINT,
		State.CROUCH_IDLE, State.CROUCH_WALK, State.SLIDE, State.PRONE,
		State.AIR, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD],
	State.SPRINT: [State.IDLE, State.WALK, State.TAC_SPRINT,
		State.CROUCH_IDLE, State.CROUCH_WALK, State.SLIDE, State.PRONE,
		State.AIR, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD],
	State.TAC_SPRINT: [State.IDLE, State.WALK, State.SPRINT,
		State.CROUCH_IDLE, State.CROUCH_WALK, State.SLIDE, State.PRONE,
		State.AIR, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD],
	State.CROUCH_IDLE: [State.IDLE, State.WALK, State.SPRINT,
		State.CROUCH_WALK, State.SLIDE, State.PRONE,
		State.AIR, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD],
	State.CROUCH_WALK: [State.IDLE, State.WALK, State.SPRINT,
		State.CROUCH_IDLE, State.SLIDE, State.PRONE,
		State.AIR, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD],
	# Slide: jump (AIR), timer/cancel (crouch or sprint cluster),
	# dive (AIR+diving), ledge (AIR). No mantle/ladder/prone direct.
	State.SLIDE: [State.CROUCH_IDLE, State.CROUCH_WALK, State.IDLE,
		State.WALK, State.SPRINT, State.TAC_SPRINT, State.AIR,
		State.DOWNED, State.DEAD],
	# Prone: crouch tap / release (crouch cluster), sprint or jump
	# stand-up. No slide/tac/mantle/ladder direct (stand first).
	State.PRONE: [State.CROUCH_IDLE, State.CROUCH_WALK, State.IDLE,
		State.WALK, State.SPRINT, State.AIR, State.MANTLE, State.DOWNED, State.DEAD],
	# Air: land (ground/crouch clusters), g-slide, dive-land prone,
	# grab a ladder. No air mantle (mantle is a grounded jump-press).
	State.AIR: [State.IDLE, State.WALK, State.SPRINT, State.TAC_SPRINT,
		State.CROUCH_IDLE, State.CROUCH_WALK, State.SLIDE, State.PRONE,
		State.LADDER, State.DOWNED, State.DEAD],
	# Mantle: completes to ground, or falls off (AIR). Input locked.
	State.MANTLE: [State.IDLE, State.WALK, State.SPRINT, State.AIR,
		State.DOWNED, State.DEAD],
	# Ladder: top/bottom exit to ground, jump/crouch detach to AIR.
	State.LADDER: [State.IDLE, State.WALK, State.SPRINT, State.AIR,
		State.DOWNED, State.DEAD],
	# Downed: bleed out (DEAD) or revive (IDLE). Nothing else.
	State.DOWNED: [State.IDLE, State.DEAD],
	# Dead: respawn only.
	State.DEAD: [State.IDLE],
}

signal stepped # a footstep (audio hook) — gait-stride ground travel
signal stepped_detail(kind: String, surface: String, left_foot: bool) # gait/surface/foot for audio
signal state_changed(from_state: int, to_state: int)
signal action_sound(kind: String) # slide/mantle/land_soft/land_hard/dive_land (audio hook)

# --- Movement core state (Patrick 2026-12-15: adapt TheHyper-Dev
# Call-of-Duty-Movement-in-Godot-4, MIT, ditch the old Garbaj lerp
# core). Theirs is C#; this is a GDScript port of its MECHANISM
# (Quake-style ground friction + projected acceleration, sprint/tac
# accel multipliers, air accel fraction — tuning in GameConfig
# MOVE_*), driven by our InputFrame/state machine so touch stick,
# bots, slide/mantle/prone and the FOV kick keep working. Their
# speeds (base 5 / sprint x1.4 / tac x1.7) are NOT adopted: Patrick
# table walk 4.8 / sprint 5.5 / tac 7.0 stands. Credit: CREDITS.md.
var accel := GameConfig.MOVE_ACCEL # current accel rate (inspectable)
var direction := Vector3.ZERO # wish direction, world space
var gravity_vec := Vector3.ZERO # vertical velocity vector
var snap := Vector3.ZERO # floor snap (see _garbaj_snap)

## References (wired by main.gd).
@export var view_rig: Node3D # yaw/pitch; the camera is its child
@export var viewmodel: Node3D # first-person gun, lowered on tac sprint
@export var character_anim: Node # CharacterAnimation driver (optional)
var _drive_tick := 0 # LOD drive throttle counter (perf-cpu-dec23)
var _drive_last_pose := -1
var _drive_last_state := -1
static var perf_drive_calls := 0 # probe: CharacterAnimation.drive() calls
static var perf_drive_skips := 0 # probe: throttled drive ticks
var world_model: WorldModel = null # §6 own body (shadow-only + legs)

## Current §2 state. Read freely; change ONLY via request_state().
var state: int = State.IDLE
var speed := 0.0 # horizontal speed, m/s (measured after move)
## Animation speed (Patrick 2026-12-17): sprinting into a container
## zeroed velocity, so legs stopped dead while he kept pushing.
## CODM keeps the gait cycling against the wall: when intended
## speed is high but actual is blocked, anim reads intended.
var anim_speed := 0.0
var anim_move_dir := Vector2.ZERO # camera-local (strafe, forward)
var _wish_dir_cur := Vector3.ZERO
var _wish_mag_cur := 0.0
var _target_speed_cur := 0.0
## Buttery camera (Patrick 2026-12-17): look was applied only on
## the 60 Hz physics tick, so turning stepped on faster displays
## and touch drags quantized. Local player: physics sets the
## target, _process springs the rig to it at render rate with a
## stiff critically-damped spring (omega 55; 40 added ~50 ms of
## settle lag that read as tracking drag at low FPS).
var smooth_look := false
var _look_target := Vector2.ZERO # (yaw, pitch)
var _look_vel := Vector2.ZERO
var _look_init := false
var _previewed_look := Vector2.ZERO # look already added to target at render rate, subtracted on the tick
var lean_target := 0.0 # §3 lean input -1..1 from the current frame (Layer C spine roll)
var lean_amount := 0.0 # eased lean -1..1 from input, BEFORE the wall clamp
# Wall clamp (lean into a wall must not clip the camera through it):
# lean_clamp_factor 0..1 scales lean_amount down to lean_effective,
# the value camera roll/offset, spine and net snapshot actually use.
var lean_clamp_factor := 1.0
var lean_effective := 0.0
var _lean_clamp_side := 0 # sign of the side the factor was computed for
var stamina := 1.0 # 0..1 shared tac+slide pool
var knife_out := false # equipment state (unlimited tac), not input
## ADS confirmed by combat (ads_changed signal). Zeroes the
## sprint/tac camera tilt and applies the §2 ADS move multiplier.
var ads_active := false
## Sprint-break (BO6 feel, 2026-12-21): a FIRE or ADS press while
## sprinting/tac-sprinting breaks the sprint — the gun comes up
## (combat's sprint-out timer gates the first shot) instead of the
## press doing nothing until the tap-toggle is switched off. The
## latch holds while either sprint input stays held, so sprint
## only re-engages on a fresh press (BO6 re-sprint rule). Bots feed
## the same InputFrame, so their sprint breaks the same way.
var sprint_broken := false
## Prone ADS recoil multiplier, exposed for combat/viewmodel.
var prone_ads_recoil_mult: float = GameConfig.PRONE_ADS_RECOIL_MULT
## Landing feedback (§2): fall speed of the last landing and the
## current camera dip offset (metres, >= 0). Read by tests/HUD.
var last_landing_fall_speed := 0.0
var landing_dip := 0.0
## Landing tier of the last touchdown: 0 none / 1 soft / 2 hard
## (see GameConfig LANDING_SOFT_*/LANDING_HARD_*).
var landing_tier := 0
## Reduced-motion setting (consumer/settings writes this): scales
## every layered camera value by GameConfig.REDUCED_MOTION_SCALE.
var reduced_motion := false
## Intelligent Movement assists (Patrick 2026-12-19): settings
## toggles, defaults preserve his rules (sprint/mantle OFF,
## crouch ON). main._apply_settings writes these.
var sprint_assist := false
var mantle_assist := false
var crouch_assist := true
# Button modes (Phase 2, main._apply_settings writes these;
# defaults = current behaviour). crouch_tap_mode: crouch bit is a
# toggle, so it must not auto-prone or dive on slide-hold.
# prone_button_enabled: PRONE bit drives prone; crouch-hold no
# longer auto-prones.
var crouch_tap_mode := false
var prone_button_enabled := false
# Stun penalties (Phase 6): combat writes these from stun state;
# 1.0 = unaffected. Speed mult scales target speed, look mult
# scales frame look delta (bots' turn rate included - honest).
var external_speed_mult := 1.0
var external_look_mult := 1.0
## Layered camera values, refreshed every tick. camera_offset is
## the TOTAL applied offset (state layer + landing layer), local
## space, added to pose eye height on the view rig. It eases back
## to Vector3.ZERO whenever no layer is active.
var camera_offset := Vector3.ZERO
var camera_offset_layer := Vector3.ZERO # sprint/tac/slide/dive layer only
var camera_pitch_offset_deg := 0.0 # slide/dive pitch layer (consumer-applied)
# Camera recoil (Patrick 2026-12-20 gun-feel dig): the pattern used
# to move only the RAY — shots climbed above a still crosshair, so
# spray felt like hits not registering. Now most of each pattern
# step kicks the actual camera (combat keeps the rest as ray
# offset, total climb unchanged) and RECOIL_RECOVERY_FRAC of it
# eases back after firing stops, Blood Strike/CODM style. Pulling
# down during the spray still counters the climb.
const RECOIL_RECOVERY_FRAC := 0.6
const RECOIL_RECOVERY_DELAY := 0.14 # s after last shot before recovery
const RECOIL_RECOVERY_DEG_PER_SEC := 9.0
var _recoil_recover := Vector2.ZERO # deg (pitch, yaw) still owed back
var _since_recoil_kick := 99.0
var recoil_kick_total_deg := 0.0 # diagnostics/tests: pitch kicked this life

# Screen shake (Patrick 2026-12-20 Phase 5): trauma 0..1 fed by
# explosion / near-miss / damage / landing, amplitude = trauma^2
# (small hits barely move the camera, stacked trauma hits hard),
# decaying linearly. Offset + roll only - the look target itself
# is never shaken, so aim returns exactly where the player left
# it. shake_intensity is the settings slider (0 = off).
var shake_intensity := 1.0
var trauma := 0.0
var shake_offset := Vector3.ZERO # metres, camera-local
var shake_roll_deg := 0.0
var _shake_t := 0.0
var _shake_phase := 0.0
const TRAUMA_DECAY_PER_SEC := 1.4
const SHAKE_POS_AMP_M := 0.055
const SHAKE_ROLL_AMP_DEG := 2.4

# Death cam (Patrick 2026-12-20 Phase 7): local player only
# (main sets death_cam_enabled; bots never run it — their rig yaw
# is their aim). On death the eye falls to the ground over
# DEATH_CAM_FALL_SECS with a body roll, and the look eases onto
# the killer's direction so the shot reads before the killcam /
# respawn. Unknown killer (fall/suicide): fall + roll in place.
# Respawn clears it; look input is suppressed while it runs.
var death_cam_enabled := false
var death_cam_active := false
const DEATH_CAM_EYE_M := 0.35
const DEATH_CAM_FALL_SECS := 0.85
const DEATH_CAM_ROLL_DEG := 32.0
var _death_cam_t := 0.0
var _death_killer_pos := Vector3.ZERO
var _death_roll_sign := 1.0

func begin_death_cam(from_pos: Vector3) -> void:
	if not death_cam_enabled:
		return
	death_cam_active = true
	_death_cam_t = 0.0
	_death_killer_pos = from_pos
	_death_roll_sign = 1.0
	if from_pos != Vector3.ZERO:
		var to_killer := from_pos - global_position
		to_killer.y = 0.0
		if to_killer.length() > 0.05:
			# Fall away from the shot side.
			_death_roll_sign = -1.0 if to_killer.normalized() \
				.dot(camera_right()) > 0.0 else 1.0

func end_death_cam() -> void:
	death_cam_active = false
	_death_cam_t = 0.0

## 0..1 fall progress, smoothstepped (tests/HUD).
func death_cam_fall() -> float:
	if not death_cam_active:
		return 0.0
	var p := clampf(_death_cam_t / DEATH_CAM_FALL_SECS, 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)

func death_cam_eye_height() -> float:
	return _eye_height

## Advance the death cam one tick (DEAD branch + tests).
func tick_death_cam(delta: float) -> void:
	if not death_cam_active or delta <= 0.0:
		return
	_death_cam_t += delta
	if _death_killer_pos == Vector3.ZERO or view_rig == null:
		return
	if not _look_init:
		_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
		_look_init = true
	var to := _death_killer_pos - view_rig.global_position
	if Vector2(to.x, to.z).length() < 0.05:
		return
	var desired_yaw := atan2(-to.x, -to.z)
	var desired_pitch := clampf(
		atan2(to.y, Vector2(to.x, to.z).length()), -0.10, 0.45)
	var blend := 1.0 - exp(-3.2 * delta)
	_look_target.x += wrapf(desired_yaw - _look_target.x, -PI, PI) * blend
	_look_target.y = lerpf(_look_target.y, desired_pitch, blend)
	if not smooth_look:
		view_rig.rotation = Vector3(_look_target.y, _look_target.x,
			view_rig.rotation.z)

func add_trauma(amount: float) -> float:
	if amount > 0.0:
		trauma = clampf(trauma + amount * shake_intensity, 0.0, 1.0)
	return trauma

## Advance the shake one tick (called from _update_fov_and_roll;
## public so tests can step it without a full physics frame).
func tick_shake(delta: float) -> void:
	_shake_t += delta
	trauma = maxf(0.0, trauma - TRAUMA_DECAY_PER_SEC * delta)
	if trauma <= 0.001:
		trauma = 0.0
		shake_offset = Vector3.ZERO
		shake_roll_deg = 0.0
		return
	var amp := trauma * trauma
	var t := _shake_t
	var ph := _shake_phase
	shake_offset = Vector3(
		(sin(t * 47.0 + ph) + 0.6 * sin(t * 71.0 + ph * 1.7)) / 1.6,
		(sin(t * 53.0 + ph * 2.3) + 0.6 * sin(t * 83.0 + ph)) / 1.6,
		0.0) * SHAKE_POS_AMP_M * amp
	shake_roll_deg = (sin(t * 41.0 + ph * 3.1) 		+ 0.6 * sin(t * 67.0 + ph * 0.7)) / 1.6 * SHAKE_ROLL_AMP_DEG * amp

## Pose recoil multiplier, single source for combat (camera+ray
## pattern) and the viewmodel (visual kick): prone ADS is the
## steadiest pose; every other pose/ADS combo is x1. Applying the
## same mult on both sides keeps the 70/30 split and the visual
## kick in proportion (decouple audit 2026-12-20: the mult was
## exposed but applied nowhere).
func recoil_pose_mult(is_ads: bool) -> float:
	if is_ads and state == State.PRONE:
		return prone_ads_recoil_mult
	return 1.0

func add_recoil_kick(pitch_deg: float, yaw_deg: float) -> bool:
	if view_rig == null:
		return false
	add_recoil_kick_applied(pitch_deg, yaw_deg)
	return true

## Kick the camera and report what ACTUALLY applied (deg pitch,
## yaw). At the +-89 deg pitch clamp part of the kick cannot
## apply; combat routes that unapplied share back to the ray so
## camera + ray still equals the pattern step. No view rig =
## Vector2.ZERO applied, ray keeps it all.
func add_recoil_kick_applied(pitch_deg: float, yaw_deg: float) -> Vector2:
	var applied := _add_kick_applied(pitch_deg, yaw_deg, RECOIL_RECOVERY_FRAC)
	recoil_kick_total_deg += applied.x
	return applied

## Drop any owed camera recovery. Respawn / external look snap:
## the recovery queue belongs to the look target it kicked, so a
## teleported look must not inherit a pull from the last life.
func clear_recoil_recovery() -> void:
	_recoil_recover = Vector2.ZERO
	_since_recoil_kick = 99.0

## Aim punch (Phase 5): being hit kicks the look target, then
## most of it eases back through the recoil recovery queue (the
## player keeps a small permanent offset to correct, like CODM).
func add_aim_punch(pitch_deg: float, yaw_deg: float) -> bool:
	return _add_kick(pitch_deg, yaw_deg, 0.85)

## Melee lunge (Phase 6): burst horizontal velocity toward a
## target point, speed scaled by distance so the lunge closes
## the gap without overshooting through the victim. Ground
## friction bleeds it like any momentum; air cap still applies.
func lunge_toward(point: Vector3) -> float:
	var to := point - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 0.05:
		return 0.0
	var speed := clampf(dist * 4.2, 7.0, 12.0)
	var dir := to / dist
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	return speed

## Aim assist for the lunge: swing the look target a fraction of
## the way onto a point (never a full snap - the player still
## owns the final aim).
func face_toward(point: Vector3, frac: float = 0.55) -> bool:
	if view_rig == null:
		return false
	if not _look_init:
		_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
		_look_init = true
	var to := point - view_rig.global_position
	if to.length() < 0.05:
		return false
	var desired_yaw := atan2(-to.x, -to.z)
	var desired_pitch := atan2(to.y, Vector2(to.x, to.z).length())
	var yaw_err := wrapf(desired_yaw - _look_target.x, -PI, PI)
	_look_target.x += yaw_err * clampf(frac, 0.0, 1.0)
	_look_target.y = clampf(_look_target.y 		+ (desired_pitch - _look_target.y) * clampf(frac, 0.0, 1.0),
		deg_to_rad(-89.0), deg_to_rad(89.0))
	if not smooth_look:
		view_rig.rotation = Vector3(_look_target.y, _look_target.x,
			view_rig.rotation.z)
	return true

func _add_kick(pitch_deg: float, yaw_deg: float, recovery_frac: float) -> bool:
	if view_rig == null:
		return false
	_add_kick_applied(pitch_deg, yaw_deg, recovery_frac)
	return true

## Applied-kick core: recovery is owed only on the part of the
## kick that survived the pitch clamp — owing recovery on the
## clamped-away part pulled the camera below its pre-shot pitch.
func _add_kick_applied(pitch_deg: float, yaw_deg: float,
		recovery_frac: float) -> Vector2:
	if view_rig == null:
		return Vector2.ZERO
	if not _look_init:
		_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
		_look_init = true
	var pitch_before := _look_target.y
	_look_target.y = clampf(_look_target.y + deg_to_rad(pitch_deg),
		deg_to_rad(-89.0), deg_to_rad(89.0))
	_look_target.x -= deg_to_rad(yaw_deg)
	if not smooth_look:
		view_rig.rotation = Vector3(_look_target.y, _look_target.x,
			view_rig.rotation.z)
	var applied := Vector2(rad_to_deg(_look_target.y - pitch_before), yaw_deg)
	_recoil_recover += applied * recovery_frac
	_since_recoil_kick = 0.0
	return applied

func _update_recoil_recovery(delta: float) -> void:
	_since_recoil_kick += delta
	if _recoil_recover.length() < 0.001 or _since_recoil_kick < RECOIL_RECOVERY_DELAY:
		return
	var step := _recoil_recover.move_toward(Vector2.ZERO,
		RECOIL_RECOVERY_DEG_PER_SEC * delta)
	var give_back := _recoil_recover - step
	var pitch_before := _look_target.y
	_look_target.y = clampf(_look_target.y - deg_to_rad(give_back.x),
		deg_to_rad(-89.0), deg_to_rad(89.0))
	_look_target.x += deg_to_rad(give_back.y)
	# Only drain what the clamp let through; the rest stays owed.
	var given := rad_to_deg(pitch_before - _look_target.y)
	_recoil_recover = step + Vector2(give_back.x - given, 0.0)
	if not smooth_look and view_rig != null:
		view_rig.rotation = Vector3(_look_target.y, _look_target.x,
			view_rig.rotation.z)

func set_reduced_motion(on: bool) -> void:
	reduced_motion = on

func motion_scale() -> float:
	return GameConfig.REDUCED_MOTION_SCALE if reduced_motion else 1.0

## Current camera roll (deg), the sprint/tac tilt + slide roll layer.
var camera_roll_deg: float:
	get:
		return _camera_roll

## Last frame the sim consumed (combat reads buttons from here,
## deduped by tick). Null until the first tick.
var current_frame: InputFrame = null
## Frames dropped because the queue overflowed (producer faster
## than the sim — pause/menu safety, see TouchUI).
var dropped_input_frames := 0
## Frames consumed so far (combat dedupes its button pass on this).
var consumed_frames := 0

const INPUT_QUEUE_CAP := 256
var _input_queue: Array[InputFrame] = []
var _legacy_frame := InputFrame.new() # adapter pending frame
var _legacy_active := false # adapter setters used; producer enqueue clears it
var _sim_tick := 0

var is_tac_sprinting: bool:
	get:
		return state == State.TAC_SPRINT
	set(value): # legacy adapter (tests/tools): force the state
		_force_state(State.TAC_SPRINT if value else State.SPRINT)

var is_sliding: bool:
	get:
		return state == State.SLIDE

var is_diving: bool:
	get:
		return _diving

## World-space slide/dive direction (TPS body facing + prone landing).
var slide_dir: Vector3:
	get:
		return _slide_dir
var dive_dir: Vector3:
	get:
		return _dive_dir
## Pivot intensity 0..1, mirrored from CharacterAnimation.
## pivot_signal() in _drive_anim — the animation driver is the
## single source of truth for whether a pivot clip plays (busy/
## cooldown/priority included); camera roll reads this mirror.
## Movement must NOT recompute its own reversal read here: the old
## velocity-vs-stick pivot_amount leaned the camera into pivots
## the body never played, and missed pivots it did (Patrick
## 2026-12-19 pivot desync).
var pivot_amount := 0.0
## Last footstep surface tag ("concrete" default; meta/group override).
var last_step_surface := "concrete"
## Contact point/normal of the last footfall's downward surface ray
## (FootstepSurface.detect) — particle spawn reads these; hit=false
## when the ray found no world underfoot (skip the puff).
var last_step_position := Vector3.ZERO
var last_step_normal := Vector3.UP
var last_step_hit := false

## Slide progress 0..1 for the viewmodel cant. 0 = not sliding.
var slide_progress: float:
	get:
		if state != State.SLIDE or GameConfig.SLIDE_SECS <= 0.0:
			return 0.0
		return clampf(1.0 - _slide_timer / GameConfig.SLIDE_SECS, 0.0, 1.0)

## Directional slide lean (Patrick 2026-12-19, gap 1): the slide
## direction in CAMERA space — x = lateral (-1 left .. +1 right),
## y = forward (-1 back .. +1 forward). Drives camera roll, the
## FPV stance cant and the TPS bank, so a side/back slide leans
## differently from a forward one (the BlendSpace2D read, without
## a second blend tree). ZERO when not sliding. Follows steering:
## _slide_dir bends, so the lean bends with it.
var slide_lean: Vector2:
	get:
		if state != State.SLIDE:
			return Vector2.ZERO
		return Vector2(_slide_dir.dot(camera_right()),
			_slide_dir.dot(camera_forward()))

## Camera roll target (deg) for a slide lean: proportional, not
## binary. Right slide +8, left -8, forward +2.8 baseline cant,
## backward -2.8, diagonals in between (clamped).
static func slide_camera_roll_deg(lean: Vector2) -> float:
	return GameConfig.CAMERA_ROLL_SLIDE_DEG * clampf(
		lean.x * GameConfig.SLIDE_LEAN_LAT_W
		+ lean.y * GameConfig.SLIDE_LEAN_FWD_W, -1.0, 1.0)

## Legacy pose view of the state machine.
var current_pose: int:
	get:
		match state:
			State.CROUCH_IDLE, State.CROUCH_WALK:
				return Pose.CROUCH
			State.SLIDE:
				return Pose.SLIDE
			State.PRONE, State.DOWNED, State.DEAD:
				return Pose.PRONE
			State.AIR:
				return Pose.DIVE if _diving else Pose.STAND
			State.MANTLE:
				return Pose.MANTLE
			_:
				return Pose.STAND
	set(value): # legacy adapter (tests/tools): force the state
		match value:
			Pose.CROUCH:
				_force_state(State.CROUCH_IDLE)
			Pose.SLIDE:
				_force_state(State.SLIDE)
			Pose.PRONE:
				_force_state(State.PRONE)
			Pose.DIVE:
				_diving = true
				_force_state(State.AIR)
			Pose.MANTLE:
				_force_state(State.MANTLE)
			_:
				_diving = false
				_force_state(State.IDLE)

# --- Legacy input adapter (tests/tools only — see header) ---
var move_input: Vector2:
	get:
		return _latest_frame().move
	set(value):
		_legacy_active = true
		_legacy_frame.move = value

var jump_held: bool:
	get:
		return _latest_frame().is_held(InputFrame.Btn.JUMP)
	set(value):
		_legacy_set_held(InputFrame.Btn.JUMP, value)

var crouch_held: bool:
	get:
		return _latest_frame().is_held(InputFrame.Btn.CROUCH)
	set(value):
		_legacy_set_held(InputFrame.Btn.CROUCH, value)

var sprint_held: bool:
	get:
		return _latest_frame().is_held(InputFrame.Btn.SPRINT)
	set(value):
		_legacy_set_held(InputFrame.Btn.SPRINT, value)

var crouch_pressed: bool: # edge: crouch TAP (slide entry/prone exit)
	get:
		return _latest_frame().was_pressed(InputFrame.Btn.CROUCH)
	set(value):
		_legacy_active = true
		if value:
			_legacy_frame.pressed |= InputFrame.Btn.CROUCH
		else:
			_legacy_frame.pressed &= ~InputFrame.Btn.CROUCH

func _legacy_set_held(button: int, value: bool) -> void:
	_legacy_active = true
	var was: bool = _legacy_frame.is_held(button)
	if value:
		_legacy_frame.buttons |= button
		if not was:
			_legacy_frame.pressed |= button
	else:
		_legacy_frame.buttons &= ~button
		if was:
			_legacy_frame.released |= button

func _latest_frame() -> InputFrame:
	if not _input_queue.is_empty():
		return _input_queue[_input_queue.size() - 1]
	if _legacy_active:
		return _legacy_frame
	if current_frame != null:
		return current_frame
	return _legacy_frame

## Producer entry point (TouchUI / bots / netcode): enqueue one
## frame for a future tick. Ring-capped; oldest dropped on overflow.
func enqueue_input(frame: InputFrame) -> void:
	_legacy_active = false # a real producer takes over from the adapter
	_input_queue.append(frame)
	if _input_queue.size() > INPUT_QUEUE_CAP:
		_input_queue.pop_front()
		dropped_input_frames += 1

func queued_input_count() -> int:
	return _input_queue.size()

# --- State machine core ---

static func can_transition(from_state: int, to_state: int) -> bool:
	if from_state == to_state:
		return true
	return TRANSITIONS.get(from_state, []).has(to_state)

## The ONE door every transition goes through (§2). Returns false
## and changes nothing when the table rejects the move.
func request_state(next_state: int) -> bool:
	if next_state == state:
		return true
	if not can_transition(state, next_state):
		return false
	_set_state(next_state)
	return true

func _set_state(next_state: int) -> void:
	var from_state := state
	state = next_state
	if next_state != State.AIR:
		_diving = false
	if next_state != State.LADDER:
		_ladder = null
	state_changed.emit(from_state, next_state)
	if next_state == State.SLIDE:
		action_sound.emit("slide")
	elif next_state == State.MANTLE:
		action_sound.emit("mantle")

## Adapter-only bypass (legacy setters above). Gameplay code must
## use request_state(); this exists so pre-seam tests/tools that
## poked current_pose/is_tac_sprinting keep working.
func _force_state(next_state: int) -> void:
	if next_state != state:
		_set_state(next_state)

func state_name() -> String:
	return State.keys()[state]

# --- Combat signal handlers (§1: SMs talk by signals) ---

func on_combat_died() -> void:
	request_state(State.DEAD)
	velocity.x = 0.0
	velocity.z = 0.0

func on_combat_respawned() -> void:
	end_death_cam()
	# Respawn is the one legal exit from DEAD (and a revive from
	# DOWNED). From any other state this is a no-op reset of the
	# transient timers so a fresh life never inherits a slide.
	if state == State.DEAD or state == State.DOWNED:
		request_state(State.IDLE)
	_slide_timer = 0.0
	_air_time = 0.0
	_coyote_timer = 0.0
	_vertical_speed = 0.0
	velocity = Vector3.ZERO
	clear_recoil_recovery() # fresh life inherits no camera pull

func set_ads_active(on: bool) -> void:
	ads_active = on

## BR downed entry (Step 6 revive loop builds on this). Real
## state now: crawl + prone capsule/eye, exits DEAD/IDLE only.
func enter_downed() -> bool:
	return request_state(State.DOWNED)

func revive() -> bool:
	return request_state(State.IDLE)

# --- Internals ---
var _vertical_speed: float: # gravity_vec.y (Garbaj storage)
	get:
		return gravity_vec.y
	set(value):
		gravity_vec.y = value
var _slide_timer := 0.0
var _slide_cooldown := 0.0
var _dive_cooldown := 0.0
var _land_slow_timer := 0.0
var _crouch_hold_timer := 0.0
var _air_time := 0.0
var _coyote_timer := 0.0
var _stamina_locked_out := false
var _prev_sprint_held := false # slide-cancel fires on a FRESH press only
var _prev_crouch_held := false # crouch rising edge = slide/dive tap
var _since_jump_press := 999.0 # seconds since last JUMP press edge (triple-tap dive)
var _jump_tap_count := 0 # consecutive quick JUMP taps; 3rd airborne dives
var _triple_tap_dive_pending := false
var _just_jumped := false
var _diving := false
var _prone_hold_timer := 0.0
var _prone_hold_exit := false
var _mantle_timer := 0.0
var _mantle_cooldown := 0.0 # no instant re-mantle on the landing edge
var _mantle_duration := GameConfig.MANTLE_CLIMB_SECS
var _mantle_high := false # ledge > MANTLE_MED_HEIGHT: high climb, else low vault (FPV anim split)
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_warp: Dictionary = {} # MantleMotionWarp, validated case only
var _mantle_warp_active := false # tests / FPV feed
var _ladder: LadderVolume = null
var _ladder_regrab_timer := 0.0 # after top-exit/jump-off, don't instantly re-grab
var _eye_height := GameConfig.STAND_VIEW_HEIGHT
var _fov_kick := 0.0
## Read-only exposure of the sprint/tac/slide FOV kick (deg) for
## the viewmodel controller, which owns the final camera FOV
## write (hip/ADS lerp + kick). Without this the controller's
## per-frame lerp overwrote the kick every frame (fix-all #7).
var fov_kick: float:
	get:
		return _fov_kick
var _camera_roll := 0.0
var _turn_lean_deg := 0.0 # smoothed look-turn lean (body feel)
var gait_bob := Vector3.ZERO # current bob offset (tests/diagnostics)
var _slide_dir := Vector3.FORWARD
var _dive_dir := Vector3.FORWARD
var _slide_entry_speed := GameConfig.SLIDE_ENTRY_SPEED
var _prev_jump_held := false
var _jump_cut_done := false
var _step_left := false
var _was_grounded := true
var _camera: Camera3D
var _step_accum := 0.0
var _landing_dip_timer := 0.0
var _landing_dip_depth_cur := 0.0 # active tier's dip depth/secs
var _landing_dip_secs_cur := GameConfig.LANDING_SOFT_DIP_SECS
var _jump_buffer_timer := 0.0
var _slide_age := 0.0
var _slide_just_started := false # entry tick: its crouch tap must not arm the crouch-cancel
var _slide_crouch_cancel_armed := false
var _prev_ads_active := false
var _ads_slide_cancel_pending := false
var _camera_offset_cur := Vector3.ZERO
var _camera_pitch_cur := 0.0
var _want_tac := false # this tick's tac request (stamina/FOV/tilt)

func _ready() -> void:
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	if view_rig != null:
		_camera = view_rig.get_node_or_null("Camera3D") as Camera3D
		view_rig.position = Vector3(0.0, _eye_height, 0.0)

## Consume exactly one frame for this tick: queued producer frame
## if present, else the legacy adapter frame, else held-state reuse.
func _consume_input() -> InputFrame:
	_sim_tick += 1
	var frame: InputFrame
	if not _input_queue.is_empty():
		frame = _input_queue.pop_front()
	elif _legacy_active:
		frame = _legacy_frame.duplicate_frame()
		frame.tick = _sim_tick
		# Edges fire once: clear them from the pending adapter frame.
		_legacy_frame.pressed = 0
		_legacy_frame.released = 0
	elif current_frame != null:
		frame = current_frame.held_only(_sim_tick)
	else:
		frame = InputFrame.new(_sim_tick)
	current_frame = frame
	consumed_frames += 1
	return frame

## Garbaj _input look, adapted: Garbaj rotates on mouse motion
## (rotate_y/head.rotate_x, pitch clamped +-89 deg, mouse_sense
## 0.1). Here the producer scales touch/mouse/gyro into
## frame.look_delta radians (Step 1 seam); the sim applies yaw +
## the same verbatim +-89 deg pitch clamp to the view rig.
## Garbaj's _process camera interpolation (cam_accel toplevel
## smoothing for >60 Hz displays) is NOT taken: our camera carries
## the viewmodel rig, and Godot 4 physics interpolation is the
## engine-level equivalent — enabling it is a project-wide feel
## change, out of this integration's scope (documented deviation).
func _apply_look(frame: InputFrame) -> void:
	# Stun turn penalty scales the whole look delta.
	var look_delta := frame.look_delta * external_look_mult
	# Turn lean: fast look yaw leans the body into the turn.
	_turn_lean_deg = lerpf(_turn_lean_deg,
		clampf(look_delta.x * 90.0, -2.5, 2.5), 0.35)
	if view_rig == null or look_delta == Vector2.ZERO:
		return
	if smooth_look:
		if not _look_init:
			_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
			_look_init = true
		# Subtract whatever the render-rate preview already added.
		var rest: Vector2 = look_delta - _previewed_look * external_look_mult
		_previewed_look = Vector2.ZERO
		_look_target.x -= rest.x
		_look_target.y = clampf(_look_target.y - rest.y,
			deg_to_rad(-89.0), deg_to_rad(89.0))
		return
	var euler: Vector3 = view_rig.rotation
	euler.y -= look_delta.x
	euler.x = clampf(euler.x - look_delta.y,
		deg_to_rad(-89.0), deg_to_rad(89.0))
	# Keep the camera roll the movement code owns (slide roll on z).
	view_rig.rotation = Vector3(euler.x, euler.y, euler.z)

## Stick move vector -> world wish direction. NOTE the sign:
## Godot forward is -Z and move.y = +1 means forward (stick up),
## so the Z component is -move.y. The external code Patrick pasted
## used +input_dir.y, which is correct only when input_dir.y is
## already screen-space (down = +y); our InputFrame move.y is
## forward-positive, so +move.y here would run BACKWARD on stick-up.
## Proven by test_joystick_direction sign tests.
static func wish_direction(basis: Basis, move: Vector2) -> Vector3:
	var dir: Vector3 = basis * Vector3(move.x, 0.0, -move.y)
	if dir.length_squared() > 0.0001:
		return dir.normalized()
	return Vector3.ZERO

## Omnimovement directional multiplier for sprint/tac target speed,
## keyed off dot(wish_dir, camera_forward): forward 1.0, strafe
## 0.95, back 0.92, diagonals interpolate between the anchors.
static func directional_multiplier(wish_dir: Vector3, cam_forward: Vector3) -> float:
	if wish_dir.length_squared() < 0.0001:
		return GameConfig.OMNI_FORWARD_MULT
	var d: float = clampf(wish_dir.normalized().dot(cam_forward.normalized()), -1.0, 1.0)
	if d >= 0.0:
		return lerpf(GameConfig.OMNI_STRAFE_MULT, GameConfig.OMNI_FORWARD_MULT, d)
	return lerpf(GameConfig.OMNI_STRAFE_MULT, GameConfig.OMNI_BACK_MULT, -d)

## Per-state accel coefficient + ground friction (GameConfig
## ACCEL_*/FRICTION_*). Returns Vector2(accel, friction).
static func accel_friction_for_state(p_state: int, grounded: bool, want_tac: bool) -> Vector2:
	if not grounded:
		return Vector2(GameConfig.ACCEL_AIR, GameConfig.FRICTION_AIR)
	if want_tac:
		return Vector2(GameConfig.ACCEL_TAC, GameConfig.FRICTION_TAC)
	match p_state:
		State.SPRINT, State.TAC_SPRINT:
			return Vector2(GameConfig.ACCEL_SPRINT, GameConfig.FRICTION_SPRINT)
		State.CROUCH_IDLE, State.CROUCH_WALK:
			return Vector2(GameConfig.ACCEL_CROUCH, GameConfig.FRICTION_CROUCH)
		State.PRONE:
			return Vector2(GameConfig.ACCEL_PRONE, GameConfig.FRICTION_PRONE)
		State.DOWNED:
			return Vector2(GameConfig.ACCEL_DOWNED, GameConfig.FRICTION_DOWNED)
		State.SLIDE:
			return Vector2(GameConfig.ACCEL_SPRINT, GameConfig.FRICTION_SLIDE)
		State.WALK:
			return Vector2(GameConfig.ACCEL_WALK, GameConfig.FRICTION_WALK)
		_:
			return Vector2(GameConfig.ACCEL_IDLE, GameConfig.FRICTION_IDLE)

## Grounded lateral grip /s by state (direction-change bleed).
static func grip_for_state(p_state: int, grounded: bool, want_tac: bool) -> float:
	if not grounded:
		return 0.0
	if want_tac:
		return GameConfig.GRIP_TAC
	match p_state:
		State.SPRINT, State.TAC_SPRINT:
			return GameConfig.GRIP_SPRINT
		State.CROUCH_IDLE, State.CROUCH_WALK:
			return GameConfig.GRIP_CROUCH
		State.PRONE, State.DOWNED:
			return GameConfig.GRIP_PRONE
		State.WALK:
			return GameConfig.GRIP_WALK
		_:
			return GameConfig.GRIP_IDLE

## Footstep stride (m per footfall) by gait; 0 = silent gait
## (slide scrape / prone — no crawl clip exists, so no fake steps).
static func stride_for_state(p_state: int, p_speed: float) -> float:
	if p_state in [State.SLIDE, State.PRONE, State.DOWNED, State.DEAD, State.AIR, State.MANTLE, State.LADDER]:
		return 0.0
	return clampf(0.75 + 0.26 * p_speed, 1.1, 2.7)

## Slide speed curve: entry decays to SLIDE_END_SPEED across the
## timer (smoothstep), slope handled by the caller as accel.
static func slide_speed_at(age: float, entry_speed: float) -> float:
	var t: float = clampf(age / GameConfig.SLIDE_SECS, 0.0, 1.0)
	var eased: float = t * t * (3.0 - 2.0 * t)
	return lerpf(entry_speed, minf(GameConfig.SLIDE_END_SPEED, entry_speed), eased)

## Landing tier for a fall speed: 0 none / 1 soft / 2 hard.
static func landing_tier_for_fall(fall_speed: float) -> int:
	if fall_speed > GameConfig.LANDING_HARD_MIN_FALL:
		return 2
	if fall_speed > GameConfig.LANDING_SOFT_MIN_FALL:
		return 1
	return 0

## Camera heading (yaw only, radians). The local player's BODY
## never rotates — main.gd spawns it at rotation ZERO and look
## input yaws the view rig alone — so the stick must be read
## against the view rig's GLOBAL yaw, never transform.basis
## (identity for the player: stick-up always ran world -Z no
## matter where the camera pointed). Global, not rig-local, so
## bots keep working: BotController folds rig yaw into body yaw
## after each tick, and body+rig global yaw is the aim heading
## either way. Pitch/roll are dropped (yaw-only basis below), so
## looking up/down or slide-rolling never tilts movement.
## No rig wired (unit tests/tools): fall back to the body yaw.
func camera_yaw() -> float:
	if view_rig != null:
		return view_rig.global_rotation.y
	return global_rotation.y

## Yaw-only basis of the camera heading: stick forward/right in
## world space, always horizontal.
func camera_yaw_basis() -> Basis:
	return Basis(Vector3.UP, camera_yaw())

## Horizontal camera forward / right (slide fallback, mantle rays).
func camera_forward() -> Vector3:
	return -camera_yaw_basis().z

func camera_right() -> Vector3:
	return camera_yaw_basis().x

func _physics_process(delta: float) -> void:
	var frame := _consume_input()
	if not death_cam_active: # death cam owns the look (Phase 7)
		_apply_look(frame)
	# Sprint rising edge, sampled FIRST (before the MANTLE early
	# return): the slide-cancel fires on a fresh press only.
	lean_target = (1.0 if frame.is_held(InputFrame.Btn.LEAN_RIGHT) else 0.0) \
		- (1.0 if frame.is_held(InputFrame.Btn.LEAN_LEFT) else 0.0)
	# No lean while sliding/mantling/on a ladder/dead: those camera
	# layers own the rig and a peek offset would fight them.
	if state in [State.SLIDE, State.MANTLE, State.LADDER, State.DOWNED, State.DEAD]:
		lean_target = 0.0
	lean_amount = move_toward(lean_amount, lean_target, GameConfig.LEAN_RATE * delta)
	var sprint_held_now: bool = frame.is_held(InputFrame.Btn.SPRINT)
	var sprint_btn_held_now: bool = frame.is_held(InputFrame.Btn.SPRINT_BTN)
	# Fresh press of EITHER sprint input slide-cancels; holding the
	# one that got you into the slide must not.
	var sprint_any_now: bool = sprint_held_now or sprint_btn_held_now
	var sprint_pressed: bool = sprint_any_now and not _prev_sprint_held
	_prev_sprint_held = sprint_any_now
	if not sprint_any_now:
		sprint_broken = false
	elif state in [State.SPRINT, State.TAC_SPRINT] \
			and (frame.was_pressed(InputFrame.Btn.FIRE) \
			or frame.was_pressed(InputFrame.Btn.ADS)):
		sprint_broken = true
	var jump_held_now: bool = frame.is_held(InputFrame.Btn.JUMP)
	var crouch_held_now: bool = frame.is_held(InputFrame.Btn.CROUCH)
	var prone_held_now: bool = frame.is_held(InputFrame.Btn.PRONE)
	# Crouch press = tap (Patrick 2026-12-15, no slide button):
	# tap crouch while running slides, keep holding mid-slide
	# dives, hold from stand crouches/prones. The rising edge of
	# the held bit is the tap, so touch + keyboard agree; bots
	# still send the explicit SLIDE edge.
	var crouch_tap: bool = (crouch_held_now and not _prev_crouch_held) \
		or frame.was_pressed(InputFrame.Btn.CROUCH) \
		or frame.was_pressed(InputFrame.Btn.SLIDE)
	_prev_crouch_held = crouch_held_now
	if frame.was_pressed(InputFrame.Btn.JUMP):
		# Triple-tap jump = dive (Patrick 2026-12-15): tap 1 jumps,
		# taps 2-3 in the air (each within the window of the last)
		# dive in the stick direction instead of buffering a bhop.
		if _since_jump_press <= GameConfig.DIVE_TRIPLE_TAP_SECS:
			_jump_tap_count += 1
		else:
			_jump_tap_count = 1
		if state == State.AIR and not _diving and speed > 3.0 \
				and _jump_tap_count >= 3:
			_triple_tap_dive_pending = true
			_jump_tap_count = 0
			_jump_buffer_timer = 0.0
		else:
			_jump_buffer_timer = GameConfig.JUMP_BUFFER_SECS
		_since_jump_press = 0.0
	# ADS press while sliding cancels the slide (executed in the
	# slide update once past the entry ticks). ADS already held
	# before slide entry produces no rising edge here.
	if ads_active and not _prev_ads_active and state == State.SLIDE:
		_ads_slide_cancel_pending = true
	if frame.was_pressed(InputFrame.Btn.ADS) and state == State.SLIDE:
		_ads_slide_cancel_pending = true
	_prev_ads_active = ads_active
	# Camera-relative stick: yaw-only basis from the view rig's
	# global yaw (see camera_yaw) — NOT the body basis, which is
	# identity for the local player. Look is applied first, so a
	# turn and a push in the same frame move along the new heading.
	var wish_dir: Vector3 = wish_direction(camera_yaw_basis(), frame.move)
	var wish_mag: float = clampf(frame.move.length(), 0.0, 1.0)
	if sprint_broken:
		# Walk pace until the sprint input cycles: below the sprint
		# threshold so the ground derivation lands on WALK.
		wish_mag = minf(wish_mag, GameConfig.STICK_SPRINT_THRESHOLD - 0.04)
	# Dedicated SPRINT button (Patrick 2026-12-15, corrected
	# 2026-12-17: "sprint when tapped doesn't make the character
	# run"): tap-toggle ON actually RUNS. With a stick push it
	# sprints in the stick direction without full deflection;
	# with a neutral stick it auto-runs camera-forward (tap
	# again to stop). Suppressed by ADS/crouch/slide/dead/downed
	# so it never fights aiming or a pose. Tac still needs the
	# stick past the edge (SPRINT bit) and drains stamina.
	if sprint_btn_held_now and not sprint_broken and not ads_active and not crouch_held_now \
			and state in [State.IDLE, State.WALK, State.SPRINT,
			State.TAC_SPRINT, State.CROUCH_IDLE, State.CROUCH_WALK,
			State.PRONE, State.AIR]:
		if wish_mag > 0.2:
			wish_mag = maxf(wish_mag, 1.0)
		else:
			wish_dir = camera_forward()
			wish_mag = 1.0
	# Sprint assist (opt-in): any real stick push sprints; walk
	# becomes unreachable, tac still needs past-edge + stamina.
	if sprint_assist and not sprint_broken and not ads_active and not crouch_held_now \
			and wish_mag > 0.2 and state in [State.IDLE, State.WALK,
			State.SPRINT, State.TAC_SPRINT]:
		wish_mag = maxf(wish_mag, GameConfig.STICK_SPRINT_THRESHOLD)
	_wish_dir_cur = wish_dir
	_wish_mag_cur = wish_mag
	# No pivot read here by design: pivot_amount is mirrored from
	# the animation driver's pivot_signal() in _drive_anim (single
	# source of truth — see the var declaration).

	# Mantle (Patrick 2026-12-17: forward alone must NOT climb —
	# "I don't even tap jump to mantle if I just tap forward"):
	# jump + forward only. Grounded jump is handled in the jump
	# branch below (mantle takes priority over the jump);
	# airborne, a fresh jump press toward the ledge grabs it.
	# Running into a face never mantles by itself.
	var _mantle_auto: bool = not _diving and wish_mag > 0.5 \
		and wish_dir.dot(camera_forward()) > 0.3 \
		and state == State.AIR and frame.was_pressed(InputFrame.Btn.JUMP)
	if _mantle_auto and _try_mantle(wish_dir):
		_update_mantle(delta)
		_tick_timers(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		return

	# --- DEAD: input ignored, body settles. Look still applies
	# (death cam). Respawn exits via on_combat_respawned.
	if state == State.DEAD:
		_want_tac = false
		_vertical_speed -= GameConfig.GRAVITY * delta
		velocity = Vector3(0.0, _vertical_speed, 0.0)
		move_and_slide()
		_vertical_speed = velocity.y
		speed = 0.0
		_tick_timers(delta)
		tick_death_cam(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		_clamp_to_arena()
		return

	# --- Mantle climb: input locked while the body interpolates
	# up and over the ledge; the shared tail still runs.
	if state == State.MANTLE:
		_update_mantle(delta)
		_tick_timers(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		return

	# --- Ladder climb (entry checked below, before ground logic).
	if state == State.LADDER:
		_update_ladder(frame, delta)
		_tick_timers(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		_clamp_to_arena()
		return

	# --- DOWNED: crawl only. No jump/slide/tac/fire (combat checks
	# the state), exits are DEAD or revive via request_state.
	if state == State.DOWNED:
		_want_tac = false
		var crawl: Vector3 = _cod_core(
			Vector3(velocity.x, 0.0, velocity.z), wish_dir,
			GameConfig.DOWNED_CRAWL_SPEED, delta)
		velocity.x = crawl.x
		velocity.z = crawl.z
		_vertical_speed -= GameConfig.GRAVITY * delta
		velocity.y = _vertical_speed
		move_and_slide()
		_vertical_speed = velocity.y
		speed = Vector2(velocity.x, velocity.z).length()
		_was_grounded = is_on_floor()
		_tick_timers(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		_clamp_to_arena()
		return

	# Mantle assist (opt-in, default OFF per Patrick 2026-12-17
	# jump+forward rule): running into a climbable ledge mantles
	# without jump. Same probed climb, no velocity pop.
	if mantle_assist and is_on_floor() and not _diving and not ads_active \
			and wish_mag > 0.5 and wish_dir.dot(camera_forward()) > 0.3 \
			and state in [State.IDLE, State.WALK, State.SPRINT, State.TAC_SPRINT] \
			and _try_mantle(wish_dir):
		_update_mantle(delta)
		_tick_timers(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		return

	# --- Ladder entry: pushing toward a ladder volume grabs it.
	if state != State.SLIDE and state != State.PRONE \
			and wish_mag > 0.3 and _try_grab_ladder(wish_dir):
		_update_ladder(frame, delta)
		_tick_timers(delta)
		_update_pose_height(delta)
		_drive_anim()
		_update_fov_and_roll(delta)
		_clamp_to_arena()
		return

	# --- Stamina pool (tac sprint + slide share it) ---
	_want_tac = sprint_held_now and not sprint_broken and wish_mag >= GameConfig.STICK_SPRINT_THRESHOLD and state != State.SLIDE \
		and state != State.PRONE and not _stamina_locked_out
	if _want_tac:
		if not knife_out:
			stamina -= delta / GameConfig.TAC_STAMINA_SECS
		if stamina <= 0.0:
			stamina = 0.0
			_stamina_locked_out = true
			_want_tac = false
	else:
		stamina = minf(1.0, stamina + delta / GameConfig.TAC_STAMINA_REGEN_SECS)
		if stamina >= GameConfig.TAC_STAMINA_LOCKOUT_RELEASE:
			_stamina_locked_out = false

	# --- Slide start: sprinting (> 5.0) + crouch tap, any direction ---
	if crouch_tap and is_on_floor() and speed > GameConfig.SLIDE_MIN_SPEED and _slide_cooldown <= 0.0 \
			and state != State.SLIDE and state != State.PRONE:
		_start_slide(wish_dir)

	# --- Low poses: hold Crouch to crouch, hold longer to prone,
	# release (or sprint) to stand back up. With the prone button
	# shown (Phase 2), the PRONE bit drives prone instead and
	# crouch-hold stays crouched; release exits to crouch.
	if prone_button_enabled and prone_held_now and is_on_floor() \
			and state in [State.IDLE, State.WALK, State.SPRINT,
			State.CROUCH_IDLE, State.CROUCH_WALK]:
		if request_state(State.PRONE):
			_prone_hold_exit = true
			_prone_hold_timer = 0.0
	if is_on_floor() and state != State.SLIDE and not _diving:
		if state in [State.IDLE, State.WALK, State.SPRINT, State.TAC_SPRINT]:
			if crouch_held_now and not sprint_any_now and speed <= GameConfig.SLIDE_MIN_SPEED:
				if request_state(State.CROUCH_IDLE):
					_prone_hold_timer = 0.0
		elif state in [State.CROUCH_IDLE, State.CROUCH_WALK]:
			if sprint_any_now and wish_mag > 0.5:
				request_state(State.SPRINT)
				_prone_hold_timer = 0.0
			elif crouch_held_now:
				if not crouch_tap_mode and not prone_button_enabled:
					_prone_hold_timer += delta
					if _prone_hold_timer >= GameConfig.CROUCH_TO_PRONE_SECS:
						if request_state(State.PRONE):
							_prone_hold_exit = true
						_prone_hold_timer = 0.0
			else:
				request_state(State.IDLE)
				_prone_hold_timer = 0.0
		elif state == State.PRONE:
			if sprint_any_now and wish_mag > 0.5:
				request_state(State.SPRINT)
				_prone_hold_timer = 0.0
			elif crouch_tap:
				request_state(State.CROUCH_IDLE)
				_prone_hold_timer = 0.0
			elif _prone_hold_exit and ((prone_button_enabled and not prone_held_now) \
					or (not prone_button_enabled and not crouch_held_now)):
				request_state(State.CROUCH_IDLE)
				_prone_hold_timer = 0.0

	# --- Ground-cluster derivation: IDLE/WALK/SPRINT/TAC_SPRINT and
	# CROUCH_IDLE/CROUCH_WALK follow the stick while grounded (or
	# inside the coyote window). AIR entry is in the gravity tail.
	if is_on_floor() or _coyote_timer > 0.0:
		if state in [State.IDLE, State.WALK, State.SPRINT, State.TAC_SPRINT]:
			if _want_tac:
				request_state(State.TAC_SPRINT)
			elif wish_mag >= GameConfig.STICK_SPRINT_THRESHOLD:
				request_state(State.SPRINT)
			elif wish_mag > 0.05:
				request_state(State.WALK)
			else:
				request_state(State.IDLE)
		elif state in [State.CROUCH_IDLE, State.CROUCH_WALK]:
			request_state(State.CROUCH_WALK if wish_mag > 0.05 else State.CROUCH_IDLE)

	# --- Target speed (kept Warzone tuning; ADS multiplier §2) ---
	var target_speed: float = GameConfig.TAC_SPRINT_SPEED if _want_tac \
		else lerpf(0.0, GameConfig.RUN_SPEED, wish_mag)
	if state in [State.CROUCH_IDLE, State.CROUCH_WALK]:
		target_speed = GameConfig.CROUCH_WALK_SPEED
	elif state == State.PRONE:
		target_speed = GameConfig.PRONE_SPEED
	elif _want_tac or wish_mag >= GameConfig.STICK_SPRINT_THRESHOLD:
		# Omni sprint/tac: every direction sprints, strafe/back at
		# a sensible fraction of forward speed.
		target_speed *= directional_multiplier(wish_dir, camera_forward())
	if ads_active and state != State.SLIDE:
		target_speed *= GameConfig.ADS_MOVE_MULT
	target_speed *= external_speed_mult # stun slow (Phase 6)
	_target_speed_cur = target_speed

	# --- Slide update ---
	# Edge-triggered cancel: only a FRESH sprint press after the
	# slide started cancels it (the tac sprint that got you INTO
	# the slide must not cancel it in the same frame).
	if state == State.SLIDE and sprint_pressed and wish_mag > 0.5:
		_end_slide()
		request_state(State.SPRINT)
	# ADS-cancel: an ADS press during the slide ends it (ADS stays
	# engaged; the player comes up crouched, then stands/ADS-walks).
	if state == State.SLIDE and _ads_slide_cancel_pending and _slide_age > 0.05:
		_ads_slide_cancel_pending = false
		_end_slide()
	# Crouch-cancel: a crouch TAP (press then release before the
	# dive hold) ends the slide; holding through dives instead.
	if state == State.SLIDE and crouch_tap and not _slide_just_started:
		_slide_crouch_cancel_armed = true
	if state == State.SLIDE and _slide_crouch_cancel_armed and not crouch_held_now:
		_slide_crouch_cancel_armed = false
		_end_slide()
	if state == State.SLIDE:
		_slide_age += delta
		_slide_just_started = false
		_slide_timer -= delta
		var grade: float = _downhill_grade()
		if grade < -GameConfig.SLIDE_MAX_UPHILL_GRADE:
			_slide_timer = 0.0
		# Momentum slide (feel pass): speed DECAYS along the curve
		# (entry -> SLIDE_END_SPEED), slope adds real accel along
		# the grade (downhill gains, uphill bleeds and can end it),
		# and steering bends the direction at a capped turn rate —
		# the stick cannot reverse a slide or add flat speed.
		if wish_mag > 0.3 and wish_dir.length_squared() > 0.01:
			var ang: float = _slide_dir.angle_to(wish_dir)
			if ang < deg_to_rad(GameConfig.SLIDE_STEER_MAX_DEG) and ang > 0.001:
				var bend: float = minf(ang, GameConfig.SLIDE_STEER_RATE * wish_mag * delta)
				_slide_dir = _slide_dir.slerp(wish_dir, bend / ang).normalized()
		var curve_speed: float = slide_speed_at(_slide_age, _slide_entry_speed)
		var cur_speed: float = Vector2(velocity.x, velocity.z).length()
		var slide_speed: float = cur_speed
		if grade > 0.02:
			slide_speed = minf(cur_speed + grade * GameConfig.SLIDE_SLOPE_ACCEL * delta,
				GameConfig.BHOP_MAX_SPEED + 0.5)
		elif grade < -0.02:
			slide_speed = cur_speed + grade * GameConfig.SLIDE_SLOPE_ACCEL * delta
			if slide_speed < GameConfig.SLIDE_MIN_END_SPEED:
				_slide_timer = 0.0
		else:
			slide_speed = minf(cur_speed, curve_speed) if cur_speed > curve_speed \
				else move_toward(cur_speed, curve_speed, 6.0 * delta)
		var horizontal: Vector3 = _slide_dir * maxf(slide_speed, 0.0)
		velocity.x = horizontal.x
		velocity.z = horizontal.z
		if _slide_timer <= 0.0:
			_end_slide()
		# Hold Crouch 0.25 s mid-slide = dive, launched in the
		# stick direction (slide direction on a neutral stick).
		if crouch_held_now and not crouch_tap_mode:
			_crouch_hold_timer += delta
			if _crouch_hold_timer >= GameConfig.DIVE_HOLD_SECS:
				_start_dive(wish_dir if wish_mag > 0.3 else _slide_dir)
		else:
			_crouch_hold_timer = 0.0
	else:
		# CoD core: Quake friction + projected acceleration
		# (see cod_core). Release the stick and friction stops you;
		# airborne, projection steers without bleeding momentum.
		var horizontal: Vector3 = _cod_core(
			Vector3(velocity.x, 0.0, velocity.z), wish_dir,
			target_speed, delta)
		if not is_on_floor():
			horizontal = horizontal.limit_length(GameConfig.BHOP_MAX_SPEED)
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	# --- Air dive: triple-tap JUMP (or crouch TAP) mid-air
	# launches a directional dive in the stick direction.
	if state == State.AIR and not _diving and _triple_tap_dive_pending:
		_triple_tap_dive_pending = false
		_start_dive(wish_dir if wish_mag > 0.3 else Vector3(velocity.x, 0.0, velocity.z))
	# (Crouch held from before the jump has no press edge in air,
	# so the g-slide landing below is preserved.)
	if state == State.AIR and not _diving and crouch_tap and speed > 3.0:
		_start_dive(wish_dir if wish_mag > 0.3 else Vector3(velocity.x, 0.0, velocity.z))

	# --- Jump / bunny hop / coyote. Mantle takes priority over the
	# jump when a ledge is in reach (grounded only, as before).
	# Any grounded pose may jump (prone/crouch stand up into AIR);
	# coyote extends the window 0.12 s past a ledge edge.
	var can_jump: bool = (is_on_floor() or _coyote_timer > 0.0) \
		and _land_slow_timer <= 0.0
	if (jump_held_now or _jump_buffer_timer > 0.0) and can_jump:
		_jump_buffer_timer = 0.0
		if is_on_floor() and wish_mag > 0.5 \
				and wish_dir.dot(camera_forward()) > 0.3 and _try_mantle(wish_dir):
			pass # climbing — the MANTLE branch drives the next frames
		else:
			snap = Vector3.ZERO # Garbaj: jump releases the snap
			_jump_cut_done = false
			gravity_vec = Vector3.UP * _jump_speed(GameConfig.JUMP_HEIGHT)
			_was_grounded = false
			_just_jumped = true
			_coyote_timer = 0.0
			if state == State.SLIDE:
				_end_slide() # slide-cancel into a bunny hop
			request_state(State.AIR)

	# --- Gravity + landing ---
	# Jump cut: releasing Jump while rising shortens the jump
	# (variable height). Holding (bhop) is untouched; dive exempt.
	if _prev_jump_held and not jump_held_now and state == State.AIR \
			and not _diving and _vertical_speed > 0.0 and not _jump_cut_done:
		_vertical_speed *= GameConfig.JUMP_CUT_MULT
		_jump_cut_done = true
	_prev_jump_held = jump_held_now
	_vertical_speed -= GameConfig.GRAVITY * gravity_mult_for(_vertical_speed) * delta
	velocity.y = _vertical_speed
	var fall_speed: float = maxf(0.0, -_vertical_speed)
	move_and_slide()
	_vertical_speed = velocity.y
	speed = Vector2(velocity.x, velocity.z).length()

	if is_on_floor() and not _just_jumped:
		if not _was_grounded:
			last_landing_fall_speed = fall_speed
			landing_tier = landing_tier_for_fall(fall_speed)
			if _diving:
				action_sound.emit("dive_land")
			elif landing_tier == 2:
				action_sound.emit("land_hard")
			elif fall_speed > 2.5:
				action_sound.emit("land_soft")
			# Landing shake (Phase 5): hard landings thump the
			# camera on top of the dip; a dive landing thumps too.
			if landing_tier == 2:
				add_trauma(0.32)
			elif landing_tier == 1 or _diving:
				add_trauma(0.15)
			if landing_tier == 2:
				_landing_dip_depth_cur = GameConfig.LANDING_HARD_DIP_DEPTH
				_landing_dip_secs_cur = GameConfig.LANDING_HARD_DIP_SECS
				_landing_dip_timer = _landing_dip_secs_cur
			elif landing_tier == 1:
				_landing_dip_depth_cur = GameConfig.LANDING_SOFT_DIP_DEPTH
				_landing_dip_secs_cur = GameConfig.LANDING_SOFT_DIP_SECS
				_landing_dip_timer = _landing_dip_secs_cur
			if _diving and _air_time > GameConfig.GSLIDE_MIN_AIR_SECS and crouch_held_now:
				# Dive + Crouch held through landing: old net effect
				# was g-slide boost velocity, prone pose. Keep both.
				var boosted: Vector3 = Vector3(velocity.x, 0.0, velocity.z) * GameConfig.GSLIDE_BOOST
				velocity.x = boosted.x
				velocity.z = boosted.z
			elif _air_time > GameConfig.GSLIDE_MIN_AIR_SECS and crouch_held_now and not _diving:
				_start_gslide() # G-slide: Crouch held through a real landing
			else:
				# Bhop: Jump held/buffered through a non-hard landing
				# preserves momentum (capped) and re-jumps next tick.
				# Otherwise soft/none clamps to sprint, hard to walk.
				var bhop: bool = (jump_held_now or _jump_buffer_timer > 0.0) \
					and landing_tier < 2
				var clamp_speed: float = GameConfig.BHOP_MAX_SPEED if bhop \
					else (GameConfig.WALK_SPEED if landing_tier == 2 else GameConfig.RUN_SPEED)
				var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z).limit_length(clamp_speed)
				velocity.x = horizontal.x
				velocity.z = horizontal.z
				_land_slow_timer = 0.0 if bhop else \
					(GameConfig.LANDING_HARD_SLOW_SECS if landing_tier == 2 else GameConfig.BHOP_LAND_SLOW_SECS)
			_air_time = 0.0
			if _diving:
				_land_prone()
			elif state == State.AIR:
				# Landed: back to the ground cluster the stick asks for.
				if wish_mag >= GameConfig.STICK_SPRINT_THRESHOLD:
					request_state(State.SPRINT)
				elif wish_mag > 0.05:
					request_state(State.WALK)
				else:
					request_state(State.IDLE)
		_vertical_speed = -0.5 # ground snap
		_coyote_timer = GameConfig.COYOTE_SECS
		speed = Vector2(velocity.x, velocity.z).length() # post-clamp
	elif not is_on_floor():
		_air_time += delta
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		# Slide off a ledge ends the slide (Patrick 2026-12-19,
		# gap 2): past the coyote grace the slide becomes AIR
		# with its momentum kept, instead of riding the slide
		# timer out in mid-air. Landing inside the grace (a
		# step down) keeps the slide; landing after it with
		# Crouch held g-slides via the landing block.
		if state == State.SLIDE and _air_time > GameConfig.COYOTE_SECS:
			_end_slide_airborne()
		# §2: any ground state -> AIR once off the floor past coyote.
		elif _air_time > GameConfig.COYOTE_SECS and state in [
				State.IDLE, State.WALK, State.SPRINT, State.TAC_SPRINT,
				State.CROUCH_IDLE, State.CROUCH_WALK]:
			request_state(State.AIR)
	_just_jumped = false
	_was_grounded = is_on_floor()

	_garbaj_snap()
	# --- Footsteps: THE one footfall notify for every character
	# (local + bots share this sim). Gait stride (cadence follows
	# speed; slide and prone are silent — no crawl clip, no fake
	# steps). At the notify, one downward ray from the landing foot
	# detects the surface material; sound + particles pick from
	# FootstepSurface.profile(surface) downstream, so every surface
	# rides this single trigger — no per-surface notifies.
	var stride: float = stride_for_state(state, speed)
	if is_on_floor() and speed > 0.5 and stride > 0.0:
		_step_accum += speed * delta
		if _step_accum >= stride:
			_step_accum = 0.0
			_step_left = not _step_left
			var foot := camera_right() * (-0.14 if _step_left else 0.14)
			var ground := FootstepSurface.detect(self, foot)
			last_step_surface = String(ground["surface"])
			last_step_position = ground["position"]
			last_step_normal = ground["normal"]
			last_step_hit = bool(ground["hit"])
			stepped.emit()
			stepped_detail.emit(_step_kind(), last_step_surface, _step_left)
	else:
		_step_accum = minf(_step_accum, stride * 0.5)

	_tick_timers(delta)
	_update_pose_height(delta)
	_drive_anim()
	_update_fov_and_roll(delta)
	_clamp_to_arena()

func _step_kind() -> String:
	match state:
		State.CROUCH_IDLE, State.CROUCH_WALK:
			return "footstep_crouch"
		State.SPRINT, State.TAC_SPRINT:
			return "footstep_sprint"
		_:
			return "footstep_sprint" if speed > 5.0 else "footstep_walk"

## Surface under the capsule centre (compat wrapper; the footfall
## notify above uses FootstepSurface.detect with a foot offset).
func _floor_surface() -> String:
	return String(FootstepSurface.detect(self)["surface"])

func _tick_timers(delta: float) -> void:
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_since_jump_press = minf(999.0, _since_jump_press + delta)
	_mantle_cooldown = maxf(0.0, _mantle_cooldown - delta)
	_slide_cooldown -= delta
	_dive_cooldown -= delta
	_land_slow_timer -= delta
	_ladder_regrab_timer = maxf(0.0, _ladder_regrab_timer - delta)
	if _landing_dip_timer > 0.0:
		_landing_dip_timer = maxf(0.0, _landing_dip_timer - delta)
		var t: float = 1.0 - _landing_dip_timer / _landing_dip_secs_cur
		landing_dip = _landing_dip_depth_cur * sin(PI * clampf(t, 0.0, 1.0))
	else:
		landing_dip = 0.0

func _drive_anim() -> void:
	# Blocked-push gait: intended >> actual while pushing grounded
	# means a wall/container ate the velocity — keep legs cycling
	# at intended speed in the wish direction (Patrick 2026-12-17).
	anim_speed = speed
	var cam_basis: Basis = camera_yaw_basis()
	var vel_local: Vector3 = cam_basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	anim_move_dir = Vector2(vel_local.x, -vel_local.z)
	if is_on_floor() and _wish_mag_cur > 0.3 and _target_speed_cur > 1.0 \
			and speed < _target_speed_cur * 0.55 \
			and state in [State.WALK, State.SPRINT, State.TAC_SPRINT, State.CROUCH_WALK]:
		anim_speed = _target_speed_cur
		var wish_local: Vector3 = cam_basis.inverse() * _wish_dir_cur
		anim_move_dir = Vector2(wish_local.x, -wish_local.z) * anim_speed
	if character_anim != null and character_anim.has_method("drive"):
		# Bot tick throttle (perf-cpu-dec23): a mid/far bot's tree
		# advances at 30/15 Hz (WorldModel LOD), but drive() — the
		# full locomotion core, ~15 guarded tree sets + IK policy —
		# ran every 60 Hz physics tick anyway. Match drive rate to
		# pose rate (tier1 every 2nd tick, tier2 every 4th), with
		# the accumulated dt fed through the manual-step seam so
		# blends/timers keep real time. Pose/state changes drive
		# immediately (slide/jump/death entry never waits). The
		# owner is tier 0: local drive/pivot unchanged.
		var tier := int(character_anim.get("perf_lod_tier"))
		var interval := 1 if tier <= 0 else (2 if tier == 1 else 4)
		_drive_tick += 1
		var changed := int(current_pose) != _drive_last_pose \
			or int(state) != _drive_last_state
		if interval > 1 and not changed \
				and (_drive_tick + int(get_instance_id() % interval)) % interval != 0:
			perf_drive_skips += 1
		else:
			_drive_last_pose = int(current_pose)
			_drive_last_state = int(state)
			perf_drive_calls += 1
			if interval > 1 and character_anim.has_method("set_manual_advance_step"):
				character_anim.set_manual_advance_step(
					float(interval) * maxf(get_physics_process_delta_time(), 1.0 / 60.0))
				character_anim.drive(self)
				character_anim.set_manual_advance_step(-1.0)
			else:
				character_anim.drive(self)
	# Single-source pivot: mirror the clip envelope the driver just
	# decided this tick. _drive_anim runs BEFORE _update_fov_and_roll
	# at every call site, so the camera lean uses this tick's signal,
	# not last tick's. No anim driver = no clip = no lean.
	if character_anim != null and character_anim.has_method("pivot_signal"):
		pivot_amount = character_anim.pivot_signal()
	else:
		pivot_amount = 0.0

## Render-rate look preview (local player): move the spring target
## as soon as drag input lands, instead of on the next physics
## tick. The tick's InputFrame still carries the full look delta;
## _apply_look subtracts the previewed part. No-op without
## smooth_look (bots/remote keep tick-exact rotation).
func add_look_preview(d: Vector2) -> void:
	if not smooth_look or view_rig == null or d == Vector2.ZERO:
		return
	if not _look_init:
		_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
		_look_init = true
	_look_target.x -= d.x
	_look_target.y = clampf(_look_target.y - d.y,
		deg_to_rad(-89.0), deg_to_rad(89.0))
	_previewed_look += d

## External rotation set (respawn/demo): snap spring to rig.
## The teleported look also drops owed recoil recovery — it was
## owed against the pre-snap pitch, not this one.
func snap_look() -> void:
	if view_rig != null:
		_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
		_look_vel = Vector2.ZERO
		_previewed_look = Vector2.ZERO
		_look_init = true
		clear_recoil_recovery()

func _process(delta: float) -> void:
	if not smooth_look or view_rig == null or delta <= 0.0:
		return
	if not _look_init:
		_look_target = Vector2(view_rig.rotation.y, view_rig.rotation.x)
		_look_init = true
	# Critically damped spring per axis, substepped for stability.
	var omega := 55.0
	var steps := maxi(1, int(ceil(delta * 240.0)))
	var h := delta / float(steps)
	var cur := Vector2(view_rig.rotation.y, view_rig.rotation.x)
	for i in steps:
		var diff := Vector2(wrapf(_look_target.x - cur.x, -PI, PI), _look_target.y - cur.y)
		_look_vel += (diff * omega * omega - _look_vel * 2.0 * omega) * h
		cur += _look_vel * h
	cur.y = clampf(cur.y, deg_to_rad(-89.0), deg_to_rad(89.0))
	view_rig.rotation = Vector3(cur.y, cur.x, view_rig.rotation.z)

func _clamp_to_arena() -> void:
	global_position.x = clampf(global_position.x, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
	global_position.z = clampf(global_position.z, -GameConfig.ARENA_HALF, GameConfig.ARENA_HALF)
	if global_position.y < GameConfig.KILL_HEIGHT:
		# Fell out of the world: back to a neon-slab spawn (the old
		# (0, 1.2, -27) reset was an ArenaPvP spawn outside the slab).
		global_position = ArenaNeon.random_spawn() + Vector3.UP * 1.2
		velocity = Vector3.ZERO

## Damage interface for area effects that hit the movement
## capsule (grenade shape query): forward to the combat child.
## Shots never land here — they resolve on §6 hitboxes.
var _damage_combat: PlayerCombat = null # cached child (see below)

func apply_damage(amount: float, headshot: bool, from_pos: Vector3 = Vector3.ZERO, weapon_kind: int = -1) -> bool:
	# get_node_or_null + child scan per damage event (grenade AoE hits
	# every body in radius): resolve once, re-resolve only if freed.
	var combat := _damage_combat
	if combat == null or not is_instance_valid(combat):
		combat = get_node_or_null("PlayerCombat") as PlayerCombat
		if combat == null: # uniquified node names in tests/templates
			for child in get_children():
				if child is PlayerCombat:
					combat = child
					break
		_damage_combat = combat
	if combat != null:
		return combat.apply_damage(amount, headshot, from_pos, weapon_kind)
	return false

func drop_shot() -> void:
	# Drop shot: fire + Crouch drops straight to prone while shooting.
	if state in [State.IDLE, State.WALK, State.SPRINT, State.TAC_SPRINT,
			State.CROUCH_IDLE, State.CROUCH_WALK]:
		if request_state(State.PRONE):
			_prone_hold_exit = false # sticky prone
			velocity *= 0.3

func _start_slide(dir: Vector3) -> void:
	if not request_state(State.SLIDE):
		return
	# Stick direction first; neutral stick (coasting) keeps the
	# velocity direction; only a stationary entry falls back to
	# camera forward (never the identity body basis).
	var vel_dir := Vector3(velocity.x, 0.0, velocity.z)
	if dir.length_squared() > 0.01:
		_slide_dir = dir.normalized()
	elif vel_dir.length_squared() > 0.01:
		_slide_dir = vel_dir.normalized()
	else:
		_slide_dir = camera_forward()
	_slide_entry_speed = GameConfig.SLIDE_ENTRY_SPEED
	var horizontal: Vector3 = _slide_dir * GameConfig.SLIDE_ENTRY_SPEED
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_slide_timer = GameConfig.SLIDE_SECS
	_slide_age = 0.0
	_slide_just_started = true
	_slide_crouch_cancel_armed = false
	_ads_slide_cancel_pending = false
	stamina = maxf(0.0, stamina - GameConfig.SLIDE_STAMINA_COST)
	if stamina <= 0.0:
		_stamina_locked_out = true
	_crouch_hold_timer = 0.0

func _end_slide() -> void:
	if state != State.SLIDE:
		return
	request_state(State.CROUCH_IDLE if crouch_assist else State.IDLE)
	_slide_cooldown = GameConfig.SLIDE_COOLDOWN_SECS
	_slide_timer = 0.0
	_slide_age = 0.0
	_slide_crouch_cancel_armed = false
	_ads_slide_cancel_pending = false

## Slide ran off a ledge: end into AIR, momentum untouched (the
## air core steers it from here; no crouch pose in mid-air).
func _end_slide_airborne() -> void:
	if state != State.SLIDE:
		return
	request_state(State.AIR)
	_slide_cooldown = GameConfig.SLIDE_COOLDOWN_SECS
	_slide_timer = 0.0
	_slide_age = 0.0
	_slide_crouch_cancel_armed = false
	_ads_slide_cancel_pending = false

## Directional dive launch: horizontal velocity is redirected
## along `dir` (stick direction; slide/velocity/camera fallback),
## at least DIVE_LAUNCH_SPEED, momentum + boost when diving along
## travel, capped at DIVE_MAX_SPEED. Lands prone (landing block).
func _start_dive(dir: Vector3 = Vector3.ZERO) -> void:
	if _dive_cooldown > 0.0:
		return
	var was_sliding: bool = state == State.SLIDE
	if not request_state(State.AIR):
		return
	_diving = true
	_dive_cooldown = GameConfig.DIVE_COOLDOWN_SECS
	_slide_crouch_cancel_armed = false
	var vel := Vector3(velocity.x, 0.0, velocity.z)
	var dive_dir: Vector3
	if dir.length_squared() > 0.01:
		dive_dir = dir.normalized()
	elif was_sliding:
		dive_dir = _slide_dir
	elif vel.length_squared() > 0.01:
		dive_dir = vel.normalized()
	else:
		dive_dir = camera_forward()
	var align: float = dive_dir.dot(vel.normalized()) if vel.length_squared() > 0.01 else 0.0
	var base: float = maxf(vel.length(), GameConfig.DIVE_LAUNCH_SPEED) if align >= 0.0 \
		else GameConfig.DIVE_LAUNCH_SPEED
	var launch: float = clampf(base + GameConfig.DIVE_FORWARD_BOOST * maxf(0.0, align),
		0.0, GameConfig.DIVE_MAX_SPEED)
	_dive_dir = dive_dir
	velocity.x = dive_dir.x * launch
	velocity.z = dive_dir.z * launch
	_vertical_speed = GameConfig.DIVE_UP_SPEED
	_air_time = 0.0

func _land_prone() -> void:
	if request_state(State.PRONE):
		_prone_hold_exit = false # sticky prone, same as drop-shot

func _start_gslide() -> void:
	if not request_state(State.SLIDE):
		return
	_slide_dir = Vector3(velocity.x, 0.0, velocity.z).normalized()
	_slide_entry_speed = speed * GameConfig.GSLIDE_BOOST
	var horizontal: Vector3 = _slide_dir * (speed * GameConfig.GSLIDE_BOOST)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	_slide_timer = GameConfig.SLIDE_SECS
	_slide_age = 0.0
	_slide_just_started = true

func _try_mantle(dir: Vector3 = Vector3.ZERO) -> bool:
	# Face probed at MANTLE_PROBE_HEIGHTS (low->high) toward the
	# stick direction (camera forward on neutral stick — the body
	# basis is identity for the local player); ledge top probed
	# downward at MANTLE_TOP_OFFSETS past the face; the landing
	# point needs MANTLE_CLEARANCE_HEIGHT headroom. Ledge window
	# 0.7-2.2 m (neon containers top at 2.0). Starts the climb.
	if state in [State.MANTLE, State.SLIDE, State.LADDER] or _diving or _mantle_cooldown > 0.0:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var forward: Vector3 = dir.normalized() if dir.length_squared() > 0.01 else camera_forward()
	for ray_height in GameConfig.MANTLE_PROBE_HEIGHTS:
		var origin: Vector3 = global_position + Vector3.UP * float(ray_height)
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + forward * GameConfig.MANTLE_REACH)
		query.exclude = [get_rid()]
		var wall: Dictionary = space.intersect_ray(query)
		if wall.is_empty():
			continue
		var face: Vector3 = wall["position"]
		for top_offset in GameConfig.MANTLE_TOP_OFFSETS:
			var top_origin: Vector3 = face + forward * float(top_offset) + Vector3.UP * (GameConfig.MANTLE_MAX_HEIGHT + 0.3)
			var query2: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top_origin, top_origin + Vector3.DOWN * 2.5)
			query2.exclude = [get_rid()]
			var ledge: Dictionary = space.intersect_ray(query2)
			if ledge.is_empty():
				continue
			var ledge_pos: Vector3 = ledge["position"]
			var ledge_height: float = ledge_pos.y - global_position.y
			if ledge_height < GameConfig.MANTLE_MIN_HEIGHT or ledge_height > GameConfig.MANTLE_MAX_HEIGHT:
				continue
			var landing: Vector3 = ledge_pos + forward * 0.4
			# Headroom: nothing may block the capsule standing on top.
			var clear_origin: Vector3 = landing + Vector3.UP * 0.1
			var query3: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(clear_origin, clear_origin + Vector3.UP * GameConfig.MANTLE_CLEARANCE_HEIGHT)
			query3.exclude = [get_rid()]
			if not space.intersect_ray(query3).is_empty():
				continue
			# Collision-safe (feel pass): the landing must SUPPORT
			# the capsule (not past a thin ledge's far edge) and the
			# climb path must fit a crouch capsule — no clipping
			# through tops, side walls or a wall behind the ledge.
			if not _mantle_landing_supported(space, landing):
				continue
			if not _mantle_path_clear(space, global_position, landing):
				continue
			_mantle_from = global_position
			_mantle_to = landing
			# Motion warp: ONE validated case (1.10 m, head-on).
			# Plant target = palm centre 0.18 m inset from the face
			# on the ledge top. {} = default climb, no warp.
			var plant_target := Vector3(face.x, ledge_pos.y + 0.04, face.z) \
					+ forward * 0.18
			_mantle_warp = MantleMotionWarp.try_build(global_position,
					landing, forward, wall["normal"], ledge_height,
					plant_target)
			_mantle_warp_active = not _mantle_warp.is_empty()
			_mantle_timer = 0.0
			var tall: bool = ledge_height > GameConfig.MANTLE_MED_HEIGHT
			_mantle_high = tall
			_mantle_duration = MantleMotionWarp.CLIP_SECS if _mantle_warp_active \
				else (GameConfig.MANTLE_CLIMB_SECS_CONTAINER if ledge_height > 1.8 \
				else (GameConfig.MANTLE_CLIMB_SECS_TALL if tall else GameConfig.MANTLE_CLIMB_SECS))
			if not request_state(State.MANTLE):
				return false
			velocity = Vector3.ZERO
			_vertical_speed = 0.0
			if character_anim != null and character_anim.has_method("play_mantle"):
				character_anim.play_mantle(tall, _mantle_warp_active, _mantle_duration)
			return true
	return false

## Landing support: solid ground within 0.35 m under the landing
## point (rejects thin ledges whose far edge the landing overshoots).
func _mantle_landing_supported(space: PhysicsDirectSpaceState3D, landing: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		landing + Vector3.UP * 0.3, landing + Vector3.DOWN * 0.7)
	query.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return false
	return absf(float(hit["position"].y) - landing.y) <= 0.35

## Climb-path clearance: sample the scripted path (rise, then over)
## with a crouch capsule; any overlap rejects the mantle instead of
## clipping through geometry mid-climb.
func _mantle_path_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	# Pull-up pose capsule: body is folded over the ledge, not
	# standing — a stand capsule rejects real container mantles
	# under roof lips the climb legitimately passes under.
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 0.68
	# Sample the whole scripted trajectory (rise, then over), not
	# just the landing: landing-only sampling let the climb clip
	# through overhangs / side walls mid-path (audit 2026-12-19).
	# The folded pull-up capsule above is what keeps legitimate
	# container mantles (roof lips over the edge) passing: it only
	# needs 0.68 m of clearance over the ledge top, not stand height.
	for s_frac in [0.25, 0.5, 0.75, 1.0]:
		var rise: float = smoothstep(0.0, 0.5, s_frac)
		var over: float = smoothstep(0.5, 1.0, s_frac)
		var pos := Vector3(lerpf(from.x, to.x, over),
			lerpf(from.y, to.y, rise), lerpf(from.z, to.z, over))
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.36)
		query.exclude = [get_rid()]
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return true

## FPV mantle animation feed (CodVmVariant -> ViewmodelController):
## low vault (<= MANTLE_MED_HEIGHT) vs high climb, and climb
## progress 0..1 so the viewmodel curves stay locked to the body.
func mantle_high() -> bool:
	return _mantle_high

func mantle_progress() -> float:
	if state != State.MANTLE:
		return 0.0
	return clampf(_mantle_timer / maxf(_mantle_duration, 0.01), 0.0, 1.0)

func _update_mantle(delta: float) -> void:
	_mantle_timer += delta
	var s: float = clampf(_mantle_timer / _mantle_duration, 0.0, 1.0)
	var pos: Vector3
	if _mantle_warp_active:
		pos = MantleMotionWarp.sample(_mantle_warp, s)
	else:
		var rise: float = smoothstep(0.0, 0.5, s)
		var over: float = smoothstep(0.5, 1.0, s)
		pos = _mantle_from
		pos.y = lerpf(_mantle_from.y, _mantle_to.y, rise)
		pos.x = lerpf(_mantle_from.x, _mantle_to.x, over)
		pos.z = lerpf(_mantle_from.z, _mantle_to.z, over)
	global_position = pos
	velocity = Vector3.ZERO
	_vertical_speed = 0.0
	if s >= 1.0:
		global_position = _mantle_to
		_mantle_warp = {}
		_mantle_warp_active = false
		_mantle_cooldown = 0.4
		request_state(State.IDLE)

# --- Ladder ---

func _try_grab_ladder(wish_dir: Vector3) -> bool:
	if not is_inside_tree() or _ladder_regrab_timer > 0.0:
		return false
	var centre: Vector3 = global_position + Vector3.UP * 0.9
	for node in get_tree().get_nodes_in_group(LadderVolume.GROUP):
		var ladder := node as LadderVolume
		if ladder == null or not ladder.contains_point(centre):
			continue
		# Grab only when pushing toward the ladder face (omni stick:
		# the wish direction, not the camera, decides).
		if wish_dir.dot(ladder.climb_dir) < 0.4:
			continue
		if request_state(State.LADDER):
			_ladder = ladder
			_vertical_speed = 0.0
			velocity = Vector3.ZERO
			return true
	return false

func _update_ladder(frame: InputFrame, delta: float) -> void:
	_want_tac = false
	if _ladder == null or not is_instance_valid(_ladder):
		request_state(State.AIR)
		return
	# Detach: jump press kicks off the ladder, crouch drops.
	if frame.was_pressed(InputFrame.Btn.JUMP):
		_ladder_regrab_timer = 0.3
		velocity = -_ladder.climb_dir * 3.0 + Vector3.UP * _jump_speed(GameConfig.JUMP_HEIGHT) * 0.7
		_vertical_speed = velocity.y
		request_state(State.AIR)
		move_and_slide()
		speed = Vector2(velocity.x, velocity.z).length()
		return
	if frame.was_pressed(InputFrame.Btn.CROUCH) \
			or frame.was_pressed(InputFrame.Btn.SLIDE):
		velocity = Vector3.ZERO
		_vertical_speed = 0.0
		request_state(State.AIR)
		move_and_slide()
		speed = 0.0
		return
	var climb: float = clampf(frame.move.y, -1.0, 1.0)
	var strafe: float = clampf(frame.move.x, -1.0, 1.0)
	# Top exit: feet near the volume top and still pushing up —
	# step over the ledge and let gravity settle onto it.
	if climb > 0.3 and global_position.y >= _ladder.top_y() - 0.25:
		# Lift feet to ledge height (volume top = ledge + 0.25 by
		# LadderVolume convention) so the capsule clears the corner
		# instead of hanging on the face and re-grabbing in a loop.
		global_position.y = _ladder.top_y() - 0.2
		global_position += _ladder.climb_dir * 0.3
		_ladder_regrab_timer = 0.3
		velocity = _ladder.climb_dir * 2.5 + Vector3.UP * 1.5
		_vertical_speed = velocity.y
		request_state(State.AIR)
		move_and_slide()
		speed = Vector2(velocity.x, velocity.z).length()
		return
	# Bottom exit: climbing down onto the floor.
	if climb < -0.3 and global_position.y <= _ladder.bottom_y() + 0.05 and is_on_floor():
		velocity = Vector3.ZERO
		_vertical_speed = -0.5
		request_state(State.IDLE)
		move_and_slide()
		speed = 0.0
		return
	var right: Vector3 = _ladder.climb_dir.cross(Vector3.UP).normalized()
	velocity = right * (strafe * _ladder.strafe_speed) \
		+ Vector3.UP * (climb * _ladder.climb_speed) \
		+ _ladder.climb_dir * 0.5 # stay pressed to the face
	_vertical_speed = velocity.y
	move_and_slide()
	_vertical_speed = velocity.y
	speed = Vector2(velocity.x, velocity.z).length()
	_was_grounded = is_on_floor()
	# Shuffled off the side / volume gone: fall. Test a low point:
	# the centre (feet+0.9) leaves the volume top long before the
	# feet reach the top-exit threshold.
	if not _ladder.contains_point(global_position + Vector3.UP * 0.3):
		request_state(State.AIR)

func _downhill_grade() -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 1.5)
	query.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	var normal: Vector3 = hit["normal"]
	var downhill: Vector3 = Vector3.DOWN - normal * Vector3.DOWN.dot(normal)
	# Signed slope factor: |downhill| = sin(slope angle), so a 5 deg
	# ramp reads ~0.09, not ~1.0 (the old normalized dot did).
	return downhill.dot(_slide_dir)

## Gravity scale by vertical speed: snappier fall, apex hang.
static func gravity_mult_for(vy: float) -> float:
	if vy < -GameConfig.APEX_BAND:
		return GameConfig.FALL_GRAVITY_MULT
	if absf(vy) <= GameConfig.APEX_BAND:
		return GameConfig.APEX_GRAVITY_MULT
	return 1.0

func _jump_speed(height: float) -> float:
	return sqrt(2.0 * GameConfig.GRAVITY * height)

## CoD movement core (TheHyper-Dev Call-of-Duty-Movement-in-Godot-4,
## MIT — GDScript port of the mechanism, Patrick 2026-12-15):
## Quake-style ground friction (speed-dependent drop with a
## low-speed floor) followed by projected acceleration: only the
## velocity component along the wish direction is accelerated, and
## only up to target_speed. That projection is the CoD/Quake feel:
## strafing into a turn gains speed, air control steers without
## bleeding momentum above target (bhop/slide-cancel survive), and
## releasing the stick friction-stops deterministically instead of
## lerping. Adaptations for our game, all deliberate:
## - InputFrame wish_dir (analog stick / bots / net) replaces their
##   keyboard Cmd; analog magnitude is folded into target_speed by
##   the state machine, so the stick stays analog (theirs is
##   digital-normalised) and omnidirectional sprint/slide remain.
## - Target speeds are Patrick's table (walk 4.8 / sprint 5.5 /
##   tac 7.0, crouch/prone/ADS/downed from the SM), not their
##   base-5 x multipliers. Their accel multipliers DO apply:
##   sprint x0.7, tac x0.5 (ramps slower the faster you go), air
##   x0.3. Friction/deaccel/accel values are theirs (GameConfig
##   MOVE_*).
## - Slide, mantle, prone, dive, ladder, stamina and FOV kick are
##   ours and unchanged — their repo has none of slide/mantle, and
##   its prone key duplicates crouch. Swimming is not ported: the
##   arena has no water.
static func cod_core(horizontal: Vector3, wish_dir: Vector3,
		target_speed: float, delta: float, grounded: bool,
		accel_mult: float, friction: float = GameConfig.MOVE_FRICTION,
		grip: float = GameConfig.GRIP_WALK) -> Vector3:
	var vel := horizontal
	var wish_ok: bool = wish_dir.length_squared() >= 0.0001 and target_speed > 0.01
	if grounded:
		var hor_speed := vel.length()
		if hor_speed > 0.0:
			# Pivot brake: pushing against your momentum brakes
			# harder than coasting friction, so a reversal plants
			# and turns instead of sliding through.
			var brake := 1.0
			if wish_ok:
				brake += GameConfig.MOVE_PIVOT_BRAKE \
					* clampf(-vel.normalized().dot(wish_dir), 0.0, 1.0)
			var control := maxf(hor_speed, GameConfig.MOVE_DEACCEL)
			var drop := control * friction * brake * delta
			vel *= maxf(hor_speed - drop, 0.0) / hor_speed
		if wish_ok and grip > 0.0:
			# Lateral grip: grounded direction changes bleed the
			# sideways component (tac = wide arc, walk = tight).
			# Air keeps it — air-strafe/bhop momentum survives.
			var parallel: Vector3 = wish_dir * vel.dot(wish_dir)
			var lateral: Vector3 = vel - parallel
			vel = parallel + lateral * exp(-grip * delta)
	if not wish_ok:
		return vel.limit_length(GameConfig.BHOP_MAX_SPEED) if not grounded else vel
	var current_speed := vel.dot(wish_dir)
	var add_speed := target_speed - current_speed
	if add_speed <= 0.0:
		return vel.limit_length(GameConfig.BHOP_MAX_SPEED) if not grounded else vel
	# Burst curve: strongest off the line, tapering to base rate
	# as speed approaches target (no linear-ramp robot feel).
	var burst_t: float = clampf(1.0 - maxf(current_speed, 0.0) / target_speed, 0.0, 1.0)
	var burst: float = 1.0 + GameConfig.MOVE_BURST * burst_t * burst_t
	var accel_speed := minf(
		GameConfig.MOVE_ACCEL * accel_mult * burst * delta * target_speed,
		add_speed)
	var out: Vector3 = vel + wish_dir * accel_speed
	if not grounded:
		# Air control steers, never gains: total air speed is capped
		# at max(entry speed, sprint target) and at BHOP_MAX_SPEED,
		# so perpendicular air-strafing cannot farm speed.
		var cap: float = minf(GameConfig.BHOP_MAX_SPEED,
			maxf(horizontal.length(), minf(target_speed, GameConfig.RUN_SPEED)))
		out = out.limit_length(cap)
	return out

func _cod_core(horizontal: Vector3, wish_dir: Vector3,
		target_speed: float, delta: float) -> Vector3:
	direction = wish_dir
	var grounded := is_on_floor()
	# Per-state accel/friction from GameConfig (air = 0.5x accel,
	# zero friction; crouch/prone grip harder; tac ramps slowest).
	var af: Vector2 = accel_friction_for_state(state, grounded, _want_tac)
	accel = af.x
	return cod_core(horizontal, wish_dir, target_speed, delta,
		grounded, af.x / GameConfig.MOVE_ACCEL, af.y,
		grip_for_state(state, grounded, _want_tac))

## Garbaj snap handling, adapted to Godot 4 CharacterBody3D:
## Garbaj sets `snap = -get_floor_normal()` on the floor,
## `Vector3.DOWN` airborne, `Vector3.ZERO` on jump, and passes it
## to move_and_slide_with_snap(). Godot 4 replaced that call with
## floor_snap_length + apply_floor_snap(); the equivalent states:
## grounded snap length 0.5 (set in _ready), snap released while
## _vertical_speed > 0 (jump/dive/ladder kick). `snap` is kept
## updated to Garbaj's values so the state stays inspectable.
func _garbaj_snap() -> void:
	if is_on_floor():
		snap = -get_floor_normal()
	else:
		snap = Vector3.DOWN

func _update_pose_height(delta: float) -> void:
	var target: float = GameConfig.STAND_VIEW_HEIGHT
	match state:
		State.CROUCH_IDLE, State.CROUCH_WALK:
			target = GameConfig.CROUCH_VIEW_HEIGHT
		State.SLIDE:
			target = GameConfig.SLIDE_VIEW_HEIGHT
		State.PRONE, State.DOWNED, State.DEAD:
			target = GameConfig.PRONE_VIEW_HEIGHT
		State.AIR:
			if _diving:
				target = GameConfig.PRONE_VIEW_HEIGHT
	var rate: float = (GameConfig.STAND_VIEW_HEIGHT - GameConfig.PRONE_VIEW_HEIGHT) / GameConfig.POSE_HEIGHT_LERP_SECS
	if state == State.DEAD and death_cam_active:
		target = DEATH_CAM_EYE_M
		rate = (GameConfig.STAND_VIEW_HEIGHT - DEATH_CAM_EYE_M) \
			/ DEATH_CAM_FALL_SECS
	_eye_height = move_toward(_eye_height, target, delta * rate)
	var collider_height: float = 1.8
	match state:
		State.PRONE, State.DOWNED, State.DEAD:
			collider_height = GameConfig.PRONE_CAPSULE_HEIGHT
		State.CROUCH_IDLE, State.CROUCH_WALK, State.MANTLE:
			# Mantle: the body is folded over the ledge and the
			# path-clear probe validated a crouch capsule
			# (_mantle_path_clear); keeping the 1.8 m stand capsule
			# through the climb exceeded that envelope and could
			# depenetration-pop off the ledge lip on landing.
			collider_height = 1.34
		State.SLIDE:
			collider_height = GameConfig.SLIDE_CAPSULE_HEIGHT
		State.AIR:
			# Dive capsule shrink (triage-close-bs8): mirror the
			# eye-height case above — prone height only while
			# diving, stand height for a plain jump. Safe because
			# shape.position.y = height/2 below keeps the capsule
			# bottom at the body origin (top lowers only, no
			# ground penetration or pop-up), the ease rate is the
			# existing 4 m/s, and the real dive exit lands prone
			# (same 0.68, no restore pop); any other exit restores
			# gradually like crouch/slide stand-up.
			if _diving:
				collider_height = GameConfig.PRONE_CAPSULE_HEIGHT
	var shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape != null and shape.shape is CapsuleShape3D:
		var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
		capsule.height = move_toward(capsule.height, collider_height, delta * 4.0)
		# CapsuleShape3D clamps radius to height/2: the 0.68 m prone
		# height silently shrank the 0.4 m radius to 0.34, and
		# nothing ever wrote it back — after the first prone/dive/
		# death the capsule stayed 0.68 m wide standing (audit B,
		# probed 2026-12-24). Rewrite radius from height every tick:
		# continuous (r = h/2 below 0.8 m, full 0.4 above it).
		capsule.radius = minf(0.4, capsule.height / 2.0)
		shape.position.y = capsule.height / 2.0
	_apply_rig_position()

## Write camera_offset onto the view rig. camera_offset is CAMERA-
## local (x = camera right, z = camera back), but view_rig.position
## is BODY-local and the local player's body never yaws (look yaws
## the rig alone) — writing the offset raw shifted the camera along
## body +X whatever way the player faced (at spawn yaw 90 deg a
## right lean moved the camera BACKWARD, not right). Rotate the
## offset by the camera yaw into world, then into body space (bots:
## body yaw = heading, rig yaw 0, so this reduces to the raw offset).
func _apply_rig_position() -> void:
	if view_rig == null:
		return
	var world_offset: Vector3 = camera_yaw_basis() * camera_offset
	var local: Vector3 = global_transform.basis.inverse() * world_offset
	view_rig.position = Vector3(local.x, _eye_height + local.y, local.z)

## Lean wall clamp: raycast the exact segment the eye would travel
## while peeking (lateral shift + dip) against world geometry
## (layer 1, same mask as mantle/LOS rays). A wall inside the
## segment + clearance scales the lean so the camera stops
## LEAN_WALL_CLEARANCE_M short of the face — both sides, hip and
## ADS (lean is ADS-exempt, so the clamp must be too). Clamping IN
## is instant (never a frame inside the wall); releasing eases out
## so turning away from a wall does not pop the camera sideways.
func _update_lean_clamp(delta: float) -> void:
	var desired_x: float = lean_amount * GameConfig.LEAN_OFFSET_M * motion_scale()
	var side: int = int(signf(desired_x))
	if side != 0 and _lean_clamp_side != 0 and side != _lean_clamp_side:
		lean_clamp_factor = 1.0 # new side: judge its wall fresh
	if side != 0:
		_lean_clamp_side = side
	var target := 1.0
	if side != 0 and is_inside_tree():
		var segment: Vector3 = camera_right() * desired_x \
			+ Vector3(0.0, -0.03 * absf(lean_amount) * motion_scale(), 0.0)
		var seg_len: float = segment.length()
		if seg_len > 0.001:
			var origin: Vector3 = global_position + Vector3.UP * _eye_height
			var query := PhysicsRayQueryParameters3D.create(origin,
				origin + segment.normalized()
					* (seg_len + GameConfig.LEAN_WALL_CLEARANCE_M))
			query.collision_mask = 1 # world only; bodies/hitboxes never block a peek
			query.exclude = [get_rid()]
			var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				var allowed: float = maxf(0.0,
					origin.distance_to(hit["position"])
						- GameConfig.LEAN_WALL_CLEARANCE_M)
				target = clampf(allowed / seg_len, 0.0, 1.0)
	if target < lean_clamp_factor:
		lean_clamp_factor = target
	else:
		lean_clamp_factor = move_toward(lean_clamp_factor, target,
			GameConfig.LEAN_CLAMP_RELEASE_RATE * delta)
	lean_effective = lean_amount * lean_clamp_factor

func _update_fov_and_roll(delta: float) -> void:
	_update_lean_clamp(delta)
	_update_recoil_recovery(delta)
	tick_shake(delta)
	# Layered camera: ADS zeroes every layer (stable aim),
	# reduced_motion scales them, and every target is ZERO outside
	# its state so offsets always ease back to nothing.
	var scale: float = 0.0 if ads_active else motion_scale()
	var target_kick: float = 0.0
	var attack_rate: float = GameConfig.FOV_KICK_ATTACK_RATE
	if state == State.SLIDE:
		# Entry punch decaying to sustain (see GameConfig): the
		# punch term keys off slide age, so no entry-edge state.
		target_kick = GameConfig.FOV_KICK_SLIDE_SUSTAIN_DEG \
			+ (GameConfig.FOV_KICK_SLIDE_DEG
				- GameConfig.FOV_KICK_SLIDE_SUSTAIN_DEG) \
				* exp(-_slide_age * GameConfig.FOV_KICK_SLIDE_PUNCH_DECAY)
		attack_rate = GameConfig.FOV_KICK_SLIDE_ATTACK_RATE
	elif _want_tac:
		target_kick = GameConfig.FOV_KICK_TAC_DEG
	elif state == State.SPRINT or speed > GameConfig.RUN_SPEED * 0.9:
		target_kick = GameConfig.FOV_KICK_SPRINT_DEG
	target_kick *= scale # ADS zeroes, reduced-motion scales punch too
	# Exponential damping, not linear move_toward: fast attack,
	# soft arrival, frame-rate independent at any physics tick.
	var rate: float = attack_rate if target_kick > _fov_kick \
		else GameConfig.FOV_KICK_RELEASE_RATE
	_fov_kick = lerpf(_fov_kick, target_kick,
		1.0 - exp(-rate * maxf(delta, 0.0)))
	# FOV single owner: ViewmodelController writes the main camera
	# FOV (hip/ADS lerp + this kick). Movement only writes when no
	# viewmodel is wired (bots/tools/tests), never fighting it.
	if _camera != null and viewmodel == null:
		_camera.fov = GameConfig.DEFAULT_FOV + _fov_kick

	# Body feel (Patrick 2026-12-17): gait bob synced to footfalls,
	# strafe lean, turn lean, sprint roll follows the bob instead of
	# a constant one-direction tilt, slide roll follows slide side.
	var stride_now: float = stride_for_state(state, speed)
	var bob_phase := 0.0
	gait_bob = Vector3.ZERO
	if _was_grounded and speed > 0.5 and stride_now > 0.0:
		bob_phase = (_step_accum / stride_now + (0.0 if _step_left else 1.0)) * PI
		var amp := 0.030 if _want_tac else (0.026 if speed > GameConfig.RUN_SPEED * 0.9 else 0.017)
		if state in [State.CROUCH_IDLE, State.CROUCH_WALK]:
			amp = 0.010
		gait_bob = Vector3(sin(bob_phase) * amp * 0.55,
			-absf(sin(bob_phase)) * amp, 0.0)
	var lateral := Vector3(velocity.x, 0.0, velocity.z).dot(camera_right())
	# Pivot lean: pivot_amount mirrors the animation driver's
	# pivot_signal() (clip actually playing) — never a local read.
	var target_roll: float = pivot_amount * 3.0
	target_roll += clampf(-lateral / GameConfig.RUN_SPEED, -1.0, 1.0) * 1.6 # strafe lean
	target_roll += _turn_lean_deg
	_turn_lean_deg = move_toward(_turn_lean_deg, 0.0, delta * 6.0)
	if state == State.MANTLE:
		# Climb read (Patrick 2026-12-17: "no animation, player
		# just goes up"): camera dips and rolls through the
		# pull-up so the climb reads in FPV, not just TPS.
		var mp: float = clampf(_mantle_timer / maxf(_mantle_duration, 0.01), 0.0, 1.0)
		# Low vault: body rolls over the planted left hand as the
		# legs swing across. High climb: smaller alternating roll
		# through the two-hand pull-up.
		target_roll += sin(mp * PI) * 6.0 if not _mantle_high else sin(mp * TAU) * 2.5
	elif state == State.SLIDE:
		# Directional lean: roll follows where the slide actually
		# goes relative to the camera (was binary sign: every
		# slide rolled a flat +-8, forward included).
		target_roll = slide_camera_roll_deg(slide_lean)
	elif state != State.MANTLE:
		if _want_tac:
			target_roll += sin(bob_phase) * 1.8
		elif speed > GameConfig.RUN_SPEED * 0.9:
			target_roll += sin(bob_phase) * 1.2
	# Lean roll rides on top and is NOT zeroed by ADS (peek+ADS);
	# reduced-motion still scales it via motion_scale(). Roll uses
	# the WALL-CLAMPED lean so camera tilt matches camera travel.
	target_roll = target_roll * scale + lean_effective * GameConfig.LEAN_ROLL_DEG * motion_scale()
	if death_cam_active:
		target_roll = _death_roll_sign * DEATH_CAM_ROLL_DEG * death_cam_fall()
	_camera_roll = move_toward(_camera_roll, target_roll, GameConfig.CAMERA_ROLL_RATE * delta)
	if view_rig != null:
		var euler: Vector3 = view_rig.rotation
		# Shake roll rides on top of the smoothed roll (ADS steadies
		# it, never fully removes it - explosions still register).
		view_rig.rotation = Vector3(euler.x, euler.y,
			deg_to_rad(_camera_roll + shake_roll_deg * (0.6 if ads_active else 1.0)))

	# State offset layer (sprint/tac/slide/dive) + pitch layer.
	var target_offset := Vector3.ZERO
	var target_pitch := 0.0
	if state == State.MANTLE:
		var mp2: float = clampf(_mantle_timer / maxf(_mantle_duration, 0.01), 0.0, 1.0)
		target_offset = Vector3(0.0, -(0.13 if _mantle_high else 0.06) * sin(mp2 * PI), 0.0)
		target_pitch = (9.0 if _mantle_high else 4.0) * sin(mp2 * PI)
	elif state == State.SLIDE:
		# Lean shifts the camera toward the travel side and the
		# pitch layer follows forward/back (back slide pitches
		# the other way instead of reading as a forward slide).
		var lean := slide_lean
		target_offset = GameConfig.CAM_OFFSET_SLIDE \
			+ Vector3(0.05 * lean.x, -0.02 * absf(lean.x), 0.0)
		target_pitch = GameConfig.CAM_PITCH_SLIDE_DEG * lean.y
	elif state == State.AIR and _diving:
		target_offset = GameConfig.CAM_OFFSET_DIVE
		target_pitch = GameConfig.CAM_PITCH_DIVE_DEG
	elif _want_tac:
		target_offset = GameConfig.CAM_OFFSET_TAC
	elif state == State.SPRINT or state == State.TAC_SPRINT:
		target_offset = GameConfig.CAM_OFFSET_SPRINT
	_camera_offset_cur = _camera_offset_cur.move_toward(
		target_offset * scale, GameConfig.CAM_OFFSET_RATE * delta)
	_camera_pitch_cur = move_toward(_camera_pitch_cur, target_pitch * scale,
		GameConfig.CAMERA_ROLL_RATE * delta)
	camera_offset_layer = _camera_offset_cur
	camera_pitch_offset_deg = _camera_pitch_cur
	# Landing layer rides on top, un-eased (its own sin envelope),
	# scaled the same way; total returns to ZERO when all layers end.
	var bob_scale := 0.15 if ads_active else motion_scale()
	camera_offset = _camera_offset_cur + Vector3(0.0, -landing_dip * scale, 0.0) \
		+ gait_bob * bob_scale \
		+ Vector3(lean_effective * GameConfig.LEAN_OFFSET_M * motion_scale(), \
			-0.03 * absf(lean_effective) * motion_scale(), 0.0) \
		+ shake_offset * (0.6 if ads_active else 1.0) # peek shift, ADS-exempt, wall-clamped
	_apply_rig_position()

	if viewmodel != null:
		var lowered := Vector3(0.05, -0.12, -0.05)
		var target: Vector3 = lowered if (_want_tac or state == State.SLIDE) else Vector3.ZERO
		viewmodel.position = viewmodel.position.move_toward(target, delta * 0.8)
