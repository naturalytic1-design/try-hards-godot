## TryHardsViewmodelArms — first-person arms for the viewmodel, from OUR
## OWN 72-joint Cinevva rig (res://assets/characters/character-cinevva-wz-adjusted.glb,
## MD5 0ae531c7a1cfc009ba74d70189796125 in ~/workspace/rust-game/assets/).
##
## CLEAN-ROOM: no code, model or animation from any other FPS-hands repo is
## used here. The arms are the rig our game already ships, posed by the
## weapon clips our game already ships (weapon_library.tres: ads_idle,
## reload, knife_swing, weapon_swap; the rig's own Pistol Aim Neutral /
## Pistol Reload for the Glock). Only generic FPS technique is applied
## (aim pose frozen at a mid-clip time, one-shot clips for reload/melee/
## swap, hands placed on the gun by measured offsets + two-bone IK).
##
## HOW IT FITS: the arms node is a child of the viewmodel's _gun_root, so
## the hands ride the gun through bob / sway / recoil / dip / melee /
## hide / tac-raise / slide-cant — they can never drift off the weapon.
## The rig is rotated PI around Y (its clips face +Z; the gun faces -Z)
## and offset so the right hand lands on the grip and the left hand on
## the receiver front. Offsets measured by FK probe (2026-12-06):
##   ads_idle @0.5s: R hand (-0.063, 1.511, 0.358), L hand (-0.085, 1.552, 0.493)
##   rotated (PI about Y) + offset (-0.063, -1.601, 0.44):
##     R hand -> (0.000, -0.090, 0.082)  (grip centre is (0, -0.09, 0.12))
##     L hand -> (0.022, -0.049, -0.053) (receiver front / handguard rear)
## The torso/head sit ~0.43 m below the camera at ~0.3 m depth, i.e.
## below the frame bottom at that depth, so only forearms + hands read.
## The aim pose is FROZEN (seek + no advance): the gun's own bob/sway/
## recoil supplies the motion, and a frozen pose can never fight the
## procedural gun motion. One-shot clips (reload / melee / swap) play
## in real time and return to the frozen aim pose when they finish.
## In the frame-stepped probe the Lead drives advance(delta) manually.
##
## BUILD 12 STREAM A — HANDS ON THE GUN (two-bone IK + head collapse
## + finger curl):
## The frozen aim pose alone cannot put the hands on the weapon: the
## clip's hands sit only 0.135 m apart along the gun, but the pistol
## grip and the foregrip are 0.36 m apart, and the left shoulder is
## 0.634 m from the foregrip while the arm's max reach is 0.489 m
## (measured 2026-12-07, out/b12a_measure2.gd). So the arms are posed
## in five layers, applied every frame by update_pose_fixes() AFTER
## the AnimationPlayer has written the clip pose (the arms node runs
## at process_priority 100, last; the frame-stepped probe and the
## viewmodel's manual _process path call update_pose_fixes() directly):
##   (1) HEAD COLLAPSE — the rig is ONE skinned mesh, so the head
##       cannot be hidden as a node. The Head bone is scaled to 0.001,
##       collapsing the head mesh into a ~2 mm ball at the neck top,
##       which sits below the frame in every state (in ADS the head
##       bone is 0.10 m from the camera and would otherwise fill the
##       frame — the BUILD 11 hold-off reason). The neck/torso stay
##       below the frame; the third-person rig is a separate instance
##       and is untouched.
##   (2) SHOULDER SHIFT — per arm: the shoulder joint is translated
##       toward its hand target until the shoulder->target distance
##       is SHOULDER_REACH (0.44 m, elbow ~128 deg, a natural extended
##       arm). The left arm needs it for the foregrip (0.634 m away,
##       max reach 0.489 m); the right arm needs it in the pistol clip
##       (the pistol aim holds the right shoulder 0.524 m from the
##       grip, past the 0.490 m max reach — the Glock right hand
##       otherwise stops 0.035 m short of the grip). The shift is
##       applied to the Arm bone's local position on top of its
##       (clip-invariant) rest position, so it never accumulates
##       across frames or clips. The shoulder seams sit below/behind
##       the frame, so the shifts are invisible. The right arm needs
##       no shift for rifles (shoulder->grip 0.398 m, a natural bend).
##   (3) TWO-BONE IK — analytic (law of cosines) solve per arm, own
##       code: the elbow is placed on the circle that keeps it on the
##       clip's side (pole = the clip elbow's position), then the upper
##       arm and forearm are rotated by delta quaternions so the hand
##       lands exactly on its target (right = pistol grip, left =
##       foregrip, or the magazine while reloading — the viewmodel
##       pushes the targets every frame via set_hand_targets()).
##       The hand keeps the clip's grip orientation (the delta
##       rotations sit above the hand bone). Hands are therefore glued
##       to the gun through recoil, ADS, reload, melee and hide: the
##       gun moves, the targets are in gun space, and the IK re-solves.
##   (4) FINGER CURL + LEFT-HAND ORIENTATION PIN — the clips carry NO
##       finger tracks (measured 2026-12-07: finger-bone rotations are
##       identical in ads_idle, reload and the rest pose — the fingers
##       are straight in every clip), so a hand placed on the gun by IK
##       alone reads as an open palm floating beside it. Two more layers:
##     (a) the left hand's orientation is pinned to the foregrip hold:
##         palm (+Z in hand space) faces the grip (+X in gun space),
##         fingers (+Y) point up-forward (32 deg off vertical) along
##         the grip, and the wrist sits ~4 cm below the grip centre
##         (LEFT_WRIST_OFFSET) so the palm — not the wrist — lies on
##         the grip. The first version pinned the fingers FORWARD
##         along the gun: the 20 cm hand then stuck 14 cm past the
##         grip's front face and read as a hand floating by the front
##         sight. Rifles only — the Glock support hand keeps the
##         pistol clip's cupping pose.
##     (b) the fingers are curled procedurally about the hand-local +X
##         axis (fingers +Y, palm +Z, so +X rotation curls the
##         fingertips toward the palm): 1.2 / 1.5 / 1.0 rad across the
##         three joints of each finger — a 10 cm finger needs ~3.7 rad
##         total to wrap a 4 cm grip — less on the trigger finger
##         (0.3 / 0.4 / 0.2 — it rests near the trigger) and on the
##         thumb (0.7 / 0.9 / 0.5, wrapping the back of the grip).
##         The curl is applied ABSOLUTE on top of the rest rotation
##         (the clips never animate fingers, so rest IS the clip pose)
##         and can never accumulate across frames.
##       In the first idle render the right hand already read as a grip
##       (its IK deltas are small, so the clip orientation survived);
##       the left hand was the visible defect — open palm, splayed
##       fingers, beside the foregrip instead of around it.
class_name TryHardsViewmodelArms
extends Node3D

