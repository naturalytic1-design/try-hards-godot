extends SceneTree
# Probe: dump main rig + weapon GLB skeletons and weapon clip tracks.
func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	_dump("MAIN", "res://assets/characters/character-cinevva-wz-adjusted.glb")
	_dump("WEAPON", "res://assets/characters/character-weapon-clips.glb")
	return 0

func _dump(tag: String, path: String) -> void:
	var packed: PackedScene = ResourceLoader.load(path) as PackedScene
	if packed == null:
		push_error("[probe-weapon] cannot load %s" % path)
		return
	var inst: Node = packed.instantiate()
	var skel := _find_skel(inst)
	var player := _find_player(inst)
	print("[probe-weapon] === %s %s ===" % [tag, path])
	if skel == null:
		print("[probe-weapon] %s: NO Skeleton3D" % tag)
	else:
		print("[probe-weapon] %s skeleton '%s' bones=%d" % [tag, skel.name, skel.get_bone_count()])
		for i in range(skel.get_bone_count()):
			var rest: Transform3D = skel.get_bone_rest(i)
			print("[probe-weapon] %s bone %d parent=%d name='%s' rest_origin=%s rest_basis=%s" % [tag, i, skel.get_bone_parent(i), skel.get_bone_name(i), str(rest.origin), str(rest.basis)])
	if player == null:
		print("[probe-weapon] %s: NO AnimationPlayer" % tag)
	else:
		print("[probe-weapon] %s player clips=%d: %s" % [tag, player.get_animation_list().size(), ", ".join(player.get_animation_list())])
		for clip_name in player.get_animation_list():
			var anim: Animation = player.get_animation(clip_name)
			print("[probe-weapon] %s clip '%s' len=%.2f tracks=%d loop=%s" % [tag, clip_name, anim.length, anim.get_track_count(), str(anim.loop_mode)])
			for t in range(anim.get_track_count()):
				var p: NodePath = anim.track_get_path(t)
				print("[probe-weapon] %s clip '%s' track %d type=%d path='%s'" % [tag, clip_name, t, anim.track_get_type(t), str(p)])
	inst.queue_free()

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
