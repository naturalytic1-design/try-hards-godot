## UAL minimal-tree test (BUILD 11 Stream B): isolate whether an
## AnimationTree can drive the UAL rig's player AT ALL. Tree root is a
## single AnimationNodeAnimation (no state machine, no blend space).
## Tries both "extra/Sprint" (merged library) and "Sprint" (GLB's own).
extends Node

func _leg_angle(skel: Skeleton3D) -> float:
	var q: Quaternion = skel.get_bone_global_pose(skel.find_bone("thigh_l")).basis.get_rotation_quaternion()
	return rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0)))

func _test(skel: Skeleton3D, player: AnimationPlayer, rig_name: String, clip: String) -> void:
	var tree := AnimationTree.new()
	tree.name = "TestTree"
	add_child(tree)
	tree.anim_player = NodePath("../" + rig_name + "/AnimationPlayer")
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	tree.tree_root = node
	tree.active = true
	tree.process_mode = Node.PROCESS_MODE_DISABLED
	var vals: Array = []
	for i in range(10):
		tree.advance(0.1)
		vals.append(_leg_angle(skel))
	var lo := 1e9
	var hi := -1e9
	for v in vals:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("[UAL-MINITREE] clip=%s thigh range over 1.0s: %.1f deg (first=%.1f last=%.1f) tree active=%s cb=%d" % [clip, hi - lo, vals[0], vals[vals.size() - 1], str(tree.active), tree.process_callback])
	tree.queue_free()

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-ual-standard.glb") as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load("res://assets/characters/ual_library.tres") as AnimationLibrary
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
	player.add_animation_library("extra", extra)
	print("[UAL-MINITREE] rig name=%s player=%s" % [inst.name, str(player.name)])
	_test(skel, player, inst.name, "extra/Sprint")
	_test(skel, player, inst.name, "Sprint")
	print("[UAL-MINITREE] DONE")
	get_tree().quit()
