extends Node3D
## TPV anim audit B (2026-12-24): crouch/prone/mantle/dive/idle/omni,
## capsule heights, transition pops. drive_remote sequences at 20 fps,
## manual tree advance, translucent capsule overlay eased at the real
## 4 m/s toward the stance target (player_movement._update_pose_height).
## Per segment prints pelvis/head/foot metrics + max per-frame bone
## delta (pop metric). Frames: out/tpv-audit-b/frames/f####.png
##   xvfb-run -a godot --path . --resolution 960x540 \
##     res://tools/tpv_anim_audit_b_dec24.tscn
## Probe (no render): capsule clamp + clip lengths.
##   godot --headless --path . res://tools/tpv_anim_audit_b_dec24.tscn -- probe

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
const FPS := 20
const STEP := 1.0 / FPS
const OUT := "res://out/tpv-audit-b/"

var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var frame := 0
var capsule_mesh: MeshInstance3D
var capsule_h := 1.8
var _pelvis_i := -1
var _head_i := -1
var _foot_l_i := -1
var _foot_r_i := -1

func _ready() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	body = Node3D.new()
	add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(rig_scene, extra, null)
	var rig: Node = anim.get_child(0)
	if rig is Node3D:
		(rig as Node3D).rotation.y = PI
	_pelvis_i = anim.skeleton.find_bone("pelvis")
	_head_i = anim.skeleton.find_bone("Head")
	_foot_l_i = anim.skeleton.find_bone("foot_l")
	_foot_r_i = anim.skeleton.find_bone("foot_r")
	if OS.get_cmdline_user_args().has("probe"):
		_probe()
		get_tree().quit()
		return
	anim.set_manual_advance_step(STEP)
	if anim.anim_tree != null:
		anim.anim_tree.callback_mode_process = AnimationTree.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_build_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "frames"))
	await _run()
	get_tree().quit()

func _probe() -> void:
	# CapsuleShape3D height clamp: radius 0.4, prone target 0.68.
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cap.height = move_toward(cap.height, GameConfig.PRONE_CAPSULE_HEIGHT, 10.0)
	print("PROBE capsule r=0.4 target_h=%.2f actual_h=%.3f min_h=%.2f" % [
		GameConfig.PRONE_CAPSULE_HEIGHT, cap.height, 2.0 * cap.radius])
	var cap2 := CapsuleShape3D.new()
	cap2.radius = 0.34
	cap2.height = GameConfig.PRONE_CAPSULE_HEIGHT
	print("PROBE capsule r=0.34 actual_h=%.3f" % cap2.height)
	var ap: AnimationPlayer = anim.anim_player
	for clip in ["fresh/Idle_Fresh", "extra/Idle", "extra/Crouch_Idle",
			"fresh/Crouch_Fresh", "fresh/Prone_Idle_Fresh",
			"fresh/Prone_Crawl_Fresh", "fresh/Dive_Fresh",
			"extra/ClimbUp_1m", "fresh/Mantle_Fresh",
			"rigfix/ProneEntry", "rigfix/ProneExit", "extra/LayToIdle",
			"cinevva/crouch_enter", "cinevva/crouch_exit",
			"wz/dive_recover"]:
		if ap.has_animation(clip):
			var a: Animation = ap.get_animation(clip)
			print("PROBE clip %s len=%.3f loop=%d" % [clip, a.length, a.loop_mode])
		else:
			print("PROBE clip %s MISSING" % clip)
	print("PROBE has_dive=", anim.get("_has_dive"),
		" fresh_dive=", anim.get("_has_fresh_dive"),
		" has_mantle=", anim.get("_has_mantle"),
		" fresh_mantle=", anim.get("_has_fresh_mantle"),
		" has_prone=", anim.get("_has_prone"),
		" fresh_prone=", anim.get("_has_fresh_prone"),
		" fresh_idle=", anim.get("_has_fresh_idle"),
		" fresh_crouch=", anim.get("_has_fresh_crouch"),
		" crouch_trans=", anim.get("_has_crouch_trans"),
		" dive_recover=", anim.get("_has_dive_recover"))
	print("PROBE bones pelvis=%d head=%d foot_l=%d foot_r=%d" % [
		_pelvis_i, _head_i, _foot_l_i, _foot_r_i])
	# Packed-template capsule sharing (bot template pattern in main.gd):
	# pack a body+shape, instantiate twice, mutate one height.
	var tmpl := CharacterBody3D.new()
	tmpl.name = "Bot"
	var tsh := CollisionShape3D.new()
	tsh.name = "CollisionShape3D"
	var tcap := CapsuleShape3D.new()
	tcap.radius = 0.4
	tcap.height = 1.8
	tsh.shape = tcap
	tsh.position = Vector3(0, 0.9, 0)
	tmpl.add_child(tsh)
	tsh.owner = tmpl
	var packed := PackedScene.new()
	packed.pack(tmpl)
	var b1: Node = packed.instantiate()
	var b2: Node = packed.instantiate()
	var s1 := (b1.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	var s2 := (b2.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	s1.height = 0.68
	print("PROBE packed capsule shared=", s1 == s2,
		" b1_h=%.2f b2_h=%.2f local_to_scene=%s" % [s1.height, s2.height, s1.resource_local_to_scene])
	b1.free()
	b2.free()
	tmpl.free()

func _build_stage() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.34, 0.38)
	ground.material_override = gm
	add_child(ground)
	# 0.5 m grid stripes + facing stripe (+Z cyan) so height/dir read.
	for i in range(-4, 5):
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(4.0, 0.005, 0.02)
		stripe.mesh = box
		stripe.position = Vector3(0, 0.003, float(i) * 0.5)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.45, 0.47, 0.52)
		stripe.material_override = sm
		add_child(stripe)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.62, 0.72)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.75, 0.85)
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	cam = Camera3D.new()
	add_child(cam)
	# Capsule overlay: translucent cylinder, height = eased capsule_h.
	capsule_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.4
	cyl.height = 1.0
	capsule_mesh.mesh = cyl
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(1.0, 0.25, 0.25, 0.22)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	capsule_mesh.material_override = cm
	body.add_child(capsule_mesh)
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(16, 12)
	tag.add_theme_font_size_override("font_size", 26)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

