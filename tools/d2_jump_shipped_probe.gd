extends Node3D
## D2 shipped-scene JUMP probe (ROUND 2, fpv-feel-20261208-0105).
## The minimal probe passes (rise 1.716 m) but the device never rises,
## so this probe rebuilds the SHIPPED player + SHIPPED arena exactly as
## main.gd does and watches the jump gates in the real scene:
##   - floor stability during settle (is_on_floor flicker count)
##   - the three jump gates at press time (jump_held / is_on_floor /
##     _land_slow_timer / _try_mantle result)
##   - camera Y rise after a JUMP button press (TouchUI path) and after
##     a direct jump_held set.
## Run: godot --headless --path . res://tools/d2_jump_shipped_probe.tscn
## Logs [d2-ship] lines; quits 0 if the button jump rises > 0.5 m.

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

var _movement: PlayerMovement
var _ui: TouchUI
var _frame := 0
var _phase := 0 # 0 settle, 1 button-jump, 2 settle, 3 direct-jump, 4 done
var _phase_frame := 0
var _y0 := 0.0
var _peak := 0.0
var _floor_false := 0
var _floor_true := 0
var _land_max := 0.0
var _results := {}
var _btn: Button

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
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = GameConfig.DEFAULT_FOV
	camera.near = 0.05
	camera.far = 500.0
	camera.current = true
	view_rig.add_child(camera)
	_movement.view_rig = view_rig
	var anim := CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	_movement.add_child(anim)
	var rig_scene: PackedScene = load(RIG_PATH) as PackedScene
	if rig_scene != null:
		anim.setup(rig_scene, _extra_library(), _weapon_library())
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
	combat.fps_camera = camera
	_movement.global_position = Vector3(0.0, 1.2, 27.0)
	_movement.rotation = Vector3.ZERO
	_ui = TouchUI.new()
	add_child(_ui)
	_ui.wire_player(_movement, combat, null)
	_btn = _ui.find_child("Btn_JUMP", true, false) as Button
	print("[d2-ship] ready Btn_JUMP=%s arena=%s" % [str(_btn != null), str(get_child_count())])

func _extra_library() -> AnimationLibrary:
	return load("res://assets/characters/ual_library.tres") as AnimationLibrary

func _weapon_library() -> AnimationLibrary:
	return load("res://assets/characters/weapon_library.tres") as AnimationLibrary

func _physics_process(_delta: float) -> void:
	_frame += 1
	_phase_frame += 1
	if _movement.is_on_floor():
		_floor_true += 1
	else:
		_floor_false += 1
	_land_max = maxf(_land_max, _movement._land_slow_timer)
	match _phase:
		0:
			if _phase_frame >= 60:
				print("[d2-ship] settled y=%.3f floor T/F=%d/%d land_max=%.3f land_now=%.3f pose=%d" % [
					_movement.global_position.y, _floor_true, _floor_false,
					_land_max, _movement._land_slow_timer, _movement.current_pose])
				_begin_phase(1, "button")
				_btn.button_down.emit()
		1:
			_log_frame("BTN")
			if _phase_frame == 2:
				print("[d2-ship] BTN gates: ui._jump_held=%s movement.jump_held=%s floor=%s land=%.3f pose=%d (mantle read from pose, not called — calling it would start a climb)" % [
					_ui._jump_held, _movement.jump_held, _movement.is_on_floor(),
					_movement._land_slow_timer, _movement.current_pose])
			if _phase_frame >= 90:
				_btn.button_up.emit()
				_end_phase("button")
				_begin_phase(2, "settle-direct")
		2:
			if _phase_frame >= 60:
				_begin_phase(3, "direct")
				_movement.jump_held = true
		3:
			_log_frame("DIR")
			if _phase_frame == 2:
				print("[d2-ship] DIR gates: jump_held=%s floor=%s land=%.3f pose=%d" % [
					_movement.jump_held, _movement.is_on_floor(),
					_movement._land_slow_timer, _movement.current_pose])
			if _phase_frame >= 90:
				_movement.jump_held = false
				_end_phase("direct")
				_finish()
		_:
			pass

func _begin_phase(p: int, label: String) -> void:
	_phase = p
	_phase_frame = 0
	_y0 = _movement.global_position.y
	_peak = _y0
	_floor_true = 0
	_floor_false = 0
	_land_max = 0.0
	print("[d2-ship] BEGIN %s y0=%.3f" % [label, _y0])

func _log_frame(tag: String) -> void:
	_peak = maxf(_peak, _movement.global_position.y)
	if _phase_frame < 10 or _phase_frame % 15 == 0:
		print("[d2-ship] %s f%d y=%.3f vy=%.3f vspeed=%.3f floor=%s just=%s land=%.3f pose=%d" % [
			tag, _phase_frame, _movement.global_position.y, _movement.velocity.y,
			_movement._vertical_speed, _movement.is_on_floor(), _movement._just_jumped,
			_movement._land_slow_timer, _movement.current_pose])

func _end_phase(label: String) -> void:
	var rise := _peak - _y0
	_results[label] = rise
	print("[d2-ship] RESULT %s y0=%.3f peak=%.3f rise=%.3f floor T/F=%d/%d land_max=%.3f" % [
		label, _y0, _peak, rise, _floor_true, _floor_false, _land_max])

func _finish() -> void:
	var ok := true
	for label in _results:
		var rise: float = _results[label]
		print("[d2-ship] %s rise=%.3f %s" % [label, rise, "PASS" if rise > 0.5 else "FAIL"])
		if rise <= 0.5:
			ok = false
	print("[d2-ship] ALL %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
