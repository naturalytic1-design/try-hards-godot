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
## BLEND FIX (BUILD 11, Stream J — Patrick: "the blending was not good
## enough", 2026-12-07; diagnosis out/b11-blend-diagnosis.md):
##   - The ledge box is NEVER hidden mid-reel (it vanished in one frame
##     at 44.70 s, the only scene-change spike in the video).
##   - Prone/death/respawn mirror the GAME: prone is a ProneBlend +
##     clip-played entry/exit OneShots inside Alive (never a StateMachine
##     xfade — lying <-> standing crossfades melt the body); respawn
##     goes Dead -> Respawn (LayToIdle get-up clip) -> Alive.
##   - Knockback uses BlendEngine.FADE_IN_HEAVY (0.17 s); mantle uses
##     the game's FADE_IN/OUT_MANTLE (0.10/0.20 s).
##   - TimeScale IS driven, exactly like the game (the old reel built
##     the node and never set it); CrouchTimeScale too.
##   - Yaw is reset at respawn (the 167 deg walk_box turn leaked into
##     OMNI and opened SPRINT FORWARD with a U-turn); turn segments are
##     1.3 s so the yaw (0.7 s) and camera (1.2 s) settle before the
##     slide that follows. The camera dolly + orbit ease in/out instead
##     of stepping to full velocity in one frame.
##   - Frame 1 is warmed up (the old first frame was black).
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
##     godot --path . --resolution 960x540 \
##     res://out/b11_blended_reel.tscn
## NO --headless: headless yields a null viewport texture, so no frames
## save (Stream F). Frames land in res://out/b11_blended_frames/frame_%04d.png (20 fps).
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
	["OMNI  CUT LEFT", 1.3, "turn", {"speed": 6.0, "yaw": PI / 2.0}],
	["OMNI  SLIDE LEFT", 3.0, "slide", {"hold": 1.0}],
	["OMNI  SLIDE EXIT -> SPRINT", 1.0, "loco", {"speed": 6.0}],
	["OMNI  CUT RIGHT", 1.3, "turn", {"speed": 6.0, "yaw": -PI / 2.0}],
	["OMNI  SLIDE RIGHT", 3.0, "slide", {"hold": 1.0}],
	["OMNI  SLIDE EXIT -> SPRINT", 1.0, "loco", {"speed": 6.0}],
	["OMNI  CUT BACK", 1.3, "turn", {"speed": 6.0, "yaw": PI}],
	["OMNI  SLIDE BACKWARDS", 3.0, "slide", {"hold": 1.0}],
	["OMNI  SLIDE EXIT -> SPRINT", 1.0, "loco", {"speed": 6.0, "yaw": 0.0}],
	["OMNI  360 FLOW - SPRINT FORWARD", 1.5, "loco", {"speed": 6.0, "yaw": 0.0}],
	["OMNI  360 FLOW - CUT LEFT", 1.3, "turn", {"speed": 6.0, "yaw": PI / 2.0}],
	["OMNI  360 FLOW - SLIDE LEFT", 3.0, "slide", {"hold": 1.0}],
	["OMNI  360 FLOW - BACK TO SPRINT", 1.5, "loco", {"speed": 6.0}],
	["OMNI  360 FLOW - CUT FORWARD", 1.3, "turn", {"speed": 6.0, "yaw": 0.0}],
	["OMNI  360 FLOW - SPRINT FORWARD", 1.5, "loco", {"speed": 6.0, "yaw": 0.0}],
	["END  TRY HARDS BUILD 11", 2.0, "loco", {"speed": 0.0}],
]
# Turn segments are 1.3 s (Stream J — the old 0.6 s was shorter than
# BOTH settle times, so turns straddled the slides that followed): a
# 180 deg turn needs 0.7 s of yaw (4.5 rad/s) and 1.2 s of camera
# (2.5 rad/s). The 1.0 s SLIDE EXIT -> SPRINT before 360 FLOW carries
# "yaw": 0.0 so its 180 deg turn starts during the exit sprint instead
# of opening SPRINT FORWARD with a U-turn.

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
var _box: MeshInstance3D # mantle ledge; part of the set for the whole reel (Stream J: hiding it mid-reel was the only scene-change spike in the video, 29.57 @44.70 s)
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
var _prone_blend := 0.0 # current ProneBlend amount (game parity: ramps at PRONE_BLEND_RATE)
var _prone_target := 0.0
var _cam_dolly_t := 99.0 # time since the lying target last changed (dolly ease-in)
var _lying_prev := false
var _cam_yaw_vel := 0.0 # current camera yaw speed (rad/s) — eased toward the clamped step
var _warmed_up := false # first _process call renders but saves nothing (frame 1 was black)
var _test_segs: Array = [] # GUT hook: segment list override, set before add_child
var _test_mode := false # GUT hook: never quit the tree when the reel finishes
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
	# LOOP_NONE: a OneShot playing a looping clip never ends.
	var out: Animation = anim.duplicate() as Animation
	out.loop_mode = Animation.LOOP_NONE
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

