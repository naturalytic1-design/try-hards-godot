## CharacterAnimation — port of Unity Assets/Scripts/Animation/CharacterAnimation.cs
## (which ported wz-rust/src/avatar/mixamo.rs + hardpoints.rs).
##
## Godot mapping (research, Dec 3 2026 — all of it, per Patrick 20:08 WAT):
## - Narmo godot-animation skill: AnimationTree + StateMachine over a
##   BlendSpace1D (idle -> walk -> run driven by real speed). NEVER call
##   AnimationPlayer.play() while the tree is active; drive it with travel()
##   and blend_position, guarded so a parameter is only set when it changes
##   (cache invalidation stutters). Root motion avoided for locomotion —
##   scripted velocity is the control; mantle is a scripted climb
##   (Pose.MANTLE persists 0.5-0.65 s while the body interpolates up and
##   over — PlayerMovement._update_mantle) with the MantleShot OneShot
##   fired at the start and FADE_OUTed when the climb ends, like Jump/Slide
##   (BlendEngine.exit_request — ABORT cuts in one frame, diag4).
## - Finding 3 (layering): upper-body actions are OneShot nodes FILTERED to
##   Spine1 and above, so the legs keep walking while the arms act. glTF
##   pads every clip with every joint, so an unfiltered OneShot would snap
##   unlisted bones to RESET — filters define the layers. BoomerShooter's
##   player_arms_viewport.tscn is the proven wiring: OneShot input 0 = the
##   layer below, input 1 = the action clip, `filters` = the bone paths,
##   `request` = FIRE/FADE_OUT (ABORT cuts in one frame — BlendEngine).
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
## BLEND ENGINE (BUILD 10): scripts/blend_engine.gd owns the transition
## table (every fade/lerp/damp/xfade time), the 2D locomotion blend space
## layout, the damped blend parameters and the OneShot exit policy
## (FADE_OUT, never ABORT — diag4). This file is the wiring layer that
## applies the engine's decisions to the AnimationTree; the public drive
## API (setup / drive / drive_remote / drive_bot / play_fire / play_mantle
## / set_ads / current_blend) is STABLE. The additive layer is
## scripts/additive_driver.gd (SkeletonModifier3D: recoil kick + sway).
##
## Tree shape (root = StateMachine "Life"):
##   Alive (BlendTree): Locomotion (BlendSpace2D: x = strafe, y = forward)
##     -> TimeScale (step matching) -> AdsBlend (Blend2: hip <-> ADS
##     locomotion) -> CrouchBlend (Blend2: hip/ADS <-> crouch locomotion,
##     own TimeScale) -> FireShot (OneShot, upper-body filter) ->
##     ReloadShot (OneShot, upper-body filter) -> ... Swap/Knife/Grenade
##     (OneShot, upper-body) -> MantleShot (OneShot, FULL body) ->
##     JumpShot -> SlideShot -> DiveShot (OneShots, FULL body, outermost
##     so they override everything while active) -> output
##   Dead (Animation "trimmed/DeadTrimmed" — the "Dead" clip with its ~1.25 s
##   stand/rise preamble trimmed off, so the fall starts at once) —
##   full body, holds until travel("Alive").
##
## READABILITY (Anim stream, Dec 2026 — the owner said the animations
## were "meh" and he "didn't know if any were inserted"): the old
## BlendSpace topped out at Sprint 2.72 m/s while the game runs at walk
## 4.8 / sprint 5.5 / tac 7.0, so EVERY gait played a sprint clip at
## 1.76-2.57x speed — legs blurred, walk and run were indistinguishable.
## The BlendSpace now runs Idle 0 -> Walking 1.20 -> Running 2.34 ->
## Sprint 2.72 -> RunFast 3.86 -> extra/sprint 4.83, so walk plays at
## rate ~0.99 and tac sprint at ~1.45: a full, readable stride at every
## game speed. Crouch was also invisible (the crouch bot played an
## upright sprint clip at 3x rate); it now has its own CrouchBlend branch
## (Crouch Idle / Crouch Forward, hips 0.55 m vs 0.97 standing). The
## space is 2D since BUILD 10 (BlendEngine): forward speed on y, strafe
## speed on x (strafe clips at +/-1 m/s), so a strafing player plays the
## strafe clip instead of a forward run while moving sideways.
## Jump uses extra/jump (hips 0.54 -> 1.56 m — a real jump; the Cinevva
## "Jump" clip has frozen hips and is only a fallback). Slide uses the
## Cinevva "Slide" clip (hips 0.15-0.18 m the whole clip — a true low
## hold; extra/slide stands back up and is NOT used).
##
## REMOTE PLAYERS (Net stream): call drive_remote(speed_mps, state) every
## frame with the replicated speed + state (see RemoteState below). It is
## the single drive path — drive_bot() and the player drive() both feed
## into the same _apply_locomotion(), so a remote player who is running
## LOOKS like they are running on your screen.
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
var additive_driver: AdditiveDriver # BlendEngine additive layer (recoil + sway)
var _rig: Node # the instantiated rig scene root (its AnimationPlayer is a direct child)

