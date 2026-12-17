## FootIKDriver — ground-planting layer (Patrick 2026-12-17 anim-stack
## tune: CODM/Blood Strike do not author a clip per slope; the base
## locomotion clip plays and a foot-IK layer plants the feet).
##
## Method, same SkeletonModifier3D pattern as HandIKDriver: after the
## AnimationTree + additive layer write the pose, raycast down from
## each animated foot, CCD-solve thigh+calf so the ankle lands at
## ground + ankle height, then tilt the foot bone toward the ground
## normal (capped). Weight is state-driven by CharacterAnimation:
## full at idle/crouch, partial at sprint (flight phase must not be
## dragged down), zero for slide/prone/dive/mantle/ladder/death/air.
## A swing foot (animated well above its ground target) is mostly
## released so the gait arc survives; a stance foot plants.
## The pelvis is NOT moved: on a side slope the uphill knee bends
## and the downhill leg extends, which is the readable plant; moving
## the pelvis would fight the clip's root and the hand IK grip.
class_name FootIKDriver
extends SkeletonModifier3D

const MAX_CORRECTION := 0.28 # m, ankle target clamp vs animated foot
const RAY_UP := 0.55
const RAY_DOWN := 0.50
const MAX_TILT_RAD := 0.61 # 35 deg foot-to-normal cap
const CCD_ITERS := 10

var _chains: Array = [] # [{joints:[thigh,calf], foot:int, ankle_h:float}]
var _weight := 0.0
var _weight_target := 0.0
var _exclude: Array[RID] = []
var _last_correction := Vector2.ZERO # applied ankle delta Y (l, r), metres
var _quality := 2
var _speed := 0.0

func set_quality(quality: int) -> void:
	_quality = clampi(quality, 0, 2)

## State weight from CharacterAnimation's policy (0..1 target; the
## actual weight springs toward it in tick() so state flips blend).
func set_weight_target(w: float, speed: float = 0.0) -> void:
	_weight_target = clampf(w, 0.0, 1.0)
	_speed = speed

func weight() -> float:
	return _weight

func last_correction() -> Vector2:
	return _last_correction

func tick(delta: float) -> void:
	# Exponential approach: frame-rate independent, no velocity pop
	# at either end (the linear move_toward this replaces stepped
	# foot-plant velocity instantly on every state flip).
	var alpha := 1.0 - exp(-10.0 * maxf(delta, 0.0))
	_weight = lerpf(_weight, _weight_target, alpha)
	if absf(_weight - _weight_target) < 0.001:
		_weight = _weight_target

func _ready() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		push_warning("[TryHards] FootIKDriver: no skeleton found")
		return
	for side in ["l", "r"]:
		var thigh := skeleton.find_bone("thigh_" + side)
		var calf := skeleton.find_bone("calf_" + side)
		var foot := skeleton.find_bone("foot_" + side)
		if thigh < 0 or calf < 0 or foot < 0:
			# Cinevva/Mixamo names.
			thigh = skeleton.find_bone("mixamorig_LeftUpLeg" if side == "l" else "mixamorig_RightUpLeg")
			calf = skeleton.find_bone("mixamorig_LeftLeg" if side == "l" else "mixamorig_RightLeg")
			foot = skeleton.find_bone("mixamorig_LeftFoot" if side == "l" else "mixamorig_RightFoot")
		if thigh < 0 or calf < 0 or foot < 0:
			push_warning("[TryHards] FootIKDriver: leg chain missing (%s) — foot IK off" % side)
			_chains.clear()
			return
		var ankle_h := clampf(skeleton.get_bone_global_rest(foot).origin.y, 0.04, 0.16)
		_chains.append({"joints": [thigh, calf], "foot": foot, "ankle_h": ankle_h})
	_collect_excludes()

## Never raycast into our own body/hitboxes: collect collision RIDs
## from the nearest CollisionObject3D ancestor and its subtree.
func _collect_excludes() -> void:
	_exclude.clear()
	var node: Node = get_parent()
	while node != null and not (node is CollisionObject3D):
		node = node.get_parent()
	if node == null:
		return
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CollisionObject3D:
			_exclude.append((n as CollisionObject3D).get_rid())
		for child in n.get_children():
			stack.append(child)

