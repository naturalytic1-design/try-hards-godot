## CoD-style viewmodel controller (Patrick spec, 2026-12-12).
## Attached to ViewModelPivot inside the SubViewport. Spring sway/inertia
## (Hooke's Law), strafe roll, figure-8 bob, ADS blending, recoil impulse.
## Integration: see docs/COD-VM-INTEGRATION.md — the owner feeds
## look_delta (px), move_input (Vector2), aiming, grounded each frame,
## and calls add_recoil_impulse() on every shot.
class_name ViewmodelController
extends Node3D

const _WPS = preload("res://scripts/weapon_pose_system.gd")

enum StanceState { IDLE_WALK, SPRINT, TAC_SPRINT, CROUCH, PRONE, SLIDE, MANTLE, DIVE }
var stance: StanceState = StanceState.IDLE_WALK
var _stance_pos := Vector3.ZERO
var _stance_rot := Vector3.ZERO
const STANCE_BLEND := 10.0
## PROTECTED CENTRE (Patrick guide): the crosshair area no
## non-ADS viewmodel animation may sweep — inspect / melee /
## reload / swap / draw / stances all stay out; hip sits
## lower-right of it. Screen fractions: x 0.44..0.56,
## y 0.38..0.56 (154x130 px at 1280x720, centred on the
## crosshair horizontally, extending further up than down
## because hands legitimately occupy bottom-centre).
## Measured on rendered pixels by tools/vm_centre_probe.gd.
## ADS is exempt: the sight belongs on the centre axis.
const PROTECTED_CENTRE := Rect2(0.44, 0.38, 0.12, 0.18)
## Hip alignment target (Patrick guide): muzzle/bore reference
## sits +65 px right of screen centre at 1280x720 (below centre,
## bore line still through the crosshair), every weapon.
const HIP_ALIGNMENT_TARGET_PX := 65.0
const HIP_ALIGNMENT_REF_SIZE := Vector2(1280.0, 720.0)

func set_stance(s: StanceState) -> void:
	stance = s

## Directional slide lean (Patrick 2026-12-19, gap 1): slide
## direction in camera space from PlayerMovement.slide_lean —
## x lateral (-1 left..+1 right), y forward (-1 back..+1 fwd).
## Fed every frame by the owner; ZERO outside a slide.
var slide_lean := Vector2.ZERO

func set_slide_lean(lean: Vector2) -> void:
	slide_lean = lean

## Stance poses are OFFSETS from the per-weapon hip pose, never
## absolute: the old absolute sprint/tac/slide values were tuned
## against a hip at (0.09,-0.12) and, after hip moved lower-right
## to ~(0.13,-0.21), tac/slide raised the gun straight through
## the protected centre (probe: 9-22k intrusion px/frame).
## Every offset keeps the gun lower-right of PROTECTED_CENTRE.
func _stance_target() -> Array:
	match stance:
		StanceState.SPRINT:
			# Low ready carry, muzzle slightly down-left but the
			# gun stays diagonal lower-right (was -15/23/-11: gun
			# lay flat across the bottom, muzzle pointing left).
			# Tac sprint is the muzzle-UP carry; sprint is not.
			return [hip_position + Vector3(-0.02, -0.03, -0.01),
				hip_rotation_deg + Vector3(-8, 21, -8)]
		StanceState.TAC_SPRINT:
			# Muzzle up but out to the right shoulder, stock low:
			# canted carry that never crosses centre.
			return [hip_position + Vector3(0.07, -0.05, 0.01),
				hip_rotation_deg + Vector3(18, -18, -20)]
		StanceState.SLIDE:
			# Directional lean: forward slide (lean 0,1) keeps
			# the authored pose exactly; a right slide cants
			# harder and shifts right/down, a left slide
			# uprights and shifts left, a back slide pitches
			# the muzzle up instead of reading forward.
			var lean := slide_lean
			return [hip_position + Vector3(0.02 + 0.05 * lean.x,
					-0.04 - 0.02 * absf(lean.x), -0.01),
				hip_rotation_deg + Vector3(2.0 + 5.0 * (lean.y - 1.0),
					8.0 - 14.0 * lean.x, -14.0 - 10.0 * lean.x)]
		StanceState.DIVE:
			# Airborne dive: gun thrust forward and DOWN toward
			# the landing, canted opposite the slide (-14 roll)
			# so slide and dive never read as the same pose.
			# Was PRONE stance (near-hip), indistinguishable.
			return [hip_position + Vector3(-0.03, -0.07, -0.05),
				hip_rotation_deg + Vector3(16, -4, 14)]
		StanceState.MANTLE:
			# Mild base only — the authored low-vault / high-climb
			# curves in _mantle_offset() own the animation (fed
			# progress from PlayerMovement, locked to the body).
			return [hip_position + Vector3(0.03, -0.05, 0.02),
				hip_rotation_deg + Vector3(8, -6, -8)]
		StanceState.CROUCH, StanceState.PRONE:
			return [hip_position + Vector3(0.0, -0.005, 0.0),
				hip_rotation_deg + Vector3(0, 0, -2)]
		_: return [hip_position, hip_rotation_deg]

