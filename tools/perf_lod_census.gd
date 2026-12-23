extends Node3D
## Draw/LOD census for the AAA perf slice (aaa-perf-lod-pool).
## Headless dummy renderer: counts geometry nodes/surfaces/tris and
## visibility-range settings. NOT device FPS, NOT draw calls on a
## phone — surfaces+MultiMesh groups are the submission proxy.
## Run: godot --headless --path . res://tools/perf_lod_census.tscn
## (scene, not -s: ArenaNeon references the AudioManager autoload,
## whose global identifier does not resolve in SceneTree-script mode)
##
## lod-sharpen-dec23: also censuses both ArenaNeon maps and, for
## fixed camera spots, the SUBMITTING tris/draws under the chunked
## container LOD pairs (GraphicsAAA.lod_role_submits mirror; fade
## band counts both variants). Stored tris include both LOD
## variants — submitting tris are the per-frame number.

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

const CAM_SPOTS := [
	["spawn_east", Vector3(25.5, 1.7, 0.0)],
	["centre", Vector3(0.0, 1.7, 0.0)],
	["spawn_west", Vector3(-25.5, 1.7, 6.0)],
	["overview", Vector3(-30.0, 17.0, 24.0)],
]

func _arena_census(label: String, def: Dictionary) -> void:
	var arena := ArenaNeon.build_arena(self, def)
	var draws := 0
	var stored := 0
	var lod_near_tris := 0
	var lod_far_tris := 0
	var lod_chunks := {}
	var rows: Array = []
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var tris := mi.mesh.get_faces().size() / 3
		draws += mi.mesh.get_surface_count()
		stored += tris
		var role := String(mi.get_meta("lod_role", ""))
		if role == "near":
			lod_near_tris += tris
			lod_chunks[String(mi.get_meta("lod_chunk", ""))] = true
		elif role == "far":
			lod_far_tris += tris
		rows.append([mi, tris, role])
	print("[CENSUS] %s draws=%d stored_tris=%d lod_chunks=%d lod_near_tris=%d lod_far_tris=%d" % [
		label, draws, stored, lod_chunks.size(), lod_near_tris, lod_far_tris])
	for spot in CAM_SPOTS:
		var cam: Vector3 = spot[1]
		var sub_draws := 0
		var sub_tris := 0
		for row in rows:
			var mi: MeshInstance3D = row[0]
			if row[2] != "" and not GraphicsAAA.lod_role_submits(
					row[2], AABB(mi.position + mi.get_aabb().position,
						mi.get_aabb().size), cam):
				continue
			sub_draws += mi.mesh.get_surface_count()
			sub_tris += int(row[1])
		print("[CENSUS] %s cam=%s submitting_draws=%d submitting_tris=%d" % [
			label, spot[0], sub_draws, sub_tris])
	arena.free()

func _ready() -> void:
	_arena_census("ArenaNeon-yard", MapCatalog.def(0))
	_arena_census("ArenaNeon-dock", MapCatalog.def(1))
	var pvp := ArenaPvP.build_arena(self)
	_census("ArenaPvP", pvp)
	var names := {}
	for node in pvp.find_children("*", "MeshInstance3D", true, false):
		names[node.name] = int(names.get(node.name, 0)) + 1
	print("[CENSUS] PvP MI names=", names)
	get_tree().quit(0)
