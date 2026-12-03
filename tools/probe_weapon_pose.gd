extends SceneTree
# Probe 2: full scene tree of weapon GLB + pose comparison.
# Plays 'reload' (and 'ads_idle') on (a) the weapon GLB's own player/skeleton
# and (b) the main rig with the same clip copied over, then compares global
# bone poses at several times. Also introspects BoneMap API.
func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	_dump_tree("res://assets/characters/character-weapon-clips.glb")
	_dump_tree("res://assets/characters/character-cinevva-wz-adjusted.glb")
	_bonemap_api()
	_pose_compare()
	return 0

func _dump_tree(path: String) -> void:
	var packed: PackedScene = ResourceLoader.load(path) as PackedScene
	var inst: Node = packed.instantiate()
	print("[probe2] === TREE %s ===" % path)
	_walk(inst, 0)
	# Count skeletons / players / meshes
	var skels: Array[Node] = inst.find_children("*", "Skeleton3D", true, false)
	var players: Array[Node] = inst.find_children("*", "AnimationPlayer", true, false)
	var meshes: Array[Node] = inst.find_children("*", "MeshInstance3D", true, false)
	print("[probe2] %s: skeletons=%d players=%d meshes=%d root='%s' children=%d" % [path, skels.size(), players.size(), meshes.size(), inst.name, inst.get_child_count()])
	for s in skels:
		print("[probe2]   Skeleton3D path='%s' name='%s' bones=%d" % [str(inst.get_path_to(s)), s.name, (s as Skeleton3D).get_bone_count()])
	for p in players:
		print("[probe2]   AnimationPlayer path='%s' name='%s' clips=%d root_node='%s'" % [str(inst.get_path_to(p)), p.name, (p as AnimationPlayer).get_animation_list().size(), str((p as AnimationPlayer).root_node)])
	inst.queue_free()

func _walk(n: Node, depth: int) -> void:
	var pad := ""
	for i in range(depth):
		pad += "  "
	print("[probe2] TREE %s%s (%s)" % [pad, n.name, n.get_class()])
	for c in n.get_children():
		_walk(c, depth + 1)

func _bonemap_api() -> void:
	print("[probe2] === BoneMap API ===")
	var bm := BoneMap.new()
	print("[probe2] BoneMap class: %s" % bm.get_class())
	for m in bm.get_method_list():
		print("[probe2] BoneMap method: %s" % str(m["name"]))
	print("[probe2] BoneMap properties:")
	for p in bm.get_property_list():
		print("[probe2]   %s (%s)" % [str(p["name"]), str(p["type"])])
	var sp := SkeletonProfileHumanoid.new()
	print("[probe2] SkeletonProfileHumanoid bone_size: %d" % sp.bone_size)
	for i in range(sp.bone_size):
		print("[probe2]   profile bone %d: '%s' parent=%d" % [i, sp.get_bone_name(i), sp.get_bone_parent(i)])

func _pose_compare() -> void:
	print("[probe2] === POSE COMPARE reload ===")
	# (a) weapon GLB own player
	var wpacked: PackedScene = ResourceLoader.load("res://assets/characters/character-weapon-clips.glb") as PackedScene
	var winst: Node = wpacked.instantiate()
	root.add_child(winst)
	var wskel := _find_skel(winst)
	var wplayer := _find_player(winst)
	# (b) main rig
	var mpacked: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var minst: Node = mpacked.instantiate()
	root.add_child(minst)
	var mskel := _find_skel(minst)
	var mplayer := _find_player(minst)
	# Copy reload clip onto main player (paths already SmartRigArmature/Skeleton3D:...; main rig player path-to-skeleton should be same)
	var reload_anim: Animation = wplayer.get_animation("reload")
	print("[probe2] reload keys: hips-pos track0 keys=%d, hips-rot track1 keys=%d" % [reload_anim.track_get_key_count(0), reload_anim.track_get_key_count(1)])
	for k in range(reload_anim.track_get_key_count(0)):
		print("[probe2] reload hips pos key %d t=%.3f v=%s" % [k, reload_anim.track_get_key_time(0, k), str(reload_anim.track_get_key_value(0, k))])
	for k in range(mini(reload_anim.track_get_key_count(1), 5)):
		print("[probe2] reload hips rot key %d t=%.3f v=%s" % [k, reload_anim.track_get_key_time(1, k), str(reload_anim.track_get_key_value(1, k))])
	# Sample a main-rig Idle hips pos for comparison
	var idle_anim: Animation = mplayer.get_animation("Idle")
	print("[probe2] Idle hips pos key0 t=%.3f v=%s rot key0 v=%s" % [idle_anim.track_get_key_time(0, 0), str(idle_anim.track_get_key_value(0, 0)), str(idle_anim.track_get_key_value(1, 0))])
	mplayer.add_animation("weapon__reload", reload_anim.duplicate(true))
	print("[probe2] main player has weapon__reload: %s" % str(mplayer.has_animation("weapon__reload")))
	for t in [0.0, 0.5, 1.0, 1.5, 1.99]:
		# weapon own skeleton
		wplayer.play("reload")
		wplayer.seek(t, true)
		# main rig with copied clip
		mplayer.play("weapon__reload")
		mplayer.seek(t, true)
		print("[probe2] --- t=%.2f ---" % t)
		_print_pose("WEAPON-OWN", wskel, ["spine", "spine.003", "upper_arm.L", "upper_arm.R", "hand.L", "thigh.L", "foot.L"])
		_print_pose("MAIN-RELOAD", mskel, ["mixamorig_Hips", "mixamorig_Spine2", "mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_LeftHand", "mixamorig_LeftUpLeg", "mixamorig_LeftFoot"])
		# Also main rig Idle pose at same t for scale reference
		mplayer.play("Idle")
		mplayer.seek(t, true)
		_print_pose("MAIN-IDLE", mskel, ["mixamorig_Hips", "mixamorig_Spine2", "mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_LeftHand", "mixamorig_LeftUpLeg", "mixamorig_LeftFoot"])
	winst.queue_free()
	minst.queue_free()

func _print_pose(tag: String, skel: Skeleton3D, bones: Array) -> void:
	for b in bones:
		var idx := skel.find_bone(b)
		if idx < 0:
			print("[probe2] %s bone '%s' NOT FOUND" % [tag, b])
			continue
		var g: Transform3D = skel.get_bone_global_pose(idx)
		print("[probe2] %s %-22s origin=%s" % [tag, b, str(g.origin)])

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
