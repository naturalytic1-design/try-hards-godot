extends SceneTree
# Probe 3: dump ALL skeletons in weapon GLB; pose-compare reload on the
# weapon GLB's SmartRig skeleton vs the main rig.
func _init() -> void:
	var code := _run()
	quit(code)

func _run() -> int:
	_dump_all_skeletons("res://assets/characters/character-weapon-clips.glb")
	_dump_all_skeletons("res://assets/characters/character-cinevva-wz-adjusted.glb")
	_pose_compare()
	return 0

func _dump_all_skeletons(path: String) -> void:
	var packed: PackedScene = ResourceLoader.load(path) as PackedScene
	var inst: Node = packed.instantiate()
	print("[probe3] === SKELETONS %s ===" % path)
	for s in inst.find_children("*", "Skeleton3D", true, false):
		var skel := s as Skeleton3D
		print("[probe3] skeleton path='%s' bones=%d" % [str(inst.get_path_to(skel)), skel.get_bone_count()])
		for i in range(skel.get_bone_count()):
			print("[probe3]   %s bone %d parent=%s name='%s' rest_origin=%s" % [str(inst.get_path_to(skel)), i, str(skel.get_bone_parent(i)), str(skel.get_bone_name(i)), str(skel.get_bone_rest(i).origin)])
	inst.queue_free()

func _pose_compare() -> void:
	print("[probe3] === POSE COMPARE reload ===")
	var wpacked: PackedScene = ResourceLoader.load("res://assets/characters/character-weapon-clips.glb") as PackedScene
	var winst: Node = wpacked.instantiate()
	root.add_child(winst)
	var wskel: Skeleton3D = winst.get_node("SmartRigArmature/Skeleton3D") as Skeleton3D
	var wplayer: AnimationPlayer = winst.get_node("AnimationPlayer") as AnimationPlayer
	print("[probe3] weapon SmartRig bones=%d player clips=%d" % [wskel.get_bone_count(), wplayer.get_animation_list().size()])
	var mpacked: PackedScene = ResourceLoader.load("res://assets/characters/character-cinevva-wz-adjusted.glb") as PackedScene
	var minst: Node = mpacked.instantiate()
	root.add_child(minst)
	var mskel: Skeleton3D = minst.get_node("SmartRigArmature/Skeleton3D") as Skeleton3D
	var mplayer: AnimationPlayer = minst.get_node("AnimationPlayer") as AnimationPlayer
	var reload_anim: Animation = wplayer.get_animation("reload")
	print("[probe3] reload hips-pos keys=%d" % reload_anim.track_get_key_count(0))
	for k in range(reload_anim.track_get_key_count(0)):
		print("[probe3] reload hips pos key %d t=%.3f v=%s" % [k, reload_anim.track_get_key_time(0, k), str(reload_anim.track_get_key_value(0, k))])
	var idle_anim: Animation = mplayer.get_animation("Idle")
	print("[probe3] Idle hips pos key0 v=%s" % str(idle_anim.track_get_key_value(0, 0)))
	var lib: AnimationLibrary = mplayer.get_animation_library("")
	lib.add_animation("weapon__reload", reload_anim.duplicate(true))
	var bones: Array = ["mixamorig_Hips", "mixamorig_Spine", "mixamorig_Spine2", "mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_LeftHand", "mixamorig_RightHand", "mixamorig_LeftUpLeg", "mixamorig_LeftFoot", "mixamorig_Head"]
	for t in [0.0, 0.5, 1.0, 1.5, 1.99]:
		wplayer.play("reload")
		wplayer.seek(t, true)
		mplayer.play("weapon__reload")
		mplayer.seek(t, true)
		print("[probe3] --- t=%.2f ---" % t)
		for b in bones:
			var wi := wskel.find_bone(b)
			var mi := mskel.find_bone(b)
			var wo := Vector3.ZERO
			var mo := Vector3.ZERO
			if wi >= 0:
				wo = wskel.get_bone_global_pose(wi).origin
			if mi >= 0:
				mo = mskel.get_bone_global_pose(mi).origin
			print("[probe3] t=%.2f %-22s weapon=%s main=%s diff=%.4f" % [t, b, str(wo), str(mo), wo.distance_to(mo)])
		# also rotation difference: global basis angle for LeftArm
		for b in ["mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_Spine2"]:
			var wi := wskel.find_bone(b)
			var mi := mskel.find_bone(b)
			if wi >= 0 and mi >= 0:
				var wq: Quaternion = wskel.get_bone_global_pose(wi).basis.get_rotation_quaternion()
				var mq: Quaternion = mskel.get_bone_global_pose(mi).basis.get_rotation_quaternion()
				var ang: float = rad_to_deg(wq.angle_to(mq))
				print("[probe3] t=%.2f ROT %-22s angle_diff=%.2f deg" % [t, b, ang])
	winst.queue_free()
	minst.queue_free()
