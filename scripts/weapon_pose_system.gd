## WeaponPoseSystem — ONE base pose per weapon, every FPV state
## derived procedurally (Patrick 2026-12-20). No per-weapon clips,
## no per-weapon code: a gun contributes DATA only (GunData base-pose
## group: base/ads pose, sway/bob/breathing scales, strafe gain,
## recoil Curve + decay, sprint/hip-fire offsets). This shared system
## derives idle breathing, look sway, strafe tilt, stride bob, ADS,
## hip-fire, tac-sprint and recoil from that data.
##
## Discrete OneShots (reload/inspect/swap/melee) are the ONLY
## authored moments; they layer over the derived base through
## oneshot_envelope() so they fade in/out with zero endpoint
## velocity (no pop). Mechanically unique reloads (revolver
## cylinder vs mag-fed) stay OneShot exceptions, never base states.
##
## Composition rule (no double offsets): weights partition.
##   ads_w in [0,1]; sprint/tac/bob/breathing/hip-fire channels are
##   scaled by (1-ads_w) or gated by it, tac by (1-sprint_w), so
##   moving+strafing+firing+ADS sums each channel exactly once.
class_name WeaponPoseSystem
extends RefCounted

## Critically damped spring (zeta = 1): fastest settle with NO
## overshoot. Analytic step, exact for any dt (hitch-proof, frame
## -rate independent) — replaces exponential lerp sway, whose
## velocity is proportional to error and reads floaty.
## Returns Vector2(new_value, new_velocity).
static func spring_critical(current: float, vel: float, target: float,
		omega: float, delta: float) -> Vector2:
	if delta <= 0.0 or omega <= 0.0:
		return Vector2(current, vel)
	var x := current - target
	var decay := exp(-omega * delta)
	var b := vel + omega * x
	var new_x := (x + b * delta) * decay
	var new_vel := (vel - omega * b * delta) * decay
	return Vector2(target + new_x, new_vel)

static func spring_critical_v3(current: Vector3, vel: Vector3,
		target: Vector3, omega: float, delta: float) -> Array:
	var sx := spring_critical(current.x, vel.x, target.x, omega, delta)
	var sy := spring_critical(current.y, vel.y, target.y, omega, delta)
	var sz := spring_critical(current.z, vel.z, target.z, omega, delta)
	return [Vector3(sx.x, sy.x, sz.x), Vector3(sx.y, sy.y, sz.y)]

## Idle breathing: bounded deterministic noise (sum of incommensurate
## sines, |value| <= 1), never a clip. amp is per-weapon data.
static func breathing(t: float) -> float:
	return (sin(t * 1.7) * 0.62 + sin(t * 2.93 + 1.3) * 0.26
		+ sin(t * 0.71 + 4.1) * 0.12)

## Stride bob from footstep phase (phase advances with DISTANCE in
## the caller: one step = PI). Vertical dip once per footfall,
## lateral sway once per two steps.
static func stride_bob(phase: float, amp: float) -> Vector3:
	return Vector3(cos(phase) * amp * 0.6, sin(phase * 2.0) * amp, 0.0)

## Default recoil decay Curve (1 at shot, 0 at decay end) used when
## a gun's GunData carries no curve of its own. Per-gun curves are
## data assets; the sampling system is shared.
static func default_recoil_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(0.15, 0.55))
	c.add_point(Vector2(0.4, 0.18))
	c.add_point(Vector2(1.0, 0.0))
	return c

static func recoil_decay(curve: Curve, age: float, decay_secs: float) -> float:
	if decay_secs <= 0.0 or age >= decay_secs:
		return 0.0
	var u := clampf(age / decay_secs, 0.0, 1.0)
	if curve == null:
		return pow(1.0 - u, 2.0)
	return clampf(curve.sample(u), 0.0, 1.0)

## OneShot envelope: smoothstep attack, hold, smoothstep release.
## Zero value AND zero slope at both ends => layering a OneShot over
## the derived base can never pop. t is normalized [0,1].
static func oneshot_envelope(t: float, attack: float = 0.18,
		release_start: float = 0.72) -> float:
	t = clampf(t, 0.0, 1.0)
	if t < attack:
		var u := t / maxf(attack, 0.001)
		return u * u * (3.0 - 2.0 * u)
	if t > release_start:
		var u := (t - release_start) / maxf(1.0 - release_start, 0.001)
		var s := u * u * (3.0 - 2.0 * u)
		return 1.0 - s
	return 1.0

## Weight partition for composition. Inputs are raw state weights;
## outputs guarantee each channel applies once: ADS suppresses
## sprint/tac/bob/breathing/hip-fire, sprint suppresses tac.
static func partition(ads_w: float, sprint_w: float, tac_w: float) -> Dictionary:
	var ads := clampf(ads_w, 0.0, 1.0)
	var sprint := clampf(sprint_w, 0.0, 1.0) * (1.0 - ads)
	var tac := clampf(tac_w, 0.0, 1.0) * (1.0 - clampf(sprint_w, 0.0, 1.0)) * (1.0 - ads)
	return {
		"ads": ads, "sprint": sprint, "tac": tac,
		"bob": 1.0 - ads, "breathing": 1.0 - ads,
		"hip_fire": 1.0 - ads, "sway": 1.0,
	}

## Per-class base pose data (Patrick refs 2026-12-20,
## ~/workspace/your_files/base-poses/: neutral hip-fire zero point
## per class). AR/SMG/sniper/shotgun low-right canted muzzle
## up-left; pistol/shotgun pulled back low-right; sniper support hand forward;
## LMG right heavy; grip height ~67% of frame. Pose/framing is
## the target, not background/scale (silhouette flags noted).
## A gun's own GunData values override; class data fills defaults.
## ADS pose stays rig data (sight alignment), not class data.
static func class_base_data(category: int) -> Dictionary:
	# GunData.Category: AR=0 SMG=1 LMG=2 SNIPER=3 SHOTGUN=4 PISTOL=5
	match category:
		1: return {"pos": Vector3(0.085, -0.115, -0.42),
			"rot": Vector3(0.06, 0.18, 0.05), "sway": 1.1, "bob": 1.1,
			"breathing": 0.0035, "strafe": 1.15, "recoil_decay": 0.28}
		2: return {"pos": Vector3(0.09, -0.14, -0.46),
			"rot": Vector3(0.05, 0.14, 0.02), "sway": 0.6, "bob": 0.6,
			"breathing": 0.005, "strafe": 0.6, "recoil_decay": 0.45}
		3: return {"pos": Vector3(0.10, -0.13, -0.48),
			"rot": Vector3(0.07, 0.22, 0.01), "sway": 0.7, "bob": 0.7,
			"breathing": 0.003, "strafe": 0.7, "recoil_decay": 0.55}
		4: return {"pos": Vector3(0.09, -0.13, -0.42),
			"rot": Vector3(0.06, 0.20, 0.02), "sway": 0.85, "bob": 0.85,
			"breathing": 0.004, "strafe": 0.85, "recoil_decay": 0.50}
		5: return {"pos": Vector3(0.07, -0.13, -0.36),
			"rot": Vector3(0.05, 0.16, 0.03), "sway": 1.2, "bob": 1.2,
			"breathing": 0.003, "strafe": 1.2, "recoil_decay": 0.25}
		_: return {"pos": Vector3(0.09, -0.12, -0.44),
			"rot": Vector3(0.06, 0.20, 0.04), "sway": 1.0, "bob": 1.0,
			"breathing": 0.004, "strafe": 1.0, "recoil_decay": 0.35}