@export_group("References")
@export var main_camera: Camera3D
@export var player_body: CharacterBody3D

@export_group("CoD Framing (Hip Fire)")
## X right, Y down(-), Z forward(-)/closer(+). Patrick: pushed back into
## camera a little vs spec -0.22 -> -0.18, bigger FPV read.
@export var hip_position := Vector3(0.16, -0.26, -0.31) # CODM lower-right, pushed back (2026-12-22); per-gun profile overwrites on equip
@export var hip_rotation_deg := Vector3(6.5, 7.0, -8.0)

@export_group("ADS")
## Tuned so the AK74U iron sight lands dead centre (measured, see
## out/codvm/ captures); spec base was (0,-0.085,-0.16).
@export var ads_position := Vector3(0.0, -0.177, -0.16)
@export var ads_rotation_deg := Vector3.ZERO
@export var ads_speed := 10.0 # external advice: smoother raise
@export var ads_viewmodel_fov := 50.0 # Iron Rift look: clearer ADS, sight smaller in frame
@export var hip_viewmodel_fov := 56.0 # Warzone natural perspective
@export var hip_world_fov := 90.0
@export var ads_world_fov := 55.0
## ADS FOV sync (Phase 3, settings): OFF (default) ADS world FOV
## is the per-weapon ads_world_fov above (55 until a gun equips;
## CodVmVariant feeds GunData.ads_fov) whatever the hip FOV. ON:
## ADS FOV scales with the hip FOV slider at that weapon's
## ads/90 ratio, so each gun's zoom amount feels identical at
## any hip FOV (at hip 90 both agree; default 55 keeps 55/90).
var ads_fov_sync := false
func effective_ads_world_fov() -> float:
	if ads_fov_sync:
		return clampf(hip_world_fov * ads_world_fov / 90.0, 30.0, 100.0)
	return ads_world_fov

@export_group("Spring Physics")
@export var sway_pos_amount := 0.0015
@export var sway_rot_amount := 0.32
@export var strafe_roll_deg := 3.0
## CORNER SLICING (Patrick 2026-12-19, BO6 gap): hip-only weapon
## yaw when strafing near a wall/corner, inverse-speed scaled
## (full at slow clear, 0.15x at sprint). Capped 7deg — the
## supplied 22deg overwrote pivot yaw, fought sway/recoil/ADS
## and swept the protected centre (leaned-gun lesson). ADS
## exactly zero. Wall gate: side rays in the PLAYER world
## (this pivot lives in the SubViewport world).
var corner_slice_enabled := true
var corner_slice_deg := 0.0 # current applied yaw, read by tests
var corner_wall_override := -1.0 # >=0 forces proximity 0..1 (tools/tests)
const CORNER_SLICE_MAX_DEG := 7.0
const CORNER_WALL_RANGE := 1.4
var _corner_slice := 0.0
## LEANED-GUN CLAMPS (Patrick 2026-12-19): look_delta is px-equiv
## (yaw rad x800), so a normal 90deg/s turn fed target roll
## -5.4deg and a fast flick -27deg, unclamped — gun leaned hard
## on top of the intentional -4deg hip cant + 3deg strafe roll.
## Dynamic sway/strafe tilt now clamps cleanly; hip cant and ADS
## zero-roll are authored framing, untouched.
const SWAY_POS_CLAMP := Vector3(0.035, 0.035, 0.02)
const SWAY_ROT_CLAMP_DEG := Vector3(6.0, 7.0, 6.0) # z incl. strafe roll
@export var spring_stiffness := 180.0
@export var spring_damping := 18.0

@export_group("Movement Bob")
@export var bob_frequency := 11.0
@export var bob_amplitude := Vector2(0.010, 0.012)

## Weapon swap FROM THE BACK (Patrick 2026-12-13, corrected: the
## down/bottom swing was not it). Holster: current gun slings back
## over the right shoulder — muzzle rotates up and back past
## vertical, gun arcs up/right and behind the camera plane, exiting
## top/back of frame. At the hidden midpoint the owner swaps
## rig/parts (swap_midpoint). Draw: new gun comes from behind the
## back over the shoulder — enters top/back muzzle-up-back, rotates
## forward/down into hip/stance ready. Pivot offset only; authored
## per-weapon grips untouched. Offset rides on stance+ADS blending.
signal swap_midpoint
signal swap_finished
const SWAP_BACK_POS := Vector3(0.46, 0.12, -0.04) # up/right over shoulder; lower than before so the arc stays right of PROTECTED_CENTRE
const SWAP_BACK_ROT := Vector3(54.0, -28.0, -32.0) # muzzle up/back over shoulder
var _swap_t := -1.0 # <0 idle, else 0..1
var _swap_duration := 0.58
var _swap_mid_fired := false

