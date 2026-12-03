## CharacterAnimation — port of Unity Assets/Scripts/Animation/CharacterAnimation.cs
## (which ported wz-rust/src/avatar/mixamo.rs + hardpoints.rs).
##
## Godot mapping (research, Dec 3 2026 — all of it, per Patrick 20:08 WAT):
## - Narmo godot-animation skill: AnimationTree + StateMachine over a
##   BlendSpace1D (idle -> walk -> run driven by real speed). NEVER call
##   AnimationPlayer.play() while the tree is active; drive it with travel()
##   and blend_position, guarded so a parameter is only set when it changes
##   (cache invalidation stutters). Root motion avoided for locomotion —
##   scripted velocity is the control; mantle is a scripted one-shot.
## - Finding 3 (layering): upper-body actions are OneShot nodes FILTERED to
##   Spine1 and above, so the legs keep walking while the arms act. glTF
##   pads every clip with every joint, so an unfiltered OneShot would snap
##   unlisted bones to RESET — filters define the layers. BoomerShooter's
##   player_arms_viewport.tscn is the proven wiring: OneShot input 0 = the
##   layer below, input 1 = the action clip, `filters` = the bone paths,
##   `request` = FIRE/ABORT.
## - Death is a StateMachine state (nested machine — zalldd
##   nested_state_machine.gd), NOT a OneShot: a OneShot blends back to
##   locomotion, a dead bot must HOLD the dead pose. Alive -> Dead and
##   Dead -> Alive are travel() transitions, no auto_advance.
## - Clip selection by (weapon class, stance, direction, speed), same as Unity.
## - Banking lean: the root rolls into turns (cap ~12.6 deg).
## - Step matching: clip rate = ground speed / native speed, clamped 0.5-2.0.
## - CODM playbook: layered controllers (LowerBody + UpperBody + Weapon),
##   clips organised by moment x weapon x stance.
##
## Tree shape (root = StateMachine "Life"):
##   Alive (BlendTree): Locomotion (BlendSpace1D) -> TimeScale (step matching)
##     -> FireShot (OneShot, upper-body filter) -> ReloadShot (OneShot,
##     upper-body filter) -> MantleShot (OneShot, FULL body) -> output
##   Dead (Animation "Dead") — full body, holds until travel("Alive").
##
## CLIP SOURCES (merged into one AnimationLibrary by tools/merge_animations.gd):
## - character-cinevva-wz-adjusted.glb (44 clips): locomotion + slide + crouch
##   + jump + pistol aim/reload. Sprint = Cinevva Sprint, lean ~21 deg.
## - character-mixamo-full16.glb (16 clips): strafe L/R, dodges, mantle base.
## KNOWN GAPS (do not claim fixed): no rifle ADS/reload/grenade/knife clips
## (pistol only). The weapon-clips GLB uses a different (Blender .L/.R)
## skeleton, so its clips need a BoneMap retarget — a build-stage stretch,
## not a prototype blocker. Weapon actions are procedural until then
## (viewmodel kick, muzzle flash, HUD feedback). The Fire OneShot is only
## built when a real fire clip exists on the rig — the player is first
## person, so the body fire clip is invisible in the prototype anyway.
class_name CharacterAnimation
extends Node3D

signal animation_ready

var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var twist_driver: TwistDriver
var _rig: Node # the instantiated rig scene root (its AnimationPlayer is a direct child)

var _bank := 0.0
var _prev_yaw := 0.0
var _has_ads := false
var _ads := false
var _ads_blend := 0.0 # current AdsBlend amount (lerped toward the target)
var _last_blend := -1.0
var _last_speed := -1.0
var _has_fire := false
var _has_reload := false
var _has_reload_rifle := false
var _has_swap := false
var _has_knife := false
var _has_grenade := false
var _has_mantle := false

# Locomotion blend points: animation name -> ground speed (m/s).
# MEASURED clip speeds (tools/measure_clip_speeds.py, docs/clip-speeds.md):
# the clips are in-place, so each point is the clip's true ground speed
# (step length x cadence). Blend position = real speed; the TimeScale rate
# uses the INTERPOLATED native of the blended clip (see _blended_native),
# so the planted foot never slides.
const LOCOMOTION_POINTS := [
	["Idle", 0.0],
	["Walking", 1.20],
	["Running", 2.34],
	["Sprint", 2.72],
]

