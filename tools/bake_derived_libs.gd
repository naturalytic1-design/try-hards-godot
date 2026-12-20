## Bake derived grip-pose libraries (loading-screen pass,
## Patrick 2026-12-17). Run headless:
##   godot --headless --path . -s tools/bake_derived_libs.gd
## Builds one CharacterAnimation (runtime CCD solve), then saves
## every cached derived library into the derived shared container
## (mech-animlib consolidation) so phone startup loads instead of
## solving. Keys not rebuilt this run are carried over from the
## existing container.
extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

func _init() -> void:
	var anim := CharacterAnimation.new()
	root.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra := SharedAnimLibraries.shared_library("extra")
	anim.setup(rig_scene, extra, null)
	var cache: Dictionary = CharacterAnimation._derived_lib_cache
	print("[bake] derived libraries: ", cache.keys())
	var container := SharedAnimLibraries.new()
	if ResourceLoader.exists(SharedAnimLibraries.DERIVED_PATH):
		var existing := ResourceLoader.load(SharedAnimLibraries.DERIVED_PATH,
			"", ResourceLoader.CACHE_MODE_IGNORE) as SharedAnimLibraries
		if existing != null:
			for key in existing.libraries.keys():
				container.libraries[key] = existing.libraries[key]
	for key in cache.keys():
		var lib: AnimationLibrary = cache[key]
		# Deep-duplicate so the container embeds the clips instead
		# of referencing the runtime/shared instances.
		var copy := lib.duplicate(true) as AnimationLibrary
		copy.resource_path = ""
		for clip_name in copy.get_animation_list():
			copy.get_animation(clip_name).resource_path = ""
		container.libraries[key] = copy
		print("[bake] %s clips=%d" % [key, copy.get_animation_list().size()])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(
		SharedAnimLibraries.DERIVED_PATH.get_base_dir()))
	var err := ResourceSaver.save(container, SharedAnimLibraries.DERIVED_PATH)
	print("[bake] -> %s err=%s" % [SharedAnimLibraries.DERIVED_PATH, err])
	quit(0 if err == OK else 1)
