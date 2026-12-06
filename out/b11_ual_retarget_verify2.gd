## Retarget verify v2: frame-awaited sampling (avoids the tight-loop
## seek artifact) + full Vector3 positions to resolve the pelvis Y read.
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const LIB_PATH := "res://assets/characters/ual_library.tres"

func _bone_pos(skel: Skeleton3D, bone: String) -> Vector3:
	var idx: int = skel.find_bone(bone)
	if idx < 0:
		return Vector3.ZERO
	return skel.get_bone_global_pose(idx).origin

func _check(skel: Skeleton3D, player: AnimationPlayer, clip: String) -> void:
	player.play("extra/" + clip)
	var length: float = player.get_animation("extra/" + clip).length
	for t in [0.0, 0.27, 0.53, 0.8, 1.06]:
		player.seek(t, true)
		await get_tree().process_frame
		print("[RETF-V2] %s t=%.2f pelvis=%s footL=%s footR=%s root=%s" % [clip, t, str(_bone_pos(skel, "pelvis")), str(_bone_pos(skel, "foot_l")), str(_bone_pos(skel, "foot_r")), str(_bone_pos(skel, "root"))])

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
	# Rest pose first (no clip).
	print("[RETF-V2] REST pelvis=%s footL=%s root=%s" % [str(_bone_pos(skel, "pelvis")), str(_bone_pos(skel, "foot_l")), str(_bone_pos(skel, "root"))])
	await _check(skel, player, "strafe_left")
	await _check(skel, player, "Walk")
	print("[RETF-V2] DONE")
	get_tree().quit()
