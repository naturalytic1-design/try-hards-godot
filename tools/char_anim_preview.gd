extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Patrick 2026-12-13: render the third-person character animations.
## Real CharacterAnimation driver (cod-vm-modular) + UAL rig, driven
## via drive_remote() exactly like a remote player / bot, manual tree
## advance 1/20 s per captured frame (BUILD 11 reel method).
## Run: xvfb-run -a --server-args="-screen 0 960x540x24" godot --path . \
##   --resolution 960x540 res://tools/char_anim_preview.tscn
const FPS := 20
const STEP := 1.0 / FPS
const OUT := "res://out/char-anim/"

var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var ground: MeshInstance3D
var tag: Label
var subtag: Label
var frame := 0
var cam_yaw := 2.6 # start rear 3/4 (character faces -Z, camera behind at +Z)
var cam_dist := 2.3
var cam_height := 1.35

# [label, note, secs, mode, speed, cam_yaw_target]
# cam_yaw: 0 = front, PI = rear, PI/2 = character's left side view, -PI/2 = right side
const SEGS := [
	["IDLE", "", 2.5, "idle", 0.0, 2.6],
	["WALK 4.8 m/s", "", 3.0, "fwd", 4.8, 1.57],
	["SPRINT 5.5 m/s", "", 3.0, "fwd", 5.5, 1.57],
	["TAC SPRINT 7.0 m/s", "", 3.0, "fwd", 7.0, 2.6],
	["STRAFE LEFT", "", 2.5, "strafe_l", 3.0, 2.2],
	["STRAFE RIGHT", "", 2.5, "strafe_r", 3.0, 2.2],
	["CROUCH WALK", "", 3.0, "crouch", 2.5, 1.57],
	["PRONE", "prone crawl clip: MISSING (held lie only)", 3.5, "prone", 0.0, 1.57],
	["PRONE EXIT", "", 2.0, "idle", 0.0, 1.57],
	["SLIDE", "", 3.2, "slide", 6.6, 1.57],
	["JUMP", "", 2.2, "jump", 4.8, 1.57],
	["ADS WALK", "Basic Shooter aim-walk clip", 3.0, "ads", 2.0, 1.57],
	["ADS STRAFE LEFT", "aim strafe clip", 2.5, "ads_l", 2.0, 2.2],
	["ADS STRAFE RIGHT", "aim strafe clip", 2.5, "ads_r", 2.0, 2.2],
	["ADS BACKPEDAL", "aim walk-back clip", 2.5, "ads_back", 2.0, 1.57],
	["FIRE (ADS)", "", 2.5, "fire", 0.0, 2.2],
	["RELOAD (rifle)", "", 3.0, "reload", 0.0, 1.57],
	["MM SPRINT TO STOP", "trajectory prediction + stride warp", 3.5, "mm_stop", 5.5, 1.57],
	["MM TURN 90", "orientation warp into strafe", 3.5, "mm_turn", 4.8, 2.6],
	["MM STRAFE REVERSAL", "pose selection on direction flip", 3.5, "mm_reverse", 3.0, 3.14],
	["BACKPEDAL", "Basic Shooter walk-back clip", 2.5, "back", 3.0, 1.57],
	["BACKPEDAL FAST", "banked bs_run_back now wired", 2.5, "back", 4.8, 1.57],
	["TURN IN PLACE", "banked bs_turn clips, idle yaw", 3.5, "turn", 0.0, 2.6],
	["START STOP", "no start/stop clips exist: smooth-damp + MM", 4.0, "start_stop", 5.5, 1.57],
	["GRENADE TOSS", "Basic Shooter toss clip", 3.0, "grenade", 0.0, 2.6],
	["HIT REACTION", "Basic Shooter hit clip", 2.5, "hit", 0.0, 2.6],
	["DEATH", "", 2.5, "dead", 0.0, 1.57],
	["RESPAWN / GET UP", "", 2.5, "idle", 0.0, 1.57],
]

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "frames"))
	_build_set()
	_build_character()
	_build_labels()
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55)
	mat.sky_horizon_color = Color(0.6, 0.7, 0.8)
	mat.ground_bottom_color = Color(0.1, 0.1, 0.12)
	mat.ground_horizon_color = Color(0.6, 0.7, 0.8)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	# Checker ground, 1 m cells — foot slide reads against it.
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var c := Color(0.32, 0.34, 0.38) if ((x / 64) + (y / 64)) % 2 == 0 else Color(0.22, 0.24, 0.28)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_texture = tex
	gmat.uv1_scale = Vector3(100, 100, 1)
	gmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	plane.material = gmat
	ground = MeshInstance3D.new()
	ground.mesh = plane
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 50
	cam.current = true
	add_child(cam)

