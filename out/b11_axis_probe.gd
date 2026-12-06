## BUILD 11 Stream B axis probe: which bone-LOCAL axis pitches/swings each
## bone? Applies a +30 deg postmultiply offset about local X/Y/Z to one
## bone in the Idle pose and prints where the descendant (Head/Hand/Foot)
## moves. The derived-clip fixes (prone pitch, jump arms-in/knees-up,
## sprint lean, crouch flex) all need this map.
## Run: godot --headless --path . res://out/b11_axis_probe.tscn
extends Node

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"

var _skel: Skeleton3D
var _player: AnimationPlayer

func _desc_pos(bone: String, desc: String) -> Vector3:
	var i := _skel.find_bone(desc)
	return _skel.get_bone_global_pose(i).origin

func _apply(bone: String, axis: Vector3, deg: float) -> void:
	var i := _skel.find_bone(bone)
	var q: Quaternion = _skel.get_bone_pose_rotation(i)
	var off := Quaternion(axis.normalized(), deg_to_rad(deg))
	_skel.set_bone_pose_rotation(i, q * off)

func _probe(bone: String, desc: String) -> void:
	_player.play("Idle")
	_player.seek(0.5, true)
	var base: Vector3 = _desc_pos(bone, desc)
	print("[AXIS] %s -> %s baseline %s" % [bone, desc, str(base)])
	for ax in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]:
		_player.seek(0.5, true)
		_apply(bone, ax, 30.0)
		var p: Vector3 = _desc_pos(bone, desc)
		var d: Vector3 = p - base
		print("[AXIS] %s +30deg about local %s: %s moves d=%s" % [bone, str(ax), desc, str(d)])

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			_skel = n
		if n is AnimationPlayer:
			_player = n
		for ch in n.get_children():
			stack.append(ch)
	_probe("mixamorig_Hips", "mixamorig_Head")
	_probe("mixamorig_Spine1", "mixamorig_Head")
	_probe("mixamorig_LeftArm", "mixamorig_LeftHand")
	_probe("mixamorig_RightArm", "mixamorig_RightHand")
	_probe("mixamorig_LeftUpLeg", "mixamorig_LeftFoot")
	_probe("mixamorig_LeftLeg", "mixamorig_LeftFoot")
	_probe("mixamorig_LeftForeArm", "mixamorig_LeftHand")
	print("[AXIS] DONE")
	get_tree().quit()
