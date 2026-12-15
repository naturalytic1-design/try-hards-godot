## Retarget Cinevva Animation Library (CC0, see CREDITS.md) clips from
## assets/characters/character-cinevva-wz-adjusted.glb (44 clips,
## mixamorig_* rig, metres) onto the UAL 65-bone rig. Same correction
## math as tools/retarget_basic_shooter_ual.gd / retarget_kevin_ual.gd,
## except the source is already in metres (no centimetre scale) and is
## loaded as the imported PackedScene (import converts mixamorig:Hips
## to mixamorig_Hips). Twist/weapon/headfront/toe-end/finger-4 bones
## have no UAL counterpart and are skipped. Output:
## assets/characters/cinevva_library_ual.res (binary, fast startup).
## Usage: godot --headless --path . -s tools/retarget_cinevva_ual.gd
##
## Clip mapping (dst <- source in the Cinevva GLB):
##   sprint_enter <- "Sprint Enter"      crouch_enter <- "Crouch Enter"
##   crouch_exit  <- "Crouch Exit"       crouch_fwd   <- "Crouch Forward"
##   crouch_back  <- "Crouch Backward"   crouch_left  <- "Crouch Left"
##   crouch_right <- "Crouch Right"      crouch_fwd_left  <- "Crouch Forward Left"
##   crouch_fwd_right <- "Crouch Forward Right"
##   crouch_back_left <- "Crouch Backward Left"
##   crouch_back_right <- "Crouch Backward Right"
##   jump_start <- "Jump Start"          jump_land <- "Jump Land"
##   walk_to_sprint: MISSING from this GLB (no such clip among the 44;
##   a clip of that name exists in character-transitions.glb /
##   extra_library.tres, which is out of scope here) - skipped, never
##   faked. The CLIPS entry stays so the miss prints on every run.
##
## All source clips are in-place (hips net horizontal travel ~0 for the
## crouch gaits; docs/clip-speeds.md). Native ground speeds are the
## foot-strike measurements in docs/clip-speeds.md (step x cadence):
## crouch_fwd 0.50, crouch_back 0.57, crouch_left 0.27,
## crouch_right 0.21, crouch_fwd_left 0.48, crouch_fwd_right 0.49,
## crouch_back_left 0.50, crouch_back_right 0.54 m/s (all 2.0 s,
## cadence 1.0 steps/s); sprint_enter 1.37 m/s transitional (0.83 s).
## Crouch gaits loop (LOOP_LINEAR) with the XZ pelvis trend stripped
## (net trend is already ~0; stripping only guarantees loop closure).
## Transitions/jump are LOOP_NONE with pelvis travel kept: it is the
## pose change itself (crouch_enter pelvis z -0.04 -> -0.24, y
## 0.98 -> 0.54 in source space).
extends SceneTree

const SRC_RIG := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const DST_RIG := "res://assets/characters/character-ual-standard.glb"
const DST_LIB := "res://assets/characters/cinevva_library_ual.res"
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

func _retarget_clip(src_skel: Skeleton3D, src_anim: Animation, dst_skel: Skeleton3D, loop_mode: int = Animation.LOOP_NONE, strip_axes: Vector3 = Vector3.ZERO) -> Animation:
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
	# Cinevva source is already in metres (hips rest y ~1.02).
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
	out.loop_mode = loop_mode
	# One rotation track per mapped bone (+ pelvis position track).
	var track_idx := {}
	var src_name_of := {}
	for src_name in BONE_MAP:
		src_name_of[BONE_MAP[src_name]] = src_name
	for dst_name in dst_bone_idx:
		if not src_rot_track.has(src_name_of.get(dst_name, "")):
			continue # no source track: omit, base pose keeps the bone
		var tr: int = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, "Armature/Skeleton3D:" + dst_name)
		track_idx[dst_name] = tr
	var pos_track := -1
	if src_pos_track.has("mixamorig_Hips"):
		pos_track = out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(pos_track, "Armature/Skeleton3D:pelvis")
	var pelvis_world: Array = []
	var pelvis_times: Array = []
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
		if gt.has("spine_02") and dst_bone_idx.has("spine_03"):
			var s03_rest_local: Quaternion = dst_skel.get_bone_rest(dst_bone_idx["spine_03"]).basis.get_rotation_quaternion()
			gt["spine_03"] = (gt["spine_02"] as Quaternion) * s03_rest_local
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
			if track_idx.has(dst_name):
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
		if pos_track >= 0:
			pelvis_world.append(src_pelvis_pos + pos_off)
			pelvis_times.append(t)
	if pos_track >= 0 and pelvis_world.size() > 1:
		var p0: Vector3 = pelvis_world[0]
		var p1: Vector3 = pelvis_world[pelvis_world.size() - 1]
		var trend: Vector3 = (p1 - p0) * strip_axes
		var pelvis_parent_i2: int = dst_skel.get_bone_parent(dst_pelvis_i)
		var parent_global2: Transform3D = Transform3D.IDENTITY
		if pelvis_parent_i2 >= 0:
			parent_global2 = dst_rest[pelvis_parent_i2] as Transform3D
		for i in range(pelvis_world.size()):
			var frac: float = float(pelvis_times[i]) / maxf(length, 0.001)
			var wp: Vector3 = pelvis_world[i] - trend * frac
			out.track_insert_key(pos_track, float(pelvis_times[i]), parent_global2.affine_inverse() * wp)
		print("[RETARGET] pelvis world start=%s end=%s trend_stripped=%s" % [str(p0), str(p1), str(trend)])
	print("[RETARGET] len=%.2f samples=%d bones=%d tracks=%d" % [length, n_samples, dst_bone_idx.size(), out.get_track_count()])
	return out

