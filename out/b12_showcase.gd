## BUILD 12 showcase reel — Stream H (NOT part of the game).
## First-person viewmodel WITH the Stream A IK hands, in the BUILD 12
## arena (Stream D art pass: KayKit town + Zombie Quarantine cover).
## Shows the 7 weapon states in sequence — idle, fire (muzzle flash),
## ADS (on the sights), reload (left hand on the magazine), tac sprint
## (gun raised), slide (weapon canted), weapon swap (AK -> Glock) —
## then the arena itself: streets, checkpoint, watchtower.
##
## Reuses the BUILD 11 reel method (out/b11_blended_reel.gd) and the
## Stream A shots method (out/b12a_shots.gd): frame-accurate manual
## advance (viewmodel process_mode DISABLED, vm._process(STEP) +
## advance_arms(STEP) per captured frame), 20 fps, labels burned in
## with a CanvasLayer. The camera rig dollies through the real arena
## (ArenaPvP.build_arena, same builder the game uses) so the world
## behind the gun is the game world, not a grey void.
##
## Differences from the BUILD 11 pipeline (all deliberate, all noted):
##   - First-person viewmodel + hands instead of the third-person UAL
##     rig: the BUILD 11 reel shows the PRE-FIX grip (no hands), and
##     this reel exists to show the hands.
##   - Arena backdrop instead of the grey plane + ledge set.
##   - Muzzle flash: fire() is called AFTER vm._process() in the fire
##     frame, so the 0.05 s flash is visible in the captured frame
##     (calling it before _process lets _update_flash age it out in
##     the same step — verified by reading _update_flash).
##   - No bob: the probe's PlayerMovement never runs physics, so
##     is_on_floor() is false and _update_bob stays at zero — same as
##     the Stream A stills. The dolly + gun springs carry the motion.
##   - Tac-sprint dolly is 2-3 m/s, not the in-game 7 m/s: a true
##     7 m/s dolly would cross the whole arena inside one segment.
##     The raised gun + FOV kick (+8 deg) sell the sprint.
##   - Arena cuts: the reel cuts between the three arena viewpoints
##     (streets / checkpoint / watchtower) — the segments are labelled,
##     so the cut reads as a new shot, not a glitch.
##   - Watchtower viewpoint (pass 2): the first cut put the camera SW
##     of the tower at (14,-14) looking NE — QuadNE (19,-19, 7.4 m
##     tall) fills that sightline and the tower is behind it. The
##     camera now stands on the east street at (24,-14) looking north:
##     the (24,-14)->(24,-24) sightline runs east of QuadNE (x<=21.5)
##     and is clear. One variable changed: the watchtower + end
##     camera poses only.
##
## Run (frame-accurate, manual advance — same method as BUILD 11):
##   xvfb-run -a --server-args="-screen 0 960x540x24" \
##     ~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
##     --path . --resolution 960x540 res://out/b12_showcase.tscn
## NO --headless: headless yields a null viewport texture, so no frames
## save (Stream F). Frames land in res://out/b12_showcase_frames/frame_%04d.png (20 fps).
## Stitch: ffmpeg -framerate 20 -i out/b12_showcase_frames/frame_%04d.png
##   -vf scale=1280:720 -c:v libx264 -pix_fmt yuv420p
##   out/build12-blended-showcase.mp4
## Debug: append `-- --probe` for the first segment only, or `-- --seg=N`
## for a single segment (N = index into SEGS).
extends Node3D

const FPS := 20
const STEP := 1.0 / FPS
const OUT_DIR := "res://out/b12_showcase_frames"
const EYE_STAND := 1.6
const EYE_SLIDE := 0.95

