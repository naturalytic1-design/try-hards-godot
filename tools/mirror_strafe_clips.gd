extends SceneTree
## Mirror the Basic Shooter strafe pairs so L/R share one gait
## (Patrick 2026-12-19). Measured asymmetry (locomotion coverage
## probe, stance-foot contact speed): bs_strafe_left 1.25 m/s /
## 1.00 s vs bs_strafe_right 0.66 m/s / 1.47 s; fast pair
## bs_strafe_run_left 2.38 / 0.57 s vs bs_strafe_run_right
## 2.75 / 0.70 s. The pack's L/R clips are not mirrored pairs.
##
## Fix: bake the weaker side from the stronger side mirrored across
## the sagittal plane (rig-space X reflection, UAL faces +Z, left
## is +X) — but ONLY pelvis + legs. A whole-body mirror would swap
## the arms and put the gun in the left hand (prop rides
## hand_r_wep, left hand IKs to the foregrip), so the upper body
## (spine_01 up: torso, head, arms, fingers) keeps the ORIGINAL
## target clip's pose, retimed to the new length; spine_01's local
## rotation is re-derived so its global pose is unchanged under the
## mirrored pelvis.
##
## Walk pair: source bs_strafe_left (1.25) -> bs_strafe_right.
## Fast pair: source bs_strafe_run_right (2.75, longer step) ->
## bs_strafe_run_left.
##
## Run: godot --headless --path . -s tools/mirror_strafe_clips.gd
## Rewrites assets/characters/basic_shooter_library_ual.res in
## place (the two target clips only). Idempotent-ish: re-running
## mirrors from the current source clips, which are untouched.

const LIB_PATH := "res://assets/characters/basic_shooter_library_ual.res"
const SAMPLE_HZ := 30.0
const PAIRS := [
	["bs_strafe_left", "bs_strafe_right"],
	["bs_strafe_run_right", "bs_strafe_run_left"],
]
const LEG_BONES := ["thigh", "calf", "foot", "ball"]

var skel: Skeleton3D
var rest_local := {} # bone name -> Transform3D
var parent_name := {} # bone name -> parent bone name ("" if none)
var bone_order: Array = [] # parents before children

func _init() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var rig: Node = rig_scene.instantiate()
	root.add_child(rig)
	var stack: Array = [rig]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		for c in n.get_children():
			stack.append(c)
	for i in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(i)
		rest_local[bn] = skel.get_bone_rest(i)
		var p: int = skel.get_bone_parent(i)
		parent_name[bn] = skel.get_bone_name(p) if p >= 0 else ""
		bone_order.append(bn) # UAL order is already parents-first
	var lib: AnimationLibrary = load(LIB_PATH)
	for pair in PAIRS:
		var src: Animation = lib.get_animation(pair[0])
		var dst_old: Animation = lib.get_animation(pair[1])
		var baked: Animation = _mirror_clip(src, dst_old)
		lib.remove_animation(pair[1])
		lib.add_animation(pair[1], baked)
		print("[MIRROR] ", pair[1], " <- mirrored ", pair[0],
			" len ", dst_old.length, " -> ", baked.length)
	var err: int = ResourceSaver.save(lib, LIB_PATH)
	print("[MIRROR] save err=", err)
	quit(0 if err == OK else 1)

func _track_maps(anim: Animation) -> Array:
	var rot := {}
	var pos := {}
	for t in range(anim.get_track_count()):
		var path: String = str(anim.track_get_path(t))
		if not path.contains(":"):
			continue
		var bone: String = path.get_slice(":", 1)
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot[bone] = t
		elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pos[bone] = t
	return [rot, pos]

func _sample_rot(anim: Animation, track: int, t: float) -> Quaternion:
	var n: int = anim.track_get_key_count(track)
	if n == 0:
		return Quaternion.IDENTITY
	if n == 1 or t <= anim.track_get_key_time(track, 0):
		return anim.track_get_key_value(track, 0)
	if t >= anim.track_get_key_time(track, n - 1):
		return anim.track_get_key_value(track, n - 1)
	for i in range(n - 1):
		var t0: float = anim.track_get_key_time(track, i)
		var t1: float = anim.track_get_key_time(track, i + 1)
		if t >= t0 and t <= t1:
			var f: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			var q0: Quaternion = anim.track_get_key_value(track, i)
			var q1: Quaternion = anim.track_get_key_value(track, i + 1)
			if q0.dot(q1) < 0.0:
				q1 = -q1
			return q0.slerp(q1, f)
	return anim.track_get_key_value(track, n - 1)

