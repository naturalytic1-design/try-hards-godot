## UAL blendtree test (BUILD 11 Stream B): isolate the BlendTree layer.
## Tree root = BlendTree with ONLY Locomotion (BlendSpace2D, UAL points)
## -> TimeScale, no state machine, no OneShots. If this moves, the
## BlendTree is fine and the StateMachine is the culprit; if it does not
## move, the BlendSpace2D/TimeScale layer is broken on UAL.
extends Node

func _leg_angle(skel: Skeleton3D) -> float:
	var q: Quaternion = skel.get_bone_global_pose(skel.find_bone("thigh_l")).basis.get_rotation_quaternion()
	return rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0)))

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
	var tree := AnimationTree.new()
	tree.name = "TestTree"
	add_child(tree)
	tree.anim_player = NodePath("../" + inst.name + "/AnimationPlayer")
	var blend := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace2D.new()
	for point in BlendEngine.LOCOMOTION_POINTS_2D:
		var anim_name: String = point[0]
		var pos: Vector2 = point[1]
		if player.has_animation(anim_name):
			var an := AnimationNodeAnimation.new()
			an.animation = anim_name
			loco.add_blend_point(an, pos, -1, anim_name)
			print("[UAL-BLEND] point %s at %s" % [anim_name, str(pos)])
		else:
			print("[UAL-BLEND] MISSING point %s" % anim_name)
	blend.add_node("Locomotion", loco)
	var ts := AnimationNodeTimeScale.new()
	blend.add_node("TimeScale", ts)
	blend.connect_node("TimeScale", 0, "Locomotion")
	blend.connect_node("output", 0, "TimeScale")
	tree.tree_root = blend
	tree.active = true
	tree.process_mode = Node.PROCESS_MODE_DISABLED
	tree.set("parameters/Locomotion/blend_position", Vector2(0.0, 7.0))
	tree.set("parameters/TimeScale/scale", 1.45)
	var vals: Array = []
	for i in range(30):
		tree.advance(1.0 / 60.0)
		vals.append(_leg_angle(skel))
	var lo := 1e9
	var hi := -1e9
	for v in vals:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("[UAL-BLEND] thigh range over 0.5s at blend (0,7): %.1f deg (first=%.1f last=%.1f)" % [hi - lo, vals[0], vals[vals.size() - 1]])
	print("[UAL-BLEND] readback blend=%s scale=%s" % [str(tree.get("parameters/Locomotion/blend_position")), str(tree.get("parameters/TimeScale/scale"))])
	print("[UAL-BLEND] DONE")
	get_tree().quit()
