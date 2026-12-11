# STEP 1b: list every track (type + path) for Idle and Reload_full, and count
# distinct bones per animation, to reconcile with the Blender probe (56 bones).
extends SceneTree


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-hands-base.glb", state)
	if err != OK:
		print("STEP1b import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var players: Array = []
	_collect(scene, "AnimationPlayer", players)
	var ap: AnimationPlayer = players[0]
	for anim_name in ["Rig|KDW_DPose_Idle", "Rig|KDW_Reload_full"]:
		var a: Animation = ap.get_animation(anim_name)
		var bones := {}
		print("ANIM %s tracks=%d" % [anim_name, a.get_track_count()])
		for t in a.get_track_count():
			var tp: NodePath = a.track_get_path(t)
			print("  track %d type=%d path=%s" % [t, a.track_get_type(t), str(tp)])
			if tp.get_subname_count() > 0:
				bones[tp.get_subname(0)] = true
		print("  distinct bones: %d" % bones.size())
	quit(0)


func _collect(n: Node, cls: String, out: Array) -> void:
	if n.get_class() == cls:
		out.append(n)
	for c in n.get_children():
		_collect(c, cls, out)
