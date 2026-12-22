extends Node3D
## AAA graphics Dec22 before/after: same 3 cameras, High tier,
## census of merged draws/tris. Args: -- <label>  (before|after)
## Saves res://out/aaa-graphics-dec22/<label>_<view>.png
const VIEWS := {
	"lane": [Vector3(-19.0, 2.4, 8.5), Vector3(8.0, 1.0, -3.0)],
	"containers": [Vector3(-14.0, 1.7, -10.0), Vector3(6.0, 2.2, 4.0)],
	"overhead": [Vector3(-24.0, 17.0, 20.0), Vector3(4.0, 0.0, -2.0)],
}

func _ready() -> void:
	var label := "after"
	for a in OS.get_cmdline_user_args():
		label = a
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/aaa-graphics-dec22"))
	add_child(GraphicsAAA.make_world_environment())
	var arena := ArenaNeon.build_arena(self)
	GraphicsAAA.apply_level(1) # Medium: phone tier; High SSAO on llvmpipe is minutes/frame
	# Census: every MeshInstance3D surface = draw proxy, tris summed.
	var draws := 0
	var tris := 0
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		for surf in mi.mesh.get_surface_count():
			draws += 1
			var arrays := mi.mesh.surface_get_arrays(surf)
			var idx = arrays[Mesh.ARRAY_INDEX]
			var verts = arrays[Mesh.ARRAY_VERTEX]
			tris += ((idx.size() if idx != null and not idx.is_empty() else verts.size()) / 3)
	print("AAA_DEC22_CENSUS label=", label, " mesh_surfaces=", draws,
		" tris=", tris)
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	for view in VIEWS:
		cam.position = VIEWS[view][0]
		cam.look_at(VIEWS[view][1], Vector3.UP)
		for i in 5:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://out/aaa-graphics-dec22/%s_%s.png" % [label, view])
		print("AAA_DEC22_CAPTURE ", label, " ", view, " ", img.get_size(),
			" draw_calls=", Performance.get_monitor(
				Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" prims=", Performance.get_monitor(
				Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
