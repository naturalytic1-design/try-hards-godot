## RagdollDeath — Phase 7 (Patrick 2026-12-20): physics-bone death
## on the TPS rig. The UAL skeleton (65 bones) takes a 16-bone
## PhysicalBone3D set (pelvis/spine x3/neck/head/clavicles/arms/
## legs — fingers, toes and weapon bones stay animated-static,
## they are invisible weight at phone distance). Built in code at
## death, removed at respawn: zero cost while alive.
##
## Low-end cap: at most MAX_ACTIVE ragdolls simulate at once
## (16 rigid bodies + 15 6DOF joints each). Deaths past the cap —
## or on a rig whose bones do not resolve — fall back to the
## existing procedural death (Death clip + directional tilt in
## CharacterAnimation.play_death, which combat always runs first).
## That fallback is the honest path, not a placeholder: it is the
## pre-Phase-7 death, unchanged.
##
## Collision: ragdoll bones sit on layer 8 (unused by shots,
## hitboxes and capsules) and collide only with the world
## (mask 1), so a corpse never blocks a bullet, a capsule or
## another corpse's joints. Bones pass through each other; the
## 6DOF angular limits keep the pose human-shaped.
class_name RagdollDeath
extends Node3D

const MAX_ACTIVE := 3
const RAGDOLL_LAYER := 1 << 7 # layer 8: nothing else reads it
const FREEZE_AFTER_SECS := 2.4 # hard cap: corpse cost ends here
const SETTLE_SPEED := 0.30 # m/s: below this (after 0.8 s) freeze early
## Project gravity is 29 (game-feel fall); a corpse at full 29
## slams like a dropped anvil. Half gravity reads as weight.
const GRAVITY_SCALE := 0.5

## bone -> [capsule radius, capsule height, offset along bone Y,
## mass kg, angular limit rad]. Capsule sizes mirror Hitboxes.DEFS
## (measured to the mesh); offsets ride bone Y toward the child
## joint, same convention as the hitboxes.
const BONES := {
	"pelvis": [0.16, 0.34, 0.02, 12.0, 0.0], # joint NONE: the root body
	"spine_01": [0.17, 0.32, 0.07, 9.0, 0.45],
	"spine_02": [0.17, 0.32, 0.07, 9.0, 0.45],
	"spine_03": [0.19, 0.36, 0.07, 11.0, 0.50],
	"neck_01": [0.07, 0.18, 0.04, 2.0, 0.60],
	"Head": [0.12, 0.32, 0.14, 5.0, 0.70],
	"clavicle_l": [0.05, 0.24, 0.10, 1.5, 0.50],
	"clavicle_r": [0.05, 0.24, 0.10, 1.5, 0.50],
	"upperarm_l": [0.06, 0.30, 0.13, 3.0, 1.25],
	"upperarm_r": [0.06, 0.30, 0.13, 3.0, 1.25],
	"lowerarm_l": [0.055, 0.34, 0.15, 2.5, 1.25],
	"lowerarm_r": [0.055, 0.34, 0.15, 2.5, 1.25],
	"thigh_l": [0.10, 0.44, 0.20, 7.0, 1.10],
	"thigh_r": [0.10, 0.44, 0.20, 7.0, 1.10],
	"calf_l": [0.08, 0.47, 0.21, 4.0, 1.10],
	"calf_r": [0.08, 0.47, 0.21, 4.0, 1.10],
}
## Cinevva (retiring rig) names for the same bones.
const FALLBACK_BONES := {
	"pelvis": "mixamorig_Hips", "spine_01": "mixamorig_Spine",
	"spine_02": "mixamorig_Spine1", "spine_03": "mixamorig_Spine2",
	"neck_01": "mixamorig_Neck", "Head": "mixamorig_Head",
	"clavicle_l": "mixamorig_LeftShoulder",
	"clavicle_r": "mixamorig_RightShoulder",
	"upperarm_l": "mixamorig_LeftArm", "upperarm_r": "mixamorig_RightArm",
	"lowerarm_l": "mixamorig_LeftForeArm",
	"lowerarm_r": "mixamorig_RightForeArm",
	"thigh_l": "mixamorig_LeftUpLeg", "thigh_r": "mixamorig_RightUpLeg",
	"calf_l": "mixamorig_LeftLeg", "calf_r": "mixamorig_RightLeg",
}
const MIN_BONES := 10 # fewer resolved = rig we do not trust: fallback

static var _active: Array = [] # live RagdollDeath instances

