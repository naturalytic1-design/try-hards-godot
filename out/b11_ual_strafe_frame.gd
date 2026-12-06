## Render one front frame of the retargeted strafe (mid-stride) for a
## visual check that the body is upright, on the ground, stepping sideways.
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const LIB_PATH := "res://assets/characters/ual_library.tres"
const OUT_DIR := "res://out/b11-stream-b/gate"

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var lib: AnimationLibrary = ResourceLoader.load(LIB_PATH) as AnimationLibrary
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var skel: Skeleton3D = null
	var player: AnimationPlayer = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if skel == null and n is Skeleton3D:
			skel = n
		if player == null and n is AnimationPlayer:
			player = n
		for ch in n.get_children():
			stack.append(ch)
	player.add_animation_library("extra", lib)
	# Ground + light.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.14)
	ground.material_override = mat
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.82, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.ambient_light_energy = 0.8
	amb.environment = env
	add_child(amb)
	# Front camera (character faces +Z, so front is -Z... the rig faces
	# +Z per the landmarks; put the camera at -Z looking at the rig).
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.1, -4.5)
	cam.look_at(Vector3(0, 0.9, 0), Vector3.UP)
	cam.current = true
	for spec in [["strafe_left", 0.53], ["strafe_right", 0.53], ["strafe_left", 0.0]]:
		var clip: String = spec[0]
		var t: float = spec[1]
		player.play("extra/" + clip)
		player.seek(t, true)
		await get_tree().process_frame
		await get_tree().process_frame
		var img: Image = get_viewport().get_texture().get_image()
		var path: String = OUT_DIR + "/%s_t%.2f_front.png" % [clip, t]
		img.save_png(path)
		print("[STRAFE-FRAME] saved %s pelvis=%s" % [path, str(skel.get_bone_global_pose(skel.find_bone("pelvis")).origin)])
	print("[STRAFE-FRAME] DONE")
	get_tree().quit()
