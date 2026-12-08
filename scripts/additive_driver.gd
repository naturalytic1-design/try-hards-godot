## AdditiveDriver — the additive layer of the blending engine (BUILD 10).
## A SkeletonModifier3D, same pattern as TwistDriver: Godot applies it
## AFTER the animation, so it reads the animated pose and ADDS a delta —
## it never fights the tree (no track writes, no pose resets).
##
## What it adds, on top of base locomotion:
##   - RECOIL KICK: play_fire() calls kick(), which spikes _recoil to 1.0;
##     tick() decays it to zero over BlendEngine.RECOIL_DECAY_SECS
##     (~0.15 s). Applied as a spine pitch-back (spine_02 on UAL,
##     mixamorig_Spine1 on Cinevva) up to RECOIL_PITCH_MAX (~7 deg).
##     The FireShot OneShot still animates the arms; this is the torso
##     accent so a remote player's body reads the shot too (first-person
##     viewmodel kick is invisible on remotes).
##   - SWAY: set_sway() stores a target spine yaw (from the turn rate —
##     the character turns with the camera, so this IS camera-driven
##     sway); tick() damps _sway toward it. Applied as a spine yaw up to
##     SWAY_MAX.
## AXES (verified 2026-12-06, out/b11_ual_spine_axes.gd): UAL spine_02
## rest basis is X=(1,0,0) sideways, Y=(0,1,0) up, Z=(0,0,1) forward —
## so pitch about local X is a forward/backward lean and yaw about local
## Y is a turn, exactly as the driver assumes.
## BONE NAMES: UAL uses "spine_02"; the Cinevva GLB importer renames
## "mixamorig:Spine1" to "mixamorig_Spine1" (":" is illegal in node
## names), so the lookup tries spine_02 first, then mixamorig_Spine1.
class_name AdditiveDriver
extends SkeletonModifier3D

var _spine := -1
var _recoil := 0.0 # 0..1, spikes on kick(), decays in tick()
var _sway := 0.0 # current spine yaw (rad), damped toward _sway_target
var _sway_target := 0.0

func _ready() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		push_warning("[TryHards] AdditiveDriver: no skeleton found")
		return
	# Banking lean stays a node rotation in CharacterAnimation.drive() (it
	# already works additively there); this driver owns only recoil + sway.
	# Timing is explicit: the driver does NOT decay in _process — drive()
	# calls tick(delta) every frame (through _apply_locomotion, the shared
	# core), so the decay is deterministic and testable.
	# _process_modification only APPLIES the current values.
	_spine = skeleton.find_bone("spine_02")
	if _spine < 0:
		_spine = skeleton.find_bone("mixamorig_Spine1")
	if _spine < 0:
		push_warning("[TryHards] AdditiveDriver: spine bone missing — recoil/sway disabled")

## Fire a recoil kick (called by CharacterAnimation.play_fire()).
func kick(amount: float = 1.0) -> void:
	_recoil = minf(_recoil + amount, 1.0)

## Set the sway target (spine yaw in radians, clamped to SWAY_MAX).
## drive() passes a turn-rate-derived value each frame.
func set_sway(target: float) -> void:
	_sway_target = clampf(target, -BlendEngine.SWAY_MAX, BlendEngine.SWAY_MAX)

## Advance recoil decay + sway damping. Called every frame by the driver.
func tick(delta: float) -> void:
	_recoil = move_toward(_recoil, 0.0, delta / BlendEngine.RECOIL_DECAY_SECS)
	_sway = move_toward(_sway, _sway_target, BlendEngine.SWAY_DAMP_RATE * delta)

## Test/verification reads.
func recoil() -> float:
	return _recoil

func sway() -> float:
	return _sway

func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or _spine < 0:
		return
	if is_zero_approx(_recoil) and is_zero_approx(_sway):
		return
	# Additive: multiply the animated pose by the delta, never replace it.
	var q: Quaternion = skeleton.get_bone_pose_rotation(_spine)
	var pitch := Quaternion(Vector3(1.0, 0.0, 0.0), _recoil * BlendEngine.RECOIL_PITCH_MAX)
	var yaw := Quaternion(Vector3(0.0, 1.0, 0.0), _sway)
	skeleton.set_bone_pose_rotation(_spine, q * pitch * yaw)