const RIG_PATH := "res://assets/characters/character-cinevva-wz-adjusted.glb"
const WEAPON_LIB_PATH := "res://assets/characters/weapon_library.tres"

## Rigid rig offset in gun-root space (see header for the measurement).
## BUILD 13 Stream V: y -1.601 -> -1.681. The centred/level hip pose
## (HIP_POS further out + higher) lifted the rig's torso into the
## frame — the vest filled the bottom-centre at idle. The hands are
## IK-pinned to the gun, so dropping the rig 0.08 m only extends the
## arms (left shoulder shift stays under its 0.30 cap, elbows under
## 160 deg) while the torso drops back below the frame.
## ROUND 2 Stream D2: y -1.681 -> -1.801. The 0.08 m drop was NOT
## enough — the vest top still sat ~130 px into the frame at 1080p
## (top edge y~950, measured on the xvfb render). The root drop
## alone cannot clear it: the vest top is pinned at ~row 929 by the
## arm IK (the shoulder shift pulls the chest back toward the
## gun-height hand targets), so -1.801 -> -1.951 moved the top 0 px.
## A spine-collapse (TORSO_COLLAPSE_Y 0.5, same pattern as the head
## collapse) was TRIED and REVERTED: it shrank the blob 5591 -> 2351 px
## but detached both hands from the gun (the shoulder shift hit its
## 0.30 cap and the arms could not reach). The -1.801 drop is kept as
## the best root position (vest 7677 -> 5591 px, top 908 -> 929, hands
## still on the gun). FULL clearance needs the gun/hand targets
## lowered (viewmodel.gd HIP_POS) or an arms-only rig — see the
## round-2 D2 report; do NOT push RIG_OFFSET further (futile) and do
## NOT collapse the spine (breaks the hands).
const RIG_OFFSET := Vector3(-0.063, -1.801, 0.44)
const AIM_SEEK_SECS := 0.5

