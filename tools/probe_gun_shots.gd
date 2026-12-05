## Gun probe — renders the viewmodel close-up under xvfb and saves PNGs.
## Usage (from the repo root):
##   xvfb-run -a --server-args="-screen 0 1920x1080x24" \
##     ~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
##     --path . -s tools/probe_gun_shots.gd
## Writes out/gun-hip.png, out/gun-ads.png, out/gun-recoil.png,
## out/gun-reload.png, out/gun-mp5.png, out/gun-glock.png.
## A SceneTree script, not a GUT test — GUT only runs GutTest scripts.
extends SceneTree

const GODOT := "Godot"

var _vm: TryHardsViewmodel
var _camera: Camera3D


func _init() -> void:
	var root3d := Node3D.new()
	root.add_child(root3d)
	# Sky + ambient so the gun is lit like the arena, not black.
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.85)
	sky_mat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	sky_mat.ground_bottom_color = Color(0.4, 0.38, 0.32)
	sky_mat.ground_horizon_color = Color(0.75, 0.78, 0.8)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	root3d.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.0
	root3d.add_child(sun)
	# Ground + a couple of backdrop blocks so the gun reads against
	# something (pale ground like the arena, a wall behind).
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.72, 0.7, 0.62)
	var ground := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(60.0, 1.0, 60.0)
	ground.mesh = gbox
	ground.material_override = ground_mat
	ground.position = Vector3(0.0, -1.7, -10.0)
	root3d.add_child(ground)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.55, 0.5, 0.42)
	var wall := MeshInstance3D.new()
	var wbox := BoxMesh.new()
	wbox.size = Vector3(20.0, 6.0, 1.0)
	wall.mesh = wbox
	wall.material_override = wall_mat
	wall.position = Vector3(0.0, 1.0, -14.0)
	root3d.add_child(wall)
	# Camera + viewmodel, exactly as main.gd wires them.
	_camera = Camera3D.new()
	_camera.fov = 80.0
	_camera.near = 0.05
	_camera.position = Vector3(0.0, 1.6, 0.0)
	_camera.current = true
	root3d.add_child(_camera)
	_vm = TryHardsViewmodel.new()
	_camera.add_child(_vm)
	_vm.setup(null, null, FeelPreset.new(), _camera)
	# Defer the shot sequence until the first frames have rendered.
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _shot(name: String) -> void:
	# Two frames so the render server has drawn the latest state.
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "res://out/gun-%s.png" % name
	img.save_png(path)
	print("[gun-probe] saved ", path, " ", img.get_width(), "x", img.get_height())


func _run() -> void:
	await _frames(10)
	await _shot("hip")
	_vm.set_ads(true)
	await _frames(30)
	await _shot("ads")
	_vm.set_ads(false)
	await _frames(30)
	_vm.add_recoil(Vector3(0.05, 0.02, 0.0))
	_vm.flash()
	await _frames(2)
	await _shot("recoil")
	_vm.play_reload(2.3)
	await _frames(70) # ~1.17 s: mid-reload, mag out, gun dipped
	await _shot("reload")
	await _frames(80) # let the reload finish
	var mp5 := load("res://resources/weapons/mp5.tres") as WeaponResource
	_vm.set_weapon(mp5)
	await _frames(40) # draw animation done
	await _shot("mp5")
	var glock := load("res://resources/weapons/glock.tres") as WeaponResource
	_vm.set_weapon(glock)
	await _frames(40)
	await _shot("glock")
	print("[gun-probe] done")
	quit()
