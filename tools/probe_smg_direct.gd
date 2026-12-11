# Direct SMG probe: import the ORIGINAL file as authored, list the node
# chain (frame bug), animations, track resolution, and per-clip
# hand-to-gun distances. No fixes, no IK — measure what the clips do.
extends SceneTree

const RIG := "res://assets/viewmodel/smg-fps-animations.glb"
const CLIPS := [
	"Rig|KDW_DPose_Idle", "Rig|KDW_Walk", "Rig|KDW_Run", "Rig|KDW_Draw",
	"Rig|KDW_Shot", "Rig|KDW_Reload_fast", "Rig|KDW_Reload_full", "Rig|KDW_Ispect",
]


func _init() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_file(RIG, state)
	if err != OK:
		print("PROBE import err ", err)
		quit(1)
		return
	var scene: Node = doc.generate_scene(state)
	get_root().add_child(scene)
	# Node chain from the rig root down to the skeleton.
	var n: Node = scene
	while n != null:
		print("CHAIN node=%s class=%s pos=%s rot=%s scale=%s" % [
			n.name, n.get_class(),
			str(n.transform.origin) if n is Node3D else "?",
			str((n as Node3D).rotation) if n is Node3D else "?",
			str((n as Node3D).scale) if n is Node3D else "?"])
		var next: Node = null
		for c in n.get_children():
			if c is Node3D:
				next = c
				break
		n = next
		if n != null and n.get_class() == "Skeleton3D":
			print("CHAIN node=%s class=%s" % [n.name, n.get_class()])
			break
	var skel: Skeleton3D = _find_first(scene, "Skeleton3D") as Skeleton3D
	var player: AnimationPlayer = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	print("BONES count=%d" % skel.get_bone_count())
	for i in skel.get_bone_count():
		print("BONE %d name=%s parent=%d rest=%s" % [i, skel.get_bone_name(i), skel.get_bone_parent(i), str(skel.get_bone_rest(i).origin)])
	print("ANIMS count=%d" % player.get_animation_list().size())
	for an in player.get_animation_list():
		print("ANIM %s len=%.2f tracks=%d" % [an, player.get_animation(an).length, player.get_animation(an).get_track_count()])
	# Track resolution: every track path must resolve to a node.
	var unresolved := 0
	for an in player.get_animation_list():
		var a: Animation = player.get_animation(an)
		for t in a.get_track_count():
			var tp: NodePath = a.track_get_path(t)
			var target: Node = scene.get_node_or_null(tp)
			if target == null:
				unresolved += 1
				print("UNRESOLVED anim=%s track=%d path=%s" % [an, t, str(tp)])
	print("UNRESOLVED total=%d" % unresolved)
	# Gun meshes: AABB in skeleton space.
	var meshes: Array = []
	_collect(scene, "MeshInstance3D", meshes)
	var skel_xf: Transform3D = skel.global_transform
	for m in meshes:
		var mi: MeshInstance3D = m
		var aabb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = skel_xf.affine_inverse() * mi.global_transform
		var c0: Vector3 = xf * aabb.position
		var c1: Vector3 = xf * aabb.end
		print("MESH %s tris=%d skel_min=%s skel_max=%s size=%s" % [
			mi.name, mi.mesh.get_surface_count(), str(c0), str(c1), str(c1 - c0)])
	# Per-clip hand/gun bone positions at mid-clip.
	for anim_name in CLIPS:
		var anim: Animation = player.get_animation(anim_name)
		if anim == null:
			print("CLIP MISSING %s" % anim_name)
			continue
		player.play(anim_name)
		player.seek(anim.length * 0.5, true)
		await process_frame
		await process_frame
		var hl: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_L_016")).origin
		var hr: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_R_00")).origin
		var pb: Vector3 = skel.get_bone_global_pose(skel.find_bone("PBody_058")).origin
		var rf: Vector3 = skel.get_bone_global_pose(skel.find_bone("Rif_059")).origin
		var pm: Vector3 = skel.get_bone_global_pose(skel.find_bone("Pmag_061")).origin
		var tr: Vector3 = skel.get_bone_global_pose(skel.find_bone("Trigger_060")).origin
		var fore: Vector3 = (pb + rf) * 0.5
		print("CLIP %s mid Hand_R->PBody=%.3f Hand_L->Fore=%.3f Hand_L->Rif=%.3f Hand_R=%s Hand_L=%s PBody=%s Rif=%s Pmag=%s Trig=%s" % [
			anim_name, hr.distance_to(pb), hl.distance_to(fore), hl.distance_to(rf),
			str(hr), str(hl), str(pb), str(rf), str(pm), str(tr)])
	player.stop()
	print("PROBE DONE")
	quit(0)


func _find_first(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var found: Node = _find_first(c, cls)
		if found != null:
			return found
	return null


func _collect(n: Node, cls: String, out_arr: Array) -> void:
	if n.get_class() == cls:
		out_arr.append(n)
	for c in n.get_children():
		_collect(c, cls, out_arr)
