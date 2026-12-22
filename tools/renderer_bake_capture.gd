extends Node3D
## Renderer-decision + baked-lighting evidence capture
## (aaa-renderer-lightmap, 2026-12-22). One deterministic frame of
## a real map at a fixed camera, so Compatibility vs Mobile and
## before vs after baked-lighting changes compare pixel-for-pixel.
##
##   godot --path . tools/renderer_bake_capture.tscn -- \
##     out=<name> map=0|1 cam=yard|hall|halldoor|alley|fx level=0|1|2
##
## Renderer is chosen by the engine CLI (--rendering-method
## gl_compatibility|mobile), never by this script: the printed
## RENDERER line records what actually ran (llvmpipe/lavapipe
## software rendering on this VM — NOT a phone).
## cam=fx adds a feature rig in front of the camera: GPUParticles3D
## (magenta), a Decal (cyan checker), and the viewmodel pattern
## (CanvasLayer > SubViewportContainer > transparent SubViewport,
## own camera/env, orange box bottom-right) — pixel counts in the
## saved PNG show what each renderer actually draws.
const CAMS := {
	"yard": [Vector3(-18.5, 2.0, 11.5), Vector3(10.0, 0.8, -4.0)],
	"hall": [Vector3(-15.0, 1.7, -10.2), Vector3(14.0, 1.0, -15.0)],
	"halldoor": [Vector3(3.4, 1.7, -4.6), Vector3(-2.0, 1.2, -14.0)],
	"alley": [Vector3(-16.0, 1.7, 13.8), Vector3(10.0, 1.1, 12.6)],
	"fx": [Vector3(-9.0, 1.7, 16.5), Vector3(-9.0, 1.0, 10.5)],
}

func _ready() -> void:
	var out_name := "capture"
	var map_id := 0
	var cam_name := "yard"
	var level := 2
	var res := Vector2i(960, 540) # llvmpipe High ~seconds/frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("res="):
			var parts := a.trim_prefix("res=").split("x")
			res = Vector2i(int(parts[0]), int(parts[1]))
		if a.begins_with("out="):
			out_name = a.trim_prefix("out=")
		elif a.begins_with("map="):
			map_id = int(a.trim_prefix("map="))
		elif a.begins_with("cam="):
			cam_name = a.trim_prefix("cam=")
		elif a.begins_with("level="):
			level = int(a.trim_prefix("level="))
	get_window().size = res
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/renderer-decision"))
	var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
	add_child(gfx.make_world_environment())
	var t0 := Time.get_ticks_msec()
	if map_id >= 0:
		ArenaNeon.build_arena(self, MapCatalog.def(map_id))
	else:
		# map=-1: minimal stage (ground + wall + sun + probe) for
		# renderer feature checks where the full map cannot run
		# (Mobile/lavapipe OOM in this VM cell, 2026-12-22).
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
		gfx.apply_sun(sun)
		add_child(sun)
		var ground := MeshInstance3D.new()
		var gm := PlaneMesh.new()
		gm.size = Vector2(40, 40)
		gm.material = gfx.ground_material()
		ground.mesh = gm
		ground.position = Vector3(-9, 0, 8)
		add_child(ground)
		var wall := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(12, 3, 0.4)
		wm.material = gfx.cover_material()
		wall.mesh = wm
		wall.position = Vector3(-9, 1.5, 6.5)
		add_child(wall)
		gfx.add_static_gi(self, [])
	var build_ms := Time.get_ticks_msec() - t0
	gfx.apply_level(level)
	if cam_name == "fx":
		_add_fx_rig()
	var cam := Camera3D.new()
	cam.fov = 82.0
	cam.near = 0.05
	cam.far = 220.0
	var spec: Array = CAMS.get(cam_name, CAMS["yard"])
	cam.position = spec[0]
	add_child(cam)
	cam.look_at(spec[1], Vector3.UP)
	cam.current = true
	# UPDATE_ONCE probes capture on an early frame; particles need
	# warm-up frames to fill the emitter volume.
	for i in 14:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := "res://out/renderer-decision/%s.png" % out_name
	img.save_png(path)
	var probes: Array = []
	for p in find_children("*", "ReflectionProbe", true, false):
		var rp := p as ReflectionProbe
		probes.append("%s@%s size=%s i=%.2f vis=%s" % [rp.name,
			rp.global_position, rp.size, rp.intensity, rp.visible])
	print("RENDERER method=", RenderingServer.get_current_rendering_method(),
		" driver=", RenderingServer.get_current_rendering_driver_name(),
		" adapter=", RenderingServer.get_video_adapter_name(),
		" vendor=", RenderingServer.get_video_adapter_vendor())
	print("CAPTURE ", out_name, " map=", map_id, " cam=", cam_name,
		" level=", level, " size=", img.get_size(),
		" build_ms=", build_ms, " probes=[", "; ".join(probes), "]")
	get_tree().quit()

func _add_fx_rig() -> void:
	# GPUParticles3D: magenta unshaded quads, no gravity, filled box.
	var particles := GPUParticles3D.new()
	particles.name = "FxParticles"
	particles.amount = 300
	particles.lifetime = 2.0
	particles.preprocess = 2.0
	particles.position = Vector3(-10.6, 1.4, 10.5)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.2
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.8, 0.8, 0.3)
	particles.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.albedo_color = Color(1.0, 0.0, 1.0)
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qmat
	particles.draw_pass_1 = quad
	add_child(particles)
	# Decal: cyan checker projected onto the ground.
	var decal := Decal.new()
	decal.name = "FxDecal"
	decal.position = Vector3(-7.4, 1.0, 10.5)
	decal.size = Vector3(2.4, 2.0, 2.4)
	var dimg := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var on := (x / 8 + y / 8) % 2 == 0
			dimg.set_pixel(x, y, Color(0, 1, 1, 1) if on else Color(0, 0.3, 0.3, 1))
	decal.texture_albedo = ImageTexture.create_from_image(dimg)
	add_child(decal)
	# Viewmodel pattern (cod_vm_variant): transparent SubViewport,
	# own camera + environment, layer-2 orange box bottom-right.
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var container := SubViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(container)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	container.add_child(vp)
	var vm_cam := Camera3D.new()
	vm_cam.fov = 56.0
	vm_cam.near = 0.01
	vm_cam.cull_mask = 2
	vm_cam.current = true
	var vm_env := Environment.new()
	vm_env.background_mode = Environment.BG_CLEAR_COLOR
	vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	vm_env.ambient_light_color = Color(1, 1, 1)
	vm_env.ambient_light_energy = 1.0
	vm_cam.environment = vm_env
	vp.add_child(vm_cam)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.16, 0.16, 0.16)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.5, 0.0)
	bm.material = bmat
	box.mesh = bm
	box.layers = 2
	box.position = Vector3(0.28, -0.20, -0.6)
	vp.add_child(box)
