## UAL import verification (BUILD 11 Stream B, Stage 1): load
## assets/characters/character-ual-standard.glb, print bone count +
## names, animation list + lengths, scene structure (where the
## AnimationPlayer lives vs the rig root), and rest-pose landmarks
## (hand height/spread — T-pose vs A-pose matters for retargeting).
## Run: godot --headless --path . res://out/b11_ual_verify.tscn
extends Node

const UAL_PATHS := ["res://assets/characters/character-ual-standard.glb", "res://assets/characters/character-ual2-standard.glb"]

func _dump_tree(n: Node, depth: int) -> void:
	var pad := ""
	for i in range(depth):
		pad += "  "
	print("[UAL] %s%s (%s)" % [pad, n.name, n.get_class()])
	for c in n.get_children():
		_dump_tree(c, depth + 1)

func _ready() -> void:
	for path in UAL_PATHS:
		_verify_one(path)
	print("[UAL] DONE")
	get_tree().quit()

func _verify_one(UAL_PATH: String) -> void:
	print("[UAL] === %s ===" % UAL_PATH)
	var rig_scene: PackedScene = ResourceLoader.load(UAL_PATH) as PackedScene
	if rig_scene == null:
		print("[UAL] LOAD FAILED")
		return
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	_dump_tree(inst, 0)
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
	if skel == null:
		print("[UAL] NO SKELETON")
		return
	print("[UAL] skeleton '%s': %d bones" % [skel.name, skel.get_bone_count()])
	var names := []
	for i in range(skel.get_bone_count()):
		names.append(skel.get_bone_name(i))
	print("[UAL] bones: %s" % str(names))
	if player == null:
		print("[UAL] NO ANIMATIONPLAYER")
		return
	var clips: PackedStringArray = player.get_animation_list()
	print("[UAL] animations: %d" % clips.size())
	for c in clips:
		var a: Animation = player.get_animation(c)
		print("[UAL]   %-24s len=%.2f loop=%d tracks=%d" % [c, a.length, a.loop_mode, a.get_track_count()])
	# Rest pose landmarks (player at t=0 of an idle clip if present).
	var idle := "Idle_Loop"
	if not player.has_animation(idle):
		idle = "Idle_No_Loop" if player.has_animation("Idle_No_Loop") else "A_TPose"
	if player.has_animation(idle):
		player.play(idle)
		player.seek(0.0, true)
		for b in ["root", "pelvis", "spine_01", "head", "hand_l", "hand_r", "foot_l", "foot_r", "ball_l", "ball_r", "thigh_l", "upperarm_l"]:
			var idx := skel.find_bone(b)
			if idx >= 0:
				var p: Vector3 = skel.get_bone_global_pose(idx).origin
				print("[UAL] rest %s: (%.2f, %.2f, %.2f)" % [b, p.x, p.y, p.z])
	print("[UAL] root rotation: %s scale: %s" % [str(inst.rotation), str(inst.scale)])
