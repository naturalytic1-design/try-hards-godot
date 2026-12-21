## FpvUpperLayers — upper-body masked FPV layers over locomotion
## (Worker 7/10, 2026-12-20). One generic layer set for every gun:
## idle-hands low-ready, ADS raise/hold, melee swing. No baked
## per-gun variants — a gun differs only by its grip-socket offset
## (BoneAttachment3D, see ensure_grip_socket), never by layer clips.
##
## MASK CONTRACT: layers own spine-up only (spine/chest/neck/head/
## clavicle/arms/hands/fingers/weapon bones). Pelvis and legs are
## never in the mask, so locomotion — slide legs included — is
## byte-identical with a layer on or off. upper_mask() derives the
## mask from the real skeleton hierarchy (spine subtree), the same
## rule character_animation._upper_body_filters uses for TPS, plus
## a name check so a mis-rigged leg bone under spine still fails.
##
## SPRING CONTRACT: sway/bob/layer weights use an exact critically
## damped spring (zeta = 1, analytic step), NOT exp-lerp. Lerp has
## no velocity state: a target reversal snaps the derivative and
## the gun visibly kinks; the spring carries velocity through the
## reversal and cannot overshoot (zeta=1 is the fastest no-overshoot
## return). Analytic step is frame-rate independent and stable at
## any dt, including hitch frames on a low-end phone.
##
## SLIDE-MELEE TIMING: a knife pressed during slide ENTRY does not
## swing while the legs are still dropping. It queues and fires at
## full slide (slide_progress >= SLIDE_CONTACT_PROGRESS, body low /
## ground contact) or on slide exit, whichever comes first. The
## gate only delays the upper-body swing + hit; it never touches
## slide state, speed or leg pose.
class_name FpvUpperLayers
extends RefCounted

enum Layer { IDLE_LOW_READY, ADS_RAISE, ADS_HOLD, MELEE, PICKUP_REACH }

## Slide progress (0 entry .. 1 end) at which the body is fully low
## and the knife may swing. Slide clip: anticipation f0-1, drop
## f2-5, sustain from f12/18 (0.67 of clip); progress is time-based
## over SLIDE_SECS 0.95 s, so 0.55 ~= 0.52 s in — past the drop,
## in the sustain/contact phase, before exit recovery.
const SLIDE_CONTACT_PROGRESS := 0.55

## Layer pose offsets (gun-root space, generic for all guns).
## Low-ready: muzzle dipped, gun eased down/right — hands idle,
## not aiming. Small on purpose: hip framing/hand contacts were
## measured (viewmodel HIP_POS note); this rides on top.
const LOW_READY_POS := Vector3(0.012, -0.028, 0.006)
const LOW_READY_ROT := Vector3(0.13, 0.045, -0.025) # pitch down, yaw out, slight cant
## Melee swing peak (strike contact): across + down + roll, gun
## pulled slightly in. Windup is the opposite sign at 35% scale.
const MELEE_POS := Vector3(-0.045, -0.035, 0.030)
const MELEE_ROT := Vector3(-0.32, -0.58, 0.34)
const MELEE_WINDUP_SCALE := -0.35
## Pickup reach OneShot (Patrick 2026-12-21): hand/gun dips
## forward-down toward the loot then returns. Upper layer only.
const PICKUP_POS := Vector3(0.01, -0.09, -0.07)
const PICKUP_ROT := Vector3(0.42, 0.05, -0.06)
const PICKUP_SECS := 0.45
## Swing phase boundaries (fraction of melee duration).
const MELEE_WINDUP_END := 0.22
const MELEE_CONTACT_AT := 0.42
const MELEE_CONTACT_HOLD_END := 0.55

## Spring omegas (rad/s). Sway/bob-return match the old exp-lerp
## rates (10/s) so shipped feel amplitude/settle is preserved —
## only the derivative behaviour changes (velocity-carrying).
const SWAY_OMEGA := 10.0
const LOOK_VEL_OMEGA := 12.0
const BOB_RETURN_OMEGA := 10.0
const LOW_READY_OMEGA := 5.0 # slow settle into idle, ~0.8 s

const GRIP_BONE_CANDIDATES: Array[String] = [
	"hand_r_wep", "R_wrist_027", "hand_r", "mixamorig_RightHand",
	"RightHand", "hand.R",
]
const _LEG_TOKENS: Array[String] = [
	"pelvis", "hips", "thigh", "shin", "calf", "foot", "toe",
	"upperleg", "lowerleg", "upleg", "leg",
]
const _UPPER_TOKENS: Array[String] = [
	"spine", "chest", "neck", "head", "clavicle", "shoulder",
	"upperarm", "lowerarm", "forearm", "hand", "wrist", "finger",
	"thumb", "index", "middle", "ring", "pinky", "weapon", "wep",
	"arm", "elbow", "palm",
]

