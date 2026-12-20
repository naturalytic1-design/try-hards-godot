## MantleMotionWarp — motion warp scoped to ONE validated mantle
## case only (Patrick 2026-12-20): a 1.10 m ledge approached
## head-on (<= 5 deg off the face normal). Every other height or
## angle returns {} and the caller keeps the default scripted
## climb + UAL ClimbUp_1m clip. Do NOT generalise without a new
## authored clip + contact-sheet validation per case.
##
## Math: Mantle_Fresh was authored in world space against this
## exact ledge (face 0.60 m ahead, top 1.10 m, palms planted
## 0.18 m inset at f7-f13, landing root 1.30 m forward). The
## shipped clip has the authored root trajectory A(s) stripped
## from its pelvis keys, so it is local to the capsule. The warp
## drives the capsule along from + A(s) + correction(s), where
## correction eases 0 -> plant correction before the plant,
## holds it through the plant window (hands exactly on the real
## ledge top, fixed in world), then eases to the landing
## correction so sample(1) == landing point exactly.
class_name MantleMotionWarp
extends RefCounted

const LEDGE_HEIGHT := 1.10
const HEIGHT_TOL := 0.02
const MAX_ANGLE_DEG := 5.0
const MAX_CORRECTION := 0.35 # m; bigger = not the validated case
const CLIP_SECS := 20.0 / 30.0 # Mantle_Fresh library length (f1-f20 @ 30 fps)
const PLANT_S := 6.0 / 20.0 # f7 key time / clip length: palms plant
const RELEASE_S := 12.0 / 20.0 # f13: hips over, hands release after
const PLANT_ANCHOR_FWD := 0.78 # authored palm centre, m forward of start root
const PLANT_ANCHOR_H := 1.14 # authored palm centre height (top + 0.04)
# Authored root trajectory A(s): [s, forward m, height m].
# MUST match AUTHORED in the Blender export (export_mantle.py).
const AUTHORED := [
	[0.0, 0.0, 0.0],
	[3.0 / 20.0, 0.16, 0.0],
	[6.0 / 20.0, 0.32, 0.06],
	[9.0 / 20.0, 0.50, 0.42],
	[12.0 / 20.0, 0.72, 0.82],
	[15.0 / 20.0, 1.02, 1.10],
	[19.0 / 20.0, 1.30, 1.10],
	[1.0, 1.30, 1.10],
]

## Build a warp for the validated case, or {} to fall back.
## plant_target = real palm-centre point on the ledge top.
static func try_build(from: Vector3, to: Vector3, forward: Vector3,
		face_normal: Vector3, ledge_height: float,
		plant_target: Vector3) -> Dictionary:
	if absf(ledge_height - LEDGE_HEIGHT) > HEIGHT_TOL:
		return {}
	var fwd := Vector3(forward.x, 0.0, forward.z)
	if fwd.length_squared() < 0.01:
		return {}
	fwd = fwd.normalized()
	var n := Vector3(face_normal.x, 0.0, face_normal.z)
	if n.length_squared() < 0.01:
		return {}
	n = n.normalized()
	var cos_angle := clampf(fwd.dot(-n), -1.0, 1.0)
	var angle_deg := rad_to_deg(acos(cos_angle))
	if angle_deg > MAX_ANGLE_DEG:
		return {}
	var anchor := from + fwd * PLANT_ANCHOR_FWD + Vector3.UP * PLANT_ANCHOR_H
	var corr_plant := plant_target - anchor
	if corr_plant.length() > MAX_CORRECTION:
		return {}
	var end: Array = AUTHORED[AUTHORED.size() - 1]
	var corr_end := to - (from + fwd * float(end[1]) + Vector3.UP * float(end[2]))
	if corr_end.length() > MAX_CORRECTION + 0.45:
		return {}
	return {
		"from": from, "to": to, "forward": fwd,
		"corr_plant": corr_plant, "corr_end": corr_end,
		"plant_target": plant_target,
		"height": ledge_height, "angle_deg": angle_deg,
	}

static func authored_root(s: float) -> Vector2: # (forward, height)
	var t := clampf(s, 0.0, 1.0)
	for i in range(AUTHORED.size() - 1):
		var a: Array = AUTHORED[i]
		var b: Array = AUTHORED[i + 1]
		if t <= float(b[0]) or i == AUTHORED.size() - 2:
			var span := maxf(float(b[0]) - float(a[0]), 0.0001)
			var u := clampf((t - float(a[0])) / span, 0.0, 1.0)
			return Vector2(lerpf(float(a[1]), float(b[1]), u),
					lerpf(float(a[2]), float(b[2]), u))
	return Vector2(1.30, 1.10)

static func correction(warp: Dictionary, s: float) -> Vector3:
	var t := clampf(s, 0.0, 1.0)
	var cp: Vector3 = warp["corr_plant"]
	var ce: Vector3 = warp["corr_end"]
	if t < PLANT_S:
		return cp * smoothstep(0.0, PLANT_S, t)
	if t <= RELEASE_S:
		return cp
	return cp.lerp(ce, smoothstep(RELEASE_S, 1.0, t))

## Capsule root position at normalised climb time s.
static func sample(warp: Dictionary, s: float) -> Vector3:
	var a := authored_root(s)
	var fwd: Vector3 = warp["forward"]
	return (warp["from"] as Vector3) + fwd * a.x + Vector3.UP * a.y \
			+ correction(warp, s)

## World palm-centre during the plant window: by construction
## this equals plant_target for every s in [PLANT_S, RELEASE_S]
## (clip-local hand = authored anchor - A(s); root = from + A(s)
## + corr_plant). Exposed for proof tests.
static func plant_world(warp: Dictionary) -> Vector3:
	var fwd: Vector3 = warp["forward"]
	return (warp["from"] as Vector3) + fwd * PLANT_ANCHOR_FWD \
			+ Vector3.UP * PLANT_ANCHOR_H + (warp["corr_plant"] as Vector3)
