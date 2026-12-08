## Retarget Mixamo strafe clips to the UAL skeleton (BUILD 11 Stream B).
## Godot-side track retarget (no Blender): pose the Cinevva source rig
## with the source clip, read each bone's GLOBAL rotation, convert to the
## target's frame with the per-bone rest-pose correction
##   C = Rs_rest^-1 * Rt_rest ; Gt(t) = Gs(t) * C
## (at rest Gt = Rt_rest, so the correction is exact), then derive the
## target LOCAL rotations top-down and write them as animation tracks.
## Pelvis position is copied with the rest-height offset. Twist bones
## and weapon tracks are skipped (UAL has no twist bones).
## Usage (headless): godot --headless --path . -s tools/retarget_strafe_ual.gd
## Writes the two clips into assets/characters/ual_library.tres as
## "strafe_left" / "strafe_right" and prints a verification summary.
extends SceneTree

const SRC_RIG := "res://assets/characters/character-mixamo-full16.glb"
const SRC_LIB := "res://assets/characters/extra_library.tres"
const DST_RIG := "res://assets/characters/character-ual-standard.glb"
const DST_LIB := "res://assets/characters/ual_library.tres"
const SAMPLE_HZ := 30.0

const BONE_MAP := {
	"mixamorig_Hips": "pelvis",
	"mixamorig_Spine": "spine_01",
	"mixamorig_Spine1": "spine_02",
	"mixamorig_Spine2": "spine_03",
	"mixamorig_Neck": "neck_01",
	"mixamorig_Head": "Head",
	"mixamorig_LeftShoulder": "clavicle_l",
	"mixamorig_LeftArm": "upperarm_l",
	"mixamorig_LeftForeArm": "lowerarm_l",
	"mixamorig_LeftHand": "hand_l",
	"mixamorig_RightShoulder": "clavicle_r",
	"mixamorig_RightArm": "upperarm_r",
	"mixamorig_RightForeArm": "lowerarm_r",
	"mixamorig_RightHand": "hand_r",
	"mixamorig_LeftUpLeg": "thigh_l",
	"mixamorig_LeftLeg": "calf_l",
	"mixamorig_LeftFoot": "foot_l",
	"mixamorig_LeftToeBase": "ball_l",
	"mixamorig_RightUpLeg": "thigh_r",
	"mixamorig_RightLeg": "calf_r",
	"mixamorig_RightFoot": "foot_r",
	"mixamorig_RightToeBase": "ball_r",
	"mixamorig_LeftHandIndex1": "index_01_l",
	"mixamorig_LeftHandIndex2": "index_02_l",
	"mixamorig_LeftHandIndex3": "index_03_l",
	"mixamorig_LeftHandMiddle1": "middle_01_l",
	"mixamorig_LeftHandMiddle2": "middle_02_l",
	"mixamorig_LeftHandMiddle3": "middle_03_l",
	"mixamorig_LeftHandRing1": "ring_01_l",
	"mixamorig_LeftHandRing2": "ring_02_l",
	"mixamorig_LeftHandRing3": "ring_03_l",
	"mixamorig_LeftHandPinky1": "pinky_01_l",
	"mixamorig_LeftHandPinky2": "pinky_02_l",
	"mixamorig_LeftHandPinky3": "pinky_03_l",
	"mixamorig_LeftHandThumb1": "thumb_01_l",
	"mixamorig_LeftHandThumb2": "thumb_02_l",
	"mixamorig_LeftHandThumb3": "thumb_03_l",
	"mixamorig_RightHandIndex1": "index_01_r",
	"mixamorig_RightHandIndex2": "index_02_r",
	"mixamorig_RightHandIndex3": "index_03_r",
	"mixamorig_RightHandMiddle1": "middle_01_r",
	"mixamorig_RightHandMiddle2": "middle_02_r",
	"mixamorig_RightHandMiddle3": "middle_03_r",
	"mixamorig_RightHandRing1": "ring_01_r",
	"mixamorig_RightHandRing2": "ring_02_r",
	"mixamorig_RightHandRing3": "ring_03_r",
	"mixamorig_RightHandPinky1": "pinky_01_r",
	"mixamorig_RightHandPinky2": "pinky_02_r",
	"mixamorig_RightHandPinky3": "pinky_03_r",
	"mixamorig_RightHandThumb1": "thumb_01_r",
	"mixamorig_RightHandThumb2": "thumb_02_r",
	"mixamorig_RightHandThumb3": "thumb_03_r",
}