var _bank := 0.0
var _prev_yaw := 0.0
var _has_ads := false
var _ads := false
var _ads_blend := 0.0 # current AdsBlend amount (lerped toward the target)
var _blend_vec := Vector2.ZERO # current Locomotion blend (damped toward the target by BlendEngine)
var _last_blend_vec := Vector2(-999.0, -999.0) # last blend vector written to the tree (guarded set)
var _has_fire := false
var _has_reload := false
var _has_reload_rifle := false
var _has_swap := false
var _has_knife := false
var _has_grenade := false
var _has_mantle := false
var _has_crouch := false
var _has_jump := false
var _has_slide := false
var _has_dive := false
var _crouch_blend := 0.0 # current CrouchBlend amount (lerped toward the target)
# Latches so a transient pose fires its OneShot exactly once per entry
# (drive() runs every physics frame; re-firing would restart the clip).
var _sliding := false
var _diving := false
var _airborne := false
var _mantling := false # MantleShot is fired by _try_mantle (it knows low/med); drive() only ABORTs it when the climb ends, so the clip never outlasts the 0.5-0.65 s climb
# Remote-player drive state (drive_remote): the last state we were fed, so
# one-shots fire once per entry and are ABORTed on exit.
var _remote_state := RemoteState.IDLE

## Remote-player state, fed by the Net stream once per frame. This is the
## contract: Net replicates (speed_mps, state) and calls
##   character_anim.drive_remote(speed_mps, RemoteState.MOVE)
## IDLE/MOVE differ only in speed (0 vs >0) — both are plain locomotion.
## JUMP/SLIDE/DIVE fire their OneShot once on entry and fade out on exit
## (BlendEngine.exit_request — FADE_OUT blends back over fadeout_time), so
## a remote jumper shows the jump for exactly as long as they are airborne.
## CROUCH/PRONE use the crouch branch (deep crouch, hips ~0.55 m).
## DEAD travels to the Dead state (fall + hold); any other state after
## DEAD travels back to Alive (respawn).
enum RemoteState { IDLE, MOVE, JUMP, SLIDE, CROUCH, PRONE, DIVE, DEAD }

# Crouch walk native (Cinevva "Crouch Forward", measured 0.50 m/s —
# docs/clip-speeds.md). The crouch TimeScale is capped at 2.0, NOT
# step-matched to 5.0: a 2.5 m/s crouch at rate 5 would scramble the legs
# at 5 steps/s. At rate 2.0 the feet slide a little against the ground,
# but the LOW BODY (hips 0.55 m) is what reads "crouching" at 15 m, and
# that stays unmistakable.
const CROUCH_WALK_NATIVE := 0.50
const CROUCH_RATE_MAX := 2.0
# Dead-clip trim (seconds): the Cinevva "Dead" clip spends its first
# ~1.25 s rising from a crouch to standing (hips 0.78 -> 0.98 m) and only
# starts falling at ~1.35 s (hips 0.72 at 1.43 s, 0.33 at 2.05 s). The
# trimmed clip starts at the standing stagger and falls at once.
const DEAD_TRIM_SECS := 1.25

