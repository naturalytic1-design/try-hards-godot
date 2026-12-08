## NOTE (BUILD 11, UAL rig adoption): bone names remapped to the 65-joint
## UAL skeleton (thigh/calf/upperarm/...). The DERIVATION ANGLES in this file
## were measured on the Cinevva rig (axis probe, 2026-12-06) and are NOT yet
## re-verified on UAL — re-probe the arm/leg axes on UAL (out/b11_ual_spine_axes.gd
## verified only spine_02: X sideways, Y up, Z forward) before using any
## derive_* function on UAL clips. Nothing in the game loads this file yet;
## it is the Stage 3 tool for the Jump grip-slerp and the prone hold.
## ClipDerivation — BUILD 11 Stream B. Hand-built derived clips from OUR OWN
## Mixamo/Cinevva library clips (never other games' motion): the source
## Animation is DUPLICATED, edited, and registered in a runtime "derived"
## library by CharacterAnimation (the "trimmed" death pattern). Sources
## are never modified on disk or in their library.
##
## Two edit primitives, both PREMULTIPLY (parent-space) rotation offsets:
## the offset quaternion Q is expressed in the bone's PARENT frame, so
## "+X" is always a world-aligned forward pitch (the axis probe proved
## local axes are mirrored/diagonal on this rig — postmultiply offsets
## swing limbs sideways). See out/b11-stream-b/axis-probe.log.
##   - constant offsets (posture: sprint lean, crouch flex, prone pitch)
##   - windowed offsets with smoothstep ramps (jump: grip + knees-up
##     only while airborne, so takeoff/landing keep authored motion)
## Plus a grip-pose slerp: arm tracks ease toward the ADS grip pose
## (weapon/ads_idle — Stream C's slide-fix source) while airborne, so
## the jumper holds the rifle instead of flailing.
class_name ClipDerivation
extends RefCounted

## Track lookup: the glTF import pads every clip with every joint, so
## the track for a bone is found by path suffix, not index.
static func rotation_track(anim: Animation, bone: String) -> int:
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		if str(anim.track_get_path(t)).ends_with(":" + bone):
			return t
	return -1

static func position_track(anim: Animation, bone: String) -> int:
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if str(anim.track_get_path(t)).ends_with(":" + bone):
			return t
	return -1

## Smoothstep ramp 0->1 over [a, b] (b > a); 1.0 past b.
static func _ramp_up(t: float, a: float, b: float) -> float:
	if t <= a:
		return 0.0
	if t >= b:
		return 1.0
	var u: float = (t - a) / (b - a)
	return u * u * (3.0 - 2.0 * u)

## Window weight: 0 outside [t0, t1], ramps up over the first 20% and
## down over the last 20% (smoothstep), 1.0 in the middle.
static func window_weight(t: float, t0: float, t1: float) -> float:
	var span: float = t1 - t0
	if span <= 0.0:
		return 0.0
	return _ramp_up(t, t0, t0 + 0.2 * span) * (1.0 - _ramp_up(t, t1 - 0.2 * span, t1))

## Premultiply every key of the bone's rotation track by a constant
## parent-space rotation about `axis` by `degrees`.
static func premultiply_rotation_const(anim: Animation, bones: Array, axis: Vector3, degrees: float) -> void:
	var q := Quaternion(axis.normalized(), deg_to_rad(degrees))
	for bone in bones:
		var track := rotation_track(anim, String(bone))
		if track < 0:
			continue
		for k in range(anim.track_get_key_count(track)):
			var old: Quaternion = anim.track_get_key_value(track, k)
			anim.track_set_key_value(track, k, q * old)

## Premultiply keys inside [t0, t1] by a windowed parent-space rotation:
## full `degrees` mid-window, eased to 0 at the edges (see
## window_weight). Keys outside the window are untouched.
static func premultiply_rotation_window(anim: Animation, bones: Array, axis: Vector3, degrees: float, t0: float, t1: float) -> void:
	for bone in bones:
		var track := rotation_track(anim, String(bone))
		if track < 0:
			continue
		for k in range(anim.track_get_key_count(track)):
			var kt: float = anim.track_get_key_time(track, k)
			var w: float = window_weight(kt, t0, t1)
			if w <= 0.001:
				continue
			var q := Quaternion(axis.normalized(), deg_to_rad(degrees * w))
			var old: Quaternion = anim.track_get_key_value(track, k)
			anim.track_set_key_value(track, k, q * old)

