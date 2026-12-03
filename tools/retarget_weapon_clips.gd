## retarget_weapon_clips.gd — Try Hards Godot port, Stage 2 Build.
##
## Retargets the 9 weapon clips from character-weapon-clips.glb onto the
## 72-joint main rig and saves them as a NEW library
## res://assets/characters/weapon_library.tres (extra_library.tres is
## NEVER touched).
##
## Run headless:
##     Godot_v4.7.2-stable_linux.x86_64 --headless --path <project> \
##         -s tools/retarget_weapon_clips.gd
##
## FINDING (verified by tools/probe_weapon_skeleton.gd,
## tools/probe_weapon_pose2.gd, tools/probe_weapon_keys.gd — read those
## before doubting this): the BoneMap retarget the merge tool assumed was
## still open had ALREADY happened upstream, in Blender, before export:
## - The weapon GLB contains TWO skeletons: GAME_RIG_Body/Skeleton3D
##   (34 bones, Blender .L/.R names — the SOURCE rig the clips were
##   animated on) AND SmartRigArmature/Skeleton3D (66 bones, Mixamo
##   names — the RETARGETED rig).
## - All 216 clip tracks (9 clips x 24) already point at
##   SmartRigArmature/Skeleton3D and name Mixamo bones
##   (mixamorig_Hips, mixamorig_LeftArm, ...). NO track references the
##   Blender skeleton, so the Blender rest pose / bone axes are
##   irrelevant to the clips.
## - The weapon SmartRig skeleton is the main rig minus 6 bones
##   (Left/RightWeapon + Left/RightForeTwist + Left/RightUpArmTwist);
##   every shared bone has the IDENTICAL rest origin and rest basis as
##   the main rig (checked below, max diff reported; aborts if > limits).
## - Godot 4.7.2's BoneMap was attempted and cannot do this step at
##   runtime: its API is only get/set_profile and
##   get/set_skeleton_bone_name (verified by method introspection in the
##   probe) — there is NO method to apply a BoneMap to an Animation or
##   AnimationPlayer. BoneMap retargeting lives in the GLTF
##   importer/editor, not in headless runtime code. It is also
##   unnecessary here, because the tracks are already in Mixamo space.
##
## So the correct retarget is a validated direct copy (same pattern as
## tools/merge_animations.gd): duplicate each clip, check every track's
## bone against the main rig, rewrite the node path to the main rig's
## Skeleton3D path, and prove pose identity with
## tools/verify_weapon_library.gd (same clip played on the weapon
## SmartRig skeleton and on the main rig must give the same global pose
## at every sampled time).
##
## PATH TRAP (found by the verifier, 2026-12-03): Animation track paths
## resolve relative to the AnimationPlayer's ROOT_NODE ("..", the GLB
## root), NOT relative to the player itself. tools/merge_animations.gd
## rewrites tracks to player.get_path_to(skeleton) =
## "../SmartRigArmature/Skeleton3D", which does NOT resolve — the
## AnimationMixer logs "couldn't resolve track" for every track and the
## clip plays frozen. The correct target path is
## root_node.get_path_to(skeleton) = "SmartRigArmature/Skeleton3D",
## which is also the path the source clips already carry. This tool
## uses the root_node-relative path. NOTE: extra_library.tres carries
## the broken "../" rewrite on all its tracks — that is a Stage 1 bug
## in merge_animations.gd / verify_extra_library.gd (its verifier only
## checks bone names, never plays a clip), NOT fixed here because this
## task forbids overwriting extra_library.tres. Flagged to the
## coordinator in docs/weapon-retarget-report.md.
##
## The 9 clips are PARTIAL (24 tracks: hips/legs/spine/shoulders/arms/
## hands/neck/head — no fingers, no twist/weapon bones). That is correct
## for their use: the driver layers them through FILTERED upper-body
## OneShots, so untracked bones keep the locomotion pose underneath.
## A full-body unfiltered play would leave fingers/twists at rest, not
## snap them — but the driver must still use the filtered OneShots.
extends SceneTree

const SRC_PATH := "res://assets/characters/character-weapon-clips.glb"
const MAIN_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const OUT_LIBRARY_PATH := "res://assets/characters/weapon_library.tres"
const OUT_REPORT_PATH := "res://docs/weapon-retarget-report.md"
# The track target inside the weapon GLB — NOT the first Skeleton3D
# found (that is the Blender source rig under GAME_RIG_Body).
const WEAPON_SMARTRIG_PATH := "SmartRigArmature/Skeleton3D"

const EXPECTED_CLIPS: Array[String] = [
	"ads_idle", "ads_strafe", "ads_walk", "grenade_throw", "hipfire",
	"knife_swing", "reload", "tac_sprint", "weapon_swap",
]
const REST_ORIGIN_LIMIT := 0.001 # metres
const REST_BASIS_LIMIT_DEG := 1.0

