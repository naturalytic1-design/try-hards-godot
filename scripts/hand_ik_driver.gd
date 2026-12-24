## HandIKDriver — ENGINE-SPEC §3 Layer C hands IK (Step 2).
##
## Left hand snaps to the gun's Foregrip marker, right hand to Grip,
## on the third-person body (bots / remotes / own shadow body). The
## viewmodel has its own authored SMG hands and is untouched.
##
## Method: cyclic coordinate descent (CCD) on the two-bone arm
## chains (upperarm + lowerarm -> hand), in skeleton-local space,
## starting from the animated pose each frame — so the elbow keeps
## roughly the clip's bend plane and the IK only closes the last
## gap between hand and marker. The result is slerped in by the
## per-hand weight; weights blend over BlendEngine.IK_BLEND_SECS
## (0.1 s) when allowed-ness flips. Left-hand IK is disabled during
## reload and inspect (the clip drives that hand, §3); both hands
## are disabled while sliding/prone/diving/mantling/dead/drawing
## (CharacterAnimation owns that policy and calls set_allowed()).
##
## Perf quality (FeelAdaptiveQuality IK_BY_LOD, driven by
## WorldModel's distance tier): 2 full CCD, 1 reduced iterations,
## 0 off — far bodies keep the authored clip pose instead of
## solving 2 hands x 12 CCD iterations x 3 joints every pose tick.
## Default full, so close/owner behaviour is unchanged.
##
## A SkeletonModifier3D like TwistDriver/AdditiveDriver: the engine
## applies it after the AnimationTree writes the pose. Headless
## tests call _process_modification() by hand (the established
## harness protocol — modifiers do not auto-run there).
class_name HandIKDriver
extends SkeletonModifier3D

var _grip_offset := Vector3.ZERO # in hand_r bone space
var _foregrip_offset := Vector3(0.0, -0.03, 0.22)
var _hand_r_idx := -1
var _chain_l: Array[int] = [] # [upperarm, lowerarm, hand]
var _chain_r: Array[int] = []
var _weight_l := 0.0
var _weight_r := 0.0
var _allowed_l := false
var _allowed_r := false
var _scale_l := 1.0 # weight ceiling per hand (slide skid fade)
var _scale_r := 1.0
# Skeleton-space target overrides (pistol ADS arm extension, swap
# left-hand ready position). Anchored in skeleton space, NOT hand
# space: a hand-space forward offset would chase its own hand.
var _override_l_on := false
var _override_r_on := false
var _override_l := Vector3.ZERO
var _override_r := Vector3.ZERO
var _quality := 2 # 0 off / 1 reduced / 2 full (see header)
# Left-target rate limit (grip audit 2026-12-24 defect 3/4):
# transient/action clips jump handR (and with it the foregrip
# target) 0.11-0.35 m in one frame at fade boundaries; with IK
# weight 1 the support hand teleported with it. The solved
# target now glides at most TARGET_MAX_SPEED toward the desired
# target — steady gait target motion is well under the cap, so
# contact is unchanged; only single-frame jumps are spread
# over a few frames. On re-enable the glide starts from the
# hand's current position, so the weight ramp cannot snap it.
const TARGET_MAX_SPEED := 4.0 # m/s = 0.067 m/frame at 60 Hz
var _smooth_l := Vector3.ZERO
var _smooth_l_init := false
var _tick_dt := 1.0 / 60.0
## Perf probes: hand solves run + CCD iterations spent.
static var perf_ik_solves := 0
static var perf_ik_iterations := 0
const REDUCED_ITERS := 4

## Set IK quality (WorldModel LOD tier x graphics level).
func set_quality(quality: int) -> void:
	_quality = clampi(quality, 0, 2)

func quality() -> int:
	return _quality

func _ready() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		push_warning("[TryHards] HandIKDriver: no skeleton found")
		return
	_chain_l = _find_chain(skeleton, ["upperarm_l", "lowerarm_l", "hand_l"],
		["mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand"])
	_chain_r = _find_chain(skeleton, ["upperarm_r", "lowerarm_r", "hand_r"],
		["mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand"])
	# Marker origin is the dedicated weapon bone when present
	# (hand_r_wep, identity child of hand_r); IK chains still solve
	# to the wrist/hand bones, fingers untouched.
	_hand_r_idx = skeleton.find_bone("hand_r_wep")
	if _hand_r_idx < 0:
		_hand_r_idx = skeleton.find_bone("hand_r")
	if _hand_r_idx < 0:
		_hand_r_idx = skeleton.find_bone("mixamorig_RightHand")
	# CCD chains include the clavicle for reach (shoulder shrug closes
	# the last centimetres to the foregrip).
	for pair in [[_chain_l, "clavicle_l", "mixamorig_LeftShoulder"],
			[_chain_r, "clavicle_r", "mixamorig_RightShoulder"]]:
		var chain: Array = pair[0]
		if chain.is_empty():
			continue
		var clav: int = skeleton.find_bone(pair[1])
		if clav < 0:
			clav = skeleton.find_bone(pair[2])
		if clav >= 0:
			chain.insert(0, clav)
	if _chain_l.is_empty() or _chain_r.is_empty():
		push_warning("[TryHards] HandIKDriver: arm chain bones missing — hand IK disabled")