## Default hand targets in gun-root space (AK): pistol grip + foregrip.
## The viewmodel pushes live node positions via set_hand_targets();
## these are the fallbacks for a standalone arms node. The AK targets
## are the Mega AK's (Stream A, 100x fpv-feel, 2026-12-08): the grip
## lands on (0, -0.09, 0.12) by construction and the foregrip
## (handguard bottom) at (0, -0.051, -0.168) — 7 cm closer than the
## procedural foregrip, so the left shoulder shift drops to ~0.15 m.
const DEFAULT_RIGHT_TARGET := Vector3(0.0, -0.09, 0.12)
const DEFAULT_LEFT_TARGET := Vector3(0.0, -0.051, -0.168)
## Support-hand target for the Glock (no foregrip): under the trigger
## hand, wrapping the firing hand's fingers.
const PISTOL_LEFT_TARGET := Vector3(0.0, -0.12, 0.06)
## Shoulder reach (see header): shift a shoulder joint toward its
## hand target until the distance is this.
const SHOULDER_REACH := 0.44
const SHOULDER_MAX_SHIFT := 0.30
## Shoulder-shift smoothing rate (1/s): the shift converges in ~0.15 s
## (gamedev-animation Step 6: 0.10-0.15 s crossfades for responsive
## motion — a slower shift would visibly lag the hand onto the gun
## after a weapon switch, a faster one would snap the arm).
const SHOULDER_SHIFT_RATE := 20.0
## Head-collapse scale (see header).
const HEAD_COLLAPSE_SCALE := 0.001

## Left-hand foregrip hold (gun space; see header layer 4a): palm
## (+Z in hand space) faces the grip (+X), fingers (+Y) point
## up-forward (32 deg off vertical) along the grip, so the palm —
## not the wrist — lies on the grip and the fingers wrap its front.
## Columns are the hand local X / Y / Z axes in gun space.
const LEFT_GRIP_BASIS := Basis(Vector3(0.0, -0.53, -0.85), Vector3(0.0, 0.85, -0.53), Vector3(1.0, 0.0, 0.0))
## The wrist sits BELOW the grip it holds (rifles only): the palm is
## 9 cm long, so the wrist must be ~4 cm below and ~2 cm behind the
## grip centre for the palm's centre — not the wrist — to lie on the
## grip. Applied to the left target in set_hand_targets(); the Glock
## support hand cups the trigger hand, so it gets no offset.
const LEFT_WRIST_OFFSET := Vector3(0.0, -0.038, 0.024)
## Procedural finger curl (rad per joint, proximal / middle / distal),
## about the hand-local +X axis (see header layer 4b). A 10 cm finger
## needs ~3.7 rad total to wrap a 4 cm grip and come back to the
## grip's far side; the old 2.2 rad left the fingertips sticking
## 14 cm forward of the grip, past the handguard's front.
const FINGER_CURL := [1.2, 1.5, 1.0]
const TRIGGER_FINGER_CURL := [0.3, 0.4, 0.2]
const THUMB_CURL := [0.7, 0.9, 0.5]

const HEAD_BONE := "mixamorig_Head"
const LEFT_SHOULDER_BONE := "mixamorig_LeftShoulder"
const LEFT_ARM_BONE := "mixamorig_LeftArm"
const LEFT_FOREARM_BONE := "mixamorig_LeftForeArm"
const LEFT_HAND_BONE := "mixamorig_LeftHand"
const RIGHT_ARM_BONE := "mixamorig_RightArm"
const RIGHT_FOREARM_BONE := "mixamorig_RightForeArm"
const RIGHT_HAND_BONE := "mixamorig_RightHand"

var skeleton: Skeleton3D
var player: AnimationPlayer
var is_rifle := true

## Hand targets in gun-root space (== this node's local space: the
## arms node sits at the gun root origin with identity transform).
## Pushed every frame by the viewmodel; defaults are the AK targets.
var right_hand_target: Vector3 = DEFAULT_RIGHT_TARGET
var left_hand_target: Vector3 = DEFAULT_LEFT_TARGET