## [dst_name, source_clip, loop, strip_axes]
const CLIPS := [
	["sprint_enter", "Sprint Enter", false, Vector3.ZERO],
	["walk_to_sprint", "walk_to_sprint", false, Vector3.ZERO], # MISSING in Cinevva GLB: prints + skips
	["crouch_enter", "Crouch Enter", false, Vector3.ZERO],
	["crouch_exit", "Crouch Exit", false, Vector3.ZERO],
	["crouch_fwd", "Crouch Forward", true, Vector3(1, 0, 1)],
	["crouch_back", "Crouch Backward", true, Vector3(1, 0, 1)],
	["crouch_left", "Crouch Left", true, Vector3(1, 0, 1)],
	["crouch_right", "Crouch Right", true, Vector3(1, 0, 1)],
	["crouch_fwd_left", "Crouch Forward Left", true, Vector3(1, 0, 1)],
	["crouch_fwd_right", "Crouch Forward Right", true, Vector3(1, 0, 1)],
	["crouch_back_left", "Crouch Backward Left", true, Vector3(1, 0, 1)],
	["crouch_back_right", "Crouch Backward Right", true, Vector3(1, 0, 1)],
	["jump_start", "Jump Start", false, Vector3.ZERO],
	["jump_land", "Jump Land", false, Vector3.ZERO],
]

## FK quality metrics on the TARGET skeleton: pelvis height range,
## hand separation range, hand heights, max per-sample joint step
## (explosion check), finger curl sample. Composes globals from the
## retargeted tracks + rest origins (bone index order is parent-first
## on UAL; verified by parent index < child index for all bones).
func _metrics(dst_skel: Skeleton3D, anim: Animation, clip_name: String) -> void:
	var rot_track := {}
	var pos_track := -1
	for t in range(anim.get_track_count()):
		var bone: String = str(anim.track_get_path(t)).get_slice(":", 1)
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_track[bone] = t
		elif bone == "pelvis":
			pos_track = t
	var rest := _rest_globals(dst_skel)
	var pelvis_y := Vector2(999.0, -999.0)
	var hand_sep := Vector2(999.0, -999.0)
	var hand_l_y := Vector2(999.0, -999.0)
	var hand_r_y := Vector2(999.0, -999.0)
	var max_step_deg := 0.0
	var foot_min_y := 999.0
	var pelvis_first := Vector3.ZERO
	var pelvis_last := Vector3.ZERO
	var prev_q := {}
	var n: int = int(ceil(anim.length * SAMPLE_HZ)) + 1
	for s in range(n):
		var t: float = minf(float(s) / SAMPLE_HZ, anim.length)
		var globals := {}
		for i in range(dst_skel.get_bone_count()):
			var bone_name: String = dst_skel.get_bone_name(i)
			var rest_t: Transform3D = dst_skel.get_bone_rest(i)
			var rot: Quaternion = rest_t.basis.get_rotation_quaternion()
			if rot_track.has(bone_name):
				rot = _sample_rot_track(anim, rot_track[bone_name], t)
				if prev_q.has(bone_name):
					var d: float = rad_to_deg(2.0 * acos(clampf(absf((prev_q[bone_name] as Quaternion).dot(rot)), 0.0, 1.0)))
					max_step_deg = maxf(max_step_deg, d)
				prev_q[bone_name] = rot
			var pos: Vector3 = rest_t.origin
			if bone_name == "pelvis" and pos_track >= 0:
				pos = _sample_pos_track(anim, pos_track, t)
			var local := Transform3D(Basis(rot), pos)
			var parent: int = dst_skel.get_bone_parent(i)
			if parent >= 0 and globals.has(parent):
				globals[i] = (globals[parent] as Transform3D) * local
			else:
				globals[i] = local
		var pelvis: Vector3 = (globals[dst_skel.find_bone("pelvis")] as Transform3D).origin
		if s == 0:
			pelvis_first = pelvis
		pelvis_last = pelvis
		foot_min_y = minf(foot_min_y, minf((globals[dst_skel.find_bone("foot_l")] as Transform3D).origin.y, (globals[dst_skel.find_bone("foot_r")] as Transform3D).origin.y))
		var hl: Vector3 = (globals[dst_skel.find_bone("hand_l")] as Transform3D).origin
		var hr: Vector3 = (globals[dst_skel.find_bone("hand_r")] as Transform3D).origin
		pelvis_y = Vector2(minf(pelvis_y.x, pelvis.y), maxf(pelvis_y.y, pelvis.y))
		var sep: float = hl.distance_to(hr)
		hand_sep = Vector2(minf(hand_sep.x, sep), maxf(hand_sep.y, sep))
		hand_l_y = Vector2(minf(hand_l_y.x, hl.y), maxf(hand_l_y.y, hl.y))
		hand_r_y = Vector2(minf(hand_r_y.x, hr.y), maxf(hand_r_y.y, hr.y))
	var net_xz := Vector2(pelvis_last.x - pelvis_first.x, pelvis_last.z - pelvis_first.z)
	print("[METRICS] %s len=%.3f loop=%d pelvis_y=[%.3f,%.3f] pelvis_start=%s pelvis_end=%s net_xz=%.3fm foot_min_y=%.3f hand_sep=[%.3f,%.3f] handL_y=[%.3f,%.3f] handR_y=[%.3f,%.3f] max_joint_step=%.1fdeg/sample" % [
		clip_name, anim.length, anim.loop_mode, pelvis_y.x, pelvis_y.y, str(pelvis_first), str(pelvis_last), net_xz.length(), foot_min_y, hand_sep.x, hand_sep.y,
		hand_l_y.x, hand_l_y.y, hand_r_y.x, hand_r_y.y, max_step_deg])

