# List, per animation, which node paths each track animates (to test whether
# the clips bake the IK solution into the hand/arm bones, or only move the
# IK controls + gun bones and rely on runtime IK).
extends SceneTree


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-hands-fixed.glb", state)
	if err != OK:
		print("TRACKS import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	for anim_name in player.get_animation_list():
		var anim: Animation = player.get_animation(anim_name)
		var paths: Array = []
		for ti in anim.get_track_count():
			paths.append(String(anim.track_get_path(ti)))
		print("ANIM %s tracks=%d" % [anim_name, anim.get_track_count()])
		for p in paths:
			print("  TRACK %s" % p)
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null