func _process_modification() -> void:
	_last_correction = Vector2.ZERO
	if _quality == 0 or _weight < 0.01 or _chains.is_empty():
		return
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var skel_xform := skeleton.global_transform
	var inv := skel_xform.affine_inverse()
	for i in _chains.size():
		var chain: Dictionary = _chains[i]
		var foot_idx: int = chain["foot"]
		var foot_local: Vector3 = skeleton.get_bone_global_pose(foot_idx).origin
		var foot_world: Vector3 = skel_xform * foot_local
		var query := PhysicsRayQueryParameters3D.create(
			foot_world + Vector3.UP * RAY_UP,
			foot_world - Vector3.UP * RAY_DOWN)
		query.exclude = _exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var ground_y: float = (hit["position"] as Vector3).y
		var normal: Vector3 = hit["normal"]
		var target_world := Vector3(foot_world.x, ground_y + float(chain["ankle_h"]), foot_world.z)
		var delta_y: float = clampf(target_world.y - foot_world.y, -MAX_CORRECTION, MAX_CORRECTION)
		target_world.y = foot_world.y + delta_y
		# Swing release: animated foot well above ground = mid-gait
		# arc; only a whisper of IK so the arc is not flattened.
		var w := _weight
		if delta_y < -0.06 and _speed > 1.5:
			w *= 0.15 # swing arc while moving; idle downhill still plants
		if w < 0.01:
			continue
		if absf(delta_y) > 0.025: # deadband: flat-ground gait untouched
			_solve(skeleton, chain["joints"], foot_idx, inv * target_world, w)
			if i == 0:
				_last_correction.x = delta_y * w
			else:
				_last_correction.y = delta_y * w
		_tilt_foot(skeleton, foot_idx, normal, skel_xform, w)

func _solve(skeleton: Skeleton3D, joints: Array, foot_idx: int,
		target: Vector3, weight: float) -> void:
	var hip: Vector3 = skeleton.get_bone_global_pose(joints[0]).origin
	var upper_len: float = hip.distance_to(skeleton.get_bone_global_pose(joints[1]).origin)
	var lower_len: float = skeleton.get_bone_global_pose(joints[1]).origin.distance_to(
		skeleton.get_bone_global_pose(foot_idx).origin)
	var reach: float = (upper_len + lower_len) * 0.98
	var to_target: Vector3 = target - hip
	if to_target.length() > reach and to_target.length() > 0.0001:
		target = hip + to_target.normalized() * reach
	var pre: Array[Quaternion] = []
	for joint in joints:
		pre.append(skeleton.get_bone_pose_rotation(joint))
	# CCD calf-first then thigh (knee keeps the clip bend plane).
	for _iter in range(CCD_ITERS if _quality >= 2 else 4):
		for joint in [joints[1], joints[0]]:
			var joint_pos: Vector3 = skeleton.get_bone_global_pose(joint).origin
			var end_pos: Vector3 = skeleton.get_bone_global_pose(foot_idx).origin
			var a: Vector3 = end_pos - joint_pos
			var b: Vector3 = target - joint_pos
			if a.length() < 0.0001 or b.length() < 0.0001:
				continue
			var axis: Vector3 = a.cross(b)
			if axis.length() < 0.00001:
				continue
			var angle: float = minf(
				acos(clampf(a.normalized().dot(b.normalized()), -1.0, 1.0)), 0.5)
			var delta_basis := Basis(axis.normalized(), angle)
			var global_basis: Basis = skeleton.get_bone_global_pose(joint).basis.orthonormalized()
			var parent: int = skeleton.get_bone_parent(joint)
			var parent_global := Basis.IDENTITY
			if parent >= 0:
				parent_global = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
			var local_basis: Basis = parent_global.inverse() * (delta_basis * global_basis)
			skeleton.set_bone_pose_rotation(joint, local_basis.get_rotation_quaternion().normalized())
		if skeleton.get_bone_global_pose(foot_idx).origin.distance_to(target) < 0.002:
			break
	if weight < 0.999:
		for i in joints.size():
			var post: Quaternion = skeleton.get_bone_pose_rotation(joints[i])
			skeleton.set_bone_pose_rotation(joints[i], pre[i].slerp(post, weight).normalized())

## Align the foot sole toward the ground normal (slope read), capped
## and weighted; flat ground is a no-op.
func _tilt_foot(skeleton: Skeleton3D, foot_idx: int, normal: Vector3,
		skel_xform: Transform3D, weight: float) -> void:
	if normal.y > 0.995:
		return
	var local_normal: Vector3 = (skel_xform.basis.inverse() * normal).normalized()
	var axis: Vector3 = Vector3.UP.cross(local_normal)
	if axis.length() < 0.0001:
		return
	var angle: float = minf(acos(clampf(Vector3.UP.dot(local_normal), -1.0, 1.0)),
		MAX_TILT_RAD) * weight
	var dq := Quaternion(axis.normalized(), angle)
	var q: Quaternion = skeleton.get_bone_pose_rotation(foot_idx)
	skeleton.set_bone_pose_rotation(foot_idx, (dq * q).normalized())
