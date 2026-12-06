## Rifle-prop check (BUILD 11 Stream B): drive the tree at sprint, walk
## and strafe-right and capture side frames to see whether the rifle
## (ZERO local rotation, Stream C) points forward along the grip in
## locomotion, or only reads wrong in the slide (known: muzzle up-back
## in the reclined slide torso, needs a hand-keyed re-pose, not a prop
## rotation). Same v3 harness as the gate frames: tree DISABLED, lockstep.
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
	# Sprint 7.0 m/s, pre-roll 40 frames so the blend settles.
	for i in range(40):
		_anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot("sprint_rifle")
	# Walk 1.2 m/s, pre-roll 30 frames.
	for i in range(30):
		_anim.drive_remote(1.2, CharacterAnimation.RemoteState.MOVE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot("walk_rifle")
	# Strafe right 1.4 m/s, pre-roll 30 frames.
	for i in range(30):
		_anim.drive_remote(1.4, CharacterAnimation.RemoteState.MOVE, false, Vector2(1.0, 0.0))
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot("strafe_rifle")
	print("[RIFLE-CHECK] DONE has_prop=%s" % str(_anim.has_rifle_prop()))
	get_tree().quit()

func _shot(name: String) -> void:
	_cam.position = Vector3(4.0, 1.0, 0.0)
	_cam.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s_side.png" % [OUT_DIR, name])
	print("[RIFLE-CHECK] saved %s" % name)