func _find_chain(skeleton: Skeleton3D, ual: Array, cinevva: Array) -> Array[int]:
	for names in [ual, cinevva]:
		var chain: Array[int] = []
		var ok := true
		for bone_name in names:
			var idx: int = skeleton.find_bone(bone_name)
			if idx < 0:
				ok = false
				break
			chain.append(idx)
		if ok:
			return chain
	return []

## Marker offsets in hand_r bone space (the Grip/Foregrip Marker3D
## nodes on the rifle prop carry the same offsets for the §4 marker
## contract). Targets are computed ANALYTICALLY from the current
## hand_r bone pose, never from the marker nodes' global transforms:
## BoneAttachment3D transforms update after the skeleton modifiers
## run, so node globals lag the pose by a frame (measured 0.5 m
## stale in the headless harness) and the right hand would chase
## its own lagged grip in a feedback loop.
func set_targets(grip_offset: Vector3, foregrip_offset: Vector3) -> void:
	_grip_offset = grip_offset
	_foregrip_offset = foregrip_offset

func _marker_local(skeleton: Skeleton3D, offset: Vector3) -> Vector3:
	if _hand_r_idx < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_pose(_hand_r_idx) * offset

func set_override(left_on: bool, left_pos: Vector3,
		right_on: bool, right_pos: Vector3) -> void:
	_override_l_on = left_on
	_override_l = left_pos
	_override_r_on = right_on
	_override_r = right_pos

func set_allowed(left: bool, right: bool) -> void:
	_allowed_l = left
	_allowed_r = right

## Weight ceiling per hand: the slide support-hand skid fades
## its IK weight with the skid curve instead of popping off.
func set_weight_scale(left: float, right: float) -> void:
	_scale_l = clampf(left, 0.0, 1.0)
	_scale_r = clampf(right, 0.0, 1.0)

## Advance the 0.1 s weight blends. Called every frame by
## CharacterAnimation's drive core (deterministic, testable — the
## AdditiveDriver.tick pattern).
func tick(delta: float) -> void:
	_tick_dt = maxf(delta, 0.0001)
	# Exponential ease (anim-stack tune): same ~0.1 s arrival as the
	# old linear ramp, but hand-plant velocity ramps in/out instead
	# of stepping on reload/swap re-enable.
	var alpha := 1.0 - exp(-delta / (BlendEngine.IK_BLEND_SECS * 0.32))
	var target_l := _scale_l if _allowed_l else 0.0
	var target_r := _scale_r if _allowed_r else 0.0
	_weight_l = lerpf(_weight_l, target_l, alpha)
	_weight_r = lerpf(_weight_r, target_r, alpha)
	if absf(_weight_l - target_l) < 0.02:
		_weight_l = target_l
	if absf(_weight_r - target_r) < 0.02:
		_weight_r = target_r

func weight_left() -> float:
	return _weight_l

func weight_right() -> float:
	return _weight_r

## Hand-to-marker distances in metres (world space), Vector2(right,
## left). -1 when a marker/chain is missing. The §10 measurement.
func hand_marker_distances() -> Vector2:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or _chain_l.is_empty() or _chain_r.is_empty():
		return Vector2(-1.0, -1.0)
	var hand_r: Vector3 = skeleton.get_bone_global_pose(_chain_r[_chain_r.size() - 1]).origin
	var hand_l: Vector3 = skeleton.get_bone_global_pose(_chain_l[_chain_l.size() - 1]).origin
	return Vector2(hand_r.distance_to(_marker_local(skeleton, _grip_offset)),
		hand_l.distance_to(_marker_local(skeleton, _foregrip_offset)))