## Step rate, exactly like the game (character_animation.gd
## _apply_locomotion): target speed / native at the DAMPED blend vector,
## clamped to the step-rate band. At sprint (6.0 / 3.01) the clips play
## at ~2x so the feet match the scripted ground speed.
static func step_rate_for(speed: float, blend_vec: Vector2) -> float:
	return clampf(speed / BlendEngine.blended_native_2d(blend_vec), GameConfig.STEP_RATE_MIN, GameConfig.STEP_RATE_MAX)

## Crouch step rate, like the game: crouch walk native 0.58 m/s, capped
## at 2.0 (a 5x crouch would scramble the legs); 1.0 when not crouched.
static func crouch_rate_for(speed: float, crouched: bool) -> float:
	if not crouched:
		return 1.0
	return clampf(speed / CharacterAnimation.CROUCH_WALK_NATIVE, GameConfig.STEP_RATE_MIN, CharacterAnimation.CROUCH_RATE_MAX)

func _hold_first_frame(anim: Animation, hold_secs: float = 1.0) -> Animation:
	# 1 s clip holding the animation's first frame on every track
	# (game parity: CharacterAnimation._hold_first_frame — the ProneHold
	# the ProneBlend swaps to while the character is lying).
	var out: Animation = anim.duplicate() as Animation
	out.length = hold_secs
	for t in range(out.get_track_count()):
		var type: int = out.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_SCALE_3D:
			continue
		if out.track_get_key_count(t) == 0:
			continue
		var first_value: Variant = out.track_get_key_value(t, 0)
		for k in range(out.track_get_key_count(t) - 1, -1, -1):
			out.track_remove_key(t, k)
		out.track_insert_key(t, 0.0, first_value)
		out.track_insert_key(t, hold_secs, first_value)
	out.loop_mode = Animation.LOOP_LINEAR
	return out

func _ready() -> void:
	_segs = SEGS.duplicate(true)
	if not _test_segs.is_empty():
		_segs = _test_segs.duplicate(true)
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
	# to 0.66 m at t=1.25, 1.53 s). Prone needs the reverse (stand ->
	# lie) for the entry, and the first frame held for the ProneBlend —
	# all in a "reel" library, game parity (CharacterAnimation's
	# pronefix). LayToIdle itself is LOOP_NONE: it is the Respawn
	# state's clip (the AUTO transition fires at clip end) and the
	# ProneExit OneShot (a looping OneShot never ends).
	if _player.has_animation("ual2/LayToIdle"):
		var lay: Animation = _player.get_animation("ual2/LayToIdle")
		lay.loop_mode = Animation.LOOP_NONE
		var reel_lib := AnimationLibrary.new()
		reel_lib.add_animation("LayToIdleReversed", _reverse_clip(lay))
		reel_lib.add_animation("ProneHold", _hold_first_frame(lay))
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