## Shift every key of the bone's position track by `dy` on Y.
static func offset_position_y(anim: Animation, bone: String, dy: float) -> void:
	var track := position_track(anim, bone)
	if track < 0:
		return
	for k in range(anim.track_get_key_count(track)):
		var old: Vector3 = anim.track_get_key_value(track, k)
		anim.track_set_key_value(track, k, old + Vector3(0.0, dy, 0.0))

## Slerp arm-track keys inside [t0, t1] toward the grip pose's quats
## (first key of each bone's track in `grip`), weighted by the window.
## The grip pose is static, so the arms hold the rifle steady mid-window.
static func slerp_to_grip_window(anim: Animation, grip: Animation, bones: Array, t0: float, t1: float) -> void:
	var grip_quats := {}
	for bone in bones:
		var gt := rotation_track(grip, String(bone))
		if gt >= 0 and grip.track_get_key_count(gt) > 0:
			grip_quats[String(bone)] = grip.track_get_key_value(gt, 0)
	for bone in grip_quats:
		var track := rotation_track(anim, String(bone))
		if track < 0:
			continue
		var target: Quaternion = grip_quats[bone]
		for k in range(anim.track_get_key_count(track)):
			var kt: float = anim.track_get_key_time(track, k)
			var w: float = window_weight(kt, t0, t1)
			if w <= 0.001:
				continue
			var old: Quaternion = anim.track_get_key_value(track, k)
			anim.track_set_key_value(track, k, old.slerp(target, w))

## Sample one pose out of a clip: every track's value at `sample_t`
## (linear/slerp between bracketing keys). Used to freeze a base pose
## (Idle) that the prone hold is built from.
static func _sample_value(anim: Animation, track: int, sample_t: float) -> Variant:
	var count: int = anim.track_get_key_count(track)
	if count == 0:
		return null
	if count == 1 or sample_t <= anim.track_get_key_time(track, 0):
		return anim.track_get_key_value(track, 0)
	var last: int = count - 1
	if sample_t >= anim.track_get_key_time(track, last):
		return anim.track_get_key_value(track, last)
	for k in range(count - 1):
		var t0: float = anim.track_get_key_time(track, k)
		var t1: float = anim.track_get_key_time(track, k + 1)
		if sample_t >= t0 and sample_t <= t1:
			var u: float = (sample_t - t0) / maxf(t1 - t0, 0.0001)
			var v0: Variant = anim.track_get_key_value(track, k)
			var v1: Variant = anim.track_get_key_value(track, k + 1)
			if v0 is Quaternion and v1 is Quaternion:
				return (v0 as Quaternion).slerp(v1 as Quaternion, u)
			if v0 is Vector3 and v1 is Vector3:
				return (v0 as Vector3).lerp(v1 as Vector3, u)
			return v0
	return anim.track_get_key_value(track, last)

## A looping hold of the pose at `sample_t`: keys at 0 and `length`
## (identical), plus a mid-loop key on the breathing bones (+`breathe_deg`
## spine pitch at mid-loop, back to 0 at the end — a loop-safe breath).
static func sample_pose_hold(base: Animation, sample_t: float, length: float, breathe_bones: Array, breathe_deg: float) -> Animation:
	var out := Animation.new()
	out.length = length
	out.loop_mode = Animation.LOOP_LINEAR
	for t in range(base.get_track_count()):
		var type: int = base.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_SCALE_3D:
			continue
		var value: Variant = _sample_value(base, t, sample_t)
		if value == null:
			continue
		var nt: int = out.add_track(type)
		out.track_set_path(nt, base.track_get_path(t))
		out.track_insert_key(nt, 0.0, value)
		out.track_insert_key(nt, length, value)
	# Breathing lives on its own mid-loop key (spine pitch only).
	for bone in breathe_bones:
		var track := rotation_track(out, String(bone))
		if track < 0:
			continue
		var v0: Quaternion = out.track_get_key_value(track, 0)
		var q := Quaternion(Vector3(1, 0, 0), deg_to_rad(breathe_deg))
		out.track_insert_key(track, length * 0.5, q * v0)
	return out

