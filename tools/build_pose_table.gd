## Regenerate resources/viewmodel_pose_table.tres from
## ViewmodelPoseTable.default_poses() (the approved pose values).
## Run: godot --headless --path . -s tools/build_pose_table.gd
extends SceneTree
func _init() -> void:
	var script: GDScript = load("res://scripts/viewmodel_pose_table.gd")
	var table: Resource = script.new()
	table.poses = script.default_poses()
	var err: Error = ResourceSaver.save(table, "res://resources/viewmodel_pose_table.tres")
	print("[POSE TABLE] save err=", err, " poses=", table.poses.keys())
	quit(0 if err == OK else 1)
