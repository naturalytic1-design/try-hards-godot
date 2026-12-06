## Blended UAL showcase reel — BUILD 11, Stream F (NOT part of the game).
## Shows the picked UAL1 + UAL2 animations BLENDED through the real
## BlendEngine the way the game will do it: a runtime AnimationTree
## (StateMachine root, 2D locomotion BlendSpace, CrouchBlend, upper-body
## OneShots, full-body OneShot chains for jump/slide/mantle) driven with
## travel() + BlendEngine.damp_vector() + BlendEngine transition times
## (0.08-0.25 s, in the 0.1-0.2 s responsive band). No cuts between clips.
## Rifle (CC0 Quaternius) attached to hand_r throughout (fixes BUILD 10
## defect G0). Every transition labelled on screen (CanvasLayer label) as
## it happens.
##
## Foundation note: Stream B's CharacterAnimation is still Cinevva-wired
## and the editor import of the UAL GLBs never produces the .scn (the
## .import is written, the import itself stalls silently), so this reel
## loads the GLBs at runtime with GLTFDocument (verified: both 65-bone
## skeletons identical, track paths identical, all 25 picks present) and
## builds its own tree from the BlendEngine constants. When B lands the
## UAL rig rewire, this driver can be re-pointed at CharacterAnimation.
## Muzzle fix (BUILD 11, Stream G): the reel's aim/fire/slide/jump
## clips play through CharacterAnimation's static muzzle-fix API
## (_build_reelfix -> "reelfix" library) — the raw pistol-aim grip
## points the rifle straight up, so the OneShots point at the fixed
## copies, never the raw clips.
##
## OMITTED (honest, per the brief — never faked):
##   - Combo 2 Sprint -> Tac Sprint (gun raised): Stream D's gun-raise
##     is first-person VIEWMODEL work (viewmodel.gd TAC_RAISE); no
##     third-person gun-raise exists for the UAL rig.
##   - Omni strafe / backwards SPRINT: neither UAL library has a strafe
##     or backwards locomotion clip (no clip to blend to on the 2D
##     RightSpeed axis). Directional SLIDES are shown (slide clip +
##     facing = slide direction, which is how the game does it).
##   - DIVE: neither UAL library has a dolphin-dive clip.
##
## Run (frame-accurate, manual advance — same method as BUILD 10):
##   xvfb-run -a --server-args="-screen 0 960x540x24" \
##     godot --headless --path . --resolution 960x540 \
##     res://out/b11_blended_reel.tscn
## Frames land in res://out/b11_blended_frames/frame_%04d.png (20 fps).
## Stitch: ffmpeg -framerate 20 -i out/b11_blended_frames/frame_%04d.png
##   -vf scale=1280:720 -c:v libx264 -pix_fmt yuv420p
##   out/build11-blended-showcase.mp4
## Debug: append `-- --probe` for the first 2 s only, or `-- --seg=N`
## for a single segment (N = index into SEGS).
extends Node3D

const UAL1_PATH := "res://assets/characters/character-ual-standard.glb"
const UAL2_PATH := "res://assets/characters/character-ual2-standard.glb"
const RIFLE_PATH := "res://assets/weapons/rifle-quaternius-zombie.glb"
const FPS := 20
const STEP := 1.0 / FPS
const OUT_DIR := "res://out/b11_blended_frames"
const BOX_POS := Vector3(2.5, 0.5, -2.5) # 1 m ledge, part of the set

