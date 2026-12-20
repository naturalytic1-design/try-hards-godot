extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Crouch-transition + turn-in-place showcase / probe (Patrick 2026-12-20).
## Probe mode (no rendering): prints pelvis heights of the clips involved.
##   godot --headless --path . res://tools/crouch_turn_showcase.tscn -- probe
## Render mode: contact-sheet sequences via drive_remote, manual tree
## advance 1/20 s per captured frame (rig_overhaul_showcase pattern).
##   xvfb-run -a godot --path . --resolution 960x540 \
##     res://tools/crouch_turn_showcase.tscn
## Frames: out/crouch-turn/frames/f####.png + manifest.txt

const FPS := 20
const STEP := 1.0 / FPS
const OUT := "res://out/crouch-turn/"

var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var frame := 0
var cam_yaw := 2.4
var cam_dist := 3.0
var cam_height := 1.4
var look_h := 0.8
var desired_yaw := 0.0 # turn-in-place: parent (camera/replicated) yaw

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
		(rig as Node3D).rotation.y = PI # UAL faces +Z, body faces -Z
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
	var ap: AnimationPlayer = anim.anim_player
	print("has_crouch_trans=", anim.get("_has_crouch_trans"), " fresh_slide=", anim.get("_has_fresh_slide"),
		" fresh_recover=", anim.get("_has_fresh_recover"), " turn=", anim.get("_has_turn"),
		" slide_exit_len=", anim.get("_slide_exit_len"), " slide_start_len=", anim.get("_slide_start_len"))
	for clip in ["extra/Idle", "extra/Crouch_Idle", "fresh/Crouch_Fresh",
			"cinevva/crouch_enter", "cinevva/crouch_exit",
			"fresh/Slide_Fresh", "fresh/Slide_Sustain_Fresh", "fresh/Slide_Recover_Fresh",
			"shooter/bs_turn_left", "shooter/bs_turn_right45"]:
		if not ap.has_animation(clip):
			print(clip, " MISSING")
			continue
		var a: Animation = ap.get_animation(clip)
		var pelvis_t := -1
		var root_t := -1
		for t in range(a.get_track_count()):
			var p := str(a.track_get_path(t))
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D and p.ends_with(":pelvis"):
				pelvis_t = t
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and p.ends_with(":pelvis"):
				root_t = t
		var ys: Array = []
		for i in range(9):
			var tt := a.length * float(i) / 8.0
			var y := -999.0
			if pelvis_t >= 0:
				y = a.position_track_interpolate(pelvis_t, tt).y
			ys.append("%.3f" % y)
		var yaw0 := 0.0
		var yaw1 := 0.0
		if root_t >= 0:
			yaw0 = rad_to_deg(a.rotation_track_interpolate(root_t, 0.0).get_euler().y)
			yaw1 = rad_to_deg(a.rotation_track_interpolate(root_t, a.length).get_euler().y)
		print(clip, " len=%.3f pelvis_y=" % a.length, ys, " pelvis yaw %.1f->%.1f" % [yaw0, yaw1])
	# World pelvis height per clip (local Y is not comparable across
	# clip families — fresh vs cinevva pelvis conventions differ).
	anim.anim_tree.active = false
	var pelvis_idx: int = anim.skeleton.find_bone("pelvis")
	for clip in ["extra/Idle", "extra/Crouch_Idle", "fresh/Crouch_Fresh",
			"cinevva/crouch_enter", "cinevva/crouch_exit",
			"fresh/Slide_Fresh", "fresh/Slide_Recover_Fresh",
			"shooter/bs_turn_left", "shooter/bs_turn_right45"]:
		if not ap.has_animation(clip):
			continue
		var a: Animation = ap.get_animation(clip)
		var ys: Array = []
		ap.play(clip)
		for i in range(9):
			ap.seek(a.length * float(i) / 8.0, true)
			ys.append("%.3f" % anim.skeleton.get_bone_global_pose(pelvis_idx).origin.y)
		print(clip, " world_pelvis_y=", ys)
	ap.stop()

func _build_stage() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.34, 0.38)
	ground.material_override = gm
	add_child(ground)
	# Facing marker: a stripe on +Z so turn direction reads in stills.
	var stripe := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.02, 2.4)
	stripe.mesh = box
	stripe.position = Vector3(0, 0.01, 1.2)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.1, 0.9, 0.9)
	stripe.material_override = sm
	body.add_child(stripe)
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
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(16, 12)
	tag.add_theme_font_size_override("font_size", 28)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)

# phase: [secs, state, speed, turn_rate]
func _segs() -> Array:
	return [
		["CROUCH ENTER/EXIT", 2.4, [[1.0, "IDLE", 0.0, 0.0], [1.4, "CROUCH", 0.0, 0.0], [1.4, "IDLE", 0.0, 0.0]]],
		["SLIDE TO CROUCH", 2.4, [[1.0, "MOVE", 5.5, 0.0], [1.1, "SLIDE", 6.6, 0.0], [1.6, "CROUCH", 0.0, 0.0], [1.2, "CROUCH", 2.5, 0.0]]],
		["SLIDE TO STAND", 2.4, [[1.0, "MOVE", 5.5, 0.0], [1.1, "SLIDE", 6.6, 0.0], [1.6, "IDLE", 0.0, 0.0]]],
		["TURN LEFT 90", 0.8, [[0.8, "IDLE", 0.0, 0.0], [0.8, "IDLE", 0.0, 1.96], [1.2, "IDLE", 0.0, 0.0]]],
		["TURN RIGHT 180 FAST", 0.8, [[0.8, "IDLE", 0.0, 0.0], [0.8, "IDLE", 0.0, -3.93], [1.2, "IDLE", 0.0, 0.0]]],
		["CROUCH TURN LEFT", 0.8, [[1.0, "CROUCH", 0.0, 0.0], [0.8, "CROUCH", 0.0, 1.96], [1.2, "CROUCH", 0.0, 0.0]]],
	]

func _run() -> void:
	var manifest := FileAccess.open(OUT + "manifest.txt", FileAccess.WRITE)
	for seg in _segs():
		tag.text = seg[0]
		cam_yaw = seg[1]
		desired_yaw = 0.0
		body.rotation.y = 0.0
		var start := frame
		for phase in seg[2]:
			var steps := int(round(float(phase[0]) * FPS))
			for i in steps:
				var state: int = CharacterAnimation.RemoteState[phase[1]]
				var turn_rate := float(phase[3])
				desired_yaw += turn_rate * STEP
				body.rotation.y = desired_yaw
				anim.drive_remote(float(phase[2]), state, false, Vector2(0, 1), 0.0, 0.0, 0, turn_rate)
				if anim.anim_tree != null:
					anim.anim_tree.advance(STEP)
				if anim.has_method("pump_modifiers"):
					anim.pump_modifiers()
				_place_cam()
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.save_png(OUT + "frames/f%04d.png" % frame)
				frame += 1
		manifest.store_line("%s frames %d-%d" % [seg[0], start, frame - 1])
		print(seg[0], " frames ", start, "-", frame - 1)
	manifest.close()
	print("DONE frames=", frame)

func _place_cam() -> void:
	cam.position = Vector3(sin(cam_yaw) * cam_dist, cam_height, cos(cam_yaw) * cam_dist)
	cam.look_at(Vector3(0, look_h, 0), Vector3.UP)