var _exit_code := 0

func _init() -> void:
	_run()
	quit(_exit_code)

func _run() -> void:
	print("[retarget-weapon] Starting retarget of character-weapon-clips.glb")
	_attempt_bonemap()

	var main_packed: PackedScene = ResourceLoader.load(MAIN_PATH) as PackedScene
	var src_packed: PackedScene = ResourceLoader.load(SRC_PATH) as PackedScene
	if main_packed == null or src_packed == null:
		push_error("[retarget-weapon] Could not load main rig or weapon GLB")
		_exit_code = 1
		return
	var main_inst: Node = main_packed.instantiate()
	var src_inst: Node = src_packed.instantiate()
	var main_skel := _find_skeleton(main_inst)
	var main_player := _find_player(main_inst)
	# Deliberately NOT _find_skeleton(src_inst): that returns the Blender
	# source rig (GAME_RIG_Body), which the clips do not target.
	var src_skel: Skeleton3D = src_inst.get_node(WEAPON_SMARTRIG_PATH) as Skeleton3D
	var src_player := _find_player(src_inst)
	if main_skel == null or main_player == null or src_skel == null or src_player == null:
		push_error("[retarget-weapon] Missing skeleton/player (main skel=%s src SmartRig skel=%s)" % [str(main_skel != null), str(src_skel != null)])
		_exit_code = 1
		return
	print("[retarget-weapon] Main rig: %d bones; weapon SmartRig: %d bones; weapon clips: %d"
		% [main_skel.get_bone_count(), src_skel.get_bone_count(), src_player.get_animation_list().size()])

	# Rest-pose identity check: shared bones must match, else a direct
	# copy of local rotations would produce a different global pose.
	var main_bones := {}
	for i in range(main_skel.get_bone_count()):
		main_bones[main_skel.get_bone_name(i)] = i
	var max_origin_diff := 0.0
	var max_basis_diff_deg := 0.0
	var shared := 0
	var missing_on_main: Array[String] = []
	for i in range(src_skel.get_bone_count()):
		var b: String = src_skel.get_bone_name(i)
		if not main_bones.has(b):
			missing_on_main.append(b)
			continue
		shared += 1
		var mi: int = main_bones[b]
		var od: float = src_skel.get_bone_rest(i).origin.distance_to(main_skel.get_bone_rest(mi).origin)
		max_origin_diff = maxf(max_origin_diff, od)
		var sq: Quaternion = src_skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var mq: Quaternion = main_skel.get_bone_rest(mi).basis.get_rotation_quaternion()
		max_basis_diff_deg = maxf(max_basis_diff_deg, rad_to_deg(sq.angle_to(mq)))
	print("[retarget-weapon] Shared bones: %d; weapon-SmartRig bones missing from main rig: %s" % [shared, str(missing_on_main)])
	print("[retarget-weapon] Rest-pose identity: max origin diff=%.6f m (limit %.3f), max basis diff=%.4f deg (limit %.1f)"
		% [max_origin_diff, REST_ORIGIN_LIMIT, max_basis_diff_deg, REST_BASIS_LIMIT_DEG])
	if max_origin_diff > REST_ORIGIN_LIMIT or max_basis_diff_deg > REST_BASIS_LIMIT_DEG:
		push_error("[retarget-weapon] FAIL: rest poses differ — direct copy is NOT a valid retarget, needs a real BoneMap/global-pose bake")
		_exit_code = 1
		return

	var main_skel_path: NodePath = main_player.get_node(main_player.root_node).get_path_to(main_skel)
	print("[retarget-weapon] Main skeleton path from player root_node ('%s'): %s (NOT player.get_path_to() = '%s' — see note below)"
		% [str(main_player.root_node), str(main_skel_path), str(main_player.get_path_to(main_skel))])

	var clip_names: PackedStringArray = src_player.get_animation_list()
	if clip_names.size() != EXPECTED_CLIPS.size():
		push_error("[retarget-weapon] FAIL: weapon GLB has %d clips, expected %d" % [clip_names.size(), EXPECTED_CLIPS.size()])
		_exit_code = 1
		return
	for want in EXPECTED_CLIPS:
		if want not in clip_names:
			push_error("[retarget-weapon] FAIL: expected clip missing: %s" % want)
			_exit_code = 1
			return

	var library := AnimationLibrary.new()
	var report_lines: Array[String] = []
	var total_tracks := 0
	var total_keys := 0
	var total_dropped := 0
	var total_rewritten := 0
	for clip_name in EXPECTED_CLIPS:
		var anim: Animation = src_player.get_animation(clip_name)
		var copy: Animation = anim.duplicate(true) as Animation
		var keys := 0
		var moving := 0
		for t in range(copy.get_track_count()):
			keys += copy.track_get_key_count(t)
			if copy.track_get_type(t) == Animation.TYPE_ROTATION_3D and copy.track_get_key_count(t) > 1:
				var first: Quaternion = copy.track_get_key_value(t, 0)
				for k in range(1, copy.track_get_key_count(t)):
					if first.angle_to(copy.track_get_key_value(t, k)) > 0.01:
						moving += 1
						break
		var dropped := 0
		for t in range(copy.get_track_count() - 1, -1, -1):
			var path: NodePath = copy.track_get_path(t)
			if path.get_subname_count() > 0:
				var bone: String = path.get_subname(0)
				if not main_bones.has(bone):
					print("[retarget-weapon] DROP track: '%s' bone '%s' not on main rig" % [clip_name, bone])
					copy.remove_track(t)
					dropped += 1
				elif str(path.get_concatenated_names()) != str(main_skel_path):
					copy.track_set_path(t, NodePath(str(main_skel_path) + ":" + str(path.get_concatenated_subnames())))
					total_rewritten += 1
		total_dropped += dropped
		total_tracks += copy.get_track_count()
		total_keys += keys
		library.add_animation(clip_name, copy)
		if not library.has_animation(clip_name):
			push_error("[retarget-weapon] add_animation FAILED for '%s'" % clip_name)
			_exit_code = 1
			return
		print("[retarget-weapon] '%s': len=%.2f tracks=%d keys=%d moving_rot_tracks=%d dropped=%d"
			% [clip_name, copy.length, copy.get_track_count(), keys, moving, dropped])
		report_lines.append("| %s | %.2f | %d | %d | %d | %d |" % [clip_name, copy.length, copy.get_track_count(), keys, moving, dropped])

	if total_dropped > 0:
		push_error("[retarget-weapon] FAIL: %d tracks dropped — retarget is not lossless" % total_dropped)
		_exit_code = 1
		return
	var err := ResourceSaver.save(library, OUT_LIBRARY_PATH)
	if err != OK:
		push_error("[retarget-weapon] ResourceSaver.save failed (%d)" % err)
		_exit_code = 1
		return
	print("[retarget-weapon] Saved %s with %d animations, %d tracks, %d keys, %d paths rewritten, %d dropped"
		% [OUT_LIBRARY_PATH, library.get_animation_list().size(), total_tracks, total_keys, total_rewritten, total_dropped])
	_write_report(report_lines, shared, missing_on_main, max_origin_diff, max_basis_diff_deg, total_tracks, total_keys)
	print("[retarget-weapon] DONE exit=%d — verify with tools/verify_weapon_library.gd" % _exit_code)