# Locomotion blend points live in BlendEngine.LOCOMOTION_POINTS_2D (2D:
# x = strafe, y = forward, at the MEASURED clip natives —
# docs/clip-speeds.md). Blend position = the damped blend vector; the
# TimeScale rate uses the native at that vector (BlendEngine.
# blended_native_2d), so the planted foot never slides.
# READABILITY: the points MUST cover the real game speeds (walk 4.8 /
# sprint 5.5 / tac 7.0 m/s). The old list topped out at Sprint 2.72, so
# walk played a sprint clip at rate 1.76 and tac sprint at 2.57 — a leg
# blur, not a gait. RunFast (3.86) and extra/sprint (4.83, the fastest
# measured clip) extend the range: walk 4.8 now plays at rate ~0.99,
# sprint 5.5 at ~1.14, tac 7.0 at ~1.45. Walk vs sprint differ by cadence
# (same clip, 15% apart in speed) — that is the game speeds being close,
# not a blend bug; tac sprint is clearly faster than both.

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
const P_CROUCH_BLEND := "parameters/Alive/CrouchBlend/blend_amount"
const P_CROUCH_POS := "parameters/Alive/CrouchLocomotion/blend_position"
const P_CROUCH_TIMESCALE := "parameters/Alive/CrouchTimeScale/scale"
const P_FIRE_REQ := "parameters/Alive/FireShot/request"
const P_RELOAD_REQ := "parameters/Alive/ReloadShot/request"
const P_RELOAD_RIFLE_REQ := "parameters/Alive/ReloadRifleShot/request"
const P_SWAP_REQ := "parameters/Alive/SwapShot/request"
const P_KNIFE_REQ := "parameters/Alive/KnifeShot/request"
const P_GRENADE_REQ := "parameters/Alive/GrenadeShot/request"
const P_MANTLE_REQ := "parameters/Alive/MantleShot/request"
const P_JUMP_REQ := "parameters/Alive/JumpShot/request"
const P_SLIDE_REQ := "parameters/Alive/SlideShot/request"
const P_DIVE_REQ := "parameters/Alive/DiveShot/request"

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
	# Additive driver (BlendEngine layer: recoil kick + sway), same pattern.
	additive_driver = AdditiveDriver.new()
	additive_driver.name = "AdditiveDriver"
	skeleton.add_child(additive_driver)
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

	# Locomotion is a 2D blend space (BlendEngine.LOCOMOTION_POINTS_2D:
	# x = strafe, y = forward). INTERPOLATED (default): smooth gait
	# blending between points; out-of-hull positions hold the nearest
	# clip (diag5), so tac sprint (0, 7.0) and the strafe bot (4, 0)
	# play the top / strafe clip, not garbage. Every point's clip is
	# made LOOPING (BlendEngine.make_looping): the imports ship with
	# loop_mode NONE, and a non-looping locomotion clip holds its final
	# pose after one playthrough — frozen legs mid-run (diag11).
	var locomotion := AnimationNodeBlendSpace2D.new()
	for point in BlendEngine.LOCOMOTION_POINTS_2D:
		var anim_name: String = point[0]
		var pos: Vector2 = point[1]
		if anim_library_has(anim_name):
			# Review F4: pass the name as the 4th argument, or the
			# engine warns "No name provided, using safe index as
			# reference" on every tree build (setting it after the
			# add is too late — the warning fires at add time).
			_loop_clip(anim_name)
			locomotion.add_blend_point(_anim_node(anim_name), pos, -1, anim_name)
		else:
			push_warning("[TryHards] CharacterAnimation: missing locomotion clip: %s" % anim_name)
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
			_loop_clip(String(point[0]))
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

	# Crouch branch: a Blend2 that swaps the hip/ADS locomotion for the
	# crouch locomotion (Crouch Idle 0, Crouch Forward at its measured
	# native 0.50). It sits AFTER AdsBlend so crouch overrides ADS too
	# (there is no crouch-ADS clip). The crouch clips live in the default
	# library, so this branch is always built. Its own TimeScale node
	# plays the crouch walk at the capped rate (see CROUCH_RATE_MAX).
	var crouch_locomotion := AnimationNodeBlendSpace1D.new()
	_loop_clip("Crouch Idle")
	crouch_locomotion.add_blend_point(_anim_node("Crouch Idle"), 0.0, -1, "Crouch Idle")
	_loop_clip("Crouch Forward")
	crouch_locomotion.add_blend_point(_anim_node("Crouch Forward"), CROUCH_WALK_NATIVE, -1, "Crouch Forward")
	alive.add_node("CrouchLocomotion", crouch_locomotion)
	var crouch_time_scale := AnimationNodeTimeScale.new()
	alive.add_node("CrouchTimeScale", crouch_time_scale)
	alive.connect_node("CrouchTimeScale", 0, "CrouchLocomotion")
	var crouch_blend := AnimationNodeBlend2.new()
	alive.add_node("CrouchBlend", crouch_blend)
	alive.connect_node("CrouchBlend", 0, last_layer)
	alive.connect_node("CrouchBlend", 1, "CrouchTimeScale")
	last_layer = "CrouchBlend"
	_has_crouch = true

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
		fire_shot.fadein_time = BlendEngine.FADE_IN_ACTION
		fire_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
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
		reload_shot.fadein_time = BlendEngine.FADE_IN_RELOAD
		reload_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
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
		reload_rifle_shot.fadein_time = BlendEngine.FADE_IN_RELOAD
		reload_rifle_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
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
		action_shot.fadein_time = BlendEngine.FADE_IN_ACTION
		action_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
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
		mantle_shot.fadein_time = BlendEngine.FADE_IN_MANTLE
		mantle_shot.fadeout_time = BlendEngine.FADE_OUT_MANTLE
		alive.add_node("MantleShot", mantle_shot)
		alive.connect_node("MantleShot", 0, last_layer)
		alive.connect_node("MantleShot", 1, "Mantle")
		last_layer = "MantleShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no mantle clip on the rig — Mantle OneShot skipped")

	# Jump / Slide / Dive OneShots — FULL body, OUTERMOST in the chain
	# (added last, after MantleShot) so a jump/slide/dive overrides
	# everything below it while active, and blends back over fadeout
	# when faded out on landing / slide end (see _fadeout_jump and friends).
	# Clip picks are MEASURED (tools/probe_anim_clips.gd, Dec 2026):
	# - Jump: "extra/jump" (hips 0.54 -> 1.56 m, a real jump). The
	#   Cinevva "Jump" clip has FROZEN hips (0.97 m start to end) and is
	#   only a fallback — it reads as floating, not jumping.
	# - Slide: Cinevva "Slide" (hips 0.15-0.18 m for the whole clip — a
	#   true low hold). "extra/slide" stands back up (hips 1.01 at the
	#   end) and is NOT used.
	# - Dive: "extra/dive" only; if it is missing the DIVE pose falls
	#   back to the slide clip (play_dive).
	var jump_clip := ""
	if anim_library_has("extra/jump"):
		jump_clip = "extra/jump"
	elif anim_library_has("Jump"):
		jump_clip = "Jump"
	if jump_clip != "":
		_has_jump = true
		alive.add_node("Jump", _anim_node(jump_clip))
		var jump_shot := AnimationNodeOneShot.new()
		jump_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		jump_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("JumpShot", jump_shot)
		alive.connect_node("JumpShot", 0, last_layer)
		alive.connect_node("JumpShot", 1, "Jump")
		last_layer = "JumpShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no jump clip on the rig — Jump OneShot skipped")
	if anim_library_has("Slide"):
		_has_slide = true
		alive.add_node("Slide", _anim_node("Slide"))
		var slide_shot := AnimationNodeOneShot.new()
		slide_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		slide_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("SlideShot", slide_shot)
		alive.connect_node("SlideShot", 0, last_layer)
		alive.connect_node("SlideShot", 1, "Slide")
		last_layer = "SlideShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no slide clip on the rig — Slide OneShot skipped")
	if anim_library_has("extra/dive"):
		_has_dive = true
		alive.add_node("Dive", _anim_node("extra/dive"))
		var dive_shot := AnimationNodeOneShot.new()
		dive_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		dive_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("DiveShot", dive_shot)
		alive.connect_node("DiveShot", 0, last_layer)
		alive.connect_node("DiveShot", 1, "Dive")
		last_layer = "DiveShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no dive clip on the rig — Dive OneShot skipped (DIVE falls back to Slide)")

	alive.connect_node("output", 0, last_layer)

	# --- Life: StateMachine root (Alive holds, Dead holds) ---
	var life := AnimationNodeStateMachine.new()
	life.add_node("Alive", alive)
	if anim_library_has("Dead"):
		# Trim the stand/rise preamble off the death (see DEAD_TRIM_SECS)
		# and register the trimmed copy in its own "trimmed" library on
		# this rig's AnimationPlayer — the source clip is never modified,
		# and each rig instance gets its own library (the same pattern
		# as the "extra" / "weapon" libraries in setup()).
		var dead_anim: Animation = anim_player.get_animation("Dead")
		var trimmed: Animation = _trim_front(dead_anim, DEAD_TRIM_SECS)
		var trimmed_lib := AnimationLibrary.new()
		trimmed_lib.add_animation("DeadTrimmed", trimmed)
		anim_player.add_animation_library("trimmed", trimmed_lib)
		life.add_node("Dead", _anim_node("trimmed/DeadTrimmed"))
	else:
		push_warning("[TryHards] CharacterAnimation: no Dead clip — death will fall back to Alive/Idle")
		life.add_node("Dead", _anim_node("Idle"))
	var to_dead := AnimationNodeStateMachineTransition.new()
	to_dead.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	# IMMEDIATE, not AT_END: the old AT_END switch waited for the current
	# locomotion loop to finish (up to a full clip length) before the
	# fall even started — a shot bot kept walking for up to ~0.7 s.
	# Death must read at once; the 0.25 s crossfade covers the cut.
	to_dead.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	to_dead.xfade_time = BlendEngine.XFADE_DEATH
	life.add_transition("Alive", "Dead", to_dead)
	var to_alive := AnimationNodeStateMachineTransition.new()
	to_alive.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	# IMMEDIATE, like death: a respawn must read at once, not wait for
	# the dead clip to end. xfade 0.25 (BlendEngine) — the old default
	# 0.0 snapped the legs 72.8 deg in one frame on respawn (pop ratio
	# 145, baseline probe); the 0.25 s crossfade covers the cut, as it
	# already did for run->dead.
	to_alive.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	to_alive.xfade_time = BlendEngine.XFADE_RESPAWN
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

