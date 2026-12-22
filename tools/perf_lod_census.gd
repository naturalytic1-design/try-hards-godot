extends SceneTree
## Draw/LOD census for the AAA perf slice (aaa-perf-lod-pool).
## Headless dummy renderer: counts geometry nodes/surfaces/tris and
## visibility-range settings. NOT device FPS, NOT draw calls on a
## phone — surfaces+MultiMesh groups are the submission proxy.
## Run: godot --headless --path . -s tools/perf_lod_census.gd

func _census(label: String, root: Node) -> void:
	var mi_count := 0
	var mi_surfaces := 0
	var mi_tris := 0
	var mm_count := 0
	var mm_instances := 0
	var mm_tris := 0
	var ranges := {}
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		var key := "%.0f" % gi.visibility_range_end
		ranges[key] = int(ranges.get(key, 0)) + 1
		if gi is MultiMeshInstance3D:
			var mmi := gi as MultiMeshInstance3D
			mm_count += 1
			if mmi.multimesh != null:
				mm_instances += mmi.multimesh.instance_count
				if mmi.multimesh.mesh != null:
					mm_tris += mmi.multimesh.mesh.get_faces().size() / 3 \
						* mmi.multimesh.instance_count
		elif gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			mi_count += 1
			if mi.mesh != null:
				mi_surfaces += mi.mesh.get_surface_count()
				mi_tris += mi.mesh.get_faces().size() / 3
	print("[CENSUS] %s MeshInstance3D=%d surfaces=%d tris=%d MultiMesh=%d instances=%d mm_tris=%d draw_proxy=%d ranges=%s" % [
		label, mi_count, mi_surfaces, mi_tris, mm_count, mm_instances,
		mm_tris, mi_surfaces + mm_count, str(ranges)])

func _init() -> void:
	var pvp := ArenaPvP.build_arena(root)
	_census("ArenaPvP", pvp)
	var names := {}
	for node in pvp.find_children("*", "MeshInstance3D", true, false):
		names[node.name] = int(names.get(node.name, 0)) + 1
	print("[CENSUS] PvP MI names=", names)
	quit(0)
