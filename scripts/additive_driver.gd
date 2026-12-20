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
var _recoil := 0.0 # 0..1, spikes on kick(), spring-recovers in tick()
var _recoil_vel := 0.0
var _sway := 0.0 # current spine yaw (rad), spring-damped toward _sway_target
var _sway_vel := 0.0
var _sway_target := 0.0
var _breath_phase := 0.0 # radians, advances in tick()
var _breath_weight := 0.0 # 0..1, context-driven (idle full, sprint ~0)
var _breath_weight_target := 1.0
var _breath_hz := BlendEngine.BREATH_HZ_IDLE
var _aim_pitch := 0.0 # look pitch (rad, + = looking up), set per frame
var _aim_yaw := 0.0 # look yaw rel. body (rad), 2D aim-offset X axis
var _lean := 0.0 # current lean -1..1, spring-damped toward _lean_target
var _lean_vel := 0.0
var _lean_target := 0.0
var _flinch_t := -1.0 # seconds since trigger; <0 = inactive
var _flinch_strength := 1.0
var _posture_pitch := 0.0 # spring-damped spine hunch (rad, + = forward); tac sprint
var _posture_vel := 0.0
var _posture_target := 0.0
var _head := -1 # WZ head stabilization bone
var _neck := -1
# Turn-in-place additive shuffle (Patrick 2026-12-20): while the root
# correction steps the body round, the legs shuffle — alternating
# thigh lift + calf fold + foot pitch, pelvis bob/roll. Amount is the
# signed correction rate / TURN_STEP_RATE (direction + intensity);
# phase advances in tick() at TURN_SHUFFLE_HZ scaled by |amount|.
var _shuffle_amount := 0.0 # signed, ~-1..1 (flicks exceed 1, clamped in apply)
var _shuffle_phase := 0.0
var _thigh_l := -1
var _thigh_r := -1
var _calf_l := -1
var _calf_r := -1
var _foot_l := -1
var _foot_r := -1
var _pelvis := -1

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
	_thigh_l = skeleton.find_bone("thigh_l")
	_thigh_r = skeleton.find_bone("thigh_r")
	_calf_l = skeleton.find_bone("calf_l")
	_calf_r = skeleton.find_bone("calf_r")
	_foot_l = skeleton.find_bone("foot_l")
	_foot_r = skeleton.find_bone("foot_r")
	_pelvis = skeleton.find_bone("pelvis")

## Fire a recoil kick (called by CharacterAnimation.play_fire()).
func kick(amount: float = 1.0) -> void:
	_recoil = minf(_recoil + amount, 1.0)
	# Recovery spring starts from rest at the spike; sustained fire
	# re-spikes before the undershoot, so bursts stack like a held
	# muzzle climb instead of resetting the torso each shot.
	_recoil_vel = maxf(_recoil_vel, 0.0)

## Breathing context from the drive core: idle breathes, ADS slows
## and shallows it, locomotion suppresses it (gait owns the torso),
## airborne/slide/prone kill it. Weight itself eases in tick().
func set_breathing_context(speed: float, ads: bool, grounded: bool,
		suppressed: bool) -> void:
	if suppressed or not grounded:
		_breath_weight_target = 0.0
	elif ads:
		_breath_weight_target = 0.55 if speed < 0.6 else 0.25
	elif speed < 0.6:
		_breath_weight_target = 1.0
	elif speed < 5.0:
		_breath_weight_target = 0.35
	else:
		_breath_weight_target = 0.1
	_breath_hz = BlendEngine.BREATH_HZ_ADS if ads else BlendEngine.BREATH_HZ_IDLE

func breathing_weight() -> float:
	return _breath_weight

## Current breathing envelope -1..1 (tests / viewmodel sync reads).
func breathing_envelope() -> float:
	return sin(_breath_phase) * _breath_weight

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

## Turn-in-place shuffle drive: signed correction intensity
## (correction_rate / BlendEngine.TURN_STEP_RATE). 0 = feet planted.
func set_turn_shuffle(amount: float) -> void:
	_shuffle_amount = clampf(amount, -1.6, 1.6)

func turn_shuffle_amount() -> float:
	return _shuffle_amount

func turn_shuffle_phase() -> float:
	return _shuffle_phase

## Hit reaction: restart the 0.15 s flinch envelope.
func trigger_flinch(strength: float = 1.0) -> void:
	_flinch_t = 0.0
	_flinch_strength = clampf(strength, 0.0, 2.0)

