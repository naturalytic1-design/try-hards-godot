extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## TPS human rig audit: skeleton/bone orientations, arm segment
## lengths, palm geometry (wrist -> finger bases), finger chains.
## Run: godot --headless --path . -s tools/tps_hold_audit.gd
func _init() -> void:
	var body := Node3D.new()
	root.add_child(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	anim.setup(rig_scene, SharedAnimLibraries.shared_library("extra"), null)
	var sk: Skeleton3D = anim.skeleton
	print("[AUDIT] bones=", sk.get_bone_count())
	for i in sk.get_bone_count():
		var parent := sk.get_bone_parent(i)
		print("[AUDIT] bone %d %s parent=%s rest_origin=%s" % [i, sk.get_bone_name(i),
			sk.get_bone_name(parent) if parent >= 0 else "-",
			str(sk.get_bone_rest(i).origin.snapped(Vector3.ONE * 0.001))])
	for side in ["l", "r"]:
		var hand := sk.find_bone("hand_" + side)
		var hb := sk.get_bone_global_rest(hand)
		print("[AUDIT] hand_%s rest_global origin=%s basis_x=%s y=%s z=%s" % [side,
			str(hb.origin.snapped(Vector3.ONE * 0.001)),
			str(hb.basis.x.snapped(Vector3.ONE * 0.01)),
			str(hb.basis.y.snapped(Vector3.ONE * 0.01)),
			str(hb.basis.z.snapped(Vector3.ONE * 0.01))])
		for f in ["thumb", "index", "middle", "ring", "pinky"]:
			var b1 := sk.find_bone("%s_01_%s" % [f, side])
			var b3 := sk.find_bone("%s_03_%s" % [f, side])
			if b1 < 0:
				print("[AUDIT] %s_%s MISSING" % [f, side])
				continue
			var p1: Vector3 = sk.get_bone_global_rest(b1).origin
			var p3: Vector3 = sk.get_bone_global_rest(b3).origin if b3 >= 0 else p1
			# finger-base offset in hand-bone local space
			var local: Vector3 = hb.affine_inverse() * p1
			print("[AUDIT] %s_%s base_offset_handlocal=%s len01_to_03=%.3f" % [f, side,
				str(local.snapped(Vector3.ONE * 0.001)), p1.distance_to(p3)])
		var up := sk.find_bone("upperarm_" + side)
		var lo := sk.find_bone("lowerarm_" + side)
		var cl := sk.find_bone("clavicle_" + side)
		print("[AUDIT] arm_%s clavicle->upper=%.3f upper=%.3f lower=%.3f total_reach=%.3f" % [side,
			sk.get_bone_global_rest(cl).origin.distance_to(sk.get_bone_global_rest(up).origin),
			sk.get_bone_global_rest(up).origin.distance_to(sk.get_bone_global_rest(lo).origin),
			sk.get_bone_global_rest(lo).origin.distance_to(hb.origin),
			sk.get_bone_global_rest(up).origin.distance_to(sk.get_bone_global_rest(lo).origin)
			+ sk.get_bone_global_rest(lo).origin.distance_to(hb.origin)])
	# Clip families present (retargeting coherence inventory)
	for lib_name in anim.anim_player.get_animation_library_list():
		var lib := anim.anim_player.get_animation_library(lib_name)
		print("[AUDIT] library '%s' clips=%d %s" % [lib_name, lib.get_animation_list().size(),
			str(lib.get_animation_list()).substr(0, 400)])
	print("[AUDIT] DONE")
	quit()