func start_swap(duration: float) -> void:
	cancel_melee()
	cancel_centre_guard()
	_swap_duration = clampf(duration, 0.5, 0.65)
	_swap_t = 0.0
	_swap_mid_fired = false
	# ADS cancelled on swap: update_viewmodel forces is_aiming
	# false for the whole swing, so ads_weight DECAYS through
	# the normal ADS lerp instead of snapping to hip in 1 frame.

func cancel_swap() -> void:
	_swap_t = -1.0
	_swap_mid_fired = false

func is_swapping() -> bool:
	return _swap_t >= 0.0

func swap_progress() -> float:
	return _swap_t

## ONE-HAND draw (Patrick 2026-12-13: "only the right hand"
## draws from the back, not two). Left-hand release weight:
## ramps 0->1 over the first 18% (left hand lets go before the
## sling), holds released through holster + draw, ramps back
## 1->0 over the last 18% as the gun settles into ready and
## the left hand re-grips the handguard/grip panel.
func swap_left_release() -> float:
	if _swap_t < 0.0:
		return 0.0
	if _swap_t < 0.18:
		var u := _swap_t / 0.18
		return u * u * (3.0 - 2.0 * u)
	if _swap_t > 0.82:
		var u := (_swap_t - 0.82) / 0.18
		return 1.0 - u * u * (3.0 - 2.0 * u)
	return 1.0

## FPV MANTLE ANIMATIONS (Patrick 2026-12-17): two authored
## procedural curves on the CoD pivot, progress fed from
## PlayerMovement.mantle_progress() so gun/hands stay locked to
## the body climb. Grips untouched: right hand never leaves the
## weapon; the LEFT hand plants via the same IK release path as
## the one-hand draw (mantle_left_plant weight + camera-space
## plant point, applied by CodVmVariant / fpv_bs_rig).
##  LOW VAULT (ledge <= 1.1 m, ~0.5 s): left hand plants on the
##  ledge top, weapon stays ready in the right hand swung out
##  to the right and canted, body rolls over the plant as the
##  legs swing across (camera roll in PlayerMovement; the FPV
##  rig is arms-only, no leg geometry to show), left hand
##  re-grips as the gun settles.
##  HIGH CLIMB (ledge > 1.1 m, 0.65-0.9 s): both hands pull up
##  (reference: mantle-trim.mp4, hands on the top beam, body
##  over) — left hand plants high on the ledge, weapon lowered
##  hard down-right in the right hand, pull pulse as the body
##  rises, weapon recovers last.
var _mantle_active := false
var _mantle_high := false
var _mantle_s := 0.0

func set_mantle(active: bool, high: bool, progress: float) -> void:
	_mantle_active = active
	_mantle_high = high
	_mantle_s = clampf(progress, 0.0, 1.0)

func is_mantling() -> bool:
	return _mantle_active

func mantle_is_high() -> bool:
	return _mantle_high

