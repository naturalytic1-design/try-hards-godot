## BUILD 11 Stream B render probe: side-view stills of candidate poses so
## the prone/crouch/jump/mantle fixes are decided by LOOKING, not numbers.
## Renders under xvfb (headless cannot capture the viewport reliably):
##   xvfb-run -a --server-args="-screen 0 960x540x24" godot --path . res://out/b11_stills.tscn
## Frames land in res://out/b11-stream-b/stills/<name>.png
extends Node

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const EXTRA_PATH := "res://assets/characters/extra_library.tres"
const OUT_DIR := "res://out/b11-stream-b/stills"

# [file, clip, time]: side profile (rig faces +Z, camera on +X).
const SHOTS := [
	["prone_stand_end", "extra/stand_to_prone", -1.0],
	["prone_crouch_end", "extra/crouch_to_prone", -1.0],
	["dive_end", "extra/dive", -1.0],
	["jump_apex", "extra/jump", 0.87],
	["jump_takeoff", "extra/jump", 0.48],
	["mantle_full_mid", "extra/mantle", 1.93],
	["mantle_med_mid", "extra/mantle_med", 0.52],
	["mantle_med_start", "extra/mantle_med", 0.0],
	["sprint_extra", "extra/sprint", 0.09],
	["sprint_cinevva", "Sprint", 0.17],
	["crouch_fwd_0", "Crouch Forward", 0.0],
	["crouch_fwd_05", "Crouch Forward", 0.5],
	["crouch_fwd_10", "Crouch Forward", 1.0],
	["crouch_idle", "Crouch Idle", 0.0],
	["slide_mid", "Slide", 1.0],
]

var _skel: Skeleton3D
var _player: AnimationPlayer
var _cam: Camera3D

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.85, 0.87, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.9, 0.9, 0.9)
	e.ambient_light_energy = 1.2
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.4, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.55, 0.52)
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	# Ground grid stripes every 0.5 m so travel reads.
	for i in range(-6, 7):
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.06, 0.01, 8.0)
		stripe.mesh = box
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.2, 0.2, 0.2)
		stripe.material_override = sm
		stripe.position = Vector3(0.0, 0.005, float(i) * 0.5)
		add_child(stripe)
	_cam = Camera3D.new()
	_cam.position = Vector3(3.4, 1.1, 0.0)
	_cam.fov = 40.0
	add_child(_cam)
	_cam.look_at(Vector3(0.0, 0.8, 0.0))
	_cam.current = true
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			_skel = n
		if n is AnimationPlayer:
			_player = n
		for ch in n.get_children():
			stack.append(ch)
	_player.add_animation_library("extra", extra)
	_run_shots()

func _run_shots() -> void:
	for shot in SHOTS:
		var fname: String = shot[0]
		var clip: String = shot[1]
		var t: float = shot[2]
		var anim: Animation = _player.get_animation(clip)
		if t < 0.0:
			t = anim.length
		_player.play(clip)
		_player.seek(t, true)
		# Let the skeleton modifiers / viewport settle, then capture.
		await get_tree().process_frame
		await get_tree().process_frame
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [OUT_DIR, fname])
		print("[STILLS] %s (%s @ %.2f) saved" % [fname, clip, t])
	print("[STILLS] DONE %d shots" % SHOTS.size())
	get_tree().quit()
