## downtown-skyline-dec23: Quaternius MegaKit north skyline on
## map 1 only, one merged draw, inside the stored budget
## (27 -> 28 surfaces cap, <120k stored tris).
extends GutTest

func after_each() -> void:
	ArenaNeon.active_def = {}

func _measure(map_id: int) -> Dictionary:
	var arena := ArenaNeon.new()
	if map_id == 1:
		arena.map_def = MapCatalog.def(MapCatalog.MapId.DRY_DOCK)
	add_child_autofree(arena)
	arena.build()
	var surfaces := 0
	var tris := 0
	var skyline_tris := 0
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		surfaces += mi.mesh.get_surface_count()
		var t := int(mi.mesh.get_faces().size() / 3.0)
		tris += t
		var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if mat != null and mat == ArenaNeon._skyline_mat():
			skyline_tris += t
			assert_eq(mi.cast_shadow,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"skyline cast OFF (baked sun)")
	return {"surfaces": surfaces, "tris": tris,
		"skyline_tris": skyline_tris}

func test_skyline_map1_budget() -> void:
	var m := _measure(0)
	print("[SKYLINE] map1 surfaces=%d tris=%d skyline=%d" % [
		m.surfaces, m.tris, m.skyline_tris])
	assert_lte(m.surfaces, 28, "stored surfaces at cap")
	assert_lt(m.tris, 120000, "stored tris under cap")
	assert_between(m.skyline_tris, 4000, 6000,
		"skyline merged into one ~5k-tri draw")

func test_skyline_absent_dry_dock() -> void:
	var m := _measure(1)
	print("[SKYLINE] dock surfaces=%d tris=%d skyline=%d" % [
		m.surfaces, m.tris, m.skyline_tris])
	assert_eq(m.skyline_tris, 0, "skyline is map 1 only")