# ADS locomotion (Depth 1): the weapon library's aim clips as a second
# 1D blend — ads_idle at 0, ads_walk at its measured native 0.79 m/s
# (the Cinevva "Walk Forward (ADS)" clip measured 0.79; the weapon
# ads_walk is the same action). ads_strafe is NOT here: it needs a 2D
# blend (strafe direction), and the extra library's ads_walk_fl/fr
# diagonals overlap it — pick one set before building that branch.
# weapon/tac_sprint is also NOT here: its ground speed was never
# measured (the clip-speeds tool measured the Cinevva/full16 clips).
const ADS_POINTS := [
	["weapon/ads_idle", 0.0],
	["weapon/ads_walk", 0.79],
]

# Parameter paths inside the nested BlendTree (root StateMachine -> Alive state).
const P_BLEND := "parameters/Alive/Locomotion/blend_position"
const P_ADS_BLEND := "parameters/Alive/AdsBlend/blend_amount"
const P_ADS_BLEND_POS := "parameters/Alive/AdsLocomotion/blend_position"
const P_TIMESCALE := "parameters/Alive/TimeScale/scale"
const P_FIRE_REQ := "parameters/Alive/FireShot/request"
const P_RELOAD_REQ := "parameters/Alive/ReloadShot/request"
const P_RELOAD_RIFLE_REQ := "parameters/Alive/ReloadRifleShot/request"
const P_SWAP_REQ := "parameters/Alive/SwapShot/request"
const P_KNIFE_REQ := "parameters/Alive/KnifeShot/request"
const P_GRENADE_REQ := "parameters/Alive/GrenadeShot/request"
const P_MANTLE_REQ := "parameters/Alive/MantleShot/request"

func setup(rig_scene: PackedScene, extra_library: AnimationLibrary = null, weapon_library: AnimationLibrary = null) -> void:
	# Instantiate the rig (Skeleton3D + meshes + its own AnimationPlayer
	# holding the GLB's clips) under this node.
	var rig: Node = rig_scene.instantiate()
	add_child(rig)
	_rig = rig
	skeleton = _find_skeleton(rig)
	if skeleton == null:
		push_error("[TryHards] CharacterAnimation: no Skeleton3D in rig scene")
		return
	anim_player = _find_anim_player(rig)
	if anim_player == null:
		push_error("[TryHards] CharacterAnimation: no AnimationPlayer in rig scene")
		return
	if extra_library != null:
		anim_player.add_animation_library("extra", extra_library)
	if weapon_library != null:
		anim_player.add_animation_library("weapon", weapon_library)
	# Twist driver runs after the animation, every frame.
	twist_driver = TwistDriver.new()
	twist_driver.name = "TwistDriver"
	skeleton.add_child(twist_driver)
	_build_tree()
	animation_ready.emit()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_anim_player(child)
		if found != null:
			return found
	return null

## Upper-body filter: every bone at-or-below Spine1's subtree (Spine1,
## Spine2, Neck, Head, shoulders, arms, hands, fingers, weapon + twist
## bones). Derived from the real hierarchy, not a hardcoded name list, so
## it survives the 72-joint rig's extra bones.
func _upper_body_filters() -> PackedStringArray:
	var paths := PackedStringArray()
	if skeleton == null or anim_player == null or anim_player.owner == null:
		return paths
	var root_path: String = anim_player.owner.get_path_to(skeleton)
	var spine1 := -1
	for i in range(skeleton.get_bone_count()):
		if skeleton.get_bone_name(i).ends_with("Spine1"):
			spine1 = i
			break
	if spine1 == -1:
		push_warning("[TryHards] CharacterAnimation: no Spine1 bone — upper-body filter falls back to name matching")
		for i in range(skeleton.get_bone_count()):
			var n: String = skeleton.get_bone_name(i)
			if "Spine1" in n or "Spine2" in n or "Neck" in n or "Head" in n or "Shoulder" in n or "Arm" in n or "Hand" in n or "Finger" in n or "Thumb" in n or "Weapon" in n or "Twist" in n:
				paths.append(root_path + ":" + n)
		return paths
	# All descendants of Spine1 (children, grandchildren, ...) are upper body.
	for i in range(skeleton.get_bone_count()):
		var p := i
		while p != -1:
			if p == spine1:
				paths.append(root_path + ":" + skeleton.get_bone_name(i))
				break
			p = skeleton.get_bone_parent(p)
	return paths