func _find_skeleton(root: Node) -> Skeleton3D:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null

func _find_player(root: Node) -> AnimationPlayer:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer:
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null

## Global REST rotation + position for every bone of a skeleton,
## composed from the local rest transforms (get_bone_rest).
func _rest_globals(skel: Skeleton3D) -> Dictionary:
	var out := {}
	for i in range(skel.get_bone_count()):
		var parent: int = skel.get_bone_parent(i)
		var local: Transform3D = skel.get_bone_rest(i)
		if parent >= 0 and out.has(parent):
			var pg: Transform3D = out[parent]
			out[i] = pg * local
		else:
			out[i] = local
	return out

## Interpolate a rotation track at time t (slerp between adjacent keys).
func _sample_rot_track(anim: Animation, track: int, t: float) -> Quaternion:
	var n: int = anim.track_get_key_count(track)
	if n == 0:
		return Quaternion.IDENTITY
	if n == 1 or t <= anim.track_get_key_time(track, 0):
		return anim.track_get_key_value(track, 0) as Quaternion
	if t >= anim.track_get_key_time(track, n - 1):
		return anim.track_get_key_value(track, n - 1) as Quaternion
	for i in range(n - 1):
		var t0: float = anim.track_get_key_time(track, i)
		var t1: float = anim.track_get_key_time(track, i + 1)
		if t >= t0 and t <= t1:
			var f: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			var q0: Quaternion = anim.track_get_key_value(track, i) as Quaternion
			var q1: Quaternion = anim.track_get_key_value(track, i + 1) as Quaternion
			if q0.dot(q1) < 0.0:
				q1 = -q1
			return q0.slerp(q1, f)
	return anim.track_get_key_value(track, n - 1) as Quaternion

## Interpolate a position track at time t (lerp between adjacent keys).
func _sample_pos_track(anim: Animation, track: int, t: float) -> Vector3:
	var n: int = anim.track_get_key_count(track)
	if n == 0:
		return Vector3.ZERO
	if n == 1 or t <= anim.track_get_key_time(track, 0):
		return anim.track_get_key_value(track, 0) as Vector3
	if t >= anim.track_get_key_time(track, n - 1):
		return anim.track_get_key_value(track, n - 1) as Vector3
	for i in range(n - 1):
		var t0: float = anim.track_get_key_time(track, i)
		var t1: float = anim.track_get_key_time(track, i + 1)
		if t >= t0 and t <= t1:
			var f: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			var v0: Vector3 = anim.track_get_key_value(track, i) as Vector3
			var v1: Vector3 = anim.track_get_key_value(track, i + 1) as Vector3
			return v0.lerp(v1, f)
	return anim.track_get_key_value(track, n - 1) as Vector3