# Segments: [label, seconds, mode, params]. Modes are handled in _drive().
# Speeds are BlendSpace2D blend coords (m/s scale): idle 0, walk 2, jog 4,
# sprint 6. Yaw: 0 = facing +Z (camera side); +PI/2 = facing +X = the
# character's LEFT; -PI/2 = RIGHT; PI = BACKWARDS.
const SEGS := [
	["TRY HARDS  BUILD 11 - BLENDED UAL SHOWCASE", 1.5, "loco", {"speed": 0.0}],
	["1  IDLE", 1.5, "loco", {"speed": 0.0}],
	["1  IDLE -> WALK", 2.0, "loco", {"speed": 2.0}],
	["1  WALK -> JOG", 2.0, "loco", {"speed": 4.0}],
	["1  JOG -> SPRINT", 2.0, "loco", {"speed": 6.0}],
	["3  SPRINT -> SLIDE", 3.0, "slide", {"hold": 1.0}],
	["3  SLIDE EXIT -> RUN", 1.5, "loco", {"speed": 6.0}],
	["4  RUN -> WALK", 1.5, "loco", {"speed": 2.0}],
	["4  WALK -> CROUCH", 1.5, "loco", {"speed": 0.0, "crouch": true}],
	["4  CROUCH WALK", 2.0, "loco", {"speed": 1.0, "crouch": true}],
	["4  CROUCH -> STAND", 1.5, "loco", {"speed": 0.0, "crouch": false}],
	["5  RUN -> JUMP", 3.6, "jump", {"ninja": false, "dy": 0.0, "fwd": 1.0}],
	["5  LAND -> RUN", 1.0, "loco", {"speed": 6.0}],
	["5  NINJA JUMP", 3.3, "jump", {"ninja": true, "dy": 0.0, "fwd": 1.0}],
	["5  LAND -> RUN", 1.0, "loco", {"speed": 6.0}],
	["6  IDLE -> PISTOL AIM", 2.0, "aim", {}],
	["6  FIRE", 1.6, "fire", {"count": 2}],
	["6  RELOAD", 2.2, "reload", {}],
	["6  AIM -> IDLE", 1.5, "aim_out", {}],
	["7  WALK -> MANTLE", 3.0, "walk_box", {}],
	["7  CLIMB UP 1m", 1.6, "mantle", {}],
	["7  ON TOP - JUMP DOWN", 3.6, "jump", {"ninja": false, "dy": -1.0, "fwd": 1.2}],
	["7  LAND -> RUN", 1.0, "loco", {"speed": 6.0}],
	["8  IDLE -> PRONE", 2.5, "prone_in", {}],
	["8  PRONE -> STAND", 2.0, "prone_out", {}],
	["9  HIT - CHEST", 1.2, "hit", {"clip": "Hit_Chest"}],
	["9  IDLE", 0.8, "loco", {"speed": 0.0}],
	["9  HIT - HEAD", 1.2, "hit", {"clip": "Hit_Head"}],
	["9  HEAVY HIT - KNOCKBACK", 1.5, "hit", {"clip": "Hit_Knockback"}],
	["9  HIT -> DEATH", 2.2, "death", {}],
	["9  RESPAWN -> IDLE", 1.5, "respawn", {}],
	["10  RUN", 1.2, "loco", {"speed": 6.0}],
	["10  RUN -> MELEE HOOK", 1.6, "melee", {}],
	["10  RUN", 1.0, "loco", {"speed": 6.0}],
	["10  RUN -> ROLL (DODGE)", 2.0, "roll", {}],
	["10  RUN -> IDLE", 1.2, "loco", {"speed": 0.0}],
	["OMNI  SPRINT FORWARD", 2.0, "loco", {"speed": 6.0, "yaw": 0.0}],
	["OMNI  CUT LEFT", 0.6, "turn", {"speed": 6.0, "yaw": PI / 2.0}],
	["OMNI  SLIDE LEFT", 3.0, "slide", {"hold": 1.0}],
	["OMNI  SLIDE EXIT -> SPRINT", 1.0, "loco", {"speed": 6.0}],
	["OMNI  CUT RIGHT", 0.6, "turn", {"speed": 6.0, "yaw": -PI / 2.0}],
	["OMNI  SLIDE RIGHT", 3.0, "slide", {"hold": 1.0}],
	["OMNI  SLIDE EXIT -> SPRINT", 1.0, "loco", {"speed": 6.0}],
	["OMNI  CUT BACK", 0.6, "turn", {"speed": 6.0, "yaw": PI}],
	["OMNI  SLIDE BACKWARDS", 3.0, "slide", {"hold": 1.0}],
	["OMNI  SLIDE EXIT -> SPRINT", 1.0, "loco", {"speed": 6.0}],
	["OMNI  360 FLOW - SPRINT FORWARD", 1.5, "loco", {"speed": 6.0, "yaw": 0.0}],
	["OMNI  360 FLOW - CUT LEFT", 0.6, "turn", {"speed": 6.0, "yaw": PI / 2.0}],
	["OMNI  360 FLOW - SLIDE LEFT", 3.0, "slide", {"hold": 1.0}],
	["OMNI  360 FLOW - BACK TO SPRINT", 1.5, "loco", {"speed": 6.0}],
	["OMNI  360 FLOW - CUT FORWARD", 0.6, "turn", {"speed": 6.0, "yaw": 0.0}],
	["OMNI  360 FLOW - SPRINT FORWARD", 1.5, "loco", {"speed": 6.0, "yaw": 0.0}],
	["END  TRY HARDS BUILD 11", 2.0, "loco", {"speed": 0.0}],
]

const UAL2_PICKS := ["Slide_Start", "Slide_Loop", "Slide_Exit", "ClimbUp_1m", "LayToIdle", "NinjaJump_Start", "NinjaJump_Land", "Hit_Knockback", "Melee_Hook"]
const LOOP_CLIPS := ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Crouch_Idle_Loop", "Crouch_Fwd_Loop", "Pistol_Aim_Neutral", "ual2/Slide_Loop", "Jump_Loop"]
# UAL model forward is -Z at yaw 0 (probe: yaw 0 shows the back). The
# 3/4 front view faces the camera (azimuth ~32 deg) turned 45 deg off:
# forward azimuth -12.7 deg -> yaw = PI - 0.22. Segment "yaw" params are
# OFFSETS from BASE_YAW (0 = forward, +PI/2 = character's left).
const BASE_YAW := PI - 0.22

var _segs: Array = []
var _seg_idx := 0
var _seg_elapsed := 0.0
var _frame := 0
var _fired := {}

