extends SceneTree
# FPV preview video capture (Patrick gate, 2026-12-11): frame-stepped
# render of the BS rig — idle, WALK (centrepiece, 6 s), run, ADS,
# reload, sprint hide — saved as PNG frames for ffmpeg. 1280x720,
# camera FOV 77 = the VM shader projection the game ships.
# Run: xvfb-run godot --path . --script tools/fpv_preview_capture.gd
const FPS := 30.0
const OUT_DIR := "/tmp/fpvframes"

func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.38, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.85
	var w := WorldEnvironment.new()
	w.environment = env
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = false
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	root.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 0.12, -0.45)
	fill.omni_range = 1.6
	fill.light_energy = 0.55
	root.add_child(fill)
	# Ground grid far below for motion reference.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.25, 0.28, 0.24)
	ground.material_override = gmat
	ground.position = Vector3(0, -1.7, -8)
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 77
	cam.near = 0.01
	cam.far = 80
	cam.current = true
	root.add_child(cam)
	var gun_root := Node3D.new()
	root.add_child(gun_root)
	gun_root.position = TryHardsViewmodel.HIP_POS
	gun_root.rotation = TryHardsViewmodel.HIP_ROT_EULER
	var rig := TryHardsFpvBsRig.new()
	gun_root.add_child(rig)
	await process_frame
	await process_frame
	print("rig active=", rig.active)
	# Frame-stepped: pause the player and seek per frame below, so
	# wall-clock render time cannot advance clips early.
	# Timeline: [seconds, clip, clip_speed, pose] pose: hip/ads/sprint
	var timeline := [
		[2.0, "idle", 1.0, "hip"],
		[6.0, "walk", 1.0, "hip"],
		[2.0, "run", 1.0, "hip"],
		[1.5, "idle", 1.0, "ads"],
		[2.3, "reload", 1.0 / 2.3, "hip"],
		[1.2, "idle", 1.0, "sprint"],
	]
	var frame := 0
	var pose_from_pos: Vector3 = gun_root.position
	var pose_from_rot: Vector3 = gun_root.rotation
	for seg in timeline:
		var secs: float = seg[0]
		rig.force_clip(seg[1], seg[2])
		rig.player.pause()
		var target_pos: Vector3
		var target_rot: Vector3
		match seg[3]:
			"ads":
				target_pos = TryHardsViewmodel.ADS_POS
				target_rot = TryHardsViewmodel.ADS_ROT_EULER
			"sprint":
				target_pos = TryHardsViewmodel.HIP_POS + Vector3(0, -0.9, 0)
				target_rot = TryHardsViewmodel.HIP_ROT_EULER + Vector3(0.3, 0, 0)
			_:
				target_pos = TryHardsViewmodel.HIP_POS
				target_rot = TryHardsViewmodel.HIP_ROT_EULER
		var frames := int(secs * FPS)
		for i in frames:
			# Pose blend over the first 0.35 s of the segment.
			var k := clampf(float(i) / (0.35 * FPS), 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			gun_root.position = pose_from_pos.lerp(target_pos, k)
			gun_root.rotation = pose_from_rot.lerp(target_rot, k)
			# Ground scrolls while walking/running (motion reference).
			if seg[1] == "walk":
				ground.position.z = -8.0 + fmod(float(frame) / FPS * 2.2, 4.0)
			elif seg[1] == "run":
				ground.position.z = -8.0 + fmod(float(frame) / FPS * 4.5, 4.0)
			# Seek to this frame's clip time (looping clips wrap),
			# then solve IK with the frame delta for blend ramps.
			var clip_t := float(i) / FPS * float(seg[2])
			var clip_len := rig.clip_length(seg[1])
			if clip_len > 0.0:
				clip_t = fmod(clip_t, clip_len) if seg[1] in ["idle", "walk", "run"] else minf(clip_t, clip_len - 0.001)
			rig.player.seek(clip_t, true)
			rig.advance(1.0 / FPS)
			await process_frame
			var img := root.get_texture().get_image()
			img.save_jpg("%s/f%04d.jpg" % [OUT_DIR, frame], 0.92)
			frame += 1
		pose_from_pos = target_pos
		pose_from_rot = target_rot
	print("CAPTURE DONE frames=", frame)
	quit(0)
