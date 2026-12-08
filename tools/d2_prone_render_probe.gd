extends Node3D
## D2 PRONE RENDER probe (ROUND 2): capture the rendered frame at
## ground level (prone) to prove the game shows real prone.
## Builds the shipped player + arena + viewmodel (as the render probe
## does), holds CROUCH via the TouchUI button, and saves the viewport
## texture once the pose is PRONE and the eye height has eased to 0.5.
## Run: xvfb-run -a godot --path . res://tools/d2_prone_render_probe.tscn
const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
var _movement: PlayerMovement
var _ui: TouchUI
var _btn: Button
var _camera: Camera3D
var _phase := 0 # 0 settle, 1 crouch-hold, 2 capture, 3 done
var _phase_frame := 0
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
	_btn = _ui.find_child("Btn_CROUCH", true, false) as Button
	print("[d2-prone-render] ready Btn_CROUCH=%s" % str(_btn != null))
func _physics_process(_delta: float) -> void:
	_phase_frame += 1
	match _phase:
		0:
			if _phase_frame >= 60:
				_phase = 1
				_phase_frame = 0
				_btn.button_down.emit()
				print("[d2-prone-render] CROUCH hold started")
		1:
			if _phase_frame >= 90:
				_phase = 2
				_phase_frame = 0
		2:
			if _phase_frame >= 5:
				_phase = 3
				_phase_frame = 0
		_:
			pass
func _process(_delta: float) -> void:
	if _phase == 2 and _phase_frame >= 2:
		var tex: Texture2D = get_viewport().get_texture()
		if tex != null:
			var img: Image = tex.get_image()
			if img != null and not img.is_empty():
				print("[d2-prone-render] PRONE captured %dx%d pose=%d eye=%.3f camY=%.3f" % [img.get_width(), img.get_height(), _movement.current_pose, _movement._eye_height, _camera.global_position.y])
				img.save_png("/var/tmp/d2-prone-render.png")
				_btn.button_up.emit()
				get_tree().quit(0)