func _sample_pos(anim: Animation, track: int, t: float) -> Vector3:
	var n: int = anim.track_get_key_count(track)
	if n == 0:
		return Vector3.ZERO
	if n == 1 or t <= anim.track_get_key_time(track, 0):
		return anim.track_get_key_value(track, 0)
	if t >= anim.track_get_key_time(track, n - 1):
		return anim.track_get_key_value(track, n - 1)
	for i in range(n - 1):
		var t0: float = anim.track_get_key_time(track, i)
		var t1: float = anim.track_get_key_time(track, i + 1)
		if t >= t0 and t <= t1:
			var f: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			return (anim.track_get_key_value(track, i) as Vector3).lerp(
				anim.track_get_key_value(track, i + 1), f)
	return anim.track_get_key_value(track, n - 1)

## Local transform of every bone at time t (rest pos x track rot;
## pelvis position from its track) — same convention as
## tools/retarget_basic_shooter_ual.gd.
func _locals_at(anim: Animation, maps: Array, t: float) -> Dictionary:
	var rot: Dictionary = maps[0]
	var pos: Dictionary = maps[1]
	var out := {}
	for bn in bone_order:
		var rest_t: Transform3D = rest_local[bn]
		var q: Quaternion = rest_t.basis.get_rotation_quaternion()
		if rot.has(bn):
			q = _sample_rot(anim, rot[bn], t)
		var p: Vector3 = rest_t.origin
		if pos.has(bn):
			p = _sample_pos(anim, pos[bn], t)
		out[bn] = Transform3D(Basis(q), p)
	return out

func _globals(locals: Dictionary) -> Dictionary:
	var out := {}
	for bn in bone_order:
		var pn: String = parent_name[bn]
		if pn == "" or not out.has(pn):
			out[bn] = locals[bn]
		else:
			out[bn] = (out[pn] as Transform3D) * (locals[bn] as Transform3D)
	return out

## Reflect a global transform across the YZ plane (x -> -x):
## origin.x negated, basis conjugated by diag(-1,1,1).
func _reflect(g: Transform3D) -> Transform3D:
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return Transform3D(m * g.basis * m, Vector3(-g.origin.x, g.origin.y, g.origin.z))

func _mirror_clip(src: Animation, dst_old: Animation) -> Animation:
	var src_maps := _track_maps(src)
	var dst_maps := _track_maps(dst_old)
	var out := Animation.new()
	out.length = src.length
	out.loop_mode = Animation.LOOP_LINEAR
	# Same track layout as the clip being replaced.
	var out_rot := {}
	for bn in (dst_maps[0] as Dictionary):
		var tr: int = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, "Armature/Skeleton3D:" + bn)
		out_rot[bn] = tr
	var out_pos := -1
	if (dst_maps[1] as Dictionary).has("pelvis"):
		out_pos = out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(out_pos, "Armature/Skeleton3D:pelvis")
	var n_samples: int = int(ceil(src.length * SAMPLE_HZ)) + 1
	for s in range(n_samples):
		var t: float = minf(float(s) / SAMPLE_HZ, src.length)
		var t_dst: float = t / src.length * dst_old.length
		var src_glob := _globals(_locals_at(src, src_maps, t))
		var dst_locals := _locals_at(dst_old, dst_maps, t_dst)
		var dst_glob := _globals(dst_locals)
		# Desired globals: pelvis + swapped legs reflected from the
		# source; spine_01 keeps the original target global (aim
		# preserved); everything else keeps target locals.
		var desired := {}
		desired["pelvis"] = _reflect(src_glob["pelvis"])
		for leg in LEG_BONES:
			desired[leg + "_l"] = _reflect(src_glob[leg + "_r"])
			desired[leg + "_r"] = _reflect(src_glob[leg + "_l"])
		desired["spine_01"] = dst_glob["spine_01"]
		# Derive locals top-down.
		var new_glob := {}
		for bn in bone_order:
			var pn: String = parent_name[bn]
			var parent_glob: Transform3D = new_glob.get(pn, Transform3D.IDENTITY)
			var local_t: Transform3D
			if desired.has(bn):
				local_t = parent_glob.affine_inverse() * (desired[bn] as Transform3D)
				new_glob[bn] = desired[bn]
			else:
				local_t = dst_locals[bn]
				new_glob[bn] = parent_glob * local_t
			if out_rot.has(bn):
				out.track_insert_key(out_rot[bn], t,
					local_t.basis.get_rotation_quaternion().normalized())
			if bn == "pelvis" and out_pos >= 0:
				out.track_insert_key(out_pos, t, local_t.origin)
	return out
