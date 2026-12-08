extends Node3D
## D2 RENDER probe (ROUND 2): does the RENDERED image change when the
## camera rises on a jump? The device log proves the body rises (y=1.197)
## and the view rig rises (rigY=2.897) with pitch 0, yet the device video
## horizon never moves. This probe captures the actual viewport texture
## at ground level and at the jump peak under xvfb and diffs them.
## Run: xvfb-run -a godot --path . res://tools/d2_render_probe.tscn
## (headless yields a null viewport texture, so xvfb is required.)

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

var _movement: PlayerMovement
var _ui: TouchUI
var _btn: Button
var _camera: Camera3D
var _frame := 0
var _phase := 0 # 0 settle, 1 jump-wait-peak, 2 capture-peak, 3 done
var _phase_frame := 0
var _ground_img: Image
var _ground_cam_y := 0.0
var _peak_cam_y := 0.0
var _fired := false

func _ready() -> void:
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
	# Viewmodel (as main.gd _build_viewmodel does): the SubViewport gun
	# is the one full-game component the bare probe lacks, and its
	# _vp_camera (current=true inside the SubViewport) is the prime
	# suspect for the device render not following the main camera.
	var vm_script: Script = load("res://scripts/viewmodel.gd")
	var vm: Node = vm_script.new()
	vm.name = "Viewmodel"
	_camera.add_child(vm)
	var feel: Resource = null
	if ResourceLoader.exists("res://resources/feel_arcade.tres"):
		feel = load("res://resources/feel_arcade.tres")
	if vm.has_method("setup"):
		vm.setup(combat, _movement, feel, _camera)
	_movement.global_position = Vector3(0.0, 1.2, 27.0)
	_movement.rotation = Vector3.ZERO
	_ui = TouchUI.new()
	add_child(_ui)
	_ui.wire_player(_movement, combat, null)
	_btn = _ui.find_child("Btn_JUMP", true, false) as Button
	print("[d2-render] ready Btn_JUMP=%s camera=%s current=%s" % [str(_btn != null), str(_camera != null), str(_camera.current if _camera != null else false)])

func _capture() -> Image:
	var tex: Texture2D = get_viewport().get_texture()
	if tex == null:
		return null
	var img: Image = tex.get_image()
	return img

func _physics_process(_delta: float) -> void:
	_frame += 1
	_phase_frame += 1
	match _phase:
		0:
			if _phase_frame >= 90:
				# Ground capture happens in _process (after a render).
				_phase = 1
				_phase_frame = 0
		1:
			# Fire the jump on the first physics frame of this phase,
			# then wait for the peak (~21 frames = 0.35 s).
			if not _fired:
				_btn.button_down.emit()
				_fired = true
				print("[d2-render] JUMP fired at physics frame %d" % _frame)
			if _phase_frame >= 21:
				_phase = 2
				_phase_frame = 0
		2:
			# Peak capture happens in _process; hold the button so we
			# stay near the peak for the capture frame.
			if _phase_frame >= 5:
				_btn.button_up.emit()
				_phase = 3
				_phase_frame = 0
		_:
			pass

func _process(_delta: float) -> void:
	match _phase:
		0:
			# Keep capturing until we have a stable ground image.
			if _phase_frame >= 80:
				var img := _capture()
				if img != null and not img.is_empty():
					_ground_img = img
					_ground_cam_y = _camera.global_position.y
					print("[d2-render] GROUND captured %dx%d camY=%.3f bodyY=%.3f" % [img.get_width(), img.get_height(), _ground_cam_y, _movement.global_position.y])
					_phase = 1
					_phase_frame = 0
					_fired = false
		2:
			if _phase_frame >= 2:
				var img := _capture()
				if img != null and not img.is_empty():
					_peak_cam_y = _camera.global_position.y
					var diff := _mean_abs_diff(_ground_img, img)
					print("[d2-render] PEAK captured %dx%d camY=%.3f bodyY=%.3f" % [img.get_width(), img.get_height(), _peak_cam_y, _movement.global_position.y])
					print("[d2-render] camY rise=%.3f mean_abs_diff ground-vs-peak=%.3f" % [_peak_cam_y - _ground_cam_y, diff])
					_ground_img.save_png("/var/tmp/d2-render-ground.png")
					img.save_png("/var/tmp/d2-render-peak.png")
					print("[d2-render] %s (diff>5 means the render moved with the camera)" % ("PASS render moves" if diff > 5.0 else "FAIL render static despite camY rise"))
					get_tree().quit(0 if diff > 5.0 else 1)
		3:
			pass

func _mean_abs_diff(a: Image, b: Image) -> float:
	if a == null or b == null:
		return -1.0
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var total := 0.0
	var n := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 1
	if n == 0:
		return -1.0
	return total / float(n) * 255.0 / 3.0
