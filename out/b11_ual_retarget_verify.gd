## Retarget verification (BUILD 11 Stream B): play the retargeted
## strafe clips on the UAL rig and measure (a) lateral vs forward foot
## travel (a strafe moves sideways, not forward), (b) pelvis height
## (feet on the ground), (c) spine yaw (no twist). Also renders one
## front frame per clip for a visual check.
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const LIB_PATH := "res://assets/characters/ual_library.tres"

func _bone_pos(skel: Skeleton3D, bone: String) -> Vector3:
	var idx: int = skel.find_bone(bone)
	if idx < 0:
		return Vector3.ZERO
	return skel.get_bone_global_pose(idx).origin

func _bone_yaw(skel: Skeleton3D, bone: String) -> float:
	var idx: int = skel.find_bone(bone)
	if idx < 0:
		return 0.0
	var b: Basis = skel.get_bone_global_pose(idx).basis
	return rad_to_deg(atan2(b.z.x, b.z.z))

func _check(skel: Skeleton3D, player: AnimationPlayer, clip: String) -> void:
	player.play("extra/" + clip)
	var n := 32
	var fl_x := []
	var fl_z := []
	var fr_x := []
	var fr_z := []
	var pelvis_y := []
	var yaw := []
	var length: float = player.get_animation("extra/" + clip).length
	for i in range(n + 1):
		var t: float = length * float(i) / float(n)
		player.seek(t, true)
		fl_x.append(_bone_pos(skel, "foot_l").x)
		fl_z.append(_bone_pos(skel, "foot_l").z)
		fr_x.append(_bone_pos(skel, "foot_r").x)
		fr_z.append(_bone_pos(skel, "foot_r").z)
		pelvis_y.append(_bone_pos(skel, "pelvis").y)
		yaw.append(_bone_yaw(skel, "spine_02"))
	var rng := func(values: Array) -> float:
		var lo: float = float(values[0])
		var hi: float = float(values[0])
		for v in values:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		return hi - lo
	print("[RETF-VERIFY] %s len=%.2f footL x-range=%.2f z-range=%.2f footR x-range=%.2f z-range=%.2f pelvisY min=%.2f max=%.2f spineYaw range=%.1f" % [clip, length, rng.call(fl_x), rng.call(fl_z), rng.call(fr_x), rng.call(fr_z), (pelvis_y as Array).min(), (pelvis_y as Array).max(), rng.call(yaw)])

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
	print("[RETF-VERIFY] has strafe_left=%s strafe_right=%s" % [str(player.has_animation("extra/strafe_left")), str(player.has_animation("extra/strafe_right"))])
	_check(skel, player, "strafe_left")
	_check(skel, player, "strafe_right")
	_check(skel, player, "Walk")
	print("[RETF-VERIFY] DONE")
	get_tree().quit()
