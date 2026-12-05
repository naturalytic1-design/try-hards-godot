## Art asset tests — every sourced model exists, loads, and is mobile-sized.
## Run headless:
##   godot --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
##     -gjunit_xml_file=res://test/junit.xml -gexit
extends GutTest

const MODELS := {
	"rifle": "res://assets/weapons/rifle-quaternius-zombie.glb",
	"pistol": "res://assets/weapons/pistol-kenney.glb",
	"crate": "res://assets/props/kenney-platformer-kit/crate-strong.glb",
	"barrel": "res://assets/props/kenney-survival-kit/barrel.glb",
	"barrier": "res://assets/props/kenney-city-kit-roads/construction-barrier.glb",
	"tower": "res://assets/props/kenney-pirate-kit/tower-complete-small.glb",
}

# Triangle budgets: gun under 5k, props under 1k (see ART_NOTES.md).
const TRI_BUDGET := {
	"rifle": 5000,
	"pistol": 5000,
	"crate": 1000,
	"barrel": 1000,
	"barrier": 1000,
	"tower": 1000,
}

# The Kenney props reference their pack atlas by relative URI; the
# atlas must exist beside the GLB or the model loads untextured.
const ATLAS_PATHS := {
	"crate": "res://assets/props/kenney-platformer-kit/Textures/colormap.png",
	"barrel": "res://assets/props/kenney-survival-kit/Textures/colormap.png",
	"barrier": "res://assets/props/kenney-city-kit-roads/Textures/colormap.png",
	"tower": "res://assets/props/kenney-pirate-kit/Textures/colormap.png",
}


func _mesh_tris(mesh: Mesh) -> int:
	var total := 0
	for s in range(mesh.get_surface_count()):
		var arr: Array = mesh.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var vtx: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if idx != null and not idx.is_empty():
			total += idx.size() / 3
		elif vtx != null and not vtx.is_empty():
			total += vtx.size() / 3
	return total


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		_collect_meshes(c, out)


func test_every_model_exists_and_loads() -> void:
	for model_name in MODELS:
		var path: String = MODELS[model_name]
		assert_true(ResourceLoader.exists(path), "%s exists: %s" % [model_name, path])
		var packed: PackedScene = load(path) as PackedScene
		assert_not_null(packed, "%s loads as PackedScene" % model_name)
		if packed == null:
			continue
		var inst: Node = packed.instantiate()
		assert_not_null(inst, "%s instantiates" % model_name)
		add_child_autofree(inst)
		var meshes: Array[MeshInstance3D] = []
		_collect_meshes(inst, meshes)
		assert_true(not meshes.is_empty(), "%s has at least one mesh" % model_name)
		var tris := 0
		for mi in meshes:
			if mi.mesh != null:
				tris += _mesh_tris(mi.mesh)
		assert_true(tris > 0, "%s has triangles (%d)" % [model_name, tris])
		assert_true(tris <= TRI_BUDGET[model_name],
			"%s within tri budget: %d <= %d" % [model_name, tris, TRI_BUDGET[model_name]])


func test_kenney_prop_atlases_exist() -> void:
	for model_name in ATLAS_PATHS:
		assert_true(ResourceLoader.exists(ATLAS_PATHS[model_name]),
			"%s atlas exists: %s" % [model_name, ATLAS_PATHS[model_name]])


func test_rifle_embedded_texture_exists() -> void:
	# The importer extracts the rifle's embedded atlas to this PNG;
	# the model loads untextured without it.
	assert_true(ResourceLoader.exists("res://assets/weapons/rifle-quaternius-zombie_0.png"),
		"rifle atlas texture exists")
