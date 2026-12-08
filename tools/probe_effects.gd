## Effects probe — renders every EffectsManager effect under xvfb and
## saves PNGs, plus prints a machine-checkable report (nodes exist,
## visible, emitting, particle counts, zero GPUParticles3D).
## Usage (from the repo root):
##   xvfb-run -a --server-args="-screen 0 1920x1080x24" \
##     ~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
##     --path . -s tools/probe_effects.gd
## Writes out/fx-muzzle.png, out/fx-spark.png, out/fx-tracer.png,
## out/fx-death.png, out/fx-kill.png, out/fx-smoke.png, out/fx-all.png.
## A SceneTree script, not a GUT test — GUT only runs GutTest scripts.
extends SceneTree

var _fx: EffectsManager
var _camera: Camera3D


func _init() -> void:
	var root3d := Node3D.new()
	root.add_child(root3d)
	# Sky + ambient + sun so effects read like they do in the arena.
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
	# Ground plane + a wall block so sparks/tracers have something to hit.
	var ground := MeshInstance3D.new()
	var gmesh := BoxMesh.new()
	gmesh.size = Vector3(20, 0.2, 20)
	ground.mesh = gmesh
	ground.position = Vector3(0, -0.1, 0)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.45, 0.42, 0.38)
	ground.material_override = gmat
	root3d.add_child(ground)
	var wall := MeshInstance3D.new()
	var wmesh := BoxMesh.new()
	wmesh.size = Vector3(4, 3, 0.3)
	wall.mesh = wmesh
	wall.position = Vector3(0, 1.5, -6)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.6, 0.55, 0.5)
	wall.material_override = wmat
	root3d.add_child(wall)

	_camera = Camera3D.new()
	_camera.position = Vector3(0, 1.6, 4)
	_camera.rotation = Vector3(-0.1, 0, 0)
	_camera.fov = 70.0
	_camera.current = true
	root3d.add_child(_camera)

	_fx = EffectsManager.new()
	_fx.name = "EffectsManager"
	root3d.add_child(_fx)
	# Let _ready() build the pools.
	await process_frame
	await process_frame
	_run()


func _shot(path: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(path)
	print("[probe] shot %s: %s (%dx%d)" % [path, "OK" if err == OK else str(err), img.get_width(), img.get_height()])


func _report(tag: String) -> void:
	var cpus: Array = _fx.find_children("*", "CPUParticles3D", true, false)
	var emitting := 0
	for p in cpus:
		if (p as CPUParticles3D).emitting:
			emitting += 1
	print("[probe] %s active=%d cpu_particles_nodes=%d emitting=%d max_total=%d gpu=%d" % [
		tag, _fx.active_effect_count(), cpus.size(), emitting,
		_fx.max_total_particles(), _fx.gpu_particles_count()])


func _hold_short_effects() -> void:
	# The probe renders under xvfb software GL at ~1-2 fps, so one
	# frame's delta (~0.5-1 s) exceeds the muzzle flash (0.06 s),
	# tracer (0.10 s) and spark (0.25 s) lifetimes before the first
	# render — they would expire unseen. Hold the live timers open so
	# the shot proves the MESHES render; the lifetimes themselves are
	# proven by the GUT tests (test_effects.gd), not by this probe.
	for i in _fx._flash_timers.size():
		if _fx._flash_timers[i] > 0.0:
			_fx._flash_timers[i] = 2.0
	for i in _fx._spark_timers.size():
		if _fx._spark_timers[i] > 0.0:
			_fx._spark_timers[i] = 2.0
	for i in _fx._tracer_timers.size():
		if _fx._tracer_timers[i] > 0.0:
			_fx._tracer_timers[i] = 2.0


func _run() -> void:
	# Probe-only: stretch every CPU-particle lifetime to 5 s so a
	# burst is still alive when the slow software-GL frame renders.
	# (Real lifetimes are proven by the GUT tests, not this probe.)
	for p in _fx.find_children("*", "CPUParticles3D", true, false):
		(p as CPUParticles3D).lifetime = 5.0
	_report("baseline")
	# 1. Muzzle flash at a gun-tip position in front of the camera.
	_fx.muzzle_flash(Vector3(0.4, 1.4, 2.5), Vector3(0, 0, -1))
	_hold_short_effects()
	_report("muzzle_flash")
	await _shot("res://out/fx-muzzle.png")
	await create_timer(0.2).timeout
	# 2. Hit spark on the wall face.
	_fx.hit_spark(Vector3(0, 1.5, -5.8), Vector3(0, 0, 1))
	_hold_short_effects()
	_report("hit_spark")
	await _shot("res://out/fx-spark.png")
	await create_timer(0.5).timeout
	# 3. Tracer from the gun tip to the wall.
	_fx.tracer(Vector3(0.4, 1.4, 2.5), Vector3(0, 1.5, -5.8))
	_hold_short_effects()
	_report("tracer")
	await _shot("res://out/fx-tracer.png")
	await create_timer(0.3).timeout
	# 4. Death burst on the ground ahead.
	_fx.death_burst(Vector3(-1.5, 0, -3))
	_report("death_burst")
	await _shot("res://out/fx-death.png")
	await create_timer(1.0).timeout
	# 5. Kill confirm banner.
	_fx.kill_confirm()
	_report("kill_confirm")
	await _shot("res://out/fx-kill.png")
	await create_timer(1.2).timeout
	# 6. Smoke puff.
	_fx.smoke_puff(Vector3(1.5, 0.5, -3))
	_report("smoke_puff")
	await _shot("res://out/fx-smoke.png")
	await create_timer(0.3).timeout
	# 7. Everything at once (worst case frame).
	_fx.muzzle_flash(Vector3(0.4, 1.4, 2.5), Vector3(0, 0, -1))
	_fx.hit_spark(Vector3(0, 1.5, -5.8), Vector3(0, 0, 1))
	_fx.tracer(Vector3(0.4, 1.4, 2.5), Vector3(0, 1.5, -5.8))
	_fx.death_burst(Vector3(-1.5, 0, -3))
	_fx.kill_confirm()
	_fx.smoke_puff(Vector3(1.5, 0.5, -3))
	_hold_short_effects()
	_report("all_at_once")
	await _shot("res://out/fx-all.png")
	await create_timer(3.0).timeout
	_report("after_cleanup")
	print("[probe] DONE gpu_particles_total=%d (must be 0)" % _fx.gpu_particles_count())
	quit()
