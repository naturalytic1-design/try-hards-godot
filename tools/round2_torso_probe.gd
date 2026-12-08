extends Node3D
## ROUND 2 torso probe (Lead): measure the grey vest blob + hands + muzzle
## line at a given HIP_POS, to decide D2's proposed HIP_POS y -0.22 -> -0.37.
## Builds the shipped player + arena + viewmodel (same setup as the D2
## probes), settles idle, captures the viewport texture, and prints:
##   - vest pixels in the bottom-centre box + topmost vest row (1080-normalised)
##   - hand marker fracs from vm.hand_screen_fracs (must stay 0.04..0.96)
##   - muzzle tip screen position vs screen centre (crosshair), 720p-scaled
## Run: xvfb-run -a godot --path . res://tools/round2_torso_probe.tscn -- --torso-tag=hip022
## (tag selects the output PNG name only; HIP_POS is a code constant — the
## -0.37 run uses a temporary edit of scripts/viewmodel.gd, reverted after.)

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

var _movement: PlayerMovement
var _ui: TouchUI
var _camera: Camera3D
var _vm: Node
var _frame := 0
var _tag := "hip022"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--torso-tag="):
			_tag = a.trim_prefix("--torso-tag=")
	ArenaPvP.build_arena(self)
	_movement = PlayerMovement.new()
	_movement.name = "Player"
	_movement.collision_layer = 1
	_movement.collision_mask = 1
	add_child(_movement)
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_movement.add_child(shape)
	var view_rig := Node3D.new()
	view_rig.name = "ViewRig"
	_movement.add_child(view_rig)
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = GameConfig.DEFAULT_FOV
	_camera.near = 0.05
	_camera.far = 500.0
	_camera.current = true
	view_rig.add_child(_camera)
	_movement.view_rig = view_rig
	var anim := CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	_movement.add_child(anim)
	var rig_scene: PackedScene = load(RIG_PATH) as PackedScene
	if rig_scene != null:
		anim.setup(rig_scene, load("res://assets/characters/ual_library.tres") as AnimationLibrary, load("res://assets/characters/weapon_library.tres") as AnimationLibrary)
		var rig: Node = anim.get_child(0)
		if rig is Node3D:
			(rig as Node3D).rotation.y = PI
			for mesh_inst in rig.find_children("*", "MeshInstance3D", true, false):
				(mesh_inst as MeshInstance3D).visible = false
	_movement.character_anim = anim
	var combat := PlayerCombat.new()
	combat.name = "PlayerCombat"
	_movement.add_child(combat)
	combat.movement = _movement
	combat.character_anim = anim
	combat.fps_camera = _camera
	var vm_script: Script = load("res://scripts/viewmodel.gd")
	_vm = vm_script.new()
	_vm.name = "Viewmodel"
	_camera.add_child(_vm)
	var feel: Resource = null
	if ResourceLoader.exists("res://resources/feel_arcade.tres"):
		feel = load("res://resources/feel_arcade.tres")
	if _vm.has_method("setup"):
		_vm.setup(combat, _movement, feel, _camera)
	_movement.global_position = Vector3(0.0, 1.2, 27.0)
	_movement.rotation = Vector3.ZERO
	_ui = TouchUI.new()
	add_child(_ui)
	_ui.wire_player(_movement, combat, null)
	print("[torso-probe] ready tag=%s" % _tag)

func _physics_process(_delta: float) -> void:
	_frame += 1
	if _frame == 120:
		_capture_and_quit()

func _capture_and_quit() -> void:
	var tex: Texture2D = get_viewport().get_texture()
	if tex == null:
		print("[torso-probe] FAIL null viewport texture")
		get_tree().quit(1)
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		print("[torso-probe] FAIL empty image")
		get_tree().quit(1)
		return
	var w := img.get_width()
	var h := img.get_height()
	# Vest: near-grey warm-grey pixels in the bottom-centre box
	# (x 35-65% W, y 80-100% H), sampled every 2 px. Calibrated on the
	# hip022 frame: vest rgb ~(106,102,88)-(131,125,113), mx-mn ~0.07,
	# brightness 0.39-0.48. Gunmetal is the same hue family but darker
	# (~0.28), ground/skin/tan/sky are all warm or blue (mx-mn > 0.2),
	# so brightness 0.35-0.55 separates the vest from the gun. The box
	# starts at 80% because grey arena concrete in the mid-frame
	# (y 432-648) has the same colour as the vest — only the
	# bottom-edge-connected blob is the vest.
	var vest_count := 0
	var vest_top := h
	var x0 := int(w * 0.35)
	var x1 := int(w * 0.65)
	var y0 := int(h * 0.80)
	for y in range(y0, h, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			var bright := (c.r + c.g + c.b) / 3.0
			if (mx - mn) < 0.09 and bright > 0.35 and bright < 0.55:
				vest_count += 1
				if y < vest_top:
					vest_top = y
	var vest_top_1080 := -1.0
	if vest_count > 0:
		vest_top_1080 = float(vest_top) * 1080.0 / float(h)
	print("[torso-probe] frame %dx%d vest_px=%d vest_top_row_1080=%.0f (D2 baseline: 5591 px, top 929)" % [w, h, vest_count, vest_top_1080])
	# Hands on gun.
	var fracs: Array = _vm.hand_screen_fracs(_camera)
	var hands_ok := true
	var frac_txt := ""
	for f in fracs:
		frac_txt += "(%.2f,%.2f) " % [f.x, f.y]
		if f.x < 0.04 or f.x > 0.96 or f.y < 0.04 or f.y > 0.96:
			hands_ok = false
	print("[torso-probe] hands n=%d ok=%s %s" % [fracs.size(), str(hands_ok), frac_txt])
	# Muzzle tip vs crosshair (screen centre).
	var muzzle: Node3D = _vm.get("muzzle") as Node3D
	if muzzle != null:
		var mp: Vector2 = _camera.unproject_position(muzzle.global_position)
		var dx := (mp.x - w * 0.5) * 720.0 / float(h)
		var dy := (mp.y - h * 0.5) * 720.0 / float(h)
		print("[torso-probe] muzzle screen (%.0f,%.0f) vs centre (%.0f,%.0f): dx_720=%.0f dy_720=%.0f (positive dy = below crosshair; D3 predicted residual ~35 px below)" % [mp.x, mp.y, w * 0.5, h * 0.5, dx, dy])
	else:
		print("[torso-probe] muzzle node null")
	var path := "/home/hatch/workspace/try-hards-fpv-feel/out/round2-torso-%s.png" % _tag
	img.save_png(path)
	print("[torso-probe] saved %s" % path)
	get_tree().quit(0)