func _build_tree() -> void:
	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	add_child(anim_tree)
	# The AnimationPlayer is a direct child of the rig root, so the path
	# from the tree (a sibling of the rig) is stable whether this driver
	# lives on the player (in the tree) or on a bot template (packed, not
	# yet in the tree — get_path_to() fails there, this does not).
	if _rig != null and anim_player != null and anim_player.get_parent() == _rig:
		anim_tree.anim_player = NodePath("../" + _rig.name + "/AnimationPlayer")
	elif is_inside_tree():
		anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	else:
		push_error("[TryHards] CharacterAnimation: cannot resolve AnimationPlayer path (rig structure unexpected)")

	# --- Alive layer: BlendTree with the OneShot chain ---
	var alive := AnimationNodeBlendTree.new()

	var locomotion := AnimationNodeBlendSpace1D.new()
	for point in LOCOMOTION_POINTS:
		var anim_name: String = point[0]
		if anim_library_has(anim_name):
			# Review F4: pass the name as the 4th argument, or the
			# engine warns "No name provided, using safe index as
			# reference" on every tree build (setting it after the
			# add is too late — the warning fires at add time).
			locomotion.add_blend_point(_anim_node(anim_name), point[1], -1, anim_name)
		else:
			push_warning("[TryHards] CharacterAnimation: missing locomotion clip: %s" % anim_name)
	# INTERPOLATED (default): smooth gait blending between points.
	alive.add_node("Locomotion", locomotion)

	var time_scale := AnimationNodeTimeScale.new()
	alive.add_node("TimeScale", time_scale)
	alive.connect_node("TimeScale", 0, "Locomotion")

	# ADS branch (Depth 1): a Blend2 that swaps the hip locomotion for
	# the aim locomotion. Input 0 = hip (TimeScale), input 1 = ADS.
	# Built only when both ADS clips exist; otherwise the chain starts
	# at TimeScale exactly as before (bots never ADS, so their trees
	# carry the node but never leave blend 0).
	var last_layer := "TimeScale"
	var ads_ready := true
	for point in ADS_POINTS:
		if not anim_library_has(String(point[0])):
			ads_ready = false
	if ads_ready:
		_has_ads = true
		var ads_locomotion := AnimationNodeBlendSpace1D.new()
		for point in ADS_POINTS:
			ads_locomotion.add_blend_point(_anim_node(String(point[0])), float(point[1]), -1, String(point[0])) # Review F4: name the point at add time (see above).
		alive.add_node("AdsLocomotion", ads_locomotion)
		var ads_blend := AnimationNodeBlend2.new()
		alive.add_node("AdsBlend", ads_blend)
		alive.connect_node("AdsBlend", 0, "TimeScale")
		alive.connect_node("AdsBlend", 1, "AdsLocomotion")
		last_layer = "AdsBlend"

	var upper_filters: PackedStringArray = _upper_body_filters()
	if upper_filters.is_empty():
		push_warning("[TryHards] CharacterAnimation: upper-body filter empty — OneShots will be full-body (glTF padding trap)")

	# Fire OneShot — the rifle clip is "weapon/hipfire" (retargeted weapon
	# library); "Pistol Fire" is in NO source GLB, kept only as a fallback.
	var fire_clip := ""
	if anim_library_has("weapon/hipfire"):
		fire_clip = "weapon/hipfire"
	elif anim_library_has("Pistol Fire"):
		fire_clip = "Pistol Fire"
	if fire_clip != "":
		_has_fire = true
		alive.add_node("Fire", _anim_node(fire_clip))
		var fire_shot := AnimationNodeOneShot.new()
		fire_shot.fadein_time = 0.08
		fire_shot.fadeout_time = 0.15
		fire_shot.filter_enabled = true
		fire_shot.filters = upper_filters
		alive.add_node("FireShot", fire_shot)
		alive.connect_node("FireShot", 0, last_layer)
		alive.connect_node("FireShot", 1, "Fire")
		last_layer = "FireShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no fire clip on the rig — Fire OneShot skipped (viewmodel carries fire feedback)")

	# Reload OneShot — Cinevva "Pistol Reload" exists.
	if anim_library_has("Pistol Reload"):
		_has_reload = true
		alive.add_node("Reload", _anim_node("Pistol Reload"))
		var reload_shot := AnimationNodeOneShot.new()
		reload_shot.fadein_time = 0.1
		reload_shot.fadeout_time = 0.15
		reload_shot.filter_enabled = true
		reload_shot.filters = upper_filters
		alive.add_node("ReloadShot", reload_shot)
		alive.connect_node("ReloadShot", 0, last_layer)
		alive.connect_node("ReloadShot", 1, "Reload")
		last_layer = "ReloadShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no reload clip on the rig — Reload OneShot skipped")

	# Rifle Reload OneShot — "weapon/reload" (AK/MP5). Same chain position
	# as the pistol reload; play_reload(is_rifle) picks which one fires.
	if anim_library_has("weapon/reload"):
		_has_reload_rifle = true
		alive.add_node("ReloadRifle", _anim_node("weapon/reload"))
		var reload_rifle_shot := AnimationNodeOneShot.new()
		reload_rifle_shot.fadein_time = 0.1
		reload_rifle_shot.fadeout_time = 0.15
		reload_rifle_shot.filter_enabled = true
		reload_rifle_shot.filters = upper_filters
		alive.add_node("ReloadRifleShot", reload_rifle_shot)
		alive.connect_node("ReloadRifleShot", 0, last_layer)
		alive.connect_node("ReloadRifleShot", 1, "ReloadRifle")
		last_layer = "ReloadRifleShot"

	# Swap / Knife / Grenade OneShots — the weapon library's one-shot
	# action clips, all upper-body filtered like fire/reload.
	var action_clips := {
		"Swap": "weapon/weapon_swap",
		"Knife": "weapon/knife_swing",
		"Grenade": "weapon/grenade_throw",
	}
	for action_name in action_clips:
		var clip: String = action_clips[action_name]
		if not anim_library_has(clip):
			continue
		match action_name:
			"Swap":
				_has_swap = true
			"Knife":
				_has_knife = true
			"Grenade":
				_has_grenade = true
		alive.add_node(action_name, _anim_node(clip))
		var action_shot := AnimationNodeOneShot.new()
		action_shot.fadein_time = 0.08
		action_shot.fadeout_time = 0.15
		action_shot.filter_enabled = true
		action_shot.filters = upper_filters
		var shot_name: String = str(action_name) + "Shot"
		alive.add_node(shot_name, action_shot)
		alive.connect_node(shot_name, 0, last_layer)
		alive.connect_node(shot_name, 1, action_name)
		last_layer = shot_name

	# Mantle OneShot — FULL body (the whole body climbs), no filter.
	# Round-5 F2: the clip lives in the "extra" library (attached as
	# "extra" in setup), so its name is "extra/mantle" — the bare
	# "mantle" only checks the default library (the rig GLB, which
	# has Climb clips but no bare "mantle"), so has_animation returned
	# false, _has_mantle stayed false, and play_mantle() was a no-op
	# on every run ("no mantle clip on the rig" twice per run) — the
	# player teleported onto ledges with no climb animation at all.
	# Same namespaced form the weapon clips already use (weapon/hipfire).
	if anim_library_has("extra/mantle"):
		_has_mantle = true
		alive.add_node("Mantle", _anim_node("extra/mantle"))
		var mantle_shot := AnimationNodeOneShot.new()
		mantle_shot.fadein_time = 0.1
		mantle_shot.fadeout_time = 0.2
		alive.add_node("MantleShot", mantle_shot)
		alive.connect_node("MantleShot", 0, last_layer)
		alive.connect_node("MantleShot", 1, "Mantle")
		last_layer = "MantleShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no mantle clip on the rig — Mantle OneShot skipped")

	alive.connect_node("output", 0, last_layer)

	# --- Life: StateMachine root (Alive holds, Dead holds) ---
	var life := AnimationNodeStateMachine.new()
	life.add_node("Alive", alive)
	if anim_library_has("Dead"):
		life.add_node("Dead", _anim_node("Dead"))
	else:
		push_warning("[TryHards] CharacterAnimation: no Dead clip — death will fall back to Alive/Idle")
		life.add_node("Dead", _anim_node("Idle"))
	var to_dead := AnimationNodeStateMachineTransition.new()
	to_dead.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	to_dead.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	life.add_transition("Alive", "Dead", to_dead)
	var to_alive := AnimationNodeStateMachineTransition.new()
	to_alive.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	life.add_transition("Dead", "Alive", to_alive)
	# Entry: Godot 4 state machines have NO start_node property or
	# set_start_node() method (verified against the 4.7.2 binary) — the
	# built-in "Start" pseudo-state is the entry point, and an
	# unconditional transition from Start SHOULD be taken on activation.
	# It is not, in the real game: run6 proved tree=Start at t=2..8 with
	# ADVANCE_MODE_AUTO (and ENABLED sat in Start too, per the earlier
	# probe) — a Start pseudo-state plays no animation, so AUTO waits
	# forever for an end that never comes. The Start transition is kept
	# as documentation, but entry is by explicit travel("Alive") below,
	# the same manual trigger Alive<->Dead already use.
	var from_start := AnimationNodeStateMachineTransition.new()
	from_start.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	life.add_transition("Start", "Alive", from_start)

	anim_tree.tree_root = life
	anim_tree.active = true
	# Manual entry: travel() always works, the Start transition does not.
	_travel("Alive")

