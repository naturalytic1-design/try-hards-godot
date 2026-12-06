## Jump before/after (BUILD 11 Stream B, Stage 3): the authored
## extra/Jump (wide arms, spread 1.32 m) vs the tree's jumpfix/JumpFixed
## (both arms pulled to the pistol-aim weapon hold). Side frames.
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const EXTRA_PATH := "res://assets/characters/ual_library.tres"
const OUT_DIR := "out/b11-stream-b/gate"

var _cam: Camera3D

func _setup_scene() -> void:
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
	_cam.position = Vector3(4.0, 1.0, 0.0)
	_cam.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
	_cam.current = true

func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s_side.png" % [OUT_DIR, name])
	print("[JUMP-BA] saved %s" % name)

func _find(root: Node, cls: String) -> Node:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_class() == cls:
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("res://" + OUT_DIR)
	_setup_scene()
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	# BEFORE: authored extra/Jump played directly on the bare rig.
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	inst.rotation.y = PI
	var skel: Skeleton3D = _find(inst, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find(inst, "AnimationPlayer") as AnimationPlayer
	player.add_animation_library("extra", extra)
	player.play("extra/Jump")
	player.seek(1.25, true)
	await _shot("jump_before")
	var hr: Vector3 = skel.get_bone_global_pose(skel.find_bone("hand_r")).origin
	var hl: Vector3 = skel.get_bone_global_pose(skel.find_bone("hand_l")).origin
	print("[JUMP-BA] before spread=%.2f" % absf(hr.x - hl.x))
	inst.queue_free()
	# AFTER: tree-driven JUMP (jumpfix/JumpFixed).
	var anim := CharacterAnimation.new()
	add_child(anim)
	anim.setup(rig_scene, extra, null)
	anim.anim_tree.process_mode = Node.PROCESS_MODE_DISABLED
	anim.rotation.y = PI
	await get_tree().process_frame
	await get_tree().process_frame
	for i in range(15):
		anim.drive_remote(5.0, CharacterAnimation.RemoteState.JUMP)
		anim.anim_tree.advance(1.0 / 60.0)
	await _shot("jump_after")
	hr = anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone("hand_r")).origin
	hl = anim.skeleton.get_bone_global_pose(anim.skeleton.find_bone("hand_l")).origin
	print("[JUMP-BA] after spread=%.2f handR=%s handL=%s" % [absf(hr.x - hl.x), str(hr), str(hl)])
	print("[JUMP-BA] DONE")
	get_tree().quit()