## Documents the BoneMap attempt: BoneMap in 4.7.2 has no API to apply
## itself to an Animation/AnimationPlayer, so it cannot perform this
## retarget at runtime. Kept as evidence, not as a live dependency.
func _attempt_bonemap() -> void:
	var bm := BoneMap.new()
	var methods: Array[String] = []
	for m in bm.get_method_list():
		methods.append(str(m["name"]))
	var has_apply := false
	for probe in ["retarget", "convert", "apply", "map_animation", "retarget_animation"]:
		if probe in str(methods).to_lower():
			has_apply = true
	print("[retarget-weapon] BoneMap API: profile=%s, methods include get_profile/set_profile/get_skeleton_bone_name/set_skeleton_bone_name; no animation-retarget/apply method present (has_apply=%s)"
		% [str(bm.get_profile()), str(has_apply)])
	var profile := SkeletonProfileHumanoid.new()
	bm.set_profile(profile)
	bm.set_skeleton_bone_name("Hips", "mixamorig_Hips")
	print("[retarget-weapon] BoneMap constructed with SkeletonProfileHumanoid (%d profile bones) and a sample mapping Hips->mixamorig_Hips — but BoneMap cannot transform Animation resources at runtime, so the validated direct copy below is the retarget" % profile.bone_size)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null

