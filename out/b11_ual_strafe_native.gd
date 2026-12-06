## Measure the retargeted strafe natives (speed) by the foot-travel
## method: lateral foot displacement per step x cadence, and compare
## against the SOURCE clip on the Cinevva rig (same method).
extends Node3D

const UAL_RIG := "res://assets/characters/character-ual-standard.glb"
const UAL_LIB := "res://assets/characters/ual_library.tres"
const SRC_RIG := "res://assets/characters/character-mixamo-full16.glb"
const SRC_LIB := "res://assets/characters/extra_library.tres"

func _find(root: Node, cls: String) -> Node:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_class() == cls:
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null

func _bone_pos(skel: Skeleton3D, bone: String) -> Vector3:
	var idx: int = skel.find_bone(bone)
	return skel.get_bone_global_pose(idx).origin if idx >= 0 else Vector3.ZERO

func _measure(skel: Skeleton3D, player: AnimationPlayer, clip: String, foot_bone_l: String, foot_bone_r: String, axis: String) -> void:
	player.play(clip)
	var length: float = player.get_animation(clip).length
	var n: int = 60
	var xs_l: Array = []
	var xs_r: Array = []
	for i in range(n + 1):
		var t: float = length * float(i) / float(n)
		player.seek(t, true)
		await get_tree().process_frame
		var pl: Vector3 = _bone_pos(skel, foot_bone_l)
		var pr: Vector3 = _bone_pos(skel, foot_bone_r)
		xs_l.append(pl.x if axis == "x" else pl.z)
		xs_r.append(pr.x if axis == "x" else pr.z)
	var rng := func(a: Array) -> float:
		return float(a.max()) - float(a.min())
	var step: float = maxf(rng.call(xs_l), rng.call(xs_r))
	# A 1.07s strafe clip holds one full cycle (2 steps: L+R).
	var cadence: float = 2.0 / length
	print("[STRAFE-NATIVE] %s len=%.2f step=%.2f cad=%.2f speed=%.2f" % [clip, length, step, cadence, step * cadence])

func _ready() -> void:
	# Retargeted clips on the UAL rig (lateral = x).
	var rig: PackedScene = ResourceLoader.load(UAL_RIG) as PackedScene
	var lib: AnimationLibrary = ResourceLoader.load(UAL_LIB) as AnimationLibrary
	var inst: Node = rig.instantiate()
	add_child(inst)
	var skel: Skeleton3D = _find(inst, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find(inst, "AnimationPlayer") as AnimationPlayer
	player.add_animation_library("extra", lib)
	await _measure(skel, player, "extra/strafe_left", "foot_l", "foot_r", "x")
	await _measure(skel, player, "extra/strafe_right", "foot_l", "foot_r", "x")
	inst.queue_free()
	# Source clips on the Cinevva rig (lateral = x).
	var rig2: PackedScene = ResourceLoader.load(SRC_RIG) as PackedScene
	var lib2: AnimationLibrary = ResourceLoader.load(SRC_LIB) as AnimationLibrary
	var inst2: Node = rig2.instantiate()
	add_child(inst2)
	var skel2: Skeleton3D = _find(inst2, "Skeleton3D") as Skeleton3D
	var player2: AnimationPlayer = _find(inst2, "AnimationPlayer") as AnimationPlayer
	player2.add_animation_library("extra", lib2)
	await _measure(skel2, player2, "extra/strafe_left", "mixamorig_LeftFoot", "mixamorig_RightFoot", "x")
	await _measure(skel2, player2, "extra/strafe_right", "mixamorig_LeftFoot", "mixamorig_RightFoot", "x")
	print("[STRAFE-NATIVE] DONE")
	get_tree().quit()
