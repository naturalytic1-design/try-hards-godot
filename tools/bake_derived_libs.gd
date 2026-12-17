## Bake derived grip-pose libraries to .res (loading-screen pass,
## Patrick 2026-12-17). Run headless:
##   godot --headless --path . -s tools/bake_derived_libs.gd
## Builds one CharacterAnimation (runtime CCD solve), then saves every
## cached derived library so phone startup loads instead of solving.
extends SceneTree

func _init() -> void:
	var anim := CharacterAnimation.new()
	root.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = load("res://assets/characters/ual_library.res")
	anim.setup(rig_scene, extra, null)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(CharacterAnimation.DERIVED_LIB_DIR))
	var cache: Dictionary = CharacterAnimation._derived_lib_cache
	print("[bake] derived libraries: ", cache.keys())
	for key in cache.keys():
		var lib: AnimationLibrary = cache[key]
		var path := CharacterAnimation.derived_lib_path(String(key))
		var err := ResourceSaver.save(lib, path)
		print("[bake] %s -> %s clips=%d err=%s" % [key, path, lib.get_animation_list().size(), err])
		if err != OK:
			quit(1)
			return
	quit(0)