# --- The four derived clips (Stream B fixes) ---

## JUMP FIXED: extra/jump with the arms brought to the ADS grip
## (rifle held at the chest) and the knees tucked while airborne.
## Airborne window [0.55, 1.35] (hips leave the ground ~0.6, land ~1.3);
## takeoff/landing keep the authored motion.
static func derive_jump_fixed(src: Animation, grip: Animation) -> Animation:
	var fixed: Animation = src.duplicate() as Animation
	var arms := ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]
	if grip != null:
		slerp_to_grip_window(fixed, grip, arms, 0.55, 1.35)
	# Knees up: thighs swing forward, shins fold back (heels up).
	premultiply_rotation_window(fixed, ["thigh_l", "thigh_r"], Vector3(1, 0, 0), 30.0, 0.55, 1.35)
	premultiply_rotation_window(fixed, ["calf_l", "calf_r"], Vector3(1, 0, 0), -40.0, 0.55, 1.35)
	return fixed

## SPRINT FIXED: extra/sprint with an extra 8 deg of spine pitch, so the
## top of the blend space reads as a distinct sprint lean at PvP
## distance instead of a faster run (RUN at 4.8 and SPRINT at 5.5 play
## the same clip at rates 0.99 vs 1.14 — the lean is the difference).
static func derive_sprint_fixed(src: Animation) -> Animation:
	var fixed: Animation = src.duplicate() as Animation
	premultiply_rotation_const(fixed, ["spine_01", "spine_02", "spine_03"], Vector3(1, 0, 0), 8.0)
	return fixed

## CROUCH WALK FIXED: the authored "Walking" gait (real alternating
## steps, feet lift) re-postured into a crouch — hips lowered, spine
## pitched, thighs flexed, shins folded to keep the feet flat. The
## Cinevva "Crouch Forward" is a kneel (rear knee on the ground, stills
## prove it) and full16 "crouch_walk" is a hunched upright walk (hips
## 0.76-0.82, legs straight) — neither is a crouch gait.
static func derive_crouch_walk_fixed(src: Animation) -> Animation:
	var fixed: Animation = src.duplicate() as Animation
	offset_position_y(fixed, "pelvis", -0.20)
	premultiply_rotation_const(fixed, ["spine_01", "spine_02", "spine_03"], Vector3(1, 0, 0), 12.0)
	premultiply_rotation_const(fixed, ["thigh_l", "thigh_r"], Vector3(1, 0, 0), 45.0)
	premultiply_rotation_const(fixed, ["calf_l", "calf_r"], Vector3(1, 0, 0), -45.0)
	return fixed

## PRONE HOLD: a flat face-down prone firing pose, hand-built from the
## Idle pose (no prone clip exists in our library: stand_to_prone ends
## in a twisted side-fall, dive ends below the floor). Hips pitch 80 deg
## forward and drop to 0.26 m, head lifts to look forward, arms reach
## forward to the rifle, legs extend back with a slight knee bend.
## 1.0 s loop with a 1.5 deg spine breath.
static func derive_prone_hold(idle: Animation) -> Animation:
	var hold: Animation = sample_pose_hold(idle, 0.5, 1.0, ["spine_02"], 1.5)
	premultiply_rotation_const(hold, ["pelvis"], Vector3(1, 0, 0), 80.0)
	offset_position_y(hold, "pelvis", -0.71)
	premultiply_rotation_const(hold, ["neck_01", "Head"], Vector3(1, 0, 0), -25.0)
	premultiply_rotation_const(hold, ["clavicle_l", "upperarm_l", "clavicle_r", "upperarm_r"], Vector3(1, 0, 0), 75.0)
	premultiply_rotation_const(hold, ["lowerarm_l", "lowerarm_r"], Vector3(1, 0, 0), 10.0)
	premultiply_rotation_const(hold, ["thigh_l", "thigh_r"], Vector3(1, 0, 0), -5.0)
	premultiply_rotation_const(hold, ["calf_l", "calf_r"], Vector3(1, 0, 0), -20.0)
	return hold