## Loop a clip used in a CONTINUOUS blend space (BlendEngine.
## make_looping). Runtime-only: it mutates the loaded Animation
## resource, not the file on disk.
func _loop_clip(clip_name: String) -> void:
	if anim_player == null:
		return
	var clip: Animation = anim_player.get_animation(clip_name)
	BlendEngine.make_looping(clip)

## Return a copy of `anim` with its first `cut_secs` seconds removed
## (all keys before the cut are dropped, later keys are re-timed to start
## at 0). Only position/rotation/scale tracks are re-timed — any other
## track type is copied unchanged. A track left with no keys after the
## cut contributes nothing (that bone was not moving in the kept part).
## Used for the death clip: its first ~1.25 s is a stand/rise, the fall
## only starts after it.
func _trim_front(anim: Animation, cut_secs: float) -> Animation:
	var out: Animation = anim.duplicate() as Animation
	out.length = maxf(0.1, anim.length - cut_secs)
	for t in range(out.get_track_count()):
		var type: int = out.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_SCALE_3D:
			continue
		var kept: Array = []
		for k in range(out.track_get_key_count(t)):
			var kt: float = out.track_get_key_time(t, k)
			if kt >= cut_secs:
				kept.append([kt - cut_secs, out.track_get_key_value(t, k)])
		for k in range(out.track_get_key_count(t) - 1, -1, -1):
			out.track_remove_key(t, k)
		for kv in kept:
			out.track_insert_key(t, float(kv[0]), kv[1])
	return out

