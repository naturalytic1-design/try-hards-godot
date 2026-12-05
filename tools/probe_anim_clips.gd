extends SceneTree
## TEMP probe (anim stream): hips-height profile of candidate state clips,
## to pick ones whose pose is distinct from the first frame (no slow rise
## before the fall, no standing-height slide).
## Plays each clip on the rig's AnimationPlayer and samples hips Y.
var _player: AnimationPlayer
var _skel: Skeleton3D
var _hips := -1
var _step := 0
var _clips: Array = []
var _ci := -1
var _min_y := 999.0
var _max_y := -999.0
var _first_y := 0.0
var _last_y := 0.0
var _clip_start_step := 0

func _init() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load("res://assets/characters/extra_library.tres") as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	root.add_child(inst)
	_skel = _find(inst, "Skeleton3D") as Skeleton3D
	_player = _find(inst, "AnimationPlayer") as AnimationPlayer
	_player.add_animation_library("extra", extra)
	_hips = _skel.find_bone("mixamorig_Hips")
	_clips = ["Dead", "extra/death", "Jump", "extra/jump", "Slide", "extra/slide", "Crouch Forward", "extra/crouch_walk", "Crouch Idle", "Idle", "Walking", "Sprint", "extra/sprint"]

func _find(node: Node, cls: String) -> Node:
	if node.get_class() == cls:
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f != null:
			return f
	return null

func _start_next() -> void:
	_ci += 1
	if _ci >= _clips.size():
		print("[probe-clips] DONE")
		quit(0)
		return
	var name: String = _clips[_ci]
	if not _player.has_animation(name):
		print("[probe-clips] %s: MISSING" % name)
		_start_next()
		return
	_min_y = 999.0
	_max_y = -999.0
	_clip_start_step = _step
	_player.play(name)
	_first_y = _skel.get_bone_global_pose(_hips).origin.y

func _process(_delta: float) -> bool:
	_step += 1
	if _ci == -1:
		_start_next()
		return false
	var name: String = _clips[_ci]
	var y: float = _skel.get_bone_global_pose(_hips).origin.y
	_min_y = minf(_min_y, y)
	_max_y = maxf(_max_y, y)
	_last_y = y
	# Clip done when the player stops advancing (non-looping) or 4 s pass.
	var done := false
	if not _player.is_playing():
		done = true
	elif _step - _clip_start_step > 240:
		done = true
	if done:
		var anim: Animation = _player.get_animation(name)
		print("[probe-clips] %-20s len=%.2f loop=%d hips first=%.2f min=%.2f max=%.2f last=%.2f" % [name, anim.length, anim.loop_mode, _first_y, _min_y, _max_y, _last_y])
		_start_next()
	return false