func _init() -> void:
	var src_rig: PackedScene = ResourceLoader.load(SRC_RIG) as PackedScene
	if src_rig == null:
		push_error("cinevva glb load failed: " + SRC_RIG)
		quit(1)
		return
	var src_inst: Node = src_rig.instantiate()
	root.add_child(src_inst)
	var src_skel: Skeleton3D = _find_skeleton(src_inst)
	var src_player: AnimationPlayer = _find_player(src_inst)
	print("[RETARGET] source clips=%d bones=%d" % [src_player.get_animation_list().size(), src_skel.get_bone_count()])
	var dst_rig: PackedScene = ResourceLoader.load(DST_RIG) as PackedScene
	var dst_inst: Node = dst_rig.instantiate()
	root.add_child(dst_inst)
	var dst_skel: Skeleton3D = _find_skeleton(dst_inst)
	print("[RETARGET] target bones=%d" % dst_skel.get_bone_count())
	var dst_lib := AnimationLibrary.new()
	var missing: Array = []
	for entry in CLIPS:
		var dst_name: String = entry[0]
		var src_name: String = entry[1]
		if not src_player.has_animation(src_name):
			print("[RETARGET] MISSING source clip %s (for %s) - skipping, not faking" % [src_name, dst_name])
			missing.append(dst_name)
			continue
		var loop_mode: int = Animation.LOOP_LINEAR if entry[2] else Animation.LOOP_NONE
		var anim: Animation = _retarget_clip(src_skel, src_player.get_animation(src_name), dst_skel, loop_mode, entry[3])
		dst_lib.add_animation(dst_name, anim)
		_metrics(dst_skel, anim, dst_name)
	var err: Error = ResourceSaver.save(dst_lib, DST_LIB)
	print("[RETARGET] save %s err=%d clips=%d missing=%s" % [DST_LIB, err, dst_lib.get_animation_list().size(), str(missing)])
	if err != OK:
		quit(1)
		return
	# Verify the saved library from disk: every track path must resolve
	# to a real bone on the UAL skeleton, with keys, at the right loop.
	var check: AnimationLibrary = ResourceLoader.load(DST_LIB, "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	var failures := 0
	for entry in CLIPS:
		var dst_name: String = entry[0]
		if dst_name in missing:
			continue
		if check == null or not check.has_animation(dst_name):
			print("[VERIFY] FAIL %s absent from saved library" % dst_name)
			failures += 1
			continue
		var anim: Animation = check.get_animation(dst_name)
		var want_loop: int = Animation.LOOP_LINEAR if entry[2] else Animation.LOOP_NONE
		var bad := 0
		for t in range(anim.get_track_count()):
			var path: String = str(anim.track_get_path(t))
			var bone: String = path.get_slice(":", 1) if path.contains(":") else ""
			if not path.begins_with("Armature/Skeleton3D:") or dst_skel.find_bone(bone) < 0 or anim.track_get_key_count(t) == 0:
				bad += 1
				print("[VERIFY] FAIL %s track %d path=%s keys=%d" % [dst_name, t, path, anim.track_get_key_count(t)])
		if anim.loop_mode != want_loop or anim.length <= 0.0:
			bad += 1
			print("[VERIFY] FAIL %s loop=%d want=%d len=%.3f" % [dst_name, anim.loop_mode, want_loop, anim.length])
		failures += bad
		print("[VERIFY] %s %s len=%.3f loop=%d tracks=%d" % ["OK" if bad == 0 else "FAIL", dst_name, anim.length, anim.loop_mode, anim.get_track_count()])
	print("[VERIFY] %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	print("[RETARGET] DONE")
	quit(1 if failures > 0 else 0)