# --- Critically damped spring: ONE implementation, WeaponPoseSystem
# (5809dc4, Patrick-approved). This file's former analytic copy
# (anim-fpv-upper b873d6e) was mathematically identical; sway-spring
# dedup 2026-12-21 delegates here so there is a single spring to tune.
# API/return shape ([new_value, new_velocity]) unchanged for callers.

const _WPS = preload("res://scripts/weapon_pose_system.gd")

static func spring_step(x: float, v: float, target: float, omega: float, dt: float) -> Array:
	var s := _WPS.spring_critical(x, v, target, omega, dt)
	return [s.x, s.y]


static func spring_step_vec3(x: Vector3, v: Vector3, target: Vector3, omega: float, dt: float) -> Array:
	var sx := spring_step(x.x, v.x, target.x, omega, dt)
	var sy := spring_step(x.y, v.y, target.y, omega, dt)
	var sz := spring_step(x.z, v.z, target.z, omega, dt)
	return [Vector3(sx[0], sy[0], sz[0]), Vector3(sx[1], sy[1], sz[1])]


static func spring_step_vec2(x: Vector2, v: Vector2, target: Vector2, omega: float, dt: float) -> Array:
	var sx := spring_step(x.x, v.x, target.x, omega, dt)
	var sy := spring_step(x.y, v.y, target.y, omega, dt)
	return [Vector2(sx[0], sy[0]), Vector2(sx[1], sy[1])]


## Damping ratio of a stiffness/damping pair — the check that keeps
## "critically damped" honest instead of a comment claim.
static func damping_ratio(stiffness: float, damping: float) -> float:
	if stiffness <= 0.0:
		return 0.0
	return damping / (2.0 * sqrt(stiffness))


# --- Upper-body mask ---

static func is_upper_bone(bone_name: String) -> bool:
	var n := bone_name.to_lower()
	for t in _LEG_TOKENS:
		if t in n:
			return false
	for t in _UPPER_TOKENS:
		if t in n:
			return true
	return false


## Mask = spine-subtree bones that also pass the name check.
## Returns bone names. Legs/pelvis can never appear: they are not
## spine descendants on a sane rig, and the name check rejects
## them even on an insane one.
static func upper_mask(skeleton: Skeleton3D) -> PackedStringArray:
	var out := PackedStringArray()
	if skeleton == null:
		return out
	var spine := -1
	for i in range(skeleton.get_bone_count()):
		var n := skeleton.get_bone_name(i).to_lower()
		if n == "spine_01" or n == "spine" or n.ends_with("spine1") or n == "chest_01":
			spine = i
			break
	for i in range(skeleton.get_bone_count()):
		var bone_name := skeleton.get_bone_name(i)
		if not is_upper_bone(bone_name):
			continue
		if spine >= 0:
			var p := i
			var under := false
			while p != -1:
				if p == spine:
					under = true
					break
				p = skeleton.get_bone_parent(p)
			if not under:
				continue
		out.append(bone_name)
	return out


