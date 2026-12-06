## Mantle ledge test (BUILD 11 Stream B, Stage 3): ClimbUp_1m against
## a real 1 m ledge. The gate verdict (no ledge) was "reads as a
## hop/tuck" — the question is whether the ledge makes it read as a
## climb: hands at the ledge top (~1.0 m), pelvis peaking 1.09 m just
## above it. Same v3 harness; the ledge is a 1.0 m box in front of the
## character (rig faces -Z after the PI rotation).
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
	# The ledge: 1.0 m tall, top at y=1.0, front face at z=-0.5, 2 m wide.
	var ledge := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.0, 1.0, 1.0)
	ledge.mesh = box
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.55, 0.45, 0.35)
	ledge.set_surface_override_material(0, lm)
	ledge.position = Vector3(0.0, 0.5, -1.0)
	add_child(ledge)
	# A thin top slab so the edge reads.
	var slab := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(2.1, 0.06, 1.1)
	slab.mesh = sbox
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.7, 0.6, 0.5)
	slab.set_surface_override_material(0, sm)
	slab.position = Vector3(0.0, 1.03, -1.0)
	add_child(slab)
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
	_anim.play_mantle(false)
	for i in range(10):
		_anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("mantle_ledge_early")
	for i in range(15):
		_anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("mantle_ledge_peak")
	for i in range(15):
		_anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		_anim.anim_tree.advance(1.0 / 60.0)
	await _shot_both("mantle_ledge_land")
	print("[MANTLE-LEDGE] DONE")
	get_tree().quit()

func _pelvis_y() -> float:
	var idx: int = _anim.skeleton.find_bone("pelvis")
	if idx < 0:
		return -1.0
	return _anim.skeleton.get_bone_global_pose(idx).origin.y

func _shot_both(name: String) -> void:
	_cam.position = Vector3(4.0, 1.0, 0.0)
	_cam.look_at(Vector3(0.0, 0.8, -0.5), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s_side.png" % [OUT_DIR, name])
	_cam.position = Vector3(10.0, 1.8, 11.0)
	_cam.look_at(Vector3(0.0, 0.8, -0.5), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var img2: Image = get_viewport().get_texture().get_image()
	img2.save_png("res://%s/%s_pvp.png" % [OUT_DIR, name])
	print("[MANTLE-LEDGE] saved %s pelvis=%.2f" % [name, _pelvis_y()])
