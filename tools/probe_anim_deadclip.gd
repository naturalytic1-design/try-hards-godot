extends SceneTree
## TEMP probe (anim stream): sample the raw "Dead" clip on the rig's
## AnimationPlayer directly — hips height over the clip, and loop mode.
var _player: AnimationPlayer
var _skel: Skeleton3D
var _hips := -1
var _step := 0
var _len := 0.0

func _init() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var inst: Node = rig_scene.instantiate()
	root.add_child(inst)
	_skel = _find(inst, "Skeleton3D") as Skeleton3D
	_player = _find(inst, "AnimationPlayer") as AnimationPlayer
	_hips = _skel.find_bone("mixamorig_Hips")
	var dead: Animation = _player.get_animation("Dead")
	_len = dead.length
	print("[probe-deadclip] Dead length=%.2f loop_mode=%d (0=none,1=linear,2=pingpong)" % [_len, dead.loop_mode])
	_player.play("Dead")

func _find(node: Node, cls: String) -> Node:
	if node.get_class() == cls:
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f != null:
			return f
	return null

func _process(_delta: float) -> bool:
	_step += 1
	if _step % 15 == 0:
		var t: float = _player.current_animation_position
		print("[probe-deadclip] clip_t=%.2f hips_y=%.3f" % [t, _skel.get_bone_global_pose(_hips).origin.y])
	if _step >= 600:
		print("[probe-deadclip] DONE")
		quit(0)
		return true
	return false