var _rig: Node3D
var _clip_playing := false
var _aim_clip := "weapon/ads_idle"
## Cached bone indices (-1 until the rig loads).
var _head_idx := -1
var _left_arm_idx := -1
var _left_fore_idx := -1
var _left_hand_idx := -1
var _right_arm_idx := -1
var _right_fore_idx := -1
var _right_hand_idx := -1
## Rest segment lengths (m) per arm, from the rig's rest pose.
var _left_l1 := 0.0
var _left_l2 := 0.0
var _right_l1 := 0.0
var _right_l2 := 0.0
## Current shoulder shifts in gun-root space (smoothed).
var _left_shoulder_shift := Vector3.ZERO
var _right_shoulder_shift := Vector3.ZERO


func _ready() -> void:
	# Run LAST each frame: the AnimationPlayer (priority 0) must have
	# written the clip pose before update_pose_fixes() overrides it.
	process_priority = 100
	var rig_scene: PackedScene = ResourceLoader.load(RIG_PATH) as PackedScene
	if rig_scene == null:
		push_warning("[TryHards] ViewmodelArms: could not load Cinevva rig")
		return
	_rig = rig_scene.instantiate() as Node3D
	if _rig == null:
		push_warning("[TryHards] ViewmodelArms: rig did not instantiate as Node3D")
		return
	add_child(_rig)
	_rig.rotation.y = PI
	_rig.position = RIG_OFFSET
	skeleton = _find_skeleton(_rig)
	player = _find_player(_rig)
	if skeleton != null:
		_cache_bones()
	if player != null:
		var lib: AnimationLibrary = ResourceLoader.load(WEAPON_LIB_PATH) as AnimationLibrary
		if lib != null and not player.has_animation_library("weapon"):
			player.add_animation_library("weapon", lib)
		play_aim()


func _cache_bones() -> void:
	_head_idx = skeleton.find_bone(HEAD_BONE)
	_left_arm_idx = skeleton.find_bone(LEFT_ARM_BONE)
	_left_fore_idx = skeleton.find_bone(LEFT_FOREARM_BONE)
	_left_hand_idx = skeleton.find_bone(LEFT_HAND_BONE)
	_right_arm_idx = skeleton.find_bone(RIGHT_ARM_BONE)
	_right_fore_idx = skeleton.find_bone(RIGHT_FOREARM_BONE)
	_right_hand_idx = skeleton.find_bone(RIGHT_HAND_BONE)
	_left_l1 = _rest_segment(_left_arm_idx, _left_fore_idx)
	_left_l2 = _rest_segment(_left_fore_idx, _left_hand_idx)
	_right_l1 = _rest_segment(_right_arm_idx, _right_fore_idx)
	_right_l2 = _rest_segment(_right_fore_idx, _right_hand_idx)


## Rest distance between two bones' origins (pose-independent: the
## joint-to-joint length never changes, whatever the clip does).
func _rest_segment(a_idx: int, b_idx: int) -> float:
	if skeleton == null or a_idx < 0 or b_idx < 0:
		return 0.0
	return _bone_rest_global_xf(a_idx).origin.distance_to(_bone_rest_global_xf(b_idx).origin)


## Switch the clip set for the equipped weapon kind (rifle = AK/MP5,
## pistol = Glock). Rifles use the weapon-library clips; the pistol
## uses the rig's own pistol clips. Also switches the default left
## target (foregrip vs support hand); the viewmodel may override
## both targets per frame via set_hand_targets().
func set_weapon_kind(kind: int) -> void:
	is_rifle = kind != WeaponDefs.WeaponKind.GLOCK
	_aim_clip = "weapon/ads_idle" if is_rifle else "Pistol Aim Neutral"
	right_hand_target = DEFAULT_RIGHT_TARGET
	left_hand_target = DEFAULT_LEFT_TARGET if is_rifle else PISTOL_LEFT_TARGET
	play_aim()


## Hand targets in gun-root space, pushed by the viewmodel every
## frame (live node positions: grip / foregrip / moving magazine).
func set_hand_targets(right_target: Vector3, left_target: Vector3) -> void:
	right_hand_target = right_target
	# Rifles: the wrist sits below the grip/mag (LEFT_WRIST_OFFSET) so
	# the palm, not the wrist, lies on the grip — see the constant.
	left_hand_target = left_target + LEFT_WRIST_OFFSET if is_rifle else left_target


