extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## WZ pack inventory: every AnimationLibrary actually loaded by
## CharacterAnimation on the UAL rig — clip, duration, tracks, loop.
## Run: godot --headless --path . -s tools/wz_inventory.gd </dev/null

func _init() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	var anim := CharacterAnimation.new()
	root.add_child(anim)
	anim.setup(rig_scene, extra, null)
	var player: AnimationPlayer = anim.anim_player
	var libs := player.get_animation_library_list()
	libs.sort()
	for lib_name in libs:
		var lib := player.get_animation_library(lib_name)
		var names := lib.get_animation_list()
		names.sort()
		print("LIBRARY %s (%d clips)" % [lib_name if lib_name != "" else "(rig)", names.size()])
		for n in names:
			var a := lib.get_animation(n)
			var loop := "none"
			if a.loop_mode == Animation.LOOP_LINEAR:
				loop = "linear"
			elif a.loop_mode == Animation.LOOP_PINGPONG:
				loop = "pingpong"
			print("  %s | %.3fs | %d tracks | loop=%s" % [n, a.length, a.get_track_count(), loop])
	quit(0)
