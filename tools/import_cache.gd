extends SceneTree
# Regenerate the editor import cache (.scn + .md5 + .import) for GLBs the
# headless editor will not import on its own. The cache naming is the
# editor's own: <file>-<md5(res_path)>.scn  (verified against the existing
# character-weapon-clips cache entry). The .scn is generated with
# GLTFDocument, the same parser the editor's scene importer uses.
const PARAMS := """nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
mesh_library/use_node_names_as_mesh_names=false
array_mesh/deduplicate_surfaces=true
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=true
nodes/use_node_type_suffixes=true
meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=1
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=true
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={}
gltf/naming_version=2
gltf/embedded_image_handling=1
gltf/texture_map_mode=1
"""

func _init() -> void:
	_import_glb("res://assets/characters/character-weapon-clips.glb")
	_import_glb("res://assets/weapons/mega-ak-wood-stock-rifle.glb")
	quit(0)

func _import_glb(res_path: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(res_path, state)
	if err != OK:
		print("[import-cache] FAIL append ", res_path, " err=", err)
		return
	var scene: Node = doc.generate_scene(state)
	var packed := PackedScene.new()
	var perr := packed.pack(scene)
	if perr != OK:
		print("[import-cache] FAIL pack ", res_path, " err=", perr)
		return
	var base: String = res_path.get_file()
	var h: String = res_path.md5_text()
	var scn_path: String = "res://.godot/imported/%s-%s.scn" % [base, h]
	var serr := ResourceSaver.save(packed, scn_path)
	var src_md5: String = FileAccess.get_md5(res_path)
	var dest_md5: String = FileAccess.get_md5(scn_path)
	var mf := FileAccess.open("res://.godot/imported/%s-%s.md5" % [base, h], FileAccess.WRITE)
	mf.store_string("source_md5=\"%s\"\ndest_md5=\"%s\"\n" % [src_md5, dest_md5])
	mf.close()
	# .import file (create only if missing; the weapon-clips one already exists)
	var import_path: String = res_path + ".import"
	if not FileAccess.file_exists(import_path):
		var uid_txt: String = ResourceUID.id_to_text(ResourceUID.create_id())
		var content: String = "[remap]\n\nimporter=\"scene\"\nimporter_version=1\ntype=\"PackedScene\"\nuid=\"%s\"\npath=\"%s\"\n\n[deps]\n\nsource_file=\"%s\"\ndest_files=[\"%s\"]\n\n[params]\n\n%s" % [uid_txt, scn_path, res_path, scn_path, PARAMS]
		var f := FileAccess.open(import_path, FileAccess.WRITE)
		f.store_string(content)
		f.close()
		print("[import-cache] wrote ", import_path, " uid=", uid_txt)
	print("[import-cache] %s -> %s save_err=%d src_md5=%s dest_md5=%s" % [res_path, scn_path, serr, src_md5, dest_md5])