func _retarget_clip(src_skel: Skeleton3D, src_anim: Animation, dst_skel: Skeleton3D) -> Animation:
	var length: float = src_anim.length
	# Source track lookup by bone name: track path
	# "SmartRigArmature/Skeleton3D:mixamorig_X" (rotation or position).
	var src_rot_track := {}
	var src_pos_track := {}
	for t in range(src_anim.get_track_count()):
		var path: String = str(src_anim.track_get_path(t))
		if not path.contains(":"):
			continue
		var bone: String = path.get_slice(":", 1)
		if src_anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			src_rot_track[bone] = t
		elif src_anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
			src_pos_track[bone] = t
	var src_rest := _rest_globals(src_skel)
	var dst_rest := _rest_globals(dst_skel)
	# Per-bone correction C = Rs_rest^-1 * Rt_rest, and the rest offset.
	var corr := {}
	var dst_bone_idx := {}
	for src_name in BONE_MAP:
		var dst_name: String = BONE_MAP[src_name]
		var si: int = src_skel.find_bone(src_name)
		var di: int = dst_skel.find_bone(dst_name)
		if si < 0 or di < 0:
			continue
		var rs: Quaternion = (src_rest[si] as Transform3D).basis.get_rotation_quaternion()
		var rt: Quaternion = (dst_rest[di] as Transform3D).basis.get_rotation_quaternion()
		corr[dst_name] = rs.inverse() * rt
		dst_bone_idx[dst_name] = di
	# Pelvis rest offset (global positions).
	var src_pelvis_i: int = src_skel.find_bone("mixamorig_Hips")
	var dst_pelvis_i: int = dst_skel.find_bone("pelvis")
	var pos_off: Vector3 = (dst_rest[dst_pelvis_i] as Transform3D).origin - (src_rest[src_pelvis_i] as Transform3D).origin
	# Target hierarchy order (parents before children) for the local derivation.
	var order: Array = []
	var remaining: Array = []
	for dst_name in dst_bone_idx:
		remaining.append(dst_name)
	while not remaining.is_empty():
		var progressed := false
		for dst_name in remaining.duplicate():
			var di: int = dst_bone_idx[dst_name]
			var parent: int = dst_skel.get_bone_parent(di)
			var parent_name := ""
			if parent >= 0:
				parent_name = dst_skel.get_bone_name(parent)
			# A parent outside the mapped set (the "root" bone, which
			# has no source counterpart) counts as a root: the bone is
			# added at once, and the derivation treats it as root-level.
			if parent_name == "" or not dst_bone_idx.has(parent_name) or parent_name in order:
				order.append(dst_name)
				remaining.erase(dst_name)
				progressed = true
		if not progressed:
			break # should not happen on a tree skeleton
	# Source hierarchy order (parents before children) for the global composition.
	var src_order: Array = []
	var src_remaining: Array = []
	for src_name in BONE_MAP:
		if src_skel.find_bone(src_name) >= 0:
			src_remaining.append(src_name)
	while not src_remaining.is_empty():
		var progressed2 := false
		for src_name in src_remaining.duplicate():
			var si: int = src_skel.find_bone(src_name)
			var parent: int = src_skel.get_bone_parent(si)
			var parent_name := ""
			if parent >= 0:
				parent_name = src_skel.get_bone_name(parent)
			if parent_name == "" or not BONE_MAP.has(parent_name) or parent_name in src_order:
				src_order.append(src_name)
				src_remaining.erase(src_name)
				progressed2 = true
		if not progressed2:
			break
	var out := Animation.new()
	out.length = length
	out.loop_mode = Animation.LOOP_LINEAR
	# One rotation track per mapped bone (+ pelvis position track).
	var track_idx := {}
	for dst_name in dst_bone_idx:
		var tr: int = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, "Armature/Skeleton3D:" + dst_name)
		track_idx[dst_name] = tr
	var pos_track: int = out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_track, "Armature/Skeleton3D:pelvis")
	var n_samples: int = int(ceil(length * SAMPLE_HZ)) + 1
	for s in range(n_samples):
		var t: float = minf(float(s) / SAMPLE_HZ, length)
		# Source LOCAL transforms at t: rotation from the track (or
		# rest when the bone has no track), position from the track
		# (pelvis) or the rest position (limbs are rotation-only).
		var src_local := {}
		for src_name in src_order:
			var si: int = src_skel.find_bone(src_name)
			# LOCAL rest (get_bone_rest), NOT the global rest: the
			# local transform at t is rest-position x track-rotation.
			var rest_t: Transform3D = src_skel.get_bone_rest(si)
			var rot: Quaternion = rest_t.basis.get_rotation_quaternion()
			if src_rot_track.has(src_name):
				rot = _sample_rot_track(src_anim, src_rot_track[src_name], t)
			var pos: Vector3 = rest_t.origin
			if src_pos_track.has(src_name):
				pos = _sample_pos_track(src_anim, src_pos_track[src_name], t)
			src_local[src_name] = Transform3D(Basis(rot), pos)
		# Source GLOBAL rotations at t, composed top-down.
		var src_global := {}
		for src_name in src_order:
			var si: int = src_skel.find_bone(src_name)
			var parent: int = src_skel.get_bone_parent(si)
			var parent_name := ""
			if parent >= 0:
				parent_name = src_skel.get_bone_name(parent)
			if parent_name == "" or not src_global.has(parent_name):
				src_global[src_name] = src_local[src_name]
			else:
				src_global[src_name] = (src_global[parent_name] as Transform3D) * (src_local[src_name] as Transform3D)
		# Target GLOBAL rotations from the source, with the rest correction.
		var gt := {}
		for src_name in BONE_MAP:
			var dst_name: String = BONE_MAP[src_name]
			if not dst_bone_idx.has(dst_name) or not src_global.has(src_name):
				continue
			var gs: Quaternion = (src_global[src_name] as Transform3D).basis.get_rotation_quaternion()
			gt[dst_name] = gs * (corr[dst_name] as Quaternion)
		# Top-down: local = parent_global^-1 * global.
		var parent_gt := {}
		for dst_name in order:
			var di: int = dst_bone_idx[dst_name]
			var parent: int = dst_skel.get_bone_parent(di)
			var parent_name := ""
			if parent >= 0:
				parent_name = dst_skel.get_bone_name(parent)
			var local_q: Quaternion
			if parent_name == "" or not parent_gt.has(parent_name):
				if parent >= 0:
					# Unmapped parent (the UAL "root" bone): its global
					# rotation is its rest global (it is never animated).
					var pr: Quaternion = (dst_rest[parent] as Transform3D).basis.get_rotation_quaternion()
					local_q = pr.inverse() * (gt[dst_name] as Quaternion)
				else:
					local_q = gt[dst_name]
			else:
				local_q = (parent_gt[parent_name] as Quaternion).inverse() * (gt[dst_name] as Quaternion)
			parent_gt[dst_name] = gt[dst_name]
			out.track_insert_key(track_idx[dst_name], t, local_q.normalized())
		var src_pelvis_pos: Vector3 = (src_global["mixamorig_Hips"] as Transform3D).origin
		# The pelvis position track is LOCAL to its parent (the UAL
		# "root" bone, whose rest global carries a -90 deg X rotation
		# from the GLTF Y-up conversion). Writing the desired WORLD
		# position as a local value sinks the body and pitches it
		# face-down (proven by verify v2: pelvis global became
		# (x, z, -y)). Convert through the parent's rest global.
		var pelvis_parent_i: int = dst_skel.get_bone_parent(dst_pelvis_i)
		var pelvis_parent_global: Transform3D = Transform3D.IDENTITY
		if pelvis_parent_i >= 0:
			pelvis_parent_global = dst_rest[pelvis_parent_i] as Transform3D
		out.track_insert_key(pos_track, t, pelvis_parent_global.affine_inverse() * (src_pelvis_pos + pos_off))
	print("[RETARGET] len=%.2f samples=%d bones=%d keys_track0=%d keys_pos=%d" % [length, n_samples, dst_bone_idx.size(), out.track_get_key_count(0), out.track_get_key_count(pos_track)])
	return out