# Segments: [label, seconds, mode, params].
# Camera params: pf/pt = rig position from/to (y = 0, ground), yf/yt =
# rig yaw from/to (0 = facing north, -Z; yaw = atan2(-dx, -dz)).
# The rig carries the camera; the viewmodel is a child of the camera,
# so the gun + hands follow every dolly, turn and dip exactly like
# the game camera.
const SEGS := [
	["TRY HARDS  BUILD 12 - FIRST-PERSON HANDS", 2.0, "title", {"pf": Vector3(13, 0, 26), "pt": Vector3(13, 0, 26), "yf": 0.0, "yt": 0.0}],
	["1  IDLE - BOTH HANDS ON THE GUN", 7.0, "idle", {"pf": Vector3(13, 0, 26), "pt": Vector3(13, 0, 20), "yf": 0.0, "yt": 0.0}],
	["2  FIRE - MUZZLE FLASH", 6.0, "fire", {"pf": Vector3(13, 0, 20), "pt": Vector3(13, 0, 19), "yf": 0.0, "yt": 0.0, "shots": [0.5, 2.5, 4.5]}],
	["3  ADS - ON THE SIGHTS", 7.0, "ads", {"pf": Vector3(13, 0, 19), "pt": Vector3(13, 0, 18.5), "yf": 0.0, "yt": 0.0}],
	["4  RELOAD - LEFT HAND ON THE MAG", 5.0, "reload", {"pf": Vector3(13, 0, 18.5), "pt": Vector3(13, 0, 18), "yf": 0.0, "yt": 0.0}],
	["5  TAC SPRINT - GUN RAISED", 8.0, "tac", {"pf": Vector3(13, 0, 18), "pt": Vector3(13, 0, -6), "yf": 0.0, "yt": 0.0}],
	["6  SLIDE - WEAPON CANTED", 6.0, "slide", {"pf": Vector3(13, 0, -6), "pt": Vector3(13, 0, -12), "yf": 0.0, "yt": 0.0}],
	["7  WEAPON SWAP - AK TO GLOCK", 8.0, "swap", {"pf": Vector3(13, 0, -12), "pt": Vector3(13, 0, -13), "yf": 0.0, "yt": 0.0}],
	["8  ARENA - STREETS", 13.0, "streets", {"pf": Vector3(14, 0, 20), "pt": Vector3(14, 0, -12), "yf": 0.0, "yt": 0.0}],
	["9  ARENA - CHECKPOINT", 13.0, "checkpoint", {"pf": Vector3(0, 0, 26), "pt": Vector3(0, 0, 17), "yf": -0.15, "yt": -0.15}],
	["10  ARENA - WATCHTOWER", 13.0, "watchtower", {"pf": Vector3(24, 0, -14), "pt": Vector3(24, 0, -18), "yf": 0.0, "yt": 0.0}],
	["END  TRY HARDS BUILD 12", 3.0, "end", {"pf": Vector3(24, 0, -18), "pt": Vector3(24, 0, -18), "yf": 0.0, "yt": 0.0}],
]

var _segs: Array = []
var _seg_idx := 0
var _seg_elapsed := 0.0
var _frame := 0
var _warmed_up := false
var _fired: Dictionary = {}
var _mid_checked := false
var _fire_now := false

var _rig: Node3D
var _camera: Camera3D
var _movement: PlayerMovement
var _vm: TryHardsViewmodel
var _tag: Label
var _subtag: Label
var _ak_res: WeaponResource
var _glock_res: WeaponResource