func anim_library_has(clip_name: String) -> bool:
	if anim_player == null:
		return false
	return anim_player.has_animation(clip_name)

# (1D _blended_native removed in BUILD 10: the 2D native is
# BlendEngine.blended_native_2d — the blend vector's magnitude, floored
# at the first moving native and capped at the fastest point. On the
# forward axis it reproduces the old interpolation exactly.)

# --- Drive: called every physics frame from the owner (player or bot) ---
# Shared locomotion core: damped blend vector = move direction x real
# speed, TimeScale = step matching, crouch branch lerp. drive() (player,
# reads its own PlayerMovement) and drive_remote() (Net, fed speed +
# state + optional move direction) both call this, so local and remote
# characters animate identically.
func _apply_locomotion(speed: float, crouched: bool, ads: bool, move_dir: Vector2 = Vector2(0.0, 1.0), sway_target: float = 0.0) -> void:
	if anim_tree == null:
		return
	var dt: float = maxf(get_physics_process_delta_time(), 1.0 / 60.0)
	# Damped blend vector (BlendEngine): the target is the body-local
	# move direction scaled by the real speed — (strafe, forward) — and
	# the vector eases toward it instead of jumping, so a speed step
	# never pops the pose in one frame. A zero direction means "no
	# steering info" (remote default): fall back to pure forward.
	var dir: Vector2 = move_dir
	if dir.length() < 0.01:
		dir = Vector2(0.0, 1.0)
	var target_vec: Vector2 = dir.normalized() * speed
	_blend_vec = BlendEngine.damp_vector(_blend_vec, target_vec, dt)
	if (_blend_vec - _last_blend_vec).length() > 0.01:
		anim_tree.set(P_BLEND, _blend_vec)
		_last_blend_vec = _blend_vec
	# Step matching: rate = ground speed / native speed of the clip the
	# BlendSpace is actually playing. The native is the damped blend
	# vector's magnitude (BlendEngine.blended_native_2d): with the
	# extended points (RunFast 3.86, extra/sprint 4.83) the native at
	# 4.8 m/s is ~4.79, so walk plays at rate ~0.99 — a full readable
	# stride, not a blur. The rate uses the TARGET speed over the DAMPED
	# native, so the planted foot never slides even while the blend is
	# still easing toward a step; STEP_RATE_MAX bounds the transient.
	var native: float = BlendEngine.blended_native_2d(_blend_vec)
	var hip_rate: float = clampf(speed / native, GameConfig.STEP_RATE_MIN, GameConfig.STEP_RATE_MAX)
	var step_rate: float = hip_rate
	if _has_ads:
		# ADS blend lerps toward 1 (aiming) or 0 (hip) at ~8/s; the ADS
		# blend position already encodes the speed (the ads_idle/ads_walk
		# mix has ground speed = blend position), so the ADS rate is 1.0
		# and the step rate blends between the hip rate and 1.0. The ADS
		# branch is 1D (forward only): its position is the FORWARD
		# component of the blend vector, clamped to the ads_walk native.
		var target_blend := 1.0 if ads else 0.0
		_ads_blend = move_toward(_ads_blend, target_blend, BlendEngine.ADS_LERP_RATE * dt)
		_set_guarded(P_ADS_BLEND, _ads_blend)
		_set_guarded(P_ADS_BLEND_POS, clampf(_blend_vec.y, 0.0, 0.79))
		step_rate = lerpf(hip_rate, 1.0, _ads_blend)
	_set_guarded(P_TIMESCALE, step_rate)

	# Crouch branch: lerp toward 1 (crouched / prone) or 0 at ~10/s, so
	# the body lowers over ~0.1 s like the eye height does. The crouch
	# blend position is the speed clamped to the crouch native (0.50) —
	# above it the branch is fully on the crouch-walk clip — and the
	# crouch TimeScale is capped at CROUCH_RATE_MAX (see the const).
	if _has_crouch:
		var crouch_target := 1.0 if crouched else 0.0
		_crouch_blend = move_toward(_crouch_blend, crouch_target, BlendEngine.CROUCH_LERP_RATE * dt)
		_set_guarded(P_CROUCH_BLEND, _crouch_blend)
		_set_guarded(P_CROUCH_POS, clampf(speed, 0.0, CROUCH_WALK_NATIVE))
		var crouch_rate := 1.0
		if crouched:
			crouch_rate = clampf(speed / CROUCH_WALK_NATIVE, GameConfig.STEP_RATE_MIN, CROUCH_RATE_MAX)
		_set_guarded(P_CROUCH_TIMESCALE, crouch_rate)

	# Additive layer: recoil kick + sway, ticked every frame by the
	# driver (deterministic decay/damping — see AdditiveDriver).
	if additive_driver != null:
		additive_driver.set_sway(sway_target)
		additive_driver.tick(dt)

