extends SceneTree
## Verify Blender-authored pose export in Godot: GLB actions/bones
## + pose JSON loading in the rig. Godot is verification source.
## Run: xvfb-run godot --path . --script tools/fpv_pose_export_probe.gd

func _init() -> void:
	var scene: Node3D = TryHardsViewmodel.load_glb_scene(
		"res://assets/viewmodel/fpv-arms-poses.glb")
	print("POSE GLB scene=", scene)
	if scene != null:
		get_root().add_child(scene)
		var skel := _find(scene, "Skeleton3D") as Skeleton3D
		print("POSE GLB skeleton bones=", skel.get_bone_count() if skel else -1)
		var player := _find(scene, "AnimationPlayer") as AnimationPlayer
		if player != null:
			print("POSE GLB animations=", player.get_animation_list())
			for anim_name in player.get_animation_list():
				var anim := player.get_animation(anim_name)
				print("  ", anim_name, " length=", anim.length, " tracks=", anim.get_track_count())
		else:
			print("POSE GLB no AnimationPlayer")
	var rig := TryHardsFpvBsRig.new()
	get_root().add_child(rig)
	await process_frame
	await process_frame
	print("RIG pose_data_loaded=", rig.pose_data_loaded,
		" interactions=", rig.pose_data.get("interactions", {}).keys() if rig.pose_data_loaded else [])
	print("RIG anatomy=", rig.anatomy_metrics())
	quit(0 if rig.pose_data_loaded else 1)


func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var f := _find(c, cls)
		if f != null:
			return f
	return null
