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
##
## Perf: capsule shapes are SHARED per (bone, stance) across every
## character (14 bones x 4 stances = 56 resources total, not 14 per
## bot) and set_stance()/set_active() are guarded — callers invoke
## them every physics tick (bot brain, main, snapshot drive), and a
## same-stance call must not rewrite 28 shape properties + 28
## monitorable/disabled flags into the physics server per tick.
##
## Separate from the visual mesh by construction: these are
## Area3D + CollisionShape3D(CapsuleShape3D) volumes on layer 6
## only — no MeshInstance3D, no skinned geometry, no movement
## capsule (layer 1/2). Hiding, LOD-decimating or swapping the
## body mesh cannot move, shrink or delete a capsule; only the
## skeleton pose, stance scale and set_active() affect them.
class_name Hitboxes
extends Node3D

## bone -> [zone, radius, capsule height, offset along bone Y]
## Heights include the caps; lengths match the UAL joint spacing
## (upperarm 0.274, lowerarm 0.273, thigh 0.400, calf 0.429,
## spine steps 0.124-0.141, neck->head 0.083 + skull).
## Patrick 2026-12-17 (hitbox "feels weird", Blood Strike-style
## mechanism, clean-room): capsules tightened to the mesh — head
## and limbs slimmer so an arm holding the rifle no longer eats
## centre-chest shots — and ShotPipeline gives head/chest/abdomen
## priority over limbs on the same ray. Torso stays generous so
## centre-mass hits register.
## Nine hit zones (Patrick 2026-12-19): head / neck / chest /
## abdomen / upper_arm / lower_arm / hand / thigh / calf.
## 14 capsules (limb zones x2 sides). Was 4 zones / 11 capsules.
## Invariant: height >= 2*radius for every def. CapsuleShape3D
## clamps radius to height/2, so chest 0.20/0.36 silently built
## as r=0.18 and abdomen 0.18/0.34 as r=0.17 (probed 2026-12-20);
## torso heights are now exactly 2*radius so the authored radius
## is the radius shots and lag-comp history actually use.
const DEFS := {
	"Head": ["head", 0.12, 0.32, 0.14],
	"neck_01": ["neck", 0.07, 0.16, 0.04],
	"spine_03": ["chest", 0.20, 0.40, 0.07],
	"spine_01": ["abdomen", 0.18, 0.36, 0.07],
	"upperarm_l": ["upper_arm", 0.06, 0.30, 0.13],
	"upperarm_r": ["upper_arm", 0.06, 0.30, 0.13],
	"lowerarm_l": ["lower_arm", 0.055, 0.34, 0.15],
	"lowerarm_r": ["lower_arm", 0.055, 0.34, 0.15],
	"hand_l": ["hand", 0.045, 0.16, 0.06],
	"hand_r": ["hand", 0.045, 0.16, 0.06],
	"thigh_l": ["thigh", 0.10, 0.44, 0.20],
	"thigh_r": ["thigh", 0.10, 0.44, 0.20],
	"calf_l": ["calf", 0.08, 0.47, 0.21],
	"calf_r": ["calf", 0.08, 0.47, 0.21],
}
## Cinevva fallback bone names (retiring rig; same zones).
const FALLBACK_BONES := {
	"Head": "mixamorig_Head", "neck_01": "mixamorig_Neck",
	"hand_l": "mixamorig_LeftHand", "hand_r": "mixamorig_RightHand",
	"spine_03": "mixamorig_Spine2",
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

## Shared capsule per "bone|stance" (see header). Shapes are never
## mutated after creation, so sharing across characters is safe.
static var _shape_cache: Dictionary = {}
## Perf probes: shape-resource swaps and active-flag writes that
## actually reached the physics server (guarded calls count 0).
static var perf_shape_writes := 0
static var perf_active_writes := 0

var _skeleton: Skeleton3D = null
var _boxes: Array[Hitbox] = []
var _bone_idx: Array[int] = []
var _bone_names: Array[String] = []
var _offsets: Array[float] = []
var _shape_nodes: Array[CollisionShape3D] = []
var _shapes: Array[CapsuleShape3D] = []
var _stance: int = PlayerSnapshot.Stance.STAND
var _active := true
var _active_applied := true # boxes start monitorable/enabled

static func _shared_shape(bone_name: String, stance: int) -> CapsuleShape3D:
	var key := bone_name + "|" + str(stance)
	var cached: CapsuleShape3D = _shape_cache.get(key, null)
	if cached != null:
		return cached
	var def: Array = DEFS[bone_name]
	var scale_factor: float = STANCE_SCALE.get(stance, 1.0)
	var capsule := CapsuleShape3D.new()
	# Height first: setting radius first lets a too-short height
	# clamp the radius down (see DEFS invariant).
	capsule.height = float(def[2]) * scale_factor
	capsule.radius = float(def[1]) * scale_factor
	_shape_cache[key] = capsule
	return capsule

## Distinct shared capsule resources created so far (<= 56).
static func shared_shape_count() -> int:
	return _shape_cache.size()

func _ready() -> void:
	# After the AnimationTree + CharacterAnimation's late modifier
	# pump (priority 100): hitboxes sit on the final posed bones,
	# pitch aim-offset included.
	process_priority = 110

## Build the set from a skeleton. Bones that do not resolve are
## skipped loudly (a missing head hitbox must never be silent).
## Idempotent: a second setup() must not stack a duplicate set
## (28 capsules, double lag-comp segments) on the same character.
func setup(skeleton: Skeleton3D, owner_body: Node, damage_target: Node) -> void:
	if not _boxes.is_empty():
		return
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
		var capsule := _shared_shape(bone_name, _stance)
		shape_node.shape = capsule
		box.add_child(shape_node)
		add_child(box)
		_boxes.append(box)
		_bone_idx.append(idx)
		_bone_names.append(bone_name)
		_offsets.append(float(def[3]))
		_shape_nodes.append(shape_node)
		_shapes.append(capsule)
	if not _active:
		_apply_active() # set_active(false) landed before setup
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

## Guarded: same stance = zero physics writes (the per-tick call
## sites are the hot path). A real change swaps each capsule for
## the shared (bone, stance) resource — 14 reference writes, and
## the shape itself is already built.
func set_stance(stance: int) -> void:
	if stance == _stance:
		return
	_stance = stance
	for i in _shapes.size():
		var capsule := _shared_shape(_bone_names[i], stance)
		_shapes[i] = capsule
		_shape_nodes[i].shape = capsule
		perf_shape_writes += 1

func stance() -> int:
	return _stance

func stance_scale() -> float:
	return STANCE_SCALE.get(_stance, 1.0)

## Dead characters are not hittable (respawn re-enables). Guarded:
## main/bots call this every frame with the same value.
func set_active(active: bool) -> void:
	_active = active
	if active == _active_applied:
		return
	_apply_active()

func _apply_active() -> void:
	_active_applied = _active
	for i in _boxes.size():
		_boxes[i].monitorable = _active
		_shape_nodes[i].disabled = not _active
		perf_active_writes += 1

func is_active() -> bool:
	return _active

func boxes() -> Array[Hitbox]:
	return _boxes

func box_for_bone(bone_name: String) -> Hitbox:
	for box in _boxes:
		if box.bone_name == bone_name:
			return box
	return null

## True when every DEFS bone resolved: the full 14-capsule /
## 9-zone set. A partial set (missing bone on a rig variant) is
## still hittable, but callers/tests can tell it is not complete
## instead of assuming 14.
func is_complete() -> bool:
	return _boxes.size() == DEFS.size()

func zones() -> Array[String]:
	var out: Array[String] = []
	for box in _boxes:
		if not out.has(box.zone):
			out.append(box.zone)
	return out

## World-space capsule segments for the Phase 9 lag-comp history:
## one {zone, bone, a, b, radius} per box, a/b = capsule axis ends
## (centre +/- basis-Y * (height/2 - radius)). The server records
## these per sample so a rewound shot validates against the hitbox
## pose the shooter actually saw, not today's pose.
## Freshness: re-snap to the skeleton first. LOD tiers gate
## _process (WorldModel.set_process(false) + throttled tick), so
## without this the recorded history could carry a pose up to a
## LOD tick stale while the validated position beside it is
## current — position and capsules would describe different
## moments. Record-rate only (20 Hz/peer), never per frame.
func capsule_segments() -> Array:
	update_now()
	var out: Array = []
	for i in _boxes.size():
		var xf := _boxes[i].global_transform
		var half_axis: float = maxf(
			_shapes[i].height * 0.5 - _shapes[i].radius, 0.0)
		var axis: Vector3 = xf.basis.y.normalized() * half_axis
		out.append({"zone": _boxes[i].zone, "bone": _bone_names[i],
			"a": xf.origin - axis, "b": xf.origin + axis,
			"radius": _shapes[i].radius})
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