## Frozen aim pose: seek to the middle of the aim clip and hold it by
## freezing playback (speed_scale 0). Returns false if the clip is
## missing (arms stay in the rig's rest pose).
func play_aim() -> bool:
	if player == null or not player.has_animation(_aim_clip):
		return false
	_clip_playing = false
	player.speed_scale = 0.0
	player.play(_aim_clip)
	player.seek(AIM_SEEK_SECS, true)
	return true


## Play the reload clip for the current weapon kind. Returns false if
## the clip is missing (the gun's own procedural reload still plays).
func play_reload() -> bool:
	return _play_clip("weapon/reload" if is_rifle else "Pistol Reload")


## Melee swing (knife_swing) for rifles/SMGs; the pistol has no
## knife clip, so it falls back to the aim pose (no fake swing).
func play_melee() -> bool:
	if not is_rifle:
		return false
	return _play_clip("weapon/knife_swing")


## Weapon swap / take (weapon_swap). The pistol has no swap clip, so
## it returns false and the gun's procedural draw carries the take.
func play_swap() -> bool:
	if not is_rifle:
		return false
	return _play_clip("weapon/weapon_swap")


func is_clip_playing() -> bool:
	return _clip_playing


## Advance one-shot clips by `delta` (the frame-stepped probe calls
## this per frame). When a one-shot finishes, the arms return to the
## frozen aim pose. The pose fixes are re-applied after the advance
## so the hands stay glued in the manual-stepped path too.
func advance(delta: float) -> void:
	if player == null or not _clip_playing:
		return
	player.advance(delta)
	if _clip_finished():
		_clip_playing = false
		play_aim()
	update_pose_fixes(delta)


## Live game: the player's own _process watches for a one-shot clip
## ending (the probe drives advance() manually instead, because the
## probe pins the whole viewmodel subtree to PROCESS_MODE_DISABLED).
## This runs at process_priority 100, AFTER the AnimationPlayer has
## written the clip pose, so update_pose_fixes() overrides the fresh
## pose and survives to the render.
func _process(delta: float) -> void:
	if player == null:
		return
	if _clip_playing and _clip_finished():
		_clip_playing = false
		play_aim()
	update_pose_fixes(delta)


func _clip_finished() -> bool:
	if player == null:
		return true
	var anim: Animation = player.get_animation(player.current_animation)
	if anim == null:
		return true
	return player.current_animation_position >= anim.length - 0.001


func _play_clip(clip: String) -> bool:
	if player == null or not player.has_animation(clip):
		return false
	_clip_playing = true
	player.speed_scale = 1.0
	# godot-animation gotcha: play() on the clip that is already
	# playing continues from the current position instead of
	# restarting — stop() first so a retriggered reload/melee/swap
	# always starts from the beginning.
	player.stop()
	player.play(clip)
	return true


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null


# --- BUILD 12 Stream A: head collapse + shoulder shift + two-bone IK ---

## Apply the three pose-fix layers (see the header): collapse the
## head, shift the left shoulder into reach, IK both hands onto
## their targets. Idempotent per frame; safe to call from the
## viewmodel's _process AND this node's late _process (the live game
## applies it twice — once on the previous frame's clip pose, once on
## the fresh pose — and the second application wins).
## `delta` drives the shoulder-shift smoothing only; pass 0.0 to
## snap the shift (tests that need the converged pose step frames).
func update_pose_fixes(delta: float) -> void:
	if skeleton == null:
		return
	_apply_head_collapse()
	_left_shoulder_shift = _apply_shoulder_shift(delta, _left_arm_idx,
		left_hand_target, _left_shoulder_shift)
	_right_shoulder_shift = _apply_shoulder_shift(delta, _right_arm_idx,
		right_hand_target, _right_shoulder_shift)
	_solve_arm(_right_arm_idx, _right_fore_idx, _right_hand_idx,
		_right_l1, _right_l2, _frame_to_global(right_hand_target))
	_solve_arm(_left_arm_idx, _left_fore_idx, _left_hand_idx,
		_left_l1, _left_l2, _frame_to_global(left_hand_target))
	if is_rifle:
		_pin_left_hand_orientation()
	_apply_finger_curl()