func drive(movement: PlayerMovement) -> void:
	if anim_tree == null:
		return
	var speed: float = movement.speed
	var pose: int = movement.current_pose
	# CROUCH and PRONE share the crouch branch: there is no prone-loop
	# clip in the library (only the stand_to_prone / crouch_to_prone
	# transitions), and the deep crouch is the closest low pose.
	var crouched: bool = pose == PlayerMovement.Pose.CROUCH or pose == PlayerMovement.Pose.PRONE
	# Body-local move direction for the 2D blend space (x = strafe,
	# y = forward): the real horizontal velocity in body space, so the
	# blend follows where the body actually goes — including slides and
	# knockback, not just the stick.
	var vel_local: Vector3 = movement.transform.basis.inverse() * Vector3(movement.velocity.x, 0.0, movement.velocity.z)
	var move_dir := Vector2(vel_local.x, -vel_local.z)
	# Turn rate + lateral velocity (banking lean + additive sway share
	# these inputs; computed once, before the locomotion core).
	var yaw: float = movement.rotation.y
	var turn_rate: float = wrapf(yaw - _prev_yaw, -PI, PI) / maxf(get_physics_process_delta_time(), 0.001)
	_prev_yaw = yaw
	var lateral: float = Vector3(movement.velocity.x, 0.0, movement.velocity.z).dot(movement.transform.basis.x)
	var sway_target: float = clampf(-turn_rate * BlendEngine.SWAY_TURN_GAIN, -BlendEngine.SWAY_MAX, BlendEngine.SWAY_MAX)
	_apply_locomotion(speed, crouched, _ads, move_dir, sway_target)

	# Transient poses fire their full-body OneShot once per entry and
	# FADE OUT on exit, so the clip lasts exactly as long as the pose does
	# (a jump clip is 1.93 s but airtime is ~0.7 s — without the fadeout
	# the character would keep "jumping" a second after landing).
	if pose == PlayerMovement.Pose.MANTLE:
		_mantling = true # the OneShot was already fired by _try_mantle (low/med); just latch it
	else:
		if _mantling:
			_fadeout_mantle()
		_mantling = false
	if pose == PlayerMovement.Pose.SLIDE:
		if not _sliding:
			play_slide()
		_sliding = true
	else:
		if _sliding:
			_fadeout_slide()
		_sliding = false
	if pose == PlayerMovement.Pose.DIVE:
		if not _diving:
			play_dive()
		_diving = true
	else:
		if _diving:
			_fadeout_dive()
		_diving = false
	if movement.is_on_floor():
		if _airborne:
			_fadeout_jump()
		_airborne = false
	else:
		if not _airborne and movement.velocity.y > 0.5:
			play_jump()
		_airborne = true

	# Banking lean: roll into turns + strafes, capped, smoothed.
	var target: float = clampf(-turn_rate * GameConfig.BANK_TURN_GAIN + lateral * GameConfig.BANK_STRAFE_GAIN, -GameConfig.BANK_MAX, GameConfig.BANK_MAX)
	_bank = move_toward(_bank, target, GameConfig.BANK_SMOOTH * get_physics_process_delta_time())
	rotation = Vector3(0.0, 0.0, _bank)

