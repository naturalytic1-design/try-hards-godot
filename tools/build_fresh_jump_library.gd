## build_fresh_jump_library.gd — Patrick-approved fresh base clips
## (Blender-keyed, neutral low-ready, upper-body overrides stay
## separate). Extracts ONLY the named clip from each source GLB
## into assets/characters/fresh_jump_library_ual.res, loaded as
## the "fresh" library by character_animation.gd. Source GLBs
## carry exactly one fresh clip each (originals stripped).
## Run: Godot --headless --path . -s tools/build_fresh_jump_library.gd
extends SceneTree

const OUT := "res://assets/characters/fresh_jump_library_ual.res"
const SOURCES := [
	{"file": "fresh-jump-inplace.glb", "clip": "Jump_InPlace"},
	{"file": "fresh-jump-running.glb", "clip": "Jump_Running"},
	{"file": "fresh-bunny-hop.glb", "clip": "BunnyHop_Sideways"},
	{"file": "fresh-slide.glb", "clip": "Slide_Fresh"},
	{"file": "fresh-sprint.glb", "clip": "Sprint_Fresh", "loop": true},
	{"file": "fresh-tac-sprint.glb", "clip": "TacSprint_Fresh", "loop": true},
	{"file": "fresh-crouch.glb", "clip": "Crouch_Fresh", "loop": true},
	{"file": "fresh-slide-sustain.glb", "clip": "Slide_Sustain_Fresh", "loop": true, "trim": 0.4},
	{"file": "fresh-slide-recover.glb", "clip": "Slide_Recover_Fresh", "trim": 0.4667},
	{"file": "fresh-idle.glb", "clip": "Idle_Fresh", "loop": true},
	{"file": "fresh-dive.glb", "clip": "Dive_Fresh"},
	{"file": "fresh-prone-idle.glb", "clip": "Prone_Idle_Fresh", "loop": true},
	{"file": "fresh-prone-crawl.glb", "clip": "Prone_Crawl_Fresh", "loop": true},
	{"file": "fresh-mantle.glb", "clip": "Mantle_Fresh"},
]

var _exit := 0

func _init() -> void:
	_run()
	quit(_exit)

func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f != null:
			return f
	return null

func _load_glb(path: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("[fresh_jump] GLTF load failed %d %s" % [err, path])
		_exit = 1
		return Node3D.new()
	return doc.generate_scene(state)

func _run() -> void:
	var lib := AnimationLibrary.new()
	# Main rig skeleton path for track rewriting.
	var main_inst: Node = _load_glb("res://assets/characters/character-ual-standard.glb")
	var main_player := _find(main_inst, "AnimationPlayer") as AnimationPlayer
	var main_skel := _find(main_inst, "Skeleton3D") as Skeleton3D
	var main_bones := {}
	for i in main_skel.get_bone_count():
		main_bones[main_skel.get_bone_name(i)] = true
	var skel_path := main_player.get_node(main_player.root_node).get_path_to(main_skel)
	print("[fresh_jump] main rig bones=%d skel_path=%s" % [main_bones.size(), skel_path])
	for src in SOURCES:
		var path := "res://assets/characters/" + str(src["file"])
		if not FileAccess.file_exists(path):
			push_error("[fresh_jump] MISSING " + path)
			_exit = 1
			continue
		var inst: Node = _load_glb(path)
		var player := _find(inst, "AnimationPlayer") as AnimationPlayer
		var names := player.get_animation_list()
		print("[fresh_jump] %s clips=%s" % [src["file"], str(names)])
		if names.size() != 1 or names[0] != str(src["clip"]):
			push_error("[fresh_jump] %s must carry exactly [%s]" % [src["file"], src["clip"]])
			_exit = 1
			continue
		var anim: Animation = player.get_animation(names[0]).duplicate(true)
		var dropped := 0
		for t in range(anim.get_track_count() - 1, -1, -1):
			var p: NodePath = anim.track_get_path(t)
			if p.get_subname_count() > 0:
				if not main_bones.has(p.get_subname(0)):
					anim.remove_track(t)
					dropped += 1
				elif str(p.get_concatenated_names()) != str(skel_path):
					anim.track_set_path(t, NodePath(
						str(skel_path) + ":" + str(p.get_concatenated_subnames())))
		# Segment exports (slide sustain/recover) keep their
		# source start offset; shift keys to t=0.
		var t0 := float(src.get("trim", 0.0))
		if t0 > 0.001:
			for t in anim.get_track_count():
				for k in range(anim.track_get_key_count(t) - 1, -1, -1):
					if anim.track_get_key_time(t, k) < t0 - 0.001:
						anim.track_remove_key(t, k)
				for k in anim.track_get_key_count(t):
					anim.track_set_key_time(t, k, maxf(anim.track_get_key_time(t, k) - t0, 0.0))
			anim.length -= t0
		anim.loop_mode = Animation.LOOP_LINEAR if bool(src.get("loop", false)) else Animation.LOOP_NONE
		lib.add_animation(str(src["clip"]), anim)
		print("[fresh_jump] %s len=%.3fs tracks=%d dropped=%d" % [
			src["clip"], anim.length, anim.get_track_count(), dropped])
		inst.queue_free()
	main_inst.queue_free()
	if _exit != 0:
		return
	var err := ResourceSaver.save(lib, OUT)
	if err != OK:
		push_error("[fresh_jump] save failed %d" % err)
		_exit = 1
		return
	print("[fresh_jump] saved %s clips=%s" % [OUT, str(lib.get_animation_list())])
