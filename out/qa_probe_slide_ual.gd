## Slide probe (UAL) — Stream C, BUILD 11 (NOT part of the game).
## Side view of the UAL2 slide + slide-cancel at PvP distance
## (~4.5 m), the distance the pose is judged at (third-person read
## on another player). Same frame-accurate manual advance as the
## showcase. The driver loads the UAL2 rig; setup() pulls in Stream
## B's merged UAL library itself, so no caller libraries are passed.
## Run: xvfb-run -a --server-args="-screen 0 960x540x24" godot --path .
##   res://out/qa_probe_slide_ual.tscn
## Frames land in res://out/slide_probe_frames_ual/frame_%04d.png (20 fps).
extends Node3D

const RIG_PATH := "res://assets/characters/character-ual2-standard.glb"
const FPS := 20
const STEP := 1.0 / FPS
const OUT_DIR := "res://out/slide_probe_frames_ual"

const SEGMENTS := [
	["SLIDE", 2.0, "slide"],
	["SLIDE-CANCEL", 2.5, "slide_cancel"],
]

var _anim: CharacterAnimation
var _tag: Label3D
var _seg_idx := 0
var _seg_elapsed := 0.0
var _frame := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_environment()
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.0, 4.5)
	cam.fov = 42.0
	add_child(cam)
	cam.look_at(Vector3(0.0, 0.6, 0.0))
	cam.current = true
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	_anim = CharacterAnimation.new()
	_anim.name = "SlideProbeAnim"
	add_child(_anim)
	_anim.setup(rig_scene)
	# Side view: the rig faces +X (screen right). Same 3/4-front
	# distance as the showcase (~4.5 m) — PvP distance.
	_anim.rotation.y = PI / 2.0
	_anim.anim_tree.process_mode = Node.PROCESS_MODE_DISABLED
	# The phase machine must advance by the same step the tree does.
	_anim.set_manual_advance_step(STEP)
	_tag = Label3D.new()
	_tag.text = SEGMENTS[0][0]
	_tag.position = Vector3(0.0, 2.35, 0.0)
	_tag.font_size = 96
	_tag.pixel_size = 0.005
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.modulate = Color.WHITE
	_tag.outline_size = 16
	_tag.outline_modulate = Color.BLACK
	add_child(_tag)
	print("[SLIDE-PROBE-UAL] ready, %d segments (rig profile %d)" % [SEGMENTS.size(), _anim.rig_profile()])

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.6)
	sky_mat.ground_bottom_color = Color(0.2, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.55)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.4, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.62, 0.58)
	floor_mesh.material_override = mat
	add_child(floor_mesh)

func _drive_for(mode: String, elapsed: float) -> void:
	match mode:
		"slide":
			_anim.drive_remote(6.6, CharacterAnimation.RemoteState.SLIDE)
		"slide_cancel":
			if elapsed < 0.8:
				_anim.drive_remote(6.6, CharacterAnimation.RemoteState.SLIDE)
			else:
				_anim.drive_remote(5.5, CharacterAnimation.RemoteState.MOVE)

func _process(_delta: float) -> void:
	if _seg_idx >= SEGMENTS.size():
		return
	var seg: Array = SEGMENTS[_seg_idx]
	var label: String = seg[0]
	var dur: float = seg[1]
	var mode: String = seg[2]
	if _seg_elapsed == 0.0:
		_tag.text = label
		print("[SLIDE-PROBE-UAL] segment %d/%d: %s (%.1fs)" % [_seg_idx + 1, SEGMENTS.size(), label, dur])
	_drive_for(mode, _seg_elapsed)
	_anim.anim_tree.advance(STEP)
	_seg_elapsed += STEP
	_frame += 1
	var img: Image = get_viewport().get_texture().get_image()
	var path := "%s/frame_%04d.png" % [OUT_DIR, _frame]
	img.save_png(path)
	if _seg_elapsed >= dur:
		_seg_idx += 1
		_seg_elapsed = 0.0
		if _seg_idx >= SEGMENTS.size():
			print("[SLIDE-PROBE-UAL] DONE %d frames" % _frame)
			get_tree().quit()
