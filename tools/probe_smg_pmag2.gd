# Probe: which clips animate Pmag / Pmag_2, and which mesh nodes are
# skinned to the Pmag_2 bone (the spare mag that dangles at idle).
extends SceneTree


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-fps-animations.glb", state)
	if err != OK:
		print("PMAG import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	print("PMAG bones: Pmag=%d Pmag_2=%d" % [skel.find_bone("Pmag_061"), skel.find_bone("Pmag_2_062")])
	for anim_name in player.get_animation_list():
		var anim: Animation = player.get_animation(anim_name)
		var pmag := 0
		var pmag2 := 0
		var pmag2_types: Array = []
		for ti in anim.get_track_count():
			var p := String(anim.track_get_path(ti))
			if p.contains("Pmag_2"):
				pmag2 += 1
				pmag2_types.append("%s:%s" % [anim.track_get_type(ti), p])
			elif p.contains("Pmag"):
				pmag += 1
		print("PMAG ANIM %s tracks=%d Pmag=%d Pmag_2=%d" % [anim_name, anim.get_track_count(), pmag, pmag2])
		for t in pmag2_types:
			print("  PMAG2 TRACK %s" % t)
	# Which mesh instances are skinned to the Pmag_2 bone?
	var pmag2_idx: int = skel.find_bone("Pmag_2_062")
	_dump_mesh_binds(scene, skel, pmag2_idx)
	quit(0)


func _dump_mesh_binds(n: Node, skel: Skeleton3D, pmag2_idx: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.skin != null:
			var binds: Array = []
			for b in mi.skin.get_bind_count():
				if mi.skin.get_bind_bone(b) == pmag2_idx:
					binds.append(b)
			if not binds.is_empty():
				print("PMAG mesh %s skin binds to Pmag_2: %s visible=%s" % [n.name, str(binds), str(mi.visible)])
	# Also print any node whose name mentions Pmag.
	if String(n.name).contains("Pmag"):
		print("PMAG node %s class=%s parent=%s" % [n.name, n.get_class(), n.get_parent().name if n.get_parent() != null else "?"])
	for c in n.get_children():
		_dump_mesh_binds(c, skel, pmag2_idx)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null