# phase: [secs, state_name, speed, move_dir, body_y_from, body_y_to]
func _segs() -> Array:
	var F := Vector2(0, 1)
	var B := Vector2(0, -1)
	var L := Vector2(-1, 0)
	var R := Vector2(1, 0)
	var FL := Vector2(-0.707, 0.707)
	var FR := Vector2(0.707, 0.707)
	return [
		["IDLE 3s", [[3.0, "IDLE", 0.0, F, 0.0, 0.0]]],
		["CROUCH enter/walk omni/exit", [
			[1.0, "IDLE", 0.0, F, 0.0, 0.0],
			[1.5, "CROUCH", 0.0, F, 0.0, 0.0],
			[1.5, "CROUCH", 2.5, F, 0.0, 0.0],
			[1.2, "CROUCH", 2.5, B, 0.0, 0.0],
			[1.2, "CROUCH", 2.5, L, 0.0, 0.0],
			[1.2, "CROUCH", 2.5, FR, 0.0, 0.0],
			[1.5, "IDLE", 0.0, F, 0.0, 0.0]]],
		["PRONE enter/crawl omni/exit", [
			[1.0, "IDLE", 0.0, F, 0.0, 0.0],
			[2.0, "PRONE", 0.0, F, 0.0, 0.0],
			[1.5, "PRONE", 2.0, F, 0.0, 0.0],
			[1.2, "PRONE", 2.0, B, 0.0, 0.0],
			[1.2, "PRONE", 2.0, R, 0.0, 0.0],
			[2.0, "IDLE", 0.0, F, 0.0, 0.0]]],
		["CROUCH->PRONE->CROUCH", [
			[1.2, "CROUCH", 0.0, F, 0.0, 0.0],
			[2.0, "PRONE", 0.0, F, 0.0, 0.0],
			[2.0, "CROUCH", 0.0, F, 0.0, 0.0],
			[1.2, "IDLE", 0.0, F, 0.0, 0.0]]],
		["DIVE->PRONE->stand", [
			[1.0, "MOVE", 5.5, F, 0.0, 0.0],
			[0.7, "DIVE", 6.8, F, 0.0, 0.35],
			[2.0, "PRONE", 0.0, F, 0.0, 0.0],
			[2.0, "IDLE", 0.0, F, 0.0, 0.0]]],
		["DIVE->stand recover", [
			[1.0, "MOVE", 5.5, F, 0.0, 0.0],
			[0.7, "DIVE", 6.8, F, 0.0, 0.35],
			[2.0, "IDLE", 0.0, F, 0.0, 0.0]]],
		["MANTLE low 0.5s climb 1.0m", [
			[0.8, "IDLE", 0.0, F, 0.0, 0.0],
			[0.5, "MANTLE", 0.0, F, 0.0, 1.0],
			[1.5, "IDLE", 0.0, F, 1.0, 1.0]]],
		["MANTLE container 0.9s climb 2.0m", [
			[0.8, "IDLE", 0.0, F, 0.0, 0.0],
			[0.9, "MANTLE", 0.0, F, 0.0, 2.0],
			[1.5, "IDLE", 0.0, F, 2.0, 2.0]]],
		["OMNI sprint dirs", [
			[1.2, "MOVE", 5.5, F, 0.0, 0.0],
			[1.2, "MOVE", 5.5, FL, 0.0, 0.0],
			[1.2, "MOVE", 5.5, L, 0.0, 0.0],
			[1.2, "MOVE", 5.5, B, 0.0, 0.0],
			[1.2, "MOVE", 5.5, R, 0.0, 0.0],
			[1.2, "MOVE", 5.5, FR, 0.0, 0.0]]],
		["OMNI tac dirs", [
			[1.2, "MOVE", 7.0, F, 0.0, 0.0],
			[1.2, "MOVE", 7.0, L, 0.0, 0.0],
			[1.2, "MOVE", 7.0, B, 0.0, 0.0],
			[1.0, "IDLE", 0.0, F, 0.0, 0.0]]],
		["SLIDE->PRONE", [
			[1.0, "MOVE", 5.5, F, 0.0, 0.0],
			[1.1, "SLIDE", 6.6, F, 0.0, 0.0],
			[2.0, "PRONE", 0.0, F, 0.0, 0.0],
			[1.5, "IDLE", 0.0, F, 0.0, 0.0]]],
	]