var _anim: Node = null
var _skeleton: Skeleton3D = null
var _bones: Array[PhysicalBone3D] = []
var _age := 0.0
var _frozen := false
var _stopped := false
var bone_count := 0 # diagnostics/tests

static func active_count() -> int:
	var alive: Array = []
	for r in _active:
		if is_instance_valid(r) and not (r as RagdollDeath)._stopped:
			alive.append(r)
	_active = alive
	return _active.size()

## Chest-velocity impulse for a death at `victim_pos` caused from
## `from_pos`. Pure params (direction + strength), so the LAN death
## event can carry exactly this vector — never bone transforms —
## and every peer's local ragdoll falls the same way. Explosive
## deaths (weapon_kind GRENADE) throw harder; headshot snaps.
## Vector3.ZERO = unknown attacker / point-blank: plain drop.
static func impulse_for(victim_pos: Vector3, from_pos: Vector3,
		headshot: bool = false, weapon_kind: int = -1) -> Vector3:
	if from_pos == Vector3.ZERO or not from_pos.is_finite() \
			or not victim_pos.is_finite():
		return Vector3.ZERO
	var dir := victim_pos - from_pos
	dir.y = 0.0
	if dir.length() < 0.05:
		return Vector3.ZERO
	dir = dir.normalized()
	var push := 1.9 # m/s of chest velocity
	if headshot:
		push = 2.6
	if weapon_kind == WeaponDefs.WeaponKind.GRENADE:
		push = 3.4
	return dir * push + Vector3.UP * 0.9

## Start a ragdoll on `anim`'s skeleton. Returns the instance, or
## null when the cap is full / the rig does not resolve — the
## caller then keeps the procedural death already playing.
## `from_pos` is the attacker's position (Vector3.ZERO = unknown:
## the body just drops). `impulse` (LAN death event) overrides the
## locally computed chest velocity when non-zero; it is clamped so
## a forged event can never launch a corpse across the arena.
## Combat calls play_death() BEFORE this so the dead latch + clip
## state are correct either way.
static func start_for(anim: Node, from_pos: Vector3,
		headshot: bool = false,
		impulse: Vector3 = Vector3.ZERO) -> RagdollDeath:
	if anim == null or not ("skeleton" in anim):
		return null
	var skeleton := anim.get("skeleton") as Skeleton3D
	if skeleton == null or not skeleton.is_inside_tree():
		return null
	if active_count() >= MAX_ACTIVE:
		return null
	if skeleton.has_meta("ragdoll_death"):
		return null # already ragdolling (double-die guard)
	var rag := RagdollDeath.new()
	rag.name = "RagdollDeath"
	anim.add_child(rag)
	if not rag._build(anim, skeleton):
		rag.queue_free()
		return null
	_active.append(rag)
	skeleton.set_meta("ragdoll_death", rag)
	# The tree + modifier pump write bone poses every frame; both
	# must stop or they fight the physics bodies. Restored in stop().
	var tree := anim.get("anim_tree") as AnimationTree
	if tree != null:
		tree.active = false
	anim.set_process(false)
	var names: Array[StringName] = []
	for pb in rag._bones:
		names.append(pb.bone_name)
	skeleton.physical_bones_start_simulation(names)
	rag._apply_death_impulse(from_pos, headshot, impulse)
	return rag

func _build(anim: Node, skeleton: Skeleton3D) -> bool:
	_anim = anim
	_skeleton = skeleton
	for bone_name in BONES:
		var resolved := _resolve(skeleton, bone_name)
		if resolved == "":
			continue
		var def: Array = BONES[bone_name]
		var pb := PhysicalBone3D.new()
		pb.name = "Ragdoll_" + bone_name
		pb.bone_name = resolved
		pb.mass = float(def[3])
		pb.gravity_scale = GRAVITY_SCALE
		pb.linear_damp = 0.35
		pb.angular_damp = 1.1
		pb.collision_layer = RAGDOLL_LAYER
		pb.collision_mask = 1 # world only
		pb.can_sleep = true
		var limit := float(def[4])
		if limit <= 0.0:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
			for axis in ["x", "y", "z"]:
				pb.set("joint_constraints/%s/angular_limit_upper" % axis, limit)
				pb.set("joint_constraints/%s/angular_limit_lower" % axis, -limit)
				pb.set("joint_constraints/%s/angular_damping" % axis, 1.5)
		var shape_node := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(def[0])
		capsule.height = float(def[1])
		shape_node.shape = capsule
		shape_node.position = Vector3(0.0, float(def[2]), 0.0)
		pb.add_child(shape_node)
		skeleton.add_child(pb)
		_bones.append(pb)
	bone_count = _bones.size()
	if bone_count < MIN_BONES:
		_remove_bones()
		return false
	return true

