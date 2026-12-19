extends Node3D
## Hit-feedback proof (Patrick 2026-12-19 "shot and hit feedback is
## meh"): real Hitmarker + FeelDamageNumbers + EffectsManager flesh/
## wall bursts + TracerPool fade, driven exactly like TouchUI does
## (variant, pulse, streak pop, HOLD_SECS clear).
##   xvfb-run godot --path . --resolution 960x540 res://tools/hit_feedback_capture.tscn
const FPS := 24
const DUR := 6.0
var hm: Hitmarker
var dmg: FeelDamageNumbers
var fx: EffectsManager
var tracers: TracerPool
var tag: Label
var hold_t := -1.0
var streak := 0
var frame := 0
var out_dir := "res://out/hit-feedback/"
# [time, kind, damage] kind: body/head/kill/wall
var shots := [
	[1.0, "body", 10.0], [1.35, "body", 10.0], [1.7, "body", 9.0],
	[2.05, "body", 10.0], [2.5, "head", 20.0], [3.0, "kill", 20.0],
	[4.0, "wall", 0.0], [4.5, "wall", 0.0],
]
var shot_i := 0

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "frames"))
	_build_set()
	fx = EffectsManager.new()
	add_child(fx)
	tracers = TracerPool.new()
	add_child(tracers)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	hm = Hitmarker.new()
	hm.position = get_viewport().get_visible_rect().size / 2.0 - hm.size / 2.0
	layer.add_child(hm)
	dmg = FeelDamageNumbers.new()
	add_child(dmg)
	tag = Label.new()
	tag.position = Vector2(24, 16)
	tag.add_theme_font_size_override("font_size", 28)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.45, 0.58)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.95)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	cam.fov = 70.0
	add_child(cam)
	cam.current = true
	# Backdrop wall + floor.
	for spec in [[Vector3(0, 2, -9), Vector3(16, 4, 0.3), Color(0.42, 0.44, 0.48)],
			[Vector3(0, -0.05, -4), Vector3(16, 0.1, 10), Color(0.3, 0.31, 0.34)]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[2]
		box.material = mat
		mi.mesh = box
		mi.position = spec[0]
		add_child(mi)
	# Target dummy centre-frame.
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.75
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.25, 0.35, 0.3)
	cap.material = bmat
	body.mesh = cap
	body.position = Vector3(0, 0.95, -6)
	add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.17
	sph.height = 0.34
	sph.material = bmat
	head.mesh = sph
	head.position = Vector3(0, 1.72, -6)
	add_child(head)

func _fire(kind: String, amount: float) -> void:
	var muzzle := Vector3(0.35, 1.25, -0.6)
	if kind == "wall":
		var at := Vector3(1.6, 1.5, -8.8)
		tracers.fire(muzzle, at)
		fx.muzzle_flash(muzzle, (at - muzzle).normalized())
		fx.hit_spark(at, Vector3.BACK, false, false)
		fx.impact_decal(at, Vector3.BACK)
		tag.text = "WALL HIT: white sparks + decal"
		return
	var head := kind == "head" or kind == "kill"
	var killed := kind == "kill"
	var at := Vector3(0, 1.72 if head else 1.15, -5.68)
	tracers.fire(muzzle, at)
	fx.muzzle_flash(muzzle, (at - muzzle).normalized())
	fx.hit_spark(at, Vector3.BACK, true, head)
	streak += 1
	hm.set_variant(head, killed)
	hm.hit_pulse()
	hm.pivot_offset = hm.size / 2.0
	var pop := (1.25 if killed else (1.15 if head else 1.05)) \
		+ minf(float(streak - 1), 6.0) * 0.03
	hm.scale = Vector2(pop, pop)
	hold_t = Hitmarker.HOLD_SECS
	var centre := get_viewport().get_visible_rect().size / 2.0
	dmg.show_damage_number(centre + Vector2(randf_range(-36, 36),
		randf_range(-58, -24)), amount, killed, head)
	if killed:
		fx.kill_confirm()
		tag.text = "KILL: red X + dot, ELIMINATED"
	elif head:
		tag.text = "HEADSHOT: orange-red X, bigger burst"
	else:
		tag.text = "BODY HIT x%d: white X, red flesh burst" % streak

func _run() -> void:
	var total := int(DUR * FPS)
	for f in total:
		var t := float(f) / FPS
		while shot_i < shots.size() and t >= float(shots[shot_i][0]):
			_fire(String(shots[shot_i][1]), float(shots[shot_i][2]))
			shot_i += 1
		if hold_t > 0.0:
			hold_t -= 1.0 / FPS
			hm.scale = hm.scale.move_toward(Vector2.ONE, 7.0 / FPS)
			if hold_t <= 0.0:
				hm.clear_hit()
				hm.scale = Vector2.ONE
				streak = 0
				tag.text = "idle + crosshair"
		if f == 0:
			tag.text = "idle + crosshair"
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(
			out_dir + "frames/f%04d.png" % f))
		frame += 1
	print("CAPTURE DONE frames=", frame)
	get_tree().quit()
