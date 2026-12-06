## Jump grip measurement (BUILD 11 Stream B, Stage 3): read the
## Pistol_Aim_Neutral arm poses (both arms) to confirm the left arm is
## a support pose, and the Jump loop's hand spread for the before/after
## numbers. The jumpfix will overwrite both arm chains with the grip
## quaternions (the slidefix pattern).
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const LIB_PATH := "res://assets/characters/ual_library.tres"

func _bone_pos(skel: Skeleton3D, bone: String) -> Vector3:
	var idx: int = skel.find_bone(bone)
	return skel.get_bone_global_pose(idx).origin if idx >= 0 else Vector3.ZERO

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var lib: AnimationLibrary = ResourceLoader.load(LIB_PATH) as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var skel: Skeleton3D = null
	var player: AnimationPlayer = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if skel == null and n is Skeleton3D:
			skel = n
		if player == null and n is AnimationPlayer:
			player = n
		for ch in n.get_children():
			stack.append(ch)
	player.add_animation_library("extra", lib)
	for spec in [["extra/Pistol_Aim_Neutral", 0.0], ["extra/Jump", 1.25], ["extra/Jump", 0.0]]:
		var clip: String = spec[0]
		var t: float = spec[1]
		player.play(clip)
		player.seek(t, true)
		await get_tree().process_frame
		await get_tree().process_frame
		var hr: Vector3 = _bone_pos(skel, "hand_r")
		var hl: Vector3 = _bone_pos(skel, "hand_l")
		var er: Vector3 = _bone_pos(skel, "lowerarm_r")
		var el: Vector3 = _bone_pos(skel, "lowerarm_l")
		print("[JUMP-GRIP] %s t=%.2f handR=%s handL=%s spread=%.2f handL_to_handR=%.2f elbowR=%s elbowL=%s" % [clip, t, str(hr), str(hl), absf(hr.x - hl.x), hr.distance_to(hl), str(er), str(el)])
	print("[JUMP-GRIP] DONE")
	get_tree().quit()