## Palm-centre to gun-surface distances in metres, Vector2(right
## grip, left foregrip contact). The wrist bone sits ~0.06 m behind
## the palm centre along hand-local +Y (finger direction; finger
## bases at y~0.12, audit tools/tps_hold_audit.gd), so wrist-to-
## marker distance alone overstates the float: this is the contact
## number. foregrip_contact_offset is the measured palm contact in
## hand_r space (TpsWeaponHold fore_contact_pos, grip-corrected by
## the caller the same way as the IK target). -1 when missing.
func palm_contact_distances(foregrip_contact_offset: Vector3) -> Vector2:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or _chain_l.is_empty() or _chain_r.is_empty():
		return Vector2(-1.0, -1.0)
	var palm_r := _palm_point(skeleton, _chain_r[_chain_r.size() - 1])
	var palm_l := _palm_point(skeleton, _chain_l[_chain_l.size() - 1])
	return Vector2(palm_r.distance_to(_marker_local(skeleton, _grip_offset)),
		palm_l.distance_to(_marker_local(skeleton, foregrip_contact_offset)))

func _palm_point(skeleton: Skeleton3D, hand_idx: int) -> Vector3:
	var pose := skeleton.get_bone_global_pose(hand_idx)
	return pose.origin + pose.basis.orthonormalized().y * 0.06

func _process_modification() -> void:
	if _quality == 0:
		return # far tier: authored pose carries the hands
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if _weight_r > 0.001 and not _chain_r.is_empty():
		_solve(skeleton, _chain_r,
			_override_r if _override_r_on else _marker_local(skeleton, _grip_offset),
			_weight_r)
	if _weight_l > 0.001 and not _chain_l.is_empty():
		var desired_l := _override_l if _override_l_on \
			else _marker_local(skeleton, _foregrip_offset)
		if not _smooth_l_init:
			_smooth_l = skeleton.get_bone_global_pose(
				_chain_l[_chain_l.size() - 1]).origin
			_smooth_l_init = true
		_smooth_l = _smooth_l.move_toward(desired_l,
			TARGET_MAX_SPEED * _tick_dt)
		_solve(skeleton, _chain_l, _smooth_l, _weight_l)
	elif _weight_l <= 0.001:
		_smooth_l_init = false # next enable glides from the hand

func _solve(skeleton: Skeleton3D, chain: Array[int], target: Vector3, weight: float) -> void:
	# Target already in skeleton-local space (bone global poses).
	# Clamp the target inside the arm's reach (98% of full extension)
	# so CCD never hyperextends/flips the elbow chasing a far marker.
	var hand_idx: int = chain[chain.size() - 1]
	var shoulder: Vector3 = skeleton.get_bone_global_pose(chain[chain.size() - 3]).origin
	var upper_len: float = shoulder.distance_to(skeleton.get_bone_global_pose(chain[chain.size() - 2]).origin)
	var lower_len: float = skeleton.get_bone_global_pose(chain[chain.size() - 2]).origin.distance_to(
		skeleton.get_bone_global_pose(hand_idx).origin)
	var reach: float = (upper_len + lower_len) * 0.98
	var to_target: Vector3 = target - shoulder
	if to_target.length() > reach and to_target.length() > 0.0001:
		target = shoulder + to_target.normalized() * reach
	# Capture pre-IK local rotations for the weight slerp.
	var joints: Array[int] = []
	for i in range(chain.size() - 1):
		joints.append(chain[i])
	var pre: Array[Quaternion] = []
	for joint in joints:
		pre.append(skeleton.get_bone_pose_rotation(joint))
	# CCD: elbow first, then shoulder, repeat. Each step rotates the
	# joint in skeleton space so the hand swings toward the target.
	var ccd_order: Array[int] = joints.duplicate()
	ccd_order.reverse() # elbow first, clavicle last
	perf_ik_solves += 1
	var iters := BlendEngine.IK_CCD_ITERS if _quality >= 2 else REDUCED_ITERS
	for _iter in range(iters):
		perf_ik_iterations += 1
		for joint in ccd_order:
			var joint_pos: Vector3 = skeleton.get_bone_global_pose(joint).origin
			var end_pos: Vector3 = skeleton.get_bone_global_pose(hand_idx).origin
			var a: Vector3 = end_pos - joint_pos
			var b: Vector3 = target - joint_pos
			if a.length() < 0.0001 or b.length() < 0.0001:
				continue
			var axis: Vector3 = a.cross(b)
			if axis.length() < 0.00001:
				continue
			axis = axis.normalized()
			var angle: float = acos(clampf(a.normalized().dot(b.normalized()), -1.0, 1.0))
			angle = minf(angle, 0.6) # per-step cap: no single-step flip
			var delta_basis := Basis(axis, angle)
			var global_basis: Basis = skeleton.get_bone_global_pose(joint).basis.orthonormalized()
			var new_global: Basis = delta_basis * global_basis
			var parent: int = skeleton.get_bone_parent(joint)
			var parent_global := Basis.IDENTITY
			if parent >= 0:
				parent_global = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
			var local_basis: Basis = parent_global.inverse() * new_global
			skeleton.set_bone_pose_rotation(joint, local_basis.get_rotation_quaternion().normalized())
		if skeleton.get_bone_global_pose(hand_idx).origin.distance_to(target) < 0.002:
			break
	_apply_elbow_pole(skeleton, chain)
	# Blend in by weight (0.1 s re-enable ramp lives in tick()).
	if weight < 0.999:
		for i in range(joints.size()):
			var post: Quaternion = skeleton.get_bone_pose_rotation(joints[i])
			skeleton.set_bone_pose_rotation(joints[i], pre[i].slerp(post, weight).normalized())