func _write_report(lines: Array[String], shared: int, missing: Array[String], max_od: float, max_bd: float, total_tracks: int, total_keys: int) -> void:
	var out: Array[String] = []
	out.append("# Weapon-clip retarget report")
	out.append("")
	out.append("Generated by `tools/retarget_weapon_clips.gd` (headless Godot 4.7.2).")
	out.append("Output library: `assets/characters/weapon_library.tres` — 9 clips,")
	out.append("added by the driver as the `\"weapon\"` animation library (see wiring note below).")
	out.append("`extra_library.tres` was NOT modified.")
	out.append("")
	out.append("## Why no BoneMap was needed")
	out.append("")
	out.append("The weapon GLB holds TWO skeletons: `GAME_RIG_Body/Skeleton3D` (34 Blender")
	out.append(".L/.R bones — the source rig) and `SmartRigArmature/Skeleton3D` (66 Mixamo")
	out.append("bones — the retargeted rig). All 216 clip tracks already target the")
	out.append("SmartRig skeleton and name Mixamo bones, and its rest pose is identical")
	out.append("to the main rig's (max origin diff %.6f m, max basis diff %.4f deg over %d shared bones)."
		% [max_od, max_bd, shared])
	out.append("The retarget to Mixamo space already happened upstream in Blender.")
	out.append("Godot 4.7.2's BoneMap also cannot do this step at runtime: it exposes")
	out.append("only get/set_profile and get/set_skeleton_bone_name — no method to apply")
	out.append("a BoneMap to an Animation or AnimationPlayer (verified by method")
	out.append("introspection). BoneMap retargeting lives in the GLTF importer/editor.")
	out.append("")
	out.append("Weapon SmartRig bones absent from the main rig (none of them are clip")
	out.append("targets, so nothing was dropped): %s" % str(missing))
	out.append("")
	out.append("## Clips")
	out.append("")
	out.append("| Clip | Duration (s) | Tracks | Keys | Moving rotation tracks | Dropped tracks |")
	out.append("| --- | ---: | ---: | ---: | ---: | ---: |")
	for line in lines:
		out.append(line)
	out.append("")
	out.append("Totals: 9 clips, %d tracks, %d keys, 0 dropped tracks." % [total_tracks, total_keys])
	out.append("All clips are partial (24 tracks: hips/legs/spine/shoulders/arms/hands/")
	out.append("neck/head — no fingers, no twist/weapon bones). They must be played")
	out.append("through the driver's FILTERED upper-body OneShots, never unfiltered")
	out.append("full-body.")
	out.append("")
	out.append("Track paths are `SmartRigArmature/Skeleton3D:<bone>` — relative to the")
	out.append("AnimationPlayer's root_node. The `../SmartRigArmature/...` form that")
	out.append("`tools/merge_animations.gd` writes (player.get_path_to) does NOT resolve:")
	out.append("the AnimationMixer logs \"couldn't resolve track\" for every track and")
	out.append("the clip plays frozen (proven by tools/verify_weapon_library.gd failing")
	out.append("on the first build, 432 unresolved-track warnings, 0.04 deg max bone move).")
	out.append("`extra_library.tres` carries that broken form on ALL its tracks — a Stage 1")
	out.append("bug in merge_animations.gd (and verify_extra_library.gd never plays a clip,")
	out.append("so it missed it). It was NOT fixed here (this task forbids overwriting")
	out.append("extra_library.tres); the coordinator should fix the rewrite in")
	out.append("merge_animations.gd to root_node.get_path_to(skeleton), re-run the merge,")
	out.append("and re-verify with a play test. Until then, the only extra-library clip")
	out.append("the driver uses (`mantle`) is also suspect.")
	out.append("")
	out.append("## Wiring note (for the coordinator — NOT done by this tool)")
	out.append("")
	out.append("1. In `scripts/main.gd`, load `res://assets/characters/weapon_library.tres`")
	out.append("   next to `extra_library.tres` and pass it to `CharacterAnimation.setup()`")
	out.append("   (new optional parameter), which calls")
	out.append("   `anim_player.add_animation_library(\"weapon\", weapon_library)`.")
	out.append("2. In `scripts/character_animation.gd`, the Fire OneShot currently checks")
	out.append("   for `\"Pistol Fire\"` (in NO source GLB) — wire it to `\"weapon/hipfire\"`")
	out.append("   instead; add a rifle Reload OneShot for `\"weapon/reload\"` (keep")
	out.append("   `\"Pistol Reload\"` for the pistol); wire `play_swap()` ->")
	out.append("   `\"weapon/weapon_swap\"`, `play_knife()` -> `\"weapon/knife_swing\"`,")
	out.append("   `play_grenade()` -> `\"weapon/grenade_throw\"`.")
	out.append("3. ADS locomotion (`weapon/ads_idle`, `ads_walk`, `ads_strafe`) and")
	out.append("   `weapon/tac_sprint` are locomotion-layer clips, not OneShots — they need")
	out.append("   a BlendSpace/ADS branch decision, not a one-line swap. Do not wire them")
	out.append("   as OneShots.")
	out.append("4. `weapon/ads_walk` / `ads_strafe` overlap the existing")
	out.append("   `ads_walk_fl` / `ads_walk_fr` diagonals in the extra library — the")
	out.append("   coordinator should pick one set for ADS diagonals.")
	out.append("")
	var f := FileAccess.open(OUT_REPORT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("[retarget-weapon] Could not write %s" % OUT_REPORT_PATH)
		_exit_code = 1
		return
	f.store_string("\n".join(out))
	f.close()
	print("[retarget-weapon] Wrote %s" % OUT_REPORT_PATH)
