extends SceneTree
## TEMP probe (anim stream): does Alive -> Dead actually complete on the
## CURRENT tree (SWITCH_MODE_AT_END out of a looping BlendSpace)?
## Prints tree state + hips height for 5 s after play_death().
var _driver: CharacterAnimation
var _skel: Skeleton3D
var _step := 0
var _hips := -1

func _init() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load("res://assets/characters/extra_library.tres") as AnimationLibrary
	var weapon: AnimationLibrary = ResourceLoader.load("res://assets/characters/weapon_library.tres") as AnimationLibrary
	_driver = CharacterAnimation.new()
	root.add_child(_driver)
	_driver.setup(rig_scene, extra, weapon)
	_skel = _driver.skeleton
	_hips = _skel.find_bone("mixamorig_Hips")

func _hips_y() -> float:
	if _hips < 0:
		return -999.0
	return _skel.get_bone_global_pose(_hips).origin.y

func _process(_delta: float) -> bool:
	_step += 1
	if _step == 5:
		print("[probe-death] state=%s hips_y=%.3f (alive, idle)" % [_driver.current_tree_state(), _hips_y()])
	if _step == 10:
		# Drive at walk speed 4.8 via the existing blend param (pre-change
		# code has no drive_remote yet).
		_driver.anim_tree.set("parameters/Alive/Locomotion/blend_position", 4.8)
	if _step == 60:
		print("[probe-death] state=%s blend=%.2f hips_y=%.3f (driving 4.8)" % [_driver.current_tree_state(), _driver.current_blend(), _hips_y()])
		_driver.play_death()
	if _step == 70 or _step == 90 or _step == 120 or _step == 180 or _step == 240 or _step == 300:
		print("[probe-death] t=%.1fs state=%s hips_y=%.3f" % [(_step - 60) / 60.0, _driver.current_tree_state(), _hips_y()])
	if _step >= 300:
		print("[probe-death] DONE final state=%s" % _driver.current_tree_state())
		quit(0)
		return true
	return false
