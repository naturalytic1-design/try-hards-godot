## UAL tree smoke + G2 drive-half probe (BUILD 11 Stream B, Stage 1).
## Builds CharacterAnimation on the UAL rig via the real main.gd paths
## (UAL1 rig + merged ual_library, NO weapon library), drives it at tac
## sprint 7.0 m/s through drive_remote(), and samples thigh angles 0.3 s
## apart — the drive half of G2 (does the BlendEngine advance gait phase
## at speed on UAL?). Also prints the tree build state (profile, slide
## fix, rifle prop, which OneShots exist).
## Run: godot --headless --path . res://out/b11_ual_tree_smoke.tscn
extends Node

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const EXTRA_PATH := "res://assets/characters/ual_library.tres"

var _anim: CharacterAnimation
var _skel: Skeleton3D
var _t := 0.0
var _samples: Array = []
var _done := false
var _diag_done := false

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	var extra: AnimationLibrary = ResourceLoader.load(EXTRA_PATH) as AnimationLibrary
	_anim = CharacterAnimation.new()
	_anim.name = "CharacterAnimation"
	add_child(_anim)
	_anim.setup(rig_scene, extra, null)
	_skel = _anim.skeleton
	print("[UAL-TREE] rig_profile=%d (0=Cinevva 1=UAL)" % _anim.rig_profile())
	print("[UAL-TREE] player libraries: %s" % str(_anim.anim_player.get_animation_library_list()))
	print("[UAL-TREE] has extra/Sprint: %s extra/Slide: %s extra/ClimbUp_1m: %s extra/Death01: %s" % [
		_anim.anim_player.has_animation("extra/Sprint"),
		_anim.anim_player.has_animation("extra/Slide"),
		_anim.anim_player.has_animation("extra/ClimbUp_1m"),
		_anim.anim_player.has_animation("extra/Death01")])
	var prop: Node = _skel.find_child("RifleProp", true, false) if _skel != null else null
	print("[UAL-TREE] rifle prop present: %s" % str(prop != null))
	print("[UAL-TREE] tree active: %s root: %s" % [str(_anim.anim_tree.active), str(_anim.anim_tree.tree_root)])
	# Which OneShot requests exist in the tree (parameter list).
	var params: Array = _anim.anim_tree.get_parameter_list()
	var param_names: Array = []
	for pr in params:
		param_names.append(String(pr["name"]))
	for p in ["parameters/Alive/FireShot/request", "parameters/Alive/ReloadShot/request", "parameters/Alive/MantleShot/request", "parameters/Alive/JumpShot/request", "parameters/Alive/SlideShot/request", "parameters/Alive/SlideStartShot/request", "parameters/Alive/SlideExitShot/request", "parameters/Alive/DiveShot/request"]:
		print("[UAL-TREE] param %s exists: %s" % [p, str(p in param_names)])
	var blend_params: Array = []
	for n in param_names:
		if "blend" in n or "TimeScale" in n:
			blend_params.append(n)
	print("[UAL-TREE] blend params: %s" % str(blend_params))

func _thigh_deg(bone: String) -> float:
	var idx := _skel.find_bone(bone)
	var e: Vector3 = _skel.get_bone_global_pose(idx).basis.get_euler()
	return rad_to_deg(e.x)

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_anim.drive_remote(7.0, CharacterAnimation.RemoteState.MOVE)
	_samples.append([_t, _thigh_deg("thigh_l"), _thigh_deg("thigh_r")])
	if not _diag_done and _t >= 0.5:
		_diag_done = true
		print("[UAL-TREE] DIAG tree_state=%s" % _anim.current_tree_state())
		print("[UAL-TREE] DIAG anim_player path=%s" % str(_anim.anim_tree.anim_player))
		var ap: Node = _anim.anim_tree.get_node_or_null(_anim.anim_tree.anim_player)
		print("[UAL-TREE] DIAG anim_player resolves: %s (is anim_player: %s)" % [str(ap != null), str(ap == _anim.anim_player)])
		print("[UAL-TREE] DIAG player current_animation=%s is_playing=%s playback_active=%s" % [str(_anim.anim_player.current_animation), str(_anim.anim_player.is_playing()), str(_anim.anim_player.playback_active)])
		print("[UAL-TREE] DIAG tree blend_position=%s timescale=%s active=%s process_callback=%d" % [str(_anim.anim_tree.get("parameters/Alive/Locomotion/blend_position")), str(_anim.anim_tree.get("parameters/Alive/TimeScale/scale")), str(_anim.anim_tree.active), _anim.anim_tree.process_callback])
		print("[UAL-TREE] DIAG thigh_l pose euler=%s" % str(_skel.get_bone_global_pose(_skel.find_bone("thigh_l")).basis.get_euler()))
		print("[UAL-TREE] DIAG player pos=%s" % str(_anim.anim_player.current_animation_position))
		# Manual advance: if the tree is MANUAL-callback, this is the fix.
		_anim.anim_tree.advance(0.5)
		print("[UAL-TREE] DIAG after manual advance(0.5): thigh_l euler=%s player pos=%s" % [str(_skel.get_bone_global_pose(_skel.find_bone("thigh_l")).basis.get_euler()), str(_anim.anim_player.current_animation_position)])
	if _t >= 2.0:
		_done = true
		_report()

func _report() -> void:
	var win := 0.3
	var wstart := 0.0
	while wstart < 2.0:
		var lo_l := 1e9
		var hi_l := -1e9
		var lo_r := 1e9
		var hi_r := -1e9
		var n := 0
		for s in _samples:
			if s[0] >= wstart and s[0] < wstart + win:
				lo_l = minf(lo_l, s[1])
				hi_l = maxf(hi_l, s[1])
				lo_r = minf(lo_r, s[2])
				hi_r = maxf(hi_r, s[2])
				n += 1
		if n > 0:
			print("[UAL-TREE] drive window %.1f-%.1f: thighL range %.1f deg, thighR range %.1f deg (n=%d)" % [wstart, wstart + win, hi_l - lo_l, hi_r - lo_r, n])
		wstart += win
	for base in [0.0, 0.3, 0.6, 0.9, 1.2]:
		var a := -1
		var b := -1
		for i in range(_samples.size()):
			if a < 0 and _samples[i][0] >= base:
				a = i
			if b < 0 and _samples[i][0] >= base + 0.3:
				b = i
		if a >= 0 and b >= 0:
			print("[UAL-TREE] drive 0.3s-apart t=%.1f->%.1f: thighL d=%.1f thighR d=%.1f" % [base, base + 0.3, absf(_samples[b][1] - _samples[a][1]), absf(_samples[b][2] - _samples[a][2])])
	print("[UAL-TREE] blend: %s" % str(_anim.current_blend()))
	print("[UAL-TREE] DONE")
	get_tree().quit()