## Remote-player drive — THE Net contract. Call once per frame with the
## replicated speed (m/s, horizontal) and state (RemoteState). It is the
## only function Net needs: it sets the blend, the step rate, the crouch
## branch, the jump/slide/dive one-shots and death/respawn, through the
## same _apply_locomotion() the local player uses — so what you see on
## your screen is what the remote player is actually doing.
##   drive_remote(0.0, RemoteState.IDLE)     — standing still
##   drive_remote(4.8, RemoteState.MOVE)     — walking (Warzone walk)
##   drive_remote(5.5, RemoteState.MOVE)     — sprinting
##   drive_remote(7.0, RemoteState.MOVE)     — tac sprint
##   drive_remote(2.5, RemoteState.CROUCH)   — crouch-walking
##   drive_remote(6.6, RemoteState.SLIDE)    — sliding
##   drive_remote(5.0, RemoteState.JUMP)     — airborne (call with MOVE on landing)
##   drive_remote(0.0, RemoteState.DEAD)     — dead (fall + hold)
##   drive_remote(0.0, RemoteState.IDLE)     — respawned (any non-DEAD state
##                                             after DEAD travels back to Alive)
## `ads` is optional: pass true while the remote player is aiming and the
## ADS locomotion branch blends in like the local player's.
## `move_dir` is optional (default pure forward): the remote player's
## body-local move direction (x = strafe, y = forward), so a strafing
## remote plays the strafe clip in the 2D space instead of a forward run.
## The Net stream does not replicate direction yet (packets carry pos/yaw/
## pitch only) — until it does, remotes default to forward. Sway is 0.0
## for remotes for the same reason (no turn rate in the packet).
func drive_remote(speed: float, state: int, ads: bool = false, move_dir: Vector2 = Vector2(0.0, 1.0)) -> void:
	if anim_tree == null:
		return
	if state == RemoteState.DEAD:
		# Latch: travel once, then hold — re-travelling every frame
		# would restart the fall.
		if _remote_state != RemoteState.DEAD:
			play_death()
		_remote_state = RemoteState.DEAD
		return
	if _remote_state == RemoteState.DEAD:
		play_respawn()
	# One-shot fadeouts on state exit (the matching fire is on entry, below).
	if _remote_state == RemoteState.JUMP and state != RemoteState.JUMP:
		_fadeout_jump()
	elif _remote_state == RemoteState.SLIDE and state != RemoteState.SLIDE:
		_fadeout_slide()
	elif _remote_state == RemoteState.DIVE and state != RemoteState.DIVE:
		_fadeout_dive()
	var crouched: bool = state == RemoteState.CROUCH or state == RemoteState.PRONE
	_apply_locomotion(speed, crouched, ads, move_dir)
	# One-shot fires on state entry only.
	if state == RemoteState.JUMP and _remote_state != RemoteState.JUMP:
		play_jump()
	elif state == RemoteState.SLIDE and _remote_state != RemoteState.SLIDE:
		play_slide()
	elif state == RemoteState.DIVE and _remote_state != RemoteState.DIVE:
		play_dive()
	_remote_state = state

