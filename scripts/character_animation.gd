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
##   locomotion, a dead bot must HOLD the dead pose. Alive -> Dead is a
##   travel() transition; Dead -> Alive is NEVER travelled directly
##   (BUILD 11, Stream J: the lying <-> standing crossfade melts the
##   body) — respawn travels Dead -> Respawn (LayToIdle get-up clip)
##   and Respawn -> Alive auto-advances when the clip ends.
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
## ENGINE-SPEC §3 LAYERS (Step 2) — how this tree maps to the spec,
## and the documented deviation: the spec's Layer A is a locomotion
## StateMachine (LOCOMOTION/SPRINT/TAC_SPRINT/SLIDE/PRONE/AIR/LAND/
## MANTLE states); this tree is a BlendTree (BlendSpace2D locomotion
## + Blend2 ADS/crouch/prone branches + full-body transient OneShots
## for slide/jump/dive/mantle/prone-entry/ladder). The behaviours and
## cross-fade times match the spec table (BlendEngine); the SHAPE
## differs because the BlendTree form is measured pop-free
## (test_blend_engine) and rebuilding it as a state machine would
## re-risk every transition for no behaviour gain. Layer B (upper
## body, spine-up filter): ADS blend + Fire/Reload/RifleReload/Swap/
## Knife/Grenade OneShots — rifle clips retargeted to UAL in
## assets/characters/rifle_library_ual.res (tools/
## retarget_weapon_ual.gd); fire fade 0.04 s + additive recoil.
## Layer C (procedural): AdditiveDriver pitch aim-offset over 3 spine
## bones + lean roll + hit flinch, HandIKDriver hands-to-Grip/
## Foregrip (left IK off during reload/inspect, 0.1 s blend back).
## The VIEWMODEL deliberately does NOT use this tree: the approved
## SMG-direct rig plays its own clips via AnimationPlayer (Patrick's
## order) — documented deviation, poses are data in
## resources/viewmodel_pose_table.tres (§5).
##
## Tree shape (root = StateMachine "Life"):
##   Alive (BlendTree): Locomotion (BlendSpace2D: x = strafe, y = forward)
##     -> TimeScale (step matching) -> AdsBlend (Blend2: hip <-> ADS
##     locomotion) -> CrouchBlend (Blend2: hip/ADS <-> crouch locomotion,
##     own TimeScale) -> ProneBlend (Blend2: hip/crouch <-> held lying
##     pose, pronefix/ProneHold) -> FireShot (OneShot, upper-body filter) ->
##     ReloadShot (OneShot, upper-body filter) -> ... Swap/Knife/Grenade
##     (OneShot, upper-body) -> MantleShot (OneShot, FULL body) ->
##     JumpShot -> SlideShot -> DiveShot -> ProneEntryShot / ProneExitShot
##     (OneShots, FULL body, outermost so a prone transition overrides
##     everything while it plays) -> output
##   Dead (Animation "trimmed/DeadTrimmed" — the UAL "Death01" clip;
##   no stand/rise preamble on UAL, so the trim is 0.0 and the fall
##   starts at once) — full body, holds until travel("Respawn").
##   Respawn (Animation "extra/LayToIdle" — the get-up clip, lying ->
##   standing) — plays once on respawn, then auto-advances to Alive.
##   There is NO direct Dead -> Alive transition: a lying <-> standing
##   crossfade melts the body (BUILD 11, Stream J).
##
## READABILITY (Anim stream, Dec 2026 — the owner said the animations
## were "meh" and he "didn't know if any were inserted"): the old
## BlendSpace topped out at Sprint 2.72 m/s while the game runs at walk
## 4.8 / sprint 5.5 / tac 7.0, so EVERY gait played a sprint clip at
## 1.76-2.57x speed — legs blurred, walk and run were indistinguishable.
## The UAL BlendSpace runs Idle 0 -> Walk 0.92 -> Jog_Fwd 2.49 ->
## Sprint 3.01 (measured natives, docs/clip-speeds.md §UAL), so tac
## sprint plays the Sprint clip at 2.33x — the 2.32x sprint read at PvP
## distance is a Stage 3 check. Strafe is the retargeted Mixamo clips
## at ±1.39 m/s (BUILD 11, Stage 2). Crouch has its own CrouchBlend
## branch (Crouch_Idle / Crouch_Fwd, pelvis 0.47-0.52 m vs 0.87-0.92
## standing), and prone has its own ProneBlend branch (held LayToIdle
## first frame, pelvis 0.04 m — a real flat lie, not the crouch branch).
## The space is 2D since BUILD 10 (BlendEngine): forward speed on y,
## strafe speed on x.
## Jump uses extra/Jump (the UAL airborne hold; the scripted jump provides
## the height — UAL is in-place, so the clip holds the tucked pose while
## the body rises). Slide uses the profile hold clip (Cinevva "Slide",
## hips 0.15-0.18 m; UAL "Slide", pelvis 0.048 m — both true low holds;
## extra/slide stands back up and is NOT used). The slide is 3-phase
## (Start -> Hold -> Exit) with a grip-pose right arm and a rifle prop;
## see _build_slide_fix_clips. The driver is rig-profiled (Cinevva
## 72-joint vs UAL 65-joint) — _detect_rig_profile — so the slide
## survives the rig swap. Prone has its own branch since Stage 3
## (reversed LayToIdle entry + held lying pose — see
## _build_prone_clips); it replaces the crouch branch for PRONE.
##
## REMOTE PLAYERS (Net stream): call drive_remote(speed_mps, state) every
## frame with the replicated speed + state (see RemoteState below). It is
## the single drive path — drive_bot() and the player drive() both feed
## into the same _apply_locomotion(), so a remote player who is running
## LOOKS like they are running on your screen.
##
## CLIP SOURCES (merged into one AnimationLibrary by tools/build_ual_library.gd):
## - character-ual-standard.glb (UAL1, 43 clips): locomotion (Idle, Walk,
##   Jog_Fwd, Sprint, Crouch_Fwd/Idle, Jump_Start/Loop/Land), Death01,
##   Pistol_* (aim/reload/shoot). - character-ual2-standard.glb (UAL2,
##   43 clips, same 65-joint skeleton): Slide_Start/Loop/Exit,
##   ClimbUp_1m (mantle), LayToIdle (lying — a GET-UP clip: lying to
##   standing; prone entry plays it reversed, Stage 3), NinjaJump_*.
## Combined library: the "extra" prefix of the shared container
## (assets/characters/shared_ual_libraries.res; 85 unique —
## A_TPose is in both GLBs). The old Cinevva/Mixamo libraries
## (extra_library.tres, weapon_library.tres) are RETIRED as the base:
## their clips are on a different skeleton and cannot play on the UAL rig.
## KNOWN GAPS (do not claim fixed): no rifle ADS/reload/grenade/knife
## clips (pistol only); strafe L/R are retargeted Mixamo clips
## (landed Stage 2, ±1.39 m/s); no standing backward clip; no dive clip
## (nobody fakes a dive); no prone-crawl clip (no source in
## Mixamo/Cinevva — hand-key or new source, Stage 2/3). Weapon actions
## are procedural until the retargets land (viewmodel kick, muzzle
## flash, HUD feedback). The Fire
## OneShot is only built when a real fire clip exists on the rig — the
## player is first person, so the body fire clip is invisible in the
## prototype anyway. The UAL Jump loop held its arms WIDE (hands
## ±0.67 m — the jumping-jack read); Stage 3 pulls both arms to the
## pistol-aim weapon hold (see _build_jump_fix_clips — the grip-pose
## overwrite, not a slerp: the aim hands sit 0.10 m apart, both
## forward at chest height).
class_name CharacterAnimation
extends Node3D

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

signal animation_ready

## Derived-clip libraries (slidefix/pronefix/jumpfix/aimfix) are
## pure functions of the source clips + rig profile: the grip-pose
## CCD solves inside them cost seconds of setup on a slow CPU and
## were re-run for the player, the bot template AND every packed
## bot spawn (pack() drops runtime libraries, _ready rebuilt
## them). Build each once per profile, share the AnimationLibrary
## resource across AnimationPlayers — playback never mutates an
## Animation, and every mutation in the builders happens before
## the library is cached.
static var _derived_lib_cache: Dictionary = {}
static var perf_derived_lib_builds := 0
static var perf_derived_lib_hits := 0

## Baked derived libraries (Patrick 2026-12-17 loading screen):
## tools/bake_derived_libs.gd saves each grip-pose CCD result into
## the derived shared container (mech-animlib consolidation) at
## build time, so startup loads them instead of solving per-key
## CCD on the phone. Runtime solve stays as fallback if a baked
## key is missing/stale-named.
func _derived_lib(key: String) -> AnimationLibrary:
	var lib: AnimationLibrary = _derived_lib_cache.get(key, null)
	if lib != null:
		perf_derived_lib_hits += 1
		return lib
	lib = SharedAnimLibraries.derived_library(key)
	if lib != null and not lib.get_animation_list().is_empty():
		_derived_lib_cache[key] = lib
		perf_derived_lib_hits += 1
		return lib
	return null

func _store_derived_lib(key: String, lib: AnimationLibrary) -> void:
	_derived_lib_cache[key] = lib
	perf_derived_lib_builds += 1

func _attach_derived_lib(name: String, lib: AnimationLibrary) -> void:
	if anim_player.has_animation_library(name):
		anim_player.remove_animation_library(name)
	anim_player.add_animation_library(name, lib)

var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var twist_driver: TwistDriver
var additive_driver: AdditiveDriver # BlendEngine additive layer (recoil + sway + Layer C pitch/lean/flinch)
var hand_ik_driver: HandIKDriver # §3 Layer C hands IK (Grip/Foregrip markers)
var foot_ik_driver: FootIKDriver # ground-plant layer (anim-stack tune 2026-12-17)
var _rig: Node # the instantiated rig scene root (its AnimationPlayer is a direct child)

var _bank := 0.0
var _bank_vel := 0.0 # bank spring velocity (anim-stack tune)
var _mesh_yaw := 0.0 # smoothed body facing (pivot/slide/dive)
var _mesh_yaw_init := false
var _remote_yaw_offset := 0.0 # smoothed slide/dive facing offset (remote/bot)
var _prev_yaw := 0.0 # last drive() camera yaw (turn rate / banking)
var _has_prev_yaw := false # first drive() must not spike the turn rate
var _has_ads := false
var _ads := false
var _ads_blend := 0.0 # current AdsBlend amount (lerped toward the target)
var _ads_2d := false # AdsLocomotion is BlendSpace2D (Basic Shooter aim locomotion)
var _blend_vec := Vector2.ZERO # current Locomotion blend (motion-matched by BlendEngine)
var _last_blend_vec := Vector2(-999.0, -999.0) # last blend vector written to the tree (guarded set)
var _prev_target_vec := Vector2.ZERO # last frame target (trajectory accel estimate)
var _target_accel := Vector2.ZERO # smoothed velocity-vector accel (motion matching)
var _has_fire := false
var _has_reload := false
var _has_reload_rifle := false
var _has_swap := false
var _has_knife := false
var _has_grenade := false
var _has_mantle := false
var _has_fresh_mantle := false
var _last_mantle_clip := "" # "fresh"/"climbup" (tests)
var _has_crouch := false
var _has_jump := false
var _has_slide := false
var _has_dive := false
var _has_ladder := false
var _has_tac := false # tac_sprint clip present (BlendSpace point at 7.0)
var _ladder := false # latch: ladder OneShot fired once per climb
var _tac_blend := 0.0 # TacBlend amount (lerped, BlendEngine.TAC_BLEND_RATE)
var _dead_latch := false
## Death variants (Patrick 2026-12-19): one Death01 clip existed;
## fall direction now follows the killing blow (front/back/left/
## right/headshot) as a procedural rig tilt over the clip.
var death_variant := ""
var _death_tilt := Vector3.ZERO # target rig rotation offset, deg
var _death_tilt_cur := Vector3.ZERO
var _rig_base_rot := Vector3.ZERO
var _rig_base_captured := false
var _inspecting := false # left-hand IK off while inspecting (§3)
var _reload_hold_t := 0.0 # >0 while a reload action runs (IK + fadeout)
var _swap_hold_t := 0.0
var _knife_hold_t := 0.0
var _grenade_hold_t := 0.0
var _grip_marker: Marker3D = null
var _foregrip_marker: Marker3D = null
var _muzzle_marker: Marker3D = null # §6: remote flash/tracer origin
var _has_ladder_down := false
var _ladder_dir := 0 # current ladder playback direction -1/0/+1
var _crouch_blend := 0.0 # current CrouchBlend amount (lerped toward the target)
var _prone_blend := 0.0 # current ProneBlend amount (lerped toward the target)
var _prone := false # latch: true while the pose is PRONE (entry/exit OneShots fire once per transition)
var _has_prone := false # true when the pronefix clips exist on this rig
var _prone_entry_len := 0.0 # LayToIdle length (the entry is the reversed clip, same length)
var _has_respawn := false # true when the Respawn (get-up clip) state exists in the Life machine
# Latches so a transient pose fires its OneShot exactly once per entry
# (drive() runs every physics frame; re-firing would restart the clip).
var _diving := false
var _airborne := false
var _mantling := false # MantleShot is fired by _try_mantle (it knows low/med); drive() only ABORTs it when the climb ends, so the clip never outlasts the 0.5-0.65 s climb
# Slide phase machine (BUILD 11, Stream C): the slide is three clips
# from one chain — Start (drop-in) -> Hold -> Exit (push-up cancel)
# — not one frozen hold. Phases advance on _update_slide_phases();
# the timer uses physics delta, or the manual step the showcase sets
# (its tree advances 1/20 s per captured frame).
enum SlidePhase { NONE, START, HOLD, EXIT }
var _slide_phase: int = SlidePhase.NONE
var _slide_phase_time := 0.0
var _manual_step := -1.0
# Slide clip names actually used (the "slidefix" copies when the arm
# fix builds, else the authored clips). Lengths are read off the clips.
var _slide_clip := "Slide"
var _slide_start_clip := "Slide Start"
var _slide_exit_clip := "Slide Exit"
var _has_slide_start := false
var _has_slide_exit := false
var _slide_start_len := 0.0
var _slide_exit_len := 0.0
# Jump clip actually used (the "jumpfix" copy when the arm fix builds,
# else the authored clip). The authored UAL Jump loop holds its arms
# WIDE (hands ±0.67 m — the jumping-jack read); the fix pulls both
# arms to the pistol-aim weapon hold (see _build_jump_fix_clips).
var _jump_clip := "extra/Jump"
# Rig profile (BUILD 11, Stream C): the driver runs on either the
# retiring 72-joint Cinevva rig or the 65-joint UAL skeleton (Unreal-
# style names, CC0). Detected from the skeleton at setup(); the slide
# fix, the rifle prop and the upper-body filter all read the profile,
# so the slide state machine is identical on both rigs and the slide
# survives the rig swap without a rewrite. Stream B owns the swap;
# this profile is the slide's half of it.
enum RigProfile { CINEVVA, UAL }
var _rig_profile: int = RigProfile.CINEVVA
# Profile values (set by _detect_rig_profile): authored slide clip
# names, the grip-source clip(s) tried in order, the right-arm chain
# the fix overwrites, the prop bone, and the spine bone for filters.
var _prof_slide_start := "Slide Start"
var _prof_slide_hold := "Slide"
var _prof_slide_exit := "Slide Exit"
var _prof_grip_sources: Array = ["weapon/ads_idle"]
var _prof_arm_bones: Array = ["mixamorig_RightShoulder", "mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand"]
var _prof_prop_bone := "mixamorig_RightWeapon"
var _prof_spine_bone := "Spine1"
# Profile prop rotation (see _build_rifle_prop). UAL: a 180 deg ROLL
# about the barrel axis (0, 0, PI) — NOT a pitch. Measured 2026-12-07
# (Stream H, out/probe_h_hand_orient.gd): the pistol-aim grip holds
# the hand with the fingers pointing DOWN and the palm inward, so a
# correctly-held gun has its barrel on the hand's -Y side (opposite
# the fingers) — but the Quaternius model puts its barrel on the
# hand's +Y side, 0.22 m BELOW the wrist: the rifle hung upside-down
# in the hand (grip pointing up, magazine up, barrel below the hands).
# The Z-roll puts the barrel/sights above the hand and the magazine
# below, exactly like a pistol in the same grip. It does NOT move the
# muzzle direction (a roll about +Z preserves +Z), so Stream G's
# muzzle fix is unaffected. A PITCH rotation still cannot level the
# muzzle (measured 2026-12-06, probe_prop_calc.gd: levelling needs a
# ~114 deg rotation in the hand, which misaligns the grip) — the
# muzzle is levelled by the hand-keyed wrist fix instead (Stream G,
# apply_muzzle_fix — per-key hand rotations). A 0.5 rad pitch was
# tried and reverted — it only moved the muzzle sideways (-0.43, 0.78,
# -0.46) and perturbed the run rifle.
# Cinevva: untuned (ZERO) — the retiring rig's prop was never
# visually tuned.
var _prof_prop_rotation := Vector3.ZERO
# Third-person rifle prop (BUILD 11, Stream C): the CC0 Quaternius
# rifle on the profile's prop bone, so the slide reads with a weapon
# in hand at PvP distance. Persistent on the rig — operators always
# hold their rifle; the slide fix makes the right hand grip it while
# sliding. UAL gets dedicated hand_l_wep/hand_r_wep bones (below),
# so the prop rides hand_r_wep, never the finger/wrist chain itself.
var _rifle_prop: BoneAttachment3D = null
var _left_weapon_socket: BoneAttachment3D = null
## Dedicated weapon-attach bones (MoCap Online guide idea, Patrick
## 2026-12-17): hand_l_wep/hand_r_wep are identity-rest children of
## hand_l/hand_r added at runtime to the UAL skeleton. UAL65 bones,
## fingers, grips and HandIK chains are untouched (appended indices,
## no skin weights); the gun sockets to hand_r_wep so future clips
## can key weapon placement without fighting wrist/finger tracks,
## and hand_l_wep is the support-hand socket (mag/left props).
const WEAPON_BONE_L := "hand_l_wep"
const WEAPON_BONE_R := "hand_r_wep"
# TPS weapon placement fix (Patrick 2026-12-13): WeaponGripOffset
# Node3D between the hand BoneAttachment3D and the rifle mesh.
# Locomotion clips swing the right hand (idle low one-hand, strafe
# cant, reload diagonal), so a fixed prop rotation left the gun
# vertical/diagonal in third person. The offset pivots AT the grip
# origin (palm contact unchanged) and arc-rotates the muzzle toward
# a per-state desired carry direction, blended by state strength.
var _weapon_grip_offset: Node3D = null
var _grip_corr_q := Quaternion.IDENTITY
var _finger_curl := {} # bone idx -> Quaternion (AimFixed grip fingers)
var _finger_curl_ready := false
var _grip_desired_dir := Vector3(0.05, -0.28, 1.0).normalized()
var _grip_strength := 0.9
# Per-weapon TPS models (TpsWeaponHold): the generic rifle prop is
# the fallback until set_tps_weapon() names a gun; then that gun's
# own model (CAR-15/AK/D9/1911) shows, with its measured
# Foregrip/Muzzle marker positions driving the left-hand IK.
const TPS_HOLD := preload("res://scripts/tps_weapon_hold.gd")
var _tps_weapon_id := ""
var _tps_models := {} # profile_id -> Node3D under WeaponGripOffset
## Weapon camo (BO6 wave 3): finish worn by THIS body's TPS gun.
## Only the local player's body gets a non-matte id (main wires it
## from the loadout); bots/remotes stay matte — no fake progression.
var _tps_camo_id := WeaponCamo.DEFAULT_ID
# Shared TPS gun PackedScenes (Patrick 2026-12-17 swap stutter):
# every body used to ResourceLoader.load the GLB on first swap to
# that gun; the scene resource is immutable, cache it once.
static var _tps_scene_cache: Dictionary = {} # path -> PackedScene
static var _tps_merged_cache: Dictionary = {} # profile -> ArrayMesh
var _fore_marker_pos := FOREGRIP_MARKER_POS
var _fore_contact_pos := FOREGRIP_MARKER_POS # measured palm contact (hand space)
var _muzzle_marker_pos := MUZZLE_MARKER_POS
var _fire_pose_t := 0.0 # >0 just after play_fire (trigger-pull fingers)
var _finger_dt := 1.0 / 60.0 # last drive dt, for finger pose blending
var _finger_angles := {} # bone idx -> float (current curl, rad)
var _finger_rest := {} # bone idx -> Quaternion (rest rotation)
var _finger_meta: Dictionary = {} # bone idx -> [side, group, joint-1]
var _finger_pose_name := "idle"
var _pistol_push := 0.0 # 0..1 pistol ADS arm extension blend
var _fore_scale := 1.0 # idle: support hand slides rearward (reach)
const RIFLE_PROP_PATH := "res://assets/weapons/rifle-quaternius-zombie.glb"
const RIFLE_PROP_SCALE := 0.5 # native mesh is 1.82 m long -> 0.91 m rifle
# Prop offset seating the PISTOL GRIP on the hand origin (Patrick
# 2026-12-13, watched frames: rifle read tiny, both hands clustered
# on the receiver/magazine, left hand never on the handguard).
# Measured mesh (side profile): pistol grip centre native
# (0, 0.22, -0.25), handguard centre (0, 0.42, 0.50), stock z -0.89,
# muzzle z 0.93. With the UAL roll (0,0,PI) a mesh point p lands at
# offset + (-s*p.x, -s*p.y, s*p.z), so offset (0, s*0.22, s*0.25)
# puts the grip at the hand, handguard 0.375 m ahead of it (real
# two-hand spread, was 0.22 m), stock 0.32 m behind, muzzle 0.59 m
# ahead. Previous offset (0, 0.17, 0.08) at scale 0.45 seated the
# receiver on the hands instead.
var _rifle_prop_offset := Vector3(0.0, 0.11, 0.125)
# All UAL libraries below live as named prefixes in the shared
# container (scripts/shared_anim_libraries.gd, mech-animlib):
# extra/rifle/kevin/shooter/cinevva/authored/wz/wzfull/fresh.
# UAL merged animation library (Stream B, tools/build_ual_library.gd):
# 85 clips from UAL1 + UAL2 (A_TPose deduped). The driver adds it as
# the "extra" library on the UAL rig — that is where the slide's grip
# source (Pistol_Aim_Neutral, a UAL1 clip) lives, and where the
# locomotion clips live. The rig's OWN (imported) library holds the
# UAL2 slide clips under their imported names (Slide_Start / Slide /
# Slide_Exit); the merged library keeps the raw GLTF names
# (Slide_Loop), so the slide fix reads the plain names, not extra/.
# Retargeted rifle/climb/dive clips on the UAL skeleton (Step 2,
# tools/retarget_weapon_ual.gd from weapon_library + extra_library).
# Loaded as the "rifle" library on the UAL rig; Layer B OneShots and
# the ladder/dive/tac feeds read it. Provenance: SOURCES.md.
# Kevin Iglesias Human Soldier Animations FREE (royalty-free commercial,
# attribution appreciated — CREDITS.md), retargeted to UAL by
# tools/retarget_kevin_ual.gd. Loaded as the "kevin" library: rifle
# aim/shoot/reload OneShots + ADS hold, military idle, run/strafe legs,
# and the upper-body weapon-hold layer (HoldBlend) that keeps both
# hands on the gun in idle/tac/strafe where UAL clips swing arms free.
var _has_kevin := false
# Basic Shooter Pack (Mixamo, royalty-free commercial, no raw
# redistribution — source FBXs stay local/gitignored), retargeted to
# UAL by tools/retarget_basic_shooter_ual.gd. Loaded as "shooter":
# ONE clip family for locomotion (walk/run/strafe/back all rifle-in-
# hand) replaces the UAL+Kevin mix whose pose/phase mismatch read
# glitchy in game (Patrick 2026-12-13), plus aim idle, fire, grenade
# toss and hit reaction. Turn/jump/reload clips banked in library.
var _has_shooter := false
# Rig overhaul (Patrick go-ahead 2026-12-15): Cinevva retargets
# (tools/retarget_cinevva_ual.gd) + authored prone-crawl/sprint-stop
# (tools/author_prone_sprintstop.gd), loaded as "cinevva"/"authored"
# shared libraries; derived fixes (recentered crouch diagonals,
# +Z prone hold/entry/exit, grip-fixed jump start/land) are built
# once into the cached "rigfix" library (also attached as
# (prone clips live in rigfix; the old pronefix builder is the
# missing-library fallback only).
# WZ pack (Patrick 2026-12-16): authored gap clips
# (tools/author_wz_clips.gd) loaded as "wz"; timings/fades/priority
# from scripts/wz_animation_profile.gd via BlendEngine.
# WZ authored pack (Patrick 2026-12-16): six keyframed clips
# (WZ_Sprint_Enter 0.60 s, WZ_Sprint_Stop[/Left/Right] 0.52 s,
# WZ_Run_Pivot_Left/Right 0.44 s; 195 tracks = 65 bones x T/R/S)
# built by tools/build_wz_animation_library.gd from
# character-ual-wz-animations.glb. Merged INTO the "wz" library
# alongside the gap clips above (never replacing them); the
# sprint enter/stop OneShots prefer these at timescale 1.0 with
# 0.60/0.52 s timers, falling back to cinevva/authored.
const WZ_AUTHORED_SPRINT_ENTER_SECS := 0.60
const WZ_AUTHORED_SPRINT_STOP_SECS := 0.52
const WZ_AUTHORED_RUN_PIVOT_SECS := 0.44
# WZ full-body expansion (Patrick 2026-12-16): 44 generated clips +
# 42 aliases banked in wz_fullbody_library_ual.res; only the
# visual-QA-passing wired subset loads at runtime
# (wz_fullbody_wired_ual.res, built by
# tools/build_wz_fullbody_library.gd): run diagonals (manifest
# gap), sprint-forward diagonals (omni-sprint; tactical sprint
# stays forward-only on its own branch), slide cancel.
# BlendSpace harvest (Worker 8/10, 2026-12-20): key 8-dir samples
# duplicated out of the WZ full-body bank + fresh gaits into ONE
# consolidated library (tools/build_blendspace_library.gd; bank and
# fresh sources untouched, nothing deleted). Folded into the shared
# container as prefix "bs8" (triage-close-bs8, 2026-12-21 — it had
# landed loose as blendspace_library_ual.res after the mech-animlib
# consolidation); grip-fixed copies are the baked derived
# "bs8fix|1" library (runtime solve in _build_bs8_fix_clips stays
# as fallback). Wiring: walk diagonals in Locomotion, sprint fwd
# hemisphere + L/R in SprintLocomotion (fresh fwd anchor), crouch
# 8-dir in CrouchLocomotion (fresh fwd), slide 8-dir in
# SlideLocomotion (fresh fwd/centre), lean via BlendSpace1D -> Add2
# with per-bone spine-chain filters. Backward sprint samples are
# harvested but deliberately unwired (tac forward-only invariant).
const BS8_WALK_DIAG_COMPONENT := 0.62 # walk native 0.87 / sqrt(2)
const BS8_SPRINT_SIDE_NATIVE := 2.96 # = FRESH_SPRINT_NATIVE ring radius
const BS8_FIX_CLIPS := ["WZ_Walk_Diagonal_Fwd_Left",
	"WZ_Walk_Diagonal_Fwd_Right", "WZ_Walk_Diagonal_Back_Left",
	"WZ_Walk_Diagonal_Back_Right",
	"WZ_Sprint_Diagonal_Fwd_Left", "WZ_Sprint_Diagonal_Fwd_Right",
	"WZ_Sprint_Left", "WZ_Sprint_Right",
	"WZ_Crouch_Forward", "WZ_Crouch_Diagonal_Forward_Left",
	"WZ_Crouch_Diagonal_Forward_Right", "WZ_Crouch_Left",
	"WZ_Crouch_Right", "WZ_Crouch_Diagonal_Back_Left",
	"WZ_Crouch_Diagonal_Back_Right", "WZ_Crouch_Backward",
	"WZ_Slide_Loop", "WZ_Slide_Forward_Left",
	"WZ_Slide_Forward_Right", "WZ_Slide_Left", "WZ_Slide_Right",
	"WZ_Slide_Backward_Left", "WZ_Slide_Backward_Right",
	"WZ_Slide_Backward"]
static var _bs8_lib_cache: AnimationLibrary = null
static var perf_bs8_lib_loads := 0
# Fresh base set (Patrick 2026-12-20): Blender-keyed jump clips,
# neutral low-ready, approved jump-in-place first. Loaded as
# "fresh"; replaces the UAL jump chain when present. Upper-body
# overrides (hip-fire/ADS/reload) stay separate layers.
const FRESH_JUMP_RUN_SPEED := 2.5 # m/s horizontal: running vs in-place
# Fresh locomotion (Patrick 2026-12-20): Blender-keyed sprint /
# tac-sprint / crouch-walk replace the old gaits. Torso mechanics
# lean is BAKED where the state defines it (sprint ~27 deg fwd,
# tac ~36 deg + weapon-low hands, crouch ~34 deg, pelvis stays
# 0.51-0.54 m); waist twists ~6 deg toward the lead leg; arms
# neutral low-ready, gun layer still owns upper body/arms.
# Natives = stride/cycle from the authored keys (step-match rate
# = speed/native): sprint 0.84 m step / 0.533 s cycle, tac
# 0.97 m step / 0.533 s, crouch 0.58 m step / 0.8 s.
const FRESH_SPRINT_NATIVE := 2.96
const FRESH_TAC_NATIVE := 3.42
# Contact natives (TPV audit 2026-12-24): ankle stance velocity at
# rate 1.0, same correction as BlendEngine.RUN_CONTACT_NATIVE.
# Stride natives above stay the BlendSpace ring radius (gait
# selection); the TimeScale divisor is the contact native, so
# sprint plays at 5.5/4.63 = 1.19x (0.48 s cycle) instead of
# 1.86x (0.31 s cycle, stance <3 frames, feet skating/blurred)
# and tac at 7.0/5.26 = 1.33x instead of 2.05x.
const FRESH_SPRINT_CONTACT := 4.63
const FRESH_TAC_CONTACT := 5.26
# Fresh jump airtime match: clip lengths 0.792/0.667/0.458 s vs
# ~0.68 s ballistic airtime (JUMP_HEIGHT 1.8, GRAVITY 29, fall
# mult 1.3). BunnyHop ended 0.22 s before touchdown and held its
# final pose; TimeScale stretches/compresses each clip to airtime.
const FRESH_JUMP_AIRTIME := 0.68
const FRESH_JUMP_INPLACE_SCALE := 0.792 / FRESH_JUMP_AIRTIME
const FRESH_JUMP_RUNNING_SCALE := 0.667 / FRESH_JUMP_AIRTIME
const FRESH_BUNNY_SCALE := 0.458 / FRESH_JUMP_AIRTIME
const FRESH_CROUCH_NATIVE := 1.39
# Fresh prone (2026-12-20): ONE Blender crawl cycle + idle, no
# direction variants — backward is the same cycle time-reversed,
# strafe is the same cycle + additive spine roll (see drive).
# Native: ~0.80 m advance per 1.6 s cycle.
const FRESH_PRONE_NATIVE := 0.50
# Slide lean blend rule (Patrick 2026-12-20, reworked same day):
# 18-frame slide @30 fps (0.6 s): anticipation f0-1, drop f2-5,
# core f6-11 (longest hold), sustain f12-14 (loop segment,
# stretched while the slide extends past the clip), recovery
# f15-16, exit f17-18 cross-blend to sprint/crouch. Baked
# lean-back is 25 deg measured at core, pelvis 0.24 m, lead
# leg flat, support hand skidding the ground (refs 2026-12-20).
# Procedural lean
# is a DELTA on that base, capped +-8 deg, never replaces it,
# no double-lean: back-lean delta = leanWeight x cap via the
# additive spine modifier (slide_lean_weight(): baseCurve(t) x
# clamp(speed/maxSpeed, 0.6, 1.0), ease-out in, sine wobble
# +-0.05 in core/sustain, faster ease out). Side-lean (roll
# toward slide direction, diagonal slides) is a SEPARATE
# channel: the bank delta in the local/remote drivers, same
# +-8 deg cap, independent of back-lean. Tac posture pitch
# likewise drops to 0 when the fresh tac clip (baked lean) is
# the gait.
const SLIDE_LEAN_DELTA_MAX := 0.1396 # 8 deg in radians
const SLIDE_CLIP_SECS := 0.6 # 18 frames @30 fps
const SLIDE_SUSTAIN_AT := 0.4 # clip f12: sustain segment starts
const SLIDE_MAX_SPEED := 7.15 # entry speed, leanWeight normaliser

## Procedural slide back-lean weight (delta channel, see above).
## t = seconds since slide entry; exit_t < 0 while still sliding.
static func slide_lean_weight(t: float, speed: float, exit_t: float = -1.0) -> float:
	var base: float
	if exit_t >= 0.0:
		base = maxf(0.0, 1.0 - exit_t / 0.15) # faster ease out
	elif t < 0.167: # anticipation+drop: ease-out in
		var u := t / 0.167
		base = 1.0 - pow(1.0 - u, 3.0)
	else: # core/sustain hold + sine wobble
		base = 1.0 + 0.05 * sin(t * TAU / 0.5)
	return base * clampf(speed / SLIDE_MAX_SPEED, 0.6, 1.0)

## Support-hand ground skid weight (Patrick 2026-12-20): the
## left hand leaves the foregrip during the drop, skids the
## ground beside/behind the hip through core+sustain as a
## counterbalance, and returns to the gun on recovery. Baked
## into the fresh slide clips AND driven as a TPS HandIK
## override (upper layer) so the gun layer cannot pull it back
## onto the foregrip mid-slide. t = s since slide entry,
## exit_t < 0 while still sliding.
static func slide_hand_skid_weight(t: float, exit_t: float = -1.0) -> float:
	if exit_t >= 0.0:
		return clampf(1.0 - exit_t / 0.15, 0.0, 1.0)
	var u := clampf((t - 0.10) / 0.10, 0.0, 1.0) # drop -> core f6
	return u * u * (3.0 - 2.0 * u)
const WZ_FULLBODY_CLIPS := ["WZ_Run_Diagonal_Fwd_Left", "WZ_Run_Diagonal_Fwd_Right",
	"WZ_Run_Diagonal_Back_Left", "WZ_Run_Diagonal_Back_Right",
	"WZ_Sprint_Diagonal_Fwd_Left", "WZ_Sprint_Diagonal_Fwd_Right",
	"WZ_Slide_Cancel"]
# Diagonal blend points at measured natives (foot-travel probe:
# run diagonal foot X range 0.28 m / Z 1.17 m over 0.933 s, same
# cycle as run forward native 2.51 -> components 1.77; sprint
# diagonal 0.667 s cycle, native ~3.0 -> components 2.12).
const RUN_DIAG_COMPONENT := 1.77
const SPRINT_DIAG_COMPONENT := 2.12
const SLIDE_CANCEL_MIN_SPEED := 4.8 # slide exit at/above = cancel, below = push-up exit
# Run-pivot trigger: sharp travel-direction change (rad) or fast
# controller yaw (rad/s) at run/sprint speed. The clip carries no
# root rotation — controller yaw stays authoritative.
const RUN_PIVOT_DIR_CHANGE_MIN := 1.15
const RUN_PIVOT_YAW_RATE_MIN := 3.4 # above sustained-turn/banking rate (~2.6), flick only
const RUN_PIVOT_SPEED_MIN := 4.8
const RUN_PIVOT_COOLDOWN_PAD := 0.20
var _has_cinevva := false
var _has_authored := false
var _has_wz := false
var _has_wz_authored := false
var _has_run_pivot := false
var _has_wz_fullbody := false
var _has_bs8 := false # consolidated blendspace library attached
var _has_lean_add := false # LeanAdd (Add2) node built
var _lean_pos := 0.0 # smoothed lean -1..1 fed to LeanSpace
var _sprint_pos_vec := Vector2(0.0, 2.96) # SprintLocomotion blend pos
var _slide_dir_vec := Vector2(0.0, 1.0) # SlideLocomotion blend pos (unit dir)
var _has_slide_cancel := false
var _last_slide_exit := "" # "exit"/"cancel" (tests)
var _has_pivot := false
var _has_dive_recover := false
var _has_jump_land_heavy := false
var _has_sprint_enter := false
var _has_sprint_stop := false
var _has_crouch_trans := false
var _has_jump_start := false
var _has_jump_land := false
var _has_fresh_jump_inplace := false
var _has_fresh_jump_running := false
var _has_fresh_bunny := false
var _has_fresh_slide := false
var _has_fresh_sprint := false
var _has_fresh_tac := false
var _has_fresh_crouch := false
var _has_fresh_sustain := false
var _has_fresh_recover := false
var _has_fresh_idle := false
var _has_fresh_dive := false
var _has_fresh_prone := false
var _prone_rate := 1.0 # last ProneTimeScale (negative = reverse crawl; tests)
var _sustain_blend := 0.0 # sustain loop gate (slide extended)
var _sustain_fading := false # slide->prone: ramp sustain+skid out, no snap
var _slide_elapsed := 0.0 # s since fresh slide entry (lean/sustain)
var _slide_exit_t := -1.0 # s since slide exit began (-1 sliding)
var _slide_lean_w := 0.0 # current procedural lean weight (tests)
var _slide_skid_w := 0.0 # support-hand skid weight (tests)
var _sprint_blend := 0.0 # SprintBlend amount (fresh sprint gait gate)
var _sprint_vel := 0.0
var _sprint_rate := 1.0 # smoothed SprintTimeScale (phase velocity)
var _sprint_rate_vel := 0.0
var _tac_rate := 1.0 # smoothed TacTimeScale
var _tac_rate_vel := 0.0
var _sprint_angle := PI / 2.0 # damped SprintLocomotion ring angle
var _last_fresh_jump := "" # "inplace"/"running" (tests)
var _crouch_2d := false # CrouchLocomotion is the 8-way BlendSpace2D
var _prone_2d := false # ProneLocomotion is the 4-dir crawl BlendSpace2D
var _crouch_pos_vec := Vector2.ZERO
var _prone_pos_vec := Vector2.ZERO
# Transient OneShot timers (seconds left; expiry fades the shot out
# so a clip never outlasts its moment or resumes under a later state).
var _sprint_enter_t := 0.0
var _sprint_stop_t := 0.0
var _crouch_trans_t := 0.0
var _jump_start_t := 0.0
var _jump_land_t := 0.0
var _was_sprinting := false
var _suppress_sprint_stop := false # sprint resumed through slide/dive: no stop clip after
var _was_crouched := false
var _sprint_lateral := 0.0 # last lateral vel (m/s, + = right) while sprinting
var _last_sprint_stop := "" # "", "sprint_stop", "_left", "_right", "_180" (tests)
var _pivot_t := 0.0
var _pivot_cooldown := 0.0
var _last_pivot := "" # pivot clip semantic name (tests)
# Pivot single source of truth (Patrick 2026-12-19): THIS driver
# decides whether a pivot-family clip plays (busy/cooldown/
# sprint-stop/landing priority included) and exposes pivot_signal()
# as the one envelope every consumer reads — the camera roll in
# PlayerMovement used to compute its own velocity-vs-stick reversal
# read, so camera and body pivoted on different signals/thresholds.
var _pivot_strength := 0.0 # latched at fire: |dir_change|/PI, floored
var _pivot_dur := 0.0
var _run_pivot_strength := 0.0
var _sprint_stop_dur := 0.0
var _sprint_stop_is_pivot := false # stop-180 only: lean cues that clip
var _pivot_dir_change := 0.0 # last computed direction_change (rad)
var _run_pivot_t := 0.0
var _run_pivot_cooldown := 0.0
var _last_run_pivot := "" # "run_pivot_left"/"run_pivot_right" (tests)
var _dive_recover_t := 0.0
var _jump_land_heavy := false
var _prev_speed := 0.0
var _sprint_dir := Vector2(0, 1) # last sprint travel dir (stop-180 detect)
var _ads_pos_vec := Vector2.ZERO
var _remote_air_t := 0.0
var _air_time := 0.0
# Sprint transition latch: ENTER/STOP are the OneShot moments,
# SPRINT is the sustained gait between them. Exactly one enter per
# sprint start and one stop per sprint->halt (no refire jitter).
enum SprintTransition { NONE, ENTER, SPRINT, STOP }
var _sprint_transition: int = SprintTransition.NONE
# Jump phase latch: START (takeoff clip) -> AIR (held tuck) ->
# LAND (recovery clip, movement blends out after it) -> GROUNDED.
enum JumpPhase { GROUNDED, START, AIR, LAND }
var _jump_phase: int = JumpPhase.GROUNDED
var _prev_move_dir := Vector2.ZERO # for BlendEngine.direction_change
var _pivot_dir_history: Array = [] # [time, dir] samples ~0.3 s window
var _pivot_clock := 0.0
var _prone_shot_fired := false # entry OneShot fired for this prone stint
var _prev_drive_pose := -1 # last Pose fed to drive() (prone-transition source)
var _suppress_crouch_trans := false # prone->crouch: no stand-height crouch clip
var _mantle_clip_len := 0.667 # ClimbUp_1m / Mantle_Fresh length (probed)
var _pending_timescales := {} # node name -> scale (tree parameter, applied post-build)
var _has_hit := false
# Procedural turn-in-place (Patrick 2026-12-20): yaw residual
# (desired - body), stepping latch, signed root correction rate.
# BlendEngine.turn_step owns the math; drive()/drive_remote() apply
# the residual as root counter-rotation, AdditiveDriver gets the
# spine compensation + leg shuffle from the same signal.
var _turn_residual := 0.0
var _turn_stepping := false
var _turn_correction := 0.0
# Crouch height ownership (BlendEngine.CROUCH_HEIGHT_PLANS): while a
# height owner is active the CrouchBlend holds for `delay`, then
# ramps at `smooth` underneath the masking OneShot. "" = blend owns.
var _crouch_owner := ""
var _crouch_owner_t := 0.0
var _slide_to_crouch := false # slide exit destination is crouch
var _slide_recover_faded := false # recover fade-out already issued
var _prev_bot_yaw := 0.0
var _has_prev_bot_yaw := false
var _hit_cooldown := 0.0
var _hold_blend := 0.0 # HoldBlend amount (lerped in _apply_locomotion)
# Unreal-style critically-damped blend state (BlendEngine.smooth_damp):
# velocities for blend vector / timescale / Blend2 amounts so blend
# velocity ramps instead of popping at transition start/end.
var _blend_vel := Vector2.ZERO
var _step_rate := 1.0
var _step_rate_vel := 0.0
var _ads_vel := 0.0
var _tac_vel := 0.0
var _hold_vel := 0.0
var _crouch_vel := 0.0
# Gun markers on the rifle prop (grip-offset space, scale 0.5, UAL
# roll — see _rifle_prop_offset): grip at the hand origin, handguard
# centre 0.375 m ahead and 0.10 m above the grip line, muzzle tip
# 0.59 m ahead at barrel height. §6: remote muzzle flash and tracer
# originate at the muzzle marker, not at chest height.
const GRIP_MARKER_POS := Vector3.ZERO
const FOREGRIP_MARKER_POS := Vector3(0.0, -0.10, 0.32) # rear handguard, reachable at idle
const MUZZLE_MARKER_POS := Vector3(0.0, -0.10, 0.59)
# UAL right-hand finger bones, overwritten with the grip source along
# with the arm chain: the authored UAL2 slide's right fingers are a
# light 17-degree curl (too open for a rifle grip); the pistol-aim
# source curls the middle/ring/pinky around the grip (73.7 deg) with
# the index extended (trigger finger). Cinevva's slide fingers are
# already curled in a grip, so its profile lists only the arm chain.
const UAL_SLIDE_FINGER_BONES := ["index_01_r", "index_02_r", "index_03_r", "middle_01_r", "middle_02_r", "middle_03_r", "ring_01_r", "ring_02_r", "ring_03_r", "pinky_01_r", "pinky_02_r", "pinky_03_r", "thumb_01_r", "thumb_02_r", "thumb_03_r"]
# UAL left-hand finger bones (mirror of the right): the jump fix grips
# with BOTH hands, so both fingers lists are overwritten (see
# _build_jump_fix_clips).
const UAL_JUMP_FINGER_BONES_L := ["index_01_l", "index_02_l", "index_03_l", "middle_01_l", "middle_02_l", "middle_03_l", "ring_01_l", "ring_02_l", "ring_03_l", "pinky_01_l", "pinky_02_l", "pinky_03_l", "thumb_01_l", "thumb_02_l", "thumb_03_l"]
# Remote-player drive state (drive_remote): the last state we were fed, so
# one-shots fire once per entry and are ABORTed on exit.
var _remote_state := RemoteState.IDLE

## DrawDriver — BUILD 13 Stream V. A SkeletonModifier3D (the same
## pattern as AdditiveDriver). It raises the right arm up and back over
## the shoulder while
## a weapon draw is in progress, so a remote player visibly draws the
## gun from the back instead of the gun appearing in the hands. The
## UAL library has no draw/equip/holster clip (checked both libraries),
## so this is procedural, like the viewmodel's tac-raise. The reach
## axes were measured by probe (out/b13v-axes.log): upperarm X- and
## Y+ move the hand back+up, clavicle X- adds back, clavicle Z- is the
## big lifter (up), lowerarm X+ adds back+up. Progress 0..1; the
## envelope is sin(PI*p) — 0 at the ends, full reach at the grab. The
## left arm is left alone: it holds the foregrip position in front of
## the chest while the right hand goes back, and the gun returns to it.
## NOTE: the engine does NOT reliably auto-invoke _process_modification
## after the AnimationTree in this setup (measured: out/b13v-diag2.log
## — the auto read showed no change while a manual call moved the hand
## 0.20 m back). CharacterAnimation._process runs LATE (priority 100)
## and drives the modifier by hand; the tree rewrites the poses every
## frame, so the delta lands exactly once per frame.
class DrawDriver extends SkeletonModifier3D:
	var _draw := 0.0
	var _upper_r := -1
	var _clav_r := -1
	var _lower_r := -1

	func _ready() -> void:
		var skel := get_skeleton()
		if skel == null:
			return
		_upper_r = skel.find_bone("upperarm_r")
		if _upper_r < 0:
			_upper_r = skel.find_bone("mixamorig_RightArm")
		_clav_r = skel.find_bone("clavicle_r")
		if _clav_r < 0:
			_clav_r = skel.find_bone("mixamorig_RightShoulder")
		_lower_r = skel.find_bone("lowerarm_r")
		if _lower_r < 0:
			_lower_r = skel.find_bone("mixamorig_RightForeArm")

	func set_draw(p: float) -> void:
		_draw = clampf(p, 0.0, 1.0)

	func draw_progress() -> float:
		return _draw

	func _process_modification() -> void:
		if _draw <= 0.0:
			return
		var skel := get_skeleton()
		if skel == null:
			return
		var k := sin(PI * _draw)
		_add(skel, _upper_r, Quaternion(Vector3.RIGHT, -0.80 * k))
		_add(skel, _upper_r, Quaternion(Vector3.UP, 0.35 * k))
		_add(skel, _clav_r, Quaternion(Vector3.RIGHT, -0.20 * k))
		_add(skel, _clav_r, Quaternion(Vector3.BACK, -0.35 * k))
		_add(skel, _lower_r, Quaternion(Vector3.RIGHT, 0.40 * k))

	func _add(skel: Skeleton3D, idx: int, q: Quaternion) -> void:
		if idx < 0:
			return
		var cur: Quaternion = skel.get_bone_pose_rotation(idx)
		skel.set_bone_pose_rotation(idx, (q * cur).normalized())

## Weapon-draw state (BUILD 13 Stream V, third person): the procedural
## draw started by play_draw() (remote path) or play_swap() (local
## path). The hand prop hides while the hand is behind the shoulder
## (DRAW_HIDE_START..DRAW_HIDE_END of the draw) — the stowed weapon
## is on the back and the drawn weapon appears as the hand clears the
## shoulder, so the swap of which rifle is in hand is hidden behind
## the body. The slung prop (build_slung_prop) is the weapon on the
## back: it stays visible through the draw — it IS the other weapon.
var draw_driver: DrawDriver = null
## WorldModel LOD tier (0 close .. 2 far): modifier pump gating.
var perf_lod_tier := 0
## perf-cpu-dec23 caches: crouch/prone point tables were rebuilt
## (array + string ops + has_animation searches) on EVERY
## _apply_locomotion tick of every character, standing or not.
## The tables only depend on which libraries are attached, so
## cache keyed by (anim_player, library count); setup/_ready
## library attaches change the count and rebuild once.
var _crouch_points_cache: Array = []
var _prone_points_cache: Array = []
var _crouch_points_key := ""
var _prone_points_key := ""
static var perf_points_builds := 0 # probe: table rebuilds
## _set_guarded last-value cache: anim_tree.get(param) is a
## string-path property traversal, paid ~15x/character/tick to
## AVOID a set. Cache the last value we set per param instead.
var _guarded_cache: Dictionary = {}
static var perf_guarded_sets := 0 # probe: actual tree sets

func _points_key() -> String:
	if anim_player == null:
		return "none"
	return "%d:%d" % [anim_player.get_instance_id(),
		anim_player.get_animation_library_list().size()]
var _drawing := false
var _draw_procedural := false
var _draw_t := 0.0
var _draw_duration := 0.5
const DRAW_DEFAULT_SECS := 0.5
const DRAW_HIDE_START := 0.42
const DRAW_HIDE_END := 0.58
## Slung (stowed) weapon prop on the back (BUILD 13 Stream V).
var _slung_prop: BoneAttachment3D = null
var _slung_visible := false

## Remote-player state, fed by the Net stream once per frame. This is the
## contract: Net replicates (speed_mps, state) and calls
##   character_anim.drive_remote(speed_mps, RemoteState.MOVE)
## IDLE/MOVE differ only in speed (0 vs >0) — both are plain locomotion.
## JUMP/SLIDE/DIVE fire their OneShot once on entry and fade out on exit
## (BlendEngine.exit_request — FADE_OUT blends back over fadeout_time), so
## a remote jumper shows the jump for exactly as long as they are airborne.
## CROUCH uses the crouch branch (deep crouch, pelvis 0.47-0.52 m on UAL);
## PRONE uses the prone branch (held lying pose, pelvis 0.04 m — see
## _build_prone_clips). The two branches do not stack.
## DEAD travels to the Dead state (fall + hold); any other state after
## DEAD travels to Respawn (get-up clip) and auto-advances to Alive.
enum RemoteState { IDLE, MOVE, JUMP, SLIDE, CROUCH, PRONE, DIVE, DEAD, LADDER, MANTLE }

# Crouch walk native (UAL "Crouch_Fwd", pelvis 0.47-0.52 m —
# docs/clip-speeds.md §UAL; native 0.50 assigned from the Cinevva
# Crouch Forward measured on UAL 2026-12-06 by the foot-travel method
# (tools/measure_ual_clip_speeds.py): 0.579 m/s. The crouch TimeScale is
# capped at 2.0, NOT step-matched to 5.0: a 2.5 m/s crouch at rate 5 would
# scramble the legs at 5 steps/s. At rate 2.0 the feet slide a little
# against the ground, but the LOW BODY (hips 0.47-0.52 m) is what reads
# "crouching" at 15 m, and that stays unmistakable.
const CROUCH_WALK_NATIVE := 0.71 # measured stance contact (coverage probe 2026-12-15); was 0.58 foot-travel
const CROUCH_RATE_MAX := 3.2 # 2.5 m/s crouch / 0.71 native = 3.5; 2.8 plants better than 2.0 (slide 1.1 -> 0.5 m/s) without scrambling
# Dead-clip trim (seconds): the Cinevva "Dead" clip spends its first
# ~1.25 s rising from a crouch to standing and only starts falling at
# ~1.35 s — the trim cut that preamble. UAL "Death01" has NO preamble:
# pelvis 0.88 m at t=0, falling at once to 0.06 m by ~1.0 s (measured
# 2026-12-06, out/b11_ual_landmarks.gd), so the UAL trim is 0.0.
const DEAD_TRIM_SECS := 0.0

# Locomotion blend points live in BlendEngine.LOCOMOTION_POINTS_2D (2D:
# x = strafe, y = forward, at the MEASURED clip natives —
# docs/clip-speeds.md). Blend position = the damped blend vector; the
# TimeScale rate uses the native at that vector (BlendEngine.
# blended_native_2d), so the planted foot never slides.
# READABILITY: the points MUST cover the real game speeds (walk 4.8 /
# sprint 5.5 / tac 7.0 m/s). The old list topped out at Sprint 2.72, so
# walk played a sprint clip at rate 1.76 and tac sprint at 2.57 — a leg
# blur, not a gait. The UAL ladder (Walk 0.92, Jog_Fwd 2.49, Sprint 3.01,
# strafe ±1.39) covers the range: walk 4.8 plays the Sprint clip at
# ~1.59x, sprint 5.5 at ~1.83x, tac 7.0 at ~2.33x. Walk vs sprint differ
# by cadence (same clip, 15% apart in speed) — that is the game speeds
# being close, not a blend bug; tac sprint is clearly faster than both.

# ADS locomotion (Depth 1): the aim clips as a second 1D blend — the
# hold at 0, the aim-walk at its measured native 0.79 m/s (the Cinevva
# "Walk Forward (ADS)" clip measured 0.79; the weapon ads_walk is the
# same action). ads_strafe is NOT here: it needs a 2D blend (strafe
# direction), and the extra library's ads_walk_fl/fr diagonals overlap
# it — pick one set before building that branch. weapon/tac_sprint is
# also NOT here: its ground speed was never measured (the clip-speeds
# tool measured the Cinevva/full16 clips).
# The points are profile-dependent (_ads_points, Stream K): Cinevva
# plays the weapon library's ads_idle/ads_walk; UAL plays the aimfix
# library's AimFixed at BOTH points — no UAL aim-walk clip exists
# anywhere in the merged UAL library (no Pistol_Walk / aim-walk in
# UAL1+UAL2), so the fixed hold is the only honest feed for the 0.79
# point. Blending extra/Walk in instead would drop the aim arms to a
# carry mid-stride. Honest cost: the legs stay in the idle-aim stance
# while ADS-walking, so the feet slide at ADS walk speed until a real
# aim-walk clip is authored/retargeted (BUILD 12 follow-up).
const ADS_WALK_NATIVE := 0.79
const ADS_POINTS := [
	["weapon/ads_idle", 0.0],
	["weapon/ads_walk", ADS_WALK_NATIVE],
]

# Parameter paths inside the nested BlendTree (root StateMachine -> Alive state).
const P_BLEND := "parameters/Alive/Locomotion/blend_position"
const P_ADS_BLEND := "parameters/Alive/AdsBlend/blend_amount"
const P_ADS_BLEND_POS := "parameters/Alive/AdsLocomotion/blend_position"
const P_ADS_TIMESCALE := "parameters/Alive/AdsTimeScale/scale"
# Basic Shooter ADS locomotion natives, measured from pack FBXs
# (2026-12-13 clip audit): walking.fbx is an AIM walk (hands at aim
# height, left hand forward on handguard, 1.33 m / 1.37 s), strafe
# L/R and walking-backwards are aim strafe/backpedal the same way.
const BS_ADS_WALK_NATIVE := 0.97
const BS_ADS_POINTS_2D := [
	["shooter/bs_aim_idle", Vector2(0.0, 0.0)],
	["shooter/bs_walk", Vector2(0.0, BS_ADS_WALK_NATIVE)],
	["shooter/bs_walk_back", Vector2(0.0, -1.06)],
	["shooter/bs_strafe_left", Vector2(-1.26, 0.0)],
	["shooter/bs_strafe_right", Vector2(1.26, 0.0)], # mirrored clip, same native as left
]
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
const P_HIT_REQ := "parameters/Alive/HitShot/request"
const P_MANTLE_REQ := "parameters/Alive/MantleShot/request"
const P_FRESH_MANTLE_REQ := "parameters/Alive/FreshMantleShot/request"
const P_MANTLE_TIMESCALE := "parameters/Alive/MantleTimeScale/scale"
const P_FRESH_MANTLE_TIMESCALE := "parameters/Alive/FreshMantleTimeScale/scale"
const P_JUMP_REQ := "parameters/Alive/JumpShot/request"
const P_FRESH_JUMP_INPLACE_REQ := "parameters/Alive/FreshJumpInPlaceShot/request"
const P_FRESH_JUMP_RUNNING_REQ := "parameters/Alive/FreshJumpRunningShot/request"
const P_FRESH_BUNNY_REQ := "parameters/Alive/FreshBunnyHopShot/request"
const P_FRESH_SLIDE_REQ := "parameters/Alive/FreshSlideShot/request"
const P_SUSTAIN_BLEND := "parameters/Alive/SlideSustainBlend/blend_amount"
const P_FRESH_RECOVER_REQ := "parameters/Alive/FreshRecoverShot/request"
const P_SLIDE_REQ := "parameters/Alive/SlideShot/request"
const P_SLIDE_START_REQ := "parameters/Alive/SlideStartShot/request"
const P_SLIDE_EXIT_REQ := "parameters/Alive/SlideExitShot/request"
const P_SLIDE_CANCEL_REQ := "parameters/Alive/SlideCancelShot/request"
const P_DIVE_REQ := "parameters/Alive/DiveShot/request"
const P_PRONE_BLEND := "parameters/Alive/ProneBlend/blend_amount"
const P_PRONE_ENTRY_REQ := "parameters/Alive/ProneEntryShot/request"
const P_PRONE_EXIT_REQ := "parameters/Alive/ProneExitShot/request"
const P_LADDER_REQ := "parameters/Alive/LadderShot/request"
const P_LADDER_DOWN_REQ := "parameters/Alive/LadderDownShot/request"
const P_SPRINT_BLEND := "parameters/Alive/SprintBlend/blend_amount"
const P_SPRINT_POS := "parameters/Alive/SprintLocomotion/blend_position"
const P_SLIDE_POS := "parameters/Alive/SlideLocomotion/blend_position"
const P_LEAN_POS := "parameters/Alive/LeanSpace/blend_position"
const P_LEAN_ADD := "parameters/Alive/LeanAdd/add_amount"
const P_SPRINT_TIMESCALE := "parameters/Alive/SprintTimeScale/scale"
const P_TAC_BLEND := "parameters/Alive/TacBlend/blend_amount"
const P_TAC_TIMESCALE := "parameters/Alive/TacTimeScale/scale"
const P_HOLD_BLEND := "parameters/Alive/HoldBlend/blend_amount"
const P_PRONE_POS := "parameters/Alive/ProneLocomotion/blend_position"
const P_PRONE_TIMESCALE := "parameters/Alive/ProneTimeScale/scale"
const P_SPRINT_ENTER_REQ := "parameters/Alive/SprintEnterShot/request"
const P_SPRINT_STOP_REQ := "parameters/Alive/SprintStopShot/request"
const P_SPRINT_STOP_LEFT_REQ := "parameters/Alive/SprintStopLeftShot/request"
const P_SPRINT_STOP_RIGHT_REQ := "parameters/Alive/SprintStopRightShot/request"
const P_CROUCH_ENTER_REQ := "parameters/Alive/CrouchEnterShot/request"
const P_CROUCH_EXIT_REQ := "parameters/Alive/CrouchExitShot/request"
const P_JUMP_START_REQ := "parameters/Alive/JumpStartShot/request"
const P_JUMP_LAND_REQ := "parameters/Alive/JumpLandShot/request"
const P_WALK_TO_SPRINT_REQ := "parameters/Alive/WalkToSprintShot/request"
const P_SPRINT_STOP_180_REQ := "parameters/Alive/SprintStop180Shot/request"
const P_PIVOT_LEFT_90_REQ := "parameters/Alive/PivotLeft90Shot/request"
const P_PIVOT_RIGHT_90_REQ := "parameters/Alive/PivotRight90Shot/request"
const P_PIVOT_LEFT_180_REQ := "parameters/Alive/PivotLeft180Shot/request"
const P_PIVOT_RIGHT_180_REQ := "parameters/Alive/PivotRight180Shot/request"
const P_JUMP_LAND_HEAVY_REQ := "parameters/Alive/JumpLandHeavyShot/request"
const P_DIVE_RECOVER_REQ := "parameters/Alive/DiveRecoverShot/request"
const P_RUN_PIVOT_LEFT_REQ := "parameters/Alive/RunPivotLeftShot/request"
const P_RUN_PIVOT_RIGHT_REQ := "parameters/Alive/RunPivotRightShot/request"
# Crouch 8-way points at the measured Cinevva natives (docs/
# clip-speeds.md; retarget tool header): fwd .50 back .57 left .27
# right .21, diagonals .48/.49/.50/.54 split into components.
# Blend x + = right, so the *_left clips (stepping toward skeleton
# +X, the character's left) sit at negative x. Clips are the
# rigfix recentered copies: raw diagonal pelvis XZ means sit up to
# 0.24 m off centre and would shift the body across the blend.
# Forward crouch point swaps to the fresh crouch walk (native
# FRESH_CROUCH_NATIVE) when the fresh library is present; the
# 8-way diagonals/idle keep the rigfix clips. _crouch_points()
# is the single source for tree build + drive rate/position.
# Harvested crouch sample per rigfix point (same Cinevva source
# clips; bs8fix copies are pelvis-recentered + grip-fixed like
# rigfix, so swapping families does not shift the body).
const BS8_CROUCH_BY_RIGFIX := {
	"rigfix/crouch_fwd": "WZ_Crouch_Forward",
	"rigfix/crouch_back": "WZ_Crouch_Backward",
	"rigfix/crouch_left": "WZ_Crouch_Left",
	"rigfix/crouch_right": "WZ_Crouch_Right",
	"rigfix/crouch_fwd_left": "WZ_Crouch_Diagonal_Forward_Left",
	"rigfix/crouch_fwd_right": "WZ_Crouch_Diagonal_Forward_Right",
	"rigfix/crouch_back_left": "WZ_Crouch_Diagonal_Back_Left",
	"rigfix/crouch_back_right": "WZ_Crouch_Diagonal_Back_Right",
}

func _crouch_points() -> Array:
	var key := _points_key()
	if key == _crouch_points_key and not _crouch_points_cache.is_empty():
		return _crouch_points_cache
	perf_points_builds += 1
	var pts: Array = []
	for point in CROUCH_POINTS_2D:
		if String(point[0]) == "rigfix/crouch_fwd" and anim_library_has("fresh/Crouch_Fresh"):
			pts.append(["fresh/Crouch_Fresh", Vector2(0.0, FRESH_CROUCH_NATIVE)])
		elif BS8_CROUCH_BY_RIGFIX.has(String(point[0])) \
				and _bs8_source(String(BS8_CROUCH_BY_RIGFIX[String(point[0])])) != "":
			pts.append([_bs8_source(String(BS8_CROUCH_BY_RIGFIX[String(point[0])])), point[1]])
		else:
			pts.append(point)
	_crouch_points_cache = pts
	_crouch_points_key = key
	return pts

const CROUCH_POINTS_2D := [
	["extra/Crouch_Idle", Vector2(0.0, 0.0)],
	["rigfix/crouch_fwd", Vector2(0.0, 0.50)],
	["rigfix/crouch_back", Vector2(0.0, -0.57)],
	["rigfix/crouch_left", Vector2(-0.27, 0.0)],
	["rigfix/crouch_right", Vector2(0.21, 0.0)],
	["rigfix/crouch_fwd_left", Vector2(-0.34, 0.34)],
	["rigfix/crouch_fwd_right", Vector2(0.35, 0.35)],
	["rigfix/crouch_back_left", Vector2(-0.35, -0.35)],
	["rigfix/crouch_back_right", Vector2(0.38, -0.38)],
]
# Prone crawl points: natives from the authored stroke lengths
# (forward hand stroke 0.52 m over the 1.6 s cycle, lateral reach
# shorter); centre is the crawl-start hold pose (head +Z).
const PRONE_POINTS_2D := [
	["rigfix/ProneHold", Vector2(0.0, 0.0)],
	["authored/prone_crawl_forward", Vector2(0.0, 0.50)],
	["authored/prone_crawl_backward", Vector2(0.0, -0.40)],
	["authored/prone_crawl_left", Vector2(-0.35, 0.0)],
	["authored/prone_crawl_right", Vector2(0.35, 0.0)],
]
# Fresh prone points: centre = fresh idle, every direction = the
# SAME fresh crawl clip (blend principle, no authored variants).
# Direction is read from the blend position + timescale sign +
# additive roll, never from a per-direction clip.
func _prone_points() -> Array:
	var key := _points_key()
	if key == _prone_points_key and not _prone_points_cache.is_empty():
		return _prone_points_cache
	perf_points_builds += 1
	var pts: Array
	if anim_library_has("fresh/Prone_Idle_Fresh") \
			and anim_library_has("fresh/Prone_Crawl_Fresh"):
		pts = [
			["fresh/Prone_Idle_Fresh", Vector2(0.0, 0.0)],
			["fresh/Prone_Crawl_Fresh", Vector2(0.0, FRESH_PRONE_NATIVE)],
			["fresh/Prone_Crawl_Fresh", Vector2(0.0, -0.40)],
			["fresh/Prone_Crawl_Fresh", Vector2(-0.35, 0.0)],
			["fresh/Prone_Crawl_Fresh", Vector2(0.35, 0.0)],
		]
	else:
		pts = PRONE_POINTS_2D
	_prone_points_cache = pts
	_prone_points_key = key
	return pts
const PRONE_RATE_MAX := 2.6 # 2.0 m/s prone / 0.50 native = 4.0 would
	# scramble the crawl; 2.6 keeps the stroke readable (foot/hand
	# slide ~0.7 m/s at full prone speed, measured in the rig test).
# WZ profile durations: scale = clip length / profile duration.
const SPRINT_ENTER_SCALE := 0.833 / 0.62 # sprint_enter 0.62 s
const SPRINT_STOP_SCALE := 0.92 / 0.78 # sprint_stop 0.78 s
const CROUCH_ENTER_SCALE := 0.833 / 0.38 # crouch_enter 0.38 s
const CROUCH_EXIT_SCALE := 0.833 / 0.34 # crouch_exit 0.34 s
const CROUCH_TRANS_SCALE := CROUCH_ENTER_SCALE # legacy alias
const JUMP_START_SCALE := 0.633 / 0.22 # jump_start 0.22 s
const JUMP_LAND_SCALE := 1.1 # legacy rigfix land fallback only;
	# wz jump_land_light/heavy are authored at profile durations

## BUILD 13 — packed-bot re-bind. PackedScene.pack() serializes the
## child NODES (rig + AnimationTree) but not the plain-var references
## (anim_tree, skeleton, anim_player, _rig, the _has_* flags, the
## drivers, the rifle prop) — and it DROPS the code-added children of
## the rig instance (TwistDriver, AdditiveDriver, RifleProp) entirely.
## A fresh CharacterAnimation (player / PlayerSync) gets _ready() on
## add_child BEFORE setup() runs, so there is nothing to re-bind yet —
## the anim_tree == null branch returns and setup() builds everything.
## An instantiated (packed) bot arrives with the tree already built
## but all refs null: re-bind them from the children, re-derive the
## profile + flags from the built tree, re-create the dropped runtime
## children, then travel Alive. Re-travelling to the current state is
## a safe no-op, so a tree that is already Alive is unaffected; and if
## the tree's playback is not initialized yet at _ready time, the
## travel is retried deferred on the next frame.
func _ready() -> void:
	# EffectsManager resolves the flinch-nudge target from this group
	# (bots + remote puppets + local all register; nearest body axis
	# to the hit point wins) so hit_spark needs no extra wiring.
	add_to_group("character_anim")
	if anim_tree != null:
		_travel("Alive")
		return
	anim_tree = get_node_or_null("AnimationTree") as AnimationTree
	if anim_tree == null:
		return
	for child in get_children():
		if child != anim_tree:
			_rig = child
			break
	skeleton = _find_skeleton(self)
	anim_player = _find_anim_player(self)
	if skeleton != null:
		_detect_rig_profile()
		_slide_start_clip = _prof_slide_start
		_slide_exit_clip = _prof_slide_exit
		if anim_player != null:
			# Re-attach the runtime animation libraries pack() drops:
			# the merged UAL library ("extra") carries the locomotion
			# clips and LayToIdle — without it the tree blends to 4.8
			# but no clip plays and the thigh never moves (BUILD 13
			# probe: player libs were [""] only). Same wiring as setup().
			if _rig_profile == RigProfile.UAL:
				var ual_lib := SharedAnimLibraries.shared_library("extra")
				if ual_lib != null:
					if anim_player.has_animation_library("extra"):
						anim_player.remove_animation_library("extra")
					anim_player.add_animation_library("extra", ual_lib)
			# Re-create the fixed clips (grip-pose slide/jump copies,
			# prone entry/hold, muzzle-fixed aim/fire) — also runtime
			# libraries pack() drops. Same order as setup().
			_attach_rifle_library()
			_attach_overhaul_libs()
			_attach_wz_library()
			_build_wz_authored_fix_clips()
			_attach_wz_fullbody()
			_attach_fresh_jump_library()
			_attach_blendspace_library()
			_build_slide_fix_clips()
			_build_rigfix_clips()
			if not _has_prone:
				_build_prone_clips()
			_build_jump_fix_clips()
			_build_aim_fix_clips()
			if anim_player.has_animation(_slide_start_clip):
				_slide_start_len = anim_player.get_animation(_slide_start_clip).length
			if anim_player.has_animation(_slide_exit_clip):
				_slide_exit_len = anim_player.get_animation(_slide_exit_clip).length
		if skeleton.get_node_or_null("TwistDriver") == null:
			twist_driver = TwistDriver.new()
			twist_driver.name = "TwistDriver"
			skeleton.add_child(twist_driver)
		if skeleton.get_node_or_null("AdditiveDriver") == null:
			additive_driver = AdditiveDriver.new()
			additive_driver.name = "AdditiveDriver"
			skeleton.add_child(additive_driver)
		if skeleton.get_node_or_null("RifleProp") == null:
			_build_rifle_prop()
		else:
			_rifle_prop = skeleton.get_node_or_null("RifleProp") as BoneAttachment3D
			_ensure_weapon_sockets()
		# DrawDriver (BUILD 13 Stream V): same re-create as the other
		# drivers above — the judge noted _ready() rebuilt TwistDriver
		# / AdditiveDriver / RifleProp but not DrawDriver, so a
		# packed bot's draw would silently do nothing. Bots never draw
		# today; this aligns the paths so a future one works.
		if skeleton.get_node_or_null("DrawDriver") == null:
			draw_driver = DrawDriver.new()
			draw_driver.name = "DrawDriver"
			skeleton.add_child(draw_driver)
		_create_foot_ik()
		_create_hand_ik()
		_ensure_gun_markers()
		# Late _process drives the DrawDriver by hand (see setup()).
		process_priority = 100
	_derive_tree_flags()
	if _pending_timescales.is_empty():
		_pending_timescales = {
			"SprintEnterTS": _sprint_enter_scale(),
			"SprintStopTS": _sprint_stop_scale(),
			"SprintStopLeftTS": _sprint_stop_scale(),
			"SprintStopRightTS": _sprint_stop_scale(),
			"CrouchEnterTS": CROUCH_ENTER_SCALE,
			"CrouchExitTS": CROUCH_EXIT_SCALE,
			"JumpStartTS": JUMP_START_SCALE,
			"JumpLandTS": JUMP_LAND_SCALE,
			"FreshJumpInPlaceTS": FRESH_JUMP_INPLACE_SCALE,
			"FreshJumpRunningTS": FRESH_JUMP_RUNNING_SCALE,
			"FreshBunnyHopTS": FRESH_BUNNY_SCALE,
		}
	_apply_pending_timescales()
	_travel("Alive")
	if anim_tree.get("parameters/playback") == null:
		_travel.call_deferred("Alive")

## The Life machine + Alive BlendTree already encode which branches
## and OneShots exist (built pre-pack); read the flags back off the
## built tree instead of re-deriving them from clips.
func _derive_tree_flags() -> void:
	var life: AnimationNodeStateMachine = anim_tree.tree_root as AnimationNodeStateMachine
	if life == null:
		return
	_has_respawn = life.has_node("Respawn")
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	if alive == null:
		return
	_has_ads = alive.has_node("AdsBlend")
	_has_crouch = alive.has_node("CrouchBlend")
	_has_prone = alive.has_node("ProneBlend")
	_has_fire = alive.has_node("FireShot")
	_has_reload = alive.has_node("ReloadShot")
	_has_reload_rifle = alive.has_node("ReloadRifleShot")
	_has_swap = alive.has_node("SwapShot")
	_has_knife = alive.has_node("KnifeShot")
	_has_grenade = alive.has_node("GrenadeShot")
	_has_hit = alive.has_node("HitShot")
	_has_mantle = alive.has_node("MantleShot")
	_has_fresh_mantle = alive.has_node("FreshMantleShot")
	_has_jump = alive.has_node("JumpShot")
	_has_slide = alive.has_node("SlideShot")
	_has_slide_start = alive.has_node("SlideStartShot")
	_has_slide_exit = alive.has_node("SlideExitShot")
	_has_slide_cancel = alive.has_node("SlideCancelShot")
	_has_dive = alive.has_node("DiveShot")
	_has_ladder = alive.has_node("LadderShot")
	_has_ladder_down = alive.has_node("LadderDownShot")
	_has_tac = alive.has_node("TacBlend")
	_has_sprint_enter = alive.has_node("SprintEnterShot")
	_has_sprint_stop = alive.has_node("SprintStopShot")
	_has_crouch_trans = alive.has_node("CrouchEnterShot")
	_has_pivot = alive.has_node("PivotLeft90Shot")
	_has_jump_start = alive.has_node("JumpStartShot")
	_has_jump_land = alive.has_node("JumpLandShot")
	_has_jump_land_heavy = alive.has_node("JumpLandHeavyShot")
	_has_pivot = alive.has_node("PivotLeft90Shot")
	_has_run_pivot = alive.has_node("RunPivotLeftShot")
	_has_dive_recover = alive.has_node("DiveRecoverShot")
	_has_jump_land_heavy = alive.has_node("JumpLandHeavyShot")
	_has_fresh_jump_inplace = alive.has_node("FreshJumpInPlaceShot")
	_has_fresh_jump_running = alive.has_node("FreshJumpRunningShot")
	_has_fresh_bunny = alive.has_node("FreshBunnyHopShot")
	_has_fresh_slide = alive.has_node("FreshSlideShot")
	_has_fresh_sustain = alive.has_node("SlideSustainBlend")
	_has_fresh_recover = alive.has_node("FreshRecoverShot")
	_has_fresh_sprint = alive.has_node("SprintBlend")
	_has_fresh_crouch = anim_library_has("fresh/Crouch_Fresh")
	_has_fresh_idle = anim_library_has("fresh/Idle_Fresh")
	_has_fresh_dive = anim_library_has("fresh/Dive_Fresh") and alive.has_node("DiveShot")
	_has_fresh_prone = anim_library_has("fresh/Prone_Crawl_Fresh")
	_has_bs8 = anim_library_has("bs8/WZ_Walk_Diagonal_Fwd_Left")
	_has_lean_add = alive.has_node("LeanAdd")
	_ads_2d = alive.has_node("AdsLocomotion") and alive.get_node("AdsLocomotion") is AnimationNodeBlendSpace2D
	_crouch_2d = alive.has_node("CrouchLocomotion") and alive.get_node("CrouchLocomotion") is AnimationNodeBlendSpace2D
	_prone_2d = alive.has_node("ProneLocomotion") and alive.get_node("ProneLocomotion") is AnimationNodeBlendSpace2D

## Load fresh jump library as "fresh" (UAL rig only, shared).
func _attach_fresh_jump_library() -> void:
	if anim_player == null or _rig_profile != RigProfile.UAL:
		return
	var lib := SharedAnimLibraries.shared_library("fresh")
	if lib == null:
		return
	if anim_player.has_animation_library("fresh"):
		anim_player.remove_animation_library("fresh")
	anim_player.add_animation_library("fresh", lib)

## Load the retargeted rifle library as "rifle" (UAL rig only; the
## clips are UAL-skeleton tracks). Idempotent: pack() drops runtime
## libraries, so the packed-bot _ready path re-attaches through here.
func _attach_rifle_library() -> void:
	if anim_player == null or _rig_profile != RigProfile.UAL:
		return
	var rifle_lib := SharedAnimLibraries.shared_library("rifle")
	if rifle_lib == null:
		push_warning("[TryHards] CharacterAnimation: rifle library missing — Layer B stays pistol-only")
		return
	if anim_player.has_animation_library("rifle"):
		anim_player.remove_animation_library("rifle")
	anim_player.add_animation_library("rifle", rifle_lib)
	_has_tac = rifle_lib.has_animation("tac_sprint")
	var kevin_lib := SharedAnimLibraries.shared_library("kevin")
	if kevin_lib != null:
		if anim_player.has_animation_library("kevin"):
			anim_player.remove_animation_library("kevin")
		anim_player.add_animation_library("kevin", kevin_lib)
		_has_kevin = kevin_lib.has_animation("kevin_rifle_aim")
		_has_tac = _has_tac or kevin_lib.has_animation("kevin_run_forward")
	var shooter_lib := SharedAnimLibraries.shared_library("shooter")
	if shooter_lib != null:
		if anim_player.has_animation_library("shooter"):
			anim_player.remove_animation_library("shooter")
		anim_player.add_animation_library("shooter", shooter_lib)
		_has_shooter = shooter_lib.has_animation("bs_rifle_run")
		_has_tac = _has_tac or _has_shooter

## Load the rig-overhaul libraries as "cinevva" / "authored" (UAL
## rig only; both are UAL-skeleton tracks). ResourceLoader caches
## the shared AnimationLibrary resources, so per-spawn cost is the
## attach only — no rebuild (same pattern as rifle/kevin/shooter).
func _attach_overhaul_libs() -> void:
	if anim_player == null or _rig_profile != RigProfile.UAL:
		return
	var lib := SharedAnimLibraries.shared_library("cinevva")
	if lib != null:
		if anim_player.has_animation_library("cinevva"):
			anim_player.remove_animation_library("cinevva")
		anim_player.add_animation_library("cinevva", lib)
		_has_cinevva = lib.has_animation("crouch_fwd") and lib.has_animation("sprint_enter")
	var lib2 := SharedAnimLibraries.shared_library("authored")
	if lib2 != null:
		if anim_player.has_animation_library("authored"):
			anim_player.remove_animation_library("authored")
		anim_player.add_animation_library("authored", lib2)
		_has_authored = lib2.has_animation("prone_crawl_forward") and lib2.has_animation("sprint_stop")

## Load the WZ pack library as "wz" (UAL rig only, shared/cached
## like cinevva/authored; packed-bot path re-attaches through here).
func _attach_wz_library() -> void:
	if anim_player == null or _rig_profile != RigProfile.UAL:
		return
	# The shared "wz" library already carries the six authored
	# clips (pre-merged by tools/build_shared_anim_libraries.gd,
	# the merge this function used to redo per spawn). It is
	# attached as-is and never mutated — wzfix duplicates clips
	# before grip-fixing them.
	var lib := SharedAnimLibraries.shared_library("wz")
	if lib == null:
		return
	_has_wz = lib.has_animation("walk_to_sprint") and lib.has_animation("pivot_left_90")
	_has_wz_authored = true
	for clip_name in ["WZ_Sprint_Enter", "WZ_Sprint_Stop",
			"WZ_Sprint_Stop_Left", "WZ_Sprint_Stop_Right",
			"WZ_Run_Pivot_Left", "WZ_Run_Pivot_Right"]:
		if not lib.has_animation(clip_name):
			_has_wz_authored = false
	if anim_player.has_animation_library("wz"):
		anim_player.remove_animation_library("wz")
	anim_player.add_animation_library("wz", lib)

## Authored clips play at their authored durations (scale 1.0);
## the cinevva/authored fallbacks keep the profile scales.
func _sprint_enter_scale() -> float:
	return 1.0 if _has_wz_authored else SPRINT_ENTER_SCALE

func _sprint_stop_scale() -> float:
	return 1.0 if _has_wz_authored else SPRINT_STOP_SCALE

func _sprint_enter_secs() -> float:
	return WZ_AUTHORED_SPRINT_ENTER_SECS if _has_wz_authored \
		else float(BlendEngine.WZ_SPRINT_ENTER["duration"])

func _sprint_stop_secs() -> float:
	return WZ_AUTHORED_SPRINT_STOP_SECS if _has_wz_authored \
		else float(BlendEngine.WZ_SPRINT_STOP["duration"])

## Grip-fixed copies of the six authored clips ("wzfix" library,
## slidefix/jumpfix pattern): the authored arm tracks swing free
## (idle/sprint arm swing), which drops the rifle to the waist and
## pops the upper arm ~72 deg in one frame at sprint-stop entry
## (blend-engine test + showcase stills). Legs/pelvis/spine keep
## the authored motion; both arm chains + fingers take the grip
## pose + muzzle fix seat the gun (no per-key CCD: the authored
## spine counterbalance flips the CCD elbow branch mid-clip,
## measured 72-83 deg one-frame upperarm pops). The
## source clips in "wz" are never modified; the tree prefers the
## wzfix copies, then the raw wz clips, then cinevva/authored.
## Preferred source for an authored clip: grip-fixed copy, then
## the raw authored clip, then the pre-pack fallback.
func _wz_authored_source(clip_name: String, fallback: String) -> String:
	if anim_library_has("wzfix/" + clip_name):
		return "wzfix/" + clip_name
	if anim_library_has("wz/" + clip_name):
		return "wz/" + clip_name
	return fallback

func _build_wz_authored_fix_clips() -> void:
	if _rig_profile != RigProfile.UAL or not _has_wz_authored:
		return
	var cache_key := "wzfix|%d" % _rig_profile
	var cached := _derived_lib(cache_key)
	if cached != null:
		_attach_derived_lib("wzfix", cached)
		return
	var grip_clip: Animation = _find_grip_clip()
	if grip_clip == null:
		push_warning("[TryHards] CharacterAnimation: no grip source — WZ authored clips keep their authored arms")
		return
	var arm_bones: Array = ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] \
		+ UAL_JUMP_FINGER_BONES_L + UAL_SLIDE_FINGER_BONES
	var grip_quats := {}
	for bone in arm_bones:
		var track := _rotation_track(grip_clip, String(bone))
		if track >= 0 and grip_clip.track_get_key_count(track) > 0:
			grip_quats[String(bone)] = grip_clip.track_get_key_value(track, 0)
	if grip_quats.is_empty():
		return
	var lib := AnimationLibrary.new()
	for clip_name in ["WZ_Sprint_Enter", "WZ_Sprint_Stop",
			"WZ_Sprint_Stop_Left", "WZ_Sprint_Stop_Right",
			"WZ_Run_Pivot_Left", "WZ_Run_Pivot_Right"]:
		if not anim_library_has("wz/" + clip_name):
			continue
		var fixed: Animation = (anim_player.get_animation("wz/" + clip_name) as Animation).duplicate()
		overwrite_arm_tracks(fixed, grip_quats)
		apply_muzzle_fix(fixed, skeleton, true)
		fixed.loop_mode = Animation.LOOP_NONE
		lib.add_animation(clip_name, fixed)
	if lib.get_animation_list().is_empty():
		return
	_store_derived_lib(cache_key, lib)
	_attach_derived_lib("wzfix", lib)

## Load the wired full-body subset as "wzfull" + grip-fixed
## "wzfullfix" copies (same pattern as wzfix). Packed-bot path
## re-attaches through here.
func _attach_wz_fullbody() -> void:
	if anim_player == null or _rig_profile != RigProfile.UAL:
		return
	var lib := SharedAnimLibraries.shared_library("wzfull")
	if lib != null:
		if anim_player.has_animation_library("wzfull"):
			anim_player.remove_animation_library("wzfull")
		anim_player.add_animation_library("wzfull", lib)
		_has_wz_fullbody = true
		for clip_name in WZ_FULLBODY_CLIPS:
			if not lib.has_animation(clip_name):
				_has_wz_fullbody = false
	_build_wz_fullbody_fix_clips()

func _build_wz_fullbody_fix_clips() -> void:
	if _rig_profile != RigProfile.UAL or not _has_wz_fullbody:
		return
	var cache_key := "wzfullfix|%d" % _rig_profile
	var cached := _derived_lib(cache_key)
	if cached != null:
		_attach_derived_lib("wzfullfix", cached)
		return
	var grip_clip: Animation = _find_grip_clip()
	if grip_clip == null:
		return
	var arm_bones: Array = ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] \
		+ UAL_JUMP_FINGER_BONES_L + UAL_SLIDE_FINGER_BONES
	var grip_quats := {}
	for bone in arm_bones:
		var track := _rotation_track(grip_clip, String(bone))
		if track >= 0 and grip_clip.track_get_key_count(track) > 0:
			grip_quats[String(bone)] = grip_clip.track_get_key_value(track, 0)
	if grip_quats.is_empty():
		return
	var lib := AnimationLibrary.new()
	for clip_name in WZ_FULLBODY_CLIPS:
		if not anim_library_has("wzfull/" + clip_name):
			continue
		var fixed: Animation = (anim_player.get_animation("wzfull/" + clip_name) as Animation).duplicate()
		overwrite_arm_tracks(fixed, grip_quats)
		apply_muzzle_fix(fixed, skeleton, true)
		lib.add_animation(clip_name, fixed)
	if lib.get_animation_list().is_empty():
		return
	_store_derived_lib(cache_key, lib)
	_attach_derived_lib("wzfullfix", lib)

## Preferred full-body source: grip-fixed copy, then raw clip.
func _wz_fullbody_source(clip_name: String) -> String:
	if anim_library_has("wzfullfix/" + clip_name):
		return "wzfullfix/" + clip_name
	if anim_library_has("wzfull/" + clip_name):
		return "wzfull/" + clip_name
	return ""

## Attach the consolidated blendspace library as "bs8", from the
## shared container (SharedAnimLibraries prefix "bs8", folded in
## 2026-12-21). The same instance is shared by every
## player/bot/remote (playback never mutates an Animation; the only
## runtime mutation is _loop_clip setting loop_mode, idempotent and
## already the pattern for the other shared libraries). Packed-bot
## path re-attaches through here (pack() drops runtime libraries).
func _attach_blendspace_library() -> void:
	if anim_player == null or _rig_profile != RigProfile.UAL:
		return
	if _bs8_lib_cache == null:
		_bs8_lib_cache = SharedAnimLibraries.shared_library("bs8")
		if _bs8_lib_cache != null:
			perf_bs8_lib_loads += 1
	if _bs8_lib_cache == null:
		return
	if anim_player.has_animation_library("bs8"):
		anim_player.remove_animation_library("bs8")
	anim_player.add_animation_library("bs8", _bs8_lib_cache)
	_has_bs8 = _bs8_lib_cache.has_animation("WZ_Walk_Diagonal_Fwd_Left") \
		and _bs8_lib_cache.has_animation("lean_right")
	_build_bs8_fix_clips()

## Grip-fixed copies of the wired harvested samples ("bs8fix",
## wzfullfix pattern): raw WZ arms swing free, which drops the
## rifle; legs/pelvis/spine keep the harvested motion, arm chains
## take the grip pose + muzzle fix. Crouch copies additionally
## recenter pelvis XZ onto the Crouch_Idle mean (rigfix pattern —
## raw diagonal means sit up to 0.24 m off centre). Built once,
## shared via the derived-library cache. Source samples in "bs8"
## are never modified.
func _build_bs8_fix_clips() -> void:
	if _rig_profile != RigProfile.UAL or not _has_bs8:
		return
	var cache_key := "bs8fix|%d" % _rig_profile
	var cached := _derived_lib(cache_key)
	if cached != null:
		_attach_derived_lib("bs8fix", cached)
		return
	var grip_clip: Animation = _find_grip_clip()
	if grip_clip == null:
		return
	var arm_bones: Array = ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
		"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] \
		+ UAL_JUMP_FINGER_BONES_L + UAL_SLIDE_FINGER_BONES
	var grip_quats := {}
	for bone in arm_bones:
		var track := _rotation_track(grip_clip, String(bone))
		if track >= 0 and grip_clip.track_get_key_count(track) > 0:
			grip_quats[String(bone)] = grip_clip.track_get_key_value(track, 0)
	if grip_quats.is_empty():
		return
	var idle_mean := Vector2(0.035, -0.281)
	if anim_library_has("extra/Crouch_Idle"):
		idle_mean = _pelvis_world_mean_xz(anim_player.get_animation("extra/Crouch_Idle"))
	var lib := AnimationLibrary.new()
	for clip_name in BS8_FIX_CLIPS:
		if not anim_library_has("bs8/" + clip_name):
			continue
		var fixed: Animation = (anim_player.get_animation(
			"bs8/" + clip_name) as Animation).duplicate()
		if clip_name.begins_with("WZ_Crouch_"):
			_recenter_pelvis_xz(fixed, idle_mean)
		overwrite_arm_tracks(fixed, grip_quats)
		apply_muzzle_fix(fixed, skeleton, true)
		fixed.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(clip_name, fixed)
	if lib.get_animation_list().is_empty():
		return
	_store_derived_lib(cache_key, lib)
	_attach_derived_lib("bs8fix", lib)

## Preferred harvested-sample source: grip-fixed copy, then raw.
func _bs8_source(clip_name: String) -> String:
	if anim_library_has("bs8fix/" + clip_name):
		return "bs8fix/" + clip_name
	if anim_library_has("bs8/" + clip_name):
		return "bs8/" + clip_name
	return ""

## Apply a bone filter to a Blend2/OneShot/Add2 node. An EMPTY
## list must not be enabled (grip/mask audit 2026-12-24 D6): an
## enabled-but-empty filter is not the coded full-body fallback
## the build warning promises — disable filtering explicitly so
## the node really is full-body.
static func _apply_bone_filter(node: AnimationNode, filters: PackedStringArray) -> void:
	if filters.is_empty():
		node.filter_enabled = false
		node.filters = PackedStringArray()
	else:
		node.filter_enabled = true
		node.filters = filters

## Per-bone filters for the additive lean Add2: ONLY the spine
## chain (spine_01/02/03, neck_01, Head) — legs, pelvis and arms
## are never touched by the lean delta, whatever the lean clip
## contains. Paths derived like _upper_body_filters.
func _lean_bone_filters() -> PackedStringArray:
	var paths := PackedStringArray()
	if skeleton == null or anim_player == null or anim_player.owner == null:
		return paths
	var root_path: String = anim_player.owner.get_path_to(skeleton)
	for bone in ["spine_01", "spine_02", "spine_03", "neck_01", "Head"]:
		if skeleton.find_bone(bone) >= 0:
			paths.append(root_path + ":" + bone)
	return paths

## Grip/Foregrip markers on the rifle prop (§4 marker contract, body
## side). Created with the prop; re-ensured on the packed path.
func _ensure_gun_markers() -> void:
	if _rifle_prop == null:
		return
	# Grip offset node (packed-scene path: create + reparent rifle).
	_weapon_grip_offset = _rifle_prop.get_node_or_null("WeaponGripOffset") as Node3D
	if _weapon_grip_offset == null:
		_weapon_grip_offset = Node3D.new()
		_weapon_grip_offset.name = "WeaponGripOffset"
		_rifle_prop.add_child(_weapon_grip_offset)
		var rifle_node := _rifle_prop.get_node_or_null("Rifle")
		if rifle_node != null and rifle_node.get_parent() == _rifle_prop:
			_rifle_prop.remove_child(rifle_node)
			_weapon_grip_offset.add_child(rifle_node)
	var host: Node = _weapon_grip_offset
	_grip_marker = host.get_node_or_null("Grip") as Marker3D
	if _grip_marker == null:
		_grip_marker = _rifle_prop.get_node_or_null("Grip") as Marker3D
	if _grip_marker == null:
		_grip_marker = Marker3D.new()
		_grip_marker.name = "Grip"
		_grip_marker.position = GRIP_MARKER_POS
		host.add_child(_grip_marker)
	_foregrip_marker = host.get_node_or_null("Foregrip") as Marker3D
	if _foregrip_marker == null:
		_foregrip_marker = _rifle_prop.get_node_or_null("Foregrip") as Marker3D
	if _foregrip_marker == null:
		_foregrip_marker = Marker3D.new()
		_foregrip_marker.name = "Foregrip"
		_foregrip_marker.position = FOREGRIP_MARKER_POS
		host.add_child(_foregrip_marker)
	_muzzle_marker = host.get_node_or_null("Muzzle") as Marker3D
	if _muzzle_marker == null:
		_muzzle_marker = _rifle_prop.get_node_or_null("Muzzle") as Marker3D
	if _muzzle_marker == null:
		_muzzle_marker = Marker3D.new()
		_muzzle_marker.name = "Muzzle"
		host.add_child(_muzzle_marker)
	# Always re-seat: a packed scene can carry stale marker positions
	# from an older prop tuning.
	_grip_marker.position = GRIP_MARKER_POS
	_foregrip_marker.position = _fore_marker_pos
	_muzzle_marker.position = _muzzle_marker_pos
	for marker in [_grip_marker, _foregrip_marker, _muzzle_marker]:
		if marker.get_parent() != host:
			marker.get_parent().remove_child(marker)
			host.add_child(marker)
	if hand_ik_driver != null:
		hand_ik_driver.set_targets(GRIP_MARKER_POS, _fore_marker_pos)

## §6 marker accessors (WorldModel / bot + remote fire origin).
func grip_marker() -> Marker3D:
	return _grip_marker

func foregrip_marker() -> Marker3D:
	return _foregrip_marker

func muzzle_marker() -> Marker3D:
	return _muzzle_marker

## Per-weapon TPS model (TpsWeaponHold): show this gun's own model
## on the body and move the Foregrip/Muzzle markers + left-hand IK
## target to its measured hardpoints. Called by WorldModel on
## spawn/swap/snapshot weapon change. Unknown id keeps the current
## model and warns (never a placeholder swap). Models build once
## per gun and toggle visible, so a swap is free after first use.
func set_tps_weapon(gun_id: String) -> bool:
	if gun_id == _tps_weapon_id and not _tps_models.is_empty():
		return true
	var prof := TPS_HOLD.profile_for(gun_id)
	if prof.is_empty():
		push_warning("[TryHards] CharacterAnimation: no TPS profile for gun '%s' — keeping current model" % gun_id)
		return false
	if _weapon_grip_offset == null:
		_ensure_gun_markers()
	if _weapon_grip_offset == null:
		return false
	var pid: String = prof["profile_id"]
	if not _tps_models.has(pid):
		var model := _build_tps_model(prof)
		if model == null:
			return false
		_tps_models[pid] = model
	for id in _tps_models:
		(_tps_models[id] as Node3D).visible = id == pid
	# The generic rifle hides once a real gun is named.
	var generic := _weapon_grip_offset.get_node_or_null("Rifle") as Node3D
	if generic != null:
		generic.visible = false
	_tps_weapon_id = gun_id
	_apply_tps_camo()
	_fore_marker_pos = prof["foregrip_pos"]
	_fore_contact_pos = prof["fore_contact_pos"]
	_muzzle_marker_pos = prof["muzzle_pos"]
	if _foregrip_marker != null:
		_foregrip_marker.position = _fore_marker_pos
	if _muzzle_marker != null:
		_muzzle_marker.position = _muzzle_marker_pos
	if hand_ik_driver != null:
		hand_ik_driver.set_targets(GRIP_MARKER_POS, _grip_corr_q * _fore_marker_pos)
	return true

func tps_weapon_id() -> String:
	return _tps_weapon_id

## Set this body's gun finish and dress every built TPS model
## (merged mesh is shared, material overrides are per-instance, so
## other bodies are untouched). Matte restores originals exactly.
func set_tps_camo(camo_id: String) -> void:
	_tps_camo_id = camo_id if WeaponCamo.is_valid_id(camo_id) \
		else WeaponCamo.DEFAULT_ID
	_apply_tps_camo()

func tps_camo_id() -> String:
	return _tps_camo_id

func _apply_tps_camo() -> void:
	for id in _tps_models:
		WeaponCamo.apply_to_root(_tps_models[id], _tps_camo_id)

## Visible TPS gun model node (tests/captures), or null on generic.
func tps_weapon_model() -> Node3D:
	var pid := TPS_HOLD.profile_id_for(_tps_weapon_id)
	return _tps_models.get(pid, null)

func _build_tps_model(prof: Dictionary) -> Node3D:
	var path: String = prof["path"]
	if not ResourceLoader.exists(path):
		push_warning("[TryHards] CharacterAnimation: TPS gun GLB missing: " + path)
		return null
	var scene: PackedScene = _tps_scene_cache.get(path, null)
	if scene == null:
		scene = ResourceLoader.load(path) as PackedScene
		if scene != null:
			_tps_scene_cache[path] = scene
	if scene == null:
		push_warning("[TryHards] CharacterAnimation: TPS gun GLB failed: " + path)
		return null
	var root := Node3D.new()
	root.name = "TpsGun_" + String(prof["profile_id"])
	root.transform = prof["model_xf"]
	_weapon_grip_offset.add_child(root)
	var model: Node = scene.instantiate()
	model.name = "Model"
	root.add_child(model)
	if bool(prof.get("black", false)):
		TryHardsFpvBsRig.apply_black_materials(model)
	var hide_name: String = prof["hide_node"]
	if hide_name != "":
		var dup := model.find_child(hide_name, true, false) as Node3D
		if dup != null:
			dup.visible = false
	# D9 magazine is authored dropped below the grip; seat it along
	# its axis (FPV profile mag_seat, mapped to grip-offset space).
	var mag_name: String = prof["mag_node"]
	var mag_seat: Vector3 = prof["mag_seat_tps"]
	if mag_name != "" and mag_seat.length() > 0.0001 and is_inside_tree():
		var mag := model.find_child(mag_name, true, false) as Node3D
		if mag != null:
			var seat_world: Vector3 = _weapon_grip_offset.global_transform.basis * mag_seat
			mag.global_transform = Transform3D(Basis.IDENTITY, seat_world) * mag.global_transform
	_merge_tps_gun(root, model, prof)
	return root

## Merge a TPS gun's part meshes into one ArrayMesh (surface per
## material): a CAR-15 GLB is ~20 draws PER BOT — at 20 bots that
## alone was hundreds of draws. The magazine subtree stays live
## (reload animates it); everything else is rigid in hand space.
func _merge_tps_gun(root: Node3D, model: Node, prof: Dictionary) -> void:
	var pid: String = prof["profile_id"]
	var mag_name: String = prof["mag_node"]
	var hide_name: String = prof["hide_node"]
	var mesh: ArrayMesh = _tps_merged_cache.get(pid, null)
	var parts: Array = [] # [MeshInstance3D, Transform3D rel root]
	var stack: Array = [[model, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is Node3D and node != model:
			xf = xf * (node as Node3D).transform
		if node.name == hide_name and hide_name != "":
			continue
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			parts.append([node, xf])
		for child in node.get_children():
			stack.append([child, xf])
	if mesh == null:
		var by_mat: Dictionary = {}
		for part in parts:
			var mi: MeshInstance3D = part[0]
			if mag_name != "" and (mi.name == mag_name or _is_descendant_named(mi, mag_name)):
				continue
			var xf: Transform3D = part[1]
			for surf in mi.mesh.get_surface_count():
				var mat: Material = mi.get_surface_override_material(surf)
				if mat == null:
					mat = mi.mesh.surface_get_material(surf)
				var arrays := mi.mesh.surface_get_arrays(surf)
				var bucket: Dictionary = by_mat.get(mat, {})
				if bucket.is_empty():
					bucket = {"v": PackedVector3Array(), "n": PackedVector3Array(),
						"uv": PackedVector2Array(), "c": PackedColorArray(),
						"i": PackedInt32Array()}
					by_mat[mat] = bucket
				# Packed arrays retrieved from a Dictionary are
				# copies: append to locals and write back, or the
				# bucket stays empty and the merged gun is 0 tris
				# (only the live magazine rendered, 2026-12-20).
				var bv: PackedVector3Array = bucket["v"]
				var bn: PackedVector3Array = bucket["n"]
				var buv: PackedVector2Array = bucket["uv"]
				var bc: PackedColorArray = bucket["c"]
				var bi: PackedInt32Array = bucket["i"]
				var base: int = bv.size()
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
				var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
				var cols: Variant = arrays[Mesh.ARRAY_COLOR]
				for i in verts.size():
					bv.append(xf * verts[i])
					bn.append(
						(xf.basis * (normals[i] if normals != null else Vector3.UP)).normalized())
					buv.append(uvs[i] if uvs != null else Vector2.ZERO)
					bc.append(cols[i] if cols != null else Color.WHITE)
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if idx.is_empty():
					for i in verts.size():
						bi.append(base + i)
				else:
					for i in idx:
						bi.append(base + i)
				bucket["v"] = bv
				bucket["n"] = bn
				bucket["uv"] = buv
				bucket["c"] = bc
				bucket["i"] = bi
		if by_mat.is_empty():
			return
		mesh = ArrayMesh.new()
		for mat in by_mat:
			var bucket: Dictionary = _decimate_bucket(by_mat[mat], 0.01)
			if (bucket["i"] as PackedInt32Array).is_empty():
				continue # decimation ate every tri (tiny detail bucket)
			var out: Array = []
			out.resize(Mesh.ARRAY_MAX)
			out[Mesh.ARRAY_VERTEX] = bucket["v"]
			out[Mesh.ARRAY_NORMAL] = bucket["n"]
			out[Mesh.ARRAY_TEX_UV] = bucket["uv"]
			out[Mesh.ARRAY_COLOR] = bucket["c"]
			out[Mesh.ARRAY_INDEX] = bucket["i"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		_tps_merged_cache[pid] = mesh
		var tris := 0
		for surf in mesh.get_surface_count():
			tris += (mesh.surface_get_arrays(surf)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("[TPSGun] %s merged %d tris, %d surfaces" % [pid, tris, mesh.get_surface_count()])
	var merged := MeshInstance3D.new()
	merged.name = "MergedGun"
	merged.mesh = mesh
	merged.custom_aabb = mesh.get_aabb()
	merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(merged)
	for part in parts:
		var mi: MeshInstance3D = part[0]
		if mag_name != "" and (mi.name == mag_name or _is_descendant_named(mi, mag_name)):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		mi.visible = false

## Vertex-cluster decimation for TPS guns: the FPV models are
## 14-44k tris; third-person at 7-30 m needs a fraction. Weld
## verts onto a 1 cm grid, drop degenerate tris. Silhouette and
## materials survive; fine detail (screws, rails) melts — that
## detail was invisible on a bot anyway.
static func _decimate_bucket(bucket: Dictionary, cell: float) -> Dictionary:
	var verts: PackedVector3Array = bucket["v"]
	var normals: PackedVector3Array = bucket["n"]
	var uvs: PackedVector2Array = bucket["uv"]
	var cols: PackedColorArray = bucket["c"]
	var idx: PackedInt32Array = bucket["i"]
	var remap: Dictionary = {}
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_c := PackedColorArray()
	var mapped := PackedInt32Array()
	mapped.resize(verts.size())
	for i in verts.size():
		var key := Vector3i((verts[i] / cell).round())
		var id: int = remap.get(key, -1)
		if id < 0:
			id = out_v.size()
			remap[key] = id
			out_v.append(verts[i])
			out_n.append(normals[i])
			out_uv.append(uvs[i])
			out_c.append(cols[i])
		mapped[i] = id
	var out_i := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var a := mapped[idx[t]]
		var b := mapped[idx[t + 1]]
		var c := mapped[idx[t + 2]]
		if a == b or b == c or a == c:
			continue
		out_i.append_array([a, b, c])
	return {"v": out_v, "n": out_n, "uv": out_uv, "c": out_c, "i": out_i}

## Far-tier bots: gun is a few pixels — hide it (body reads).
func set_tps_gun_visible(on: bool) -> void:
	for id in _tps_models:
		(_tps_models[id] as Node3D).visible = on and id == TPS_HOLD.profile_id_for(_tps_weapon_id)

func _is_descendant_named(node: Node, ancestor_name: String) -> bool:
	var n := node.get_parent()
	while n != null:
		if n.name == ancestor_name:
			return true
		n = n.get_parent()
	return false

func _create_hand_ik() -> void:
	if skeleton == null or skeleton.get_node_or_null("HandIKDriver") != null:
		if skeleton != null:
			hand_ik_driver = skeleton.get_node_or_null("HandIKDriver") as HandIKDriver
		return
	hand_ik_driver = HandIKDriver.new()
	hand_ik_driver.name = "HandIKDriver"
	skeleton.add_child(hand_ik_driver)
	_ensure_gun_markers()

func _create_foot_ik() -> void:
	if skeleton == null or skeleton.get_node_or_null("FootIKDriver") != null:
		if skeleton != null:
			foot_ik_driver = skeleton.get_node_or_null("FootIKDriver") as FootIKDriver
		return
	foot_ik_driver = FootIKDriver.new()
	foot_ik_driver.name = "FootIKDriver"
	skeleton.add_child(foot_ik_driver)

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
	# Rig profile first (Cinevva vs UAL): the slide fix, the rifle
	# prop and the upper-body filter all read it.
	_detect_rig_profile()
	# UAL rig: the merged UAL library (Stream B) becomes the "extra"
	# library, replacing any passed extra_library — a Cinevva extra
	# (Mixamo skeleton) is wrong on the UAL rig. The slide's grip
	# source (Pistol_Aim_Neutral) lives here, as does UAL locomotion.
	if _rig_profile == RigProfile.UAL:
		if extra_library != null:
			push_warning("[TryHards] CharacterAnimation: UAL rig — passed extra_library replaced by the merged UAL library")
		var ual_lib := SharedAnimLibraries.shared_library("extra")
		if ual_lib != null:
			# The passed extra_library was already added as
			# "extra" above — remove it first, or the add errors
			# ("Can't add animation library twice with name:
			# extra") and the UAL library never lands.
			if anim_player.has_animation_library("extra"):
				anim_player.remove_animation_library("extra")
			anim_player.add_animation_library("extra", ual_lib)
		else:
			push_warning("[TryHards] CharacterAnimation: shared UAL library missing — grip source and UAL locomotion unavailable")
	# Rifle library (Step 2): retargeted Layer B clips on UAL.
	_attach_rifle_library()
	_attach_overhaul_libs()
	_attach_wz_library()
	_build_wz_authored_fix_clips()
	_attach_wz_fullbody()
	_attach_fresh_jump_library()
	_attach_blendspace_library()
	# Slide fix (BUILD 11, Stream C): grip-pose copies of the slide
	# chain + the rifle prop — must exist before _build_tree() wires
	# the SlideStart/Slide/Exit OneShots to them.
	_build_slide_fix_clips()
	# Rig-overhaul derived clips (recentered crouch 8-way, +Z prone
	# hold/entry/exit, grip-fixed jump start/land) — must exist
	# before _build_tree() wires the crouch/prone BlendSpace2Ds and
	# the transient OneShots. Falls back to the old LayToIdle prone
	# clips when the overhaul libraries are missing.
	_build_rigfix_clips()
	if not _has_prone:
		_build_prone_clips()
	# Jump fix (BUILD 11, Stream B, Stage 3): grip-pose copies of the
	# jump chain — must exist before _build_tree() wires the Jump
	# OneShot to the fixed clip.
	_build_jump_fix_clips()
	# Aim/fire fix (BUILD 11, Stream G): muzzle-fixed copies of the
	# pistol aim + shoot clips — must exist before _build_tree() wires
	# the Fire OneShot to its fallback.
	_build_aim_fix_clips()
	_build_rifle_prop()
	# Twist driver runs after the animation, every frame.
	twist_driver = TwistDriver.new()
	twist_driver.name = "TwistDriver"
	skeleton.add_child(twist_driver)
	# Additive driver (BlendEngine layer: recoil kick + sway), same pattern.
	additive_driver = AdditiveDriver.new()
	additive_driver.name = "AdditiveDriver"
	skeleton.add_child(additive_driver)
	# Draw driver (BUILD 13 Stream V): the procedural over-the-shoulder
	# reach for weapon draws, same SkeletonModifier3D pattern.
	draw_driver = DrawDriver.new()
	draw_driver.name = "DrawDriver"
	skeleton.add_child(draw_driver)
	# Foot IK before hand IK: plants feet on slopes/steps after the
	# additive layer; pelvis untouched so grips never move.
	_create_foot_ik()
	# Hand IK (Step 2 Layer C) last, so it closes the hand-to-marker
	# gap after additive/draw have moved the arms.
	_create_hand_ik()
	# The driver must apply AFTER the AnimationTree has written the
	# frame's pose: the engine does not reliably auto-invoke
	# _process_modification after the tree in this setup (measured,
	# out/b13v-diag2.log — the auto read showed no change while a
	# manual call moved the hand 0.20 m back). So this node runs its
	# _process LATE (priority 100, the viewmodel-arms pattern) and
	# drives the modifier by hand. The tree rewrites the poses every
	# frame, so the delta is applied exactly once per frame and can
	# never accumulate.
	process_priority = 100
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

## Rig profile detection (BUILD 11, Stream C). UAL's skeleton carries
## "pelvis" / "spine_01" / "hand_r"; Cinevva's carries "mixamorig_Hips"
## / "Spine1" / "mixamorig_RightHand". Sets every profile value the
## slide fix, the rifle prop and the upper-body filter read, plus the
## slide clip defaults (the imported UAL clip names lose the "_Loop"
## suffix: Slide_Loop imports as "Slide", Pistol_Aim_Neutral keeps its
## name). Unknown rigs keep the Cinevva profile and warn.
func _detect_rig_profile() -> void:
	if skeleton == null:
		return
	if skeleton.find_bone("pelvis") >= 0:
		_rig_profile = RigProfile.UAL
		# Slide clips live in the merged UAL library (added as "extra"),
		# NOT on the rig's own player (the UAL1 rig has no Slide clips),
		# so the profile names carry the "extra/" prefix — the slidefix
		# source lookup resolves them there. (Stream B, BUILD 11.)
		_prof_slide_start = "extra/Slide_Start"
		_prof_slide_hold = "extra/Slide"
		_prof_slide_exit = "extra/Slide_Exit"
		# UAL has no rifle aim clip; the pistol aim (UAL1) is the grip
		# source — forward-extended arm, hand at chest height 0.40 m
		# forward, middle finger curled 73.7 deg around a grip, index
		# extended (measured 2026-12-06, probe_ual1_aim.gd). Try the
		# rig's own library first, then the extra library (B's merged
		# UAL1+UAL2 layout decides where it lands).
		_prof_grip_sources = ["Pistol_Aim_Neutral", "extra/Pistol_Aim_Neutral"]
		_prof_arm_bones = ["clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] + UAL_SLIDE_FINGER_BONES
		_prof_prop_bone = WEAPON_BONE_R
		_prof_spine_bone = "spine_01"
		# Prop roll (Stream H): 180 deg about the barrel axis — the
		# rifle's barrel/sights sit above the hand, magazine below
		# (see the _prof_prop_rotation comment above).
		_prof_prop_rotation = Vector3(0, 0, PI)
	elif skeleton.find_bone("mixamorig_Hips") >= 0:
		_rig_profile = RigProfile.CINEVVA
		_prof_slide_start = "Slide Start"
		_prof_slide_hold = "Slide"
		_prof_slide_exit = "Slide Exit"
		_prof_grip_sources = ["weapon/ads_idle"]
		_prof_arm_bones = ["mixamorig_RightShoulder", "mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand"]
		_prof_prop_bone = "mixamorig_RightWeapon"
		_prof_spine_bone = "Spine1"
	else:
		push_warning("[TryHards] CharacterAnimation: unknown skeleton (no pelvis / mixamorig_Hips) — keeping Cinevva slide profile")
		return
	_ensure_weapon_bones()
	# Authored clip defaults for the phase machine (the slidefix copies
	# replace these when the arm fix builds).
	_slide_start_clip = _prof_slide_start
	_slide_clip = _prof_slide_hold
	_slide_exit_clip = _prof_slide_exit

## Public rig-profile read for tests and the reel (Stream F): 0 = Cinevva, 1 = UAL.
func rig_profile() -> int:
	return _rig_profile

## Add hand_l_wep/hand_r_wep to the UAL skeleton (idempotent).
## Identity rest/pose relative to the hand bone: placement, grips,
## palm contact and HandIK targets are bit-identical to riding
## hand_r, which the before/after reel verifies. Appended at the
## end of the bone list so every existing bone index (skin binds,
## animation tracks, finger curl) keeps its meaning.
func _ensure_weapon_bones() -> void:
	if skeleton == null or _rig_profile != RigProfile.UAL:
		return
	for pair in [["hand_l", WEAPON_BONE_L], ["hand_r", WEAPON_BONE_R]]:
		if skeleton.find_bone(pair[1]) >= 0:
			continue
		var parent := skeleton.find_bone(pair[0])
		if parent < 0:
			continue
		var idx := skeleton.get_bone_count()
		skeleton.add_bone(pair[1])
		skeleton.set_bone_parent(idx, parent)
		skeleton.set_bone_rest(idx, Transform3D.IDENTITY)
		skeleton.set_bone_pose_position(idx, Vector3.ZERO)
		skeleton.set_bone_pose_rotation(idx, Quaternion.IDENTITY)
		skeleton.set_bone_pose_scale(idx, Vector3.ONE)
		skeleton.set_bone_enabled(idx, true)

## Weapon socket BoneAttachment3D for a side ("l"/"r"), or null.
func weapon_socket(side: String) -> BoneAttachment3D:
	return _left_weapon_socket if side == "l" else _rifle_prop

## (Re)bind the right socket to hand_r_wep and ensure the left
## support socket exists. Packed bots may carry a RifleProp bound
## to the old hand_r index; rebind, never rebuild the gun.
func _ensure_weapon_sockets() -> void:
	if skeleton == null or _rig_profile != RigProfile.UAL:
		return
	_ensure_weapon_bones()
	var right := skeleton.find_bone(WEAPON_BONE_R)
	if _rifle_prop != null and right >= 0:
		_rifle_prop.bone_idx = right
	var left := skeleton.find_bone(WEAPON_BONE_L)
	if left < 0:
		return
	_left_weapon_socket = skeleton.get_node_or_null("LeftWeaponSocket") as BoneAttachment3D
	if _left_weapon_socket == null:
		_left_weapon_socket = BoneAttachment3D.new()
		_left_weapon_socket.name = "LeftWeaponSocket"
		skeleton.add_child(_left_weapon_socket)
	_left_weapon_socket.bone_idx = left

## Upper-body filter: every bone at-or-below the profile spine bone's
## subtree (spine, neck, head, shoulders, arms, hands, fingers, weapon
## + twist bones). Derived from the real hierarchy, not a hardcoded
## name list, so it survives the 72-joint rig's extra bones and the
## UAL skeleton's different names (spine_01 vs Spine1).
func _upper_body_filters() -> PackedStringArray:
	var paths := PackedStringArray()
	if skeleton == null or anim_player == null or anim_player.owner == null:
		return paths
	var root_path: String = anim_player.owner.get_path_to(skeleton)
	var spine := -1
	for i in range(skeleton.get_bone_count()):
		# Exact name on UAL ("spine_01"); the Mixamo name carries a
		# prefix ("mixamorig_Spine1"), so match the suffix too.
		if skeleton.get_bone_name(i) == _prof_spine_bone or skeleton.get_bone_name(i).ends_with(_prof_spine_bone):
			spine = i
			break
	if spine == -1:
		push_warning("[TryHards] CharacterAnimation: no %s bone — upper-body filter falls back to name matching" % _prof_spine_bone)
		for i in range(skeleton.get_bone_count()):
			var n: String = skeleton.get_bone_name(i)
			if "spine" in n.to_lower() or "neck" in n.to_lower() or "head" in n.to_lower() or "clavicle" in n.to_lower() or "upperarm" in n.to_lower() or "lowerarm" in n.to_lower() or "hand" in n.to_lower() or "finger" in n.to_lower() or "thumb" in n.to_lower() or "weapon" in n.to_lower() or "Spine1" in n or "Spine2" in n or "Neck" in n or "Head" in n or "Shoulder" in n or "Arm" in n or "Hand" in n or "Finger" in n or "Thumb" in n or "Weapon" in n or "Twist" in n:
				paths.append(root_path + ":" + n)
		return paths
	# All descendants of the spine bone (children, grandchildren, ...) are upper body.
	for i in range(skeleton.get_bone_count()):
		var p := i
		while p != -1:
			if p == spine:
				paths.append(root_path + ":" + skeleton.get_bone_name(i))
				break
			p = skeleton.get_bone_parent(p)
	return paths

## --- Slide fix (BUILD 11, Stream C) ---
## The authored slide chain is a feet-first slide whose right hand
## does NOT hold a weapon, and no weapon rides the rig. Warzone's
## slide is one hand down, weapon in the other hand. Measured
## 2026-12-06 (probe_ual2_trk.gd, direct track sampling):
##   Cinevva hold: BOTH hands on the floor (LHand 0.11 m, RHand
##     0.12 m), hips 0.15-0.18 m.
##   UAL2 hold ("Slide", 2.00 s looping): left hand ON the floor
##     (0.009 m), right hand UP (0.44 m) but flung 0.50 m out to the
##     character's right side, fingers in a light 17-degree curl —
##     NOT a weapon carry. Pelvis 0.048 m, head 0.48 m, feet extended
##     forward (RFoot Z 0.84). So the UAL2 base pose already gives
##     "one hand down, body low"; the fix supplies the weapon hand.
## The fix, built at setup time so _build_tree() can wire to it:
##   1. Copies of the profile's Start / Hold / Exit clips with the
##      right-arm chain (+ right fingers on UAL) overwritten by a
##      grip pose — Cinevva: weapon/ads_idle (ADS rifle grip);
##      UAL: Pistol_Aim_Neutral (forward-extended aim arm, hand at
##      chest height 0.40 m forward, middle finger curled 73.7 deg
##      around a grip, index extended). Constant quaternions, first
##      == last key on every arm track. The left arm keeps its
##      authored motion (it plants on the floor in the Start, stays
##      down in the hold, lifts in the Exit). The copies live in a
##      runtime "slidefix" library (the "trimmed" death pattern);
##      the source clips are never modified. The hold copy is made
##      looping, so a slide that outlasts the clip never freezes
##      at its end pose.
##   2. A rifle prop on the profile's prop bone (see
##      _build_rifle_prop): the hand grips a real weapon, not air.
## Fallbacks: if no grip source is found the arm fix is skipped
## (the authored clips are used as-is) and setup still succeeds —
## the slide stays weaponless rather than breaking the rig.
## MUZZLE (fixed 2026-12-06, Stream G): the pistol-aim grip pointed
## the rifle's muzzle UP-BACK (0.04, 0.92, -0.40), 113.5 deg off
## forward — a prop rotation cannot fix it (levelling needs ~114 deg
## in the hand, which misaligns the grip). The slidefix copies now get
## the wrist-only per-key muzzle fix (apply_muzzle_fix): muzzle 0 deg
## at the sample time, 0-11 deg across the hold (measured,
## probe_muzzle_sweep.gd), hand position untouched.
func _rotation_track(anim: Animation, bone: String) -> int:
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		if str(anim.track_get_path(t)).ends_with(":" + bone):
			return t
	return -1

func _find_grip_clip() -> Animation:
	for candidate in _prof_grip_sources:
		if anim_library_has(String(candidate)):
			return anim_player.get_animation(String(candidate))
	return null

## --- Muzzle-direction fix (BUILD 11, Stream G) ---
## The pistol-aim grip (the slide/jump grip source) points the rifle
## prop's muzzle UP, not forward — measured 2026-12-06 by direct track
## sampling (out/probe_muzzle_g.gd): slide hold (0.04, 0.92, -0.40),
## 113.5 deg off forward; aim 100.5 deg; fire 109.6 deg; jump 85.7 deg.
## In every grip pose the muzzle sits ~96 deg from the forearm: the
## grip is authored for a pistol whose barrel aligns with a different
## hand axis than the rifle prop's +Z (the prop is NOT rotated — a prop
## rotation would misalign the grip, Stream C's 114-deg measurement).
## The fix is wrist-only: per-key rotations of hand_r (and hand_l on
## two-handed holds) that arc the muzzle onto the character's forward
## (+Z in skeleton space). Sweep (out/probe_muzzle_sweep.gd): hand-only
## lands the muzzle at 0.0 deg at the sample time and 0-11 deg across
## each clip, with ZERO hand displacement and the hand ending aligned
## with the forearm (aim 8.6 deg — a natural rifle grip). Distributing
## the rotation across shoulder/elbow was measured and REJECTED: it
## swings the hand up to 0.56 m off the authored stance and cocks the
## wrist 36-79 deg. The deltas are PER KEY (not one constant): the
## slide's torso reclines through Start/Exit, so one constant delta
## leaves the start 59 deg off at t=0.2; per-key deltas track it.
## The left hand gets the RIGHT hand's rotation, so it keeps its grip
## on the weapon (both hands rotate with the rifle, positions unchanged).
## UAL arm-chain bone names, for the grip-pose statics (the reel driver
## builds its fixed clips from the same API).
const UAL_ARM_BONES_R := ["clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]
const UAL_ARM_BONES_L := ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l"]

static func _rotation_track_static(anim: Animation, bone: String) -> int:
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		if str(anim.track_get_path(t)).ends_with(":" + bone):
			return t
	return -1

static func _in_subtree_static(skel: Skeleton3D, idx: int, ancestor_name: String) -> bool:
	var ancestor := skel.find_bone(ancestor_name)
	var p := idx
	while p != -1:
		if p == ancestor:
			return true
		p = skel.get_bone_parent(p)
	return false

static func _bone_local_static(anim: Animation, skel: Skeleton3D, idx: int, t: float) -> Transform3D:
	var rest: Transform3D = skel.get_bone_rest(idx)
	var pos: Vector3 = rest.origin
	var rot: Quaternion = rest.basis.get_rotation_quaternion()
	var scl: Vector3 = rest.basis.get_scale()
	var bone_name: String = skel.get_bone_name(idx)
	if anim != null:
		for ti in range(anim.get_track_count()):
			if not str(anim.track_get_path(ti)).ends_with(":" + bone_name):
				continue
			var type: int = anim.track_get_type(ti)
			if type == Animation.TYPE_POSITION_3D:
				pos = anim.position_track_interpolate(ti, t)
			elif type == Animation.TYPE_ROTATION_3D:
				rot = anim.rotation_track_interpolate(ti, t)
			elif type == Animation.TYPE_SCALE_3D:
				scl = anim.scale_track_interpolate(ti, t)
	return Transform3D(Basis(rot).scaled(scl), pos)

## Bone-global sampler (direct track sampling — the probe pattern, not
## the live tree). Bones at-or-below `spine_bone` come from `anim`;
## everything above it comes from `base_anim` when given (the
## upper-body-OneShot composition: aim/fire play over idle legs), else
## from `anim`. Missing tracks fall back to the rest pose.
static func sample_bone_global(anim: Animation, base_anim: Animation, skel: Skeleton3D, bone: String, t: float, spine_bone: String = "spine_01") -> Transform3D:
	var idx := skel.find_bone(bone)
	if idx < 0:
		return Transform3D()
	var use: Animation = anim
	if base_anim != null and not _in_subtree_static(skel, idx, spine_bone):
		use = base_anim
	var local := _bone_local_static(use, skel, idx, t)
	var parent := skel.get_bone_parent(idx)
	if parent < 0:
		return local
	return sample_bone_global(anim, base_anim, skel, skel.get_bone_name(parent), t, spine_bone) * local

## Angle (deg) between the rifle muzzle (hand_r global basis * +Z, prop
## rotation zero) and the character's forward (+Z in skeleton space).
static func muzzle_angle_deg(anim: Animation, base_anim: Animation, skel: Skeleton3D, t: float, spine_bone: String = "spine_01") -> float:
	var hg := sample_bone_global(anim, base_anim, skel, "hand_r", t, spine_bone)
	var m: Vector3 = (hg.basis * Vector3(0, 0, 1)).normalized()
	return rad_to_deg(m.angle_to(Vector3(0, 0, 1)))

## First-key rotation quats of the grip source for the given bones.
static func grip_pose_quats(player: AnimationPlayer, grip_name: String, bones: Array) -> Dictionary:
	var out := {}
	if player == null or not player.has_animation(grip_name):
		return out
	var grip: Animation = player.get_animation(grip_name)
	for bone in bones:
		var track := _rotation_track_static(grip, String(bone))
		if track >= 0 and grip.track_get_key_count(track) > 0:
			out[String(bone)] = grip.track_get_key_value(track, 0)
	return out

## Overwrite every key of the given bones' rotation tracks with the
## supplied quats (the slidefix/jumpfix grip overwrite, extracted).
static func overwrite_arm_tracks(anim: Animation, quats: Dictionary) -> void:
	for bone in quats:
		var track := _rotation_track_static(anim, String(bone))
		if track < 0:
			continue
		for k in range(anim.track_get_key_count(track)):
			anim.track_set_key_value(track, k, quats[bone])

## Per-key wrist fix (see the header above): for every key time of the
## hand tracks, arc the sampled muzzle onto `target` and pre-multiply
## the hand key by d = P^-1 * Q * P (P = the lowerarm's global basis),
## which rotates the hand by Q in skeleton space without moving it.
## Two-handed: hand_l gets hand_r's Q at each key time (keeps its grip
## on the weapon). Only the hand keys change — positions, fingers and
## the rest of the chain are untouched.
static func apply_muzzle_fix(anim: Animation, skel: Skeleton3D, two_handed: bool, base_anim: Animation = null, spine_bone: String = "spine_01", target: Vector3 = Vector3(0, 0, 1)) -> void:
	var hands: Array = ["hand_r"]
	if two_handed:
		hands.append("hand_l")
	# Pass 1: the right hand's correction Q at every key time of either
	# hand track, sampled from the UNMODIFIED clip.
	var key_times: Array = []
	for bone in hands:
		var track := _rotation_track_static(anim, String(bone))
		if track < 0:
			continue
		for k in range(anim.track_get_key_count(track)):
			var t: float = anim.track_get_key_time(track, k)
			if not key_times.has(t):
				key_times.append(t)
	if key_times.is_empty():
		return
	var q_by_time := {}
	for t in key_times:
		var hg := sample_bone_global(anim, base_anim, skel, "hand_r", float(t), spine_bone)
		var m: Vector3 = (hg.basis * Vector3(0, 0, 1)).normalized()
		if m.angle_to(target) > deg_to_rad(0.5):
			q_by_time[float(t)] = Quaternion(m, target)
		else:
			q_by_time[float(t)] = Quaternion.IDENTITY
	# Pass 2: pre-multiply each hand key by its per-key delta.
	for bone in hands:
		var track := _rotation_track_static(anim, String(bone))
		if track < 0:
			continue
		var parent_bone := "lowerarm_r" if String(bone) == "hand_r" else "lowerarm_l"
		for k in range(anim.track_get_key_count(track)):
			var t: float = anim.track_get_key_time(track, k)
			var q: Quaternion = q_by_time.get(t, Quaternion.IDENTITY)
			if q == Quaternion.IDENTITY:
				continue
			var pg := sample_bone_global(anim, base_anim, skel, parent_bone, t, spine_bone)
			var p_basis := Basis(pg.basis.get_rotation_quaternion())
			var d: Quaternion = (p_basis.inverse() * Basis(q) * p_basis).get_rotation_quaternion()
			var old_q: Quaternion = anim.track_get_key_value(track, k)
			anim.track_set_key_value(track, k, d * old_q)

## --- Rifle-grip pose (BUILD 11, Stream H) ---
## The pistol-aim grip puts BOTH hands bunched at the pistol grip
## (0.10 m apart) while the rifle's foregrip sits 0.32 m from the
## left hand — and the left shoulder is 0.80 m from the foregrip
## against a 0.547 m max arm reach, so no arm re-pose alone can reach
## it (measured 2026-12-07, out/b11-stream-h-measure.log). The fix is
## a designed rifle hold, baked per key into the fix clips with a
## two-bone CCD solve (shoulder + elbow only — the clavicle is NOT a
## free joint: letting the CCD spin it fakes the reach with a
## dislocated shoulder, measured 2026-12-07, out/b11-stream-h-ik.log):
##   1. Spine blade -30 deg about Y (left shoulder FORWARD, right
##      shoulder back — a rifle stance) + neck counter-rotation +30
##      deg so the head stays on target.
##   2. Butt against the (bladed) right shoulder, barrel at EYE level
##      (head Y - 0.05, a cheek weld). The rolled prop puts the barrel
##      0.22 m above the wrist, so the right wrist target is
##      (shoulder_R.x, barrel_Y - 0.22, shoulder_R.z + 0.455).
##   3. Left hand on the handguard (MID first, REAR fallback if the
##      CCD cannot converge — the jump's MID is unreachable at 113%
##      of max reach, so the jump uses REAR).
##   4. Hand orientations set to the grip bases (right: fingers down,
##      palm inward, +Z forward; left: fingers up toward the barrel,
##      +Z forward) — the muzzle ends forward, so the muzzle fix
##      that runs after this is a no-op or a fine-tune.
## Reads the starting pose from a pristine duplicate (the write-back
## would otherwise contaminate the next key's interpolation), writes
## the solved quats into the clip's rotation tracks at each key time.
## Returns a stats dict (keys solved, fallback count, max CCD error,
## max reach as a fraction of the arm) for the tests and the logs.
## UAL only (spine_01 / neck_01 / Head bone names); the builders gate
## the call on the UAL profile.
const GRIP_BLADE_DEG := -30.0
const GRIP_BARREL_ABOVE_WRIST := 0.22 # rolled prop: barrel above wrist
const GRIP_BUTT_BEHIND_GRIP := 0.455 # grip 0.455 m forward of the butt
const GRIP_ARM_MAX_REACH := 0.547 # UAL upperarm 0.274 + forearm 0.273
const GRIP_FORE_REAR_LOCAL := Vector3(0, -0.199, 0.138) # handguard rear, mesh z=0.45 (rolled prop)
const GRIP_FORE_MID_LOCAL := Vector3(0, -0.199, 0.250) # handguard mid, mesh z=0.65 (rolled prop)
const GRIP_FORE_WRIST_DROP := 0.05 # wrist sits just under the handguard

static func _grip_hand_basis_r() -> Basis:
	# Right-hand rifle-grip basis: fingers down, palm inward, +Z
	# forward (measured on aimfix/AimFixed).
	return Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1))

static func _grip_hand_basis_l() -> Basis:
	# Left hand on the handguard from below: fingers UP toward the
	# barrel, +Z forward.
	var ly := Vector3(0, 1, 0.25).normalized()
	var lz := Vector3(0, 0, 1)
	var lx := ly.cross(lz).normalized()
	lz = lx.cross(ly).normalized()
	return Basis(lx, ly, lz)

## FK with rotation overrides (sample_bone_global + an `ovr` dict of
## bone name -> Quaternion; the override REPLACES the track value).
## Track lookups go through `tcache` (bone -> {pos,rot,scale} track
## indices, built once per clip by _build_track_cache_static): the
## naive per-bone scan of every track made the union-of-keys bake
## take minutes (measured 2026-12-07 — a 4-minute setup run).
static func _build_track_cache_static(anim: Animation, skel: Skeleton3D) -> Dictionary:
	var cache := {}
	if skel != null:
		for bi in range(skel.get_bone_count()):
			cache[skel.get_bone_name(bi)] = {"pos": -1, "rot": -1, "scale": -1}
	for ti in range(anim.get_track_count()):
		var p: String = str(anim.track_get_path(ti))
		var colon: int = p.rfind(":")
		if colon < 0:
			continue
		var bone: String = p.substr(colon + 1)
		if not cache.has(bone):
			cache[bone] = {"pos": -1, "rot": -1, "scale": -1}
		var entry: Dictionary = cache[bone]
		match anim.track_get_type(ti):
			Animation.TYPE_POSITION_3D:
				entry["pos"] = ti
			Animation.TYPE_ROTATION_3D:
				entry["rot"] = ti
			Animation.TYPE_SCALE_3D:
				entry["scale"] = ti
	return cache

static func _bone_local_ovr_static(anim: Animation, skel: Skeleton3D, idx: int, t: float, ovr: Dictionary, tcache: Dictionary) -> Transform3D:
	var rest: Transform3D = skel.get_bone_rest(idx)
	var pos: Vector3 = rest.origin
	var rot: Quaternion = rest.basis.get_rotation_quaternion()
	var scl: Vector3 = rest.basis.get_scale()
	var bone_name: String = skel.get_bone_name(idx)
	if ovr.has(bone_name):
		rot = ovr[bone_name]
	elif anim != null:
		var entry: Dictionary = tcache.get(bone_name, {})
		var pos_tr: int = int(entry.get("pos", -1))
		var rot_tr: int = int(entry.get("rot", -1))
		var scl_tr: int = int(entry.get("scale", -1))
		if pos_tr >= 0:
			pos = anim.position_track_interpolate(pos_tr, t)
		if rot_tr >= 0:
			rot = anim.rotation_track_interpolate(rot_tr, t)
		if scl_tr >= 0:
			scl = anim.scale_track_interpolate(scl_tr, t)
		if entry.is_empty():
			# Cache miss (a track added after the cache was built):
			# fall back to the full scan.
			for ti in range(anim.get_track_count()):
				if not str(anim.track_get_path(ti)).ends_with(":" + bone_name):
					continue
				var type: int = anim.track_get_type(ti)
				if type == Animation.TYPE_POSITION_3D:
					pos = anim.position_track_interpolate(ti, t)
				elif type == Animation.TYPE_ROTATION_3D:
					rot = anim.rotation_track_interpolate(ti, t)
				elif type == Animation.TYPE_SCALE_3D:
					scl = anim.scale_track_interpolate(ti, t)
	return Transform3D(Basis(rot).scaled(scl), pos)

static func sample_bone_global_ovr(anim: Animation, base_anim: Animation, skel: Skeleton3D, bone: String, t: float, spine_bone: String, ovr: Dictionary, tc_main: Dictionary, tc_base: Dictionary) -> Transform3D:
	var idx := skel.find_bone(bone)
	if idx < 0:
		return Transform3D()
	var use: Animation = anim
	var tc: Dictionary = tc_main
	if base_anim != null and not _in_subtree_static(skel, idx, spine_bone):
		use = base_anim
		tc = tc_base
	var local := _bone_local_ovr_static(use, skel, idx, t, ovr, tc)
	var parent := skel.get_bone_parent(idx)
	if parent < 0:
		return local
	return sample_bone_global_ovr(anim, base_anim, skel, skel.get_bone_name(parent), t, spine_bone, ovr, tc_main, tc_base) * local

## Set a hand bone's local quat so its GLOBAL basis equals `desired`
## (orthonormalized quat composition — sampled globals carry the
## import scale, and get_rotation_quaternion() on a scaled basis is
## wrong; measured 2026-12-07, out/b11-stream-h-ik.log).
static func _set_hand_orientation_static(anim: Animation, base_anim: Animation, skel: Skeleton3D, t: float, spine_bone: String, ovr: Dictionary, hand_bone: String, parent_bone: String, desired: Basis, tc_main: Dictionary, tc_base: Dictionary) -> void:
	var pg: Basis = sample_bone_global_ovr(anim, base_anim, skel, parent_bone, t, spine_bone, ovr, tc_main, tc_base).basis.orthonormalized()
	var q_parent: Quaternion = pg.get_rotation_quaternion()
	var q_des: Quaternion = desired.orthonormalized().get_rotation_quaternion()
	ovr[hand_bone] = q_parent.inverse() * q_des

## CCD: rotate joints (distal -> proximal) to bring `end_bone` to
## `target`. The delta is computed in the world frame and applied in
## the joint's parent frame (the apply_muzzle_fix pattern:
## d = P^-1 * Q * P). Returns the final wrist-to-target error.
static func _ccd_arm_static(anim: Animation, base_anim: Animation, skel: Skeleton3D, t: float, spine_bone: String, ovr: Dictionary, joints: Array, end_bone: String, target: Vector3, tc_main: Dictionary, tc_base: Dictionary, iters: int = 30) -> float:
	var err := 999.0
	for it in range(iters):
		var wrist: Vector3 = sample_bone_global_ovr(anim, base_anim, skel, end_bone, t, spine_bone, ovr, tc_main, tc_base).origin
		err = wrist.distance_to(target)
		if err < 0.005:
			break
		for j in range(joints.size() - 1, -1, -1):
			var joint: String = joints[j]
			var jg := sample_bone_global_ovr(anim, base_anim, skel, joint, t, spine_bone, ovr, tc_main, tc_base)
			var w2: Vector3 = sample_bone_global_ovr(anim, base_anim, skel, end_bone, t, spine_bone, ovr, tc_main, tc_base).origin
			var a: Vector3 = w2 - jg.origin
			var b: Vector3 = target - jg.origin
			if a.length() < 0.001 or b.length() < 0.001:
				continue
			a = a.normalized()
			b = b.normalized()
			if a.angle_to(b) < 0.001:
				continue
			var q_world := Quaternion(a, b)
			var parent := skel.get_bone_parent(skel.find_bone(joint))
			var pg: Basis = Basis.IDENTITY
			if parent >= 0:
				pg = sample_bone_global_ovr(anim, base_anim, skel, skel.get_bone_name(parent), t, spine_bone, ovr, tc_main, tc_base).basis.orthonormalized()
			var d: Quaternion = (pg.inverse() * Basis(q_world) * pg).get_rotation_quaternion()
			var old_q: Quaternion = _bone_local_ovr_static(anim, skel, skel.find_bone(joint), t, ovr, tc_main).basis.orthonormalized().get_rotation_quaternion()
			ovr[joint] = d * old_q
	return err

## Rotation value of a bone's track at time t (interpolated), or the
## rest quat when the clip has no rotation track for the bone.
static func _rotation_at_static(anim: Animation, skel: Skeleton3D, bone: String, t: float, tc_main: Dictionary) -> Quaternion:
	var entry: Dictionary = tc_main.get(bone, {})
	var track: int = int(entry.get("rot", -1))
	if track < 0:
		track = _rotation_track_static(anim, bone)
	if track >= 0 and anim.track_get_key_count(track) > 0:
		return anim.rotation_track_interpolate(track, t)
	var idx := skel.find_bone(bone)
	if idx < 0:
		return Quaternion.IDENTITY
	return skel.get_bone_rest(idx).basis.get_rotation_quaternion()

## Write a solved quat into a bone's rotation track at time t (insert
## the key when the track has none at exactly t). Creates the track
## when the clip has none for the bone (the UAL aim/jump clips do not
## key spine_01 at all — its rotation is the rest pose — so the blade
## needs a track to live on; the path is derived from a sibling
## rotation track) and records it in the cache. Returns false only
## when no track can be made.
static func _set_rotation_key_static(anim: Animation, bone: String, t: float, quat: Quaternion, tc_main: Dictionary) -> bool:
	var entry: Dictionary = tc_main.get(bone, {})
	var track: int = int(entry.get("rot", -1))
	if track < 0:
		track = _rotation_track_static(anim, bone)
	if track < 0:
		var path := NodePath("")
		for ti in range(anim.get_track_count()):
			if anim.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
				var p: String = str(anim.track_get_path(ti))
				var colon: int = p.rfind(":")
				if colon >= 0:
					path = NodePath(p.substr(0, colon + 1) + bone)
					break
		if path == NodePath(""):
			return false
		track = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, path)
		if not tc_main.has(bone):
			tc_main[bone] = {"pos": -1, "rot": -1, "scale": -1}
		(tc_main[bone] as Dictionary)["rot"] = track
	for k in range(anim.track_get_key_count(track)):
		if absf(anim.track_get_key_time(track, k) - t) < 0.000001:
			anim.track_set_key_value(track, k, quat)
			return true
	anim.track_insert_key(track, t, quat)
	return true

## Per-key rifle-grip bake (see the header above). `foregrip_local`
## is the first foregrip tried (MID for aim/fire, REAR for jump);
## a failed CCD (> 0.01 m) falls back to REAR for that key.
static func apply_rifle_grip_pose(anim: Animation, skel: Skeleton3D, foregrip_local: Vector3, base_anim: Animation = null, spine_bone: String = "spine_01", blade_deg: float = GRIP_BLADE_DEG) -> Dictionary:
	var stats := {"keys": 0, "fallback_rear": 0, "max_err_r": 0.0, "max_err_l": 0.0, "max_reach_frac": 0.0, "solved": false}
	if skel == null or skel.find_bone("spine_01") < 0 or skel.find_bone("neck_01") < 0 or skel.find_bone("Head") < 0:
		return stats
	# Key times: the UNION of the pose bones' rotation-track key
	# times. The hand tracks alone are not enough: the arm tracks
	# carry far denser keys (the jump's lowerarm has 66, its hands 1)
	# and a solved quat written at one hand key is overridden by the
	# grip constants at the arm tracks' other keys (measured
	# 2026-12-07, out/b11-stream-h-diag.log). Solving at the union
	# keeps every track's keys solved.
	var pose_bones: Array = ["spine_01", "neck_01", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "lowerarm_l", "hand_l"]
	var key_times: Array = []
	for bone in pose_bones:
		var track := _rotation_track_static(anim, String(bone))
		if track < 0:
			continue
		for k in range(anim.track_get_key_count(track)):
			var t: float = anim.track_get_key_time(track, k)
			if not key_times.has(t):
				key_times.append(t)
	if key_times.is_empty():
		return stats
	# Pristine copy: reads come from here, writes go to `anim`.
	# Two track caches: tc_read serves the source (never mutated —
	# a track added to the working copy must NOT leak a track index
	# the source does not have; that leaked index 56 into a 56-track
	# source and failed all 70 GUT tests with out-of-bounds errors,
	# 2026-12-07) and tc_write serves the working copy (mutated when
	# a track is created). The working copy shares the source's track
	# layout (add_track only appends), so tc_write starts as a deep
	# copy of tc_read.
	var src: Animation = anim.duplicate() as Animation
	var tc_read: Dictionary = _build_track_cache_static(src, skel)
	var tc_write: Dictionary = tc_read.duplicate(true)
	var tc_base: Dictionary = _build_track_cache_static(base_anim, skel) if base_anim != null else {}
	key_times.sort()
	var blade := Quaternion(Vector3(0, 1, 0), deg_to_rad(blade_deg))
	var unblade := Quaternion(Vector3(0, 1, 0), deg_to_rad(-blade_deg))
	for t in key_times:
		var ovr := {}
		for bone in pose_bones:
			ovr[String(bone)] = _rotation_at_static(src, skel, String(bone), float(t), tc_read)
		ovr["spine_01"] = blade * (ovr["spine_01"] as Quaternion)
		ovr["neck_01"] = unblade * (ovr["neck_01"] as Quaternion)
		# RIGHT wrist target: butt at the bladed right shoulder,
		# barrel at eye level (head Y - 0.05), wrist 0.22 below it.
		var sh_r := sample_bone_global_ovr(src, base_anim, skel, "upperarm_r", float(t), spine_bone, ovr, tc_read, tc_base).origin
		var head_y: float = sample_bone_global_ovr(src, base_anim, skel, "Head", float(t), spine_bone, ovr, tc_read, tc_base).origin.y
		var target_r := Vector3(sh_r.x, head_y - 0.05 - GRIP_BARREL_ABOVE_WRIST, sh_r.z + GRIP_BUTT_BEHIND_GRIP)
		var reach_r: float = sh_r.distance_to(target_r)
		stats["max_reach_frac"] = maxf(float(stats["max_reach_frac"]), reach_r / GRIP_ARM_MAX_REACH)
		var err_r: float = _ccd_arm_static(src, base_anim, skel, float(t), spine_bone, ovr, ["upperarm_r", "lowerarm_r"], "hand_r", target_r, tc_read, tc_base)
		stats["max_err_r"] = maxf(float(stats["max_err_r"]), err_r)
		_set_hand_orientation_static(src, base_anim, skel, float(t), spine_bone, ovr, "hand_r", "lowerarm_r", _grip_hand_basis_r(), tc_read, tc_base)
		# LEFT wrist target: the foregrip off the solved right wrist.
		var hr := sample_bone_global_ovr(src, base_anim, skel, "hand_r", float(t), spine_bone, ovr, tc_read, tc_base)
		var tried: Array = [foregrip_local]
		if foregrip_local != GRIP_FORE_REAR_LOCAL:
			tried.append(GRIP_FORE_REAR_LOCAL)
		var best_err := 999.0
		var best_ovr: Dictionary = {}
		var first_err := -1.0
		for fore_local in tried:
			var trial := ovr.duplicate()
			var fore: Vector3 = hr * (fore_local as Vector3)
			var target_l: Vector3 = fore + Vector3(0, -GRIP_FORE_WRIST_DROP, 0)
			var sh_l := sample_bone_global_ovr(src, base_anim, skel, "upperarm_l", float(t), spine_bone, trial, tc_read, tc_base).origin
			var reach_l: float = sh_l.distance_to(target_l)
			stats["max_reach_frac"] = maxf(float(stats["max_reach_frac"]), reach_l / GRIP_ARM_MAX_REACH)
			var err_l: float = _ccd_arm_static(src, base_anim, skel, float(t), spine_bone, trial, ["upperarm_l", "lowerarm_l"], "hand_l", target_l, tc_read, tc_base)
			if first_err < 0.0:
				first_err = err_l
			if err_l < best_err:
				best_err = err_l
				best_ovr = trial
				if err_l <= 0.01:
					break
		if best_ovr.is_empty():
			continue
		ovr = best_ovr
		stats["max_err_l"] = maxf(float(stats["max_err_l"]), best_err)
		if first_err > 0.01:
			stats["fallback_rear"] = int(stats["fallback_rear"]) + 1
		_set_hand_orientation_static(src, base_anim, skel, float(t), spine_bone, ovr, "hand_l", "lowerarm_l", _grip_hand_basis_l(), tc_read, tc_base)
		for bone in ovr:
			_set_rotation_key_static(anim, String(bone), float(t), ovr[bone], tc_write)
		stats["keys"] = int(stats["keys"]) + 1
	stats["solved"] = int(stats["keys"]) > 0
	return stats

func _build_slide_fix_clips() -> void:
	var cache_key := "slidefix|%d|%s|%s|%s" % [_rig_profile,
		_prof_slide_start, _prof_slide_hold, _prof_slide_exit]
	var cached := _derived_lib(cache_key)
	if cached != null:
		_attach_derived_lib("slidefix", cached)
		if cached.has_animation("SlideStartFixed"):
			_slide_start_clip = "slidefix/SlideStartFixed"
			_has_slide_start = true
			_slide_start_len = cached.get_animation("SlideStartFixed").length
		if cached.has_animation("SlideHoldFixed"):
			_slide_clip = "slidefix/SlideHoldFixed"
		if cached.has_animation("SlideExitFixed"):
			_slide_exit_clip = "slidefix/SlideExitFixed"
			_has_slide_exit = true
			_slide_exit_len = cached.get_animation("SlideExitFixed").length
		return
	var grip: Animation = _find_grip_clip()
	if grip == null:
		push_warning("[TryHards] CharacterAnimation: no grip source (%s) — slide keeps its authored right arm" % str(_prof_grip_sources))
		return
	var grip_quats := {}
	for bone in _prof_arm_bones:
		var track := _rotation_track(grip, String(bone))
		if track >= 0 and grip.track_get_key_count(track) > 0:
			grip_quats[String(bone)] = grip.track_get_key_value(track, 0)
	if grip_quats.is_empty():
		push_warning("[TryHards] CharacterAnimation: no arm tracks in grip source — slide arm fix skipped")
		return
	var lib := AnimationLibrary.new()
	var built := {}
	for spec in [[_prof_slide_start, "SlideStartFixed"], [_prof_slide_hold, "SlideHoldFixed"], [_prof_slide_exit, "SlideExitFixed"]]:
		var src_name: String = spec[0]
		if not anim_library_has(src_name):
			push_warning("[TryHards] CharacterAnimation: no %s clip — slide phase skipped" % src_name)
			continue
		var fixed: Animation = (anim_player.get_animation(src_name) as Animation).duplicate()
		for bone in grip_quats:
			var track := _rotation_track(fixed, String(bone))
			if track < 0:
				continue
			for k in range(fixed.track_get_key_count(track)):
				fixed.track_set_key_value(track, k, grip_quats[bone])
		# Muzzle fix (Stream G): the grip pose points the rifle up on
		# the reclined torso — wrist-only per-key deltas level it to
		# forward, right hand only (the left arm plants on the floor).
		apply_muzzle_fix(fixed, skeleton, false)
		if src_name == _prof_slide_hold:
			BlendEngine.make_looping(fixed)
		lib.add_animation(String(spec[1]), fixed)
		built[src_name] = String(spec[1])
	if built.is_empty():
		return
	_store_derived_lib(cache_key, lib)
	_attach_derived_lib("slidefix", lib)
	if built.has(_prof_slide_start):
		_slide_start_clip = "slidefix/" + String(built[_prof_slide_start])
		_has_slide_start = true
		_slide_start_len = anim_player.get_animation(_slide_start_clip).length
	if built.has(_prof_slide_hold):
		_slide_clip = "slidefix/" + String(built[_prof_slide_hold])
	if built.has(_prof_slide_exit):
		_slide_exit_clip = "slidefix/" + String(built[_prof_slide_exit])
		_has_slide_exit = true
		_slide_exit_len = anim_player.get_animation(_slide_exit_clip).length

## Prone clips (BUILD 11, Stream B, Stage 3): UAL2 "LayToIdle" is a
## GET-UP clip (lying -> standing, 1.53 s — measured 2026-12-06,
## out/b11_ual_landmarks.gd: pelvis 0.04 at t=0, 0.88 at the end), so
## prone entry is the clip REVERSED and the hold is its first frame
## held. Both are built at setup from the authored clip (the source is
## never modified) and registered in a runtime "pronefix" library (the
## "slidefix"/"trimmed" pattern). Fallback: if LayToIdle is missing the
## clips are skipped, _has_prone stays false, and PRONE falls back to
## the crouch branch (the Stage 1 behaviour) rather than breaking the rig.
func _reverse_clip(anim: Animation) -> Animation:
	var out: Animation = anim.duplicate() as Animation
	var length: float = anim.length
	for t in range(out.get_track_count()):
		var type: int = out.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_SCALE_3D:
			continue
		var reversed_keys: Array = []
		# Iterate newest-first so the rebuilt key times ascend.
		for k in range(out.track_get_key_count(t) - 1, -1, -1):
			reversed_keys.append([length - out.track_get_key_time(t, k), out.track_get_key_value(t, k)])
		for k in range(out.track_get_key_count(t) - 1, -1, -1):
			out.track_remove_key(t, k)
		for kv in reversed_keys:
			out.track_insert_key(t, float(kv[0]), kv[1])
	return out

func _hold_first_frame(anim: Animation, hold_secs: float = 1.0) -> Animation:
	var out: Animation = anim.duplicate() as Animation
	out.length = hold_secs
	for t in range(out.get_track_count()):
		var type: int = out.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_SCALE_3D:
			continue
		if out.track_get_key_count(t) == 0:
			continue
		var first_value: Variant = out.track_get_key_value(t, 0)
		for k in range(out.track_get_key_count(t) - 1, -1, -1):
			out.track_remove_key(t, k)
		out.track_insert_key(t, 0.0, first_value)
		out.track_insert_key(t, hold_secs, first_value)
	out.loop_mode = Animation.LOOP_LINEAR
	return out


## Sample one pose (local bone rotations + pelvis local position)
## from a clip at time t. Bones without a track keep rest, so poses
## from different clip families compose into one full-body pose.
func _sample_pose(anim: Animation, t: float) -> Dictionary:
	var rot := {}
	var pelvis_pos: Vector3 = skeleton.get_bone_rest(skeleton.find_bone("pelvis")).origin
	var by_bone := {}
	for tr in range(anim.get_track_count()):
		var path := anim.track_get_path(tr)
		if path.get_subname_count() == 0:
			continue
		by_bone[str(path.get_subname(0)) + "|" + str(anim.track_get_type(tr))] = tr
	for i in range(skeleton.get_bone_count()):
		var bn := skeleton.get_bone_name(i)
		var key := bn + "|" + str(Animation.TYPE_ROTATION_3D)
		if by_bone.has(key):
			rot[bn] = anim.rotation_track_interpolate(by_bone[key], t)
		else:
			rot[bn] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
	var pkey := "pelvis|" + str(Animation.TYPE_POSITION_3D)
	if by_bone.has(pkey):
		pelvis_pos = anim.position_track_interpolate(by_bone[pkey], t)
	return {"rot": rot, "pelvis_pos": pelvis_pos}

func _pose_lerp(a: Dictionary, b: Dictionary, f: float) -> Dictionary:
	var rot := {}
	for bn in a["rot"]:
		var qa: Quaternion = a["rot"][bn]
		var qb: Quaternion = b["rot"][bn]
		if qa.dot(qb) < 0.0:
			qb = -qb
		rot[bn] = qa.slerp(qb, f).normalized()
	return {"rot": rot, "pelvis_pos": (a["pelvis_pos"] as Vector3).lerp(b["pelvis_pos"], f)}

## Build a full-body clip from timed pose keys [[t, pose], ...] with
## smoothstep easing between keys, sampled at 30 Hz.
func _clip_from_pose_keys(keys: Array, length: float, path_prefix: String) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_NONE
	var pos_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos_track, NodePath(path_prefix + ":pelvis"))
	var rot_tracks := {}
	for i in range(skeleton.get_bone_count()):
		var bn := skeleton.get_bone_name(i)
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, NodePath(path_prefix + ":" + bn))
		rot_tracks[bn] = tr
	var steps := int(round(length * 30.0))
	for si in range(steps + 1):
		var t := length * float(si) / float(steps)
		var pose: Dictionary = keys[keys.size() - 1][1]
		for ki in range(keys.size() - 1):
			var t0: float = keys[ki][0]
			var t1: float = keys[ki + 1][0]
			if t >= t0 and t <= t1:
				var u := clampf((t - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
				u = u * u * (3.0 - 2.0 * u)
				pose = _pose_lerp(keys[ki][1], keys[ki + 1][1], u)
				break
		anim.track_insert_key(pos_track, t, pose["pelvis_pos"])
		for bn in rot_tracks:
			anim.track_insert_key(rot_tracks[bn], t, pose["rot"][bn])
	return anim

## Pelvis world XZ mean of a clip (keys are local to the root bone).
func _pelvis_world_mean_xz(anim: Animation) -> Vector2:
	var pelvis_i := skeleton.find_bone("pelvis")
	var parent_i := skeleton.get_bone_parent(pelvis_i)
	var parent_global := Transform3D.IDENTITY
	if parent_i >= 0:
		parent_global = skeleton.get_bone_global_rest(parent_i)
	for tr in range(anim.get_track_count()):
		var path := anim.track_get_path(tr)
		if anim.track_get_type(tr) == Animation.TYPE_POSITION_3D \
				and path.get_subname_count() > 0 and str(path.get_subname(0)) == "pelvis":
			var sum := Vector2.ZERO
			var n := anim.track_get_key_count(tr)
			for k in range(n):
				var w: Vector3 = parent_global * (anim.track_get_key_value(tr, k) as Vector3)
				sum += Vector2(w.x, w.z)
			return sum / maxf(float(n), 1.0)
	return Vector2.ZERO

## Shift a clip copy's pelvis XZ so its world mean lands on target:
## the diagonal crouch clips sit up to 0.24 m off centre, which
## would drag the body sideways across the 8-way blend.
func _recenter_pelvis_xz(anim: Animation, target: Vector2) -> void:
	var mean := _pelvis_world_mean_xz(anim)
	var shift := target - mean
	if shift.length() < 0.001:
		return
	var pelvis_i := skeleton.find_bone("pelvis")
	var parent_i := skeleton.get_bone_parent(pelvis_i)
	var parent_global := Transform3D.IDENTITY
	if parent_i >= 0:
		parent_global = skeleton.get_bone_global_rest(parent_i)
	for tr in range(anim.get_track_count()):
		var path := anim.track_get_path(tr)
		if anim.track_get_type(tr) == Animation.TYPE_POSITION_3D \
				and path.get_subname_count() > 0 and str(path.get_subname(0)) == "pelvis":
			for k in range(anim.track_get_key_count(tr)):
				var w: Vector3 = parent_global * (anim.track_get_key_value(tr, k) as Vector3)
				w.x += shift.x
				w.z += shift.y
				anim.track_set_key_value(tr, k, parent_global.affine_inverse() * w)

## Rig-overhaul derived clips, built once and cached/shared like the
## other derived libraries (perf: no per-spawn rebuild):
## - crouch 8-way copies recentered onto the Crouch_Idle pelvis mean
## - prone hold/entry/exit facing +Z like the authored crawl (the
##   old LayToIdle hold was supine head -Z: hold -> crawl flipped
##   the body). Entry is a pose chain stand(aim idle) -> crouch
##   (crouch_enter end) -> prone (crawl start), 0.9 s; exit is its
##   reverse; hold is the crawl-start pose held, so centre ->
##   crawl-direction blends never flip or pop.
## - jump start (trimmed to the rising phase) / jump land with the
##   grip-pose arms + muzzle fix, like jumpfix (raw Cinevva arms
##   are wide, hands +-0.56 m).
func _build_rigfix_clips() -> void:
	if _rig_profile != RigProfile.UAL or not _has_cinevva:
		return
	var cache_key := "rigfix|%d" % _rig_profile
	var cached := _derived_lib(cache_key)
	if cached != null:
		_attach_derived_lib("rigfix", cached)
		_has_prone = cached.has_animation("ProneHold")
		if _has_prone:
			_prone_entry_len = cached.get_animation("ProneEntry").length
		return
	var lib := AnimationLibrary.new()
	# Grip-pose arm quaternions (shared by crouch + jump copies):
	# raw Cinevva arms swing free, which put the gun vertical with
	# hands off the grip in diagonal crouch (showcase stills).
	var grip_clip: Animation = _find_grip_clip()
	var grip_quats := {}
	if grip_clip != null:
		var arm_bones: Array = ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
			"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] \
			+ UAL_JUMP_FINGER_BONES_L + UAL_SLIDE_FINGER_BONES
		for bone in arm_bones:
			var track := _rotation_track(grip_clip, String(bone))
			if track >= 0 and grip_clip.track_get_key_count(track) > 0:
				grip_quats[String(bone)] = grip_clip.track_get_key_value(track, 0)
	# Crouch 8-way recentered copies.
	var idle_mean := Vector2(0.035, -0.281)
	if anim_library_has("extra/Crouch_Idle"):
		idle_mean = _pelvis_world_mean_xz(anim_player.get_animation("extra/Crouch_Idle"))
	for clip_name in ["crouch_fwd", "crouch_back", "crouch_left", "crouch_right",
			"crouch_fwd_left", "crouch_fwd_right", "crouch_back_left", "crouch_back_right"]:
		if not anim_library_has("cinevva/" + clip_name):
			continue
		var copy: Animation = (anim_player.get_animation("cinevva/" + clip_name) as Animation).duplicate()
		_recenter_pelvis_xz(copy, idle_mean)
		for bone in grip_quats:
			var track := _rotation_track(copy, String(bone))
			if track < 0:
				continue
			for k in range(copy.track_get_key_count(track)):
				copy.track_set_key_value(track, k, grip_quats[bone])
		if grip_clip != null:
			apply_rifle_grip_pose(copy, skeleton, GRIP_FORE_REAR_LOCAL)
			apply_muzzle_fix(copy, skeleton, true)
		copy.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(clip_name, copy)
	# Prone hold/entry/exit (+Z, crawl-consistent).
	if _has_authored and anim_library_has("authored/prone_crawl_forward"):
		# Entry/exit land on the fresh prone idle pose when present,
		# so the OneShot hands over to the fresh branch with no pop.
		var crawl: Animation = anim_player.get_animation(
			"fresh/Prone_Idle_Fresh" if anim_library_has("fresh/Prone_Idle_Fresh")
			else "authored/prone_crawl_forward")
		var prefix := str(crawl.track_get_path(0).get_concatenated_names())
		var prone_pose := _sample_pose(crawl, 0.0)
		var hold := _clip_from_pose_keys([[0.0, prone_pose], [1.0, prone_pose]], 1.0, prefix)
		hold.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation("ProneHold", hold)
		var stand_pose: Dictionary
		if anim_library_has("shooter/bs_aim_idle"):
			stand_pose = _sample_pose(anim_player.get_animation("shooter/bs_aim_idle"), 0.0)
		else:
			stand_pose = _sample_pose(anim_player.get_animation("extra/Idle"), 0.0)
		var crouch_pose: Dictionary
		if anim_library_has("cinevva/crouch_enter"):
			var ce: Animation = anim_player.get_animation("cinevva/crouch_enter")
			crouch_pose = _sample_pose(ce, ce.length)
		else:
			crouch_pose = _sample_pose(anim_player.get_animation("extra/Crouch_Idle"), 0.0)
		var entry := _clip_from_pose_keys(
			[[0.0, stand_pose], [0.32, crouch_pose], [0.9, prone_pose]], 0.9, prefix)
		lib.add_animation("ProneEntry", entry)
		lib.add_animation("ProneExit", _reverse_clip(entry))
		_has_prone = true
		_prone_entry_len = 0.9
	# Jump start/land grip-fixed copies.
	if grip_clip != null:
		for spec in [["cinevva/jump_start", "JumpStartFixed", 0.7],
				["cinevva/jump_land", "JumpLandFixed", 0.0]]:
			if not anim_library_has(spec[0]):
				continue
			var fixed: Animation = (anim_player.get_animation(spec[0]) as Animation).duplicate()
			if float(spec[2]) > 0.0:
				fixed = _trim_front(fixed, float(spec[2]))
			for bone in grip_quats:
				var track := _rotation_track(fixed, String(bone))
				if track < 0:
					continue
				for k in range(fixed.track_get_key_count(track)):
					fixed.track_set_key_value(track, k, grip_quats[bone])
			apply_rifle_grip_pose(fixed, skeleton, GRIP_FORE_REAR_LOCAL)
			apply_muzzle_fix(fixed, skeleton, true)
			fixed.loop_mode = Animation.LOOP_NONE
			lib.add_animation(spec[1], fixed)
	if lib.get_animation_list().is_empty():
		return
	_store_derived_lib(cache_key, lib)
	_attach_derived_lib("rigfix", lib)

func _build_prone_clips() -> void:
	var cached := _derived_lib("pronefix")
	if cached != null:
		_attach_derived_lib("pronefix", cached)
		_has_prone = true
		_prone_entry_len = cached.get_animation("ProneEntry").length
		return
	if not anim_library_has("extra/LayToIdle"):
		push_warning("[TryHards] CharacterAnimation: no LayToIdle clip — prone falls back to the crouch branch")
		return
	var lay: Animation = anim_player.get_animation("extra/LayToIdle")
	var lib := AnimationLibrary.new()
	var entry: Animation = _reverse_clip(lay)
	entry.loop_mode = Animation.LOOP_NONE
	lib.add_animation("ProneEntry", entry)
	lib.add_animation("ProneHold", _hold_first_frame(lay))
	_store_derived_lib("pronefix", lib)
	_attach_derived_lib("pronefix", lib)
	_has_prone = true
	_prone_entry_len = lay.length

## Jump fix (BUILD 11, Stream B, Stage 3): the authored UAL Jump loop
## holds its arms WIDE (hands ±0.67 m at shoulder height, spread 1.32 m
## — the jumping-jack read, measured 2026-12-06, out/b11_ual_jump_grip).
## The fix overwrites BOTH arm chains (+ both fingers) in copies of
## Jump_Start / Jump / Jump_Land with the Pistol_Aim_Neutral grip
## quaternions (the slidefix pattern): in the aim pose the hands are
## 0.10 m apart, both forward (z +0.36-0.40) at chest height — a
## two-handed weapon hold. The legs keep their authored tuck (knees-up).
## The grip pose alone points the rifle up-forward ~65 deg in the air
## (85.7 deg off forward, measured 2026-12-06) — the upright torso does
## NOT save it — so the copies also get the wrist-only per-key muzzle
## fix (apply_muzzle_fix, both hands): muzzle 0-5 deg across the loop.
## The copies live in a runtime "jumpfix" library; the source clips
## are never modified.
## Fallback: if no grip source is found the fix is skipped and the tree
## uses the authored Jump (wide arms) rather than breaking the rig.
func _build_jump_fix_clips() -> void:
	var cache_key := "jumpfix|%d" % _rig_profile
	var cached := _derived_lib(cache_key)
	if cached != null:
		_attach_derived_lib("jumpfix", cached)
		if cached.has_animation("JumpFixed"):
			_jump_clip = "jumpfix/JumpFixed"
		return
	var grip: Animation = _find_grip_clip()
	if grip == null:
		push_warning("[TryHards] CharacterAnimation: no grip source (%s) — jump keeps its authored wide arms" % str(_prof_grip_sources))
		return
	var arm_bones: Array = ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"] + UAL_JUMP_FINGER_BONES_L + UAL_SLIDE_FINGER_BONES
	var grip_quats := {}
	for bone in arm_bones:
		var track := _rotation_track(grip, String(bone))
		if track >= 0 and grip.track_get_key_count(track) > 0:
			grip_quats[String(bone)] = grip.track_get_key_value(track, 0)
	if grip_quats.is_empty():
		push_warning("[TryHards] CharacterAnimation: no arm tracks in grip source — jump arm fix skipped")
		return
	var lib := AnimationLibrary.new()
	var built := {}
	for spec in [["extra/Jump_Start", "JumpStartFixed"], ["extra/Jump", "JumpFixed"], ["extra/Jump_Land", "JumpLandFixed"]]:
		var src_name: String = spec[0]
		if not anim_library_has(src_name):
			continue
		var fixed: Animation = (anim_player.get_animation(src_name) as Animation).duplicate()
		for bone in grip_quats:
			var track := _rotation_track(fixed, String(bone))
			if track < 0:
				continue
			for k in range(fixed.track_get_key_count(track)):
				fixed.track_set_key_value(track, k, grip_quats[bone])
		# Rifle-grip pose (Stream H): the jump's MID foregrip is
		# unreachable (113% of max arm reach), so the jump uses the
		# handguard REAR — blade + butt-at-shoulder + barrel at eye
		# level, left hand on the foregrip. UAL only.
		if _rig_profile == RigProfile.UAL:
			var grip_stats: Dictionary = apply_rifle_grip_pose(fixed, skeleton, GRIP_FORE_REAR_LOCAL)
			print("[TryHards] CharacterAnimation: jump grip pose %s: %s" % [String(spec[1]), str(grip_stats)])
		# Muzzle fix (Stream G): the grip pose points the rifle
		# up-forward ~65 deg in the air — wrist-only per-key deltas
		# level it to forward, both hands (two-handed hold).
		apply_muzzle_fix(fixed, skeleton, true)
		lib.add_animation(String(spec[1]), fixed)
		built[src_name] = String(spec[1])
	if built.is_empty():
		return
	_store_derived_lib(cache_key, lib)
	_attach_derived_lib("jumpfix", lib)
	if built.has("extra/Jump"):
		_jump_clip = "jumpfix/" + String(built["extra/Jump"])

## First existing name for a clip that may live in the rig's default
## library (UAL1) or the merged "extra" library (UAL2): "Name" then
## "extra/Name". Returns "" when neither exists.
func _resolve_clip_name(clip_name: String) -> String:
	if anim_library_has(clip_name):
		return clip_name
	var extra_name := "extra/" + clip_name
	if anim_library_has(extra_name):
		return extra_name
	return ""

## Aim/fire fix clips (BUILD 11, Stream G): fixed copies of the UAL
## pistol aim + shoot clips — no grip overwrite (they ARE the aim
## pose), just the wrist-only muzzle fix, two-handed, composed over
## the idle legs the way the upper-body OneShot plays them. The game
## tree wires FireFixed as its fire fallback (no weapon library on
## UAL) and AimFixed as the ADS hold (Stream K: AdsLocomotion plays
## aimfix/AimFixed on the UAL rig). Fallback: if the clips are missing
## the library is skipped and the game keeps its no-fire-clip behaviour. The sources resolve
## through _resolve_clip_name: the UAL1 rig carries them in its default
## library, the UAL2 rig only in "extra".
func _build_aim_fix_clips() -> void:
	if _rig_profile != RigProfile.UAL:
		return
	var cached := _derived_lib("aimfix")
	if cached != null:
		_attach_derived_lib("aimfix", cached)
		return
	var idle: Animation = null
	if anim_library_has("extra/Idle"):
		idle = anim_player.get_animation("extra/Idle")
	var lib := AnimationLibrary.new()
	var built := false
	for spec in [["Pistol_Aim_Neutral", "AimFixed"], ["Pistol_Shoot", "FireFixed"]]:
		var src_name: String = _resolve_clip_name(String(spec[0]))
		if src_name == "":
			continue
		var fixed: Animation = (anim_player.get_animation(src_name) as Animation).duplicate()
		# Rifle-grip pose (Stream H): blade + butt-at-shoulder +
		# barrel at eye level, left hand on the handguard MID (REAR
		# fallback per key if the CCD cannot converge). Runs before
		# the muzzle fix, which then fine-tunes the muzzle.
		var grip_stats: Dictionary = apply_rifle_grip_pose(fixed, skeleton, GRIP_FORE_MID_LOCAL, idle)
		print("[TryHards] CharacterAnimation: aim grip pose %s: %s" % [String(spec[1]), str(grip_stats)])
		apply_muzzle_fix(fixed, skeleton, true, idle)
		if String(spec[1]) == "AimFixed":
			BlendEngine.make_looping(fixed)
		lib.add_animation(String(spec[1]), fixed)
		built = true
	if built:
		_store_derived_lib("aimfix", lib)
		_attach_derived_lib("aimfix", lib)

## Rifle prop on the profile's prop bone (BUILD 11, Stream C). The model
## is the CC0 Quaternius rifle already in the repo (assets/weapons/
## rifle-quaternius-zombie.glb, SOURCES.md) — our asset, not a
## placeholder. It rides the hand bone, so it follows the grip through
## the slide, the run, ADS and every other state; the slide fix is
## what puts the hand on it while sliding. Scale 0.5 is the viewmodel's
## scale for this model (SOURCES.md). The local rotation is the profile
## rotation (UAL: a 180 deg roll about the barrel axis — Stream H —
## so the barrel/sights sit above the hand and the magazine below;
## see the _prof_prop_rotation comment).
func _build_rifle_prop() -> void:
	if skeleton == null:
		return
	var weapon_bone := skeleton.find_bone(_prof_prop_bone)
	if weapon_bone < 0:
		push_warning("[TryHards] CharacterAnimation: no %s bone — no rifle prop" % _prof_prop_bone)
		return
	if not ResourceLoader.exists(RIFLE_PROP_PATH):
		push_warning("[TryHards] CharacterAnimation: rifle GLB missing — no rifle prop")
		return
	var rifle_scene: PackedScene = ResourceLoader.load(RIFLE_PROP_PATH) as PackedScene
	if rifle_scene == null:
		push_warning("[TryHards] CharacterAnimation: rifle GLB failed to load — no rifle prop")
		return
	var attach := BoneAttachment3D.new()
	attach.name = "RifleProp"
	attach.bone_idx = weapon_bone
	skeleton.add_child(attach)
	_weapon_grip_offset = Node3D.new()
	_weapon_grip_offset.name = "WeaponGripOffset"
	attach.add_child(_weapon_grip_offset)
	var rifle: Node = rifle_scene.instantiate()
	rifle.name = "Rifle"
	_weapon_grip_offset.add_child(rifle)
	rifle.position = _rifle_prop_offset
	rifle.scale = Vector3.ONE * RIFLE_PROP_SCALE
	# Barrel forward along the grip: the Quaternius model points its
	# muzzle +Z with the grip below the receiver; the profile prop
	# rotation pitches it (UAL: +0.5 rad about the hand's lateral axis
	# levels the muzzle in the reclined slide — see _prof_prop_rotation).
	# Tuned against the side-view slide probe (out/slide_probe_frames_ual/).
	rifle.rotation = _prof_prop_rotation
	_rifle_prop = attach
	_ensure_weapon_sockets()
	_ensure_gun_markers()

## ADS blend points for this rig's profile (BUILD 11, Stream K).
## Cinevva keeps the weapon library's ads_idle/ads_walk. UAL has no
## weapon library and no aim-walk clip, so both points feed the
## muzzle/grip-fixed aimfix/AimFixed hold (see the ADS_POINTS comment
## for the honest cost: idle legs while ADS-walking). Called from
## _build_tree, after _detect_rig_profile and _build_aim_fix_clips
## have run in setup().
func _ads_points() -> Array:
	if _rig_profile == RigProfile.UAL:
		if _has_shooter and anim_library_has("wz/ads_diagonal_forward_left"):
			# WZ authored ADS diagonals (phase-aligned walk+strafe
			# blends, foot travel measured diagonal in the author
			# tool) at their component natives.
			var pts: Array = BS_ADS_POINTS_2D.duplicate()
			pts.append(["wz/ads_diagonal_forward_left", Vector2(-0.62, 0.62)])
			pts.append(["wz/ads_diagonal_forward_right", Vector2(0.62, 0.62)])
			pts.append(["wz/ads_diagonal_back_left", Vector2(-0.68, -0.68)])
			pts.append(["wz/ads_diagonal_back_right", Vector2(0.68, -0.68)])
			return pts
		if _has_shooter:
			# Basic Shooter pack audit (Patrick 2026-12-13): walking /
			# strafe / walking-backwards ARE aim locomotion (hands at
			# aim height throughout) — full 2D ADS blend, no feet slide.
			return BS_ADS_POINTS_2D
		if _has_kevin:
			# Kevin Iglesias assault-rifle aim (retargeted): authored
			# two-handed rifle hold, left hand on the handguard. No
			# aim-walk clip in the free pack, so both points feed the
			# aim hold (same honest cost as AimFixed: feet slide).
			return [["kevin/kevin_rifle_aim", 0.0], ["kevin/kevin_rifle_aim", ADS_WALK_NATIVE]]
		# MEASURED REVERT (Step 2): retargeted rifle ADS clips put
		# the prop muzzle 103.7 deg off forward and the left hand
		# 0.38 m off the handguard (test_ads_aim) — prop rotation is
		# tuned for the AimFixed wrist. AimFixed stays the ADS hold;
		# rifle_ads_* remain in the library for wrist-corrected
		# derivation later.
		return [["aimfix/AimFixed", 0.0], ["aimfix/AimFixed", ADS_WALK_NATIVE]]
	return ADS_POINTS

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
	locomotion.sync = true # MoCap guide: cyclic clips phase-sync across cross-fades (no foot skating pop)
	for point in BlendEngine.LOCOMOTION_POINTS_2D:
		var anim_name: String = point[0]
		if _has_shooter:
			# One rifle-in-hand family across locomotion (phase/pose
			# consistent — the mixed-family blend was the glitch).
			# Backward point is the second extra/Walk (y<0): real
			# backward clip replaces the forward-walk compromise.
			match anim_name:
				"extra/Walk":
					anim_name = "shooter/bs_walk_back" if (point[1] as Vector2).y < 0.0 else "shooter/bs_walk"
				"extra/Jog_Fwd":
					anim_name = "shooter/bs_rifle_run"
				"extra/strafe_left":
					anim_name = "shooter/bs_strafe_left"
				"extra/strafe_right":
					anim_name = "shooter/bs_strafe_right"
		if _has_kevin:
			# Kevin military idle replaces the UAL idle (arms-down);
			# strafe stays Basic Shooter (coverage audit 2026-12-15:
			# Kevin run L/R natives 3.72 at +-1.39 points mixed
			# families and slid; BS strafe is aim-strafe, gun held).
			match anim_name:
				"extra/Idle":
					anim_name = "kevin/kevin_military_idle"
		# Fresh idle (Blender-keyed standing ready, subtle weight
		# shift; breathing stays additive/procedural) replaces the
		# BlendSpace centre when present — same swap pattern as the
		# fresh crouch forward point. Gun/hold layer owns the upper
		# body over it exactly as over the Kevin/UAL idle.
		if anim_name in ["extra/Idle", "kevin/kevin_military_idle"] \
				and anim_library_has("fresh/Idle_Fresh"):
			anim_name = "fresh/Idle_Fresh"
			_has_fresh_idle = true
		var pos: Vector2 = point[1]
		if anim_library_has(anim_name):
			# Review F4: pass the name as the 4th argument, or the
			# engine warns "No name provided, using safe index as
			# reference" on every tree build (setting it after the
			# add is too late — the warning fires at add time).
			# Point name: point[2] when present (the triangulation
			# anchors), else the clip name; the same clip may appear
			# at several points, so suffix the position to keep the
			# name unique.
			var point_name: String = anim_name
			if point.size() > 2:
				point_name = String(point[2])
			elif locomotion.get_blend_point_count() > 0:
				point_name = "%s@%s" % [anim_name, str(pos)]
			_loop_clip(anim_name)
			locomotion.add_blend_point(_anim_node(anim_name), pos, -1, point_name)
		else:
			push_warning("[TryHards] CharacterAnimation: missing locomotion clip: %s" % anim_name)
	if _has_shooter:
		# Fast-direction points at measured natives (coverage probe):
		# strafe-runs + banked bs_run_back (fast backpedal was missing;
		# backpedal at game speed played walk_back at rate ~1, sliding).
		for fast in [["shooter/bs_strafe_run_left", Vector2(-BlendEngine.FAST_STRAFE_LEFT_NATIVE, 0.0)], ["shooter/bs_strafe_run_right", Vector2(BlendEngine.FAST_STRAFE_RIGHT_NATIVE, 0.0)], ["shooter/bs_run_back", Vector2(0.0, -BlendEngine.RUN_BACK_NATIVE)]]:
			if anim_library_has(fast[0]):
				_loop_clip(fast[0])
				locomotion.add_blend_point(_anim_node(fast[0]), fast[1], -1, fast[0])
	if _has_wz_fullbody:
		# WZ full-body diagonals: run 4-way (fills the manifest
		# run-diagonal gap) + sprint-forward diagonals (omni-sprint;
		# tactical sprint remains the forward-only TacBlend branch).
		for diag in [["WZ_Run_Diagonal_Fwd_Left", Vector2(-RUN_DIAG_COMPONENT, RUN_DIAG_COMPONENT)],
				["WZ_Run_Diagonal_Fwd_Right", Vector2(RUN_DIAG_COMPONENT, RUN_DIAG_COMPONENT)],
				["WZ_Run_Diagonal_Back_Left", Vector2(-RUN_DIAG_COMPONENT, -RUN_DIAG_COMPONENT)],
				["WZ_Run_Diagonal_Back_Right", Vector2(RUN_DIAG_COMPONENT, -RUN_DIAG_COMPONENT)],
				["WZ_Sprint_Diagonal_Fwd_Left", Vector2(-SPRINT_DIAG_COMPONENT, SPRINT_DIAG_COMPONENT)],
				["WZ_Sprint_Diagonal_Fwd_Right", Vector2(SPRINT_DIAG_COMPONENT, SPRINT_DIAG_COMPONENT)]]:
			var diag_name := _wz_fullbody_source(String(diag[0]))
			if diag_name != "":
				_loop_clip(diag_name)
				locomotion.add_blend_point(_anim_node(diag_name), diag[1], -1, diag_name)
	if _has_bs8:
		# Harvested WZ walk diagonals: the 8-dir walk ring at walk
		# native (components 0.62 = 0.87/sqrt(2)). Forward/strafe/
		# back walk points already exist (Basic Shooter family);
		# diagonals were the missing walk samples, so a diagonal
		# walk no longer blends forward+strafe gaits.
		for wdiag in [["WZ_Walk_Diagonal_Fwd_Left", Vector2(-BS8_WALK_DIAG_COMPONENT, BS8_WALK_DIAG_COMPONENT)],
				["WZ_Walk_Diagonal_Fwd_Right", Vector2(BS8_WALK_DIAG_COMPONENT, BS8_WALK_DIAG_COMPONENT)],
				["WZ_Walk_Diagonal_Back_Left", Vector2(-BS8_WALK_DIAG_COMPONENT, -BS8_WALK_DIAG_COMPONENT)],
				["WZ_Walk_Diagonal_Back_Right", Vector2(BS8_WALK_DIAG_COMPONENT, -BS8_WALK_DIAG_COMPONENT)]]:
			var wdiag_name := _bs8_source(String(wdiag[0]))
			if wdiag_name != "":
				_loop_clip(wdiag_name)
				locomotion.add_blend_point(_anim_node(wdiag_name), wdiag[1], -1, wdiag_name)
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
	var ads_points: Array = _ads_points()
	var ads_ready := true
	for point in ads_points:
		if not anim_library_has(String(point[0])):
			ads_ready = false
	if ads_ready:
		_has_ads = true
		_ads_2d = ads_points[0][1] is Vector2
		var ads_locomotion: AnimationNode = AnimationNodeBlendSpace2D.new() if _ads_2d else AnimationNodeBlendSpace1D.new()
		ads_locomotion.sync = true
		# The UAL points feed the SAME clip twice (AimFixed at 0 and
		# at the walk native): point names must stay unique (Review
		# F4, see the locomotion loop above), so suffix the position
		# on the repeat.
		var ads_names := {}
		for point in ads_points:
			_loop_clip(String(point[0]))
			var ads_point_name := String(point[0])
			if ads_names.has(ads_point_name):
				ads_point_name = "%s@%s" % [ads_point_name, str(float(point[1]))]
			ads_names[ads_point_name] = true
			if _ads_2d:
				(ads_locomotion as AnimationNodeBlendSpace2D).add_blend_point(_anim_node(String(point[0])), point[1], -1, ads_point_name)
			else:
				(ads_locomotion as AnimationNodeBlendSpace1D).add_blend_point(_anim_node(String(point[0])), float(point[1]), -1, ads_point_name) # Review F4: name the point at add time (see above).
		alive.add_node("AdsLocomotion", ads_locomotion)
		var ads_time_scale := AnimationNodeTimeScale.new()
		alive.add_node("AdsTimeScale", ads_time_scale)
		alive.connect_node("AdsTimeScale", 0, "AdsLocomotion")
		var ads_blend := AnimationNodeBlend2.new()
		alive.add_node("AdsBlend", ads_blend)
		alive.connect_node("AdsBlend", 0, "TimeScale")
		alive.connect_node("AdsBlend", 1, "AdsTimeScale")
		last_layer = "AdsBlend"

	var upper_filters: PackedStringArray = _upper_body_filters()
	if upper_filters.is_empty():
		push_warning("[TryHards] CharacterAnimation: upper-body filter empty — OneShots will be full-body (glTF padding trap)")

	# Fresh sprint branch: gated Blend2 to the Blender-keyed sprint
	# cycle (baked ~27 deg lean), same pattern as TacBlend below —
	# walk stays on the step-matched Jog blend, sprint state swaps
	# gait instead of speeding the jog clip up.
	if anim_library_has("fresh/Sprint_Fresh"):
		_has_fresh_sprint = true
		_loop_clip("fresh/Sprint_Fresh")
		# SprintLocomotion BlendSpace2D (speed x direction): fresh
		# sprint is the forward anchor (0, FRESH_SPRINT_NATIVE);
		# harvested WZ sprint diagonals + L/R complete the forward
		# hemisphere ring at the same radius, so omni-sprint
		# direction blends real sprint samples instead of falling
		# back to the run blend. No backward points (harvested
		# only); tac sprint stays its own forward-only branch.
		var sprint_space := AnimationNodeBlendSpace2D.new()
		sprint_space.sync = true
		sprint_space.add_blend_point(_anim_node("fresh/Sprint_Fresh"),
			Vector2(0.0, FRESH_SPRINT_NATIVE), -1, "fresh/Sprint_Fresh")
		for spoint in [["WZ_Sprint_Diagonal_Fwd_Left", Vector2(-SPRINT_DIAG_COMPONENT, SPRINT_DIAG_COMPONENT)],
				["WZ_Sprint_Diagonal_Fwd_Right", Vector2(SPRINT_DIAG_COMPONENT, SPRINT_DIAG_COMPONENT)],
				["WZ_Sprint_Left", Vector2(-BS8_SPRINT_SIDE_NATIVE, 0.0)],
				["WZ_Sprint_Right", Vector2(BS8_SPRINT_SIDE_NATIVE, 0.0)]]:
			var spoint_name := _bs8_source(String(spoint[0]))
			if spoint_name != "":
				_loop_clip(spoint_name)
				sprint_space.add_blend_point(_anim_node(spoint_name),
					spoint[1], -1, spoint_name)
		alive.add_node("SprintLocomotion", sprint_space)
		var sprint_time_scale := AnimationNodeTimeScale.new()
		alive.add_node("SprintTimeScale", sprint_time_scale)
		alive.connect_node("SprintTimeScale", 0, "SprintLocomotion")
		var sprint_blend := AnimationNodeBlend2.new()
		alive.add_node("SprintBlend", sprint_blend)
		alive.connect_node("SprintBlend", 0, last_layer)
		alive.connect_node("SprintBlend", 1, "SprintTimeScale")
		last_layer = "SprintBlend"

	# Tac-sprint branch (Step 2): Blend2 to the retargeted tac_sprint
	# gait (gun up, crouched run) instead of the Sprint clip at 2.33x.
	# NOT a BlendSpace point at 7.0: that mixed the two gaits at
	# sprint speed and measured 21 cm/step foot slide (§10 fail);
	# a gated Blend2 keeps walk/sprint on the pure step-matched gait.
	var tac_clip := "fresh/TacSprint_Fresh" if anim_library_has("fresh/TacSprint_Fresh") else ("wz/tactical_sprint_loop" if anim_library_has("wz/tactical_sprint_loop") else ("shooter/bs_rifle_run" if anim_library_has("shooter/bs_rifle_run") else ("kevin/kevin_run_forward" if anim_library_has("kevin/kevin_run_forward") else "rifle/tac_sprint")))
	if anim_library_has(tac_clip):
		_has_tac = true
		_has_fresh_tac = tac_clip == "fresh/TacSprint_Fresh"
		_loop_clip(tac_clip)
		alive.add_node("TacSprint", _anim_node(tac_clip))
		var tac_time_scale := AnimationNodeTimeScale.new()
		alive.add_node("TacTimeScale", tac_time_scale)
		alive.connect_node("TacTimeScale", 0, "TacSprint")
		var tac_blend := AnimationNodeBlend2.new()
		alive.add_node("TacBlend", tac_blend)
		alive.connect_node("TacBlend", 0, last_layer)
		alive.connect_node("TacBlend", 1, "TacTimeScale")
		last_layer = "TacBlend"

	# Crouch branch: a Blend2 that swaps the hip/ADS locomotion for the
	# crouch locomotion (Crouch_Idle 0, Crouch_Fwd at its native 0.50).
	# It sits AFTER AdsBlend so crouch overrides ADS too (there is no
	# crouch-ADS clip). The crouch clips live in the merged UAL library
	# (added as "extra"), so the branch is built only when they resolve.
	# Its own TimeScale node plays the crouch walk at the capped rate
	# (see CROUCH_RATE_MAX).
	# Rig overhaul: 8-way BlendSpace2D (x = strafe, y = forward,
	# Vector2 blend_position) at the measured Cinevva natives with
	# the idle centre, phase-synced (all gaits are 2.0 s loops).
	# Falls back to the old 1D idle->forward space without rigfix.
	var crouch_2d_ready := anim_library_has("rigfix/crouch_fwd") \
		and anim_library_has("rigfix/crouch_back_left") \
		and anim_library_has("extra/Crouch_Idle")
	var crouch_locomotion: AnimationNode = AnimationNodeBlendSpace2D.new() \
		if crouch_2d_ready else AnimationNodeBlendSpace1D.new()
	crouch_locomotion.sync = true
	var crouch_ready := crouch_2d_ready or \
		(anim_library_has("extra/Crouch_Idle") and anim_library_has("extra/Crouch_Fwd"))
	if crouch_ready and crouch_2d_ready:
		_crouch_2d = true
		for point in _crouch_points():
			_loop_clip(String(point[0]))
			(crouch_locomotion as AnimationNodeBlendSpace2D).add_blend_point(
				_anim_node(String(point[0])), point[1], -1, String(point[0]))
	elif crouch_ready:
		_loop_clip("extra/Crouch_Idle")
		(crouch_locomotion as AnimationNodeBlendSpace1D).add_blend_point(_anim_node("extra/Crouch_Idle"), 0.0, -1, "extra/Crouch_Idle")
		_loop_clip("extra/Crouch_Fwd")
		(crouch_locomotion as AnimationNodeBlendSpace1D).add_blend_point(_anim_node("extra/Crouch_Fwd"), CROUCH_WALK_NATIVE, -1, "extra/Crouch_Fwd")
	if crouch_ready:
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
		_has_fresh_crouch = anim_library_has("fresh/Crouch_Fresh")
	else:
		push_warning("[TryHards] CharacterAnimation: no crouch clips on the rig — CrouchBlend skipped")

	# Prone branch (BUILD 11, Stream B, Stage 3): a Blend2 that swaps
	# the hip/crouch locomotion for the held lying pose
	# (pronefix/ProneHold — the first frame of LayToIdle, pelvis
	# 0.04 m). The entry/exit transitions are the ProneEntry/ProneExit
	# OneShots below; the blend lerps at the crouch rate (~10/s), so
	# the body lowers over ~0.1 s like the eye height does. When prone
	# the crouch blend is 0 — the prone branch replaces the crouch
	# branch, it does not stack on it (see _apply_locomotion).
	if _has_prone:
		# Rig overhaul: prone is a 4-direction crawl BlendSpace2D
		# (hold centre, x = strafe, y = forward) with its own
		# TimeScale, driven by local movement direction/speed.
		var prone_feed := "Prone"
		_has_fresh_prone = anim_library_has("fresh/Prone_Idle_Fresh") \
			and anim_library_has("fresh/Prone_Crawl_Fresh")
		if _has_fresh_prone or (anim_library_has("authored/prone_crawl_forward")
				and anim_library_has("rigfix/ProneHold")):
			_prone_2d = true
			var prone_locomotion := AnimationNodeBlendSpace2D.new()
			prone_locomotion.sync = true
			var prone_points := _prone_points()
			for i in prone_points.size():
				var point: Array = prone_points[i]
				_loop_clip(String(point[0]))
				prone_locomotion.add_blend_point(_anim_node(String(point[0])),
					point[1], -1, String(point[0]) + "_" + str(i))
			alive.add_node("ProneLocomotion", prone_locomotion)
			var prone_time_scale := AnimationNodeTimeScale.new()
			alive.add_node("ProneTimeScale", prone_time_scale)
			alive.connect_node("ProneTimeScale", 0, "ProneLocomotion")
			prone_feed = "ProneTimeScale"
		else:
			alive.add_node("Prone", _anim_node("rigfix/ProneHold" if anim_library_has("rigfix/ProneHold") else "pronefix/ProneHold"))
		var prone_blend := AnimationNodeBlend2.new()
		alive.add_node("ProneBlend", prone_blend)
		alive.connect_node("ProneBlend", 0, last_layer)
		alive.connect_node("ProneBlend", 1, prone_feed)
		last_layer = "ProneBlend"

	# Weapon-hold layer (Kevin Iglesias rifle aim, upper-body filtered):
	# locomotion clips swing the arms free, so idle/tac/strafe read as
	# gun dangling one-handed. Blending the authored two-handed aim
	# hold over the legs at a per-state amount (driven in
	# _apply_locomotion) keeps both hands on the rifle. It sits
	# ABOVE Crouch/ProneBlend (grip/mask audit 2026-12-24: below
	# them the unfiltered blends erased it, so the crouch 0.45
	# amount was dead and crouch carry was the raw clip arms) and
	# BELOW the transient/action OneShots, which still override
	# it; ADS/prone/draw set the amount to 0 in the drive table.
	if _has_kevin or _has_shooter:
		var hold_clip := "shooter/bs_aim_idle" if _has_shooter else "kevin/kevin_rifle_aim"
		_loop_clip(hold_clip)
		alive.add_node("HoldAim", _anim_node(hold_clip))
		var hold_blend := AnimationNodeBlend2.new()
		_apply_bone_filter(hold_blend, upper_filters)
		alive.add_node("HoldBlend", hold_blend)
		alive.connect_node("HoldBlend", 0, last_layer)
		alive.connect_node("HoldBlend", 1, "HoldAim")
		last_layer = "HoldBlend"

	# Rig-overhaul transient OneShots (FULL body): sprint enter,
	# sprint stop (+left/right braking variants), crouch enter/exit.
	# They sit above the locomotion branches and BELOW the
	# upper-body action chain (fire/reload/swap/knife/grenade), so
	# an action's arms always win while the legs play the
	# transition; slide/dive/mantle/jump/prone-entry sit further
	# out and mask them, and their play_* paths fade these out so
	# nothing resumes stale underneath a later state.
	# [node, clip, timescale, fade_in, fade_out] — fades/durations
	# from the WZ profile via BlendEngine (sprint enter 0.62 s,
	# stop 0.78 s, walk_to_sprint 0.46 s, pivots 0.42/0.62 s,
	# crouch enter/exit 0.38/0.34 s).
	var sprint_enter_source := _wz_authored_source("WZ_Sprint_Enter", "cinevva/sprint_enter")
	var sprint_stop_source := _wz_authored_source("WZ_Sprint_Stop", "authored/sprint_stop")
	var sprint_stop_left_source := _wz_authored_source("WZ_Sprint_Stop_Left", "authored/sprint_stop_left")
	var sprint_stop_right_source := _wz_authored_source("WZ_Sprint_Stop_Right", "authored/sprint_stop_right")
	for spec in [["SprintEnter", sprint_enter_source, _sprint_enter_scale(), BlendEngine.WZ_SPRINT_ENTER],
			["WalkToSprint", "wz/walk_to_sprint", 1.0, BlendEngine.WZ_WALK_TO_SPRINT],
			["SprintStop", sprint_stop_source, _sprint_stop_scale(), BlendEngine.WZ_SPRINT_STOP],
			["SprintStopLeft", sprint_stop_left_source, _sprint_stop_scale(), BlendEngine.WZ_SPRINT_STOP],
			["SprintStopRight", sprint_stop_right_source, _sprint_stop_scale(), BlendEngine.WZ_SPRINT_STOP],
			["SprintStop180", "wz/sprint_stop_180", 1.0, BlendEngine.WZ_PIVOT_180],
			["PivotLeft90", "wz/pivot_left_90", 1.0, BlendEngine.WZ_PIVOT_90],
			["PivotRight90", "wz/pivot_right_90", 1.0, BlendEngine.WZ_PIVOT_90],
			["PivotLeft180", "wz/pivot_left_180", 1.0, BlendEngine.WZ_PIVOT_180],
			["PivotRight180", "wz/pivot_right_180", 1.0, BlendEngine.WZ_PIVOT_180],
			["RunPivotLeft", _wz_authored_source("WZ_Run_Pivot_Left", ""), 1.0, {"fade_in": 0.08, "fade_out": 0.12}],
			["RunPivotRight", _wz_authored_source("WZ_Run_Pivot_Right", ""), 1.0, {"fade_in": 0.08, "fade_out": 0.12}],
			["CrouchEnter", "cinevva/crouch_enter", CROUCH_ENTER_SCALE, BlendEngine.WZ_CROUCH_ENTER],
			["CrouchExit", "cinevva/crouch_exit", CROUCH_EXIT_SCALE, BlendEngine.WZ_CROUCH_EXIT]]:
		if not anim_library_has(String(spec[1])):
			continue
		alive.add_node(String(spec[0]), _anim_node(String(spec[1])))
		var ts := AnimationNodeTimeScale.new()
		_pending_timescales[String(spec[0]) + "TS"] = float(spec[2])
		alive.add_node(String(spec[0]) + "TS", ts)
		alive.connect_node(String(spec[0]) + "TS", 0, String(spec[0]))
		var shot := AnimationNodeOneShot.new()
		shot.fadein_time = float(spec[3]["fade_in"])
		shot.fadeout_time = float(spec[3]["fade_out"])
		alive.add_node(String(spec[0]) + "Shot", shot)
		alive.connect_node(String(spec[0]) + "Shot", 0, last_layer)
		alive.connect_node(String(spec[0]) + "Shot", 1, String(spec[0]) + "TS")
		last_layer = String(spec[0]) + "Shot"
	_has_sprint_enter = alive.has_node("SprintEnterShot")
	_has_sprint_stop = alive.has_node("SprintStopShot")
	_has_crouch_trans = alive.has_node("CrouchEnterShot")
	if not _has_prone:
		push_warning("[TryHards] CharacterAnimation: no prone clips — PRONE falls back to the crouch branch")

	_has_pivot = alive.has_node("PivotLeft90Shot")
	_has_run_pivot = alive.has_node("RunPivotLeftShot")
	# Fire OneShot — the rifle clip is "weapon/hipfire" (retargeted weapon
	# library); "Pistol Fire" is in NO source GLB, kept only as a fallback.
	# On UAL (no weapon library) the muzzle-fixed Pistol_Shoot copy is
	# the fallback (Stream G) — the rifle finally has a fire clip.
	var fire_clip := ""
	# Muzzle-measured preference (Step 5 verdict on the flagged
	# failure): rifle/rifle_hipfire's muzzle sits 119 deg off
	# forward on this rig (retargeted clip, prop orientation not
	# muzzle-fixed), while aimfix/FireFixed measures <25 deg.
	# The fixed copy wins; the rifle clip is only a fallback.
	if anim_library_has("shooter/bs_fire"):
		fire_clip = "shooter/bs_fire"
	elif anim_library_has("kevin/kevin_rifle_shoot"):
		fire_clip = "kevin/kevin_rifle_shoot"
	elif anim_library_has("aimfix/FireFixed"):
		fire_clip = "aimfix/FireFixed"
	elif anim_library_has("rifle/rifle_hipfire"):
		fire_clip = "rifle/rifle_hipfire"
	elif anim_library_has("weapon/hipfire"):
		fire_clip = "weapon/hipfire"
	elif anim_library_has("Pistol Fire"):
		fire_clip = "Pistol Fire"
	if fire_clip != "":
		_has_fire = true
		alive.add_node("Fire", _anim_node(fire_clip))
		var fire_shot := AnimationNodeOneShot.new()
		fire_shot.fadein_time = BlendEngine.FADE_IN_FIRE # §3: 0.04 s fire fade
		fire_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
		_apply_bone_filter(fire_shot, upper_filters)
		alive.add_node("FireShot", fire_shot)
		alive.connect_node("FireShot", 0, last_layer)
		alive.connect_node("FireShot", 1, "Fire")
		last_layer = "FireShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no fire clip on the rig — Fire OneShot skipped (viewmodel carries fire feedback)")

	# Reload OneShot — UAL rig clip is "Pistol_Reload" (underscore).
	if anim_library_has("Pistol_Reload"):
		_has_reload = true
		alive.add_node("Reload", _anim_node("Pistol_Reload"))
		var reload_shot := AnimationNodeOneShot.new()
		reload_shot.fadein_time = BlendEngine.FADE_IN_RELOAD
		reload_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
		_apply_bone_filter(reload_shot, upper_filters)
		alive.add_node("ReloadShot", reload_shot)
		alive.connect_node("ReloadShot", 0, last_layer)
		alive.connect_node("ReloadShot", 1, "Reload")
		last_layer = "ReloadShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no reload clip on the rig — Reload OneShot skipped")

	# Rifle Reload OneShot — "weapon/reload" (AK/MP5). Same chain position
	# as the pistol reload; play_reload(is_rifle) picks which one fires.
	var reload_rifle_clip := ""
	if anim_library_has("kevin/kevin_rifle_reload"):
		reload_rifle_clip = "kevin/kevin_rifle_reload"
	elif anim_library_has("rifle/rifle_reload"):
		reload_rifle_clip = "rifle/rifle_reload"
	elif anim_library_has("weapon/reload"):
		reload_rifle_clip = "weapon/reload"
	if reload_rifle_clip != "":
		_has_reload_rifle = true
		alive.add_node("ReloadRifle", _anim_node(reload_rifle_clip))
		var reload_rifle_shot := AnimationNodeOneShot.new()
		reload_rifle_shot.fadein_time = BlendEngine.FADE_IN_RELOAD
		reload_rifle_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
		_apply_bone_filter(reload_rifle_shot, upper_filters)
		alive.add_node("ReloadRifleShot", reload_rifle_shot)
		alive.connect_node("ReloadRifleShot", 0, last_layer)
		alive.connect_node("ReloadRifleShot", 1, "ReloadRifle")
		last_layer = "ReloadRifleShot"

	# Swap / Knife / Grenade OneShots — the weapon library's one-shot
	# action clips, all upper-body filtered like fire/reload.
	var action_clips := {
		"Swap": "rifle/rifle_swap" if anim_library_has("rifle/rifle_swap") else "weapon/weapon_swap",
		"Knife": "rifle/knife_swing" if anim_library_has("rifle/knife_swing") else "weapon/knife_swing",
		"Grenade": "shooter/bs_toss_grenade" if anim_library_has("shooter/bs_toss_grenade") else ("rifle/grenade_throw" if anim_library_has("rifle/grenade_throw") else "weapon/grenade_throw"),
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
		_apply_bone_filter(action_shot, upper_filters)
		var shot_name: String = str(action_name) + "Shot"
		alive.add_node(shot_name, action_shot)
		alive.connect_node(shot_name, 0, last_layer)
		alive.connect_node(shot_name, 1, action_name)
		last_layer = shot_name

	# Hit-reaction OneShot (Basic Shooter bs_hit_reaction, upper-body
	# filtered): real clip on damage, on top of the additive flinch.
	if anim_library_has("shooter/bs_hit_reaction"):
		alive.add_node("Hit", _anim_node("shooter/bs_hit_reaction"))
		var hit_shot := AnimationNodeOneShot.new()
		hit_shot.fadein_time = BlendEngine.FADE_IN_ACTION
		hit_shot.fadeout_time = BlendEngine.FADE_OUT_ACTION
		_apply_bone_filter(hit_shot, upper_filters)
		alive.add_node("HitShot", hit_shot)
		alive.connect_node("HitShot", 0, last_layer)
		alive.connect_node("HitShot", 1, "Hit")
		last_layer = "HitShot"
		_has_hit = true

	# Additive lean (Add2): LeanSpace BlendSpace1D (lean_left -1 /
	# lean_neutral 0 / lean_right +1, rest-based spine roll deltas
	# totalling 12 deg) added over the locomotion/crouch/prone
	# result with PER-BONE filters (spine chain only — legs/pelvis/
	# arms untouched). Sits ABOVE the transient/action OneShots
	# (grip/mask audit 2026-12-24: below them a filtered action
	# replaced spine_01..Head wholesale and erased the lean for
	# its duration — fire/reload while leaning snapped upright)
	# and below the full-body mantle/jump/slide chain, which
	# still wins outright. When built, it owns the lean and
	# AdditiveDriver lean is fed 0 (no double-lean).
	if anim_library_has("bs8/lean_left") and anim_library_has("bs8/lean_right"):
		var lean_space := AnimationNodeBlendSpace1D.new()
		lean_space.sync = true
		for lpoint in [["bs8/lean_left", -1.0], ["bs8/lean_neutral", 0.0],
				["bs8/lean_right", 1.0]]:
			_loop_clip(String(lpoint[0]))
			lean_space.add_blend_point(_anim_node(String(lpoint[0])),
				float(lpoint[1]), -1, String(lpoint[0]))
		alive.add_node("LeanSpace", lean_space)
		var lean_add := AnimationNodeAdd2.new()
		_apply_bone_filter(lean_add, _lean_bone_filters())
		alive.add_node("LeanAdd", lean_add)
		alive.connect_node("LeanAdd", 0, last_layer)
		alive.connect_node("LeanAdd", 1, "LeanSpace")
		last_layer = "LeanAdd"
		_has_lean_add = true

	# Turn-in-place is procedural (Patrick 2026-12-20): no OneShot
	# nodes — BlendEngine.turn_step residual + root correction +
	# AdditiveDriver spine comp/shuffle. The bs_turn_* clips stay
	# banked in the library, unwired: a fixed-length stepping clip
	# cannot match a continuously rotating root.

	# Mantle OneShot — FULL body (the whole body climbs), no filter.
	# UAL (BUILD 11): the climb clip is UAL2 "ClimbUp_1m" in the merged
	# library ("extra/ClimbUp_1m", 0.667 s). The scripted climb is
	# 0.5 / 0.65 / 0.9 s by ledge height, so play_mantle time-scales
	# the clip to the climb duration (audit B: at rate 1 the 0.9 s
	# container climb showed standing idle for its last ~0.23 s and
	# the 0.5 s low climb cut the clip at 75%). The old Cinevva
	# "extra/mantle" is retired.
	if anim_library_has("extra/ClimbUp_1m"):
		_has_mantle = true
		_mantle_clip_len = anim_player.get_animation("extra/ClimbUp_1m").length
		alive.add_node("Mantle", _anim_node("extra/ClimbUp_1m"))
		alive.add_node("MantleTimeScale", AnimationNodeTimeScale.new())
		alive.connect_node("MantleTimeScale", 0, "Mantle")
		var mantle_shot := AnimationNodeOneShot.new()
		mantle_shot.fadein_time = BlendEngine.FADE_IN_MANTLE
		mantle_shot.fadeout_time = BlendEngine.FADE_OUT_MANTLE
		alive.add_node("MantleShot", mantle_shot)
		alive.connect_node("MantleShot", 0, last_layer)
		alive.connect_node("MantleShot", 1, "MantleTimeScale")
		last_layer = "MantleShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no mantle clip on the rig — Mantle OneShot skipped")
	# Fresh mantle (Patrick 2026-12-20): Blender-keyed Mantle_Fresh,
	# ONLY for the one motion-warp-validated case (1.10 m ledge,
	# head-on — MantleMotionWarp); every other mantle keeps
	# ClimbUp_1m above. Sits outside MantleShot, inside jump/slide.
	if anim_library_has("fresh/Mantle_Fresh"):
		_has_fresh_mantle = true
		alive.add_node("FreshMantle", _anim_node("fresh/Mantle_Fresh"))
		alive.add_node("FreshMantleTimeScale", AnimationNodeTimeScale.new())
		alive.connect_node("FreshMantleTimeScale", 0, "FreshMantle")
		var fresh_mantle_shot := AnimationNodeOneShot.new()
		fresh_mantle_shot.fadein_time = BlendEngine.FADE_IN_MANTLE
		fresh_mantle_shot.fadeout_time = BlendEngine.FADE_OUT_MANTLE
		alive.add_node("FreshMantleShot", fresh_mantle_shot)
		alive.connect_node("FreshMantleShot", 0, last_layer)
		alive.connect_node("FreshMantleShot", 1, "FreshMantleTimeScale")
		last_layer = "FreshMantleShot"

	# Jump / Slide / Dive OneShots — FULL body, OUTERMOST in the chain
	# (added last, after MantleShot) so a jump/slide/dive overrides
	# everything below it while active, and blends back over fadeout
	# when faded out on landing / slide end (see _fadeout_jump and friends).
	# Clip picks are MEASURED (out/b11_ual_landmarks.gd, Dec 2026):
	# - Jump: the jumpfix copy when the arm fix builds (both arms
	#   pulled to the pistol-aim weapon hold — see
	#   _build_jump_fix_clips), else the authored "extra/Jump" (the
	#   UAL airborne hold, pelvis flat at 0.87 m — but arms WIDE, the
	#   jumping-jack read). The bare "Jump" (UAL1 rig's own library)
	#   is the same clip and stays as the fallback.
	# - Slide: the profile hold clip (Cinevva "Slide", hips 0.15-0.18 m;
	#   UAL "Slide", pelvis 0.048 m — both true low holds).
	#   "extra/slide" stands back up (hips 1.01 at the end) and is
	#   NOT used.
	# - Dive: "extra/dive" only. No fallback to the slide clip (BUILD 11
	#   omni update — nobody fakes a dive).
	var jump_clip := ""
	if anim_library_has(_jump_clip):
		jump_clip = _jump_clip
	elif anim_library_has("extra/Jump"):
		jump_clip = "extra/Jump"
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
	# Jump start / land (rig overhaul, FULL body, above JumpShot):
	# takeoff plays the trimmed grip-fixed JumpStart, then fades to
	# reveal the airborne hold; landing plays JumpLand recovery
	# (not an instant idle) and movement blends out of it. Slide /
	# dive / prone-entry sit further out and mask both.
	# JumpLand = wz light variant (0.34 s) when present, else the
	# rigfix recovery; JumpLandHeavy = wz heavy variant (0.58 s).
	var jump_land_clip := "wz/jump_land_light" if anim_library_has("wz/jump_land_light") else "rigfix/JumpLandFixed"
	var jump_land_scale := 1.0 if jump_land_clip.begins_with("wz/") else JUMP_LAND_SCALE
	for spec in [["JumpStart", "rigfix/JumpStartFixed", JUMP_START_SCALE, BlendEngine.WZ_JUMP_START],
			["JumpLand", jump_land_clip, jump_land_scale, BlendEngine.WZ_JUMP_LAND_LIGHT],
			["JumpLandHeavy", "wz/jump_land_heavy", 1.0, BlendEngine.WZ_JUMP_LAND_HEAVY]]:
		if not anim_library_has(String(spec[1])):
			continue
		alive.add_node(String(spec[0]), _anim_node(String(spec[1])))
		var jts := AnimationNodeTimeScale.new()
		_pending_timescales[String(spec[0]) + "TS"] = float(spec[2])
		alive.add_node(String(spec[0]) + "TS", jts)
		alive.connect_node(String(spec[0]) + "TS", 0, String(spec[0]))
		var jshot := AnimationNodeOneShot.new()
		jshot.fadein_time = float(spec[3]["fade_in"])
		jshot.fadeout_time = float(spec[3]["fade_out"])
		alive.add_node(String(spec[0]) + "Shot", jshot)
		alive.connect_node(String(spec[0]) + "Shot", 0, last_layer)
		alive.connect_node(String(spec[0]) + "Shot", 1, String(spec[0]) + "TS")
		last_layer = String(spec[0]) + "Shot"
	_has_jump_start = alive.has_node("JumpStartShot")
	_has_jump_land = alive.has_node("JumpLandShot")
	_has_jump_land_heavy = alive.has_node("JumpLandHeavyShot")
	# Fresh jump OneShots (Patrick-approved Blender clips) sit
	# above the old UAL jump chain; play_jump fires exactly one
	# by horizontal speed and skips the old chain. Slide/dive
	# remain outside so they still mask a jump.
	for spec in [["FreshJumpInPlace", "fresh/Jump_InPlace", FRESH_JUMP_INPLACE_SCALE],
			["FreshJumpRunning", "fresh/Jump_Running", FRESH_JUMP_RUNNING_SCALE],
			["FreshBunnyHop", "fresh/BunnyHop_Sideways", FRESH_BUNNY_SCALE]]:
		if not anim_library_has(String(spec[1])):
			continue
		alive.add_node(String(spec[0]), _anim_node(String(spec[1])))
		var fts := AnimationNodeTimeScale.new()
		_pending_timescales[String(spec[0]) + "TS"] = float(spec[2])
		alive.add_node(String(spec[0]) + "TS", fts)
		alive.connect_node(String(spec[0]) + "TS", 0, String(spec[0]))
		var fshot := AnimationNodeOneShot.new()
		fshot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		fshot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node(String(spec[0]) + "Shot", fshot)
		alive.connect_node(String(spec[0]) + "Shot", 0, last_layer)
		alive.connect_node(String(spec[0]) + "Shot", 1, String(spec[0]) + "TS")
		last_layer = String(spec[0]) + "Shot"
	_has_fresh_jump_inplace = alive.has_node("FreshJumpInPlaceShot")
	_has_fresh_jump_running = alive.has_node("FreshJumpRunningShot")
	_has_fresh_bunny = alive.has_node("FreshBunnyHopShot")
	if anim_library_has(_slide_clip):
		_has_slide = true
		alive.add_node("Slide", _anim_node(_slide_clip))
		var slide_shot := AnimationNodeOneShot.new()
		slide_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		slide_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("SlideShot", slide_shot)
		alive.connect_node("SlideShot", 0, last_layer)
		alive.connect_node("SlideShot", 1, "Slide")
		last_layer = "SlideShot"
	else:
		push_warning("[TryHards] CharacterAnimation: no slide clip on the rig — Slide OneShot skipped")

	# Slide Start / Slide Exit OneShots — the 3-phase slide (BUILD 11,
	# Stream C): the drop-in (0.83 s) and the push-up cancel (0.50 s)
	# are FULL-body clips from the same chain as the hold, with the
	# same grip-pose right arm (see _build_slide_fix_clips). They sit
	# OUTSIDE the hold (after SlideShot) and INSIDE DiveShot, so a dive
	# still wins over any slide phase. A jump or mantle fired during
	# the exit fades the exit out (play_jump / play_mantle) instead of
	# being masked by it.
	if _has_slide_start:
		alive.add_node("SlideStart", _anim_node(_slide_start_clip))
		var start_shot := AnimationNodeOneShot.new()
		start_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		start_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("SlideStartShot", start_shot)
		alive.connect_node("SlideStartShot", 0, last_layer)
		alive.connect_node("SlideStartShot", 1, "SlideStart")
		last_layer = "SlideStartShot"
	if _has_slide_exit:
		alive.add_node("SlideExit", _anim_node(_slide_exit_clip))
		var exit_shot := AnimationNodeOneShot.new()
		exit_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		exit_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("SlideExitShot", exit_shot)
		alive.connect_node("SlideExitShot", 0, last_layer)
		alive.connect_node("SlideExitShot", 1, "SlideExit")
		last_layer = "SlideExitShot"
	if _has_wz_fullbody and _wz_fullbody_source("WZ_Slide_Cancel") != "":
		# Slide cancel (0.36 s slide -> sprint-ready): outside the
		# exit, inside dive; fired instead of the push-up exit when
		# the slide ends at speed (see _begin_slide_exit).
		alive.add_node("SlideCancel", _anim_node(_wz_fullbody_source("WZ_Slide_Cancel")))
		var cancel_shot := AnimationNodeOneShot.new()
		cancel_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		cancel_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("SlideCancelShot", cancel_shot)
		alive.connect_node("SlideCancelShot", 0, last_layer)
		alive.connect_node("SlideCancelShot", 1, "SlideCancel")
		last_layer = "SlideCancelShot"
		_has_slide_cancel = true
# Fresh slide (Patrick anatomy: butt/front knee on ground, lead
	# leg stretched heel-leading, other folded under; torso recline
	# ~20 deg BAKED, procedural lean delta-only +-8 deg — see
	# SLIDE_LEAN_DELTA_MAX). Outside old slide chain, inside dive.
	if anim_library_has("fresh/Slide_Fresh"):
		# SlideLocomotion BlendSpace2D (direction ring, unit radius;
		# blend_position = slide travel direction): fresh slide is
		# the forward + centre anchor (Patrick anatomy, baked
		# recline), harvested WZ slide samples fill the other 7
		# directions so a sideways/backward slide plays a slide
		# sample facing that way instead of the forward clip
		# gliding. sync OFF: fresh clip is 0.63 s once, WZ samples
		# are 2.0 s loops — phase-sync would stretch the fresh drop.
		var slide_space := AnimationNodeBlendSpace2D.new()
		slide_space.sync = false
		slide_space.add_blend_point(_anim_node("fresh/Slide_Fresh"),
			Vector2(0.0, 1.0), -1, "fresh/Slide_Fresh")
		slide_space.add_blend_point(_anim_node("fresh/Slide_Fresh"),
			Vector2.ZERO, -1, "fresh/Slide_Fresh@centre")
		for slpoint in [["WZ_Slide_Forward_Left", Vector2(-0.707, 0.707)],
				["WZ_Slide_Forward_Right", Vector2(0.707, 0.707)],
				["WZ_Slide_Left", Vector2(-1.0, 0.0)],
				["WZ_Slide_Right", Vector2(1.0, 0.0)],
				["WZ_Slide_Backward_Left", Vector2(-0.707, -0.707)],
				["WZ_Slide_Backward_Right", Vector2(0.707, -0.707)],
				["WZ_Slide_Backward", Vector2(0.0, -1.0)]]:
			var slpoint_name := _bs8_source(String(slpoint[0]))
			if slpoint_name != "":
				_loop_clip(slpoint_name)
				slide_space.add_blend_point(_anim_node(slpoint_name),
					slpoint[1], -1, slpoint_name)
		alive.add_node("SlideLocomotion", slide_space)
		var fs_shot := AnimationNodeOneShot.new()
		fs_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		fs_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("FreshSlideShot", fs_shot)
		alive.connect_node("FreshSlideShot", 0, last_layer)
		alive.connect_node("FreshSlideShot", 1, "SlideLocomotion")
		last_layer = "FreshSlideShot"
	# Sustain loop (f12-14 segment) gates over the slide clip when
	# the slide outlasts the 0.6 s clip; recover OneShot (f14-18)
	# plays the recovery/exit segment on slide end. Both inside
	# dive, outside the old slide chain.
	if anim_library_has("fresh/Slide_Sustain_Fresh"):
		_has_fresh_sustain = true
		_loop_clip("fresh/Slide_Sustain_Fresh")
		alive.add_node("SlideSustain", _anim_node("fresh/Slide_Sustain_Fresh"))
		var sustain_blend := AnimationNodeBlend2.new()
		alive.add_node("SlideSustainBlend", sustain_blend)
		alive.connect_node("SlideSustainBlend", 0, last_layer)
		alive.connect_node("SlideSustainBlend", 1, "SlideSustain")
		last_layer = "SlideSustainBlend"
	if anim_library_has("fresh/Slide_Recover_Fresh"):
		_has_fresh_recover = true
		alive.add_node("FreshRecover", _anim_node("fresh/Slide_Recover_Fresh"))
		var rec_shot := AnimationNodeOneShot.new()
		rec_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		rec_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("FreshRecoverShot", rec_shot)
		alive.connect_node("FreshRecoverShot", 0, last_layer)
		alive.connect_node("FreshRecoverShot", 1, "FreshRecover")
		last_layer = "FreshRecoverShot"
	_has_fresh_slide = alive.has_node("FreshSlideShot")
	_has_fresh_sprint = alive.has_node("SprintBlend")
	_has_fresh_crouch = anim_library_has("fresh/Crouch_Fresh")
	# Fresh dive (Patrick 2026-12-20): Blender-keyed launch ->
	# horizontal airborne -> forearm/chest impact -> prone settle,
	# torso horizontal baked, arms low-ready (gun layer owns upper).
	var dive_clip := ""
	if anim_library_has("fresh/Dive_Fresh"):
		dive_clip = "fresh/Dive_Fresh"
		_has_fresh_dive = true
	elif anim_library_has("rifle/dive"):
		dive_clip = "rifle/dive"
	elif anim_library_has("extra/dive"):
		dive_clip = "extra/dive"
	if dive_clip != "":
		_has_dive = true
		alive.add_node("Dive", _anim_node(dive_clip))
		var dive_shot := AnimationNodeOneShot.new()
		dive_shot.fadein_time = float(BlendEngine.WZ_DIVE["fade_in"])
		dive_shot.fadeout_time = float(BlendEngine.WZ_DIVE["fade_out"])
		alive.add_node("DiveShot", dive_shot)
		alive.connect_node("DiveShot", 0, last_layer)
		alive.connect_node("DiveShot", 1, "Dive")
		last_layer = "DiveShot"
	# Dive recover (WZ authored, prone sprawl -> aim stance): above
	# DiveShot, below prone entry — fires only when a dive ends
	# standing (dive -> prone keeps the prone hold instead).
	if anim_library_has("wz/dive_recover"):
		alive.add_node("DiveRecover", _anim_node("wz/dive_recover"))
		var recover_shot := AnimationNodeOneShot.new()
		recover_shot.fadein_time = 0.10
		recover_shot.fadeout_time = 0.16
		alive.add_node("DiveRecoverShot", recover_shot)
		alive.connect_node("DiveRecoverShot", 0, last_layer)
		alive.connect_node("DiveRecoverShot", 1, "DiveRecover")
		last_layer = "DiveRecoverShot"
		_has_dive_recover = true
	else:
		push_warning("[TryHards] CharacterAnimation: no dive clip on the rig — Dive OneShot skipped (no fake dive)")

	# Prone Entry / Exit OneShots (BUILD 11, Stream B, Stage 3) —
	# FULL body, OUTERMOST in the chain (after DiveShot) so a prone
	# transition overrides everything while it plays. Entry is the
	# reversed LayToIdle (standing -> lying, 1.53 s); exit is the
	# authored LayToIdle forward (lying -> standing). When the entry
	# ends, the ProneBlend (already at 1) holds the lying pose; when
	# the exit ends, the blend (back at 0) shows the hip chain.
	if _has_prone:
		alive.add_node("ProneEntry", _anim_node("rigfix/ProneEntry" if anim_library_has("rigfix/ProneEntry") else "pronefix/ProneEntry"))
		var prone_entry_shot := AnimationNodeOneShot.new()
		prone_entry_shot.fadein_time = BlendEngine.FADE_IN_PRONE_ENTRY
		prone_entry_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("ProneEntryShot", prone_entry_shot)
		alive.connect_node("ProneEntryShot", 0, last_layer)
		alive.connect_node("ProneEntryShot", 1, "ProneEntry")
		last_layer = "ProneEntryShot"
		alive.add_node("ProneExit", _anim_node(
			"rigfix/ProneExit" if anim_library_has("rigfix/ProneExit") else "extra/LayToIdle"))
		var prone_exit_shot := AnimationNodeOneShot.new()
		prone_exit_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		prone_exit_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("ProneExitShot", prone_exit_shot)
		alive.connect_node("ProneExitShot", 0, last_layer)
		alive.connect_node("ProneExitShot", 1, "ProneExit")
		last_layer = "ProneExitShot"

	# Ladder OneShot (Step 2, direction-aware Step 4): full-body
	# looping climb (retargeted Climb Up, in-place — the sim moves
	# the body up the ladder). Outermost: climbing overrides
	# locomotion/upper-body while it lasts; drive()/drive_remote()
	# fire it on LADDER entry and FADE_OUT on exit.
	if anim_library_has("rifle/ladder_up"):
		_has_ladder = true
		_loop_clip("rifle/ladder_up")
		alive.add_node("Ladder", _anim_node("rifle/ladder_up"))
		var ladder_shot := AnimationNodeOneShot.new()
		ladder_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		ladder_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("LadderShot", ladder_shot)
		alive.connect_node("LadderShot", 0, last_layer)
		alive.connect_node("LadderShot", 1, "Ladder")
		last_layer = "LadderShot"
	# Direction-aware ladder (Step 4): the retargeted ladder_down
	# clip gets its own OneShot outermost; play_ladder(dir) fires
	# up/down by climb direction and fades the other out.
	if anim_library_has("rifle/ladder_down"):
		_has_ladder_down = true
		_loop_clip("rifle/ladder_down")
		alive.add_node("LadderDown", _anim_node("rifle/ladder_down"))
		var ladder_down_shot := AnimationNodeOneShot.new()
		ladder_down_shot.fadein_time = BlendEngine.FADE_IN_TRANSIENT
		ladder_down_shot.fadeout_time = BlendEngine.FADE_OUT_TRANSIENT
		alive.add_node("LadderDownShot", ladder_down_shot)
		alive.connect_node("LadderDownShot", 0, last_layer)
		alive.connect_node("LadderDownShot", 1, "LadderDown")
		last_layer = "LadderDownShot"

	alive.connect_node("output", 0, last_layer)

	# --- Life: StateMachine root (Alive holds, Dead holds, Respawn plays the get-up clip once) ---
	var life := AnimationNodeStateMachine.new()
	life.add_node("Alive", alive)
	if anim_library_has("extra/Death01"):
		# Trim the stand/rise preamble off the death (see DEAD_TRIM_SECS —
		# 0.0 on UAL: Death01 falls at once) and register the trimmed copy
		# in its own "trimmed" library on this rig's AnimationPlayer —
		# the source clip is never modified, and each rig instance gets
		# its own library (the same pattern as the "extra" / "weapon"
		# libraries in setup()).
		var dead_anim: Animation = anim_player.get_animation("extra/Death01")
		var trimmed: Animation = _trim_front(dead_anim, DEAD_TRIM_SECS)
		var trimmed_lib := AnimationLibrary.new()
		trimmed_lib.add_animation("DeadTrimmed", trimmed)
		anim_player.add_animation_library("trimmed", trimmed_lib)
		life.add_node("Dead", _anim_node("trimmed/DeadTrimmed"))
	else:
		push_warning("[TryHards] CharacterAnimation: no Death01 clip — death will fall back to Alive/Idle")
		life.add_node("Dead", _anim_node("extra/Idle"))
	var to_dead := AnimationNodeStateMachineTransition.new()
	to_dead.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	# IMMEDIATE, not AT_END: the old AT_END switch waited for the current
	# locomotion loop to finish (up to a full clip length) before the
	# fall even started — a shot bot kept walking for up to ~0.7 s.
	# Death must read at once; the 0.25 s crossfade covers the cut.
	to_dead.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	to_dead.xfade_time = BlendEngine.XFADE_DEATH
	life.add_transition("Alive", "Dead", to_dead)
	# Respawn is a CLIP-PLAYED stand-up, not a crossfade (BUILD 11,
	# Stream J): the old Dead -> Alive xfade (0.25 s) interpolated
	# lying-flat <-> standing and its midpoint was a collapsed body
	# (reel: bbox height 363 -> 40 px, mask area dipping to 434).
	# Respawn plays LayToIdle (lying -> standing, 1.53 s); Dead ->
	# Respawn joins two lying poses (xfade 0.10, XFADE_LYING) and
	# Respawn -> Alive joins two standing poses (xfade 0.10,
	# XFADE_GETUP) and fires automatically when the clip ends. A 0.0 s
	# xfade Dead -> Alive would NOT fix it: that was the old 72.8 deg
	# leg snap — lying -> standing with no clip at all.
	if anim_library_has("extra/LayToIdle"):
		life.add_node("Respawn", _anim_node("extra/LayToIdle"))
		_has_respawn = true
		var to_respawn := AnimationNodeStateMachineTransition.new()
		to_respawn.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
		to_respawn.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
		to_respawn.xfade_time = BlendEngine.XFADE_LYING
		life.add_transition("Dead", "Respawn", to_respawn)
		var get_up := AnimationNodeStateMachineTransition.new()
		get_up.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		# SWITCH_MODE_AT_END, not IMMEDIATE: AUTO with no condition is
		# ALWAYS true (Godot docs — "if there are no advance conditions
		# / expressions"), so an IMMEDIATE auto transition fires the
		# moment the state is entered (probe: Respawn lasted 6 frames).
		# AT_END makes the switch wait for the get-up clip to finish.
		get_up.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		get_up.xfade_time = BlendEngine.XFADE_GETUP
		life.add_transition("Respawn", "Alive", get_up)
		# Re-death mid-get-up keeps the graph connected: travel("Dead")
		# from Respawn must have a path, or the death would silently fail.
		var redeath := AnimationNodeStateMachineTransition.new()
		redeath.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
		redeath.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
		redeath.xfade_time = BlendEngine.XFADE_DEATH
		life.add_transition("Respawn", "Dead", redeath)
	else:
		# No get-up clip on this rig: keep the old direct crossfade
		# respawn (the quarter-second cover) rather than breaking.
		push_warning("[TryHards] CharacterAnimation: no LayToIdle clip — respawn falls back to a direct Dead -> Alive crossfade")
		var to_alive := AnimationNodeStateMachineTransition.new()
		to_alive.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
		to_alive.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
		to_alive.xfade_time = BlendEngine.XFADE_DEATH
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
	from_start.xfade_time = BlendEngine.XFADE_START # explicit (§3 no defaults)
	life.add_transition("Start", "Alive", from_start)

	# OneShot clips must NOT loop (see _unloop_clip): the UAL importer
	# marks Slide_Loop/Jump_Loop LOOP_LINEAR, and a looping OneShot
	# never ends. Un-loop every OneShot clip that exists on this rig.
	# EXEMPTION (Stream G): the slide HOLD (_slide_clip) is the one
	# OneShot that is MEANT to sustain — it holds the low pose for the
	# whole slide and is always ended by an explicit FADE_OUT
	# (_fadeout_slide on every exit path), never by clip end. Stream C
	# made it LOOP_LINEAR deliberately ("the hold loops, so a slide
	# outlasting the clip never freezes") and test_slide asserts it;
	# un-looping it here contradicted that and failed the test at HEAD.
	for one_shot_clip in ["extra/Slide", "extra/Jump", "extra/ClimbUp_1m", "extra/Death01", _slide_start_clip, _slide_exit_clip, "pronefix/ProneEntry", "rigfix/ProneEntry", "extra/LayToIdle", "jumpfix/JumpFixed", "cinevva/sprint_enter", "cinevva/crouch_enter", "cinevva/crouch_exit", "authored/sprint_stop", "authored/sprint_stop_left", "authored/sprint_stop_right", "rigfix/JumpStartFixed", "rigfix/JumpLandFixed", "rigfix/ProneExit", "wz/walk_to_sprint", "wz/sprint_stop_180", "wz/pivot_left_90", "wz/pivot_right_90", "wz/pivot_left_180", "wz/pivot_right_180", "wz/dive_recover", "wz/jump_land_light", "wz/jump_land_heavy", "wz/WZ_Sprint_Enter", "wz/WZ_Sprint_Stop", "wz/WZ_Sprint_Stop_Left", "wz/WZ_Sprint_Stop_Right", "wz/WZ_Run_Pivot_Left", "wz/WZ_Run_Pivot_Right"]:
		if one_shot_clip != "":
			_unloop_clip(one_shot_clip)
	# The trimmed death is a duplicate of Death01 — it inherits the
	# source's loop mode, so un-loop it too if it was built.
	_unloop_clip("trimmed/DeadTrimmed")

	anim_tree.tree_root = life
	anim_tree.active = true
	_apply_pending_timescales()
	# Manual entry: travel() always works, the Start transition does not.
	_travel("Alive")

## AnimationNodeTimeScale.scale is a tree parameter, not a node
## property: static scales for the transient OneShots are applied
## as parameters once the tree exists (and re-applied on the
## packed-bot path, where parameters may not survive pack()).
func _apply_pending_timescales() -> void:
	if anim_tree == null:
		return
	for node_name in _pending_timescales:
		anim_tree.set("parameters/Alive/%s/scale" % node_name,
			float(_pending_timescales[node_name]))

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

## Un-loop a clip used by a OneShot (jump/slide/mantle/death): the UAL
## importer marks the "_Loop"-suffixed sources LOOP_LINEAR (Slide_Loop
## -> "Slide", Jump_Loop -> "Jump"), but a OneShot must play once and
## fade out — a looping OneShot clip never ends. The BUILD 10 invariant
## (OneShot clips are LOOP_NONE) is restored here at build time.
## Runtime-only: mutates the loaded Animation, not the file on disk.
func _unloop_clip(clip_name: String) -> void:
	if anim_player == null:
		return
	if not anim_player.has_animation(clip_name):
		return
	var clip: Animation = anim_player.get_animation(clip_name)
	clip.loop_mode = Animation.LOOP_NONE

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
func _apply_locomotion(speed: float, crouched: bool, ads: bool, move_dir: Vector2 = Vector2(0.0, 1.0), sway_target: float = 0.0, prone: bool = false, aim_pitch: float = 0.0, lean: float = 0.0, tac: bool = false, aim_yaw: float = 0.0, sprinting: bool = false, grounded: bool = true, turn_rate: float = 0.0) -> void:
	if anim_tree == null:
		return
	var dt: float = _manual_step if _manual_step >= 0.0 else maxf(get_physics_process_delta_time(), 1.0 / 60.0)
	_finger_dt = dt
	_ads = ads # remote path feeds ads here, not via set_ads()
	_prone = prone # shared latch: remote/bot prone gets the same IK policy as local
	if _fire_pose_t > 0.0:
		_fire_pose_t -= dt
	# Damped blend vector (BlendEngine): the target is the body-local
	# move direction scaled by the real speed — (strafe, forward) — and
	# the vector eases toward it instead of jumping, so a speed step
	# never pops the pose in one frame. A zero direction means "no
	# steering info" (remote default): fall back to pure forward.
	var dir: Vector2 = move_dir
	if dir.length() < 0.01:
		dir = Vector2(0.0, 1.0)
	var target_vec: Vector2 = dir.normalized() * speed
	# Motion matching (principles only): estimate trajectory accel from
	# target change, predict future velocity, select best pose candidate
	# by continuity+trajectory cost, orientation-warp the damp rate.
	var raw_accel: Vector2 = (target_vec - _prev_target_vec) / dt
	_target_accel = _target_accel.lerp(raw_accel.limit_length(30.0), clampf(10.0 * dt, 0.0, 1.0))
	_prev_target_vec = target_vec
	var mm: Array = BlendEngine.motion_match_step_smooth(_blend_vec, _blend_vel, target_vec, _target_accel, dt)
	_blend_vec = mm[0]
	_blend_vel = mm[1]
	if (_blend_vec - _last_blend_vec).length() > 0.0001:
		anim_tree.set(P_BLEND, _blend_vec)
		_last_blend_vec = _blend_vec
	# Step matching: rate = ground speed / native speed of the clip the
	# BlendSpace is actually playing. The native is the damped blend
	# vector's magnitude (BlendEngine.blended_native_2d): with the UAL
	# ladder (Walk 0.92, Jog 2.49, Sprint 3.01) the native at 4.8 m/s is
	# 3.01, so walk plays the Sprint clip at rate ~1.59 — below the 1.76x
	# leg-blur threshold, and the planted foot never slides. (An older
	# comment here claimed ~0.99 from a pre-remeasure ladder with
	# Sprint 4.83; c08de96 re-measured the UAL natives.) The rate uses
	# the TARGET speed over the DAMPED native, so the planted foot never
	# slides even while the blend is still easing toward a step;
	# STEP_RATE_MAX bounds the transient.
	var native: float = BlendEngine.step_match_native_2d(_blend_vec) # contact native beyond hull (foot plant)
	# Stride warp: cadence anticipates predicted speed (bounded).
	var predicted_speed: float = BlendEngine.predict_trajectory(target_vec, _target_accel).length()
	# Strafe-dominant movement caps cadence (BlendEngine.STRAFE_RATE_MAX,
	# Patrick 2026-12-19 legs too fast); forward cap unchanged.
	var hip_rate: float = clampf(speed / native * BlendEngine.stride_warp(speed, predicted_speed), GameConfig.STEP_RATE_MIN, BlendEngine.step_rate_cap(dir, GameConfig.STEP_RATE_MAX))
	var step_rate: float = hip_rate
	if _has_ads:
		# ADS blend lerps toward 1 (aiming) or 0 (hip) at ~8/s; the ADS
		# blend position already encodes the speed (the ads_idle/ads_walk
		# mix has ground speed = blend position), so the ADS rate is 1.0
		# and the step rate blends between the hip rate and 1.0. The ADS
		# branch is 1D (forward only): its position is the FORWARD
		# component of the blend vector, clamped to the ads_walk native.
		var target_blend := 1.0 if ads else 0.0
		var ab: Array = BlendEngine.smooth_damp(_ads_blend, _ads_vel, target_blend, BlendEngine.ADS_SMOOTH_TIME, dt)
		_ads_blend = ab[0]
		_ads_vel = ab[1]
		_set_guarded(P_ADS_BLEND, _ads_blend)
		if _ads_2d:
			# Direction-preserving clamp into the ADS blend hull;
			# AdsTimeScale matches clip cadence to ground speed so
			# planted feet don't slide at ADS move speed.
			var ads_target := Vector2(clampf(_blend_vec.x, -1.26, 1.26), clampf(_blend_vec.y, -1.06, BS_ADS_WALK_NATIVE))
			# WZ direction damping on the ADS blend position.
			_ads_pos_vec = BlendEngine.wz_damp_direction(_ads_pos_vec, ads_target, dt)
			anim_tree.set(P_ADS_BLEND_POS, _ads_pos_vec)
			_set_guarded(P_ADS_TIMESCALE, clampf(speed / BS_ADS_WALK_NATIVE, 0.5, BlendEngine.step_rate_cap(dir, 3.15))) # ADS sprint 3.02 m/s needs rate 3.12 forward; strafe caps at STRAFE_RATE_MAX (legs too fast)
		else:
			_set_guarded(P_ADS_BLEND_POS, Vector2(0.0, clampf(_blend_vec.y, 0.0, ADS_WALK_NATIVE)))
			_set_guarded(P_ADS_TIMESCALE, 1.0)
		step_rate = lerpf(hip_rate, 1.0, _ads_blend)
	# Phase-velocity smoothing: timescale springs to target (an instant
	# rate step pops leg phase velocity — a glitch source).
	var sr: Array = BlendEngine.smooth_damp(_step_rate, _step_rate_vel, clampf(step_rate, 0.5, 2.9), BlendEngine.RATE_SMOOTH_TIME, dt)
	_step_rate = sr[0]
	_step_rate_vel = sr[1]
	_set_guarded(P_TIMESCALE, _step_rate)

	# Fresh sprint branch: ramp in for sprint state in the forward
	# hemisphere + strafe (SprintLocomotion ring: fresh fwd, WZ
	# diagonals/L/R); backward sprint has no sample wired and stays
	# on the locomotion run-back blend. Tac/ads/crouch/prone own
	# their branches. Rate step-matches the fresh native.
	if _has_fresh_sprint:
		var sprint_on := sprinting and not tac and not ads and not crouched \
			and not prone and dir.y > -0.35
		# Ring-angle damping: the blend pos used to snap to the new
		# direction in one frame (fwd->strafe pop 0.38 m/frame on the
		# foot, TPV audit 2026-12-24). Damp the ANGLE so the pos
		# travels around the ring at constant radius, never through
		# the empty centre of the sprint space.
		var target_angle := atan2(dir.y, dir.x)
		_sprint_angle = lerp_angle(_sprint_angle, target_angle,
			1.0 - exp(-dt / 0.07))
		_sprint_pos_vec = Vector2(cos(_sprint_angle), sin(_sprint_angle)) \
			* FRESH_SPRINT_NATIVE
		_set_guarded(P_SPRINT_POS, _sprint_pos_vec)
		var sb: Array = BlendEngine.smooth_damp(_sprint_blend, _sprint_vel,
			1.0 if sprint_on else 0.0, BlendEngine.AMOUNT_SMOOTH_TIME, dt)
		_sprint_blend = sb[0]
		_sprint_vel = sb[1]
		_set_guarded(P_SPRINT_BLEND, _sprint_blend)
		var spr: Array = BlendEngine.smooth_damp(_sprint_rate, _sprint_rate_vel,
			clampf(speed / FRESH_SPRINT_CONTACT, 0.5, 2.9),
			BlendEngine.RATE_SMOOTH_TIME, dt)
		_sprint_rate = spr[0]; _sprint_rate_vel = spr[1]
		_set_guarded(P_SPRINT_TIMESCALE, _sprint_rate)

	# Tac branch: ramp to the tac gait; clip rate = speed / tac speed
	# (authored at tac pace, so rate ~1.0 at 7.0 m/s). Forward
	# hemisphere only (audit B): the tac clip is a single forward
	# gait, so omni tac strafe/back played it while travelling
	# sideways/backward — a forward glide. Like the sprint branch
	# gate above, strafe/back tac stays on the directional
	# locomotion BlendSpace (strafe-run / run-back samples). The
	# gate is stricter than sprint's: sprint has L/R ring points,
	# tac has none, so pure strafe (dir.y = 0) is already a glide.
	if _has_tac:
		var tac_on := tac and dir.y > 0.35
		var tb: Array = BlendEngine.smooth_damp(_tac_blend, _tac_vel, 1.0 if tac_on else 0.0, BlendEngine.AMOUNT_SMOOTH_TIME, dt)
		_tac_blend = tb[0]
		_tac_vel = tb[1]
		_set_guarded(P_TAC_BLEND, _tac_blend)
		var tcr: Array = BlendEngine.smooth_damp(_tac_rate, _tac_rate_vel,
			clampf(speed / (FRESH_TAC_CONTACT if _has_fresh_tac else BlendEngine.RUN_CONTACT_NATIVE), 0.5, 2.9),
			BlendEngine.RATE_SMOOTH_TIME, dt)
		_tac_rate = tcr[0]; _tac_rate_vel = tcr[1]
		_set_guarded(P_TAC_TIMESCALE, _tac_rate)

	# HoldBlend amount by state (see tree build): strongest in strafe
	# (crossed-arms fix) and idle (low-ready two hands), partial in
	# tac/sprint so the run still reads, 0 in ADS/prone/dead.
	if _has_kevin or _has_shooter:
		var hold_target := 0.8
		if _drawing:
			# Draw owns the arms (procedural reach + left ready
			# override); the aim hold blending through it fought
			# the reach (mask audit D4). Amount ramps via the
			# same smooth-damp, so no pop on draw start/end.
			hold_target = 0.0
		elif _slide_phase != SlidePhase.NONE:
			# NOTE: the slide OneShots are full-body and outermost,
			# so this amount only shapes their fade in/out — the
			# baked slide pose owns the arms during the slide
			# proper (mask audit D1). Kept at 0.45 so the fades
			# land on a two-handed carry, not the raw clip arms.
			hold_target = 0.45
		elif prone or _dead_latch or (ads and not crouched):
			hold_target = 0.0
		elif crouched:
			# Before strafe. Now that HoldBlend sits above
			# CrouchBlend this amount is live (it was erased
			# before): 0.65 pulls the raw crouch-clip arms
			# (handR low/back, foregrip 0.14-0.30 m beyond the
			# left arm) into a two-handed carry. Crouch ADS
			# included — there is no crouch-ADS clip, the hold
			# IS the aim upper body there.
			hold_target = 0.65
		elif absf(dir.x) > 0.5 and speed > 0.5:
			hold_target = 0.85
		elif tac:
			hold_target = 0.35 # tac carry drops the gun low/one-hand-ish
		elif speed > 5.0:
			hold_target = 0.6
		elif speed > 0.5:
			hold_target = 0.65
		if _has_shooter and speed > 0.5 and not crouched:
			# BS locomotion already holds the rifle two-handed; a
			# strong hold layer fighting it was a glitch source.
			# Strafe excepted (grip audit 2026-12-24): the sprint
			# strafe/diag clips push handR to z~0.57 and leave
			# the foregrip 0.25 m beyond the left arm at the
			# 0.2 cap; the crossed-arms fix needs its amount.
			var cap := 0.65 if absf(dir.x) > 0.5 else 0.2
			hold_target = minf(hold_target, cap)
		var hb: Array = BlendEngine.smooth_damp(_hold_blend, _hold_vel, hold_target, BlendEngine.AMOUNT_SMOOTH_TIME, dt)
		_hold_blend = hb[0]
		_hold_vel = hb[1]
		_set_guarded(P_HOLD_BLEND, _hold_blend)

	# Crouch branch. Height ownership (Patrick 2026-12-20): when a
	# height owner is active (enter/exit OneShot, slide recover) the
	# shot owns pelvis height — the blend HOLDS through its fade-in,
	# then ramps underneath the masked branch at the plan's smooth
	# time so it has arrived before the shot fades out onto it.
	# Without an owner (ADS crouch, crouch at speed, no shot clip)
	# the blend alone owns height at the usual amount smooth time.
	# Blend position/TimeScale as before (capped CROUCH_RATE_MAX).
	if _has_crouch:
		var crouch_target := 1.0 if crouched else 0.0
		var plan: Dictionary = BlendEngine.crouch_height_plan(_crouch_owner)
		if _crouch_owner != "":
			_crouch_owner_t += dt
		if _crouch_owner != "" and _crouch_owner_t < float(plan["delay"]):
			_crouch_vel = 0.0 # hold: the OneShot owns height this frame
		else:
			var cb: Array = BlendEngine.smooth_damp(_crouch_blend, _crouch_vel, crouch_target, float(plan["smooth"]), dt)
			_crouch_blend = cb[0]
			_crouch_vel = cb[1]
		_set_guarded(P_CROUCH_BLEND, _crouch_blend)
		if _crouch_2d:
			# 8-way: Vector2 blend_position from the damped velocity
			# vector, clamped to the measured-native hull in that
			# direction; timescale step-matches speed/native, capped.
			_crouch_pos_vec = BlendEngine.blend_position_for_velocity(
				_crouch_points(), _blend_vec)
			_set_guarded(P_CROUCH_POS, _crouch_pos_vec)
			var crouch_native := BlendEngine.direction_native(
				_crouch_points(), dir)
			var crouch_rate2 := 1.0
			if crouched and speed > 0.05 and crouch_native > 0.01:
				crouch_rate2 = clampf(speed / crouch_native,
					GameConfig.STEP_RATE_MIN, CROUCH_RATE_MAX)
			_set_guarded(P_CROUCH_TIMESCALE, crouch_rate2)
		else:
			_set_guarded(P_CROUCH_POS, Vector2(0.0, clampf(speed, 0.0, CROUCH_WALK_NATIVE)))
			var crouch_rate := 1.0
			if crouched:
				crouch_rate = clampf(speed / CROUCH_WALK_NATIVE, GameConfig.STEP_RATE_MIN, CROUCH_RATE_MAX)
			_set_guarded(P_CROUCH_TIMESCALE, crouch_rate)

	# Prone branch (BUILD 11, Stream B, Stage 3): lerp toward 1
	# (lying flat) or 0 at the prone rate (~0.65/s, BlendEngine.
	# PRONE_BLEND_RATE) — the hold arrives over ~1.54 s, exactly when
	# the 1.53 s entry/exit clip ends, so the CLIP does the visible
	# lie-down/stand-up and the blend only takes over the hold. The
	# old crouch rate (10/s) slammed the hold from a mid-sprint pose
	# to lying-flat in 0.1 s UNDER the entry OneShot (Stream J) — the
	# first frames of every prone entry were a fast morph the fade-in
	# could not mask. When prone the crouch blend is 0 — the callers
	# pass crouched=false for PRONE, so the prone branch replaces the
	# crouch branch, it does not stack on it (a stacked blend would
	# show a crouched body under the lying pose).
	if _has_prone:
		var prone_target := 1.0 if prone else 0.0
		_prone_blend = move_toward(_prone_blend, prone_target, BlendEngine.PRONE_BLEND_RATE * dt)
		_set_guarded(P_PRONE_BLEND, _prone_blend)
		if _prone_2d:
			# 4-dir crawl: same Vector2 pattern as crouch, driven by
			# local movement direction/speed (remote/bot identical
			# via drive_remote's move_dir). Fresh prone is ONE clip:
			# backward-dominant movement time-reverses it (push-back
			# crawl), strafe adds additive spine roll into the move
			# (below, via the lean channel) instead of variant clips.
			var prone_points := _prone_points()
			_prone_pos_vec = BlendEngine.blend_position_for_velocity(
				prone_points, _blend_vec)
			_set_guarded(P_PRONE_POS, _prone_pos_vec)
			var prone_native := BlendEngine.direction_native(prone_points, dir)
			var prone_rate := 1.0
			if prone and speed > 0.05 and prone_native > 0.01:
				prone_rate = clampf(speed / prone_native, 0.6, PRONE_RATE_MAX)
				if _has_fresh_prone and dir.y < -0.35 and absf(dir.y) >= absf(dir.x):
					prone_rate = -prone_rate
			_prone_rate = prone_rate
			_set_guarded(P_PRONE_TIMESCALE, prone_rate)
			if prone and _has_fresh_prone and speed > 0.05:
				lean = clampf(lean + clampf(dir.x, -1.0, 1.0) * 0.55, -1.0, 1.0)

	# Procedural turn-in-place (Patrick 2026-12-20): integrate the
	# yaw residual in the shared core so local / remote / bot step
	# identically from the same turn_rate. Eligible standing or
	# crouched, near-still, grounded, no full-body state owning the
	# legs. Root correction is applied by drive()/drive_remote()
	# (they own the mesh yaw); spine comp + shuffle go to the
	# additive layer below, all from this one residual.
	var turn_eligible: bool = grounded and not prone and not _dead_latch \
		and speed <= BlendEngine.TURN_IN_PLACE_MAX_SPEED \
		and _slide_phase == SlidePhase.NONE and not _diving \
		and not _mantling and not _ladder
	var ts: Array = BlendEngine.turn_step(_turn_residual, _turn_stepping,
		turn_rate, turn_eligible, dt)
	_turn_residual = ts[0]
	_turn_stepping = ts[1]
	_turn_correction = ts[2]

	# Additive layer: recoil kick + sway + Layer C pitch aim-offset /
	# lean / flinch, ticked every frame by the driver (deterministic
	# decay/damping — see AdditiveDriver).
	# Additive lean Add2: smoothed lean drives LeanSpace; the Add2
	# amount is pinned at 1 (neutral sample = exact rest = zero
	# delta). AdditiveDriver lean is fed 0 when Add2 owns it.
	if _has_lean_add:
		_lean_pos = move_toward(_lean_pos, clampf(lean, -1.0, 1.0), 6.0 * dt)
		_set_guarded(P_LEAN_POS, _lean_pos)
		_set_guarded(P_LEAN_ADD, 1.0)
	if additive_driver != null:
		additive_driver.set_sway(sway_target)
		# Spine compensation: upper body twists toward the desired
		# facing by the (capped) residual while feet are planted /
		# shuffling round — added to any caller aim-yaw residual.
		additive_driver.set_aim_offset(
			aim_yaw + BlendEngine.turn_spine_comp(_turn_residual), aim_pitch)
		additive_driver.set_turn_shuffle(
			_turn_correction / BlendEngine.TURN_STEP_RATE)
		# Lean Add2 owns lean when wired; driver gets 0 (no double).
		additive_driver.set_lean(0.0 if _has_lean_add else lean)
		# Tac posture: spine hunch forward over the lowered carry —
		# distinct from sprint by posture/carry, not timescale alone.
		# Fresh tac bakes its lean: procedural hunch would double-lean.
		# Slide: procedural back-lean DELTA on the baked ~20 deg
		# (negative pitch = recline), capped by SLIDE_LEAN_DELTA_MAX.
		if _slide_phase != SlidePhase.NONE or _slide_lean_w > 0.001:
			additive_driver.set_posture_pitch(-_slide_lean_w * SLIDE_LEAN_DELTA_MAX)
		else:
			additive_driver.set_posture_pitch(0.16 if tac and not _has_fresh_tac else 0.0)
		additive_driver.set_breathing_context(speed, ads, grounded,
			_dead_latch or prone or _slide_phase != SlidePhase.NONE
			or _diving or _mantling or _ladder)
		additive_driver.tick(dt)
	_update_transients(speed, dir, crouched, prone, ads, sprinting, grounded, dt, turn_rate)
	if _hit_cooldown > 0.0:
		_hit_cooldown -= dt
	# Action hold timers: fade the OneShot out when the game action
	# ends (the retargeted clips are 2.0 s, longer than swap/knife/
	# grenade; reload duration comes from combat via play_reload).
	_tick_action_holds(dt)
	# Hand IK policy (§3): both hands on the gun while alive and in a
	# gun-carry pose; left hand released during reload/
	# knife/grenade (the clip drives it — grip audit 2026-12-24:
	# knife/grenade never released, IK fought the throw/melee clip
	# at up to 0.51 m correction), both released for prone/dive/
	# mantle/ladder/draw/death. Sprint-enter/crouch-transient no
	# longer gate the left hand (grip audit defect 3: the gate
	# left it off the gun 0.5-0.6 s, up to 0.53 m out, then the
	# 0.1 s weight ramp snapped it back at 0.14-0.38 m/frame;
	# keeping IK on lets it track the foregrip through the
	# transient clip instead). Slide exception (Patrick
	# 2026-12-20): the support
	# hand leaves the foregrip to skid the ground in core/sustain —
	# left IK stays allowed with a ground override target (set in
	# _update_weapon_grip_offset), weight scaled by the skid curve
	# so it fades back to the gun on recovery. Right hand stays
	# clip-driven through the slide as before.
	if hand_ik_driver != null:
		var carry: bool = not _dead_latch and _slide_phase == SlidePhase.NONE \
			and not _prone and not _diving and not _mantling and not _ladder \
			and not _drawing
		var skid: bool = _slide_skid_w > 0.001 and not _dead_latch
		# Prone idle (not crawl): support hand on the foregrip
		# like a prone aim; crawl/dive keep hands on the ground.
		# Inspect: IK stays on with a near-gun override target
		# (set in _update_weapon_grip_offset) instead of the
		# hand floating 0.17 m off the handguard on the clip.
		var prone_idle: bool = prone and speed < 0.1 and not _diving \
			and not _dead_latch and _slide_phase == SlidePhase.NONE
		hand_ik_driver.set_allowed(
			(((carry or _drawing) and _reload_hold_t <= 0.0
				and _knife_hold_t <= 0.0 and _grenade_hold_t <= 0.0
				and not _dead_latch and _dive_recover_t <= 0.0)
				or prone_idle) or skid
				or (_slide_phase != SlidePhase.NONE and not _dead_latch),
			carry and _dive_recover_t <= 0.0)
		# Skid weight is the scale whenever it is nonzero, even
		# after the phase hits NONE (slide->prone fade): scale
		# snapping to 1.0 pinned the hand to the ground target
		# then released it in one frame (0.64 m pop, measured).
		# Full weight through the slide phases too: the blended
		# ground<->foregrip target + driver glide carry the hand;
		# scaling by skid left it on the clip, which jumps
		# 0.4-0.5 m at slide entry/exit clip boundaries.
		hand_ik_driver.set_weight_scale(
			1.0 if (carry or prone_idle or _drawing
				or _slide_phase != SlidePhase.NONE) else _slide_skid_w
				if _slide_skid_w > 0.001 else 1.0, 1.0)
		hand_ik_driver.tick(dt)
	# Foot IK policy: plant at idle/crouch/walk, partial at sprint
	# (flight phase), off whenever a full-body transient owns the
	# legs (slide/prone/dive/mantle/ladder/death/air). Reload keeps
	# feet planted — upper body only, reload clip untouched.
	if foot_ik_driver != null:
		var legs_owned: bool = _dead_latch or prone \
			or _slide_phase != SlidePhase.NONE or _diving or _mantling \
			or _ladder or not grounded
		var foot_w := 0.0
		if not legs_owned:
			if _turn_stepping:
				foot_w = 0.25 # shuffle owns the feet; IK only grounds them
			elif crouched or speed < 3.0:
				foot_w = 1.0
			elif speed < 5.2:
				foot_w = 0.8
			elif tac:
				foot_w = 0.35
			else:
				foot_w = 0.45
		foot_ik_driver.set_weight_target(foot_w, speed)
		foot_ik_driver.tick(dt)
	_update_grip_carry_target(speed, crouched, ads, move_dir, prone, aim_pitch, tac)
	# Weapon draw (BUILD 13 Stream V): advanced here, in the shared
	# drive core, so the local drive() and the remote drive_remote()
	# both advance it on the same clock as the locomotion.
	_update_draw(dt)


## Rig-overhaul transient state machines (sprint enter/stop, crouch
## enter/exit, jump start/land timers), ticked from the shared
## drive core so local / remote / bot behave identically. Latches
## (SprintTransition / JumpPhase) fire each OneShot exactly once
## per moment; expiry fades the shot out. Suppressed while ADS,
## inspecting, reloading (arms), sliding/diving/prone/mantling —
## those states own the body and their play_* paths cancel these.
func _update_transients(speed: float, dir: Vector2, crouched: bool,
		prone: bool, ads: bool, sprinting: bool, grounded: bool, dt: float,
		turn_rate: float = 0.0) -> void:
	# Direction-change tracking (pivot read for the audit/tests).
	# direction_change sign: negative = turning right (x=strafe
	# right, y=forward), positive = turning left.
	var dir_change := BlendEngine.direction_change(_prev_move_dir, dir)
	var prev_dir := _prev_move_dir
	# Heading history: velocity direction rotates gradually on a
	# stick reversal, so frame-to-frame dir_change never crosses the
	# pivot threshold. Compare against the heading ~0.3 s ago: a fast
	# swing (>1.15 rad in that window) fires, a slow turn does not.
	_pivot_clock += dt
	if speed <= 0.5 or dir.length() <= 0.5:
		_pivot_dir_history.clear()
	else:
		_pivot_dir_history.append([_pivot_clock, dir])
		while _pivot_dir_history.size() > 1 and _pivot_clock - float(_pivot_dir_history[0][0]) > 0.45:
			_pivot_dir_history.pop_front()
		for sample in _pivot_dir_history:
			if _pivot_clock - float(sample[0]) >= 0.25:
				var ref_change := BlendEngine.direction_change(sample[1], dir)
				if absf(ref_change) > absf(dir_change):
					dir_change = ref_change
					prev_dir = sample[1]
				break
	_pivot_dir_change = dir_change
	if speed > 0.5:
		_prev_move_dir = dir
	if _pivot_t > 0.0:
		_pivot_t -= dt
		if _pivot_t <= 0.0:
			_fadeout_pivots()
	if _pivot_cooldown > 0.0:
		_pivot_cooldown -= dt
	if _run_pivot_t > 0.0:
		_run_pivot_t -= dt
		if _run_pivot_t <= 0.0:
			_fadeout_run_pivots()
	if _run_pivot_cooldown > 0.0:
		_run_pivot_cooldown -= dt
	if _dive_recover_t > 0.0:
		_dive_recover_t -= dt
		if _dive_recover_t <= 0.0 and _has_dive_recover:
			anim_tree.set(P_DIVE_RECOVER_REQ, BlendEngine.exit_request())
	# --- timers / expiry ---
	if _sprint_enter_t > 0.0:
		_sprint_enter_t -= dt
		if _sprint_enter_t <= 0.0 and _has_sprint_enter:
			anim_tree.set(P_SPRINT_ENTER_REQ, BlendEngine.exit_request())
			if _has_wz:
				anim_tree.set(P_WALK_TO_SPRINT_REQ, BlendEngine.exit_request())
			if _sprint_transition == SprintTransition.ENTER:
				_sprint_transition = SprintTransition.SPRINT if _was_sprinting else SprintTransition.NONE
	if _sprint_stop_t > 0.0:
		_sprint_stop_t -= dt
		if _sprint_stop_t <= 0.0:
			_fadeout_sprint_stop()
			if _sprint_transition == SprintTransition.STOP:
				_sprint_transition = SprintTransition.NONE
	if _crouch_trans_t > 0.0:
		_crouch_trans_t -= dt
		if _crouch_trans_t <= 0.0 or speed > 2.2:
			_crouch_trans_t = 0.0
			if _crouch_owner in ["enter", "exit"]:
				_crouch_owner = "" # blend arrived under the mask; it owns now
			if _has_crouch_trans:
				anim_tree.set(P_CROUCH_ENTER_REQ, BlendEngine.exit_request())
				anim_tree.set(P_CROUCH_EXIT_REQ, BlendEngine.exit_request())
	if _jump_start_t > 0.0:
		_jump_start_t -= dt
		if _jump_start_t <= 0.0:
			if _has_jump_start:
				anim_tree.set(P_JUMP_START_REQ, BlendEngine.exit_request())
			if _jump_phase == JumpPhase.START:
				_jump_phase = JumpPhase.AIR
	if _jump_land_t > 0.0:
		_jump_land_t -= dt
		# Movement after recovery: sprinting out of a landing blends
		# to locomotion once the dip has read (~0.2 s), instead of
		# holding the recovery pose at full speed.
		if _jump_land_t <= 0.0 or (speed > 4.5 and _jump_land_t < 0.10):
			_jump_land_t = 0.0
			if _has_jump_land:
				anim_tree.set(P_JUMP_LAND_REQ, BlendEngine.exit_request())
			if _has_jump_land_heavy:
				anim_tree.set(P_JUMP_LAND_HEAVY_REQ, BlendEngine.exit_request())
			if _jump_phase == JumpPhase.LAND:
				_jump_phase = JumpPhase.GROUNDED
	var busy: bool = ads or prone or _inspecting or _dead_latch \
		or _slide_phase != SlidePhase.NONE or _diving or _mantling or _ladder
	if busy and sprinting:
		# Sprinting through a slide/dive/mantle: already sprinting
		# when the body frees up — no sprint-enter clip on exit, and
		# no sprint-stop clip when that resumed sprint later ends.
		_was_sprinting = true
		_suppress_sprint_stop = true
		if _sprint_transition == SprintTransition.NONE:
			_sprint_transition = SprintTransition.SPRINT
	# --- sprint enter / stop latch ---
	if grounded and not busy and not crouched:
		if sprinting:
			_sprint_lateral = dir.x * speed
			if speed > 3.5:
				_sprint_dir = dir
			if not _was_sprinting and speed > 3.5:
				_was_sprinting = true
				# Omni back-sprint: no forward drive-step enter clip
				# while travelling backward (sprint branch gate).
				if _has_sprint_enter and _jump_land_t <= 0.0 and dir.y > -0.35:
					_fadeout_sprint_stop()
					# WZ: accelerating from walk/run plays
					# walk_to_sprint; from near-standstill the
					# sprint_enter drive steps play.
					if _prev_speed >= 2.6 and _has_wz:
						anim_tree.set(P_WALK_TO_SPRINT_REQ,
							AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
						_sprint_enter_t = float(BlendEngine.WZ_WALK_TO_SPRINT["duration"])
					else:
						anim_tree.set(P_SPRINT_ENTER_REQ,
							AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
						_sprint_enter_t = _sprint_enter_secs()
					_sprint_transition = SprintTransition.ENTER
				else:
					_sprint_transition = SprintTransition.SPRINT
		elif _was_sprinting and speed < 2.6:
			_was_sprinting = false
			if _has_sprint_stop and _jump_land_t <= 0.0 and not _suppress_sprint_stop:
				if _sprint_enter_t > 0.0:
					_sprint_enter_t = 0.0
					if _has_sprint_enter:
						anim_tree.set(P_SPRINT_ENTER_REQ, BlendEngine.exit_request())
				# Braking variant: direction reversal at sprint
				# end plays the 180 plant-and-turn; otherwise the
				# lateral step-out by lateral velocity.
				var reversal := absf(BlendEngine.direction_change(_sprint_dir, dir)) > 2.4 and speed > 0.5
				if reversal and _has_wz:
					_last_sprint_stop = "sprint_stop_180"
					anim_tree.set(P_SPRINT_STOP_180_REQ,
						AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
				elif _sprint_lateral < -1.2:
					_last_sprint_stop = "sprint_stop_left"
					anim_tree.set(P_SPRINT_STOP_LEFT_REQ,
						AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
				elif _sprint_lateral > 1.2:
					_last_sprint_stop = "sprint_stop_right"
					anim_tree.set(P_SPRINT_STOP_RIGHT_REQ,
						AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
				else:
					_last_sprint_stop = "sprint_stop"
					anim_tree.set(P_SPRINT_STOP_REQ,
						AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
				_sprint_stop_t = float(BlendEngine.WZ_PIVOT_180["duration"]) if _last_sprint_stop == "sprint_stop_180" else _sprint_stop_secs()
				_sprint_stop_dur = _sprint_stop_t
				_sprint_stop_is_pivot = _last_sprint_stop == "sprint_stop_180"
				_sprint_transition = SprintTransition.STOP
			else:
				_sprint_transition = SprintTransition.NONE
		elif not sprinting and speed >= 2.6:
			pass # sprint -> walk: no stop clip, gait blend covers it
			if speed < 3.5:
				_was_sprinting = false
	# --- crouch enter / exit ---
	# The OneShot owns pelvis height (see BlendEngine height plans):
	# firing it also arms the blend hold/ramp gate in
	# _apply_locomotion, so height is never double-driven.
	if grounded and not busy and _has_crouch_trans and speed < 2.0:
		if crouched and not _was_crouched and not _suppress_crouch_trans:
			anim_tree.set(P_CROUCH_ENTER_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
			_crouch_trans_t = float(BlendEngine.WZ_CROUCH_ENTER["duration"])
			_crouch_owner = "enter"
			_crouch_owner_t = 0.0
		elif not crouched and _was_crouched and not prone:
			anim_tree.set(P_CROUCH_EXIT_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
			_crouch_trans_t = float(BlendEngine.WZ_CROUCH_EXIT["duration"])
			_crouch_owner = "exit"
			_crouch_owner_t = 0.0
	_was_crouched = crouched
	# --- WZ omnidirectional pivots ---
	# Sharp direction change at moderate speed: foot-driven pivot
	# clip (90/180, side by turn sign). Above pivot speed the
	# directional gait + banking covers it; sprint transitions and
	# full-body states outrank pivots (profile priority).
	if grounded and not busy and not crouched and not sprinting \
			and _has_pivot and _pivot_cooldown <= 0.0 \
			and _sprint_stop_t <= 0.0 and _jump_land_t <= 0.0 \
			and speed >= 1.2 and speed <= 4.8 \
			and prev_dir.length() > 0.5 and absf(dir_change) > 1.15:
		var is_180 := absf(dir_change) > 2.4
		var turning_left := dir_change > 0.0
		_last_pivot = "pivot_%s_%s" % ["left" if turning_left else "right", "180" if is_180 else "90"]
		var req := P_PIVOT_LEFT_180_REQ if (is_180 and turning_left) else \
			P_PIVOT_RIGHT_180_REQ if is_180 else \
			P_PIVOT_LEFT_90_REQ if turning_left else P_PIVOT_RIGHT_90_REQ
		anim_tree.set(req, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_pivot_dur = float(BlendEngine.WZ_PIVOT_180["duration"]) if is_180 else float(BlendEngine.WZ_PIVOT_90["duration"])
		_pivot_t = _pivot_dur
		_pivot_strength = clampf(absf(dir_change) / PI, 0.35, 1.0)
		_pivot_cooldown = _pivot_t + 0.15
		_pivot_dir_history.clear()
	# --- WZ authored run pivots (0.44 s) ---
	# At run/sprint speed the 90/180 pivots above stay out (speed
	# cap); a sharp travel-direction change OR a fast controller
	# yaw flick plays the authored plant-and-turn instead. Purely
	# visual: the clip has no root rotation and this never writes
	# body yaw — the movement controller (local) / replicated yaw
	# (remote/bot, same shared core) stays authoritative, so
	# multiplayer peers see the same clip from the same inputs.
	# Full-body states (busy), sprint-stop and landing outrank it;
	# slide/dive/prone/mantle/death cancel it via _cancel_transients.
	var yaw_flick := absf(turn_rate) > RUN_PIVOT_YAW_RATE_MIN
	if grounded and not busy and not crouched and _has_run_pivot \
			and _run_pivot_cooldown <= 0.0 and _pivot_t <= 0.0 \
			and _sprint_stop_t <= 0.0 and _jump_land_t <= 0.0 \
			and speed >= RUN_PIVOT_SPEED_MIN \
			and prev_dir.length() > 0.5 \
			and (absf(dir_change) > RUN_PIVOT_DIR_CHANGE_MIN or yaw_flick):
		var turning_left := dir_change > 0.0 if absf(dir_change) > 0.2 else turn_rate > 0.0
		_last_run_pivot = "run_pivot_left" if turning_left else "run_pivot_right"
		anim_tree.set(P_RUN_PIVOT_LEFT_REQ if turning_left else P_RUN_PIVOT_RIGHT_REQ,
			AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_run_pivot_t = WZ_AUTHORED_RUN_PIVOT_SECS
		_run_pivot_strength = clampf(absf(dir_change) / PI, 0.35, 1.0)
		_run_pivot_cooldown = _run_pivot_t + RUN_PIVOT_COOLDOWN_PAD
		_pivot_dir_history.clear()
	_prev_speed = speed

func _fadeout_sprint_stop() -> void:
	_sprint_stop_is_pivot = false
	if anim_tree == null:
		return
	if _has_sprint_stop:
		anim_tree.set(P_SPRINT_STOP_REQ, BlendEngine.exit_request())
		anim_tree.set(P_SPRINT_STOP_LEFT_REQ, BlendEngine.exit_request())
		anim_tree.set(P_SPRINT_STOP_RIGHT_REQ, BlendEngine.exit_request())
	if _has_wz:
		anim_tree.set(P_SPRINT_STOP_180_REQ, BlendEngine.exit_request())

func _fadeout_run_pivots() -> void:
	if anim_tree == null or not _has_run_pivot:
		return
	anim_tree.set(P_RUN_PIVOT_LEFT_REQ, BlendEngine.exit_request())
	anim_tree.set(P_RUN_PIVOT_RIGHT_REQ, BlendEngine.exit_request())

func _fadeout_pivots() -> void:
	if anim_tree == null or not _has_pivot:
		return
	for req in [P_PIVOT_LEFT_90_REQ, P_PIVOT_RIGHT_90_REQ,
			P_PIVOT_LEFT_180_REQ, P_PIVOT_RIGHT_180_REQ]:
		anim_tree.set(req, BlendEngine.exit_request())

## Cancel every rig-overhaul transient (slide/dive/prone/mantle/
## death own the body next; nothing may resume stale underneath).
func _cancel_transients() -> void:
	_sprint_enter_t = 0.0
	_sprint_stop_t = 0.0
	_crouch_trans_t = 0.0
	_crouch_owner = "" # full-body state owns the body; blend re-owns height
	_jump_start_t = 0.0
	_jump_land_t = 0.0
	_pivot_t = 0.0
	_pivot_strength = 0.0
	_run_pivot_t = 0.0
	_run_pivot_strength = 0.0
	_sprint_stop_is_pivot = false
	_dive_recover_t = 0.0
	_sprint_transition = SprintTransition.NONE
	_was_sprinting = false
	if anim_tree == null:
		return
	if _has_sprint_enter:
		anim_tree.set(P_SPRINT_ENTER_REQ, BlendEngine.exit_request())
	_fadeout_sprint_stop()
	if _has_crouch_trans:
		anim_tree.set(P_CROUCH_ENTER_REQ, BlendEngine.exit_request())
		anim_tree.set(P_CROUCH_EXIT_REQ, BlendEngine.exit_request())
	if _has_jump_start:
		anim_tree.set(P_JUMP_START_REQ, BlendEngine.exit_request())
	if _has_fresh_jump_inplace:
		anim_tree.set(P_FRESH_JUMP_INPLACE_REQ, BlendEngine.exit_request())
	if _has_fresh_jump_running:
		anim_tree.set(P_FRESH_JUMP_RUNNING_REQ, BlendEngine.exit_request())
	if _has_fresh_bunny:
		anim_tree.set(P_FRESH_BUNNY_REQ, BlendEngine.exit_request())
	if _has_jump_land:
		anim_tree.set(P_JUMP_LAND_REQ, BlendEngine.exit_request())
	if _has_jump_land_heavy:
		anim_tree.set(P_JUMP_LAND_HEAVY_REQ, BlendEngine.exit_request())
	if _has_wz:
		anim_tree.set(P_WALK_TO_SPRINT_REQ, BlendEngine.exit_request())
	_fadeout_pivots()
	_fadeout_run_pivots()
	if _has_dive_recover:
		anim_tree.set(P_DIVE_RECOVER_REQ, BlendEngine.exit_request())

func _tick_action_holds(dt: float) -> void:
	if _reload_hold_t > 0.0:
		_reload_hold_t -= dt
		if _reload_hold_t <= 0.0:
			if _has_reload:
				anim_tree.set(P_RELOAD_REQ, BlendEngine.exit_request())
			if _has_reload_rifle:
				anim_tree.set(P_RELOAD_RIFLE_REQ, BlendEngine.exit_request())
	if _swap_hold_t > 0.0:
		_swap_hold_t -= dt
		if _swap_hold_t <= 0.0 and _has_swap:
			anim_tree.set(P_SWAP_REQ, BlendEngine.exit_request())
	if _knife_hold_t > 0.0:
		_knife_hold_t -= dt
		if _knife_hold_t <= 0.0 and _has_knife:
			anim_tree.set(P_KNIFE_REQ, BlendEngine.exit_request())
	if _grenade_hold_t > 0.0:
		_grenade_hold_t -= dt
		if _grenade_hold_t <= 0.0 and _has_grenade:
			anim_tree.set(P_GRENADE_REQ, BlendEngine.exit_request())

## Procedural turn-in-place reads (Patrick 2026-12-20). The residual
## is desired-minus-body yaw; root correction = -residual applied to
## the mesh yaw by drive()/drive_remote(), spine comp + shuffle are
## fed to AdditiveDriver in _apply_locomotion from the same signal.
func turn_residual() -> float:
	return _turn_residual

func turn_stepping() -> bool:
	return _turn_stepping

func turn_correction_rate() -> float:
	return _turn_correction

## Crouch height owner: "", "enter", "exit", "slide_to_crouch".
func crouch_height_owner() -> String:
	return _crouch_owner

## Hit-reaction flinch (§3 Layer C, 0.15 s additive). Combat/bot
## damage paths call this; strength scales with damage fraction.
func play_flinch(strength: float = 1.0) -> void:
	if additive_driver != null and not _dead_latch:
		additive_driver.trigger_flinch(strength)
	if _has_hit and not _dead_latch and _hit_cooldown <= 0.0 and anim_tree != null:
		anim_tree.set(P_HIT_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_hit_cooldown = 0.5

## Last additive hit nudge applied (tests/diagnostics; 0 = none yet).
var last_hit_nudge_strength := 0.0

## Additive-only hit nudge for a target the shooter can see (bot /
## remote puppet): same 0.15 s Layer C flinch envelope as
## play_flinch, but NO HitShot OneShot clip and no cooldown spent —
## the reaction reads on the body without a new clip/state. Remote
## puppets never reach PlayerCombat.apply_damage locally (the hit is
## a server claim), so this is their only hit reaction; bots/local
## also get play_flinch from apply_damage the same frame, and
## trigger_flinch restarts (never stacks) the envelope, so the two
## calls cannot double the amplitude. Returns false when dead.
func play_hit_nudge(strength: float = 1.0) -> bool:
	if _dead_latch:
		return false
	last_hit_nudge_strength = clampf(strength, 0.0, 2.0)
	if additive_driver != null:
		additive_driver.trigger_flinch(last_hit_nudge_strength)
	return true

## Inspect state for the IK policy (combat owns the inspect timer;
## the body has no inspect clip — left hand simply releases).
func set_inspecting(on: bool) -> void:
	_inspecting = on

func is_inspecting() -> bool:
	return _inspecting

## Hand-to-marker distances (right Grip, left Foregrip), metres.
func hand_marker_distances() -> Vector2:
	if hand_ik_driver == null:
		return Vector2(-1.0, -1.0)
	return hand_ik_driver.hand_marker_distances()

## Palm-centre contact distances (right grip, left foregrip), m.
func palm_contact_distances() -> Vector2:
	if hand_ik_driver == null:
		return Vector2(-1.0, -1.0)
	var contact := _fore_contact_pos
	contact.z *= _fore_scale
	return hand_ik_driver.palm_contact_distances(_grip_corr_q * contact)

func ik_weights() -> Vector2:
	if hand_ik_driver == null:
		return Vector2.ZERO
	return Vector2(hand_ik_driver.weight_right(), hand_ik_driver.weight_left())

func has_ladder_clip() -> bool:
	return _has_ladder

func drive(movement: PlayerMovement) -> void:
	if anim_tree == null:
		return
	var speed: float = movement.anim_speed # blocked-push gait (Patrick 2026-12-17)
	var pose: int = movement.current_pose
	# CROUCH uses the crouch branch; PRONE uses the prone branch
	# (reversed LayToIdle entry + held lying pose, Stage 3) — the two
	# branches do not stack (see _apply_locomotion).
	var crouched: bool = pose == PlayerMovement.Pose.CROUCH
	var prone: bool = pose == PlayerMovement.Pose.PRONE
	# Prone-transition source (audit B): the entry/exit clips start/
	# end at STAND height, so firing them from crouch/dive/slide
	# popped the body upright first (dive->prone pelvis +0.235 m in
	# one 20 fps frame, rendered). Those sources morph on the
	# blends instead; dive/slide landings snap the prone hold under
	# the dive/slide fade-out. Prone->crouch likewise skips both
	# stand-height clips (exit + crouch-enter) and cross-morphs.
	_suppress_crouch_trans = _prev_drive_pose == PlayerMovement.Pose.PRONE \
		and pose == PlayerMovement.Pose.CROUCH
	if pose == PlayerMovement.Pose.PRONE and _prev_drive_pose in [
			PlayerMovement.Pose.DIVE, PlayerMovement.Pose.SLIDE]:
		_prone_blend = 1.0
	# CAMERA-relative move direction for the 2D blend space
	# (x = strafe, y = forward): the real horizontal velocity in
	# camera-yaw space, so the blend follows where the body
	# actually goes relative to where it faces — including slides
	# and knockback, not just the stick. The local player's body
	# node never rotates (look yaws the view rig alone), so the
	# old body-basis read turned a camera-forward run after a
	# 90 deg turn into a strafe clip. Bots are unaffected: their
	# rig yaw folds into body yaw, so camera yaw == aim yaw.
	var cam_basis: Basis = movement.camera_yaw_basis()
	var vel_local: Vector3 = cam_basis.inverse() * Vector3(movement.velocity.x, 0.0, movement.velocity.z)
	var move_dir: Vector2 = movement.anim_move_dir
	# Turn rate + lateral velocity (banking lean + additive sway share
	# these inputs; computed once, before the locomotion core).
	# Camera yaw, not body yaw: body yaw is 0 forever for the player,
	# so banking/sway/turn-in-place never fired on a look turn.
	var yaw: float = movement.camera_yaw()
	var turn_rate := 0.0
	if _has_prev_yaw:
		turn_rate = wrapf(yaw - _prev_yaw, -PI, PI) / maxf(_phase_dt(), 0.001)
	_prev_yaw = yaw
	_has_prev_yaw = true
	var lateral: float = Vector3(movement.velocity.x, 0.0, movement.velocity.z).dot(cam_basis.x)
	var sway_target: float = clampf(-turn_rate * BlendEngine.SWAY_TURN_GAIN, -BlendEngine.SWAY_MAX, BlendEngine.SWAY_MAX)
	var aim_pitch: float = movement.view_rig.rotation.x if movement.view_rig != null else 0.0
	# The mesh itself yaws to the camera heading (below), so the
	# spine aim-offset yaw residual is 0 — passing the full
	# camera-vs-body yaw here would double-twist the torso now
	# that the legs/body face the camera. Pitch offset stays.
	var aim_yaw := 0.0
	# Mesh heading relative to the body node: face the camera.
	# Without this the shadow/own-legs body faced world -Z forever
	# while the blend (now camera-relative) played a forward run.
	var mesh_yaw: float = wrapf(yaw - movement.global_rotation.y, -PI, PI)
	_apply_locomotion(speed, crouched, _ads, move_dir, sway_target, prone,
		# Spine lean is wall-clamped with the camera (factor from
		# last tick: drive runs before _update_fov_and_roll) so the
		# body never rolls through a wall the camera stopped at.
		aim_pitch, movement.lean_target * movement.lean_clamp_factor,
		movement.is_tac_sprinting, aim_yaw,
		movement.state == PlayerMovement.State.SPRINT \
			or movement.state == PlayerMovement.State.TAC_SPRINT,
		movement.is_on_floor(), turn_rate)
	# Ladder climb (Step 1 state, Step 2 clip): fire the looping
	# climb OneShot once on entry, fade out on exit.
	if movement.state == PlayerMovement.State.LADDER:
		var ladder_dir := 0
		if movement.velocity.y > 0.1:
			ladder_dir = 1
		elif movement.velocity.y < -0.1:
			ladder_dir = -1
		if not _ladder or (ladder_dir != 0 and ladder_dir != _ladder_dir):
			play_ladder(ladder_dir if ladder_dir != 0 else 1)
		_ladder = true
	else:
		if _ladder:
			_fadeout_ladder()
		_ladder = false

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
	# The slide goes through the 3-phase machine (Start -> Hold ->
	# Exit) instead of a bare fire/fadeout: the exit clip is the
	# cancel read, and the drop-in is the entry read.
	_update_slide_phases(pose == PlayerMovement.Pose.SLIDE, speed,
		pose == PlayerMovement.Pose.CROUCH, move_dir,
		pose == PlayerMovement.Pose.PRONE)
	# Prone fires its entry/exit OneShots once per transition (the
	# hold itself is the ProneBlend, driven by _apply_locomotion).
	# Entry only from an upright source: crouch/dive/slide entries
	# morph on the blends (see _prev_drive_pose note above), and
	# DEAD (Pose.PRONE) must not fire it under the Dead state.
	# Exit only to an upright grounded destination: prone->crouch
	# cross-morphs, prone->mantle/dive/slide/air is owned by that
	# state's shot, not a stand-up clip masking it.
	if pose == PlayerMovement.Pose.PRONE:
		if not _prone_shot_fired and _prev_drive_pose not in [
				PlayerMovement.Pose.CROUCH, PlayerMovement.Pose.DIVE,
				PlayerMovement.Pose.SLIDE] \
				and movement.state != PlayerMovement.State.DEAD:
			play_prone_entry()
		_prone_shot_fired = true
	else:
		if _prone_shot_fired and pose == PlayerMovement.Pose.STAND \
				and movement.is_on_floor():
			play_prone_exit()
		_prone_shot_fired = false
	_prev_drive_pose = pose
	if pose == PlayerMovement.Pose.DIVE:
		if not _diving:
			play_dive()
		_diving = true
	else:
		if _diving:
			_fadeout_dive()
			if pose != PlayerMovement.Pose.PRONE:
				play_dive_recover()
		_diving = false
	if movement.is_on_floor():
		if _airborne:
			if _air_time > 0.25 and pose not in [PlayerMovement.Pose.SLIDE,
					PlayerMovement.Pose.DIVE, PlayerMovement.Pose.PRONE,
					PlayerMovement.Pose.MANTLE]:
				play_land(_air_time > 1.0) # long fall = heavy landing
			else:
				_fadeout_jump()
		_airborne = false
		_air_time = 0.0
	else:
		_air_time += _phase_dt()
		if not _airborne and movement.velocity.y > 0.5:
			play_jump(Vector2(movement.velocity.x, movement.velocity.z).length(), absf(vel_local.x), absf(vel_local.z))
		_airborne = true

	# Banking lean (WZ profile): turn bank capped at
	# MAX_BANK_RADIANS (~11.5 deg), plus the strafe term, damped
	# at BANK_RESPONSE. Scales down near idle via bank_target.
	# Measured turn gain kept (profile bank_target gain reads
	# 0.067 rad at a 2.6 rad/s turn, under the design roll);
	# profile cap + response apply.
	var target: float = clampf(-turn_rate * GameConfig.BANK_TURN_GAIN + lateral * GameConfig.BANK_STRAFE_GAIN, -WZAnimationProfile.MAX_BANK_RADIANS, WZAnimationProfile.MAX_BANK_RADIANS)
	# Directional slide lean — DELTA ONLY (see SLIDE_LEAN_DELTA_MAX):
	# baked ~20 deg recline is the fixed base; procedural adds at
	# most +-8 deg, scaled by lateral direction and slide speed.
	if pose == PlayerMovement.Pose.SLIDE:
		var slide_delta := clampf(movement.slide_lean.x \
			* clampf(speed / 5.5, 0.0, 1.0), -1.0, 1.0) * SLIDE_LEAN_DELTA_MAX
		target = clampf(target + slide_delta,
			-(WZAnimationProfile.MAX_BANK_RADIANS + SLIDE_LEAN_DELTA_MAX),
			WZAnimationProfile.MAX_BANK_RADIANS + SLIDE_LEAN_DELTA_MAX)
	# Bank spring (anim-stack tune): velocity-carrying damp so turn
	# entry/exit roll eases instead of stepping roll velocity.
	var bk: Array = BlendEngine.smooth_damp(_bank, _bank_vel, target,
		2.0 / WZAnimationProfile.BANK_RESPONSE, _phase_dt())
	_bank = bk[0]; _bank_vel = bk[1]
	# Body facing (feel pass): normally the camera heading, but an
	# omni slide/dive faces its TRAVEL direction (sideways/backward
	# slide reads as a slide, not a forward clip gliding sideways),
	# and prone-after-dive keeps the dive facing until standing.
	# Yaw is rate-limited, never snapped: pivots turn the body.
	var facing_yaw := mesh_yaw
	var facing_rate := 12.0 if speed < 3.0 else 7.5
	if pose == PlayerMovement.Pose.SLIDE and movement.slide_dir.length_squared() > 0.01:
		facing_yaw = wrapf(atan2(-movement.slide_dir.x, -movement.slide_dir.z) - movement.global_rotation.y, -PI, PI)
		facing_rate = 10.0
	elif pose == PlayerMovement.Pose.DIVE and movement.dive_dir.length_squared() > 0.01:
		facing_yaw = wrapf(atan2(-movement.dive_dir.x, -movement.dive_dir.z) - movement.global_rotation.y, -PI, PI)
		facing_rate = 14.0
	elif pose == PlayerMovement.Pose.PRONE:
		facing_rate = 1.2 # prone turn is slow: dive facing holds, then drags round
	elif speed <= BlendEngine.TURN_IN_PLACE_MAX_SPEED \
			and pose in [PlayerMovement.Pose.STAND, PlayerMovement.Pose.CROUCH]:
		# Turn-in-place root correction: the body lags the camera by
		# the residual (feet planted under threshold, shuffling round
		# past it) instead of rotating under a stepping clip. The
		# residual integrator is the smoothing, so no rate limit here.
		facing_yaw = wrapf(mesh_yaw - _turn_residual, -PI, PI)
		facing_rate = 1000.0
	if not _mesh_yaw_init:
		_mesh_yaw = facing_yaw
		_mesh_yaw_init = true
	else:
		var dyaw: float = wrapf(facing_yaw - _mesh_yaw, -PI, PI)
		_mesh_yaw = wrapf(_mesh_yaw + clampf(dyaw,
			-facing_rate * _phase_dt(),
			facing_rate * _phase_dt()), -PI, PI)
	rotation = Vector3(0.0, _mesh_yaw, _bank)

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
##                                             after DEAD travels to Respawn,
##                                             the get-up clip, then Alive)
## `ads` is optional: pass true while the remote player is aiming and the
## ADS locomotion branch blends in like the local player's.
## `move_dir` is optional (default pure forward): the remote player's
## body-local move direction (x = strafe, y = forward), so a strafing
## remote plays the strafe clip in the 2D space instead of a forward run.
## The Net stream does not replicate direction yet (packets carry pos/yaw/
## pitch only) — until it does, remotes default to forward. Sway is 0.0
## for remotes for the same reason (no turn rate in the packet).
func drive_remote(speed: float, state: int, ads: bool = false, move_dir: Vector2 = Vector2(0.0, 1.0), aim_pitch: float = 0.0, lean: float = 0.0, ladder_dir: int = 0, turn_rate: float = 0.0) -> void:
	if anim_tree == null:
		return
	if state == RemoteState.DEAD:
		# Latch: travel once, then hold — re-travelling every frame
		# would restart the fall.
		if _remote_state != RemoteState.DEAD:
			play_death()
			_cancel_draw() # a dead player is not mid-draw
		_remote_state = RemoteState.DEAD
		return
	if _remote_state == RemoteState.DEAD:
		play_respawn()
	# One-shot fadeouts on state exit (the matching fire is on entry, below).
	# Slide exits go through the phase machine (Start -> Hold -> Exit),
	# not a bare fadeout — the exit clip is the cancel read.
	if _remote_state == RemoteState.MANTLE and state != RemoteState.MANTLE:
		_fadeout_mantle()
	if _remote_state == RemoteState.JUMP and state != RemoteState.JUMP:
		if state in [RemoteState.IDLE, RemoteState.MOVE, RemoteState.CROUCH]:
			play_land(_remote_air_t > 1.0)
		else:
			_fadeout_jump()
		_remote_air_t = 0.0
	elif _remote_state == RemoteState.DIVE and state != RemoteState.DIVE:
		_fadeout_dive()
		if state != RemoteState.PRONE:
			play_dive_recover()
	if state == RemoteState.JUMP:
		_remote_air_t += _manual_step if _manual_step >= 0.0 else maxf(get_physics_process_delta_time(), 1.0 / 60.0)
	var crouched: bool = state == RemoteState.CROUCH
	var prone: bool = state == RemoteState.PRONE
	# Same prone-transition source rules as drive() (audit B).
	_suppress_crouch_trans = _remote_state == RemoteState.PRONE \
		and state == RemoteState.CROUCH
	if state == RemoteState.PRONE and _remote_state in [
			RemoteState.DIVE, RemoteState.SLIDE]:
		_prone_blend = 1.0
	# Replicated pitch/lean feed Layer C so enemies see aim + lean
	# (Step 4 wires the snapshot fields; defaults keep old callers).
	_diving = state == RemoteState.DIVE
	_mantling = state == RemoteState.MANTLE
	_apply_locomotion(speed, crouched, ads, move_dir, 0.0, prone, aim_pitch, lean,
		state == RemoteState.MOVE and speed > 6.2, 0.0,
		state == RemoteState.MOVE and speed > 5.2,
		state not in [RemoteState.JUMP, RemoteState.DIVE, RemoteState.LADDER],
		turn_rate)
	if state == RemoteState.LADDER:
		if not _ladder or (ladder_dir != 0 and ladder_dir != _ladder_dir):
			play_ladder(ladder_dir if ladder_dir != 0 else 1)
		_ladder = true
	elif _ladder:
		_fadeout_ladder()
		_ladder = false
	_update_slide_phases(state == RemoteState.SLIDE, speed,
		state == RemoteState.CROUCH, move_dir,
		state == RemoteState.PRONE)
	# One-shot fires on state entry only.
	if state == RemoteState.MANTLE and _remote_state != RemoteState.MANTLE:
		play_mantle(false)
	if state == RemoteState.JUMP and _remote_state != RemoteState.JUMP:
		play_jump(speed, absf(move_dir.x) * speed, absf(move_dir.y) * speed)
	elif state == RemoteState.DIVE and _remote_state != RemoteState.DIVE:
		play_dive()
	if state == RemoteState.PRONE and _remote_state != RemoteState.PRONE:
		if _remote_state not in [RemoteState.CROUCH, RemoteState.DIVE,
				RemoteState.SLIDE]:
			play_prone_entry()
		_prone_shot_fired = true
	elif _remote_state == RemoteState.PRONE and state != RemoteState.PRONE:
		if state in [RemoteState.IDLE, RemoteState.MOVE]:
			play_prone_exit()
		_prone_shot_fired = false
	# Remote facing/banking (feel pass): slide/dive/prone bodies face
	# their travel direction (move_dir), turns bank the body — the
	# same read the local player gets, smoothed so 20 Hz snapshots
	# never snap the mesh. Offset eases back to 0 on stand/move.
	var dt_r: float = _manual_step if _manual_step >= 0.0 else maxf(get_physics_process_delta_time(), 1.0 / 60.0)
	var yaw_target := 0.0
	if state in [RemoteState.SLIDE, RemoteState.DIVE] and move_dir.length() > 0.1:
		yaw_target = atan2(-move_dir.x, move_dir.y)
	elif state == RemoteState.PRONE:
		yaw_target = _remote_yaw_offset
	var dyaw_r: float = wrapf(yaw_target - _remote_yaw_offset, -PI, PI)
	_remote_yaw_offset = wrapf(_remote_yaw_offset + clampf(dyaw_r, -10.0 * dt_r, 10.0 * dt_r), -PI, PI)
	var bank_target: float = clampf(-turn_rate * GameConfig.BANK_TURN_GAIN \
		+ move_dir.x * speed * GameConfig.BANK_STRAFE_GAIN,
		-WZAnimationProfile.MAX_BANK_RADIANS, WZAnimationProfile.MAX_BANK_RADIANS)
	# Directional slide lean, remote read: same delta-only rule
	# (baked recline base, procedural capped +-8 deg, speed-scaled).
	if state == RemoteState.SLIDE:
		var slide_delta_r := clampf(move_dir.x \
			* clampf(speed / 5.5, 0.0, 1.0), -1.0, 1.0) * SLIDE_LEAN_DELTA_MAX
		bank_target = clampf(bank_target + slide_delta_r,
			-(WZAnimationProfile.MAX_BANK_RADIANS + SLIDE_LEAN_DELTA_MAX),
			WZAnimationProfile.MAX_BANK_RADIANS + SLIDE_LEAN_DELTA_MAX)
	var bkr: Array = BlendEngine.smooth_damp(_bank, _bank_vel, bank_target,
		2.0 / WZAnimationProfile.BANK_RESPONSE, dt_r)
	_bank = bkr[0]; _bank_vel = bkr[1]
	# Turn-in-place root correction: parent yaw is the desired
	# (replicated) facing; the body lags it by the residual.
	rotation = Vector3(0.0, _remote_yaw_offset - _turn_residual, _bank)
	_remote_state = state

func drive_bot(bot: BotController) -> void:
	if anim_tree == null:
		return
	# Bots have no jump/slide in their fixed patterns; the crouch bot
	# uses the crouch branch, every other live bot is plain locomotion.
	# The STRAFE bot moves sideways (velocity along body x) — its
	# body-local velocity feeds the 2D space, so it plays the strafe
	# clip instead of a forward run while moving sideways.
	# §7: bots run the movement sim, so pose comes from the real
	# state, not the spawn pattern. Every sim state maps (audit B:
	# mantle/dive/air/ladder/downed fell through to MOVE, so a
	# mantling or diving bot showed a plain run).
	var state: int = RemoteState.MOVE
	if bot.health <= 0.0 or bot.state == PlayerMovement.State.DEAD:
		state = RemoteState.DEAD
	elif bot.state == PlayerMovement.State.CROUCH_IDLE \
			or bot.state == PlayerMovement.State.CROUCH_WALK:
		state = RemoteState.CROUCH
	elif bot.state == PlayerMovement.State.SLIDE:
		state = RemoteState.SLIDE
	elif bot.state == PlayerMovement.State.PRONE \
			or bot.state == PlayerMovement.State.DOWNED:
		state = RemoteState.PRONE
	elif bot.state == PlayerMovement.State.MANTLE:
		state = RemoteState.MANTLE
	elif bot.state == PlayerMovement.State.LADDER:
		state = RemoteState.LADDER
	elif bot.state == PlayerMovement.State.AIR:
		state = RemoteState.DIVE if bot.is_diving else RemoteState.JUMP
	elif bot.state == PlayerMovement.State.IDLE:
		state = RemoteState.IDLE
	var speed: float = bot.speed if bot.health > 0.0 else 0.0
	var vel_local: Vector3 = bot.global_transform.basis.inverse() * Vector3(bot.velocity.x, 0.0, bot.velocity.z)
	var bot_yaw: float = bot.global_rotation.y
	var bot_turn_rate := 0.0
	if _has_prev_bot_yaw:
		bot_turn_rate = wrapf(bot_yaw - _prev_bot_yaw, -PI, PI) / maxf(_phase_dt(), 0.001)
	_prev_bot_yaw = bot_yaw
	_has_prev_bot_yaw = true
	drive_remote(speed, state, false, Vector2(vel_local.x, -vel_local.z), 0.0, 0.0, 0, bot_turn_rate)

func _set_guarded(param: String, value: Variant) -> void:
	# Last-set cache (perf-cpu-dec23): same 0.001 epsilon contract,
	# no anim_tree.get() string-path traversal per call. First set
	# per param always writes (cache miss), so tree defaults and
	# packed-bot rebinds still get driven to the computed value.
	if _guarded_cache.has(param):
		var current: Variant = _guarded_cache[param]
		if current is Vector2 and value is Vector2:
			if (current as Vector2).distance_squared_to(value) <= 0.000001:
				return
		elif (current is float or current is int) \
				and (value is float or value is int):
			if absf(float(current) - float(value)) <= 0.001:
				return
		elif current == value:
			return
	_guarded_cache[param] = value
	perf_guarded_sets += 1
	anim_tree.set(param, value)

# --- One-shot triggers (OneShot request = FIRE; BoomerShooter pattern) ---
func play_fire() -> void:
	_fire_pose_t = 0.12 # trigger-pull finger pose (see FINGER_POSES)
	if _has_fire:
		anim_tree.set(P_FIRE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	# Additive recoil kick on the body (Spine1 pitch-back) — the FireShot
	# clip animates the arms; this is the torso accent, and it is what a
	# remote player's body shows when they fire (the viewmodel is local).
	if additive_driver != null:
		additive_driver.kick()

func play_reload(is_rifle: bool = false, duration_secs: float = 0.0) -> void:
	# Table RELOAD row cancels melee/grenade presentation.
	_cancel_action_shots()
	# Hold timer: left-hand IK releases for the reload and the
	# OneShot fades out when combat's reload ends (clip is 2.0 s).
	_reload_hold_t = duration_secs if duration_secs > 0.0 else 2.0
	# Rifle (AK/MP5) reloads play the weapon-library clip; the pistol
	# (Glock) plays the UAL rig's "Pistol_Reload". Falls back to whichever
	# reload exists if the other is missing.
	if is_rifle and _has_reload_rifle:
		anim_tree.set(P_RELOAD_RIFLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_reload:
		anim_tree.set(P_RELOAD_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_reload_rifle:
		anim_tree.set(P_RELOAD_RIFLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## Reload interrupt (swap / tac-sprint cancel / death, combat §3):
## fade both reload OneShots out NOW and release the hold, so the
## body does not keep reloading under the draw/sprint and the left
## hand IK comes back. Combat's _cancel_reload calls this; the draw
## path calls it too (remote swaps never pass through combat).
func cancel_reload() -> void:
	_reload_hold_t = 0.0
	if anim_tree == null:
		return
	if _has_reload:
		anim_tree.set(P_RELOAD_REQ, BlendEngine.exit_request())
	if _has_reload_rifle:
		anim_tree.set(P_RELOAD_RIFLE_REQ, BlendEngine.exit_request())

func is_reloading_anim() -> bool:
	return _reload_hold_t > 0.0


## Fade the knife/grenade action OneShots out now (table:
## swap/reload/death CANCEL melee+grenade presentation; their
## shots sit OUTSIDE Swap/Reload in the chain, so without this
## a knife/grenade clip masked the draw/reload arms until its
## hold expired). Melee/grenade themselves only MASK reload —
## play_knife/play_grenade deliberately do not call this.
func _cancel_action_shots() -> void:
	_knife_hold_t = 0.0
	_grenade_hold_t = 0.0
	if anim_tree == null:
		return
	if _has_knife:
		anim_tree.set(P_KNIFE_REQ, BlendEngine.exit_request())
	if _has_grenade:
		anim_tree.set(P_GRENADE_REQ, BlendEngine.exit_request())

## Weapon swap, third person (BUILD 13 Stream V): fires the Swap
## OneShot when the rig has one (Cinevva weapon library), and starts
## the procedural over-the-shoulder draw when it does not (UAL — the
## library has no draw/equip clip, so the DrawDriver reaches the arm
## back instead). Called by PlayerCombat on EVERY swap (not just YY —
## a normal swap draws the weapon too) and by the remote path via
## play_draw(). The two never stack: _start_draw resets the timer,
## and the driver is only armed when there is no clip to fight.
func play_swap() -> void:
	# SwapShot is built (Step 2) but the procedural draw remains the
	# firing path: the retargeted swap clip breaks the tuned
	# prop-hide/hand-return behaviour (test_remote_swap, measured).
	_start_draw(DRAW_DEFAULT_SECS)


## Weapon draw for the remote path (PlayerSync applies a networked
## swap): same as play_swap but with the sender's draw duration, so
## the remote puppet's draw lasts as long as the swapper's. Fires the
## Swap OneShot when the rig has one; otherwise the procedural reach.
func play_draw(duration_secs: float = DRAW_DEFAULT_SECS) -> void:
	_start_draw(duration_secs)


func is_drawing() -> bool:
	return _drawing


## Draw progress 0..1 (0 when no draw is running). Tests and probes
## read this to sample the reach at the grab.
func draw_progress() -> float:
	if not _drawing:
		return 0.0
	return clampf(_draw_t / _draw_duration, 0.0, 1.0)


func _start_draw(duration_secs: float) -> void:
	# A swap interrupts a reload (§3): the draw owns the arms now.
	# Table SWAP row also cancels melee/grenade presentation.
	cancel_reload()
	_cancel_action_shots()
	_drawing = true
	_draw_t = 0.0
	_draw_duration = maxf(duration_secs, 0.05)
	# Procedural reach owns the draw on every rig (Step 2 measured:
	# the retargeted swap clip breaks prop-hide/hand-return).
	_draw_procedural = true
	if draw_driver != null:
		draw_driver.set_draw(0.0)


## Advance the draw by `delta` (called from _apply_locomotion, the
## shared drive core, so both the local drive() and the remote
## drive_remote() advance it on the locomotion clock). The hand prop
## hides while the hand is behind the shoulder and returns as the hand
## clears it; the slung prop is untouched (it is the other weapon,
## still on the back).
## Applies the draw driver AFTER the AnimationTree's write for this
## frame (see setup() for why the engine's own invocation cannot be
## relied on). Only runs while a draw is active; the tree rewrites
## the poses every frame, so the delta lands exactly once per frame.
var _last_pump_physics_frame := -1

## Pump the Layer C SkeletonModifiers by hand. Auto-invocation is
## unreliable in this setup (measured for DrawDriver; Step 4 measured
## the pitch aim-offset at 0.013 m head displacement without a pump
## vs the designed spine bend). Must run exactly once per
## AnimationTree pose write — pumping again on the same pose would
## stack the delta (measured 0.96 m head travel, double bend).
## Per-state TPS carry direction (skeleton space, UAL faces +Z) +
## correction strength. ADS clip already aims, so weak; locomotion
## clips swing the hand, so strong; slide/prone/death authored, off.
func _update_grip_carry_target(speed: float, crouched: bool, ads: bool, move_dir: Vector2, prone: bool, aim_pitch: float, tac: bool) -> void:
	if prone and speed < 0.1 and not _dead_latch and not _diving \
			and _slide_phase == SlidePhase.NONE and not _drawing:
		# Prone idle aim: gun level forward, support hand on
		# the foregrip (IK policy above). Crawl keeps strength
		# 0 — hands belong to the ground there.
		_grip_desired_dir = Vector3(0.0, sin(aim_pitch), cos(aim_pitch)).normalized()
		_grip_strength = 0.8
		return
	if _dead_latch or prone or _slide_phase != SlidePhase.NONE or _diving or _mantling or _ladder or _drawing:
		_grip_strength = 0.0
		return
	if _reload_hold_t > 0.0:
		_grip_desired_dir = Vector3(0.30, 0.38, 1.0).normalized() # muzzle up-left, controlled
		_grip_strength = 1.0
	elif _sprint_stop_t > 0.0:
		_grip_desired_dir = Vector3(0.0, -0.05, 1.0).normalized() # braking: gun level, both hands
		_grip_strength = 0.9
	elif ads:
		_grip_desired_dir = Vector3(0.0, sin(aim_pitch), cos(aim_pitch)).normalized()
		_grip_strength = 0.9 # Kevin aim wrist differs from pistol-aim prop tuning
	elif tac:
		_grip_desired_dir = Vector3(0.15, 0.55, 1.0).normalized() # raised tac carry
		_grip_strength = 0.85
	elif crouched:
		# Angled across the body like idle (grip audit
		# 2026-12-24): level-forward put the foregrip beyond
		# the left arm in crouch idle/strafe (reach 1.24-1.47,
		# palmL 0.14-0.30). Crouch ADS keeps the aim dir above.
		_grip_desired_dir = Vector3(0.40, -0.25, 1.0).normalized()
		_grip_strength = 0.9
	elif absf(move_dir.x) > 0.5 and speed > 0.5:
		# Strafe/diag: same across-body angle — level-forward
		# left the support hand 0.25 m short (reach 1.42).
		_grip_desired_dir = Vector3(0.45, -0.20, 1.0).normalized()
		_grip_strength = 0.92
	elif speed > 5.0:
		_grip_desired_dir = Vector3(0.10, -0.35, 1.0).normalized() # sprint diagonal down
		_grip_strength = 0.85
	elif speed > 0.5:
		_grip_desired_dir = Vector3(0.05, -0.18, 1.0).normalized()
		_grip_strength = 0.85
	else:
		# Idle low ready, angled across the body toward the left
		# shoulder: straight-forward put the handguard beyond the
		# left arm's reach (measured 0.18 m short, hand floating).
		_grip_desired_dir = Vector3(0.65, -0.30, 1.0).normalized()
		_grip_strength = 1.0
	# Pistol ADS: rifle-aim clips hold the hands at chest height;
	# a pistol aims with both arms extended. Blend a skeleton-
	# anchored right-hand push (see _update_weapon_grip_offset).
	var pistol := TPS_HOLD.is_pistol(TPS_HOLD.profile_id_for(_tps_weapon_id))
	var push_target := 1.0 if (pistol and ads and _reload_hold_t <= 0.0) else 0.0
	_pistol_push = move_toward(_pistol_push, push_target, _finger_dt * 4.0)
	# Support hand slides back along the handguard (still on
	# the gun) instead of floating short of the fore contact
	# beyond the left arm's comfortable reach: idle low-ready,
	# strafe/diag and crouch (grip audit 2026-12-24 reach
	# failures). Standing ADS keeps the full fore contact.
	var fore_target := 1.0
	if not pistol and _reload_hold_t <= 0.0:
		if crouched or (absf(move_dir.x) > 0.5 and speed > 0.5):
			fore_target = 0.70
		elif speed < 0.5 and not ads:
			fore_target = 0.74
	_fore_scale = move_toward(_fore_scale, fore_target, _finger_dt * 3.0)

## Arc-rotate WeaponGripOffset so the muzzle (+Z in grip space)
## points along the desired carry direction. Pivot is the grip
## origin, so palm contact never moves; roll about the barrel is
## preserved (minimal arc). Left-hand IK target follows the same
## correction so the foregrip hand stays on the handguard.
var _grip_bone_skel: Skeleton3D = null
var _grip_hand_idx := -1
var _grip_spine_idx := -1
var _grip_pelvis_idx := -1
var _grip_prop_bone_cached := ""

func _update_weapon_grip_offset() -> void:
	if _weapon_grip_offset == null or skeleton == null:
		return
	# find_bone is a name scan over the whole skeleton; this runs on
	# every pose pump of every bot. Resolve once per skeleton/prop.
	if _grip_bone_skel != skeleton or _grip_prop_bone_cached != _prof_prop_bone:
		_grip_bone_skel = skeleton
		_grip_prop_bone_cached = _prof_prop_bone
		_grip_hand_idx = skeleton.find_bone(_prof_prop_bone)
		_grip_spine_idx = skeleton.find_bone("spine_03")
		if _grip_spine_idx < 0:
			_grip_spine_idx = skeleton.find_bone("Spine2")
		_grip_pelvis_idx = skeleton.find_bone("pelvis")
	var hand_idx := _grip_hand_idx
	if hand_idx < 0:
		return
	var bone_basis := skeleton.get_bone_global_pose(hand_idx).basis.orthonormalized()
	var current_dir := (bone_basis * Vector3(0, 0, 1)).normalized()
	var target_q := Quaternion.IDENTITY
	if _grip_strength > 0.001 and current_dir.dot(_grip_desired_dir) < 0.9999:
		var arc := Quaternion(current_dir, _grip_desired_dir)
		var q_attach := (bone_basis.inverse() * Basis(arc) * bone_basis).get_rotation_quaternion()
		target_q = Quaternion.IDENTITY.slerp(q_attach, _grip_strength)
	_grip_corr_q = _grip_corr_q.slerp(target_q, 0.6).normalized()
	_weapon_grip_offset.transform = Transform3D(Basis(_grip_corr_q), Vector3.ZERO)
	if hand_ik_driver != null:
		var fore := _fore_marker_pos
		fore.z *= _fore_scale
		hand_ik_driver.set_targets(GRIP_MARKER_POS, _grip_corr_q * fore)
		# Skeleton-space overrides: pistol ADS extension (right
		# hand pushed to full aim reach in front of the chest) and
		# swap left-hand ready (chest height, not stuck out in air
		# where the aim clip leaves it once IK releases).
		var spine_idx := _grip_spine_idx
		var chest := Vector3(0, 1.35, 0)
		if spine_idx >= 0:
			chest = skeleton.get_bone_global_pose(spine_idx).origin
		var right_on := _pistol_push > 0.01
		var right_pos := chest + _grip_desired_dir * (0.30 + 0.28 * _pistol_push) \
			+ Vector3(0, 0.10 * _pistol_push, 0)
		var left_on := _drawing
		var left_pos := chest + Vector3(0.16, -0.12, 0.30)
		if _inspecting and not _drawing and _slide_skid_w <= 0.001:
			# Inspect: palm open just under/left of the
			# handguard, controlled by IK — not floating on
			# the clip 0.17 m away (grip audit defect 7).
			var fore_world: Vector3 = skeleton.get_bone_global_pose(hand_idx) * (_grip_corr_q * fore)
			left_on = true
			left_pos = fore_world + Vector3(0.03, -0.06, 0.01)
		# Slide skid: support hand target on the ground beside/
		# behind the left hip (skeleton space: +X left, +Z fwd,
		# ground y=0; matches the baked clip wrist at core).
		if _slide_skid_w > 0.001:
			var pelvis_idx := _grip_pelvis_idx
			var pelvis := Vector3(0, 0.24, 0)
			if pelvis_idx >= 0:
				pelvis = skeleton.get_bone_global_pose(pelvis_idx).origin
			left_on = true
			# Blend ground<->foregrip by the skid weight instead
			# of a boolean switch (grip audit defect 4): entry
			# glides fore->ground, slide->prone/exit glides
			# ground->fore over the skid fade, no target jump.
			var fore_world2: Vector3 = skeleton.get_bone_global_pose(hand_idx) * (_grip_corr_q * fore)
			var ground_pos := Vector3(pelvis.x + 0.32, 0.13, pelvis.z - 0.14)
			left_pos = fore_world2.lerp(ground_pos, clampf(_slide_skid_w, 0.0, 1.0))
		hand_ik_driver.set_override(left_on, left_pos, right_on, right_pos)

## Finger curl overlay: BS/Kevin retargets leave fingers open/splayed
## (Patrick 2026-12-13, watched frames: left fingers straight up off
## the handguard). The old overlay copied AimFixed finger rotations,
## but measured those ARE the open rest pose — it changed nothing.
## Authored curl instead: rotate each finger joint about its local
## +X (bone Y runs along the finger, local Z faces the palm, so +X
## curls toward the palm on both hands — measured on the UAL rest
## pose). Per-action poses below replace the one fixed curl.
## Per-action finger poses (rad per joint 01/02/03, curl about
## finger-local +X toward the palm — measured on the UAL rest pose,
## tools/tps_hold_audit.gd). One fixed curl read as a mannequin
## claw in every state; each action now has its own hand shape:
## idle low-ready relaxed, aim firm with trigger finger staged,
## fire trigger pulled + squeeze, reload right firm/index off
## trigger + left magazine grip, swap right hand open reaching for
## the draw, inspect left open. Angles blend (fire snaps, the rest
## ease) so no pose pops. Pistol left hand wraps the grip panel
## (tighter, thumb over) instead of a handguard tube.
const FINGER_POSES := {
	"idle": {
		"r": {"index": [0.35, 0.45, 0.30], "mid": [0.75, 0.85, 0.55], "thumb": [0.45, 0.50, 0.35]},
		"l": {"index": [0.80, 0.90, 0.60], "mid": [0.80, 0.90, 0.60], "thumb": [0.50, 0.55, 0.40]},
	},
	"aim": {
		"r": {"index": [0.55, 0.70, 0.45], "mid": [0.95, 1.05, 0.75], "thumb": [0.55, 0.60, 0.40]},
		"l": {"index": [0.95, 1.05, 0.70], "mid": [0.95, 1.05, 0.70], "thumb": [0.55, 0.60, 0.40]},
	},
	"fire": {
		"r": {"index": [1.00, 1.15, 0.80], "mid": [1.05, 1.15, 0.85], "thumb": [0.60, 0.65, 0.45]},
		"l": {"index": [1.00, 1.10, 0.75], "mid": [1.00, 1.10, 0.75], "thumb": [0.60, 0.65, 0.45]},
	},
	"reload": {
		"r": {"index": [0.15, 0.20, 0.15], "mid": [0.95, 1.05, 0.75], "thumb": [0.55, 0.60, 0.40]},
		"l": {"index": [0.55, 0.70, 0.50], "mid": [0.55, 0.70, 0.50], "thumb": [0.35, 0.45, 0.30]},
	},
	"swap": {
		"r": {"index": [0.25, 0.30, 0.20], "mid": [0.25, 0.30, 0.20], "thumb": [0.20, 0.25, 0.20]},
		"l": {"index": [0.35, 0.40, 0.30], "mid": [0.35, 0.40, 0.30], "thumb": [0.30, 0.35, 0.25]},
	},
	"inspect": {
		"r": {"index": [0.35, 0.45, 0.30], "mid": [0.75, 0.85, 0.55], "thumb": [0.45, 0.50, 0.35]},
		"l": {"index": [0.20, 0.25, 0.20], "mid": [0.20, 0.25, 0.20], "thumb": [0.15, 0.20, 0.15]},
	},
}

func finger_pose_name() -> String:
	return _finger_pose_name

## Current curl angle (rad) for e.g. ("index", "r", 1). Tests.
func finger_angle(finger: String, side: String, joint: int) -> float:
	if skeleton == null:
		return -1.0
	var idx := skeleton.find_bone("%s_%02d_%s" % [finger, joint, side])
	return float(_finger_angles.get(idx, -1.0))

func _finger_target_pose() -> String:
	if _drawing:
		return "swap"
	if _reload_hold_t > 0.0:
		return "reload"
	if _fire_pose_t > 0.0:
		return "fire"
	if _inspecting:
		return "inspect"
	if _ads:
		return "aim"
	return "idle"

func _apply_finger_curl() -> void:
	if skeleton == null or _dead_latch:
		return
	if not _finger_curl_ready:
		_finger_curl_ready = true
		for bone_name in UAL_SLIDE_FINGER_BONES + UAL_JUMP_FINGER_BONES_L:
			var idx := skeleton.find_bone(bone_name)
			if idx < 0:
				continue
			_finger_rest[idx] = skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
			_finger_angles[idx] = 0.0
			# Cache side/group/joint once: the pump used to re-derive
			# them from the bone name (string ops) every frame.
			var group := "mid"
			if bone_name.begins_with("thumb"):
				group = "thumb"
			elif bone_name.begins_with("index"):
				group = "index"
			_finger_meta[idx] = ["l" if bone_name.ends_with("_l") else "r",
				group, int(bone_name.get_slice("_", 1)) - 1]
	_finger_pose_name = _finger_target_pose()
	var pose: Dictionary = FINGER_POSES[_finger_pose_name]
	var pistol := TPS_HOLD.is_pistol(TPS_HOLD.profile_id_for(_tps_weapon_id))
	# Fire snaps in ~40 ms; other pose changes ease over ~100 ms.
	var rate := 25.0 if _finger_pose_name == "fire" else 10.0
	var blend := 1.0 - exp(-rate * maxf(_finger_dt, 0.001))
	for idx in _finger_rest:
		var meta: Array = _finger_meta[idx] # [side, group, joint-1]
		var side: String = meta[0]
		var target: float = pose[side][meta[1]][meta[2]]
		if pistol and side == "l" and _finger_pose_name in ["idle", "aim", "fire"]:
			target *= 1.15 # wrap the slim grip panel, not a tube
		var angle: float = lerpf(float(_finger_angles[idx]), target, blend)
		_finger_angles[idx] = angle
		skeleton.set_bone_pose_rotation(idx,
			(_finger_rest[idx] as Quaternion) * Quaternion(Vector3.RIGHT, angle))

func pump_modifiers() -> void:
	# Far bots: additive sway/foot-plant/finger curl are invisible
	# at range and pure CPU at 20 bots. Grip offset + hand IK
	# (quality-gated) stay so the gun never floats.
	if perf_lod_tier < 2 and additive_driver != null:
		additive_driver._process_modification()
	if perf_lod_tier == 0 and foot_ik_driver != null:
		foot_ik_driver._process_modification()
	_update_weapon_grip_offset()
	if perf_lod_tier == 0:
		_apply_finger_curl()
	if hand_ik_driver != null:
		hand_ik_driver._process_modification()
	if _drawing and draw_driver != null:
		draw_driver._process_modification()

func _process(_delta: float) -> void:
	# Death fall tilt eases in over the clip, holds till respawn.
	if _dead_latch and _rig != null and _rig_base_captured:
		_death_tilt_cur = _death_tilt_cur.lerp(_death_tilt,
			1.0 - exp(-6.0 * _delta))
		(_rig as Node3D).rotation_degrees = _rig_base_rot + _death_tilt_cur
	if anim_tree == null:
		return
	match anim_tree.callback_mode_process:
		1: # Idle: tree wrote this frame's pose before priority 100.
			pump_modifiers()
		0: # Physics: pump once per physics tick, after the write.
			var frame := Engine.get_physics_frames()
			if frame != _last_pump_physics_frame:
				_last_pump_physics_frame = frame
				pump_modifiers()
		_: # Manual (LOD tiers): WorldModel pumps after advance().
			pass


func _update_draw(delta: float) -> void:
	if not _drawing:
		return
	_draw_t += delta
	var p := clampf(_draw_t / _draw_duration, 0.0, 1.0)
	if _draw_procedural and draw_driver != null:
		draw_driver.set_draw(p)
	if _draw_procedural and _rifle_prop != null:
		_rifle_prop.visible = not (DRAW_HIDE_START <= p and p <= DRAW_HIDE_END)
	if p >= 1.0:
		_drawing = false
		if draw_driver != null:
			draw_driver.set_draw(0.0)
		if _rifle_prop != null:
			_rifle_prop.visible = true


func _cancel_draw() -> void:
	if not _drawing:
		return
	_drawing = false
	_draw_t = 0.0
	if draw_driver != null:
		draw_driver.set_draw(0.0)
	if _rifle_prop != null:
		_rifle_prop.visible = true

func play_knife() -> void:
	if _has_knife:
		anim_tree.set(P_KNIFE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_knife_hold_t = BlendEngine.KNIFE_HOLD_SECS

func play_grenade() -> void:
	if _has_grenade:
		anim_tree.set(P_GRENADE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_grenade_hold_t = BlendEngine.GRENADE_HOLD_SECS

## Direction-aware ladder playback (Step 4): dir +1 climbs with
## ladder_up, -1 descends with ladder_down; the other OneShot fades
## out so reversing on the ladder cross-fades instead of stacking.
func play_ladder(dir: int = 1) -> void:
	_ladder_dir = -1 if dir < 0 else 1
	if _ladder_dir < 0 and _has_ladder_down:
		anim_tree.set(P_LADDER_DOWN_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		if _has_ladder:
			anim_tree.set(P_LADDER_REQ, BlendEngine.exit_request())
	elif _has_ladder:
		anim_tree.set(P_LADDER_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		if _has_ladder_down:
			anim_tree.set(P_LADDER_DOWN_REQ, BlendEngine.exit_request())

func ladder_direction() -> int:
	return _ladder_dir

func has_ladder_down_clip() -> bool:
	return _has_ladder_down

func play_death(from_pos: Vector3 = Vector3.ZERO, headshot: bool = false) -> void:
	# Variant from attacker position vs facing; headshot snaps back.
	death_variant = "headshot" if headshot else "front"
	_death_tilt = Vector3(-14.0, 0.0, 0.0) if headshot else Vector3(-8.0, 0.0, 0.0)
	if from_pos != Vector3.ZERO and not headshot:
		var to_atk := from_pos - global_position
		to_atk.y = 0.0
		if to_atk.length() > 0.01:
			to_atk = to_atk.normalized()
			var fwd := -global_transform.basis.z
			fwd.y = 0.0
			var right := global_transform.basis.x
			right.y = 0.0
			var f := to_atk.dot(fwd.normalized())
			var r := to_atk.dot(right.normalized())
			if absf(r) > absf(f):
				death_variant = "right" if r > 0.0 else "left"
				_death_tilt = Vector3(0.0, 0.0, 12.0 if r > 0.0 else -12.0)
			elif f < 0.0:
				death_variant = "back"
				_death_tilt = Vector3(10.0, 0.0, 0.0)
	if _rig != null and not _rig_base_captured:
		_rig_base_rot = (_rig as Node3D).rotation_degrees
		_rig_base_captured = true
	# No reload OneShot may survive into the next life: it lives in
	# the Alive subtree and would resume on respawn.
	cancel_reload()
	_cancel_action_shots()
	_cancel_draw()
	_cancel_transients()
	_was_sprinting = false
	_jump_phase = JumpPhase.GROUNDED
	_dead_latch = true
	_travel("Dead")

func play_respawn() -> void:
	_turn_residual = 0.0
	_turn_stepping = false
	_turn_correction = 0.0
	_dead_latch = false
	death_variant = ""
	_death_tilt = Vector3.ZERO
	_death_tilt_cur = Vector3.ZERO
	if _rig != null and _rig_base_captured:
		(_rig as Node3D).rotation_degrees = _rig_base_rot
	# A respawn must not inherit a half-finished slide: a remote who
	# died mid-slide would otherwise push up out of a slide they are
	# no longer in when the next live state arrives.
	_reset_slide_phase()
	# Same for prone: a remote who died prone must not keep the prone
	# latch, or the next prone entry would never fire its OneShot.
	_prone = false
	_prone_shot_fired = false
	_prone_blend = 0.0 # Alive is inactive under Respawn; start clean
	_prev_drive_pose = -1
	_cancel_transients()
	_was_sprinting = false
	_jump_phase = JumpPhase.GROUNDED
	# Clip-played stand-up (BUILD 11, Stream J): travel to Respawn,
	# which plays LayToIdle (lying -> standing) and auto-advances to
	# Alive when the clip ends — never a lying <-> standing crossfade
	# (the old direct travel melted the body mid-morph). Falls back
	# to Alive on rigs without the get-up clip.
	_travel("Respawn" if _has_respawn else "Alive")

func play_mantle(tall: bool, warped: bool = false, duration_secs: float = 0.0) -> void:
	_cancel_transients()
	# MantleShot sits below SlideExitShot in the chain: a mantle
	# started during the slide exit would be masked for 0.5 s.
	# Fade the exit out first so the climb reads at once.
	if _slide_phase == SlidePhase.EXIT:
		_cancel_slide_exit()
	# Time-scale the 0.667 s clip onto the scripted climb duration
	# (0.5 low / 0.65 med / 0.9 container; remote default med) so
	# the climb pose lasts exactly as long as the body interpolates.
	var dur := duration_secs if duration_secs > 0.05 \
		else GameConfig.MANTLE_CLIMB_SECS_TALL
	var scale := clampf(_mantle_clip_len / dur, 0.5, 2.0)
	if warped and _has_fresh_mantle:
		_last_mantle_clip = "fresh"
		anim_tree.set(P_FRESH_MANTLE_TIMESCALE, scale)
		anim_tree.set(P_FRESH_MANTLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_mantle:
		_last_mantle_clip = "climbup"
		anim_tree.set(P_MANTLE_TIMESCALE, scale)
		anim_tree.set(P_MANTLE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_jump(horizontal_speed: float = 0.0, lateral_speed: float = 0.0, forward_speed: float = 0.0) -> void:
	# A jump fired during the slide exit (bunny hop out of a cancel)
	# must not be masked by the exit clip — JumpShot sits below
	# SlideExitShot in the chain. Fade the exit out first.
	if _slide_phase == SlidePhase.EXIT:
		_cancel_slide_exit()
	_cancel_transients()
	_jump_phase = JumpPhase.START
	# Fresh approved clips replace the old UAL jump chain:
	# in-place below run speed, running jump at/above it.
	# Full clip (crouch->takeoff->peak->landing) matches
	# airtime; landing fades it into the land recovery.
	# Sideways-dominant airborne = bunny hop clip (Patrick-approved).
	if _has_fresh_bunny and horizontal_speed >= FRESH_JUMP_RUN_SPEED \
			and lateral_speed > forward_speed:
		_last_fresh_jump = "bunny"
		anim_tree.set(P_FRESH_BUNNY_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		return
	if horizontal_speed >= FRESH_JUMP_RUN_SPEED and _has_fresh_jump_running:
		_last_fresh_jump = "running"
		anim_tree.set(P_FRESH_JUMP_RUNNING_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		return
	if _has_fresh_jump_inplace:
		_last_fresh_jump = "inplace"
		anim_tree.set(P_FRESH_JUMP_INPLACE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		return
	if _has_jump:
		anim_tree.set(P_JUMP_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	# Takeoff clip above the airborne hold; it fades out on its
	# timer to reveal the held tuck (JumpPhase START -> AIR).
	if _has_jump_start:
		anim_tree.set(P_JUMP_START_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_jump_start_t = float(BlendEngine.WZ_JUMP_START["duration"])

## Landing recovery (rig overhaul): JumpLand dip-and-rise instead
## of an instant idle; movement blends out after the dip reads
## (see _update_transients). Falls back to the old jump fadeout
## when the land clip is missing.
## Landing recovery selected by impact severity (WZ): light dip
## 0.34 s, heavy absorption 0.58 s. Sprinting out blends back to
## locomotion once the dip has read (see _update_transients).
func play_land(heavy: bool = false) -> void:
	_fadeout_jump()
	if _has_jump_start:
		anim_tree.set(P_JUMP_START_REQ, BlendEngine.exit_request())
	_jump_start_t = 0.0
	_jump_phase = JumpPhase.LAND
	_jump_land_heavy = heavy and _has_jump_land_heavy
	if _jump_land_heavy:
		anim_tree.set(P_JUMP_LAND_HEAVY_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_jump_land_t = float(BlendEngine.WZ_JUMP_LAND_HEAVY["duration"])
	elif _has_jump_land:
		anim_tree.set(P_JUMP_LAND_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_jump_land_t = float(BlendEngine.WZ_JUMP_LAND_LIGHT["duration"]) if _has_wz else 1.25 / JUMP_LAND_SCALE
	else:
		_jump_phase = JumpPhase.GROUNDED

## Dive recovery get-up (WZ): only when a dive ends standing;
## dive -> prone keeps the prone hold (no stand-up in between).
func play_dive_recover() -> void:
	if _has_dive_recover and anim_tree != null:
		anim_tree.set(P_DIVE_RECOVER_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_dive_recover_t = 0.78

func play_prone_entry() -> void:
	_cancel_transients()
	# Prone entry: the reversed LayToIdle (standing -> lying). The
	# ProneBlend ramps to 1 in parallel (see _apply_locomotion), so
	# when the 1.53 s entry ends the hold takes over seamlessly.
	if _has_prone:
		anim_tree.set(P_PRONE_ENTRY_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_prone_exit() -> void:
	# Prone exit: the authored LayToIdle forward (lying -> standing).
	# The ProneBlend ramps to 0 in parallel, so when the 1.53 s exit
	# ends the hip chain takes over seamlessly.
	if _has_prone:
		anim_tree.set(P_PRONE_EXIT_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_slide() -> void:
	if _has_slide:
		anim_tree.set(P_SLIDE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_slide_start() -> void:
	_cancel_transients()
	if _has_slide_start:
		anim_tree.set(P_SLIDE_START_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif _has_slide:
		# No start clip on this rig: the hold is the entry (old behaviour).
		anim_tree.set(P_SLIDE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_slide_exit() -> void:
	if _has_slide_exit:
		anim_tree.set(P_SLIDE_EXIT_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func play_dive() -> void:
	# Table DIVE row: MASKS reload (full-body shot is outermost;
	# reload hold keeps its schedule), cancels transients only.
	# Inspect is cancelled by combat's slide/dive poll, not here
	# (remote bodies have no inspect timer to cancel).
	_cancel_transients()
	# No dive clip on this rig: do NOT fake a dive with the slide
	# clip (BUILD 11 omni update — "nobody fakes a dive"). The pose
	# stays in locomotion until a real dive clip exists.
	if _has_dive:
		anim_tree.set(P_DIVE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## --- Slide phase machine (BUILD 11, Stream C) ---
## drive() and drive_remote() both call _update_slide_phases() once
## per tick with the current sliding state; the machine fires the
## right clip at the right moment and never leaves a stale slide pose
## underneath a later state:
##   NONE --slide entry--> START (drop-in, 0.83 s) --t--> HOLD
##   START/HOLD --slide end--> EXIT (push-up cancel, 0.50 s) --t--> NONE
## On EXIT entry the drop/hold shots are faded out from underneath, so
## when the exit clip ends and fades, nothing stale returns (the hold
## would otherwise come back while the player is running — its 2.0 s
## clip outlasts the 1.2 s slide). A re-slide during the exit cuts it
## short and starts a fresh drop (the 0.4 s slide cooldown is shorter
## than the 0.5 s exit, so this can happen).
func set_manual_advance_step(step: float) -> void:
	# The showcase advances the tree manually (1/20 s per captured
	# frame) instead of on physics ticks: the phase timer must use the
	# same step or the phases run 3x slow there. The game never sets
	# this — it uses the physics delta.
	_manual_step = step

func current_slide_phase() -> int:
	return _slide_phase

## Slung (stowed) weapon on the back (BUILD 13 Stream V). The same CC0
## Quaternius rifle as the hand prop, on a BoneAttachment3D on the
## chest spine bone, lying diagonally across the back (muzzle up over
## the left shoulder, butt down at the right hip). Built on demand and
## hidden by default: remote players show it (PlayerSync enables it —
## a remote always carries a second weapon), bots do not (they carry
## one weapon; a slung rifle on every bot would be a visual lie, and
## building a second prop per bot costs nodes for nothing). The local
## player's own rig is hidden in first person, so it is not built there.
func build_slung_prop() -> void:
	if skeleton == null or _slung_prop != null:
		return
	if not ResourceLoader.exists(RIFLE_PROP_PATH):
		push_warning("[TryHards] CharacterAnimation: rifle GLB missing — no slung prop")
		return
	var rifle_scene: PackedScene = ResourceLoader.load(RIFLE_PROP_PATH) as PackedScene
	if rifle_scene == null:
		push_warning("[TryHards] CharacterAnimation: rifle GLB failed to load — no slung prop")
		return
	var spine_bone := skeleton.find_bone("spine_02")
	if spine_bone < 0:
		spine_bone = skeleton.find_bone("mixamorig_Spine2")
	if spine_bone < 0:
		spine_bone = skeleton.find_bone(_prof_spine_bone)
	if spine_bone < 0:
		push_warning("[TryHards] CharacterAnimation: no spine bone — no slung prop")
		return
	var attach := BoneAttachment3D.new()
	attach.name = "SlungRifleProp"
	attach.bone_idx = spine_bone
	# Behind the torso, centred, slightly up: the rifle lies on the
	# back, not inside the chest, and its barrel clears the arms.
	attach.position = Vector3(0.0, 0.05, -0.19)
	skeleton.add_child(attach)
	var rifle: Node = rifle_scene.instantiate()
	rifle.name = "SlungRifle"
	attach.add_child(rifle)
	rifle.scale = Vector3.ONE * RIFLE_PROP_SCALE
	# Muzzle straight up over the head, butt down the centre of the
	# back: a vertical sling. A diagonal sling (roll 0.6) crossed the
	# hand prop — which lies diagonally up-right across the back at
	# idle — in an X that read as two rifles strapped on. Vertical,
	# the two form a narrow V, both stay visible, and the hand's
	# reach (upper back, right of centre) lands on the rifle's upper
	# receiver.
	rifle.rotation = Vector3(-2.05, 0.0, 0.0)
	attach.visible = _slung_visible
	_slung_prop = attach


## Show or hide the slung (stowed) weapon. Remote players show it;
## everyone else leaves it hidden (see build_slung_prop).
func set_slung_weapon_visible(visible: bool) -> void:
	_slung_visible = visible
	if _slung_prop != null:
		_slung_prop.visible = visible


func has_slung_prop() -> bool:
	return _slung_prop != null


func is_slung_weapon_visible() -> bool:
	return _slung_prop != null and _slung_prop.visible


func has_rifle_prop() -> bool:
	return _rifle_prop != null

func _phase_dt() -> float:
	if _manual_step >= 0.0:
		return _manual_step
	return maxf(get_physics_process_delta_time(), 1.0 / 60.0)

func _update_slide_phases(sliding_now: bool, speed: float = 0.0, dest_crouched: bool = false, move_dir: Vector2 = Vector2(0.0, 1.0), dest_prone: bool = false) -> void:
	if _sustain_fading and not sliding_now:
		var fade_step := _phase_dt() / 0.25
		_sustain_blend = move_toward(_sustain_blend, 0.0, fade_step)
		_slide_skid_w = move_toward(_slide_skid_w, 0.0, fade_step)
		if _has_fresh_sustain and anim_tree != null:
			anim_tree.set(P_SUSTAIN_BLEND, _sustain_blend)
		if _sustain_blend <= 0.0 and _slide_skid_w <= 0.0:
			_sustain_fading = false
	# Slide -> prone: no push-up exit clip (it rises toward stand
	# over a body that is staying down); fade the slide shots out
	# onto the prone hold the caller snapped in.
	if dest_prone and not sliding_now and _slide_phase != SlidePhase.NONE \
			and anim_tree != null:
		_fadeout_slide_start()
		_fadeout_slide()
		if _has_fresh_slide:
			anim_tree.set(P_FRESH_SLIDE_REQ, BlendEngine.exit_request())
		_cancel_slide_exit(true) # sustain var + tree param ramp to 0
		_slide_lean_w = 0.0
		# _slide_skid_w ramps out with the sustain fade (below)
		# so the skid hand eases onto the prone pose instead of
		# snapping off its ground target.
		return
	# SlideLocomotion direction: travel direction while sliding
	# (latched at entry, tracked through the slide so a curving
	# slide blends across the 8-dir ring).
	if sliding_now and move_dir.length() > 0.01:
		_slide_dir_vec = move_dir.normalized()
		if anim_tree != null:
			# Forward sample only (TPV audit 2026-12-24): the mesh
			# already yaws to slide travel (drive/drive_remote), and
			# the harvested directional samples sink the pelvis to
			# 0.046 m (fresh forward: 0.235 m, feet above pelvis),
			# then the forward sustain loop morphs it back up at
			# 0.4 s — a 19 cm sink-and-rise pop on every non-forward
			# slide. Fresh forward + mesh facing travel is the same
			# read the sustain/recover segments already assume.
			_set_guarded(P_SLIDE_POS, Vector2(0.0, 1.0))
	if anim_tree == null:
		return
	match _slide_phase:
		SlidePhase.NONE:
			if sliding_now:
				_reset_sustain() # a new slide never inherits a fading sustain
				if _has_fresh_slide:
					_cancel_transients()
					anim_tree.set(P_FRESH_SLIDE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
					_slide_phase = SlidePhase.HOLD
					_slide_elapsed = 0.0
					_slide_exit_t = -1.0
					_slide_skid_w = 0.0
				else:
					play_slide_start()
					_slide_phase = SlidePhase.START
				_slide_phase_time = 0.0
		SlidePhase.START:
			if not sliding_now:
				_begin_slide_exit(speed, dest_crouched)
			else:
				_slide_phase_time += _phase_dt()
				if _slide_phase_time >= _slide_start_len:
					_fadeout_slide_start()
					play_slide()
					_slide_phase = SlidePhase.HOLD
					_slide_phase_time = 0.0
		SlidePhase.HOLD:
			if not sliding_now:
				_begin_slide_exit(speed, dest_crouched)
			else:
				_slide_elapsed += _phase_dt()
				_slide_lean_w = slide_lean_weight(_slide_elapsed, speed)
				_slide_skid_w = slide_hand_skid_weight(_slide_elapsed)
				# Sustain stretch: past clip f12 the loop segment
				# holds the core pose until the slide ends.
				var sustain_target := 1.0 if _slide_elapsed >= SLIDE_SUSTAIN_AT else 0.0
				_sustain_blend = move_toward(_sustain_blend, sustain_target, _phase_dt() / 0.08)
				if _has_fresh_sustain:
					anim_tree.set(P_SUSTAIN_BLEND, _sustain_blend)
		SlidePhase.EXIT:
			_slide_phase_time += _phase_dt()
			_slide_exit_t += _phase_dt()
			# Slide->crouch: fade the recover out at the crouch-
			# height crossing (plan recover_secs) instead of letting
			# it rise to 0.70 m and fall back onto the crouch branch.
			if _slide_to_crouch and not _slide_recover_faded \
					and _slide_phase_time >= float(BlendEngine.crouch_height_plan("slide_to_crouch")["recover_secs"]):
				_slide_recover_faded = true
				if _has_fresh_recover:
					anim_tree.set(P_FRESH_RECOVER_REQ, BlendEngine.exit_request())
				elif _has_slide_exit:
					anim_tree.set(P_SLIDE_EXIT_REQ, BlendEngine.exit_request())
				if _crouch_owner == "slide_to_crouch":
					_crouch_owner = "" # blend home; it owns height now
			_slide_lean_w = slide_lean_weight(_slide_elapsed, speed, _slide_exit_t)
			_slide_skid_w = slide_hand_skid_weight(_slide_elapsed, _slide_exit_t)
			_sustain_blend = move_toward(_sustain_blend, 0.0, _phase_dt() / 0.08)
			if _has_fresh_sustain:
				anim_tree.set(P_SUSTAIN_BLEND, _sustain_blend)
			if sliding_now:
				_cancel_slide_exit()
				if _has_fresh_slide:
					anim_tree.set(P_FRESH_SLIDE_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
					_slide_phase = SlidePhase.HOLD
					_slide_elapsed = 0.0
					_slide_exit_t = -1.0
					_slide_skid_w = 0.0
				else:
					play_slide_start()
					_slide_phase = SlidePhase.START
				_slide_phase_time = 0.0
			elif _slide_phase_time >= _slide_exit_len + BlendEngine.FADE_OUT_TRANSIENT:
				_slide_phase = SlidePhase.NONE
				_slide_phase_time = 0.0
				_slide_lean_w = 0.0
				_slide_skid_w = 0.0
				_reset_sustain()
				_slide_to_crouch = false
				if _crouch_owner == "slide_to_crouch":
					_crouch_owner = ""

## Set a OneShot node's fade-out (destination-tuned crossfades set
## this per exit; the tree-build value is the stand default).
func _set_shot_fadeout(node_name: String, secs: float) -> void:
	if anim_tree == null:
		return
	var life: AnimationNodeStateMachine = anim_tree.tree_root as AnimationNodeStateMachine
	if life == null or not life.has_node("Alive"):
		return
	var alive: AnimationNodeBlendTree = life.get_node("Alive") as AnimationNodeBlendTree
	if alive != null and alive.has_node(node_name):
		(alive.get_node(node_name) as AnimationNodeOneShot).fadeout_time = secs

func _begin_slide_exit(speed: float = 0.0, dest_crouched: bool = false) -> void:
	_fadeout_slide_start()
	_fadeout_slide()
	_slide_exit_t = 0.0
	_slide_to_crouch = dest_crouched
	_slide_recover_faded = false
	if _has_fresh_slide:
		anim_tree.set(P_FRESH_SLIDE_REQ, BlendEngine.exit_request())
	# Ending a slide at speed cancels into sprint-ready; ending
	# slow plays the fresh recovery/exit segment (f14-18). The
	# crossfade is destination-tuned (BlendEngine height plans):
	# recover rises to 0.70 m — right for stand, an overshoot-and-
	# fall-back for crouch (0.47 m) — so slide->crouch fades it out
	# at the crouch-height crossing over the shorter crossfade, and
	# the crouch blend ramps fast underneath the shots (height
	# owner) so it is home before the fade reveals it.
	var plan: Dictionary = BlendEngine.crouch_height_plan(
		"slide_to_crouch" if dest_crouched else "slide_to_stand")
	if _has_slide_cancel and speed >= SLIDE_CANCEL_MIN_SPEED:
		anim_tree.set(P_SLIDE_CANCEL_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_last_slide_exit = "cancel"
		_slide_to_crouch = false
	elif _has_fresh_recover:
		_set_shot_fadeout("FreshRecoverShot", float(plan["fade_out"]))
		anim_tree.set(P_FRESH_RECOVER_REQ, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_last_slide_exit = "recover"
		if dest_crouched:
			_crouch_owner = "slide_to_crouch"
			_crouch_owner_t = 0.0
	else:
		_set_shot_fadeout("SlideExitShot", float(plan["fade_out"]))
		play_slide_exit()
		_last_slide_exit = "exit"
		if dest_crouched:
			_crouch_owner = "slide_to_crouch"
			_crouch_owner_t = 0.0
	_slide_phase = SlidePhase.EXIT
	_slide_phase_time = 0.0

## Reset the slide-sustain loop gate BOTH as var and tree param.
## Var-only resets froze the body in the sustain pose forever
## after slide->prone (grip audit 2026-12-24 defect 1: param
## stayed 1.00 through prone/idle/sprint, pelvis stuck at
## 0.23 m). Every path that ends a slide goes through here.
func _reset_sustain(fade: bool = false) -> void:
	if fade and _sustain_blend > 0.001:
		# Slide->prone: an instant 1->0 sustain reset snaps the
		# whole body (measured hand pop 0.63 m/frame); ramp it
		# (and the skid weight) out in _update_slide_phases.
		# The var/param still reach exactly 0 — no freeze.
		_sustain_fading = true
		return
	_sustain_fading = false
	_sustain_blend = 0.0
	if _has_fresh_sustain and anim_tree != null:
		anim_tree.set(P_SUSTAIN_BLEND, 0.0)

func _cancel_slide_exit(fade_sustain: bool = false) -> void:
	if _has_slide_exit:
		anim_tree.set(P_SLIDE_EXIT_REQ, BlendEngine.exit_request())
	if _has_slide_cancel:
		anim_tree.set(P_SLIDE_CANCEL_REQ, BlendEngine.exit_request())
	if _has_fresh_recover:
		anim_tree.set(P_FRESH_RECOVER_REQ, BlendEngine.exit_request())
	_slide_to_crouch = false
	if _crouch_owner == "slide_to_crouch":
		_crouch_owner = ""
	_slide_phase = SlidePhase.NONE
	_slide_phase_time = 0.0
	_reset_sustain(fade_sustain)

func _reset_slide_phase() -> void:
	_fadeout_slide_start()
	_fadeout_slide()
	_cancel_slide_exit()

# FADE_OUT blends a OneShot back over its fadeout_time — without this
# the 1.93 s jump clip would keep playing a second after a 0.7 s jump
# lands, and the 2.0 s slide clip would outlast a 1.2 s slide. ABORT was
# used here before BUILD 10, but it CUTS in one frame (diag4: slide hips
# 0.169 -> 1.022 m in a single frame); FADE_OUT is the only request that
# blends the exit. BlendEngine.exit_request() owns the choice.
func _fadeout_mantle() -> void:
	if _has_mantle:
		anim_tree.set(P_MANTLE_REQ, BlendEngine.exit_request())
	if _has_fresh_mantle:
		anim_tree.set(P_FRESH_MANTLE_REQ, BlendEngine.exit_request())

func _fadeout_jump() -> void:
	if _has_jump:
		anim_tree.set(P_JUMP_REQ, BlendEngine.exit_request())
	if _has_fresh_jump_inplace:
		anim_tree.set(P_FRESH_JUMP_INPLACE_REQ, BlendEngine.exit_request())
	if _has_fresh_jump_running:
		anim_tree.set(P_FRESH_JUMP_RUNNING_REQ, BlendEngine.exit_request())
	if _has_fresh_bunny:
		anim_tree.set(P_FRESH_BUNNY_REQ, BlendEngine.exit_request())

func _fadeout_slide() -> void:
	if _has_slide:
		anim_tree.set(P_SLIDE_REQ, BlendEngine.exit_request())

func _fadeout_slide_start() -> void:
	if _has_slide_start:
		anim_tree.set(P_SLIDE_START_REQ, BlendEngine.exit_request())

func _fadeout_ladder() -> void:
	_ladder_dir = 0
	if _has_ladder:
		anim_tree.set(P_LADDER_REQ, BlendEngine.exit_request())
	if _has_ladder_down:
		anim_tree.set(P_LADDER_DOWN_REQ, BlendEngine.exit_request())

func _fadeout_dive() -> void:
	if _has_dive:
		anim_tree.set(P_DIVE_REQ, BlendEngine.exit_request())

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

func current_prone_blend() -> float:
	return _tree_param_float(P_PRONE_BLEND)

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

## Rig-overhaul runtime reads (tests / timeline audit / showcase).
func current_crouch_pos() -> Vector2:
	return _crouch_pos_vec

func current_prone_pos() -> Vector2:
	return _prone_pos_vec

func sprint_transition() -> int:
	return _sprint_transition

func jump_phase() -> int:
	return _jump_phase

func last_sprint_stop_variant() -> String:
	return _last_sprint_stop

func sprint_enter_active() -> bool:
	return _sprint_enter_t > 0.0

func sprint_stop_active() -> bool:
	return _sprint_stop_t > 0.0

func jump_land_active() -> bool:
	return _jump_land_t > 0.0

func has_wz_pack() -> bool:
	return _has_wz and _has_pivot and _has_dive_recover and _has_jump_land_heavy

func last_pivot() -> String:
	return _last_pivot

func pivot_active() -> bool:
	return _pivot_t > 0.0

## BlendSpace wiring reads (tests / showcase).
func has_blendspace() -> bool:
	return _has_bs8 and _has_lean_add

func current_lean_pos() -> float:
	return _lean_pos

func current_sprint_pos() -> Vector2:
	return _sprint_pos_vec

func current_slide_dir() -> Vector2:
	return _slide_dir_vec

func has_wz_fullbody() -> bool:
	return _has_wz_fullbody and _has_slide_cancel

func last_slide_exit() -> String:
	return _last_slide_exit

func has_wz_authored() -> bool:
	return _has_wz_authored and _has_run_pivot

func last_run_pivot() -> String:
	return _last_run_pivot

func run_pivot_active() -> bool:
	return _run_pivot_t > 0.0

## Last direction_change (rad) the pivot trigger read — the single
## steering signal; consumers must not recompute their own.
func pivot_dir_change() -> float:
	return _pivot_dir_change

## Pivot envelope 0..1: >0 ONLY while a pivot-family clip is
## actually playing (90/180 pivot, run pivot, sprint-stop-180),
## sine over the clip, peak = latched strength. Busy states,
## cooldowns, sprint-stop and landing outrank the trigger, so a
## suppressed pivot yields exactly 0 — camera lean reading this
## can never cue a pivot the body did not play (and vice versa).
func pivot_signal() -> float:
	var sig := 0.0
	if _pivot_t > 0.0 and _pivot_dur > 0.0:
		sig = maxf(sig, _pivot_strength \
			* sin(PI * clampf(1.0 - _pivot_t / _pivot_dur, 0.0, 1.0)))
	if _run_pivot_t > 0.0:
		sig = maxf(sig, _run_pivot_strength \
			* sin(PI * clampf(1.0 - _run_pivot_t \
				/ WZ_AUTHORED_RUN_PIVOT_SECS, 0.0, 1.0)))
	if _sprint_stop_is_pivot and _sprint_stop_t > 0.0 \
			and _sprint_stop_dur > 0.0:
		sig = maxf(sig, sin(PI * clampf( \
			1.0 - _sprint_stop_t / _sprint_stop_dur, 0.0, 1.0)))
	return clampf(sig, 0.0, 1.0)

func dive_recover_active() -> bool:
	return _dive_recover_t > 0.0

func jump_land_heavy_active() -> bool:
	return _jump_land_t > 0.0 and _jump_land_heavy

func has_rig_overhaul() -> bool:
	return _has_cinevva and _has_authored and _crouch_2d and _prone_2d

func is_dead() -> bool:
	return current_tree_state() == "Dead"