static func _smooth(a: float, b: float, x: float) -> float:
	var u := clampf((x - a) / maxf(b - a, 0.0001), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

## Left-hand plant weight 0..1 (0 = on gun grip, authored).
func mantle_left_plant() -> float:
	if not _mantle_active:
		return 0.0
	if _mantle_high:
		return _smooth(0.0, 0.16, _mantle_s) * (1.0 - _smooth(0.78, 0.98, _mantle_s))
	return _smooth(0.0, 0.20, _mantle_s) * (1.0 - _smooth(0.68, 0.95, _mantle_s))

## Plant point in CAMERA space (x right, y up, -z forward):
## on the ledge top ahead-left; as the body passes over it the
## hand travels down/back relative to the camera, then releases.
func mantle_left_plant_point() -> Vector3:
	var s := _mantle_s
	if _mantle_high:
		var over := _smooth(0.35, 1.0, s)
		return Vector3(-0.17, lerpf(-0.02, -0.48, over), lerpf(-0.62, -0.34, over))
	var over2 := _smooth(0.30, 1.0, s)
	return Vector3(-0.20, lerpf(-0.24, -0.52, over2), lerpf(-0.58, -0.30, over2))

func _mantle_offset() -> Array:
	if not _mantle_active:
		return [Vector3.ZERO, Vector3.ZERO]
	var s := _mantle_s
	if _mantle_high:
		# Envelope: weapon drops fast, holds lowered through the
		# pull, recovers in the last quarter.
		var w := _smooth(0.0, 0.18, s) * (1.0 - _smooth(0.74, 1.0, s))
		var pos := Vector3(0.08, -0.17, 0.07) * w
		# Pull pulse: gun rises/falls with the two-hand pull-up.
		pos.y += sin(s * TAU) * 0.035 * w
		pos.x += sin(s * PI) * 0.02
		return [pos, Vector3(36.0, -16.0, -26.0) * w]
	# Low vault: gun swung right + canted, still ready; swing
	# envelope peaks mid-vault as the legs come across.
	var w2 := sin(PI * clampf(s, 0.0, 1.0))
	var pos2 := Vector3(0.06, -0.035, 0.015) * w2
	pos2.y += sin(s * TAU) * 0.012 * w2 # leg-swing bounce
	return [pos2, Vector3(11.0, -9.0, -19.0) * w2]

func _swap_offset() -> Array:
	if _swap_t < 0.0:
		return [Vector3.ZERO, Vector3.ZERO]
	# 0..0.45 holster sling over shoulder, 0.45..0.55 hidden behind
	# back (rig swaps), 0.55..1 draw from behind back into ready.
	var w: float
	if _swap_t < 0.45:
		var u := _swap_t / 0.45
		w = u * u * (3.0 - 2.0 * u)
	elif _swap_t < 0.55:
		w = 1.0
	else:
		var u := (_swap_t - 0.55) / 0.45
		w = 1.0 - u * u * (3.0 - 2.0 * u)
	# Rotation leads position: muzzle tips up/back over the shoulder
	# before the gun leaves frame, and is still muzzle-back as the
	# new gun enters, rotating forward last into ready.
	var wr := clampf(w * 1.05, 0.0, 1.0)
	# Arc lift: path bulges up over the shoulder, not a straight slide.
	var pos := SWAP_BACK_POS * w
	pos.y += sin(w * PI) * 0.02
	pos.x += sin(w * PI) * 0.06
	return [pos, SWAP_BACK_ROT * wr]

## MELEE (Patrick guide): butt-strike swing that stays in the
## lower-right quadrant — gun dips right/down, muzzle swings
## RIGHT (negative yaw), never across the protected centre.
## Envelope sin(pi*t): starts/ends exactly at hip, no stuck
## offset. Interrupts inspect/reload at the variant level;
## swap/draw cancel it here.
const MELEE_POS := Vector3(0.06, -0.045, -0.03)
const MELEE_ROT := Vector3(-14.0, -26.0, -18.0)
var _melee_t := -1.0
var _melee_duration := 0.6

func start_melee(duration: float = 0.6) -> void:
	cancel_centre_guard()
	_melee_duration = clampf(duration, 0.2, 1.2)
	_melee_t = 0.0
	# ADS cancelled: is_aiming forced false during the swing,
	# ads_weight decays via the ADS lerp (no 1-frame snap).

func cancel_melee() -> void:
	_melee_t = -1.0

func is_melee() -> bool:
	return _melee_t >= 0.0

func melee_progress() -> float:
	return _melee_t

func _melee_offset() -> Array:
	if _melee_t < 0.0:
		return [Vector3.ZERO, Vector3.ZERO]
	var w := sin(PI * clampf(_melee_t, 0.0, 1.0))
	return [MELEE_POS * w, MELEE_ROT * w]

## CENTRE GUARD: pivot offset envelope for authored clips that
## cannot be re-authored (AK74U INSPEC/RELOAD sweep the centre
## as authored). The owner arms it for the clip duration; the
## envelope ramps in/out (trapezoid) and always returns to
## exactly zero — cancelling mid-clip leaves no stuck offset.
var _guard_t := -1.0
var _guard_duration := 1.0
var _guard_pos := Vector3.ZERO
var _guard_rot := Vector3.ZERO

func start_centre_guard(pos: Vector3, rot_deg: Vector3, duration: float) -> void:
	_guard_pos = pos
	_guard_rot = rot_deg
	_guard_duration = maxf(duration, 0.1)
	_guard_t = 0.0

func cancel_centre_guard() -> void:
	_guard_t = -1.0
	_guard_pos = Vector3.ZERO
	_guard_rot = Vector3.ZERO

func is_centre_guard() -> bool:
	return _guard_t >= 0.0

func _guard_offset() -> Array:
	if _guard_t < 0.0:
		return [Vector3.ZERO, Vector3.ZERO]
	var u := clampf(_guard_t, 0.0, 1.0)
	var w := clampf(minf(u / 0.06, (1.0 - u) / 0.12), 0.0, 1.0)
	w = w * w * (3.0 - 2.0 * w)
	return [_guard_pos * w, _guard_rot * w]

var ads_weight := 0.0
## Per-weapon derived-pose data (single base pose per weapon;
## hip/ads pivot profile is measured VmSpec data, these scales +
## recoil Curve are GunData/class data). Shared system, no
## per-weapon code/clips for sway/bob/breathing/strafe/recoil.
var pose_sway_scale := 1.0
var pose_bob_scale := 1.0
var pose_breathing_scale := 1.0
var pose_strafe_gain := 1.0
var pose_recoil_curve: Curve
var pose_recoil_decay_secs := 0.35
var _recoil_peak_pos := Vector3.ZERO
var _recoil_peak_rot := Vector3.ZERO
var _recoil_age := 999.0
var _breath_t := 0.0
var _stance_pos_vel := Vector3.ZERO
var _stance_rot_vel := Vector3.ZERO
var _bob_weight_vel := 0.0
var _corner_vel := 0.0
var _inertia_vel := Vector3.ZERO

func set_weapon_pose_data(d: Dictionary) -> void:
	pose_sway_scale = float(d.get("sway", 1.0))
	pose_bob_scale = float(d.get("bob", 1.0))
	pose_breathing_scale = float(d.get("breathing_scale", 1.0))
	pose_strafe_gain = float(d.get("strafe", 1.0))
	pose_recoil_curve = d.get("recoil_curve", null)
	pose_recoil_decay_secs = float(d.get("recoil_decay", 0.35))
## Movement FOV kick (deg: sprint +5 / tac +8 / slide +10),
## fed by the owner from PlayerMovement.fov_kick each frame.
## Combined into the single final main-camera FOV write below;
## scaled out by ADS weight so ADS zoom stays pure.
var fov_kick := 0.0
func set_fov_kick(deg: float) -> void:
	fov_kick = deg
var _pos_spring := Vector3.ZERO
var _pos_vel := Vector3.ZERO
var _rot_spring := Vector3.ZERO
var _rot_vel := Vector3.ZERO
var _look_delta := Vector2.ZERO
var _bob_timer := 0.0
var _bob_weight := 0.0 # fades in/out, never phase-resets (no pop)
var _ads_vel := 0.0 # ADS spring velocity (anim-stack tune)
var _breath_phase := 0.0
var _prev_body_vel := Vector3.ZERO
var _inertia := Vector3.ZERO # accel-lag offset (weapon mass)

@onready var _sub_viewport: SubViewport = get_viewport() as SubViewport
@onready var _vm_camera: Camera3D = get_parent() as Camera3D

func _ready() -> void:
	position = hip_position
	rotation_degrees = hip_rotation_deg
	if _vm_camera:
		_vm_camera.fov = hip_viewmodel_fov
		_vm_camera.near = 0.01
	_sync_viewport_size()
	get_tree().root.size_changed.connect(_sync_viewport_size)

## Owner accumulates touch-drag / mouse look (pixels) here.
func add_look_delta(px: Vector2) -> void:
	_look_delta += px

func _process(_delta: float) -> void:
	# Externally driven: owner calls update_viewmodel() each frame and
	# resets its look_delta. Here only keep VM camera aligned for light.
	if main_camera and _vm_camera:
		_vm_camera.global_transform = main_camera.global_transform

var _aiming := false
func set_aiming(on: bool) -> void:
	_aiming = on

## Viewmodel camera FOV in effect right now (hip->ADS smoothstep
## lerp). Projection/measurement code uses this, never a constant.
func current_vm_fov() -> float:
	var w := ads_weight * ads_weight * (3.0 - 2.0 * ads_weight)
	return lerpf(hip_viewmodel_fov, ads_viewmodel_fov, w)

var _vm_fov_applied := -1.0 # last FOV written to the VM camera

func update_viewmodel(delta: float, look_delta: Vector2, move_input: Vector2, is_aiming: bool, is_grounded: bool) -> void:
	if _swap_t >= 0.0:
		_swap_t += delta / _swap_duration
		if not _swap_mid_fired and _swap_t >= 0.5:
			_swap_mid_fired = true
			swap_midpoint.emit()
		if _swap_t >= 1.0:
			_swap_t = -1.0
			swap_finished.emit()
		is_aiming = false # ADS cancelled for the whole swing
	if _melee_t >= 0.0:
		_melee_t += delta / _melee_duration
		if _melee_t >= 1.0:
			_melee_t = -1.0
		is_aiming = false # ADS cancelled for the swing
	if _guard_t >= 0.0:
		_guard_t += delta / _guard_duration
		if _guard_t >= 1.0:
			cancel_centre_guard()
	var target_ads := 1.0 if is_aiming else 0.0
	# ADS spring: raise velocity ramps in and settles, never steps
	# (linear lerp popped gun velocity at raise start/end).
	var ads_step: Array = BlendEngine.smooth_damp(ads_weight, _ads_vel,
		target_ads, 2.0 / maxf(ads_speed, 0.1), delta)
	ads_weight = clampf(ads_step[0], 0.0, 1.0); _ads_vel = ads_step[1]
	# Smoothstep ADS curve: gentle raise, settle into centre (no snap).
	var ads_w := ads_weight * ads_weight * (3.0 - 2.0 * ads_weight)
	var hip_factor := lerpf(1.0, 0.15, ads_w)
	if _vm_camera:
		# Only write when changed: at hip/ADS rest the FOV is
		# constant and the per-frame write was pure churn.
		var vm_fov_now := lerpf(hip_viewmodel_fov, ads_viewmodel_fov, ads_w)
		if absf(vm_fov_now - _vm_fov_applied) > 0.001:
			_vm_fov_applied = vm_fov_now
			_vm_camera.fov = vm_fov_now
	if main_camera:
		# Single final FOV write: hip/ADS lerp + movement kick
		# (kick fades out as ADS zooms in).
		main_camera.fov = lerpf(hip_world_fov, effective_ads_world_fov(), ads_w) \
			+ fov_kick * (1.0 - ads_w)
	var target_pos := (Vector3(
		-look_delta.x * sway_pos_amount,
		look_delta.y * sway_pos_amount,
		-move_input.y * 0.012) * hip_factor * pose_sway_scale).clamp(
		-SWAY_POS_CLAMP, SWAY_POS_CLAMP)
	var target_rot := (Vector3(
		-look_delta.y * sway_rot_amount,
		-look_delta.x * sway_rot_amount,
		(-move_input.x * strafe_roll_deg * pose_strafe_gain) + (-look_delta.x * sway_rot_amount * 0.8)) * hip_factor * pose_sway_scale).clamp(
		-SWAY_ROT_CLAMP_DEG, SWAY_ROT_CLAMP_DEG)
	# Movement sway: critically damped spring (analytic, exact any
	# dt, no overshoot/floaty lerp). Omega = sqrt(stiffness) keeps
	# the tuned settle rate; strafe tilt rides the same channel.
	var omega := sqrt(maxf(spring_stiffness, 1.0))
	var sp := _WPS.spring_critical_v3(_pos_spring, _pos_vel, target_pos, omega, delta)
	_pos_spring = sp[0]; _pos_vel = sp[1]
	var sr := _WPS.spring_critical_v3(_rot_spring, _rot_vel, target_rot, omega, delta)
	_rot_spring = sr[0]; _rot_vel = sr[1]
	# Recoil/sway clamps: visible kick, no auto-fire walk-off,
	# no leaned gun from spring overshoot on any axis.
	_pos_vel = _pos_vel.clamp(Vector3(-0.5, -0.5, -0.6), Vector3(0.5, 0.5, 0.9))
	_rot_vel = _rot_vel.clamp(Vector3(-70.0, -45.0, -55.0), Vector3(70.0, 45.0, 55.0))
	_pos_spring = _pos_spring.clamp(
		Vector3(-0.04, -0.04, -0.04), Vector3(0.04, 0.02, 0.04))
	_rot_spring = _rot_spring.clamp(
		Vector3(-SWAY_ROT_CLAMP_DEG.x, -SWAY_ROT_CLAMP_DEG.y, -SWAY_ROT_CLAMP_DEG.z),
		Vector3(4.0, SWAY_ROT_CLAMP_DEG.y, SWAY_ROT_CLAMP_DEG.z))
	# Speed bob (feel pass): phase advances by DISTANCE travelled
	# (footfall-locked, same stride family as footsteps), amplitude
	# grows with gait (walk < sprint < tac), weight fades instead
	# of resetting phase. Weapon inertia: gun lags body accel.
	var bob_offset := Vector3.ZERO
	var body_speed := 0.0
	var landing_dip := 0.0
	if player_body != null:
		var vel: Vector3 = player_body.velocity
		body_speed = Vector2(vel.x, vel.z).length()
		var accel_h: Vector3 = (Vector3(vel.x, 0.0, vel.z) - _prev_body_vel) / maxf(delta, 0.001)
		_prev_body_vel = Vector3(vel.x, 0.0, vel.z)
		var local_accel: Vector3 = accel_h
		if player_body.has_method("camera_yaw"):
			local_accel = Basis(Vector3.UP, player_body.call("camera_yaw")).inverse() * accel_h
		var inertia_target := Vector3(
			clampf(-local_accel.x * 0.0016, -0.02, 0.02),
			clampf(-absf(local_accel.length()) * 0.0004, -0.012, 0.0),
			clampf(local_accel.z * 0.0016, -0.02, 0.025)) * hip_factor
		var si := _WPS.spring_critical_v3(_inertia, _inertia_vel, inertia_target, 8.0, delta)
		_inertia = si[0]; _inertia_vel = si[1]
		var dip_v: Variant = player_body.get("landing_dip")
		if dip_v != null:
			landing_dip = float(dip_v)
	if player_body == null:
		body_speed = move_input.length() * 5.5 # tools/tests without a body
	# No stride bob in slide/dive/mantle (no footfalls there);
	# crouch/prone bob damped. Gait amplitude above handles
	# walk<sprint<tac scaling.
	var stance_bob := 1.0
	match stance:
		StanceState.SLIDE, StanceState.DIVE, StanceState.MANTLE:
			stance_bob = 0.0
		StanceState.CROUCH, StanceState.PRONE:
			stance_bob = 0.6
	var bob_target := stance_bob if (is_grounded and body_speed > 0.6) else 0.0
	var sb := _WPS.spring_critical(_bob_weight, _bob_weight_vel, bob_target, 5.0, delta)
	_bob_weight = clampf(sb.x, 0.0, 1.0); _bob_weight_vel = sb.y
	if _bob_weight > 0.001 and body_speed > 0.1:
		var stride: float = clampf(0.75 + 0.26 * body_speed, 1.1, 2.7)
		_bob_timer += body_speed * delta / stride * PI
		var gait_amp: float = clampf(0.7 + body_speed * 0.11, 0.7, 1.5)
		bob_offset.x = cos(_bob_timer * 0.5) * bob_amplitude.x * gait_amp * hip_factor * _bob_weight * pose_bob_scale
		bob_offset.y = -absf(sin(_bob_timer)) * bob_amplitude.y * gait_amp * hip_factor * _bob_weight * pose_bob_scale
	bob_offset += _inertia
	bob_offset.y -= landing_dip * 0.35 * hip_factor # gun dips with the landing, same timing as camera
	# Breathing: gun never sits frozen at idle; ADS breath is slower
	# and shallower, locomotion bob suppresses it. Tiny by design —
	# protected centre / bore line are measured with it running.
	_breath_phase = wrapf(_breath_phase + TAU * lerpf(BlendEngine.BREATH_HZ_IDLE,
		BlendEngine.BREATH_HZ_ADS, ads_w) * delta, 0.0, TAU)
	var breath_w := (1.0 - _bob_weight) * lerpf(1.0, 0.55, ads_w)
	if stance == StanceState.SLIDE or stance == StanceState.DIVE \
			or stance == StanceState.MANTLE or stance == StanceState.TAC_SPRINT:
		breath_w = 0.0
	_breath_t += delta
	var breath := _WPS.breathing(_breath_t * 1.6) * breath_w * pose_breathing_scale
	var breath_pos := Vector3(breath * 0.0007, breath * 0.0012, 0.0)
	var breath_rot := Vector3(breath * 0.05, breath * 0.03, 0.0)
	var st := _stance_target()
	if _stance_pos == Vector3.ZERO and _stance_rot == Vector3.ZERO:
		_stance_pos = hip_position; _stance_rot = hip_rotation_deg
	# Sprint/tac/slide stance weights ride a critically damped
	# spring toward the stance target (sprint_weight/tac derived,
	# ADS lerp below partitions stance out at full ADS).
	var ssp := _WPS.spring_critical_v3(_stance_pos, _stance_pos_vel, st[0], STANCE_BLEND, delta)
	_stance_pos = ssp[0]; _stance_pos_vel = ssp[1]
	var ssr := _WPS.spring_critical_v3(_stance_rot, _stance_rot_vel, st[1], STANCE_BLEND, delta)
	_stance_rot = ssr[0]; _stance_rot_vel = ssr[1]
	# ADS overrides stance; swap/melee/guard ride on top of both.
	# Guard/melee/swap are mutually exclusive by construction
	# (starting one cancels the others), so offsets never stack.
	var swap := _swap_offset()
	var melee := _melee_offset()
	var guard := _guard_offset()
	var mantle := _mantle_offset()
	# Corner slice target: lateral stick x inverse-speed x wall
	# proximity, hip only (ads_w kills it, stance slide/dive/
	# mantle/tac excluded — those carries own the gun angle).
	var corner_target := 0.0
	if corner_slice_enabled and ads_w < 0.05 and is_grounded \
			and stance in [StanceState.IDLE_WALK, StanceState.SPRINT, StanceState.CROUCH] \
			and absf(move_input.x) > 0.15:
		var speed_ratio := clampf(body_speed / 5.5, 0.0, 1.0)
		var slice_scale := lerpf(1.0, 0.15, speed_ratio)
		corner_target = -move_input.x * CORNER_SLICE_MAX_DEG \
			* slice_scale * _corner_wall_proximity()
	var sc := _WPS.spring_critical(_corner_slice, _corner_vel, corner_target, 12.0, delta)
	_corner_slice = sc.x; _corner_vel = sc.y
	corner_slice_deg = _corner_slice
	_recoil_age += delta
	var recoil_w := _WPS.recoil_decay(pose_recoil_curve, _recoil_age, pose_recoil_decay_secs)
	position = _stance_pos.lerp(ads_position, ads_w) + _pos_spring + bob_offset \
		+ breath_pos + _recoil_peak_pos * recoil_w \
		+ swap[0] + melee[0] + guard[0] + mantle[0]
	rotation_degrees = _stance_rot.lerp(ads_rotation_deg, ads_w) + _rot_spring \
		+ breath_rot + _recoil_peak_rot * recoil_w \
		+ swap[1] + melee[1] + guard[1] + mantle[1] \
		+ Vector3(0.0, _corner_slice, 0.0)
	# Same-frame camera sync (Patrick 2026-12-19): owner calls this
	# at process_priority 100, after movement/smooth-look wrote the
	# main camera — VM camera (pivot parent) copies that exact
	# transform incl. roll, so gun stays screen-stable while the
	# world tilts; no 1-frame lean mismatch. FOVs stay split by
	# design (world 90/55, VM 56/50 CoD framing), not matched.
	if main_camera and _vm_camera:
		_vm_camera.global_transform = main_camera.global_transform

## Nearest side-wall proximity 0..1 (1 = touching). Rays left/
## right + forward diagonals from the eye in the player world;
## no body/camera (tools) = 0 unless overridden.
func _corner_wall_proximity() -> float:
	if corner_wall_override >= 0.0:
		return clampf(corner_wall_override, 0.0, 1.0)
	if player_body == null or main_camera == null:
		return 0.0
	var space: PhysicsDirectSpaceState3D = \
		player_body.get_world_3d().direct_space_state
	var origin: Vector3 = main_camera.global_position
	var basis := Basis(Vector3.UP, main_camera.global_rotation.y)
	var best := CORNER_WALL_RANGE
	for dir in [basis.x, -basis.x,
			(basis.x - basis.z).normalized(),
			(-basis.x - basis.z).normalized()]:
		var q := PhysicsRayQueryParameters3D.create(
			origin, origin + dir * CORNER_WALL_RANGE)
		q.collision_mask = 1
		if player_body is CollisionObject3D:
			q.exclude = [(player_body as CollisionObject3D).get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			best = minf(best, origin.distance_to(hit["position"]))
	return clampf(1.0 - best / CORNER_WALL_RANGE, 0.0, 1.0)

func add_recoil_impulse(pos_kick: Vector3, rot_kick_deg: Vector3) -> void:
	_pos_vel += pos_kick
	_rot_vel += rot_kick_deg

## Supplied-spec name (add_shot_recoil), corrected: the supplied
## kick was a spring VELOCITY of 0.032/2.2deg against stiffness
## 180 — ~2mm/0.16deg on screen, invisible. Ours is the visible
## Iron Rift impulse, per-weapon scaled, clamped in update.
func add_shot_recoil(scale: float = 1.0) -> void:
	# Recoil Curve decay (per-weapon Curve data): shot captures a
	# peak (~40mm back, ~3deg pitch, visible roll/yaw), curve
	# shapes recovery. Visual only — gameplay recoil separate.
	_recoil_peak_pos = (_recoil_peak_pos + Vector3(
		randf_range(-0.004, 0.004), 0.010, 0.040) * scale).clamp(
		Vector3(-0.02, 0.0, 0.0), Vector3(0.02, 0.03, 0.06))
	_recoil_peak_rot = (_recoil_peak_rot + Vector3(
		3.0, randf_range(-0.6, 0.6), randf_range(-0.9, 0.9)) * scale).clamp(
		Vector3(0.0, -2.0, -3.0), Vector3(5.0, 2.0, 3.0))
	_recoil_age = 0.0

func _sync_viewport_size() -> void:
	if _sub_viewport == null:
		return
	# With a stretch SubViewportContainer parent the container
	# drives the size; setting it manually is an engine error.
	var parent := _sub_viewport.get_parent()
	if parent is SubViewportContainer \
			and (parent as SubViewportContainer).stretch:
		return
	_sub_viewport.size = get_tree().root.get_visible_rect().size
