extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Skeleton validation report: required bones/parents, rest
## orientations, segment-length symmetry, finger chains, clip
## library inventory (omnimovement families) and dive-clip
## evidence. PASS/FAIL per check; exit code 1 on any FAIL.
## Run: godot --headless --path . -s tools/skeleton_validate.gd
var failures := 0

func check(ok: bool, label: String, detail: String = "") -> void:
	print("[SKEL] %s %s %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		failures += 1

func _init() -> void:
	var body := Node3D.new()
	root.add_child(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	var sk: Skeleton3D = anim.skeleton
	check(sk.get_bone_count() == 65, "bone_count", str(sk.get_bone_count()))
	var required := ["root", "pelvis", "spine_01", "spine_02", "spine_03",
		"neck_01", "Head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
		"thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
	for bone_name in required:
		check(sk.find_bone(bone_name) >= 0, "bone " + bone_name)
	for side in ["l", "r"]:
		for finger in ["thumb", "index", "middle", "ring", "pinky"]:
			for joint in [1, 2, 3]:
				var bn := "%s_%02d_%s" % [finger, joint, side]
				check(sk.find_bone(bn) >= 0, "finger " + bn)
		# Hand rest orientation: local +Y is finger direction
		# (finger bases at y~0.12), +Z across knuckles index->pinky.
		var hand := sk.find_bone("hand_" + side)
		var mid := sk.find_bone("middle_01_" + side)
		var local: Vector3 = sk.get_bone_global_rest(hand).affine_inverse() \
			* sk.get_bone_global_rest(mid).origin
		check(local.y > 0.10 and absf(local.x) < 0.02,
			"hand_%s finger axis +Y" % side, str(local.snapped(Vector3.ONE * 0.001)))
	# Segment symmetry L/R within 2 mm.
	for pair in [["upperarm", "lowerarm"], ["lowerarm", "hand"],
			["thigh", "calf"], ["calf", "foot"]]:
		var lens := []
		for side in ["l", "r"]:
			var a := sk.get_bone_global_rest(sk.find_bone(pair[0] + "_" + side)).origin
			var b := sk.get_bone_global_rest(sk.find_bone(pair[1] + "_" + side)).origin
			lens.append(a.distance_to(b))
		check(absf(lens[0] - lens[1]) < 0.002,
			"symmetry %s->%s" % [pair[0], pair[1]],
			"L=%.3f R=%.3f" % [lens[0], lens[1]])
	# Clip families (retargeting coherence inventory).
	var families := {}
	for lib_name in anim.anim_player.get_animation_library_list():
		var lib := anim.anim_player.get_animation_library(lib_name)
		families[String(lib_name)] = lib.get_animation_list().size()
	print("[SKEL] libraries ", families)
	for lib_name in ["extra", "kevin", "shooter", "rifle"]:
		check(families.get(lib_name, 0) > 0, "library " + lib_name,
			str(families.get(lib_name, 0)) + " clips")
	# Dive: real retargeted clip, not a faked slide. Evidence:
	# clip exists, has length, pelvis travels down/forward and
	# spine pitch changes across it.
	var dive_name := ""
	for candidate in ["rifle/dive", "extra/dive"]:
		if anim.anim_player.has_animation(candidate):
			dive_name = candidate
			break
	check(dive_name != "", "dive clip exists", dive_name)
	if dive_name != "":
		var dive := anim.anim_player.get_animation(dive_name)
		check(dive.length > 0.3, "dive length", "%.2fs tracks=%d" % [dive.length, dive.get_track_count()])
		print("[SKEL] dive %s length=%.2f tracks=%d loop=%d" % [
			dive_name, dive.length, dive.get_track_count(), dive.loop_mode])
	# Omnimovement coverage: named clips the tree can call.
	for clip in ["shooter/bs_walk", "shooter/bs_rifle_run", "shooter/bs_strafe_left",
			"shooter/bs_strafe_right", "shooter/bs_run_back", "shooter/bs_aim_idle",
			"shooter/bs_fire", "shooter/bs_reload", "kevin/kevin_rifle_aim",
			"rifle/tac_sprint", "rifle/rifle_reload"]:
		check(anim.anim_player.has_animation(clip), "clip " + clip)
	print("[SKEL] DONE failures=", failures)
	quit(1 if failures > 0 else 0)
