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
## ENGINE-SPEC §3 Layer C (Step 2) adds, over the 3 spine bones
## (spine_01/02/03; Cinevva Spine/Spine1/Spine2):
##   - PITCH AIM-OFFSET: set_aim_pitch(look pitch) bends the spine so
##     other players/bots see where you aim (gain/cap in BlendEngine).
##     Local +X rotation leans the spine toward local +Z (character
##     forward — muzzle-fix target is +Z), i.e. aim DOWN; looking up
##     is therefore a negative X rotation. Measured in
##     test/test_animation_layers.gd (head vs toe-forward).
##   - LEAN: set_lean(-1..1) spine roll, max 12 deg total, damped.
##     Local +Z rotation moves the head toward -X, which is the
##     character's right (facing +Z, hand_r sits at -X) — so lean
##     input +1 (right) is a positive Z rotation.
##   - FLINCH: trigger_flinch() hit reaction, 0.15 s additive
##     envelope (pitch jerk back + roll), ticked by tick().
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
var _spines: Array[int] = [] # the 3 spine bones, bottom to top
var _recoil := 0.0 # 0..1, spikes on kick(), decays in tick()
var _sway := 0.0 # current spine yaw (rad), damped toward _sway_target
var _sway_target := 0.0
var _aim_pitch := 0.0 # look pitch (rad, + = looking up), set per frame
var _aim_yaw := 0.0 # look yaw rel. body (rad), 2D aim-offset X axis
var _lean := 0.0 # current lean -1..1, damped toward _lean_target
var _lean_target := 0.0
var _flinch_t := -1.0 # seconds since trigger; <0 = inactive
var _flinch_strength := 1.0
var _posture_pitch := 0.0 # damped spine hunch (rad, + = forward); tac sprint
var _posture_target := 0.0
var _head := -1 # WZ head stabilization bone
var _neck := -1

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
	for names in [["spine_01", "spine_02", "spine_03"],
			["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]]:
		var found: Array[int] = []
		for bone_name in names:
			var idx: int = skeleton.find_bone(bone_name)
			if idx >= 0:
				found.append(idx)
		if found.size() == 3:
			_spines = found
			break
	if _spines.is_empty() and _spine >= 0:
		_spines = [_spine]
	_head = skeleton.find_bone("Head")
	if _head < 0:
		_head = skeleton.find_bone("mixamorig_Head")
	_neck = skeleton.find_bone("neck_01")
	if _neck < 0:
		_neck = skeleton.find_bone("mixamorig_Neck")

## Fire a recoil kick (called by CharacterAnimation.play_fire()).
func kick(amount: float = 1.0) -> void:
	_recoil = minf(_recoil + amount, 1.0)

## Set the sway target (spine yaw in radians, clamped to SWAY_MAX).
## drive() passes a turn-rate-derived value each frame.
func set_sway(target: float) -> void:
	_sway_target = clampf(target, -BlendEngine.SWAY_MAX, BlendEngine.SWAY_MAX)

## Look pitch for the aim-offset (rad, + = looking up). The drive
## core feeds the local view-rig pitch / replicated remote pitch.
func set_aim_pitch(pitch: float) -> void:
	_aim_pitch = pitch

## UE5-style 2D aim offset: yaw (X) + pitch (Y) additive poses at
## 8 compass points + centre, bilinear weights, spine-up graded.
func set_aim_offset(yaw: float, pitch: float) -> void:
	_aim_yaw = clampf(yaw, -1.2, 1.2)
	_aim_pitch = pitch

func aim_yaw() -> float:
	return _aim_yaw

## Bilinear weights for 9 poses [(x,y)...] x,y in {-1,0,1};
## input normalized to -1..1. Weights sum to 1.
static func aim_offset_weights(nx: float, ny: float) -> Array:
	nx = clampf(nx, -1.0, 1.0); ny = clampf(ny, -1.0, 1.0)
	var out := []
	for gy in [-1.0, 0.0, 1.0]:
		for gx in [-1.0, 0.0, 1.0]:
			out.append(maxf(0.0, 1.0 - absf(nx - gx)) * maxf(0.0, 1.0 - absf(ny - gy)))
	return out

## Lean input -1 (left) .. +1 (right); damped in tick().
func set_lean(value: float) -> void:
	_lean_target = clampf(value, -1.0, 1.0)

## Spine hunch (rad, + = pitch forward over the gun). Tac sprint sets
## ~0.16 so its posture reads lower/forward of plain sprint, whose
## gait clip it shares — posture + carry, not timescale alone.
func set_posture_pitch(value: float) -> void:
	_posture_target = clampf(value, -0.3, 0.4)

func posture_pitch() -> float:
	return _posture_pitch

## WZ head stabilization: counter-roll/pitch the head against the
## torso lean + posture so gaze stays level while sprinting/leaning
## (profile HEAD_STABILIZATION 0.72 of the torso offset, split
## neck/head). Returns [pitch, roll] applied, for tests.
func head_stabilization() -> Vector2:
	var torso_pitch := _posture_pitch - aim_bend() * 0.35
	var torso_roll := _lean * BlendEngine.LEAN_MAX_RAD
	return Vector2(-torso_pitch, -torso_roll) * WZAnimationProfile.HEAD_STABILIZATION * 0.5

## WZ weapon counter-rotation: upper chest counter-yaws against
## sway so the rifle lags the torso turn instead of whipping with
## it (profile WEAPON_COUNTER_ROTATION). Hand IK keeps contact.
func weapon_counter_yaw() -> float:
	return -_sway * WZAnimationProfile.WEAPON_COUNTER_ROTATION

## Hit reaction: restart the 0.15 s flinch envelope.
func trigger_flinch(strength: float = 1.0) -> void:
	_flinch_t = 0.0
	_flinch_strength = clampf(strength, 0.0, 2.0)

## Advance recoil decay + sway/lean damping + flinch clock. Called
## every frame by the driver.
func tick(delta: float) -> void:
	_recoil = move_toward(_recoil, 0.0, delta / BlendEngine.RECOIL_DECAY_SECS)
	_sway = move_toward(_sway, _sway_target, BlendEngine.SWAY_DAMP_RATE * delta)
	_lean = move_toward(_lean, _lean_target, BlendEngine.LEAN_RATE * delta)
	_posture_pitch = move_toward(_posture_pitch, _posture_target, 6.0 * delta)
	if _flinch_t >= 0.0:
		_flinch_t += delta
		if _flinch_t >= BlendEngine.FLINCH_SECS:
			_flinch_t = -1.0

## Test/verification reads.
func recoil() -> float:
	return _recoil

func sway() -> float:
	return _sway

func aim_pitch() -> float:
	return _aim_pitch

## Total spine bend the aim-offset applies (rad, signed like pitch).
func aim_bend() -> float:
	return clampf(_aim_pitch * BlendEngine.AIM_PITCH_GAIN,
		-BlendEngine.AIM_PITCH_MAX, BlendEngine.AIM_PITCH_MAX)

func lean() -> float:
	return _lean

## Flinch envelope 0..1 (0 inactive, peaks mid-0.15 s).
func flinch_amount() -> float:
	if _flinch_t < 0.0:
		return 0.0
	return sin(PI * clampf(_flinch_t / BlendEngine.FLINCH_SECS, 0.0, 1.0)) * _flinch_strength

func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or _spine < 0:
		return
	var bend: float = aim_bend()
	var flinch: float = flinch_amount()
	if is_zero_approx(_recoil) and is_zero_approx(_sway) and is_zero_approx(bend) \
			and is_zero_approx(_lean) and is_zero_approx(flinch) and is_zero_approx(_aim_yaw) \
			and is_zero_approx(_posture_pitch):
		return
	# WZ head stabilization (neck + head share the counter-rotation).
	var stab := head_stabilization()
	if not stab.is_zero_approx():
		var sq := Quaternion(Vector3(1.0, 0.0, 0.0), stab.x) \
			* Quaternion(Vector3(0.0, 0.0, 1.0), stab.y)
		for bone in [_neck, _head]:
			if bone >= 0:
				skeleton.set_bone_pose_rotation(bone,
					skeleton.get_bone_pose_rotation(bone) * sq)
	# Recoil + sway on spine_02 (the original additive layer, unchanged).
	var q: Quaternion = skeleton.get_bone_pose_rotation(_spine)
	var pitch := Quaternion(Vector3(1.0, 0.0, 0.0), _recoil * BlendEngine.RECOIL_PITCH_MAX)
	var yaw := Quaternion(Vector3(0.0, 1.0, 0.0), _sway)
	skeleton.set_bone_pose_rotation(_spine, q * pitch * yaw)
	# Layer C over the 3 spine bones, one third each: aim pitch
	# (negative X = look up, see header), lean roll about local Z,
	# flinch jerk (back = negative X, plus roll).
	if _spines.is_empty():
		return
	var total_pitch: float = -bend - flinch * BlendEngine.FLINCH_PITCH_RAD + _posture_pitch
	var total_roll: float = _lean * BlendEngine.LEAN_MAX_RAD + flinch * BlendEngine.FLINCH_ROLL_RAD
	var total_yaw: float = clampf(_aim_yaw * 0.8, -0.96, 0.96) + weapon_counter_yaw()
	if is_zero_approx(total_pitch) and is_zero_approx(total_roll) and is_zero_approx(total_yaw):
		return
	# Layered blend per bone, spine-up graded (UE5 LayeredBlendPerBone)
	var grades := [0.2, 0.35, 0.45]
	for i in _spines.size():
		var g: float = grades[i] if _spines.size() == 3 else 1.0 / float(_spines.size())
		var dq := Quaternion(Vector3(1.0, 0.0, 0.0), total_pitch * g) \
			* Quaternion(Vector3(0.0, 1.0, 0.0), total_yaw * g) \
			* Quaternion(Vector3(0.0, 0.0, 1.0), total_roll * g)
		var bq: Quaternion = skeleton.get_bone_pose_rotation(_spines[i])
		skeleton.set_bone_pose_rotation(_spines[i], bq * dq)