func _build_character() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	anim = CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	body.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	anim.setup(rig_scene, extra, null)
	var rig: Node = anim.get_child(0)
	if rig is Node3D:
		(rig as Node3D).rotation.y = PI # UAL faces +Z, body faces -Z
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	print("FLAGS fire=", anim.get("_has_fire"), " reload=", anim.get("_has_reload"),
		" reload_rifle=", anim.get("_has_reload_rifle"), " tac=", anim.get("_has_tac"),
		" slide=", anim.get("_has_slide"), " jump=", anim.get("_has_jump"),
		" prone=", anim.get("_has_prone"), " crouch=", anim.get("_has_crouch"),
		" ads=", anim.get("_has_ads"), " respawn=", anim.get("_has_respawn"))

func _build_labels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	tag = Label.new()
	tag.position = Vector2(24, 18)
	tag.add_theme_font_size_override("font_size", 40)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	subtag = Label.new()
	subtag.position = Vector2(26, 66)
	subtag.add_theme_font_size_override("font_size", 22)
	subtag.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	subtag.add_theme_color_override("font_shadow_color", Color.BLACK)
	subtag.add_theme_constant_override("shadow_offset_x", 2)
	subtag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(subtag)

func _update_camera() -> void:
	var off := Vector3(sin(cam_yaw), 0, cos(cam_yaw)) * cam_dist
	cam.global_position = body.global_position + off + Vector3(0, cam_height, 0)
	cam.look_at(body.global_position + Vector3(0, 0.95, 0), Vector3.UP)
	# Ground follows snapped to 2 m so checker cells never swim.
	ground.global_position = Vector3(snappedf(body.global_position.x, 2.0), 0,
		snappedf(body.global_position.z, 2.0))

func _snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(OUT + still_name + ".png")
		print("still ", still_name)
	frame += 1

