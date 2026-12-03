## TwistDriver — drives the 4 CODM-style twist bones so they actually rotate.
## The twist bones (LeftUpArmTwist, LeftForeTwist, RightUpArmTwist,
## RightForeTwist) have skin weights but no animation tracks, so without
## this they sit at identity and the arms look stiff.
## Runs as a SkeletonModifier3D, which Godot applies AFTER the animation,
## so it reads the parent arm's animated pose and gives the twist bone half
## of it (the standard cheap twist distribution).
class_name TwistDriver
extends SkeletonModifier3D

const TWIST_BONES := {
	"mixamorig:LeftUpArmTwist": "mixamorig:LeftArm",
	"mixamorig:LeftForeTwist": "mixamorig:LeftForeArm",
	"mixamorig:RightUpArmTwist": "mixamorig:RightArm",
	"mixamorig:RightForeTwist": "mixamorig:RightForeArm",
}

var _pairs: Array = [] # [twist_bone_idx, parent_bone_idx]

func _ready() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		push_warning("[TryHards] TwistDriver: no skeleton found")
		return
	for twist_name in TWIST_BONES:
		var parent_name: String = TWIST_BONES[twist_name]
		var twist_idx: int = skeleton.find_bone(twist_name)
		var parent_idx: int = skeleton.find_bone(parent_name)
		if twist_idx >= 0 and parent_idx >= 0:
			_pairs.append([twist_idx, parent_idx])
		else:
			push_warning("[TryHards] TwistDriver: bone missing: %s / %s" % [twist_name, parent_name])

func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or _pairs.is_empty():
		return
	for pair in _pairs:
		var twist_idx: int = pair[0]
		var parent_idx: int = pair[1]
		# Half of the parent's animated local rotation, applied to the twist bone.
		var parent_rot: Quaternion = skeleton.get_bone_pose_rotation(parent_idx)
		var half: Quaternion = Quaternion(Vector3.ZERO, 0.0).slerp(parent_rot, 0.5)
		skeleton.set_bone_pose_rotation(twist_idx, half)