var _char: Node3D # wrapper: position + yaw live here
var _box: MeshInstance3D # mantle ledge; hidden once the mantle section is done so it can't occlude later slides
var _rig: Node
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback
var _additive: AdditiveDriver
var _tag: Label
var _subtag: Label
var _cam: Camera3D

var _blend_vec := Vector2.ZERO
var _blend_target := 0.0
var _crouch_blend := 0.0
var _crouch_target := 0.0
var _yaw := BASE_YAW
var _yaw_target := BASE_YAW
var _yaw_active := false
var _cam_yaw := 0.0
var _cam_override := false # side view for the mantle (box would block a front view)
var _cam_target := 0.0
var _cam_dist := 1.0 # pulls back when the rig is lying (prone/dead)
var _look_y := 1.0
var _aimed := false

# Scripted translation (game-style: the body moves, the clip plays in
# place — same as PlayerMovement's scripted velocity / mantle lerp).
var _move_from := Vector3.ZERO
var _move_to := Vector3.ZERO
var _move_t := 0.0
var _move_dur := 1.0
var _move_active := false
var _jump_y0 := 0.0
var _jump_y1 := 0.0
var _jump_dur := 1.0
var _jump_peak := 0.45

func _reverse_clip(anim: Animation) -> Animation:
	# Time-reversed copy: every key moves to (length - t), keys re-ordered
	# so times still ascend. Transform values are untouched (the same
	# quaternion arc traversed backwards is the reverse motion).
	var out: Animation = anim.duplicate() as Animation
	for tr in range(out.get_track_count()):
		var n: int = out.track_get_key_count(tr)
		if n == 0:
			continue
		var keys: Array = []
		for k in range(n):
			keys.append([out.track_get_key_time(tr, k), out.track_get_key_value(tr, k), out.track_get_key_transition(tr, k)])
		for k in range(n - 1, -1, -1):
			out.track_remove_key(tr, k)
		for kv in keys:
			var nt: float = anim.length - float(kv[0])
			var idx: int = out.track_insert_key(tr, nt, kv[1])
			out.track_set_key_transition(tr, idx, float(kv[2]))
	return out

func _load_gltf(path: String) -> Node:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(path, state)
	if err != OK:
		push_error("[REEL] GLTF load failed: %s err=%d" % [path, err])
		return null
	return doc.generate_scene(state)

func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var f: Node = _find(c, cls)
		if f != null:
			return f
	return null

func _forward() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw))

func _ready() -> void:
	_segs = SEGS.duplicate(true)
	var args := OS.get_cmdline_user_args()
	if "--probe" in args:
		_segs = _segs.slice(0, 1)
		_segs[0][1] = 2.0
		print("[REEL] probe mode: first segment only")
	for a in args:
		var b: String = a.trim_prefix("--")
		if b.begins_with("seg="):
			var i := int(b.trim_prefix("seg="))
			if i >= 0 and i < SEGS.size():
				_segs = [SEGS[i]]
				print("[REEL] single-segment mode: %d %s" % [i, SEGS[i][0]])
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_environment()
	# --- Rig: UAL1 + merged UAL2 clips ---
	_rig = _load_gltf(UAL1_PATH)
	if _rig == null:
		push_error("[REEL] UAL1 failed to load")
		get_tree().quit(1)
		return
	_char = Node3D.new()
	_char.name = "RigRoot"
	add_child(_char)
	_char.add_child(_rig)
	_skeleton = _find(_rig, "Skeleton3D") as Skeleton3D
	_player = _find(_rig, "AnimationPlayer") as AnimationPlayer
	if _skeleton == null or _player == null:
		push_error("[REEL] no skeleton/player in UAL1")
		get_tree().quit(1)
		return
	# Merge UAL2 picks into a "ual2" library (same skeleton, same tracks).
	var rig2: Node = _load_gltf(UAL2_PATH)
	if rig2 != null:
		var p2: AnimationPlayer = _find(rig2, "AnimationPlayer") as AnimationPlayer
		var lib := AnimationLibrary.new()
		for c in UAL2_PICKS:
			if p2 != null and p2.has_animation(c):
				lib.add_animation(c, p2.get_animation(c))
		_player.add_animation_library("ual2", lib)
		rig2.free()
	# LayToIdle is a GET-UP clip (verified: pelvis 0.04 m at t=0 rising
	# to 0.66 m at t=1.25). Prone needs the reverse (stand -> lie, hold
	# the lying pose), so build a time-reversed copy in a "reel" library.
	if _player.has_animation("ual2/LayToIdle"):
		var reel_lib := AnimationLibrary.new()
		reel_lib.add_animation("LayToIdleReversed", _reverse_clip(_player.get_animation("ual2/LayToIdle")))
		_player.add_animation_library("reel", reel_lib)
	for c in LOOP_CLIPS:
		if _player.has_animation(c):
			BlendEngine.make_looping(_player.get_animation(c))
	# Muzzle fix (BUILD 11, Stream G): fixed copies of the aim/fire/
	# slide/jump clips with the rifle levelled to forward. The reel's
	# OneShots point at these, not the raw clips — the raw pistol-aim
	# grip points the rifle straight up (aim 100.5 deg off forward).
	# Built from CharacterAnimation's statics, same fix as the game.
	_build_reelfix()
	# Rifle prop on hand_r (BUILD 11 Stream C pattern, UAL bone name).
	_build_rifle()
	# Additive layer (BlendEngine): looks up UAL spine_02 first, then
	# mixamorig_Spine1 — live on the UAL rig (recoil kick + sway).
	_additive = AdditiveDriver.new()
	_additive.name = "AdditiveDriver"
	_skeleton.add_child(_additive)
	_build_tree()
	# Camera + screen-space labels (Label3D overflowed the frame on long
	# titles; canvas text is exact and always readable).
	_cam = Camera3D.new()
	_cam.fov = 42.0
	add_child(_cam)
	_cam.current = true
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
	_subtag.text = "TRY HARDS  -  BUILD 11  -  BLENDED UAL SHOWCASE  -  real BlendEngine blends, no cuts"
	layer.add_child(_subtag)
	_update_camera(0.0)
	print("[REEL] ready, %d segments, %.1fs total" % [_segs.size(), _total_dur()])