## Elbow pole: orbit the elbow around the shoulder->hand axis
## toward down/out/back (skeleton space, character faces +Z, left
## is +X) so CCD never leaves an elbow pointing up/forward (the
## chicken-wing read). Rotating the upperarm about that axis keeps
## the hand exactly on target. Capped at 0.6 rad per solve; the
## clip bend plane is mostly kept, only a wrong-side elbow moves.
func _apply_elbow_pole(skeleton: Skeleton3D, chain: Array[int]) -> void:
	var hand_idx: int = chain[chain.size() - 1]
	var elbow_idx: int = chain[chain.size() - 2]
	var shoulder_idx: int = chain[chain.size() - 3]
	var shoulder: Vector3 = skeleton.get_bone_global_pose(shoulder_idx).origin
	var elbow: Vector3 = skeleton.get_bone_global_pose(elbow_idx).origin
	var hand: Vector3 = skeleton.get_bone_global_pose(hand_idx).origin
	var axis: Vector3 = hand - shoulder
	if axis.length() < 0.05:
		return
	axis = axis.normalized()
	var side := 1.0 if skeleton.get_bone_name(hand_idx).ends_with("_l") \
		or "Left" in skeleton.get_bone_name(hand_idx) else -1.0
	var pole := Vector3(0.45 * side, -1.0, -0.35)
	var elbow_off: Vector3 = (elbow - shoulder) - axis * (elbow - shoulder).dot(axis)
	var pole_off: Vector3 = pole - axis * pole.dot(axis)
	if elbow_off.length() < 0.01 or pole_off.length() < 0.01:
		return # arm near-straight: no elbow plane to correct
	var angle := elbow_off.normalized().signed_angle_to(pole_off.normalized(), axis)
	angle = clampf(angle, -0.6, 0.6)
	if absf(angle) < 0.02:
		return
	var delta_basis := Basis(axis, angle)
	var global_basis: Basis = skeleton.get_bone_global_pose(shoulder_idx).basis.orthonormalized()
	var parent: int = skeleton.get_bone_parent(shoulder_idx)
	var parent_global := Basis.IDENTITY
	if parent >= 0:
		parent_global = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var local_basis: Basis = parent_global.inverse() * (delta_basis * global_basis)
	skeleton.set_bone_pose_rotation(shoulder_idx,
		local_basis.get_rotation_quaternion().normalized())

## Elbow flexion angles (rad, PI = straight) Vector2(right, left)
## and wrist bend vs forearm (rad). Joint-limit validation reads:
## elbow must stay in [0.15, 2.95] (no hyperextension/flip), wrist
## bend under ~1.2 rad in carry states.
func joint_angles() -> Dictionary:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or _chain_l.is_empty() or _chain_r.is_empty():
		return {}
	var out := {}
	for pair in [["r", _chain_r], ["l", _chain_l]]:
		var chain: Array = pair[1]
		var shoulder: Vector3 = skeleton.get_bone_global_pose(chain[chain.size() - 3]).origin
		var elbow: Vector3 = skeleton.get_bone_global_pose(chain[chain.size() - 2]).origin
		var hand: Vector3 = skeleton.get_bone_global_pose(chain[chain.size() - 1]).origin
		out["elbow_" + pair[0]] = (shoulder - elbow).angle_to(hand - elbow)
		# Wrist bend: forearm direction vs finger direction (hand +Y).
		var finger_dir: Vector3 = skeleton.get_bone_global_pose(
			chain[chain.size() - 1]).basis.orthonormalized().y
		out["wrist_" + pair[0]] = (hand - elbow).normalized().angle_to(finger_dir)
		# Elbow pole side: signed height of elbow vs shoulder-hand line.
		var axis: Vector3 = (hand - shoulder).normalized()
		var off: Vector3 = (elbow - shoulder) - axis * (elbow - shoulder).dot(axis)
		out["elbow_off_" + pair[0]] = off
	return out