## (1) HEAD COLLAPSE: scale the Head bone to ~0 so the head mesh
## collapses into a ~2 mm ball at the neck top (below the frame in
## every state). The rig is one skinned mesh, so no node can be
## hidden instead. The bone's children (HeadTop_End, headfront)
## inherit the collapse.
func _apply_head_collapse() -> void:
	if _head_idx >= 0:
		skeleton.set_bone_pose_scale(_head_idx, Vector3.ONE * HEAD_COLLAPSE_SCALE)


## (2) SHOULDER SHIFT (per arm): translate a shoulder joint toward
## its hand target until the shoulder->target distance is
## SHOULDER_REACH, and return the new smoothed shift. The clip never
## animates the Arm bones' local POSITIONs (measured: pose pos ==
## rest pos in aim and reload), so the shift is applied on top of
## the rest position every frame and can never accumulate. The shift
## is smoothed so clip changes never pop the arm.
func _apply_shoulder_shift(delta: float, arm_idx: int, target: Vector3,
		current_shift: Vector3) -> Vector3:
	if arm_idx < 0 or skeleton == null:
		return current_shift
	var parent_idx := skeleton.get_bone_parent(arm_idx)
	if parent_idx < 0:
		return current_shift
	var parent_xf := _bone_global_xf(parent_idx)
	# Clip shoulder position: parent global * rest local position.
	var clip_shoulder: Vector3 = (parent_xf * skeleton.get_bone_rest(arm_idx)).origin
	var target_global: Vector3 = _frame_to_global(target)
	var to_target: Vector3 = target_global - clip_shoulder
	var dist := to_target.length()
	var want := Vector3.ZERO
	if dist > SHOULDER_REACH:
		var shift_global: Vector3 = to_target.normalized() \
			* minf(dist - SHOULDER_REACH, SHOULDER_MAX_SHIFT)
		want = global_transform.affine_inverse().basis * shift_global
	var k := 1.0 - exp(-SHOULDER_SHIFT_RATE * maxf(delta, 0.0))
	var shift := current_shift.lerp(want, k)
	# Shift in the parent bone's space, on top of the rest position.
	var shift_parent: Vector3 = parent_xf.affine_inverse().basis \
		* (global_transform.basis * shift)
	skeleton.set_bone_pose_position(arm_idx,
		skeleton.get_bone_rest(arm_idx).origin + shift_parent)
	return shift