## AnimationTree filter paths for the mask (root_path = path from
## the AnimationPlayer owner to the skeleton, as in
## character_animation._upper_body_filters).
static func upper_filter_paths(skeleton: Skeleton3D, root_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	for bone_name in upper_mask(skeleton):
		out.append(root_path + ":" + bone_name)
	return out


# --- Grip socket (BoneAttachment3D) ---

## Reuse an existing grip attachment if the rig already has one
## (BS rig: RightHandWeaponAttachment on hand_r_wep — never build
## a second socket fighting it); otherwise create FpvGripSocket on
## the first candidate bone present. Returns null only if the
## skeleton has no hand bone at all. Generic: same socket for
## every gun; per-gun difference is the offset node under it.
static func ensure_grip_socket(skeleton: Skeleton3D) -> BoneAttachment3D:
	if skeleton == null:
		return null
	for child in skeleton.get_children():
		var ba := child as BoneAttachment3D
		if ba != null and ba.bone_name in GRIP_BONE_CANDIDATES:
			return ba
	for bone_name in GRIP_BONE_CANDIDATES:
		if skeleton.find_bone(bone_name) >= 0:
			var existing := skeleton.get_node_or_null("FpvGripSocket") as BoneAttachment3D
			if existing != null:
				existing.bone_name = bone_name
				return existing
			var socket := BoneAttachment3D.new()
			socket.name = "FpvGripSocket"
			socket.bone_name = bone_name
			skeleton.add_child(socket)
			var marker := Marker3D.new()
			marker.name = "GripSocketMarker"
			socket.add_child(marker)
			return socket
	return null


# --- Slide-melee gate ---

## True when a knife may swing NOW. Not sliding: always. Sliding:
## only at full slide/contact (progress >= SLIDE_CONTACT_PROGRESS).
## Slide exit is handled by the caller observing sliding flip
## false while a swing is queued (gate opens then too).
static func melee_gate_open(sliding: bool, slide_progress: float) -> bool:
	if not sliding:
		return true
	return slide_progress >= SLIDE_CONTACT_PROGRESS


# --- Layer weights / poses ---

## Weights for the three layers from live state. Pure function so
## tests drive it without a scene. ads_blend is the viewmodel's
## ADS spring output (0 hip .. 1 ADS, may overshoot slightly).
## Priority: melee > ADS > low-ready. Low-ready only when idle
## (near-still, hip, no other action) — locomotion keeps the
## ready hip pose, idle hands settle low.
static func layer_weights(ads_blend: float, melee_active: bool, speed: float,
		sliding: bool, sprinting: bool, busy: bool) -> Dictionary:
	var ads_w := clampf(ads_blend, 0.0, 1.0)
	var melee_w := 1.0 if melee_active else 0.0
	var idle_w := 0.0
	if not melee_active and not sliding and not sprinting and not busy and speed < 0.5:
		idle_w = 1.0 - ads_w
	return {
		"idle_low_ready": idle_w,
		"ads_raise": ads_w * (1.0 - melee_w),
		"ads_hold": 1.0 if ads_w > 0.95 and not melee_active else 0.0,
		"melee": melee_w,
	}


## Melee swing curve: windup (back/right) -> strike (fast across)
## -> contact hold -> recover. Returns -0.35..1 scale for
## MELEE_POS/MELEE_ROT. Not a sine: the strike is the fastest
## segment and contact is held, so the hit reads at contact.
static func melee_curve(t01: float) -> float:
	var t := clampf(t01, 0.0, 1.0)
	if t < MELEE_WINDUP_END:
		var k := t / MELEE_WINDUP_END
		return MELEE_WINDUP_SCALE * (k * k * (3.0 - 2.0 * k))
	if t < MELEE_CONTACT_AT:
		var k := (t - MELEE_WINDUP_END) / (MELEE_CONTACT_AT - MELEE_WINDUP_END)
		# Ease-in strike: slow leave windup, fastest at contact.
		return lerpf(MELEE_WINDUP_SCALE, 1.0, k * k)
	if t < MELEE_CONTACT_HOLD_END:
		return 1.0
	var k := (t - MELEE_CONTACT_HOLD_END) / (1.0 - MELEE_CONTACT_HOLD_END)
	var e := 1.0 - pow(1.0 - k, 3.0) # ease-out recover
	return 1.0 - e


## Combined upper-layer pose offset for this frame. low_ready_w is
## the spring-smoothed idle weight (caller owns the spring state);
## melee_t01 < 0 means no swing. ADS raise/hold add no offset of
## their own — the viewmodel's ADS spring moves hip->ADS pose;
## this layer's ADS job is sway/bob suppression (sway_bob_scale).
static func pickup_curve(t01: float) -> float:
	return _WPS.oneshot_envelope(t01, 0.35, 0.55)

static func pose_offset(low_ready_w: float, melee_t01: float, ads_blend: float = 0.0, suppress_low: bool = false, pickup_t01: float = -1.0) -> Dictionary:
	# Layer priority is visual, not just target weights: a decaying
	# low-ready spring must not dip the gun during ADS hold or
	# dilute the melee strike (measured 0.65 residual at contact).
	var low := clampf(low_ready_w, 0.0, 1.0) * (1.0 - clampf(ads_blend, 0.0, 1.0))
	if melee_t01 >= 0.0 or suppress_low:
		low = 0.0
	var pos := LOW_READY_POS * low
	var rot := LOW_READY_ROT * low
	if melee_t01 >= 0.0:
		var s := melee_curve(melee_t01)
		pos += MELEE_POS * s
		rot += MELEE_ROT * s
	elif pickup_t01 >= 0.0:
		var s := pickup_curve(pickup_t01)
		pos += PICKUP_POS * s
		rot += PICKUP_ROT * s
	return {"pos": pos, "rot": rot}


## Sway/bob suppression by layer: full at hip locomotion, quarter
## in ADS raise, near-dead in ADS hold (breath handled by caller),
## zero during melee contact so the swing is the only motion.
static func sway_bob_scale(ads_blend: float, melee_active: bool, hold_breath: bool) -> float:
	if melee_active:
		return 0.0
	var ads_w := clampf(ads_blend, 0.0, 1.0)
	var scale := lerpf(1.0, 0.25, ads_w)
	if ads_w > 0.95:
		scale = 0.15
	if hold_breath and ads_w > 0.0:
		scale *= 0.15
	return scale
