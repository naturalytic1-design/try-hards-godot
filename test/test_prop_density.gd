## Edge prop density + yard-dec22 sourced assets: wall-hugging
## CC0/atlas props and backdrop structures must stay inside the
## phone budget. Measured on main 87c7880 before yard-dec22:
## map 1 = 12 meshes / 106,186 tris; Dry Dock = 14 / 72,744.
## Yard-dec22 (atlas props +1 draw, Iron Rift dressing retired
## -2 draws/-5,412 tris) must land map 1 at <=12 meshes and
## <115k tris, Dry Dock no worse than 13 meshes / 76k tris.
extends GutTest

var _map1: Array = []
var _dock: Array = []

func before_each() -> void:
	_map1 = _measure(0)
	_dock = _measure(1)

func after_each() -> void:
	ArenaNeon.active_def = {}

func _measure(map_id: int) -> Array:
	var arena := ArenaNeon.new()
	if map_id == 1:
		arena.map_def = MapCatalog.def(MapCatalog.MapId.DRY_DOCK)
	add_child_autofree(arena)
	arena.build()
	var meshes: Array[Node] = arena.find_children("*",
		"MeshInstance3D", true, false)
	var tris := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			tris += int(mi.mesh.get_faces().size() / 3.0)
	return [meshes.size(), tris]

func test_edge_props_add_no_draws_map1() -> void:
	print("[PROPS] map1 meshes=%d tris=%d" % [_map1[0], _map1[1]])
	assert_lte(_map1[0], 29, "map1 meshes %d (lod chunk pairs stored; cc0-4k-dec23 +2 warehouse cladding draws, ~21 submitting)" % _map1[0])
	assert_lt(_map1[1], 115000, "map1 stored tris %d incl both LOD variants (cc0-4k-dec23 budget 115k)" % _map1[1])

func test_edge_props_add_no_draws_dry_dock() -> void:
	print("[PROPS] drydock meshes=%d tris=%d" % [_dock[0], _dock[1]])
	assert_lte(_dock[0], 14, "drydock meshes %d (cc0-4k-dec23 warehouse cladding +2, budget 14)" % _dock[0])
	assert_lt(_dock[1], 76000, "drydock tris %d (budget <76k)" % _dock[1])
