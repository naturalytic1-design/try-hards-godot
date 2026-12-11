# For every clip at mid: hand and gun-bone positions + hand-to-gun distances.
# Right hand should be at the pistol grip (~PBody); left hand at the
# foregrip (~Rif / between PBody and Rif). A distance <= ~0.05 m means the
# clip grips the gun; larger means the hands are off the gun in that clip.
extends SceneTree

const CLIPS := [
	"Rig|KDW_DPose_Idle", "Rig|KDW_Walk", "Rig|KDW_Run", "Rig|KDW_Draw",
	"Rig|KDW_Shot", "Rig|KDW_Reload_fast", "Rig|KDW_Reload_full", "Rig|KDW_Ispect",
]


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file("res://assets/viewmodel/smg-hands-fixed.glb", state)
	if err != OK:
		print("GRIP import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	var root: Node = get_root()
	root.add_child(scene)
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	for anim_name in CLIPS:
		var anim: Animation = player.get_animation(anim_name)
		player.play(anim_name)
		player.seek(anim.length * 0.5, true)
		await process_frame
		await process_frame
		var hl: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
		var hr: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
		var pb: Vector3 = skel.get_bone_global_pose(skel.find_bone("PBody_058")).origin
		var rf: Vector3 = skel.get_bone_global_pose(skel.find_bone("Rif_059")).origin
		var pm: Vector3 = skel.get_bone_global_pose(skel.find_bone("Pmag_061")).origin
		var fore: Vector3 = (pb + rf) * 0.5
		print("%s mid t=%.2f Hand_R->PBody=%.3f Hand_L->Foregrip=%.3f Hand_L->Rif=%.3f Hand_R=%s Hand_L=%s PBody=%s Rif=%s" % [
			anim_name, anim.length * 0.5, hr.distance_to(pb), hl.distance_to(fore), hl.distance_to(rf),
			str(hr), str(hl), str(pb), str(rf)])
	player.stop()
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null
