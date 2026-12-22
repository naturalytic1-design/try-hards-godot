## Edge prop density (texprops-props, 2026-12-22): real CC0 props
## (Zombie Quarantine Streets, CC0 1.0) + procedural pallet/tire
## stacks hug walls on both maps. They must fold into the existing
## merged draws (+0) and stay a small tri delta. Baselines measured
## on main a93c147 before the pass: map 1 = 14 meshes (13 merged
## draws + BakedLighting) / 122,628 tris; Dry Dock = 15 meshes
## (14 draws + BakedLighting) / 71,257 tris. Ceilings below are
## baseline draws exactly and baseline tris + 4,000.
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
	assert_lte(_map1[0], 14, "map1 meshes %d (baseline 14, +0 draws)" % _map1[0])
	assert_lt(_map1[1], 126628, "map1 tris %d (baseline 122628 + <4000)" % _map1[1])

func test_edge_props_add_no_draws_dry_dock() -> void:
	print("[PROPS] drydock meshes=%d tris=%d" % [_dock[0], _dock[1]])
	assert_lte(_dock[0], 15, "drydock meshes %d (baseline 15, +0 draws)" % _dock[0])
	assert_lt(_dock[1], 75257, "drydock tris %d (baseline 71257 + <4000)" % _dock[1])