func _run() -> void:
	# Warm-up so frame 1 is not black / T-pose.
	for i in 10:
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
		anim.anim_tree.advance(STEP)
		anim.pump_modifiers()
	_update_camera()
	await _snap()
	frame = 0 # discard warm-up frame from numbering (file overwritten)
	var only_segs := OS.get_cmdline_user_args()
	for seg in SEGS:
		if not only_segs.is_empty() and not only_segs.has(seg[0]):
			continue
		var label: String = seg[0]
		var note: String = seg[1]
		var secs: float = seg[2]
		var mode: String = seg[3]
		var speed: float = seg[4]
		var yaw_target: float = seg[5]
		tag.text = label
		subtag.text = note
		print("SEG ", label)
		var steps := int(secs * FPS)
		var still_done := false
		var fired_reload := false
		for i in steps:
			var t := float(i) / FPS
			# Ease camera yaw toward segment angle (shortest arc).
			var d := wrapf(yaw_target - cam_yaw, -PI, PI)
			cam_yaw += d * clampf(STEP * 2.2, 0.0, 1.0)
			var vel := Vector3.ZERO
			match mode:
				"idle":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
				"fwd":
					anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
					vel = Vector3(0, 0, -speed)
				"strafe_l":
					anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE, false, Vector2(-1, 0))
					vel = Vector3(-speed, 0, 0)
				"strafe_r":
					anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE, false, Vector2(1, 0))
					vel = Vector3(speed, 0, 0)
				"crouch":
					anim.drive_remote(speed, CharacterAnimation.RemoteState.CROUCH)
					vel = Vector3(0, 0, -speed)
				"prone":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.PRONE)
				"slide":
					if t < 0.8:
						anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)
						vel = Vector3(0, 0, -5.5)
					elif t < 2.0:
						var sp := lerpf(6.6, 3.0, (t - 0.8) / 1.2)
						anim.drive_remote(sp, CharacterAnimation.RemoteState.SLIDE)
						vel = Vector3(0, 0, -sp)
					else:
						anim.drive_remote(4.8, CharacterAnimation.RemoteState.MOVE)
						vel = Vector3(0, 0, -4.8)
				"jump":
					if t < 0.3 or t > 1.15:
						anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
						body.position.y = 0.0
					else:
						anim.drive_remote(speed, CharacterAnimation.RemoteState.JUMP)
						var jt := (t - 0.3) / 0.85
						body.position.y = 1.8 * 4.0 * jt * (1.0 - jt)
					vel = Vector3(0, 0, -speed)
				"ads":
					anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE, true)
					vel = Vector3(0, 0, -speed)
				"fire":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, true)
					if i % 3 == 0:
						anim.play_fire()
				"reload":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, true)
					if not fired_reload and t > 0.3:
						anim.play_reload(true)
						fired_reload = true
				"mm_stop":
					var sp2: float = speed if t < 1.5 else maxf(0.0, speed - (t - 1.5) * 11.0)
					anim.drive_remote(sp2, CharacterAnimation.RemoteState.MOVE if sp2 > 0.1 else CharacterAnimation.RemoteState.IDLE)
					vel = Vector3(0, 0, -sp2)
				"mm_turn":
					if t < 1.5:
						anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE)
						vel = Vector3(0, 0, -speed)
					else:
						anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE, false, Vector2(1, 0))
						vel = Vector3(speed, 0, 0)
				"mm_reverse":
					var dirx: float = -1.0 if t < 1.5 else 1.0
					anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE, false, Vector2(dirx, 0))
					vel = Vector3(dirx * speed, 0, 0)
				"back":
					anim.drive_remote(speed, CharacterAnimation.RemoteState.MOVE, false, Vector2(0, -1))
					vel = Vector3(0, 0, speed)
				"turn":
					var turn_rate := 1.8 if t < 1.75 else -1.8
					body.rotation.y += turn_rate * STEP
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE, false, Vector2(0, 1), 0.0, 0.0, 0, turn_rate)
				"start_stop":
					var sp3 := 0.0
					if t < 0.7:
						sp3 = 0.0
					elif t < 2.0:
						sp3 = speed
					elif t < 2.7:
						sp3 = 0.0
					else:
						sp3 = speed
					anim.drive_remote(sp3, CharacterAnimation.RemoteState.MOVE if sp3 > 0.1 else CharacterAnimation.RemoteState.IDLE)
					vel = Vector3(0, 0, -sp3)
				"grenade":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
					if not fired_reload and t > 0.3:
						anim.play_grenade()
						fired_reload = true
				"hit":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
					if i % 30 == 10:
						anim.play_flinch(1.0)
				"dead":
					anim.drive_remote(0.0, CharacterAnimation.RemoteState.DEAD)
			body.position += vel * STEP
			anim.anim_tree.advance(STEP)
			anim.pump_modifiers()
			_update_camera()
			var still := ""
			if not still_done and t >= secs * 0.55:
				still = label.to_lower().replace(" ", "-").replace("(", "").replace(")", "").replace("/", "-")
				still_done = true
			await _snap(still)
		if mode == "turn":
			body.rotation.y = 0.0
	print("DONE frames=", frame)
	get_tree().quit()
