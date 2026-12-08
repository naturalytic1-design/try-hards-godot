extends SceneTree

# Probe: dump the Cinevva rig's skeleton bone names (does it have twist bones?)
func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	var rig: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb")
	if rig == null:
		push_error("[probe] could not load Cinevva GLB")
		return 1
	var inst: Node = rig.instantiate()
	var skel: Skeleton3D = _find_skel(inst)
	if skel == null:
		push_error("[probe] no Skeleton3D in Cinevva GLB")
		return 1
	print("[probe] Cinevva skeleton '%s': %d bones" % [skel.name, skel.get_bone_count()])
	var twists: Array[String] = []
	for i in range(skel.get_bone_count()):
		var n: String = skel.get_bone_name(i)
		if "wist" in n or "Twist" in n:
			twists.append(n)
	print("[probe] twist bones: %s" % str(twists))
	var want := ["mixamorig:LeftUpArmTwist", "mixamorig:LeftForeTwist",
		"mixamorig:RightUpArmTwist", "mixamorig:RightForeTwist",
		"mixamorig:LeftArm", "mixamorig:LeftForeArm"]
	for w in want:
		print("[probe] find_bone('%s') = %d" % [w, skel.find_bone(w)])
	var player: AnimationPlayer = _find_player(inst)
	if player != null:
		print("[probe] AnimationPlayer clips: %d" % player.get_animation_list().size())
	return 0

func _find_skel(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skel(child)
		if found != null:
			return found
	return null

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null
