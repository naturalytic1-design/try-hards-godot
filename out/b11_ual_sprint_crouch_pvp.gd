## Sprint + Crouch Walk PvP check (BUILD 11 Stream B, Stage 3): the
## 2.33x UAL Sprint read and the Crouch_Fwd gait at 15 m, judged on
## another player. Two frames 0.3 s apart per state (side + PvP) to
## check gait advance at distance. Same v3 harness as the gate frames.
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const EXTRA_PATH := "res://assets/characters/ual_library.tres"
const OUT_DIR := "out/b11-stream-b/gate"

var _cam: Camera3D
var _anim: CharacterAnimation

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("res://" + OUT_DIR)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.75, 0.82, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.9, 0.9, 0.9)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.25, 0.28)
	ground.set_surface_override_material(0, mat)
	add_child(ground)
	_cam = Camera3D.new()
	add_child(_cam)
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	_anim = CharacterAnimation.new()
	add_child(_anim)
	_anim.setup(rig_scene, extra, null)
	_anim.anim_tree.process_mode = Node.PROCESS_MODE_DISABLED
	_anim.rotation.y = PI
	await get_tree().process_frame
	await get_tree().process_frame
	# Sprint 7.0 (tac): settle 40 frames, capture, +18 frames (0.3 s), capture.
	for i in range(40):
		_anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("sprint_pvp_a")
	for i in range(18):
		_anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("sprint_pvp_b")
	# Crouch walk 1.0: settle 40 frames, capture, +30 frames (0.5 s), capture.
	for i in range(40):
		_anim.drive_remote(1.0, CharacterAnimation.RemoteState.CROUCH)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("crouchwalk_pvp_a")
	for i in range(30):
		_anim.drive_remote(1.0, CharacterAnimation.RemoteState.CROUCH)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("crouchwalk_pvp_b")
	print("[SPRINT-CROUCH-PVP] DONE")
	get_tree().quit()

func _pelvis_y() -> float:
	var idx: int = _anim.skeleton.find_bone("pelvis")
	if idx < 0:
		return -1.0
	return _anim.skeleton.get_bone_global_pose(idx).origin.y

func _shot_both(name: String) -> void:
	_cam.position = Vector3(4.0, 1.0, 0.0)
	_cam.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s_side.png" % [OUT_DIR, name])
	_cam.position = Vector3(10.0, 1.8, 11.0)
	_cam.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img2: Image = get_viewport().get_texture().get_image()
	img2.save_png("res://%s/%s_pvp.png" % [OUT_DIR, name])
	print("[SPRINT-CROUCH-PVP] saved %s pelvis=%.2f" % [name, _pelvis_y()])