func drive_bot(bot: BotController) -> void:
	if anim_tree == null:
		return
	# Bots have no jump/slide in their fixed patterns; the crouch bot
	# uses the crouch branch, every other live bot is plain locomotion.
	# The STRAFE bot moves sideways (velocity along body x) — its
	# body-local velocity feeds the 2D space, so it plays the strafe
	# clip instead of a forward run while moving sideways.
	var state: int = RemoteState.MOVE
	if bot.health <= 0.0:
		state = RemoteState.DEAD
	elif bot.pattern == BotController.BotPattern.CROUCH:
		state = RemoteState.CROUCH
	var speed: float = bot.bot_speed if bot.health > 0.0 else 0.0
	var vel_local: Vector3 = bot.global_transform.basis.inverse() * Vector3(bot.velocity.x, 0.0, bot.velocity.z)
	drive_remote(speed, state, false, Vector2(vel_local.x, -vel_local.z))

func _set_guarded(param: String, value: float) -> void:
	var current: Variant = anim_tree.get(param)
	if current == null or absf(float(current) - value) > 0.001:
		anim_tree.set(param, value)

# --- One-shot triggers (OneShot request = FIRE; BoomerShooter pattern) ---
func play_fire() -> void:
	if _has_fire:
		anim_tree.set(P_FIRE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	# Additive recoil kick on the body (Spine1 pitch-back) — the FireShot
	# clip animates the arms; this is the torso accent, and it is what a
	# remote player's body shows when they fire (the viewmodel is local).
	if additive_driver != null:
		additive_driver.kick()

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

func play_jump() -> void:
	if _has_jump:
		anim_tree.set(P_JUMP_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_slide() -> void:
	if _has_slide:
		anim_tree.set(P_SLIDE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_dive() -> void:
	if _has_dive:
		anim_tree.set(P_DIVE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_slide:
		# No dive clip on the rig: the low slide pose is the closest
		# distinct shape for a superman dive.
		anim_tree.set(P_SLIDE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

# FADE_OUT blends a OneShot back over its fadeout_time — without this
# the 1.93 s jump clip would keep playing a second after a 0.7 s jump
# lands, and the 2.0 s slide clip would outlast a 1.2 s slide. ABORT was
# used here before BUILD 10, but it CUTS in one frame (diag4: slide hips
# 0.169 -> 1.022 m in a single frame); FADE_OUT is the only request that
# blends the exit. BlendEngine.exit_request() owns the choice.
func _fadeout_mantle() -> void:
	if _has_mantle:
		anim_tree.set(P_MANTLE_REQ, BlendEngine.exit_request())

func _fadeout_jump() -> void:
	if _has_jump:
		anim_tree.set(P_JUMP_REQ, BlendEngine.exit_request())

func _fadeout_slide() -> void:
	if _has_slide:
		anim_tree.set(P_SLIDE_REQ, BlendEngine.exit_request())

func _fadeout_dive() -> void:
	if _has_dive:
		anim_tree.set(P_DIVE_REQ, BlendEngine.exit_request())
	elif _has_slide:
		anim_tree.set(P_SLIDE_REQ, BlendEngine.exit_request())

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
	# Blend MAGNITUDE (m/s) — the damped blend vector's length, so
	# existing callers/tests keep working (idle 0, walk 4.8, tac 7.0).
	# Use current_blend_vector() for the 2D value (strafe + forward).
	return _blend_vec.length()

func current_blend_vector() -> Vector2:
	return _blend_vec

## Runtime state for verification: crouch branch amount (1 = fully
## crouched), hip step rate (1.0 = the clip plays at its native speed),
## and whether the Life machine is holding Dead.
func current_crouch_blend() -> float:
	return _tree_param_float(P_CROUCH_BLEND)

func current_step_rate() -> float:
	return _tree_param_float(P_TIMESCALE)

## Read a float AnimationTree parameter, or -1.0 when it does not exist.
## D-02: the readers used to do float(anim_tree.get(...)) directly — once
## the tree failed to build (D-01) the path returned null and float(null)
## errored on EVERY tick that read it. A missing path now reads as the
## same -1.0 sentinel the null-tree case already returned, so a broken
## tree is observable (state "no-tree"/"no-playback", blend -1) instead
## of a per-tick error storm.
func _tree_param_float(param: String) -> float:
	if anim_tree == null:
		return -1.0
	var value: Variant = anim_tree.get(param)
	if value == null:
		return -1.0
	return float(value)

func is_dead() -> bool:
	return current_tree_state() == "Dead"