func _capsule_target(state_name: String) -> float:
	match state_name:
		"CROUCH":
			return 1.34
		"PRONE", "DIVE":
			return GameConfig.PRONE_CAPSULE_HEIGHT
		"SLIDE":
			return GameConfig.SLIDE_CAPSULE_HEIGHT
		_:
			return 1.8

func _bone_y(idx: int) -> float:
	if idx < 0:
		return -999.0
	# get_bone_global_pose is skeleton-space; add body lift for world Y.
	return anim.skeleton.get_bone_global_pose(idx).origin.y + body.position.y

func _run() -> void:
	var manifest := FileAccess.open(OUT + "manifest.txt", FileAccess.WRITE)
	for seg in _segs():
		tag.text = seg[0]
		body.position = Vector3.ZERO
		body.rotation.y = 0.0
		capsule_h = 1.8
		var start := frame
		var prev_pelvis := -999.0
		var prev_head := -999.0
		var max_dpelvis := 0.0
		var max_dhead := 0.0
		var pelvis_min := 999.0
		var pelvis_max := -999.0
		var head_max := -999.0
		var foot_min := 999.0
		var worst_frame := -1
		for phase in seg[1]:
			var steps := int(round(float(phase[0]) * FPS))
			var state: int = CharacterAnimation.RemoteState[phase[1]]
			for i in steps:
				var f := float(i + 1) / float(maxi(steps, 1))
				body.position.y = lerpf(float(phase[4]), float(phase[5]),
					smoothstep(0.0, 1.0, f))
				capsule_h = move_toward(capsule_h,
					_capsule_target(phase[1]), STEP * 4.0)
				capsule_mesh.scale = Vector3(1.0, capsule_h, 1.0)
				capsule_mesh.position = Vector3(0, capsule_h / 2.0, 0)
				anim.drive_remote(float(phase[2]), state, false,
					phase[3], 0.0, 0.0, 0, 0.0)
				if anim.anim_tree != null:
					anim.anim_tree.advance(STEP)
				if anim.has_method("pump_modifiers"):
					anim.pump_modifiers()
				var py := _bone_y(_pelvis_i)
				var hy := _bone_y(_head_i)
				var fy := minf(_bone_y(_foot_l_i), _bone_y(_foot_r_i))
				if prev_pelvis > -900.0:
					var dp := absf(py - prev_pelvis)
					if dp > max_dpelvis:
						max_dpelvis = dp
						worst_frame = frame
					max_dhead = maxf(max_dhead, absf(hy - prev_head))
				prev_pelvis = py
				prev_head = hy
				pelvis_min = minf(pelvis_min, py)
				pelvis_max = maxf(pelvis_max, py)
				head_max = maxf(head_max, hy)
				foot_min = minf(foot_min, fy)
				tag.text = "%s  cap=%.2f pelvis=%.2f head=%.2f" % [
					seg[0], capsule_h, py, hy]
				_place_cam()
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.save_png(OUT + "frames/f%04d.png" % frame)
				frame += 1
		var line := "SEG %s frames %d-%d pelvis[%.2f..%.2f] head_max=%.2f foot_min=%.2f max_dpelvis/frame=%.3f@f%d max_dhead=%.3f" % [
			seg[0], start, frame - 1, pelvis_min, pelvis_max, head_max,
			foot_min, max_dpelvis, worst_frame, max_dhead]
		manifest.store_line(line)
		print(line)
	manifest.close()
	print("DONE frames=", frame)

func _place_cam() -> void:
	var yaw := 2.4
	cam.position = Vector3(sin(yaw) * 3.4, 1.5 + body.position.y * 0.7,
		cos(yaw) * 3.4)
	cam.look_at(Vector3(0, 0.75 + body.position.y * 0.7, 0), Vector3.UP)