func _total_dur() -> float:
	var t := 0.0
	for s in _segs:
		t += float(s[1])
	return t

func _fixed_clip(raw: String, fixed: String) -> String:
	# The tree node plays the fixed copy when the reelfix build landed
	# it, else the raw clip (never a dangling animation name).
	if _player.has_animation("reelfix/" + fixed):
		return "reelfix/" + fixed
	return raw

## Muzzle-fixed copies (BUILD 11, Stream G): the same wrist-only
## per-key fix as the game's slidefix/jumpfix/aimfix libraries, built
## here because this driver owns its own AnimationPlayer (it loads the
## GLBs at runtime, it does not use CharacterAnimation's tree).
##   aim/fire: the clips ARE the aim pose — muzzle fix only, two-handed,
##     composed over Idle_Loop the way the upper-body OneShot plays them.
##   slide: raw slide clip + pistol-aim grip overwrite (right arm, the
##     game's slidefix pattern) + muzzle fix, right hand only.
##   jump/ninja: raw clip + grip overwrite (both arms) + muzzle fix.
## The sources are never modified; the fixed copies live in "reelfix".
func _build_reelfix() -> void:
	var lib := AnimationLibrary.new()
	var idle: Animation = _player.get_animation("Idle_Loop") if _player.has_animation("Idle_Loop") else null
	var grip_r: Dictionary = CharacterAnimation.grip_pose_quats(_player, "Pistol_Aim_Neutral", CharacterAnimation.UAL_ARM_BONES_R + CharacterAnimation.UAL_SLIDE_FINGER_BONES)
	var grip_both: Dictionary = CharacterAnimation.grip_pose_quats(_player, "Pistol_Aim_Neutral", CharacterAnimation.UAL_ARM_BONES_R + CharacterAnimation.UAL_ARM_BONES_L + CharacterAnimation.UAL_SLIDE_FINGER_BONES + CharacterAnimation.UAL_JUMP_FINGER_BONES_L)
	if grip_r.is_empty() or grip_both.is_empty():
		push_warning("[REEL] no grip quats from Pistol_Aim_Neutral — reelfix skipped, raw clips play (muzzle-up defect remains)")
		return
	for spec in [["Pistol_Aim_Neutral", "AimFixed"], ["Pistol_Shoot", "FireFixed"]]:
		if not _player.has_animation(String(spec[0])):
			continue
		var fixed: Animation = _player.get_animation(String(spec[0])).duplicate()
		CharacterAnimation.apply_muzzle_fix(fixed, _skeleton, true, idle)
		if String(spec[1]) == "AimFixed":
			BlendEngine.make_looping(fixed)
		lib.add_animation(String(spec[1]), fixed)
	for spec in [["ual2/Slide_Start", "SlideStartFixed"], ["ual2/Slide_Loop", "SlideLoopFixed"], ["ual2/Slide_Exit", "SlideExitFixed"]]:
		if not _player.has_animation(String(spec[0])):
			continue
		var fixed: Animation = _player.get_animation(String(spec[0])).duplicate()
		CharacterAnimation.overwrite_arm_tracks(fixed, grip_r)
		CharacterAnimation.apply_muzzle_fix(fixed, _skeleton, false)
		if String(spec[1]) == "SlideLoopFixed":
			BlendEngine.make_looping(fixed)
		lib.add_animation(String(spec[1]), fixed)
	for spec in [["Jump_Start", "JumpStartFixed"], ["Jump_Loop", "JumpLoopFixed"], ["Jump_Land", "JumpLandFixed"], ["ual2/NinjaJump_Start", "NinjaStartFixed"], ["ual2/NinjaJump_Land", "NinjaLandFixed"]]:
		if not _player.has_animation(String(spec[0])):
			continue
		var fixed: Animation = _player.get_animation(String(spec[0])).duplicate()
		CharacterAnimation.overwrite_arm_tracks(fixed, grip_both)
		CharacterAnimation.apply_muzzle_fix(fixed, _skeleton, true)
		if String(spec[1]) == "JumpLoopFixed":
			BlendEngine.make_looping(fixed)
		lib.add_animation(String(spec[1]), fixed)
	_player.add_animation_library("reelfix", lib)
	print("[REEL] reelfix library built: %s" % str(lib.get_animation_list()))