## Advance recoil decay + sway/lean damping + flinch clock. Called
## every frame by the driver.
func tick(delta: float) -> void:
	# Recoil spring, substepped so a large test/manual dt stays
	# stable and lands at ~zero inside the old 0.2 s contract.
	if _recoil != 0.0 or _recoil_vel != 0.0:
		var steps := maxi(1, int(ceil(delta / (1.0 / 240.0))))
		var h := delta / float(steps)
		for i in steps:
			var accel := -BlendEngine.RECOIL_SPRING_K * _recoil \
				- BlendEngine.RECOIL_SPRING_C * _recoil_vel
			_recoil_vel += accel * h
			_recoil += _recoil_vel * h
		if absf(_recoil) < 0.001 and absf(_recoil_vel) < 0.01:
			_recoil = 0.0
			_recoil_vel = 0.0
	var sw: Array = BlendEngine.smooth_damp(_sway, _sway_vel, _sway_target,
		BlendEngine.SWAY_SMOOTH_TIME, delta)
	_sway = sw[0]; _sway_vel = sw[1]
	var ln: Array = BlendEngine.smooth_damp(_lean, _lean_vel, _lean_target,
		BlendEngine.LEAN_SMOOTH_TIME, delta)
	_lean = ln[0]; _lean_vel = ln[1]
	var po: Array = BlendEngine.smooth_damp(_posture_pitch, _posture_vel,
		_posture_target, BlendEngine.POSTURE_SMOOTH_TIME, delta)
	_posture_pitch = po[0]; _posture_vel = po[1]
	_breath_phase = wrapf(_breath_phase + TAU * _breath_hz * delta, 0.0, TAU)
	_breath_weight = lerpf(_breath_weight, _breath_weight_target,
		1.0 - exp(-3.0 * delta))
	if _flinch_t >= 0.0:
		_flinch_t += delta
		if _flinch_t >= BlendEngine.FLINCH_SECS:
			_flinch_t = -1.0
	if absf(_shuffle_amount) > 0.001:
		_shuffle_phase = wrapf(_shuffle_phase \
			+ TAU * BlendEngine.TURN_SHUFFLE_HZ * clampf(absf(_shuffle_amount), 0.4, 1.6) * delta,
			0.0, TAU)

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
	var breath := breathing_envelope()
	if is_zero_approx(_recoil) and is_zero_approx(_sway) and is_zero_approx(bend) \
			and is_zero_approx(_lean) and is_zero_approx(flinch) and is_zero_approx(_aim_yaw) \
			and is_zero_approx(_posture_pitch) and absf(breath) < 0.01 \
			and absf(_shuffle_amount) < 0.001:
		return
	# Turn-in-place shuffle: alternating leg lift while the root
	# corrects. Pre-multiplied X rotations (parent-space pitch, the
	# clip_derivation knees-up convention: thigh +X lifts, calf -X
	# folds), plus a yaw step toward the turn direction so the foot
	# lands rotated into the new facing instead of skating round.
	if absf(_shuffle_amount) >= 0.001 and _thigh_l >= 0 and _thigh_r >= 0:
		var amp := clampf(absf(_shuffle_amount), 0.0, 1.3)
		var dir_sign := signf(_shuffle_amount)
		var lift_l := maxf(0.0, sin(_shuffle_phase))
		var lift_r := maxf(0.0, -sin(_shuffle_phase))
		for leg in [[_thigh_l, _calf_l, _foot_l, lift_l],
				[_thigh_r, _calf_r, _foot_r, lift_r]]:
			var lift: float = leg[3] * amp
			if lift < 0.001:
				continue
			var thigh_dq := Quaternion(Vector3(0.0, 1.0, 0.0), dir_sign * 0.22 * lift) \
				* Quaternion(Vector3(1.0, 0.0, 0.0), 0.50 * lift)
			skeleton.set_bone_pose_rotation(leg[0],
				thigh_dq * skeleton.get_bone_pose_rotation(leg[0]))
			if leg[1] >= 0:
				var calf_dq := Quaternion(Vector3(1.0, 0.0, 0.0), -0.75 * lift)
				skeleton.set_bone_pose_rotation(leg[1],
					calf_dq * skeleton.get_bone_pose_rotation(leg[1]))
			if leg[2] >= 0:
				var foot_dq := Quaternion(Vector3(1.0, 0.0, 0.0), 0.30 * lift)
				skeleton.set_bone_pose_rotation(leg[2],
					foot_dq * skeleton.get_bone_pose_rotation(leg[2]))
		if _pelvis >= 0:
			# Weight shift roll toward the planted foot.
			var roll := Quaternion(Vector3(0.0, 0.0, 1.0),
				0.05 * amp * sin(_shuffle_phase))
			skeleton.set_bone_pose_rotation(_pelvis,
				skeleton.get_bone_pose_rotation(_pelvis) * roll)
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
	var total_pitch: float = -bend - flinch * BlendEngine.FLINCH_PITCH_RAD + _posture_pitch \
		+ breath * BlendEngine.BREATH_PITCH_RAD
	var total_roll: float = _lean * BlendEngine.LEAN_MAX_RAD + flinch * BlendEngine.FLINCH_ROLL_RAD \
		+ breath * BlendEngine.BREATH_ROLL_RAD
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
