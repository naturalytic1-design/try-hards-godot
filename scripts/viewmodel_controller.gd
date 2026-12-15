## CoD-style viewmodel controller (Patrick spec, 2026-12-12).
## Attached to ViewModelPivot inside the SubViewport. Spring sway/inertia
## (Hooke's Law), strafe roll, figure-8 bob, ADS blending, recoil impulse.
## Integration: see docs/COD-VM-INTEGRATION.md — the owner feeds
## look_delta (px), move_input (Vector2), aiming, grounded each frame,
## and calls add_recoil_impulse() on every shot.
class_name ViewmodelController
extends Node3D

enum StanceState { IDLE_WALK, SPRINT, TAC_SPRINT, CROUCH, PRONE, SLIDE }
var stance: StanceState = StanceState.IDLE_WALK
var _stance_pos := Vector3.ZERO
var _stance_rot := Vector3.ZERO
const STANCE_BLEND := 10.0
func set_stance(s: StanceState) -> void:
	stance = s
func _stance_target() -> Array:
	match stance:
		StanceState.SPRINT: return [Vector3(0.09,-0.20,-0.26), Vector3(-12,28,-15)]
		StanceState.TAC_SPRINT: return [Vector3(0.04,-0.11,-0.22), Vector3(38,22,24)]
		StanceState.SLIDE: return [Vector3(0.11,-0.18,-0.25), Vector3(6,14,-22)]
		StanceState.CROUCH, StanceState.PRONE:
			return [hip_position + Vector3(-0.015,0.01,0.01), hip_rotation_deg + Vector3(0,2,-4)]
		_: return [hip_position, hip_rotation_deg]

@export_group("References")
@export var main_camera: Camera3D
@export var player_body: CharacterBody3D

@export_group("CoD Framing (Hip Fire)")
## X right, Y down(-), Z forward(-)/closer(+). Patrick: pushed back into
## camera a little vs spec -0.22 -> -0.18, bigger FPV read.
@export var hip_position := Vector3(0.09, -0.12, -0.10) # Patrick: bigger/closer again
@export var hip_rotation_deg := Vector3(2.5, 5.5, -3.0)

@export_group("ADS")
## Tuned so the AK74U iron sight lands dead centre (measured, see
## out/codvm/ captures); spec base was (0,-0.085,-0.16).
@export var ads_position := Vector3(0.03, -0.16, -0.10)
@export var ads_rotation_deg := Vector3.ZERO
@export var ads_speed := 10.0 # external advice: smoother raise
@export var ads_viewmodel_fov := 45.0
@export var hip_viewmodel_fov := 56.0 # Warzone natural perspective
@export var hip_world_fov := 90.0
@export var ads_world_fov := 55.0

@export_group("Spring Physics")
@export var sway_pos_amount := 0.0015
@export var sway_rot_amount := 0.32
@export var strafe_roll_deg := 3.0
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
const SWAP_BACK_POS := Vector3(0.42, 0.27, -0.10) # up/right over shoulder, stays in front
const SWAP_BACK_ROT := Vector3(78.0, -24.0, -30.0) # muzzle up/back over shoulder
var _swap_t := -1.0 # <0 idle, else 0..1
var _swap_duration := 0.58
var _swap_mid_fired := false

func start_swap(duration: float) -> void:
	_swap_duration = clampf(duration, 0.5, 0.65)
	_swap_t = 0.0
	_swap_mid_fired = false
	ads_weight = 0.0 # ADS cancelled on swap

func cancel_swap() -> void:
	_swap_t = -1.0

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
	pos.y += sin(w * PI) * 0.04
	pos.x += sin(w * PI) * 0.04
	return [pos, SWAP_BACK_ROT * wr]

var ads_weight := 0.0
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
	var target_ads := 1.0 if is_aiming else 0.0
	ads_weight = lerpf(ads_weight, target_ads, clampf(delta * ads_speed, 0.0, 1.0))
	# Smoothstep ADS curve: gentle raise, settle into centre (no snap).
	var ads_w := ads_weight * ads_weight * (3.0 - 2.0 * ads_weight)
	var hip_factor := lerpf(1.0, 0.15, ads_w)
	if _vm_camera:
		_vm_camera.fov = lerpf(hip_viewmodel_fov, ads_viewmodel_fov, ads_w)
	if main_camera:
		# Single final FOV write: hip/ADS lerp + movement kick
		# (kick fades out as ADS zooms in).
		main_camera.fov = lerpf(hip_world_fov, ads_world_fov, ads_w) \
			+ fov_kick * (1.0 - ads_w)
	var target_pos := Vector3(
		-look_delta.x * sway_pos_amount,
		look_delta.y * sway_pos_amount,
		-move_input.y * 0.012) * hip_factor
	var target_rot := Vector3(
		-look_delta.y * sway_rot_amount,
		-look_delta.x * sway_rot_amount,
		(-move_input.x * strafe_roll_deg) + (-look_delta.x * sway_rot_amount * 0.8)) * hip_factor
	var pos_force := (target_pos - _pos_spring) * spring_stiffness
	_pos_vel = (_pos_vel + pos_force * delta) * clampf(1.0 - spring_damping * delta, 0.0, 1.0)
	_pos_spring += _pos_vel * delta
	var rot_force := (target_rot - _rot_spring) * spring_stiffness
	_rot_vel = (_rot_vel + rot_force * delta) * clampf(1.0 - spring_damping * delta, 0.0, 1.0)
	_rot_spring += _rot_vel * delta
	var bob_offset := Vector3.ZERO
	if is_grounded and move_input.length_squared() > 0.05:
		_bob_timer += delta * bob_frequency * move_input.length()
		bob_offset.x = cos(_bob_timer * 0.5) * bob_amplitude.x * hip_factor
		bob_offset.y = -absf(sin(_bob_timer)) * bob_amplitude.y * hip_factor
	else:
		_bob_timer = 0.0
	var st := _stance_target()
	var k := clampf(delta * STANCE_BLEND, 0.0, 1.0)
	if _stance_pos == Vector3.ZERO and _stance_rot == Vector3.ZERO:
		_stance_pos = hip_position; _stance_rot = hip_rotation_deg
	_stance_pos = _stance_pos.lerp(st[0], k)
	_stance_rot = _stance_rot.lerp(st[1], k)
	# ADS overrides stance; swap swing rides on top of both.
	var swap := _swap_offset()
	position = _stance_pos.lerp(ads_position, ads_w) + _pos_spring + bob_offset + swap[0]
	rotation_degrees = _stance_rot.lerp(ads_rotation_deg, ads_w) + _rot_spring + swap[1]

func add_recoil_impulse(pos_kick: Vector3, rot_kick_deg: Vector3) -> void:
	_pos_vel += pos_kick
	_rot_vel += rot_kick_deg

func _sync_viewport_size() -> void:
	if _sub_viewport:
		_sub_viewport.size = get_tree().root.get_visible_rect().size
