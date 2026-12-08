## verify_weapon_library.gd — independent check of the retargeted weapon library.
## Loads res://assets/characters/weapon_library.tres fresh (no retarget logic),
## re-validates every track's bone against the main rig, then plays every clip
## on the main rig (AnimationPlayer.seek at 5 times) and checks:
##  - the clip actually moves bones on the main rig (max local-rotation change
##    across sampled times > 2 deg for at least one tracked bone), and
##  - pose fidelity: the same clip played on the weapon GLB's own SmartRig
##    skeleton gives the same global pose (max origin diff < 5 mm, max global
##    rotation diff < 1 deg over tracked bones).
## Run headless:
##     Godot_v4.7.2-stable_linux.x86_64 --headless --path <project> \
##         -s tools/verify_weapon_library.gd
## Exit 0 = all checks pass.
extends SceneTree

const LIB_PATH := "res://assets/characters/weapon_library.tres"
const MAIN_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const SRC_PATH := "res://assets/characters/character-weapon-clips.glb"
const EXPECTED := ["ads_idle", "ads_strafe", "ads_walk", "grenade_throw", "hipfire",
	"knife_swing", "reload", "tac_sprint", "weapon_swap"]
const SAMPLE_TIMES := [0.0, 0.5, 1.0, 1.5, 1.99]
const MOVE_LIMIT_DEG := 2.0
const FIDELITY_POS_LIMIT := 0.005
const FIDELITY_ROT_LIMIT_DEG := 1.0