## (3) TWO-BONE IK (analytic, own code): place the elbow on the
## circle that keeps it on the clip's side, then rotate the upper arm
## and the forearm (delta quaternions) so the hand lands exactly on
## `target_global`. The hand keeps the clip's grip orientation: the
## delta rotations sit above the hand bone, so the fingers stay
## curled around the weapon.
func _solve_arm(upper_idx: int, fore_idx: int, hand_idx: int,
		l1: float, l2: float, target_global: Vector3) -> void:
	if skeleton == null or upper_idx < 0 or fore_idx < 0 or hand_idx < 0:
		return
	if l1 <= 0.0 or l2 <= 0.0:
		return
	var shoulder: Vector3 = _bone_global_xf(upper_idx).origin
	var elbow: Vector3 = _bone_global_xf(fore_idx).origin
	var hand: Vector3 = _bone_global_xf(hand_idx).origin
	var d := clampf(shoulder.distance_to(target_global),
		absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var axis := (target_global - shoulder).normalized()
	# Pole: the elbow stays on the clip's side of the shoulder->target
	# axis (the clip elbow's offset from the axis). Falls back to
	# elbow-down if the clip elbow sits on the axis.
	var pole := elbow - shoulder
	pole -= axis * pole.dot(axis)
	if pole.length() < 0.001:
		pole = Vector3.DOWN - axis * Vector3.DOWN.dot(axis)
	if pole.length() < 0.001:
		pole = Vector3.RIGHT - axis * Vector3.RIGHT.dot(axis)
	pole = pole.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var elbow_target := shoulder + axis * x + pole * h
	_aim_bone(upper_idx, elbow, elbow_target)
	# Re-read the hand AFTER the upper-arm rotation, then aim the
	# forearm so the hand lands on the target. |hand - elbow| == l2
	# == |target - elbow| by construction, so the hand lands exactly
	# on the target.
	var hand_now: Vector3 = _bone_global_xf(hand_idx).origin
	_aim_bone(fore_idx, hand_now, target_global)


## Rotate `bone_idx` by the delta quaternion that takes the vector
## (from_pos - joint) onto (to_pos - joint), in global space. The
## delta is converted into the parent bone's space and premultiplied
## onto the bone's current local rotation; position/scale untouched.
func _aim_bone(bone_idx: int, from_pos: Vector3, to_pos: Vector3) -> void:
	var parent_idx := skeleton.get_bone_parent(bone_idx)
	var joint: Vector3 = _bone_global_xf(bone_idx).origin
	var a := from_pos - joint
	var b := to_pos - joint
	if a.length() < 0.001 or b.length() < 0.001:
		return
	a = a.normalized()
	b = b.normalized()
	if a.angle_to(b) < 0.0001:
		return
	var q_world: Quaternion
	if a.dot(b) < -0.9999:
		# 180 deg: the shortest-arc constructor is degenerate; pick a
		# perpendicular axis by hand.
		var perp := a.cross(Vector3.UP)
		if perp.length() < 0.001:
			perp = a.cross(Vector3.RIGHT)
		q_world = Quaternion(perp.normalized(), PI)
	else:
		q_world = Quaternion(a, b)
	var parent_xf: Transform3D = skeleton.global_transform
	if parent_idx >= 0:
		parent_xf = _bone_global_xf(parent_idx)
	var q_parent: Quaternion = parent_xf.basis.orthonormalized().get_rotation_quaternion()
	var q_delta_local: Quaternion = (q_parent.inverse() * q_world * q_parent).normalized()
	var cur: Quaternion = skeleton.get_bone_pose(bone_idx).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone_idx, (q_delta_local * cur).normalized())


## (4a) LEFT-HAND ORIENTATION PIN (rifles only): rotate the left
## hand bone so its global orientation matches the foregrip hold
## (LEFT_GRIP_BASIS in gun space). The delta is computed the same
## way as _aim_bone: the rotation taking the current global
## orientation to the desired one, converted into the parent bone's
## space. The Glock support hand is left alone — the pistol clip's
## cupping pose is the right one there.
func _pin_left_hand_orientation() -> void:
	if _left_hand_idx < 0 or skeleton == null:
		return
	var parent_idx := skeleton.get_bone_parent(_left_hand_idx)
	var cur_global: Quaternion = _bone_global_xf(_left_hand_idx).basis.orthonormalized().get_rotation_quaternion()
	var q_des: Quaternion = (global_transform.basis * LEFT_GRIP_BASIS).orthonormalized().get_rotation_quaternion()
	var q_world: Quaternion = (q_des * cur_global.inverse()).normalized()
	var parent_xf: Transform3D = skeleton.global_transform
	if parent_idx >= 0:
		parent_xf = _bone_global_xf(parent_idx)
	var q_parent: Quaternion = parent_xf.basis.orthonormalized().get_rotation_quaternion()
	var q_delta_local: Quaternion = (q_parent.inverse() * q_world * q_parent).normalized()
	var cur_local: Quaternion = skeleton.get_bone_pose(_left_hand_idx).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(_left_hand_idx, (q_delta_local * cur_local).normalized())


## (4b) FINGER CURL: curl every finger of both hands about the
## hand-local +X axis (fingers +Y, palm +Z). The trigger finger
## curls less (it rests near the trigger); the thumb wraps the back
## of the grip. Applied ABSOLUTE on top of the rest rotation — the
## clips never animate fingers, so rest IS the clip pose and the
## curl can never accumulate across frames.
func _apply_finger_curl() -> void:
	_curl_hand(_left_hand_idx, false)
	_curl_hand(_right_hand_idx, true)


func _curl_hand(hand_idx: int, is_trigger_hand: bool) -> void:
	if hand_idx < 0 or skeleton == null:
		return
	for finger in ["Index", "Middle", "Ring", "Pinky"]:
		var angles: Array = FINGER_CURL
		if is_trigger_hand and finger == "Index":
			angles = TRIGGER_FINGER_CURL
		_curl_finger(hand_idx, finger, angles)
	_curl_finger(hand_idx, "Thumb", THUMB_CURL)


