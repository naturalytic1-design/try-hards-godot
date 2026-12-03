extends SceneTree
## Probe: do the driver's weapon OneShots (Fire / Reload / ReloadRifle /
## Swap / Knife / Grenade) actually fire on the rig without errors?
## Builds a CharacterAnimation driver headlessly, requests each OneShot on
## a real process frame, and prints whether it went active.
## NOTE: AnimationTree.advance() does NOT process OneShot requests (it
## only advances animation time) — the request is consumed on the next
## real _process frame, so this probe must run frame-by-frame. A first
## version using advance() falsely reported every shot inactive.
var _driver: CharacterAnimation
var _tree: AnimationTree
var _step := 0
var _shot_index := -1
var _results := {}
var _shots := [
	["Fire", "play_fire", "parameters/Alive/FireShot/active"],
	["Reload(pistol)", "play_reload_pistol", "parameters/Alive/ReloadShot/active"],
	["Reload(rifle)", "play_reload_rifle", "parameters/Alive/ReloadRifleShot/active"],
	["Swap", "play_swap", "parameters/Alive/SwapShot/active"],
	["Knife", "play_knife", "parameters/Alive/KnifeShot/active"],
	["Grenade", "play_grenade", "parameters/Alive/GrenadeShot/active"],
]

func _init() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load("res://assets/characters/extra_library.tres") as AnimationLibrary
	var weapon: AnimationLibrary = ResourceLoader.load("res://assets/characters/weapon_library.tres") as AnimationLibrary
	_driver = CharacterAnimation.new()
	root.add_child(_driver)
	_driver.setup(rig_scene, extra, weapon)
	_tree = _driver.anim_tree

func _process(_delta: float) -> bool:
	_step += 1
	if _step < 5:
		return false # let the tree leave Start (AUTO) and settle in Alive
	if _shot_index == -1:
		_shot_index = 0
		print("[probe-oneshots] tree state: %s" % _driver.current_tree_state())
		_fire_current()
		return false
	# One frame after the request: read active, then let the shot finish.
	var label: String = _shots[_shot_index][0]
	var param: String = _shots[_shot_index][2]
	var active: bool = bool(_tree.get(param))
	_results[label] = active
	print("[probe-oneshots] %s active=%s" % [label, str(active)])
	_shot_index += 1
	if _shot_index >= _shots.size():
		var ok := true
		for key in _results:
			if not _results[key]:
				ok = false
		if ok:
			print("[probe-oneshots] ALL ONESHOTS FIRED")
		else:
			print("[probe-oneshots] FAIL: at least one OneShot never went active")
		quit(0 if ok else 1)
		return false
	_fire_current()
	return false

func _fire_current() -> void:
	var call: String = _shots[_shot_index][1]
	match call:
		"play_fire":
			_driver.play_fire()
		"play_reload_pistol":
			_driver.play_reload(false)
		"play_reload_rifle":
			_driver.play_reload(true)
		"play_swap":
			_driver.play_swap()
		"play_knife":
			_driver.play_knife()
		"play_grenade":
			_driver.play_grenade()