## --- AnimationTree: root StateMachine Life(Alive/Dead/Respawn); Alive is
## a BlendTree — Locomotion (BlendSpace2D, x = RightSpeed, y = ForwardSpeed)
## -> TimeScale (step-matched, driven every frame like the game) ->
## CrouchBlend (own CrouchTimeScale) -> ProneBlend (held lying pose) ->
## upper-body OneShots (Aim/Fire/Reload) -> full-body OneShots (Hit x3,
## Melee, Roll, Jump chain, Ninja chain, Slide chain, Mantle) ->
## ProneEntryShot / ProneExitShot (clip-played prone transitions,
## outermost). Respawn plays LayToIdle (get-up clip) and auto-advances
## to Alive. Every fade/xfade comes from BlendEngine.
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
	# Crouch branch (game parity: the crouch walk has its own TimeScale
	# between the locomotion node and the blend, capped at 2.0).
	var crouch_loco := AnimationNodeBlendSpace1D.new()
	crouch_loco.add_blend_point(_anim_node("Crouch_Idle_Loop"), 0.0, -1, "Crouch_Idle_Loop")
	crouch_loco.add_blend_point(_anim_node("Crouch_Fwd_Loop"), 1.0, -1, "Crouch_Fwd_Loop")
	alive.add_node("CrouchLocomotion", crouch_loco)
	var crouch_ts := AnimationNodeTimeScale.new()
	alive.add_node("CrouchTimeScale", crouch_ts)
	alive.connect_node("CrouchTimeScale", 0, "CrouchLocomotion")
	var crouch_blend := AnimationNodeBlend2.new()
	alive.add_node("CrouchBlend", crouch_blend)
	alive.connect_node("CrouchBlend", 0, last)
	alive.connect_node("CrouchBlend", 1, "CrouchTimeScale")
	last = "CrouchBlend"
	# Prone branch (game parity, Stream J): a Blend2 swaps the chain to
	# the held lying pose (reel/ProneHold — LayToIdle frame 0). The
	# entry/exit are clip-played OneShots (below, outermost); there is
	# NO Prone state and NO lying <-> standing xfade anywhere — the old
	# travel() + 0.15/0.25 s xfades melted the body mid-morph.
	alive.add_node("Prone", _anim_node("reel/ProneHold"))
	var prone_blend := AnimationNodeBlend2.new()
	alive.add_node("ProneBlend", prone_blend)
	alive.connect_node("ProneBlend", 0, last)
	alive.connect_node("ProneBlend", 1, "Prone")
	last = "ProneBlend"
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
	# Per-shot fades from BlendEngine (Stream J): knockback uses
	# FADE_IN_HEAVY (0.17 s — the 0.08 s band is too short for a
	# full-body fall); mantle uses the game's FADE_IN/OUT_MANTLE
	# (0.10/0.20 s), not the generic transient values.
	var full: Array = [
		["HitChest", "Hit_Chest", "HitChestShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["HitHead", "Hit_Head", "HitHeadShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["Knockback", "ual2/Hit_Knockback", "KnockbackShot", BlendEngine.FADE_IN_HEAVY, BlendEngine.FADE_OUT_TRANSIENT],
		["Melee", "ual2/Melee_Hook", "MeleeShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["Roll", "Roll", "RollShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["JumpStart", _fixed_clip("Jump_Start", "JumpStartFixed"), "JumpStartShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["JumpLoop", _fixed_clip("Jump_Loop", "JumpLoopFixed"), "JumpLoopShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["JumpLand", _fixed_clip("Jump_Land", "JumpLandFixed"), "JumpLandShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["NinjaStart", _fixed_clip("ual2/NinjaJump_Start", "NinjaStartFixed"), "NinjaStartShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["NinjaLand", _fixed_clip("ual2/NinjaJump_Land", "NinjaLandFixed"), "NinjaLandShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["SlideStart", _fixed_clip("ual2/Slide_Start", "SlideStartFixed"), "SlideStartShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["SlideLoop", _fixed_clip("ual2/Slide_Loop", "SlideLoopFixed"), "SlideLoopShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["SlideExit", _fixed_clip("ual2/Slide_Exit", "SlideExitFixed"), "SlideExitShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT],
		["Mantle", "ual2/ClimbUp_1m", "MantleShot", BlendEngine.FADE_IN_MANTLE, BlendEngine.FADE_OUT_MANTLE],
	]
	for spec in full:
		alive.add_node(String(spec[0]), _anim_node(String(spec[1])))
		var shot := _oneshot(String(spec[1]), float(spec[3]), float(spec[4]), PackedStringArray())
		alive.add_node(String(spec[2]), shot)
		alive.connect_node(String(spec[2]), 0, last)
		alive.connect_node(String(spec[2]), 1, String(spec[0]))
		last = String(spec[2])
	# Prone entry/exit OneShots, outermost (game parity): the entry is
	# the reversed LayToIdle with the long fade-in (0.35 s — the
	# lie-down starts from idle after the settle, never from a
	# mid-sprint pose); the exit is the authored LayToIdle forward,
	# fading in from the lying hold it already matches.
	for spec in [["ProneEntry", "reel/LayToIdleReversed", "ProneEntryShot", BlendEngine.FADE_IN_PRONE_ENTRY, BlendEngine.FADE_OUT_TRANSIENT], ["ProneExit", "ual2/LayToIdle", "ProneExitShot", BlendEngine.FADE_IN_TRANSIENT, BlendEngine.FADE_OUT_TRANSIENT]]:
		alive.add_node(String(spec[0]), _anim_node(String(spec[1])))
		var pshot := _oneshot(String(spec[1]), float(spec[3]), float(spec[4]), PackedStringArray())
		alive.add_node(String(spec[2]), pshot)
		alive.connect_node(String(spec[2]), 0, last)
		alive.connect_node(String(spec[2]), 1, String(spec[0]))
		last = String(spec[2])
	alive.connect_node("output", 0, last)
	# Root StateMachine: Alive / Dead (Death01 holds the fallen pose) /
	# Respawn (LayToIdle get-up clip, auto-advances to Alive). Entry by
	# explicit travel() (the Start pseudo-transition is unreliable —
	# same as BUILD 10). There is NO Prone state and NO direct Dead ->
	# Alive transition: lying <-> standing is played as a clip, never
	# crossfaded (Stream J — the old xfades melted the body).
	var life := AnimationNodeStateMachine.new()
	life.add_node("Alive", alive)
	life.add_node("Dead", _anim_node("Death01"))
	life.add_node("Respawn", _anim_node("ual2/LayToIdle"))
	var to_dead := AnimationNodeStateMachineTransition.new()
	to_dead.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	to_dead.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	to_dead.xfade_time = BlendEngine.XFADE_DEATH
	life.add_transition("Alive", "Dead", to_dead)
	var to_respawn := AnimationNodeStateMachineTransition.new()
	to_respawn.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	to_respawn.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	to_respawn.xfade_time = BlendEngine.XFADE_LYING
	life.add_transition("Dead", "Respawn", to_respawn)
	var get_up := AnimationNodeStateMachineTransition.new()
	get_up.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	# SWITCH_MODE_AT_END, not IMMEDIATE: AUTO with no condition is ALWAYS
	# true (Godot docs), so an IMMEDIATE auto transition fires the moment
	# the state is entered (probe: Respawn lasted 6 frames). AT_END makes
	# the switch wait for the get-up clip to finish.
	get_up.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	get_up.xfade_time = BlendEngine.XFADE_GETUP
	life.add_transition("Respawn", "Alive", get_up)
	var redeath := AnimationNodeStateMachineTransition.new()
	redeath.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	redeath.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	redeath.xfade_time = BlendEngine.XFADE_DEATH
	life.add_transition("Respawn", "Dead", redeath)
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
	# The ledge is part of the set for the whole reel (Stream J): the old
	# code hid it here and the box vanished in one frame at 44.70 s.
	# Yaw leak fix (Stream J): walk_box turns the rig 167 deg to face the
	# ledge and the target was never reset, so OMNI SPRINT FORWARD opened
	# with a 167 deg U-turn + 1.16 s camera chase. Reset the target at
	# respawn — the character stands up and turns to face forward while
	# idle/running, with 8.5 s of settle before OMNI. (Only the TARGET is
	# reset: the yaw value itself eases to it at 4.5 rad/s, never snaps.)
	if mode == "respawn":
		_yaw_target = BASE_YAW
		_yaw_active = true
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
			# Settle first (Stream J): bleed the blend to 0 for 0.5 s so
			# the entry starts from idle, not a mid-sprint pose — the
			# 0.35 s entry fade-in then morphs idle -> lie-down, and
			# the ProneBlend (game parity, 0.65/s) arrives exactly when
			# the 1.53 s entry clip ends. The segment is 2.5 s: 0.5 s
			# settle + 1.53 s clip leaves 0.47 s of held lying pose.
			_blend_target = 0.0
			if t >= 0.5 and _fire_once("prone"):
				_fire("ProneEntryShot")
				_prone_target = 1.0
		"prone_out":
			# Clip-played stand-up (game parity): the authored LayToIdle
			# forward, ProneBlend back to 0 at 0.65/s. No xfade, no melt.
			_blend_target = 0.0
			if _fire_once("stand"):
				_fire("ProneExitShot")
				_prone_target = 0.0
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
			# Clip-played stand-up (game parity): travel to Respawn,
			# which plays LayToIdle and auto-advances to Alive — never
			# a lying <-> standing crossfade.
			_blend_target = 0.0
			if _fire_once("respawn"):
				_playback.travel("Respawn")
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
	# Warm-up (Stream J): the first get_texture() happens before the
	# first render, so saved frame 1 was pure black. Skip the first
	# call entirely — the engine renders the initial state, and the
	# next call saves it as frame 1. Segment timing is untouched (no
	# advance happens on the warm-up call).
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
		print("[REEL] segment %d/%d: %s (%.1fs, %s)" % [_seg_idx + 1, _segs.size(), label, dur, mode])
	_drive(seg, _seg_elapsed)
	# Damped locomotion blend (BlendEngine) + crouch lerp.
	var target_vec := Vector2(0.0, _blend_target)
	_blend_vec = BlendEngine.damp_vector(_blend_vec, target_vec, STEP)
	_tree.set("parameters/Alive/Locomotion/blend_position", _blend_vec)
	_crouch_blend = move_toward(_crouch_blend, _crouch_target, BlendEngine.CROUCH_LERP_RATE * STEP)
	_tree.set("parameters/Alive/CrouchBlend/blend_amount", _crouch_blend)
	_tree.set("parameters/Alive/CrouchLocomotion/blend_position", clampf(_blend_target, 0.0, 1.0))
	# Step matching (Stream J — the old reel built the TimeScale node
	# and NEVER set it, so clips played at native cadence while the
	# blend said 2/4/6 m/s). Driven exactly like the game
	# (character_animation.gd _apply_locomotion): target speed over the
	# native at the DAMPED blend vector, clamped to the step-rate band.
	_tree.set("parameters/Alive/TimeScale/scale", step_rate_for(_blend_target, _blend_vec))
	_tree.set("parameters/Alive/CrouchTimeScale/scale", crouch_rate_for(_blend_target, _crouch_target > 0.5))
	# Prone hold blend (game parity): ramps at PRONE_BLEND_RATE so it
	# arrives exactly when the entry/exit clip ends.
	_prone_blend = move_toward(_prone_blend, _prone_target, BlendEngine.PRONE_BLEND_RATE * STEP)
	_tree.set("parameters/Alive/ProneBlend/blend_amount", _prone_blend)
	# Yaw (turns) + camera follow.
	var prev_yaw := _yaw
	if _yaw_active:
		var d: float = angle_difference(_yaw, _yaw_target)
		_yaw += clampf(d, -4.5 * STEP, 4.5 * STEP)
	_char.rotation.y = _yaw
	var yaw_rate: float = angle_difference(_yaw, prev_yaw) / STEP
	# Camera yaw eases toward its target (Stream J): the old code stepped
	# straight to the 2.5 rad/s cap in one frame, so every turn and the
	# mantle side-view release started with a camera velocity jump. The
	# speed ramps at 8 rad/s^2 (full speed in ~0.3 s) and eases out as
	# the error shrinks.
	var cam_target_yaw: float = _cam_target if _cam_override else _yaw - BASE_YAW
	var desired_cam_vel: float = clampf(angle_difference(_cam_yaw, cam_target_yaw) / STEP, -2.5, 2.5)
	_cam_yaw_vel = move_toward(_cam_yaw_vel, desired_cam_vel, 8.0 * STEP)
	_cam_yaw += _cam_yaw_vel * STEP
	# Lying states (prone hold / dead) pull the camera back so the full
	# body stays in frame. The dolly eases in over 0.3 s (Stream J):
	# the old code stepped the dolly velocity from 0 to 0.8/s in the
	# same frame the body started falling, so the frame reframed while
	# the body fell. Respawn/get-up ease the camera back as the body
	# rises (lying is the prone blend, not the Respawn state).
	var lying: bool = _playback != null and (_playback.get_current_node() == "Dead" or _prone_blend > 0.5)
	if lying != _lying_prev:
		_cam_dolly_t = 0.0
		_lying_prev = lying
	_cam_dolly_t += STEP
	var dolly_rate: float = 0.8 * smoothstep(0.0, 0.3, _cam_dolly_t)
	_cam_dist = move_toward(_cam_dist, 1.5 if lying else 1.0, dolly_rate * STEP)
	_look_y = move_toward(_look_y, 0.4 if lying else 1.0, dolly_rate * STEP)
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
	# Headless has no viewport texture (Stream F): get_image() on the
	# dummy texture errors ("Parameter t is null") and returns null, so
	# the save is skipped entirely when the display server is headless
	# — the GUT reel tests run headless and drive _process directly.
	# Under xvfb the texture is real and every frame saves exactly as
	# before. The null guards stay as defence for any other backend.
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
			print("[REEL] DONE %d frames" % _frame)
			if not _test_mode:
				get_tree().quit()
