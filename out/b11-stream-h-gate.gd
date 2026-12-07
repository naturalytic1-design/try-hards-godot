## Grip gate frames (BUILD 11, Stream H): visual proof the rifle sits
## in both hands after the grip fix. Same machinery as Stream B's
## b11_ual_gate_frames.gd: tree process_mode DISABLED, drive_remote +
## advance(1/60) in lockstep, process_frame awaits ONLY for rendering.
## Three shots per state: side profile (the hands' spread along the
## rifle), PvP-front at 15 m (does the grip read at distance), and a
## 3/4 close-up (hands on the weapon). Aim has no game-tree node, so
## it is driven via the AnimationPlayer directly.
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const EXTRA_PATH := "res://assets/characters/ual_library.tres"
const OUT_DIR := "out/b11-stream-h/gate"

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
	await _run_gate()
	print("[GRIP-GATE] DONE")
	get_tree().quit()

func _pelvis_y() -> float:
	var idx: int = _anim.skeleton.find_bone("pelvis")
	if idx < 0:
		return -1.0
	return _anim.skeleton.get_bone_global_pose(idx).origin.y

func _drive(speed: float, state: int, frames: int) -> void:
	for i in range(frames):
		_anim.drive_remote(speed, state)
		_anim.anim_tree.advance(1.0 / 60.0)

func _shot_three(name: String) -> void:
	# No advance() calls happen here, so the pose is identical in all three.
	_cam.position = Vector3(4.0, 1.0, 0.0)
	_cam.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s_side.png" % [OUT_DIR, name])
	_cam.position = Vector3(0.0, 1.6, -15.0)
	_cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img2: Image = get_viewport().get_texture().get_image()
	img2.save_png("res://%s/%s_pvp.png" % [OUT_DIR, name])
	_cam.position = Vector3(2.2, 1.5, -2.2)
	_cam.look_at(Vector3(0.0, 1.25, 0.1), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img3: Image = get_viewport().get_texture().get_image()
	img3.save_png("res://%s/%s_close.png" % [OUT_DIR, name])
	print("[GRIP-GATE] saved %s (pelvis %.2f)" % [name, _pelvis_y()])

func _run_gate() -> void:
	# NOTE: the player-direct aim goes LAST. Deactivating the tree
	# (anim_tree.active = false) to drive the AnimationPlayer directly
	# and then reactivating it leaves the tree frozen at the aim pose
	# (measured 2026-12-07: every post-aim frame byte-identical, the
	# slide never engaged, pelvis stuck at 0.88) — Stream B never
	# reactivated after its prone section, so this never surfaced.
	# IDLE: raw locomotion clip — the grip is NOT fixed here (known gap).
	_drive(0.0, CharacterAnimation.RemoteState.IDLE, 30)
	await _shot_three("idle")
	# FIRE: OneShot over idle, ~10 frames in (recoil, t ~= 0.17).
	_anim.play_fire()
	_drive(0.0, CharacterAnimation.RemoteState.IDLE, 10)
	await _shot_three("fire")
	_drive(0.0, CharacterAnimation.RemoteState.IDLE, 40)
	# SLIDE HOLD: start 0.83 s; hold engages at f50.
	_anim.play_slide_start()
	_drive(6.6, CharacterAnimation.RemoteState.SLIDE, 55)
	await _shot_three("slide_hold")
	_anim.play_slide_exit()
	_drive(2.5, CharacterAnimation.RemoteState.MOVE, 45)
	# JUMP HOLD: JumpFixed is 2.5 s; ~40 frames in is the hold.
	_drive(5.5, CharacterAnimation.RemoteState.JUMP, 40)
	await _shot_three("jump_hold")
	_drive(5.5, CharacterAnimation.RemoteState.MOVE, 30)
	# SPRINT: raw locomotion clip — the grip is NOT fixed here (known gap).
	_drive(9.0, CharacterAnimation.RemoteState.MOVE, 30)
	await _shot_three("sprint")
	# AIM (LAST): no game-tree node — AnimationPlayer directly. Settle
	# the legs into the idle stance first (the clip keys the upper
	# body only); the tree is not reactivated after this.
	_drive(0.0, CharacterAnimation.RemoteState.IDLE, 30)
	_anim.anim_tree.active = false
	var player: AnimationPlayer = _anim.anim_player
	player.play("aimfix/AimFixed")
	player.seek(0.08, true)
	await _shot_three("aim")