func _anim_node(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node

func anim_library_has(clip_name: String) -> bool:
	if anim_player == null:
		return false
	return anim_player.has_animation(clip_name)

# Effective native speed of the clip the BlendSpace is playing at `speed`:
# linear interpolation between the blend points (Idle 0 excluded — below
# the first moving point the native is that point's speed; above the last
# point it is the last point's speed). The points ARE the clip natives, so
# the interpolation matches the blend weights exactly.
func _blended_native(speed: float) -> float:
	var pts: Array = LOCOMOTION_POINTS
	var first_moving: float = float(pts[1][1])
	if speed <= first_moving:
		return first_moving
	for i in range(1, pts.size() - 1):
		var lo: float = float(pts[i][1])
		var hi: float = float(pts[i + 1][1])
		if speed <= hi:
			var t: float = (speed - lo) / maxf(hi - lo, 0.001)
			return lerpf(lo, hi, t)
	return float(pts[pts.size() - 1][1])

# --- Drive: called every physics frame from the owner (player or bot) ---
func drive(movement: PlayerMovement) -> void:
	if anim_tree == null:
		return
	var speed: float = movement.speed
	# Step matching: rate = ground speed / native speed of the clip the
	# BlendSpace is actually playing. The native is INTERPOLATED between
	# the blend points (same weights as the blend), because the band
	# native and the blended clip disagreed through most of the walk band
	# (docs/clip-speeds.md: walk band at 4.8 m/s plays Sprint at 2.72,
	# not Walking at 1.20 — a band native of 1.20 would demand rate 4.0
	# and the feet would blur). Crouch is not in the BlendSpace, so it
	# keeps its own native.
	var native: float = GameConfig.NATIVE_CROUCH_WALK if movement.current_pose == PlayerMovement.Pose.CROUCH else _blended_native(speed)
	var hip_rate: float = clampf(speed / native, GameConfig.STEP_RATE_MIN, GameConfig.STEP_RATE_MAX)
	var step_rate: float = hip_rate
	if _has_ads:
		# ADS blend lerps toward 1 (aiming) or 0 (hip) at ~8/s; the ADS
		# blend position already encodes the speed (the ads_idle/ads_walk
		# mix has ground speed = blend position), so the ADS rate is 1.0
		# and the step rate blends between the hip rate and 1.0.
		var target_blend := 1.0 if _ads else 0.0
		_ads_blend = move_toward(_ads_blend, target_blend, 8.0 * get_physics_process_delta_time())
		_set_guarded(P_ADS_BLEND, _ads_blend)
		_set_guarded(P_ADS_BLEND_POS, clampf(speed, 0.0, 0.79))
		step_rate = lerpf(hip_rate, 1.0, _ads_blend)
	_set_guarded(P_TIMESCALE, step_rate)

	# Locomotion blend position = real speed (guarded: only set on change).
	if absf(speed - _last_speed) > 0.05:
		anim_tree.set(P_BLEND, speed)
		_last_speed = speed

	# Banking lean: roll into turns + strafes, capped, smoothed.
	var yaw: float = movement.rotation.y
	var turn_rate: float = wrapf(yaw - _prev_yaw, -PI, PI) / maxf(get_physics_process_delta_time(), 0.001)
	_prev_yaw = yaw
	var lateral: float = Vector3(movement.velocity.x, 0.0, movement.velocity.z).dot(movement.transform.basis.x)
	var target: float = clampf(-turn_rate * GameConfig.BANK_TURN_GAIN + lateral * GameConfig.BANK_STRAFE_GAIN, -GameConfig.BANK_MAX, GameConfig.BANK_MAX)
	_bank = move_toward(_bank, target, GameConfig.BANK_SMOOTH * get_physics_process_delta_time())
	rotation = Vector3(0.0, 0.0, _bank)

func drive_bot(bot: BotController) -> void:
	if anim_tree == null:
		return
	var speed: float = bot.bot_speed if bot.health > 0.0 else 0.0
	if absf(speed - _last_speed) > 0.05:
		anim_tree.set(P_BLEND, speed)
		_last_speed = speed

func _set_guarded(param: String, value: float) -> void:
	var current: Variant = anim_tree.get(param)
	if current == null or absf(float(current) - value) > 0.001:
		anim_tree.set(param, value)

# --- One-shot triggers (OneShot request = FIRE; BoomerShooter pattern) ---
func play_fire() -> void:
	if _has_fire:
		anim_tree.set(P_FIRE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_reload(is_rifle: bool = false) -> void:
	# Rifle (AK/MP5) reloads play the weapon-library clip; the pistol
	# (Glock) keeps Cinevva's "Pistol Reload". Falls back to whichever
	# reload exists if the other is missing.
	if is_rifle and _has_reload_rifle:
		anim_tree.set(P_RELOAD_RIFLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_reload:
		anim_tree.set(P_RELOAD_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_reload_rifle:
		anim_tree.set(P_RELOAD_RIFLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_swap() -> void:
	if _has_swap:
		anim_tree.set(P_SWAP_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_knife() -> void:
	if _has_knife:
		anim_tree.set(P_KNIFE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_grenade() -> void:
	if _has_grenade:
		anim_tree.set(P_GRENADE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_death() -> void:
	_travel("Dead")

func play_respawn() -> void:
	_travel("Alive")

func play_mantle(tall: bool) -> void:
	if _has_mantle:
		anim_tree.set(P_MANTLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func set_ads(on: bool) -> void:
	_ads = on

func _travel(state_name: String) -> void:
	if anim_tree == null:
		return
	var playback: AnimationNodeStateMachinePlayback = anim_tree.get("parameters/playback")
	if playback != null:
		playback.travel(state_name)

## Runtime state for verification (the demo TICK prints this): which Life
## state the tree is in, and the locomotion blend position. Proves the
## Start→Alive transition fired — a tree stuck in Start reads "Start".
func current_tree_state() -> String:
	if anim_tree == null:
		return "no-tree"
	var playback: AnimationNodeStateMachinePlayback = anim_tree.get("parameters/playback")
	if playback == null:
		return "no-playback"
	return playback.get_current_node()

func current_blend() -> float:
	if anim_tree == null:
		return -1.0
	return float(anim_tree.get(P_BLEND))
