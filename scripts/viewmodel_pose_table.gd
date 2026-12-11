## ViewmodelPoseTable — ENGINE-SPEC §5 per-state pose table as data
## (Step 2). The viewmodel reads GunRoot poses from
## resources/viewmodel_pose_table.tres instead of code constants, so
## tuning a pose is a data edit, not a code change (§0 data-driven).
##
## Entry schema (Dictionary per state):
##   position: Vector3 — GunRoot position (hip/ads/pistol: absolute
##     camera-space; other states: offset from the hip pose, applied
##     by the state's blend/curve exactly as the old constants were)
##   rotation: Vector3 — euler rad (hip: hip yaw; ads: ADS rotation;
##     offset states: pitch/yaw/roll offset at full blend)
##   fov_delta: float — camera FOV kick in degrees for the state
##     (sprint/tac/slide are read by the viewmodel FOV update and
##     must match GameConfig.FOV_KICK_*; ads is nominal — the real
##     ADS FOV is per-weapon data, WeaponResource.ads_fov)
##   lerp_rate: float — how fast the pose arrives: spring stiffness
##     for spring-driven states (ads/sprint/tac/slide/hide), per-
##     second rate for damped states, 0 = timer/clip driven
##     (reload/inspect/swap durations come from combat/the clip)
##   extras: state-specific exact constants the composition needs
##     (reload dip/lift, swap take dip, tac-raise, bob amplitude…)
##
## CRITICAL: every value reproduces the pre-refactor approved pose
## EXACTLY (hip muzzle in band, ADS sight centred, sprint hides the
## gun). test/test_animation_layers.gd asserts the table equals the
## old TryHardsViewmodel constants and that GunRoot hip/ADS/sprint
## transforms are unchanged. Change a value here and that test is
## the measurement that must be re-proved, not deleted.
class_name ViewmodelPoseTable
extends Resource

const TABLE_PATH := "res://resources/viewmodel_pose_table.tres"

@export var poses: Dictionary = {}

func pose(state_name: String) -> Dictionary:
	var entry: Variant = poses.get(state_name, {})
	return entry if entry is Dictionary else {}

func pose_position(state_name: String, fallback: Vector3) -> Vector3:
	var entry := pose(state_name)
	return entry.get("position", fallback) as Vector3

func pose_rotation(state_name: String, fallback: Vector3) -> Vector3:
	var entry := pose(state_name)
	return entry.get("rotation", fallback) as Vector3

func pose_fov_delta(state_name: String, fallback: float) -> float:
	return float(pose(state_name).get("fov_delta", fallback))

func pose_extra(state_name: String, key: String, fallback: float) -> float:
	return float(pose(state_name).get(key, fallback))

## Load the shipped table; fall back to the built-in defaults (the
## same values) if the .tres is missing, so the viewmodel can never
## be left poseless by a packaging mistake.
static func load_default() -> ViewmodelPoseTable:
	if ResourceLoader.exists(TABLE_PATH):
		var table := ResourceLoader.load(TABLE_PATH) as ViewmodelPoseTable
		if table != null and not table.poses.is_empty():
			return table
		push_warning("[TryHards] viewmodel pose table missing/empty — using built-in defaults")
	var fallback := ViewmodelPoseTable.new()
	fallback.poses = default_poses()
	return fallback

## The approved poses, verbatim from the pre-refactor constants
## (viewmodel.gd HIP_POS/HIP_YAW/ADS_POS/ADS_ROT_EULER/TAC_RAISE_*/
## SLIDE_CANT_*/DRAW_ARC_*/RELOAD_STAGE_LIFT + the inline dip/pitch
## literals in _update_gun_transform + GameConfig FOV kicks).
## Pistol = hip: same SMG rig for every gun is Patrick's standing
## decision — the entry exists so a future pistol rig is data-only.
static func default_poses() -> Dictionary:
	return {
		"hip": {
			"position": Vector3(0.24, -0.27, -0.80),
			"rotation": Vector3(0.0, 0.18, 0.0),
			"fov_delta": 0.0, "lerp_rate": 8.0,
		},
		"walk": {
			"position": Vector3.ZERO, "rotation": Vector3.ZERO,
			"fov_delta": 0.0, "lerp_rate": 10.0,
			"bob_amp": 0.019, "bob_amp_run": 0.022,
		},
		"sprint": {
			"position": Vector3(0.0, -0.45, 0.0),
			"rotation": Vector3(0.30, 0.0, 0.0),
			"fov_delta": 5.0, "lerp_rate": 120.0,
			"bob_amp": 0.028,
		},
		"tac_sprint": {
			"position": Vector3(0.0, -0.45, 0.0),
			"rotation": Vector3(0.30, 0.0, 0.0),
			"fov_delta": 8.0, "lerp_rate": 120.0,
			# Tac-raise carry (gated out by the sprint-lower in the
			# composition; kept as data so the raise can return).
			"raise_pitch": 0.55, "raise_yaw": -0.18,
			"raise_roll": 0.10, "raise_dip": 0.05,
		},
		"slide": {
			"position": Vector3(0.0, -0.03, 0.0),
			"rotation": Vector3(0.15, 0.12, -0.50),
			"fov_delta": 10.0, "lerp_rate": 90.0,
		},
		"ads": {
			"position": Vector3(0.241, 0.151, -0.344),
			"rotation": Vector3(-0.594234, -3.109865, 2.759479),
			"fov_delta": -30.0, "lerp_rate": 500.0,
		},
		"reload": {
			# Peak offset: dip 0.13 down, staging lift 0.20 up while
			# the mag is out => net +0.07 at mag-out (see composition).
			"position": Vector3(0.0, 0.07, 0.0),
			"rotation": Vector3(0.12, 0.0, -0.45),
			"fov_delta": 0.0, "lerp_rate": 0.0,
			"dip": 0.13, "lift": 0.20, "rack_pitch": 0.20, "rack_dip": 0.03,
		},
		"inspect": {
			"position": Vector3.ZERO, "rotation": Vector3.ZERO,
			"fov_delta": 0.0, "lerp_rate": 0.0,
		},
		"pistol": {
			"position": Vector3(0.24, -0.27, -0.80),
			"rotation": Vector3(0.0, 0.18, 0.0),
			"fov_delta": 0.0, "lerp_rate": 8.0,
		},
		"swap": {
			"position": Vector3(-0.12, 0.25, 0.15),
			"rotation": Vector3(1.05, -0.25, 0.30),
			"fov_delta": 0.0, "lerp_rate": 0.0,
			"take_dip": 0.22, "take_pitch": 0.35,
		},
		"hide": {
			"position": Vector3(0.0, -0.45, 0.0),
			"rotation": Vector3(0.30, 0.0, 0.0),
			"fov_delta": 0.0, "lerp_rate": 140.0,
		},
		"melee": {
			"position": Vector3(0.0, -0.06, 0.0),
			"rotation": Vector3(-0.35, -0.60, 0.30),
			"fov_delta": 0.0, "lerp_rate": 0.0,
		},
	}
