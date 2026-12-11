## Hitboxes — ENGINE-SPEC §6 hit detection: head / chest / abdomen /
## upper+lower limb capsules on the dedicated hitbox layer, following
## the animated UAL bones, scaled to stance. One set per character
## (local player, every bot, every remote player), built by
## WorldModel from the character's skeleton.
##
## Each capsule rides its bone: centre = bone origin + bone-Y *
## offset (UAL bone Y runs along the limb toward the child joint),
## orientation = bone basis (capsule axis is Y). Transforms refresh
## in _process after the AnimationTree (priority 90; the tree and
## CharacterAnimation's late drivers run before it) and on demand via
## update_now() for tests and shot resolution.
##
## Stance shrink is two-fold and both are measured in tests: the
## animated pose itself lowers/compresses the set (crouch pelvis
## ~0.5 m, prone lying), and set_stance() scales capsule radius/
## length (crouch 0.92, slide 0.88, prone 0.82) so a tucked body is
## a smaller target than the same pose standing.
class_name Hitboxes
extends Node3D

## bone -> [zone, radius, capsule height, offset along bone Y]
## Heights include the caps; lengths match the UAL joint spacing
## (upperarm 0.274, lowerarm 0.273, thigh 0.400, calf 0.429,
## spine steps 0.124-0.141, neck->head 0.083 + skull).
const DEFS := {
	"Head": ["head", 0.135, 0.34, 0.10],
	"spine_03": ["chest", 0.21, 0.36, 0.07],
	"spine_01": ["abdomen", 0.19, 0.34, 0.07],
	"upperarm_l": ["limb", 0.075, 0.30, 0.13],
	"upperarm_r": ["limb", 0.075, 0.30, 0.13],
	"lowerarm_l": ["limb", 0.065, 0.34, 0.15],
	"lowerarm_r": ["limb", 0.065, 0.34, 0.15],
	"thigh_l": ["limb", 0.11, 0.44, 0.20],
	"thigh_r": ["limb", 0.11, 0.44, 0.20],
	"calf_l": ["limb", 0.085, 0.47, 0.21],
	"calf_r": ["limb", 0.085, 0.47, 0.21],
}
## Cinevva fallback bone names (retiring rig; same zones).
const FALLBACK_BONES := {
	"Head": "mixamorig_Head", "spine_03": "mixamorig_Spine2",
	"spine_01": "mixamorig_Spine",
	"upperarm_l": "mixamorig_LeftArm", "upperarm_r": "mixamorig_RightArm",
	"lowerarm_l": "mixamorig_LeftForeArm", "lowerarm_r": "mixamorig_RightForeArm",
	"thigh_l": "mixamorig_LeftUpLeg", "thigh_r": "mixamorig_RightUpLeg",
	"calf_l": "mixamorig_LeftLeg", "calf_r": "mixamorig_RightLeg",
}
const STANCE_SCALE := {
	PlayerSnapshot.Stance.STAND: 1.0,
	PlayerSnapshot.Stance.CROUCH: 0.92,
	PlayerSnapshot.Stance.SLIDE: 0.88,
	PlayerSnapshot.Stance.PRONE: 0.82,
}

var _skeleton: Skeleton3D = null
var _boxes: Array[Hitbox] = []
var _bone_idx: Array[int] = []
var _offsets: Array[float] = []
var _shapes: Array[CapsuleShape3D] = []
var _base_radius: Array[float] = []
var _base_height: Array[float] = []
var _stance: int = PlayerSnapshot.Stance.STAND
var _active := true

func _ready() -> void:
	# After the AnimationTree + CharacterAnimation's late modifier
	# pump (priority 100): hitboxes sit on the final posed bones,
	# pitch aim-offset included.
	process_priority = 110

## Build the set from a skeleton. Bones that do not resolve are
## skipped loudly (a missing head hitbox must never be silent).
func setup(skeleton: Skeleton3D, owner_body: Node, damage_target: Node) -> void:
	_skeleton = skeleton
	if skeleton == null:
		push_error("[TryHards] Hitboxes: no skeleton — no hitboxes")
		return
	for bone_name in DEFS:
		var idx := skeleton.find_bone(bone_name)
		if idx < 0 and FALLBACK_BONES.has(bone_name):
			idx = skeleton.find_bone(FALLBACK_BONES[bone_name])
		if idx < 0:
			push_warning("[TryHards] Hitboxes: bone %s not found — zone skipped" % bone_name)
			continue
		var def: Array = DEFS[bone_name]
		var box := Hitbox.new()
		box.setup(String(def[0]), bone_name, owner_body, damage_target)
		var shape_node := CollisionShape3D.new()
		shape_node.name = "Shape"
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(def[1])
		capsule.height = float(def[2])
		shape_node.shape = capsule
		box.add_child(shape_node)
		add_child(box)
		_boxes.append(box)
		_bone_idx.append(idx)
		_offsets.append(float(def[3]))
		_shapes.append(capsule)
		_base_radius.append(float(def[1]))
		_base_height.append(float(def[2]))
	update_now()

func _process(_delta: float) -> void:
	update_now()

## Snap every capsule onto its bone's current global pose.
func update_now() -> void:
	if _skeleton == null or not is_inside_tree():
		return
	var skel_global := _skeleton.global_transform
	for i in _boxes.size():
		var pose := skel_global * _skeleton.get_bone_global_pose(_bone_idx[i])
		pose.origin += pose.basis.y.normalized() * _offsets[i]
		# Orthonormalise: bone bases can carry the rig's PI yaw and
		# any authored scale; the capsule shape owns the size.
		pose.basis = pose.basis.orthonormalized()
		_boxes[i].global_transform = pose

func set_stance(stance: int) -> void:
	_stance = stance
	var scale_factor: float = STANCE_SCALE.get(stance, 1.0)
	for i in _shapes.size():
		_shapes[i].radius = _base_radius[i] * scale_factor
		_shapes[i].height = _base_height[i] * scale_factor

func stance() -> int:
	return _stance

func stance_scale() -> float:
	return STANCE_SCALE.get(_stance, 1.0)

## Dead characters are not hittable (respawn re-enables).
func set_active(active: bool) -> void:
	_active = active
	for box in _boxes:
		box.monitorable = active
		var shape_node := box.get_node_or_null("Shape") as CollisionShape3D
		if shape_node != null:
			shape_node.disabled = not active

func is_active() -> bool:
	return _active

func boxes() -> Array[Hitbox]:
	return _boxes

func box_for_bone(bone_name: String) -> Hitbox:
	for box in _boxes:
		if box.bone_name == bone_name:
			return box
	return null

func zones() -> Array[String]:
	var out: Array[String] = []
	for box in _boxes:
		if not out.has(box.zone):
			out.append(box.zone)
	return out

## RIDs for shot-ray exclusion (the shooter never hits themselves).
func rids() -> Array[RID]:
	var out: Array[RID] = []
	for box in _boxes:
		out.append(box.get_rid())
	return out

## World-space AABB of the whole set (stance-shrink measurement).
func world_aabb() -> AABB:
	var result := AABB()
	var first := true
	for i in _boxes.size():
		var centre := _boxes[i].global_position
		var half := Vector3.ONE * (_shapes[i].height * 0.5)
		var box_aabb := AABB(centre - half, half * 2.0)
		result = box_aabb if first else result.merge(box_aabb)
		first = false
	return result