func _ready() -> void:
	_segs = SEGS.duplicate(true)
	var args := OS.get_cmdline_user_args()
	if "--probe" in args:
		_segs = _segs.slice(0, 1)
		_segs[0][1] = 2.0
		print("[B12SHOW] probe mode: first segment only")
	for a in args:
		var b: String = a.trim_prefix("--")
		if b.begins_with("seg="):
			var i := int(b.trim_prefix("seg="))
			if i >= 0 and i < SEGS.size():
				_segs = [SEGS[i]]
				print("[B12SHOW] single-segment mode: %d %s" % [i, SEGS[i][0]])
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_environment()
	ArenaPvP.build_arena(self)
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, EYE_STAND, 0.0)
	_camera.fov = 80.0
	_rig.add_child(_camera)
	_camera.current = true
	_movement = PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	_movement.add_child(shape)
	_movement.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_movement)
	_vm = TryHardsViewmodel.new()
	# Default mode = CAMERA_CHILD (the game mode). Arms ON by default
	# since BUILD 12 Stream A — this reel exists to show them.
	_camera.add_child(_vm)
	_vm.setup(null, _movement, FeelPreset.new(), _camera)
	_vm.process_mode = Node.PROCESS_MODE_DISABLED
	_ak_res = load("res://resources/weapons/ak47.tres") as WeaponResource
	_glock_res = load("res://resources/weapons/glock.tres") as WeaponResource
	_vm.set_weapon(_ak_res)
	var layer := CanvasLayer.new()
	add_child(layer)
	_tag = Label.new()
	_tag.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.add_theme_font_size_override("font_size", 34)
	_tag.add_theme_color_override("font_color", Color.WHITE)
	_tag.add_theme_color_override("font_outline_color", Color.BLACK)
	_tag.add_theme_constant_override("outline_size", 8)
	_tag.offset_top = 12
	layer.add_child(_tag)
	_subtag = Label.new()
	_subtag.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_subtag.add_theme_font_size_override("font_size", 18)
	_subtag.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_subtag.add_theme_color_override("font_outline_color", Color.BLACK)
	_subtag.add_theme_constant_override("outline_size", 5)
	_subtag.offset_left = 12
	_subtag.offset_top = -34
	_subtag.offset_bottom = -10
	_subtag.text = "TRY HARDS  -  BUILD 12  -  FIRST-PERSON HANDS  -  real game viewmodel + arena"
	layer.add_child(_subtag)
	print("[B12SHOW] ready, %d segments, %.1fs total" % [_segs.size(), _total_dur()])


func _total_dur() -> float:
	var t := 0.0
	for s in _segs:
		t += float(s[1])
	return t


func _build_environment() -> void:
	# Sky + ambient exactly as the game (main.gd) and the arena shot
	# tool (tools/shot_arena_pvp.gd) build it. The sun comes from the
	# arena builder itself (Stream D art pass: warm, -38/-35 deg, 1.4).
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
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)


func _seg_start(seg: Array) -> void:
	_fired = {}
	_mid_checked = false
	_fire_now = false
	var mode: String = seg[2]
	var p: Dictionary = seg[3]
	# Camera jumps to the segment's start pose (a cut between arena
	# viewpoints; within a segment the rig only dollies).
	_rig.position = p["pf"]
	_rig.rotation.y = float(p["yf"])
	_camera.position.y = EYE_STAND
	# Movement state is reset every segment so no flag leaks across a
	# cut (tac/slide are per-segment, never carried over).
	_movement.is_tac_sprinting = false
	_movement.speed = 0.0
	_movement.current_pose = PlayerMovement.Pose.STAND
	match mode:
		"ads":
			_vm.set_ads(true)
		"reload":
			_vm.set_ads(false)
			_vm.play_reload(2.3)
		"tac":
			_movement.is_tac_sprinting = true
			_movement.speed = 7.0
		"slide":
			_movement.current_pose = PlayerMovement.Pose.SLIDE
			_movement.speed = 6.6
		"swap":
			_vm.play_hide()
		"streets":
			_vm.set_weapon(_ak_res)
			_vm.play_take()


func _drive(seg: Array, t: float) -> void:
	var mode: String = seg[2]
	var p: Dictionary = seg[3]
	var dur: float = seg[1]
	match mode:
		"fire":
			var shots: Array = p.get("shots", [])
			for i in range(shots.size()):
				var key := "shot%d" % i
				if not _fired.has(key) and t >= float(shots[i]):
					_fired[key] = true
					# Fire AFTER vm._process this frame (see header):
					# the 0.05 s flash must still be lit at capture.
					_fire_now = true
					print("[B12SHOW] FIRE shot %d at t=%.2f (frame %d)" % [i + 1, t, _frame + 1])
		"ads":
			if t >= dur - 0.5 and _vm.is_ads():
				_vm.set_ads(false)
		"tac":
			if t >= dur - 0.5:
				_movement.is_tac_sprinting = false
				_movement.speed = 0.0
		"slide":
			if t >= dur - 1.0 and _movement.current_pose == PlayerMovement.Pose.SLIDE:
				_movement.current_pose = PlayerMovement.Pose.STAND
				_movement.speed = 0.0
		"swap":
			if t >= 1.5 and not _fired.has("took"):
				_fired["took"] = true
				_vm.set_weapon(_glock_res)
				_vm.play_take()
				print("[B12SHOW] SWAP took Glock at t=%.2f" % t)


