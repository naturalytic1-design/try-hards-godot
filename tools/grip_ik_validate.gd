extends Node3D
## Grip IK validation (Patrick 2026-12-20): CAR-15 / AK74U (mega_ak)
## / Madson D9 / Colt 1911, TPS + FPV, ready / sprint / reload.
## TPS: BoneAttachment3D socket + HandIKDriver CCD, palm/wrist
## distances to grip+foregrip markers. FPV: BoneAttachment3D +
## WeaponGripOffset, SkeletonIK3D both arms; palm error vs the pose
## target AND vs the independently measured profile contact (the
## pose target is self-referential when pose data is wrong/stale).
## Close stills rendered for contact judgement. No baked pose is
## deleted or altered by this check.
const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## xvfb-run -a godot --path . --resolution 960x720 res://tools/grip_ik_validate.tscn
const STEP := 1.0 / 30.0
const OUT := "res://out/grip-ik/"
# label, TPS gun id, FPV viewmodel id, is_rifle (TPS reload clip)
const GUNS := [
	["car15", "car15", "car15", true],
	["ak74u", "ak47", "mega_ak", true],
	["d9", "glock", "madson_d9", false],
	["1911", "colt1911", "colt_1911", false],
]
var anim: CharacterAnimation
var rig: TryHardsFpvBsRig
var cam: Camera3D
var tag: Label

func _ready() -> void:
	get_window().size = Vector2i(960, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.9
	we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0); sun.light_energy = 1.2
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new(); plane.size = Vector2(30, 30)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.25, 0.26, 0.29)
	plane.material = gm; ground.mesh = plane; add_child(ground)
	cam = Camera3D.new(); cam.fov = 42; cam.near = 0.02; cam.current = true
	add_child(cam)
	var layer := CanvasLayer.new(); add_child(layer)
	tag = Label.new(); tag.position = Vector2(20, 14)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(tag)
	anim = CharacterAnimation.new(); add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_run()

func _drive(steps: int, speed: float, state: int, ads := false) -> void:
	for i in steps:
		anim.drive_remote(speed, state, ads)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()

func _shot(file: String, pos: Vector3, look: Vector3, label: String) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	tag.text = label
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT + file + ".png")

func _tps_snap(gun: String, state: String) -> void:
	# Close three-quarter + side: hands/gun fill frame for contact.
	await _shot("tps-%s-%s-tq" % [gun, state],
		Vector3(0.85, 1.5, -1.25), Vector3(0, 1.2, 0),
		"TPS %s %s tq" % [gun, state])
	await _shot("tps-%s-%s-side" % [gun, state],
		Vector3(1.55, 1.4, 0), Vector3(0, 1.2, 0),
		"TPS %s %s side" % [gun, state])
	var palm := anim.palm_contact_distances()
	var wrist := anim.hand_marker_distances()
	var merged := anim.tps_weapon_model().get_node_or_null("MergedGun") as MeshInstance3D
	var surf := merged.mesh.get_surface_count() if merged != null else -1
	print("[GRIPIK-TPS] %s %s palm_r=%.3f palm_l=%.3f wrist_r=%.3f wrist_l=%.3f ik=%s fingers=%s model=%s merged_surfaces=%d" % [
		gun, state, palm.x, palm.y, wrist.x, wrist.y,
		str(anim.ik_weights().snapped(Vector2.ONE * 0.01)),
		anim.finger_pose_name(), anim.tps_weapon_model().name, surf])

func _run_tps() -> void:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	for spec in GUNS:
		var gun: String = spec[0]
		anim.set_tps_weapon(spec[1])
		_drive(60, 0.0, I)
		await _tps_snap(gun, "ready")
		_drive(60, 5.5, M)
		await _tps_snap(gun, "sprint")
		_drive(30, 0.0, I, true)
		anim.play_reload(spec[3], 2.0)
		_drive(28, 0.0, I, true)
		await _tps_snap(gun, "reload")
		_drive(75, 0.0, I)
		await _tps_snap(gun, "ready-after-reload")

func _fpv_step(frames: int) -> void:
	for i in frames:
		rig.advance(1.0 / 60.0)

func _fpv_snap(gun: String, state: String) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig.advance(0.0)
	# Rig at y=1.0, muzzle -Z: side + three-quarter close-ups.
	await _shot("fpv-%s-%s-side" % [gun, state],
		Vector3(0.62, 1.12, -0.10), Vector3(0, 1.04, -0.10),
		"FPV %s %s side" % [gun, state])
	await _shot("fpv-%s-%s-tq" % [gun, state],
		Vector3(0.45, 1.28, -0.55), Vector3(0, 1.02, -0.08),
		"FPV %s %s tq" % [gun, state])
	var gun_xf := Transform3D(Basis.from_euler(rig.clip_rot), rig.clip_pos)
	var palm_meas_r := rig.palm_rig_pos("R").distance_to(
		gun_xf * rig.contact_right_grip)
	var palm_meas_l := rig.palm_rig_pos("L").distance_to(
		gun_xf * rig.contact_left_support)
	var err := rig.palm_contact_errors()
	var w := rig.interaction_weights()
	print("[GRIPIK-FPV] %s %s palm_err_r=%.3f palm_err_l=%.3f palm_meas_r=%.3f palm_meas_l=%.3f wrist_r=%s wrist_l=%s palm_r=%s palm_l=%s weights=%s pose_loaded=%s pose_left_support=%s" % [
		gun, state, err.x, err.y, palm_meas_r, palm_meas_l,
		str(rig.wrist_rig_pos("R").snapped(Vector3.ONE * 0.001)),
		str(rig.wrist_rig_pos("L").snapped(Vector3.ONE * 0.001)),
		str(rig.palm_rig_pos("R").snapped(Vector3.ONE * 0.001)),
		str(rig.palm_rig_pos("L").snapped(Vector3.ONE * 0.001)),
		str(w), str(rig.pose_data_loaded),
		str(rig._contact("left_support", Vector3.ZERO).snapped(Vector3.ONE * 0.001))])

func _run_fpv() -> void:
	anim.visible = false
	rig = TryHardsFpvBsRig.new()
	rig.position = Vector3(0, 1.0, 0)
	add_child(rig)
	rig.auto_advance = false
	rig.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("[GRIPIK-FPV] attach bone=%s socket_l=%s ik_l=%s->%s ik_r=%s->%s" % [
		rig.weapon_attachment.bone_name, rig.left_weapon_socket.bone_name,
		rig.left_arm_ik.root_bone, rig.left_arm_ik.tip_bone,
		rig.right_arm_ik.root_bone, rig.right_arm_ik.tip_bone])
	for spec in GUNS:
		var gun: String = spec[0]
		rig.set_weapon_viewmodel(spec[2])
		rig.force_clip("idle")
		_fpv_step(60)
		await _fpv_snap(gun, "ready")
		rig.force_clip("run")
		_fpv_step(60)
		await _fpv_snap(gun, "sprint")
		rig.force_clip("reload", 1.0 / 2.3)
		_fpv_step(int(2.3 * 0.54 * 60.0)) # mag out, left hand on it
		await _fpv_snap(gun, "reload")
	# Worst-case stale-pose probe: AK again straight after the 1911.
	rig.set_weapon_viewmodel("mega_ak")
	rig.force_clip("idle")
	_fpv_step(60)
	await _fpv_snap("ak74u-after-1911", "ready")

func _run() -> void:
	await _run_tps()
	await _run_fpv()
	print("[GRIPIK] done")
	get_tree().quit()