static func _resolve(skeleton: Skeleton3D, bone_name: String) -> String:
	if skeleton.find_bone(bone_name) >= 0:
		return bone_name
	var fallback: String = FALLBACK_BONES.get(bone_name, "")
	if fallback != "" and skeleton.find_bone(fallback) >= 0:
		return fallback
	return ""

## Knock the body away from the attacker. Chest takes most of it,
## headshot adds snap; unknown attacker = plain drop. A supplied
## `impulse` (the LAN death event's chest velocity) wins over the
## locally derived one, clamped to a sane corpse launch.
func _apply_death_impulse(from_pos: Vector3, headshot: bool,
		impulse: Vector3 = Vector3.ZERO) -> void:
	if _bones.is_empty():
		return
	var chest := _bone_named("spine_03")
	if chest == null:
		chest = _bones[0]
	var chest_velocity := impulse
	if chest_velocity == Vector3.ZERO or not chest_velocity.is_finite():
		chest_velocity = impulse_for(chest.global_position, from_pos,
			headshot)
	if chest_velocity == Vector3.ZERO:
		return
	chest_velocity = chest_velocity.limit_length(6.0)
	chest.apply_central_impulse(chest_velocity * chest.mass)
	var flat := Vector3(chest_velocity.x, 0.0, chest_velocity.z)
	var pelvis := _bone_named("pelvis")
	if pelvis != null and flat.length() > 0.01:
		pelvis.apply_central_impulse(flat * 0.55 * pelvis.mass)
	if headshot and flat.length() > 0.01:
		var head := _bone_named("Head")
		if head != null:
			head.apply_central_impulse(
				(flat.normalized() * 2.2 + Vector3.UP * 0.6) * head.mass)

func _bone_named(want: String) -> PhysicalBone3D:
	for pb in _bones:
		if pb.name == "Ragdoll_" + want:
			return pb
	return null

## Pelvis world position (tests/capture: proves the body fell).
func pelvis_position() -> Vector3:
	var pelvis := _bone_named("pelvis")
	return pelvis.global_position if pelvis != null else Vector3.ZERO

func is_frozen() -> bool:
	return _frozen

func _process(delta: float) -> void:
	if _stopped:
		return
	_age += delta
	if _frozen:
		return
	if _age >= FREEZE_AFTER_SECS or (_age > 0.8 and _max_speed() < SETTLE_SPEED):
		_freeze()

func _max_speed() -> float:
	var top := 0.0
	for pb in _bones:
		if is_instance_valid(pb):
			top = maxf(top, pb.linear_velocity.length())
	return top

## Freeze in place: pose holds until respawn at zero physics cost.
## (physical_bones_stop_simulation would snap the corpse back to
## the animated pose, so that only runs inside stop().)
func _freeze() -> void:
	_frozen = true
	for pb in _bones:
		if is_instance_valid(pb):
			# PhysicalBone3D has no RigidBody freeze flag; making
			# the body static + disabling its process mode takes
			# it out of the physics step with the pose held.
			pb.linear_velocity = Vector3.ZERO
			pb.angular_velocity = Vector3.ZERO
			pb.gravity_scale = 0.0
			pb.disable_mode = CollisionObject3D.DISABLE_MODE_MAKE_STATIC
			pb.process_mode = Node.PROCESS_MODE_DISABLED

## End the ragdoll (respawn): stop simulation, remove the physics
## bones, hand the skeleton back to the animation tree. The caller
## runs play_respawn() after this.
func stop() -> void:
	if _stopped:
		return
	_stopped = true
	_active.erase(self)
	if is_instance_valid(_skeleton):
		_skeleton.physical_bones_stop_simulation()
		if _skeleton.has_meta("ragdoll_death"):
			_skeleton.remove_meta("ragdoll_death")
	_remove_bones()
	if is_instance_valid(_anim):
		var tree := _anim.get("anim_tree") as AnimationTree
		if tree != null:
			tree.active = true
		_anim.set_process(true)
	queue_free()

func _remove_bones() -> void:
	for pb in _bones:
		if is_instance_valid(pb):
			pb.queue_free()
	_bones.clear()

func _exit_tree() -> void:
	_active.erase(self)