func _update_rig(seg: Array, t: float) -> void:
	var p: Dictionary = seg[3]
	var dur: float = seg[1]
	var s: float = clampf(t / dur, 0.0, 1.0)
	var e: float = s * s * (3.0 - 2.0 * s) # smoothstep dolly
	_rig.position = (p["pf"] as Vector3).lerp(p["pt"] as Vector3, e)
	_rig.rotation.y = lerpf(float(p["yf"]), float(p["yt"]), e)
	# Slide camera dip: the game lowers the eye while sliding.
	var eye := EYE_STAND
	if String(seg[2]) == "slide":
		var dip := clampf((t - 0.5) / 0.5, 0.0, 1.0) * (1.0 - clampf((t - (dur - 1.0)) / 1.0, 0.0, 1.0))
		eye = lerpf(EYE_STAND, EYE_SLIDE, dip)
	_camera.position.y = eye


func _mid_check(seg: Array, t: float) -> void:
	if _mid_checked or t < float(seg[1]) * 0.5:
		return
	_mid_checked = true
	var arms: TryHardsViewmodelArms = _vm._arms
	var rh: Vector3 = arms.get_bone_gun_position("mixamorig_RightHand")
	var lh: Vector3 = arms.get_bone_gun_position("mixamorig_LeftHand")
	print("[B12SHOW] %s mid: R hand=%s (err %.4f) L hand=%s (err %.4f) head_scale=%.4f ads=%.2f state=%d gun=%s" % [
		String(seg[0]), str(rh), rh.distance_to(arms.right_hand_target),
		str(lh), lh.distance_to(arms.left_hand_target),
		arms.head_pose_scale(), _vm._ads_blend, _vm.current_state,
		str(_vm._gun_root.position)])


func _process(_delta: float) -> void:
	if _seg_idx >= _segs.size():
		return
	# Warm-up (BUILD 11 reel): the first get_texture() happens before
	# the first render, so saved frame 1 was pure black. Skip the
	# first call entirely — no advance happens on the warm-up call.
	if not _warmed_up:
		_warmed_up = true
		return
	var seg: Array = _segs[_seg_idx]
	var label: String = seg[0]
	var dur: float = seg[1]
	var mode: String = seg[2]
	if _seg_elapsed == 0.0:
		_tag.text = label
		_seg_start(seg)
		print("[B12SHOW] segment %d/%d: %s (%.1fs, %s)" % [_seg_idx + 1, _segs.size(), label, dur, mode])
	_drive(seg, _seg_elapsed)
	_update_rig(seg, _seg_elapsed)
	_vm._process(STEP)
	_vm.advance_arms(STEP)
	if _fire_now:
		_fire_now = false
		_vm.fire()
	_mid_check(seg, _seg_elapsed)
	_seg_elapsed += STEP
	_frame += 1
	if DisplayServer.get_name() != "headless":
		var tex: Texture2D = get_viewport().get_texture()
		if tex != null:
			var img: Image = tex.get_image()
			if img != null:
				img.save_png("%s/frame_%04d.png" % [OUT_DIR, _frame])
	if _seg_elapsed >= dur:
		_seg_idx += 1
		_seg_elapsed = 0.0
		if _seg_idx >= _segs.size():
			print("[B12SHOW] DONE %d frames" % _frame)
			get_tree().quit()
