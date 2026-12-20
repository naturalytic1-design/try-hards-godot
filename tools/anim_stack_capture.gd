extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Anim-stack tune capture (Patrick 2026-12-17): same sequence before/after.
## Usage: godot --path . --resolution 960x540 res://tools/anim_stack_capture.tscn -- before
const FPS := 20
const STEP := 1.0 / FPS
var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var frame := 0
var out_dir := "res://out/anim-stack/before/"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = "res://out/anim-stack/%s/" % args[0]
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "frames"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "stills"))
	_build_set()
	body = Node3D.new(); add_child(body)
	anim = CharacterAnimation.new(); body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	var rig: Node = anim.get_child(0)
	if rig is Node3D: (rig as Node3D).rotation.y = PI
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var layer := CanvasLayer.new(); add_child(layer)
	tag = Label.new(); tag.position = Vector2(24, 18)
	tag.add_theme_font_size_override("font_size", 34)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55); mat.sky_horizon_color = Color(0.6, 0.7, 0.8)
	mat.ground_bottom_color = Color(0.1, 0.1, 0.12); mat.ground_horizon_color = Color(0.6, 0.7, 0.8)
	sky.sky_material = mat; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0); sun.shadow_enabled = true; add_child(sun)
	var gmat := StandardMaterial3D.new(); gmat.albedo_color = Color(0.3, 0.33, 0.38)
	var plane := PlaneMesh.new(); plane.size = Vector2(60, 60); plane.material = gmat
	var ground := MeshInstance3D.new(); ground.mesh = plane; add_child(ground)
	# Flat physics ground y=0 (foot IK raycast target).
	var sb := StaticBody3D.new(); add_child(sb)
	var cs := CollisionShape3D.new()
	var wbs := WorldBoundaryShape3D.new(); cs.shape = wbs; sb.add_child(cs)
	# Side slope at x=6: rises toward +X at 20 deg, surface y=0.35 at x=6.
	var ramp_mat := StandardMaterial3D.new(); ramp_mat.albedo_color = Color(0.55, 0.42, 0.25)
	var ramp_mesh := BoxMesh.new(); ramp_mesh.size = Vector3(3.0, 0.1, 3.0); ramp_mesh.material = ramp_mat
	var ramp := MeshInstance3D.new(); ramp.mesh = ramp_mesh
	ramp.position = Vector3(6, 0.30, 0); ramp.rotation_degrees.z = 20.0; add_child(ramp)
	var rsb := StaticBody3D.new(); rsb.position = ramp.position; rsb.rotation = ramp.rotation; add_child(rsb)
	var rcs := CollisionShape3D.new()
	var rbox := BoxShape3D.new(); rbox.size = Vector3(3.0, 0.1, 3.0); rcs.shape = rbox; rsb.add_child(rcs)
	cam = Camera3D.new(); cam.fov = 50; cam.current = true; add_child(cam)

func _snap(still := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + "frames/f%04d.png" % frame)
	if still != "": img.save_png(out_dir + "stills/" + still + ".png")
	frame += 1

# seg: [label, cam_yaw, dist, height, look_h, body_pos, phases]
# phase: [secs, state, speed, dir, ads, turn_rate, action]
func _segs() -> Array:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	var SL := CharacterAnimation.RemoteState.SLIDE
	return [
		["IDLE BREATHING", 2.4, 2.6, 1.4, 0.95, Vector3.ZERO,
			[[2.0, I, 0.0, Vector2(0, 1), false, 0.0, ""]]],
		["ADS FIRE RECOIL", 2.4, 2.6, 1.45, 1.0, Vector3.ZERO,
			[[0.6, M, 0.0, Vector2(0, 1), true, 0.0, ""], [1.6, M, 0.0, Vector2(0, 1), true, 0.0, "fire"]]],
		["WALK TURN BANK", PI / 2.0, 3.2, 1.4, 0.9, Vector3.ZERO,
			[[1.0, M, 4.8, Vector2(0, 1), false, 0.0, ""], [1.4, M, 4.8, Vector2(0.7, 0.7), false, 2.6, ""]]],
		["SPRINT STRAFE", PI, 3.2, 1.4, 0.9, Vector3.ZERO,
			[[1.8, M, 5.5, Vector2(1, 0.3), false, -1.5, ""]]],
		["SLOPE FOOT IK IDLE", PI, 2.8, 1.3, 0.75, Vector3(6, 0.355, 0),
			[[2.0, I, 0.0, Vector2(0, 1), false, 0.0, ""]]],
		["SLOPE FOOT IK WALK", PI / 2.0, 3.0, 1.3, 0.8, Vector3(6, 0.355, 0),
			[[1.8, M, 2.5, Vector2(0, 1), false, 0.0, ""]]],
		["SLIDE", PI / 2.0, 3.4, 1.3, 0.7, Vector3.ZERO,
			[[0.8, M, 5.5, Vector2(0, 1), false, 0.0, ""], [1.4, SL, 5.0, Vector2(0, 1), false, 0.0, ""],
			 [1.0, M, 4.8, Vector2(0, 1), false, 0.0, ""]]],
		["RELOAD UNTOUCHED", 2.4, 2.8, 1.45, 1.0, Vector3.ZERO,
			[[0.6, I, 0.0, Vector2(0, 1), false, 0.0, ""], [2.2, I, 0.0, Vector2(0, 1), false, 0.0, "reload"]]],
	]

func _run() -> void:
	for i in 10:
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		anim.anim_tree.advance(STEP); anim.pump_modifiers()
	frame = 0
	for seg in _segs():
		tag.text = seg[0]
		print("SEG ", seg[0])
		body.position = seg[5]
		var total := 0.0
		for ph in seg[6]: total += float(ph[0])
		var still_at := int(total * FPS * 0.62)
		var step_i := 0
		var fired := false
		for ph in seg[6]:
			var steps := int(float(ph[0]) * FPS)
			for i in steps:
				if ph[6] == "fire" and i % 4 == 0: anim.play_fire()
				if ph[6] == "reload" and not fired:
					anim.play_reload(true, 2.0); fired = true
				anim.drive_remote(float(ph[2]), int(ph[1]), bool(ph[4]), ph[3],
					0.0, 0.0, 0, float(ph[5]))
				anim.anim_tree.advance(STEP)
				anim.pump_modifiers()
				if seg[5] == Vector3.ZERO:
					var dir: Vector2 = ph[3]
					body.position += Vector3(dir.x, 0, -dir.y).normalized() * float(ph[2]) * STEP \
						if dir.length() > 0.01 else Vector3.ZERO
					body.position.y = 0.0
				var yaw: float = seg[1]
				cam.global_position = body.global_position \
					+ Vector3(sin(yaw), 0, cos(yaw)) * float(seg[2]) + Vector3(0, float(seg[3]), 0)
				cam.look_at(body.global_position + Vector3(0, float(seg[4]), 0), Vector3.UP)
				await _snap(seg[0].to_lower().replace(" ", "_") if step_i == still_at else "")
				step_i += 1
	print("ANIM STACK CAPTURE DONE frames=", frame)
	get_tree().quit()
