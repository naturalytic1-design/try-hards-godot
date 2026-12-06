## UAL triangulation test (BUILD 11 Stream B): is the frozen BlendSpace2D
## caused by COLLINEAR points? The UAL space has only forward-axis points
## (x=0 for all — the strafe points are missing), so Delaunay
## triangulation is degenerate. This test adds two off-axis anchor points
## using the real "extra/Walk" clip at (+/-1.0, 0) and checks whether the
## space starts moving. If it moves, the freeze is the triangulation,
## and the strafe retarget is the blocking fix (not a tree bug).
extends Node

func _leg_angle(skel: Skeleton3D) -> float:
	var q: Quaternion = skel.get_bone_global_pose(skel.find_bone("thigh_l")).basis.get_rotation_quaternion()
	return rad_to_deg(2.0 * acos(clampf(absf(q.w), 0.0, 1.0)))

func _run(skel: Skeleton3D, player: AnimationPlayer, rig_name: String, anchors: bool) -> void:
	var tree := AnimationTree.new()
	tree.name = "TestTree"
	add_child(tree)
	tree.anim_player = NodePath("../" + rig_name + "/AnimationPlayer")
	var blend := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace2D.new()
	for point in BlendEngine.LOCOMOTION_POINTS_2D:
		var anim_name: String = point[0]
		var pos: Vector2 = point[1]
		if player.has_animation(anim_name):
			var an := AnimationNodeAnimation.new()
			an.animation = anim_name
			loco.add_blend_point(an, pos, -1, anim_name)
	if anchors:
		for spec in [["extra/Walk", Vector2(-1.0, 0.0)], ["extra/Walk", Vector2(1.0, 0.0)]]:
			var an := AnimationNodeAnimation.new()
			an.animation = String(spec[0])
			loco.add_blend_point(an, spec[1] as Vector2, -1, "anchor_" + str(spec[1]))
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
	print("[UAL-TRI] anchors=%s thigh range over 0.5s at blend (0,7): %.1f deg (first=%.1f last=%.1f)" % [str(anchors), hi - lo, vals[0], vals[vals.size() - 1]])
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
	_run(skel, player, inst.name, false)
	_run(skel, player, inst.name, true)
	print("[UAL-TRI] DONE")
	get_tree().quit()
