extends SceneTree
## Probe: does the ADS locomotion branch build and blend?
## Builds a CharacterAnimation driver, drives it with a walking movement
## over real frames, turns ADS on/off, and prints the AdsBlend amount +
## AdsLocomotion position.
## NOTE: the ADS lerp uses get_physics_process_delta_time(), which is 0
## in a synchronous _init probe — this probe must run frame-by-frame.
var _driver: CharacterAnimation
var _m: PlayerMovement
var _step := 0
var _results := {}

func _init() -> void:
	var rig_scene: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load("res://assets/characters/extra_library.tres") as AnimationLibrary
	var weapon: AnimationLibrary = ResourceLoader.load("res://assets/characters/weapon_library.tres") as AnimationLibrary
	_driver = CharacterAnimation.new()
	root.add_child(_driver)
	_driver.setup(rig_scene, extra, weapon)
	print("[probe-ads] has_ads=%s" % str(_driver._has_ads))
	_m = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_m.add_child(shape)
	root.add_child(_m)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	floor_shape.shape = box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	_m.move_input = Vector2(0.0, 1.0)

func _process(_delta: float) -> bool:
	_step += 1
	# Step the movement physics manually (the probe scene has no game loop).
	_m._physics_process(1.0 / 60.0)
	_driver.drive(_m)
	if _step == 5:
		_results["hip"] = float(_driver.anim_tree.get("parameters/Alive/AdsBlend/blend_amount"))
		print("[probe-ads] player speed=%.2f hip AdsBlend=%.2f (want 0.00)" % [_m.speed, _results["hip"]])
		_driver.set_ads(true)
	if _step == 20:
		_results["ads"] = float(_driver.anim_tree.get("parameters/Alive/AdsBlend/blend_amount"))
		_results["pos"] = float(_driver.anim_tree.get("parameters/Alive/AdsLocomotion/blend_position"))
		print("[probe-ads] ADS AdsBlend=%.2f (want >0.9) AdsLocomotion pos=%.2f (want ~0.79)" % [_results["ads"], _results["pos"]])
		_driver.set_ads(false)
	if _step == 35:
		_results["off"] = float(_driver.anim_tree.get("parameters/Alive/AdsBlend/blend_amount"))
		print("[probe-ads] ADS off AdsBlend=%.2f (want <0.1)" % _results["off"])
		var ok: bool = _results["hip"] < 0.01 and _results["ads"] > 0.9 and _results["pos"] > 0.7 and _results["off"] < 0.1
		if ok:
			print("[probe-ads] ADS BRANCH OK")
		else:
			print("[probe-ads] FAIL")
		quit(0 if ok else 1)
	return false