func _build_rifle() -> void:
	var bone := _skeleton.find_bone("hand_r")
	if bone < 0:
		push_warning("[REEL] no hand_r bone — no rifle prop")
		return
	if not ResourceLoader.exists(RIFLE_PATH):
		push_warning("[REEL] rifle GLB missing — no rifle prop")
		return
	var scene: PackedScene = ResourceLoader.load(RIFLE_PATH) as PackedScene
	if scene == null:
		return
	var attach := BoneAttachment3D.new()
	attach.name = "RifleProp"
	attach.bone_idx = bone
	_skeleton.add_child(attach)
	var rifle: Node = scene.instantiate()
	rifle.name = "Rifle"
	attach.add_child(rifle)
	rifle.scale = Vector3.ONE * 0.5
	rifle.rotation = Vector3(0.0, 0.0, 0.0)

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
	# 1 m mantle ledge (part of the set from frame 1 — no pop-in).
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 1.0, 1.2)
	box.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.45, 0.42, 0.38)
	box.material_override = bmat
	box.position = BOX_POS
	add_child(box)
	_box = box

## --- AnimationTree: root StateMachine Life(Alive/Prone/Dead); Alive is a
## BlendTree — Locomotion (BlendSpace2D, x = RightSpeed, y = ForwardSpeed)
## -> TimeScale -> CrouchBlend -> upper-body OneShots (Aim/Fire/Reload)
## -> full-body OneShots (Hit x3, Melee, Roll, Jump chain, Ninja chain,
## Slide chain, Mantle). Every fade/xfade comes from BlendEngine.
func _anim_node(clip: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = clip
	return n

func _oneshot(clip: String, fade_in: float, fade_out: float, filters: PackedStringArray) -> AnimationNodeOneShot:
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = fade_in
	shot.fadeout_time = fade_out
	if not filters.is_empty():
		shot.filter_enabled = true
		shot.filters = filters
	return shot

func _upper_filters() -> PackedStringArray:
	var paths := PackedStringArray()
	if _skeleton == null or _player == null:
		return paths
	var root_path := ""
	if _player.owner != null:
		root_path = str(_player.owner.get_path_to(_skeleton))
	else:
		root_path = str(_rig.get_path_to(_skeleton))
	var spine := -1
	for i in range(_skeleton.get_bone_count()):
		if _skeleton.get_bone_name(i) == "spine_01":
			spine = i
			break
	if spine == -1:
		return paths
	for i in range(_skeleton.get_bone_count()):
		var p := i
		while p != -1:
			if p == spine:
				paths.append(root_path + ":" + _skeleton.get_bone_name(i))
				break
			p = _skeleton.get_bone_parent(p)
	return paths

func _build_tree() -> void:
	var alive := AnimationNodeBlendTree.new()
	# Locomotion 2D: points on the forward axis (x = strafe, y = fwd).
	# Tiny x offsets (±0.05) keep the triangulation non-degenerate; the
	# blend at (0, speed) is unaffected to any visible degree.
	var loco := AnimationNodeBlendSpace2D.new()
	for spec in [["Idle_Loop", Vector2(0.0, 0.0)], ["Walk_Loop", Vector2(0.05, 2.0)], ["Jog_Fwd_Loop", Vector2(-0.05, 4.0)], ["Sprint_Loop", Vector2(0.05, 6.0)]]:
		loco.add_blend_point(_anim_node(String(spec[0])), spec[1], -1, String(spec[0]))
	alive.add_node("Locomotion", loco)
	var ts := AnimationNodeTimeScale.new()
	alive.add_node("TimeScale", ts)
	alive.connect_node("TimeScale", 0, "Locomotion")
	var last := "TimeScale"
	# Crouch branch.
	var crouch_loco := AnimationNodeBlendSpace1D.new()
	crouch_loco.add_blend_point(_anim_node("Crouch_Idle_Loop"), 0.0, -1, "Crouch_Idle_Loop")
	crouch_loco.add_blend_point(_anim_node("Crouch_Fwd_Loop"), 1.0, -1, "Crouch_Fwd_Loop")
	alive.add_node("CrouchLocomotion", crouch_loco)
	var crouch_blend := AnimationNodeBlend2.new()
	alive.add_node("CrouchBlend", crouch_blend)
	alive.connect_node("CrouchBlend", 0, last)
	alive.connect_node("CrouchBlend", 1, "CrouchLocomotion")
	last = "CrouchBlend"
	var upper := _upper_filters()
	# Upper-body OneShots: aim (looping pose, held), fire, reload.
	# Aim/Fire play the muzzle-fixed copies (Stream G); Reload is raw
	# (not part of the muzzle defect).
	for spec in [["Aim", _fixed_clip("Pistol_Aim_Neutral", "AimFixed"), "AimShot"], ["Fire", _fixed_clip("Pistol_Shoot", "FireFixed"), "FireShot"], ["Reload", "Pistol_Reload", "ReloadShot"]]:
		var clip: String = spec[1]
		var shot_name: String = spec[2]
		var fade_in := BlendEngine.FADE_IN_RELOAD if shot_name == "ReloadShot" else BlendEngine.FADE_IN_ACTION
		alive.add_node(String(spec[0]), _anim_node(clip))
		var shot := _oneshot(clip, fade_in, BlendEngine.FADE_OUT_ACTION, upper)
		alive.add_node(shot_name, shot)
		alive.connect_node(shot_name, 0, last)
		alive.connect_node(shot_name, 1, String(spec[0]))
		last = shot_name
	# Full-body OneShots, outermost last: hit x3, melee, roll, jump
	# chain (start -> loop -> land), ninja chain, slide chain, mantle.
	var full: Array = [
		["HitChest", "Hit_Chest", "HitChestShot"],
		["HitHead", "Hit_Head", "HitHeadShot"],
		["Knockback", "ual2/Hit_Knockback", "KnockbackShot"],
		["Melee", "ual2/Melee_Hook", "MeleeShot"],
		["Roll", "Roll", "RollShot"],
		["JumpStart", _fixed_clip("Jump_Start", "JumpStartFixed"), "JumpStartShot"],
		["JumpLoop", _fixed_clip("Jump_Loop", "JumpLoopFixed"), "JumpLoopShot"],
		["JumpLand", _fixed_clip("Jump_Land", "JumpLandFixed"), "JumpLandShot"],
		["NinjaStart", _fixed_clip("ual2/NinjaJump_Start", "NinjaStartFixed"), "NinjaStartShot"],
		["NinjaLand", _fixed_clip("ual2/NinjaJump_Land", "NinjaLandFixed"), "NinjaLandShot"],
		["SlideStart", _fixed_clip("ual2/Slide_Start", "SlideStartFixed"), "SlideStartShot"],
		["SlideLoop", _fixed_clip("ual2/Slide_Loop", "SlideLoopFixed"), "SlideLoopShot"],
		["SlideExit", _fixed_clip("ual2/Slide_Exit", "SlideExitFixed"), "SlideExitShot"],
		["Mantle", "ual2/ClimbUp_1m", "MantleShot"],
	]
	for spec in full:
		alive.add_node(String(spec[0]), _anim_node(String(spec[1])))
		var shot := _oneshot(String(spec[1]), BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT, PackedStringArray())
		alive.add_node(String(spec[2]), shot)
		alive.connect_node(String(spec[2]), 0, last)
		alive.connect_node(String(spec[2]), 1, String(spec[0]))
		last = String(spec[2])
	alive.connect_node("output", 0, last)
	# Root StateMachine: Alive / Prone (reversed LayToIdle holds the lying
	# pose) / Dead (Death01 holds the fallen pose). Entry by explicit
	# travel() (the Start pseudo-transition is unreliable — same as BUILD 10).
	var life := AnimationNodeStateMachine.new()
	life.add_node("Alive", alive)
	life.add_node("Prone", _anim_node("reel/LayToIdleReversed"))
	life.add_node("Dead", _anim_node("Death01"))
	for t in [["Alive", "Prone", 0.15], ["Prone", "Alive", 0.25], ["Alive", "Dead", BlendEngine.XFADE_DEATH], ["Dead", "Alive", BlendEngine.XFADE_RESPAWN]]:
		var tr := AnimationNodeStateMachineTransition.new()
		tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
		tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
		tr.xfade_time = float(t[2])
		life.add_transition(String(t[0]), String(t[1]), tr)
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.tree_root = life
	_tree.active = true
	# Frame-accurate manual advance ONLY: without this the tree also
	# advances on the engine clock, so OneShots run ~3.7x fast under
	# xvfb and finish before they are ever seen (MantleShot bug).
	_tree.process_mode = Node.PROCESS_MODE_DISABLED
	_playback = _tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_playback.travel("Alive")

func _fire(shot: String) -> void:
	_tree.set("parameters/Alive/%s/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func _fadeout(shot: String) -> void:
	_tree.set("parameters/Alive/%s/request" % shot, BlendEngine.exit_request())

func _fire_once(key: String) -> bool:
	if _fired.has(key):
		return false
	_fired[key] = true
	return true

func _start_move(to: Vector3, dur: float) -> void:
	_move_from = _char.position
	_move_to = to
	_move_t = 0.0
	_move_dur = maxf(dur, 0.05)
	_move_active = true

func _seg_start(seg: Array) -> void:
	_fired = {}
	_move_active = false
	var mode: String = seg[2]
	var p: Dictionary = seg[3]
	# The ledge is only needed for walk_box/mantle/jump-down. Hide it
	# once the rig has landed from the dismount: later slides (esp.
	# OMNI SLIDE RIGHT) cross the ledge's spot and the box occludes the
	# rig for ~half the segment.
	if String(seg[0]).begins_with("7  LAND") and _box != null:
		_box.visible = false
	# Camera: mantle approach/climb/dismount get a SIDE view (a front
	# camera would sit beyond the ledge and the box would block the rig).
	# The dismount jump keeps the mantle's side view.
	var keep_side: bool = mode == "jump" and float(p.get("dy", 0.0)) < 0.0
	if not keep_side:
		_cam_override = false
	if mode == "walk_box" or mode == "mantle":
		var to_box: Vector3 = BOX_POS - _char.position
		to_box.y = 0.0
		var az: float = atan2(to_box.x, to_box.z)
		_cam_target = az - PI / 2.0 - atan2(1.9, 3.0)
		_cam_override = true
	match mode:
		"walk_box":
			# Walk to a point 0.9 m in front of the ledge, facing it.
			var to_box: Vector3 = BOX_POS - _char.position
			to_box.y = 0.0
			var dist: float = to_box.length()
			var dir: Vector3 = to_box.normalized() if dist > 0.01 else Vector3(0.0, 0.0, 1.0)
			var target: Vector3 = BOX_POS - dir * 0.9
			target.y = 0.0
			_yaw_target = atan2(-dir.x, -dir.z) # UAL forward is -Z
			_yaw_active = true
			_start_move(target, float(seg[1]))
		"mantle":
			# Climb: up 1.0 m and over the ledge (0.9 m past its centre).
			var fwd: Vector3 = _forward()
			var top: Vector3 = _char.position + fwd * 1.1
			top.y = 1.0
			_start_move(top, 1.0)
		"jump":
			_jump_y0 = _char.position.y
			_jump_y1 = _char.position.y + float(p.get("dy", 0.0))
			_jump_dur = float(seg[1]) - 0.3
			_jump_peak = 0.45
			var fwd2: Vector3 = _forward() * float(p.get("fwd", 0.0))
			_start_move(_char.position + fwd2, _jump_dur)
		"slide":
			var fwd3: Vector3 = _forward()
			_start_move(_char.position + fwd3 * 3.0, float(seg[1]) - 0.3)

func _drive(seg: Array, t: float) -> void:
	var mode: String = seg[2]
	var p: Dictionary = seg[3]
	match mode:
		"loco":
			_blend_target = float(p.get("speed", 0.0))
			_crouch_target = 1.0 if bool(p.get("crouch", false)) else 0.0
			if p.has("yaw"):
				_yaw_target = BASE_YAW + float(p["yaw"])
				_yaw_active = true
		"turn":
			_blend_target = float(p.get("speed", 6.0))
			_yaw_target = BASE_YAW + float(p["yaw"])
			_yaw_active = true
		"slide":
			_blend_target = 6.0
			var hold: float = float(p.get("hold", 1.0))
			if _fire_once("start"):
				_fire("SlideStartShot")
			if t >= 0.7 and _fire_once("loop"):
				_fire("SlideLoopShot")
			if t >= 0.7 + hold and _fire_once("exit"):
				_fire("SlideExitShot")
				_fadeout("SlideLoopShot")
		"jump":
			_blend_target = 6.0
			var ninja: bool = bool(p.get("ninja", false))
			var start_len := 0.97 if ninja else 1.33
			var start_shot := "NinjaStartShot" if ninja else "JumpStartShot"
			var land_shot := "NinjaLandShot" if ninja else "JumpLandShot"
			var loop_shot := "JumpLoopShot" # NinjaJump has no loop clip; Jump_Loop carries the airtime.
			if _fire_once("start"):
				_fire(start_shot)
			if t >= start_len - 0.2 and _fire_once("loop"):
				_fire(loop_shot)
			if t >= start_len + 0.7 and _fire_once("land"):
				_fire(land_shot)
				_fadeout(loop_shot)
		"aim":
			_blend_target = 0.0
			if _fire_once("aim") and not _aimed:
				_fire("AimShot")
				_aimed = true
		"fire":
			_blend_target = 0.0
			var count: int = int(p.get("count", 1))
			if _fire_once("shot1"):
				_fire("FireShot")
				if _additive != null:
					_additive.kick()
			if count > 1 and t >= 0.7 and _fire_once("shot2"):
				_fire("FireShot")
				if _additive != null:
					_additive.kick()
		"reload":
			_blend_target = 0.0
			if _fire_once("reload"):
				_fire("ReloadShot")
		"aim_out":
			_blend_target = 0.0
			if _fire_once("aim_out") and _aimed:
				_fadeout("AimShot")
				_aimed = false
		"walk_box":
			_blend_target = 2.0
		"mantle":
			_blend_target = 0.0
			if _fire_once("mantle"):
				_fire("MantleShot")
		"prone_in":
			_blend_target = 0.0
			if _fire_once("prone"):
				_playback.travel("Prone")
		"prone_out":
			_blend_target = 0.0
			if _fire_once("stand"):
				_playback.travel("Alive")
		"hit":
			_blend_target = 0.0
			if _fire_once("hit"):
				match String(p.get("clip", "")):
					"Hit_Chest":
						_fire("HitChestShot")
					"Hit_Head":
						_fire("HitHeadShot")
					"Hit_Knockback":
						_fire("KnockbackShot")
		"death":
			_blend_target = 0.0
			if _fire_once("death"):
				_playback.travel("Dead")
		"respawn":
			_blend_target = 0.0
			if _fire_once("respawn"):
				_playback.travel("Alive")
		"melee":
			_blend_target = 6.0
			if _fire_once("melee"):
				_fire("MeleeShot")
		"roll":
			_blend_target = 6.0
			if _fire_once("roll"):
				_fire("RollShot")

func _update_camera(_dt: float) -> void:
	# Camera yaw follows the rig yaw RELATIVE to BASE_YAW (damped) so
	# every direction reads as a 3/4 front view — except the mantle,
	# which uses the side-view override. Position follows the rig
	# (slides translate it). Offset (1.9, 1.5, 3.0) frames the rig at
	# ~55% of frame height; _cam_dist pulls back when the rig is lying.
	var off := Vector3(1.9, 1.5, 3.0).rotated(Vector3.UP, _cam_yaw) * _cam_dist
	_cam.position = _char.position + off
	_cam.look_at(_char.position + Vector3(0.0, _look_y, 0.0))

func _process(_delta: float) -> void:
	if _seg_idx >= _segs.size():
		return
	var seg: Array = _segs[_seg_idx]
	var label: String = seg[0]
	var dur: float = seg[1]
	var mode: String = seg[2]
	if _seg_elapsed == 0.0:
		_tag.text = label
		_seg_start(seg)
		print("[REEL] segment %d/%d: %s (%.1fs, %s)" % [_seg_idx + 1, _segs.size(), label, dur, mode])
	_drive(seg, _seg_elapsed)
	# Damped locomotion blend (BlendEngine) + crouch lerp.
	var target_vec := Vector2(0.0, _blend_target)
	_blend_vec = BlendEngine.damp_vector(_blend_vec, target_vec, STEP)
	_tree.set("parameters/Alive/Locomotion/blend_position", _blend_vec)
	_crouch_blend = move_toward(_crouch_blend, _crouch_target, BlendEngine.CROUCH_LERP_RATE * STEP)
	_tree.set("parameters/Alive/CrouchBlend/blend_amount", _crouch_blend)
	_tree.set("parameters/Alive/CrouchLocomotion/blend_position", clampf(_blend_target, 0.0, 1.0))
	# Yaw (turns) + camera follow.
	var prev_yaw := _yaw
	if _yaw_active:
		var d: float = angle_difference(_yaw, _yaw_target)
		_yaw += clampf(d, -4.5 * STEP, 4.5 * STEP)
	_char.rotation.y = _yaw
	var yaw_rate: float = angle_difference(_yaw, prev_yaw) / STEP
	if _cam_override:
		_cam_yaw += clampf(angle_difference(_cam_yaw, _cam_target), -2.5 * STEP, 2.5 * STEP)
	else:
		_cam_yaw += clampf(angle_difference(_cam_yaw, _yaw - BASE_YAW), -2.5 * STEP, 2.5 * STEP)
	# Lying states (prone / dead) pull the camera back so the full
	# body stays in frame.
	var lying: bool = _playback != null and (_playback.get_current_node() == "Dead" or _playback.get_current_node() == "Prone")
	_cam_dist = move_toward(_cam_dist, 1.5 if lying else 1.0, 0.8 * STEP)
	_look_y = move_toward(_look_y, 0.4 if lying else 1.0, 0.8 * STEP)
	# Scripted translation (slide / mantle / jump / walk-to-box).
	if _move_active:
		_move_t += STEP
		var s: float = clampf(_move_t / _move_dur, 0.0, 1.0)
		var e: float = s * s * (3.0 - 2.0 * s) # smoothstep
		_char.position = _move_from.lerp(_move_to, e)
		if mode == "jump":
			var js: float = clampf(_move_t / _jump_dur, 0.0, 1.0)
			var y: float = lerpf(_jump_y0, _jump_y1, js) + _jump_peak * 4.0 * js * (1.0 - js)
			_char.position.y = y
		if s >= 1.0:
			_move_active = false
	# Additive sway from turn rate (BlendEngine layer).
	if _additive != null:
		_additive.set_sway(clampf(-yaw_rate * BlendEngine.SWAY_TURN_GAIN, -BlendEngine.SWAY_MAX, BlendEngine.SWAY_MAX))
		_additive.tick(STEP)
	_update_camera(STEP)
	_tree.advance(STEP)
	_seg_elapsed += STEP
	_frame += 1
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/frame_%04d.png" % [OUT_DIR, _frame])
	if _seg_elapsed >= dur:
		_seg_idx += 1
		_seg_elapsed = 0.0
		if _seg_idx >= _segs.size():
			print("[REEL] DONE %d frames" % _frame)
			get_tree().quit()
