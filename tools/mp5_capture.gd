extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## MP5A5 quality judge + wired proof (Patrick 2026-12-17).
## Mode A (default): standalone gun renders, arms hidden.
## Mode B (args -- wired): FPV hip/ADS via CodVmVariant + TPS hold.
const OUT := "res://out/mp5/"

func snap(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("still ", n)

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.2, 0.42, 0.75)
	smat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	smat.ground_bottom_color = Color(0.12, 0.12, 0.14)
	sky.sky_material = smat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.33, 0.35)
	gm.roughness = 0.95
	ground.material_override = gm
	ground.position.y = -0.35
	add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.current = true
	if "--wired" in OS.get_cmdline_user_args():
		await _wired(cam)
		print("CAPTURE DONE")
		get_tree().quit()
		return
	var gun: Node3D = TryHardsViewmodel.load_glb_scene("res://assets/weapons/mp5a5.glb")
	add_child(gun)
	var rig := gun.find_child("FPRig", true, false) as Node3D
	if rig:
		rig.visible = false
	for m in gun.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		print("MESH ", mi.name, " visible=", mi.is_visible_in_tree(),
			" aabb=", mi.global_transform * mi.get_aabb())
	for n in ["GripL", "GripR", "MuzzleSocket", "EjectionPort", "Magazine", "ChargingHandle", "VGripMount"]:
		var s := gun.find_child(n, true, false) as Node3D
		if s:
			print("SOCKET ", n, " ", s.global_position)
	var views := {
		"side": Vector3(1.15, 0.12, -0.28),
		"three-quarter": Vector3(0.85, 0.45, 0.75),
		"front-quarter": Vector3(-0.8, 0.35, -1.0),
		"top": Vector3(0.01, 1.3, -0.28),
	}
	for v in views:
		cam.position = views[v]
		cam.look_at(Vector3(0, 0.02, -0.28), Vector3.UP)
		await snap("gun-" + v)
	print("CAPTURE DONE")
	get_tree().quit()

func _wired(cam: Camera3D) -> void:
	ArenaNeon.build_arena(self)
	var spawns := ArenaNeon.get_spawn_points()
	var yaws := ArenaNeon.get_spawn_yaws()
	cam.fov = 90
	cam.near = 0.05
	cam.position = spawns[0] + Vector3(0, 1.62, 0)
	cam.rotation.y = yaws[0]
	var variant := CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	var pivot: ViewmodelController = variant._pivot
	pivot.set_process(false)
	for i in 10:
		await get_tree().process_frame
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5))
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	pivot.ads_weight = 0.0
	if variant._mod_rig:
		variant._mod_rig.auto_advance = false
		variant._mod_rig.set_process(false)
		variant._mod_rig.force_clip("idle")
	for i in 30:
		pivot.update_viewmodel(1.0 / 30.0, Vector2.ZERO, Vector2.ZERO, false, true)
		if variant._mod_rig:
			variant._mod_rig.advance(1.0 / 30.0)
		variant.advance_anim(1.0 / 30.0)
		await get_tree().process_frame
	await snap("fpv-hip")
	for i in 40:
		pivot.update_viewmodel(1.0 / 30.0, Vector2.ZERO, Vector2.ZERO, true, true)
		if variant._mod_rig:
			variant._mod_rig.advance(1.0 / 30.0)
		variant.advance_anim(1.0 / 30.0)
		await get_tree().process_frame
	await snap("fpv-ads")
	variant.queue_free()
	# TPS: character preview rig holding mp5
	var body := Node3D.new()
	add_child(body)
	body.position = spawns[0] + Vector3(-sin(yaws[0]), 0, -cos(yaws[0])) * 3.0
	body.rotation.y = yaws[0] + PI
	cam.position = spawns[0] + Vector3(0, 1.7, 0)
	cam.look_at(body.position + Vector3(0, 1.0, 0), Vector3.UP)
	var prev := CharacterAnimation.new()
	body.add_child(prev)
	prev.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	var rig: Node = prev.get_child(0)
	if rig is Node3D:
		(rig as Node3D).rotation.y = PI
	prev.set_tps_weapon("mp5")
	prev.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	for i in 20:
		await get_tree().process_frame
	await snap("tps")