func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	var lib := ResourceLoader.load(LIB_PATH) as AnimationLibrary
	if lib == null:
		push_error("[verify-weapon] Could not load %s" % LIB_PATH)
		return 1
	var names: PackedStringArray = lib.get_animation_list()
	print("[verify-weapon] weapon_library.tres holds %d animations (expected 9)" % names.size())
	if names.size() != EXPECTED.size():
		push_error("[verify-weapon] FAIL: clip count mismatch")
		return 1
	for want in EXPECTED:
		if not lib.has_animation(want):
			push_error("[verify-weapon] FAIL: missing clip '%s'" % want)
			return 1

	var main_packed: PackedScene = ResourceLoader.load(MAIN_PATH) as PackedScene
	var src_packed: PackedScene = ResourceLoader.load(SRC_PATH) as PackedScene
	var main_inst: Node = main_packed.instantiate()
	var src_inst: Node = src_packed.instantiate()
	root.add_child(main_inst)
	root.add_child(src_inst)
	var mskel: Skeleton3D = main_inst.get_node("SmartRigArmature/Skeleton3D") as Skeleton3D
	var mplayer: AnimationPlayer = main_inst.get_node("AnimationPlayer") as AnimationPlayer
	var wskel: Skeleton3D = src_inst.get_node("SmartRigArmature/Skeleton3D") as Skeleton3D
	var wplayer: AnimationPlayer = src_inst.get_node("AnimationPlayer") as AnimationPlayer
	if mskel == null or mplayer == null or wskel == null or wplayer == null:
		push_error("[verify-weapon] FAIL: missing skeleton/player")
		return 1
	print("[verify-weapon] Main rig: %d bones; weapon SmartRig: %d bones" % [mskel.get_bone_count(), wskel.get_bone_count()])

	# 1. Bone validation, same standard as verify_extra_library.gd.
	# Track node part must equal the main rig's player->skeleton path
	# ("../SmartRigArmature/Skeleton3D") — the same rewrite
	# tools/merge_animations.gd applies to extra_library.tres.
	var main_skel_path: NodePath = mplayer.get_node(mplayer.root_node).get_path_to(mskel)
	var bones := {}
	for i in range(mskel.get_bone_count()):
		bones[mskel.get_bone_name(i)] = true
	var bad_tracks := 0
	var total_tracks := 0
	for clip_name in names:
		var anim: Animation = lib.get_animation(clip_name)
		for t in range(anim.get_track_count()):
			total_tracks += 1
			var path: NodePath = anim.track_get_path(t)
			if path.get_subname_count() > 0 and not bones.has(path.get_subname(0)):
				print("[verify-weapon] BAD TRACK: '%s' track %d bone '%s' not on main rig" % [clip_name, t, path.get_subname(0)])
				bad_tracks += 1
			if str(path.get_concatenated_names()) != str(main_skel_path):
				print("[verify-weapon] BAD PATH: '%s' track %d path '%s' (want node '%s')" % [clip_name, t, str(path), str(main_skel_path)])
				bad_tracks += 1
	print("[verify-weapon] Tracks checked: %d, bad bone tracks: %d" % [total_tracks, bad_tracks])
	# 337 tracks, not the old 216 (9x24): the 2026-12-08 Blender cleaning
	# legitimately adds tracks — finger-curl rotations on 30 finger joints
	# + shoulder-shift location tracks in the 4 cleaned aim actions
	# (ads_idle/ads_strafe/ads_walk 55 each, hipfire 54), and the
	# knife_swing/reload clips lose one constant track each in the
	# importer's immutable-track removal (23 each; their Blender
	# F-curves are unchanged, poses identical). The substantive check
	# is still 0 bad tracks; the total is a tripwire for silent drops.
	if bad_tracks > 0 or total_tracks != 337:
		push_error("[verify-weapon] FAIL: expected 337 tracks with 0 bad, got %d tracks / %d bad" % [total_tracks, bad_tracks])
		return 1

	# 2. Play test on the main rig + fidelity vs the weapon SmartRig.
	mplayer.add_animation_library("weapon", lib)
	var failures := 0
	for clip_name in EXPECTED:
		if not mplayer.has_animation("weapon/" + clip_name):
			push_error("[verify-weapon] FAIL: 'weapon/%s' does not resolve on the main rig's player" % clip_name)
			failures += 1
			continue
		# Sample local poses on the main rig across time.
		var first_quats := {}
		var max_move_deg := 0.0
		var max_move_bone := ""
		var main_samples: Array = []
		mplayer.play("weapon/" + clip_name)
		for t in SAMPLE_TIMES:
			mplayer.seek(t, true)
			var sample := {}
			for track_bone in _track_bones(lib.get_animation(clip_name)):
				var idx := mskel.find_bone(track_bone)
				if idx < 0:
					continue
				var q: Quaternion = mskel.get_bone_pose(idx).basis.get_rotation_quaternion()
				sample[track_bone] = q
				if not first_quats.has(track_bone):
					first_quats[track_bone] = q
				else:
					var d: float = rad_to_deg((first_quats[track_bone] as Quaternion).angle_to(q))
					if d > max_move_deg:
						max_move_deg = d
						max_move_bone = track_bone
			main_samples.append(sample)
		# Fidelity: same times on the weapon SmartRig skeleton.
		var max_pos_diff := 0.0
		var max_rot_diff := 0.0
		wplayer.play(clip_name)
		for si in range(SAMPLE_TIMES.size()):
			var t: float = SAMPLE_TIMES[si]
			wplayer.seek(t, true)
			mplayer.seek(t, true) # re-seek: the main pose must be at THIS t, not the last sampled t
			var sample: Dictionary = main_samples[si]
			for track_bone in sample.keys():
				var wi := wskel.find_bone(track_bone)
				var mi := mskel.find_bone(track_bone)
				if wi < 0 or mi < 0:
					continue
				var wp: Transform3D = wskel.get_bone_global_pose(wi)
				# Recompute the main rig's global pose at this time: the main
				# player is still at time t (seek is sticky per player).
				var mp: Transform3D = mskel.get_bone_global_pose(mi)
				max_pos_diff = maxf(max_pos_diff, wp.origin.distance_to(mp.origin))
				var wq: Quaternion = wp.basis.get_rotation_quaternion()
				var mq: Quaternion = mp.basis.get_rotation_quaternion()
				max_rot_diff = maxf(max_rot_diff, rad_to_deg(wq.angle_to(mq)))
		print("[verify-weapon] PLAY '%s': max bone move=%.2f deg (%s), fidelity max pos diff=%.4f m, max rot diff=%.2f deg"
			% [clip_name, max_move_deg, max_move_bone, max_pos_diff, max_rot_diff])
		if max_move_deg < MOVE_LIMIT_DEG:
			push_error("[verify-weapon] FAIL: '%s' barely moves on the main rig (%.2f deg < %.1f) — frozen clip?" % [clip_name, max_move_deg, MOVE_LIMIT_DEG])
			failures += 1
		if max_pos_diff > FIDELITY_POS_LIMIT or max_rot_diff > FIDELITY_ROT_LIMIT_DEG:
			push_error("[verify-weapon] FAIL: '%s' pose differs from the weapon SmartRig (pos %.4f m / rot %.2f deg)" % [clip_name, max_pos_diff, max_rot_diff])
			failures += 1
	if failures > 0:
		push_error("[verify-weapon] FAIL: %d play/fidelity failure(s)" % failures)
		return 1
	print("[verify-weapon] ALL CHECKS PASSED: 9 clips, 337 tracks, 0 bad, all play and match the source pose")
	return 0

func _track_bones(anim: Animation) -> Array[String]:
	var out: Array[String] = []
	for t in range(anim.get_track_count()):
		var path: NodePath = anim.track_get_path(t)
		if path.get_subname_count() > 0:
			var b: String = path.get_subname(0)
			if b not in out:
				out.append(b)
	return out