## Curl one finger: joints are done proximal -> distal, and each
## joint's curl is measured in the HAND's space (after the earlier
## joints' curls), so the total fingertip curl is the sum of the
## three angles. The delta for a joint is the hand-space rotation
## conjugated into the joint's parent space, premultiplied onto the
## joint's REST rotation (absolute, never accumulated).
func _curl_finger(hand_idx: int, finger: String, angles: Array) -> void:
	var side := "Left" if hand_idx == _left_hand_idx else "Right"
	for j in range(3):
		var idx := skeleton.find_bone("mixamorig_%sHand%s%d" % [side, finger, j + 1])
		if idx < 0:
			continue
		var parent_xf := _bone_hand_parent_xf(hand_idx, idx)
		var q_parent: Quaternion = parent_xf.basis.orthonormalized().get_rotation_quaternion()
		var q_curl := Quaternion(Vector3.RIGHT, float(angles[j]))
		var q_delta: Quaternion = (q_parent.inverse() * q_curl * q_parent).normalized()
		var rest_rot: Quaternion = skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(idx, (q_delta * rest_rot).normalized())


## Transform from the hand bone to a descendant bone's PARENT,
## composed from CURRENT local poses (earlier joints' curls
## included). Identity when the bone's parent IS the hand bone.
func _bone_hand_parent_xf(hand_idx: int, idx: int) -> Transform3D:
	var parent_idx := skeleton.get_bone_parent(idx)
	var chain: Array[int] = []
	var p := parent_idx
	while p >= 0 and p != hand_idx:
		chain.push_front(p)
		p = skeleton.get_bone_parent(p)
	var xf := Transform3D.IDENTITY
	for b in chain:
		xf = xf * skeleton.get_bone_pose(b)
	return xf


## Global transform of a bone, composed manually from the CURRENT
## local poses (get_bone_pose). Manual composition matters: after
## set_bone_pose_* the skeleton's cached global poses are stale until
## the next internal update, but the local poses are the source of
## truth — so the IK always solves from fresh values.
func _bone_global_xf(idx: int) -> Transform3D:
	var chain: Array[int] = []
	var p := idx
	while p >= 0:
		chain.push_front(p)
		p = skeleton.get_bone_parent(p)
	var xf := skeleton.global_transform
	for b in chain:
		xf = xf * skeleton.get_bone_pose(b)
	return xf


## Global transform of a bone from its REST pose (lengths only).
func _bone_rest_global_xf(idx: int) -> Transform3D:
	var chain: Array[int] = []
	var p := idx
	while p >= 0:
		chain.push_front(p)
		p = skeleton.get_bone_parent(p)
	var xf := skeleton.global_transform
	for b in chain:
		xf = xf * skeleton.get_bone_rest(b)
	return xf


## Gun-root space (== this node's local space) -> global.
func _frame_to_global(p: Vector3) -> Vector3:
	return global_transform * p


## A bone origin in gun-root space (== this node's local space).
## Tests and probes use this to check the hands against the targets.
func get_bone_gun_position(bone_name: String) -> Vector3:
	var idx := skeleton.find_bone(bone_name)
	if idx < 0:
		return Vector3.ZERO
	return global_transform.affine_inverse() * _bone_global_xf(idx).origin


## A bone's orientation basis in gun-root space (for tests: the
## left hand's palm normal is basis.z, the finger direction basis.y).
func get_bone_gun_basis(bone_name: String) -> Basis:
	var idx := skeleton.find_bone(bone_name)
	if idx < 0:
		return Basis.IDENTITY
	return (global_transform.affine_inverse().basis * _bone_global_xf(idx).basis).orthonormalized()


## Current head-bone pose scale (0.001 once the collapse is applied).
func head_pose_scale() -> float:
	if _head_idx < 0:
		return 1.0
	return skeleton.get_bone_pose(_head_idx).basis.get_scale().x


## Current shoulder shifts in gun-root space (for tests).
func left_shoulder_shift() -> Vector3:
	return _left_shoulder_shift


func right_shoulder_shift() -> Vector3:
	return _right_shoulder_shift