func _init() -> void:
	var src_rig: PackedScene = ResourceLoader.load(SRC_RIG) as PackedScene
	var src_lib: AnimationLibrary = ResourceLoader.load(SRC_LIB) as AnimationLibrary
	var dst_rig: PackedScene = ResourceLoader.load(DST_RIG) as PackedScene
	var dst_lib: AnimationLibrary = ResourceLoader.load(DST_LIB) as AnimationLibrary
	var src_inst: Node = src_rig.instantiate()
	root.add_child(src_inst)
	var dst_inst: Node = dst_rig.instantiate()
	root.add_child(dst_inst)
	var src_skel: Skeleton3D = _find_skeleton(src_inst)
	var src_player: AnimationPlayer = _find_player(src_inst)
	var dst_skel: Skeleton3D = _find_skeleton(dst_inst)
	src_player.add_animation_library("extra", src_lib)
	for clip in ["strafe_left", "strafe_right"]:
		var src_name: String = "extra/" + clip
		if not src_lib.has_animation(clip):
			print("[RETARGET] MISSING source clip %s — skipping" % src_name)
			continue
		var src_anim: Animation = src_lib.get_animation(clip)
		var anim: Animation = _retarget_clip(src_skel, src_anim, dst_skel)
		dst_lib.add_animation(clip, anim)
		print("[RETARGET] added %s to ual_library (%d anims now)" % [clip, dst_lib.get_animation_list().size()])
	var err: Error = ResourceSaver.save(dst_lib, DST_LIB)
	print("[RETARGET] save %s err=%d" % [DST_LIB, err])
	print("[RETARGET] DONE")
	quit()
