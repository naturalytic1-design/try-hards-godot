## CoD VM (Patrick 2026-12-12 20:50 "CoD variant it is"): main
## viewmodel. Tree: CanvasLayer(5) > SubViewportContainer(full
## rect, stretch, mouse ignore) > SubViewport(transparent, always,
## input local false) > ViewModelCamera(FOV52, near .01, layer2
## only) > ViewModelPivot (viewmodel_controller.gd spring sway /
## bob / stance / ADS / recoil) > weapon rigs (layer2, shadows off):
##  - All guns incl. AK slot: MODULAR part-rig (TryHardsFpvBsRig),
##    Mega low5k black class bases procedural-first (2026-12-21).
##    The AK74U external rig stays built as the empty-rig fallback
##    only; its authored grip is untouched. — DJMaesen
##    arms reusable across weapons, guns as part kits at measured
##    hardpoints, attachment slots (optic/muzzle/foregrip/laser),
##    BoneAttachment3D on R_wrist_027 + WeaponGripOffset, left arm
##    SkeletonIK3D L_arm_02->L_wrist_04 to LeftHandGripMarker.
##    Adding a weapon = part kit + pose targets + GunData, no code.
## Main camera cull mask excludes layer 2. No crosshair in ADS.
class_name CodVmVariant
extends Node3D

const _WPS = preload("res://scripts/weapon_pose_system.gd")

const VmSpec := preload("res://scripts/viewmodel_spec.gd")

const AK_PATH := "res://assets/viewmodel/ak74u-viewmodel.glb"
const RIG_OFFSET := Vector3(-0.095, -1.42, 0.0) # rig authored y~1.45
## Modular rig framing (Patrick 2026-12-13 01:26: hip idle gun
## faced inward/up, scope dominating; "gun should come down a
## little"): pivot lowered (0.09,-0.12,-0.10) -> (0.10,-0.18,-0.16)
## with inward yaw/pitch/roll so the barrel points forward toward
## the crosshair, gun lower-right, stock past bottom-right corner.
## Rig sits 0.12 m forward of pivot (grip z=-0.28). Bore line
## solved to ~1 px from crosshair (was 16 px at first tuning).
const MOD_RIG_OFFSET := Vector3(0.0, 0.0, -0.12)
## Warzone-style hip (Patrick 2026-12-13, external advice): lower,
## right-aligned, pushed forward for natural perspective (scope no
## longer dominates top-right); yaw eased in so bore line stays on
## crosshair. Pivot only — authored per-weapon grips untouched.
const MOD_HIP_POS := Vector3(0.16, -0.26, -0.31) # CODM lower-right pushed back 2026-12-22 (Patrick: stretched/centred)
const MOD_HIP_ROT := Vector3(6.5, 7.0, -8.0)
## Pistol hip aligned to the 65 px target (muzzle +65 px right,
## ~44 px below centre at 1280x720; was +97/+23, sight level
## with the crosshair). Lower + more yaw, gun not shrunk.
## FPV polish: pitch 10/yaw 12 measured tip +58px, bore line
## 1px from crosshair (was +68px tip, 30px bore miss).
const MOD_HIP_POS_PISTOL := Vector3(0.11, -0.25, -0.27)
const MOD_HIP_ROT_PISTOL := Vector3(10.0, 12.0, -4.0)
## ADS brought back toward camera (Patrick 2026-12-13 01:29: gun
## too forward, scope should almost fill screen): pivot z
## -0.16 -> 0.04, sight centred, original A2000 scope, glass alpha only.
## Per-weapon ADS distance (FPV polish 2026-12-15): one shared
## z=0.04 put the CAR-15 optic ~1/3 of screen height and the
## pistol slide filling bottom-centre. CAR back to z=-0.05
## (optic ~35% smaller, sight picture usable, HP_sight still
## on centre: z does not move the axis, y nudged -2mm for the
## measured -4px sight offset). Pistols z=-0.02, y -2mm for
## their measured -6px offset. Sight px re-measured in
## out/fpv-polish/after/measurements.txt.
const MOD_ADS_POS := Vector3(0.0, -0.177, -0.16) # pulled back 2026-12-22: rail slab smaller, sight y unchanged
const MOD_ADS_POS_PISTOL := Vector3(0.0, -0.1765, -0.10)
## AK lowered (Patrick 2026-12-13 02:22: AK ain't perfect, too
## upwards): pivot down 5 cm, pitch +2.5 (up) -> -2.0 (barrel
## forward/level), yaw eased. Pivot only; authored rig untouched.
const AK_HIP_POS := Vector3(0.16, -0.23, -0.22) # lower-right pushed back 2026-12-22, authored rig/grip untouched
const AK_HIP_ROT := Vector3(0.0, 9.0, -6.0)
const AK_ADS_POS := Vector3(0.03, -0.145, -0.20) # front post on centre axis, pulled back
## Per-weapon viewmodel profile (showcase spec, Patrick 2026-12-19):
## hip/ads pivot, recoil scale per gun. Sight anchor = HP_sight
## hardpoint on modular rig / authored sight on AK rig; ADS pivot
## places that anchor on the camera axis. Pivot only — authored
## per-weapon grips, fingers, reload clips untouched.
## Profiles/hardpoints/recoil live in VmSpec
## (corrected supplied spec, Patrick 2026-12-19).
func _recoil_scale() -> float:
	return VmSpec.recoil_scale_for(_weapon_id)

## Visual gun-kick scale for one shot: per-weapon scale, ADS
## steadiness, and the same pose mult combat applies to the
## camera/ray pattern (prone ADS) — visual, camera and ray all
## shrink together, none of them drives the others.
static func shot_visual_scale(weapon_scale: float, ads: bool,
		pose_mult: float) -> float:
	return weapon_scale * (0.55 if ads else 1.0) * pose_mult

var muzzle: Node3D
var eject_port: Marker3D
var tuned_resources: Dictionary = {}
## Per-kind camo selection from main._apply_loadout (kind -> camo
## id). MUST exist: assigning a missing property aborted
## _apply_loadout before set_weapon(), leaving the default AK74U
## fallback centred on screen instead of the loadout gun.
var camo_by_kind: Dictionary = {}
var _camo_applied_id := WeaponCamo.DEFAULT_ID

func camo_applied_id() -> String:
	return _camo_applied_id
## Settings HIP FOV slider (Patrick bug 2026-12-13: slider did
## nothing — this was declared but never read, camera hardcoded
## 90). Setter pushes it into the controller's hip world FOV; the
## controller lerps main camera hip->ADS every frame, so the
## change is live. ADS world FOV stays 55 (zoom ratio grows with
## hip FOV, CoD-style).
var hip_fov_override := -1.0:
	set(value):
		hip_fov_override = value
		if value > 0.0 and _pivot != null:
			_pivot.hip_world_fov = value

## Corner slice toggle (settings, Patrick 2026-12-19): forwards
## to the pivot; applied on setup too (settings load first).
## ADS FOV sync (Phase 3 settings): forwards to the pivot.
var ads_fov_sync := false:
	set(value):
		ads_fov_sync = value
		if _pivot != null:
			_pivot.ads_fov_sync = value

var corner_slice_enabled := true:
	set(value):
		corner_slice_enabled = value
		if _pivot != null:
			_pivot.corner_slice_enabled = value

var _combat: PlayerCombat
var _movement: PlayerMovement
var _camera: Camera3D
var _pivot: ViewmodelController
var _vm_cam: Camera3D # SubViewport camera (own world)
var _container: SubViewportContainer
var _player: AnimationPlayer
var _prev_yaw := 0.0
var _prev_pitch := 0.0
var _crosshair: Control
var _crosshair_retry := 0.0 # 1 Hz retry, not a tree scan per frame
var _ads := false
var _ak_rig: Node3D
var _mod_rig: TryHardsFpvBsRig
var _using_ak := true
var _weapon_id := "mega_ak"
var _bolt_action := false
var _bolt_cycle_secs := 0.9
var _pending_weapon: Resource = null # rig swaps hidden behind back
var _ak_left_ik: SkeletonIK3D # one-hand draw release (see below)
var _ak_skel: Skeleton3D
## Animation interruption state machine (Patrick guide):
## inspect/melee/reload/swap/draw interrupt each other cleanly.
## Verdicts follow scripts/oneshot_priority.gd (combat is the
## authority that decides whether a starter may run at all;
## these play_* methods are the presentation half and, called
## directly, force-interrupt — approved VM matrix test).
## Exactly one state at a time; starting any one-shot cancels
## the previous (clip back to idle, guard/melee offsets cleared,
## ADS dropped where the action owns the gun). Timers advance in
## advance_anim() (called from _process; probes/tests drive it
## manually) and expiry returns to IDLE — no stuck states even
## if an AnimationPlayer finished-signal is missed/interrupted.
enum AnimState { IDLE, INSPECT, RELOAD, RELOAD_FULL, DRAW, SWAP, MELEE, PUMP, BOLT_CYCLE }
var _anim_state: AnimState = AnimState.IDLE
var _anim_t := 0.0
var _anim_duration := 0.0
## Centre-guard pivot offsets for the authored AK clips (the
## GLB clips sweep the protected centre as authored; the pivot
## shifts right/down for the clip, envelope in the controller).
const AK_GUARD_INSPECT_POS := Vector3(0.085, -0.055, 0.0)
const AK_GUARD_INSPECT_ROT := Vector3(0.0, -8.0, 5.0)
const AK_GUARD_RELOAD_POS := Vector3(0.085, -0.055, 0.0)
const AK_GUARD_RELOAD_ROT := Vector3(0.0, -10.0, 5.0)

func setup(combat: PlayerCombat, movement: PlayerMovement, _feel: Resource, camera: Camera3D) -> void:
	# FOV ownership: the controller's hip/ADS+kick write must be
	# the LAST camera FOV write before render. PlayerMovement
	# also writes camera.fov in _physics_process (DEFAULT+kick);
	# physics runs before _process, and this priority keeps the
	# variant after other _process writers. Removing the
	# movement write is still owed (parent-owned file).
	process_priority = 100
	_combat = combat
	_movement = movement
	_camera = camera
	muzzle = Node3D.new()
	muzzle.position = Vector3(0.0, -0.05, -0.6)
	add_child(muzzle)
	eject_port = Marker3D.new()
	eject_port.position = Vector3(0.08, -0.02, -0.35)
	add_child(eject_port)
	if _camera:
		_camera.cull_mask = _camera.cull_mask & ~2
		_camera.fov = 90.0
	_build()
	if _combat:
		_combat.fired.connect(_on_fired)
		# Swap must change the held gun, not just play draw
		# (Patrick 2026-12-13: changing guns still held only AK).
		_combat.weapon_changed.connect(_on_weapon_changed)
	_play_draw()

func _build() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_container = SubViewportContainer.new()
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_container)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	# OWN WORLD (Patrick 2026-12-22: gun/hands black like a
	# shadow baked in; lit properly separate from world shadow).
	# Shared-world default meant the world Sun/SkyFill (all-layer
	# cull masks), reflection probes and baked-AO/SSAO world
	# dressing all leaked into the viewmodel pass, and the VM
	# rig below was tuned dim on the assumption that leak was
	# helping. Legacy viewmodel.gd already isolated its viewport
	# this way; the CoD variant dropped it. Now the gun is lit
	# ONLY by the rig below, identically in every map/shadow.
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	_container.add_child(vp)
	var vm_cam := Camera3D.new()
	_vm_cam = vm_cam
	vm_cam.name = "ViewModelCamera"
	vm_cam.fov = 56.0
	vm_cam.near = 0.01
	vm_cam.cull_mask = 2
	vm_cam.current = true
	vp.add_child(vm_cam)
	# Iron Rift FPV look (Patrick 2026-12-19 "steal theirs"): their
	# clip read brighter because the gun/arms are lit like a product
	# shot, not by one dim fill. Key + rim + camera-environment
	# ambient, all layer-2 only; rig/grips/reload untouched.
	var vm_env := Environment.new()
	vm_env.background_mode = Environment.BG_CLEAR_COLOR
	vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	vm_env.ambient_light_color = Color(0.58, 0.57, 0.55)
	# Own-world now: no world sun/probe leak, so ambient carries
	# the shadow side alone. 0.62 over near-black baked albedo
	# was the silhouette; 0.9 neutral (not blue) keeps black
	# cloth/iron readable without washing skin.
	vm_env.ambient_light_energy = 0.9
	# Metal needs something to reflect or it reads as rubber
	# (Mega pack verdict): reflections were DISABLED here, so the
	# world sky/probe never reached the gun and metallic had to be
	# clamped flat. Cheap procedural sky (radiance 64, generated
	# once) feeds ONLY reflected light; background stays clear and
	# ambient stays the tuned flat colour, so brightness is stable.
	var vm_sky := Sky.new()
	vm_sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	vm_sky.radiance_size = Sky.RADIANCE_SIZE_64
	var vm_sky_mat := ProceduralSkyMaterial.new()
	vm_sky_mat.sky_top_color = Color(0.24, 0.32, 0.42) # desaturated: iron reflects neutral, not blue rubber
	vm_sky_mat.sky_horizon_color = Color(0.88, 0.88, 0.86) # bright horizon band = specular streak on receiver top/edges
	vm_sky_mat.sky_curve = 0.09
	vm_sky_mat.ground_bottom_color = Color(0.16, 0.14, 0.12)
	vm_sky_mat.ground_horizon_color = Color(0.62, 0.58, 0.50)
	vm_sky_mat.ground_curve = 0.06
	vm_sky.sky_material = vm_sky_mat
	vm_env.sky = vm_sky
	vm_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	vm_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	vm_env.adjustment_enabled = true
	vm_env.adjustment_brightness = 1.08
	vm_env.adjustment_contrast = 1.0 # contrast >1 crushed the black gun's toe into silhouette
	vm_env.adjustment_saturation = 1.08
	vm_cam.environment = vm_env
	var key := DirectionalLight3D.new()
	key.name = "ViewmodelKey"
	key.rotation = Vector3(-0.85, 0.45, 0.0)
	key.light_energy = 2.1 # own-world: replaces leaked world Sun 2.45 + SkyFill 1.65
	key.light_color = Color(1.0, 0.96, 0.88)
	key.shadow_enabled = false
	key.light_cull_mask = 2
	vm_cam.add_child(key)
	var rim := OmniLight3D.new()
	rim.name = "ViewmodelRim"
	rim.light_energy = 1.1
	rim.light_color = Color(0.82, 0.90, 1.0)
	rim.omni_range = 1.8
	# Behind/above the muzzle, not behind the camera: a true rim
	# that edges the barrel/receiver top against the background.
	rim.position = Vector3(-0.35, 0.38, -0.95)
	rim.light_cull_mask = 2
	vm_cam.add_child(rim)
	# fill light so hands read (layer 2 only via light cull mask)
	var fill := OmniLight3D.new()
	fill.name = "ViewmodelFill"
	fill.light_energy = 0.85
	fill.omni_range = 2.4
	# At the camera, not inside the gun (old z=-0.45 sat in the
	# receiver: near parts hot, muzzle/sleeve fell off to black).
	fill.position = Vector3(0.06, 0.10, 0.06)
	fill.light_cull_mask = 2
	vm_cam.add_child(fill)
	_pivot = ViewmodelController.new()
	_pivot.name = "ViewModelPivot"
	if hip_fov_override > 0.0:
		_pivot.hip_world_fov = hip_fov_override
	_pivot.corner_slice_enabled = corner_slice_enabled
	_pivot.ads_fov_sync = ads_fov_sync
	_pivot.main_camera = _camera
	_pivot.player_body = _movement
	_pivot.swap_midpoint.connect(_on_swap_midpoint)
	_pivot.swap_finished.connect(func():
		if _anim_state == AnimState.SWAP:
			_anim_state = AnimState.IDLE)
	vm_cam.add_child(_pivot)
	var rig := TryHardsViewmodel.load_glb_scene(AK_PATH)
	if rig == null:
		push_error("[CodVM] AK74U rig failed to load")
		return
	rig.name = "WeaponAndArmsRig"
	rig.position = RIG_OFFSET
	_pivot.add_child(rig)
	_ak_rig = rig
	# Modular part-rig for our guns, same pivot/controller.
	_mod_rig = TryHardsFpvBsRig.new()
	_mod_rig.name = "ModularRig"
	_mod_rig.position = MOD_RIG_OFFSET
	_mod_rig.visible = false
	_pivot.add_child(_mod_rig)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.layers = 2
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Brighten near-black PBR so key/fill read (Iron Rift look);
		# duplicate first so TPS/shared materials are untouched.
		if m.mesh != null:
			for surf in m.mesh.get_surface_count():
				var sm := m.mesh.surface_get_material(surf) as StandardMaterial3D
				if sm != null:
					# Material-class optics (black iron, not blue
					# rubber): shared classifier, duplicate-first
					# so TPS/shared materials stay untouched.
					m.set_surface_override_material(surf,
						TryHardsFpvBsRig.tune_viewmodel_material(sm))
	# Diagnostic attachment points (Patrick 2026-12-12): right-hand
	# BoneAttachment3D + WeaponGripOffset, left foregrip marker. The AK
	# rig is ONE skin (hands+gun authored together) so the gun is NOT
	# reparented to the hand and no SkeletonIK3D is layered on — that
	# separation was exactly what twisted our old two-rig viewmodel.
	var skel := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel:
		var ba := BoneAttachment3D.new()
		ba.name = "RightHandAttachment"
		ba.bone_name = VmSpec.resolve_bone_name(skel, "mixamorig7:RightHand_023")
		skel.add_child(ba)
		var grip := Node3D.new()
		grip.name = "WeaponGripOffset"
		ba.add_child(grip)
		var ba2 := BoneAttachment3D.new()
		ba2.name = "ForegripMarker"
		ba2.bone_name = VmSpec.resolve_bone_name(skel, "mixamorig7:LeftHand_05")
		skel.add_child(ba2)
		# ONE-HAND back draw (Patrick 2026-12-13): AK rig is one
		# skin (hands+gun authored together), so the left hand
		# cannot be detached — but SkeletonIK3D layered on the
		# authored clip can pull the left arm off the gun to a
		# dropped rest while the right hand alone carries it,
		# interpolation = release weight. Gun verts are weighted
		# to the gun/right-hand bones, so the gun stays put.
		# Inactive (interpolation 0) outside swaps: authored
		# grip untouched.
		_ak_skel = skel
		_ak_left_ik = SkeletonIK3D.new()
		_ak_left_ik.name = "AkLeftReleaseIK"
		_ak_left_ik.root_bone = VmSpec.resolve_bone_name(skel, "mixamorig7_LeftArm_03")
		_ak_left_ik.tip_bone = VmSpec.resolve_bone_name(skel, "mixamorig7_LeftHand_05")
		_ak_left_ik.override_tip_basis = false
		_ak_left_ik.use_magnet = true
		_ak_left_ik.min_distance = 0.001
		_ak_left_ik.max_iterations = 24 # 128 CCD iters/arm/frame was pure CPU waste; 24 converges the same grip
		_ak_left_ik.interpolation = 0.0
		_ak_left_ik.active = false
		skel.add_child(_ak_left_ik)
	_player = rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player:
		_player.animation_finished.connect(func(a):
			# Only settle to IDLE if this clip still owns the
			# state — an interrupted clip finishing late must not
			# stomp the animation that replaced it.
			var owns: bool = (a == "INSPEC" and _anim_state == AnimState.INSPECT) \
				or (a == "RELOAD1" and _anim_state == AnimState.RELOAD) \
				or (a == "RELOAD2" and _anim_state == AnimState.RELOAD_FULL) \
				or (a == "DRAW" and _anim_state == AnimState.DRAW) \
				or a == "SHOOT"
			if owns:
				_anim_state = AnimState.IDLE
				_play("IDLE"))

## Inspect polish (BO6 feel, 2026-12-21): inspect/melee entry and
## cancel crossfade over ~0.15 s instead of snapping pose-to-pose;
## reload/swap/draw keep their hard starts (timing-critical).
const ONESHOT_BLEND_SECS := 0.15
var last_interrupt_blend := 0.0 # tests/diagnostics

func _play(clip: String, speed := 1.0, blend_secs := 0.0) -> void:
	if _player and _player.has_animation(clip):
		_player.play(clip, blend_secs, speed)
		if blend_secs <= 0.0:
			_player.seek(0.0, true)


func _play_draw() -> void:
	_anim_state = AnimState.DRAW
	_anim_t = 0.0
	if _using_ak:
		_play("DRAW")
		_anim_duration = _clip_len("DRAW", 0.6)
	elif _mod_rig:
		_mod_rig.force_clip("draw")
		_anim_duration = _mod_rig.clip_length("draw")


func _clip_len(clip: String, fallback: float) -> float:
	if _player and _player.has_animation(clip):
		return _player.get_animation(clip).length
	return fallback


func anim_state() -> AnimState:
	return _anim_state


func anim_state_name() -> String:
	return AnimState.keys()[_anim_state]


func is_inspecting_anim() -> bool:
	return _anim_state == AnimState.INSPECT


func is_reloading_anim() -> bool:
	return _anim_state in [AnimState.RELOAD, AnimState.RELOAD_FULL]


func is_melee_anim() -> bool:
	return _anim_state == AnimState.MELEE \
		or (_pivot != null and _pivot.is_melee())


func is_drawing_anim() -> bool:
	return _anim_state in [AnimState.DRAW, AnimState.SWAP]


## Cancel whatever one-shot owns the gun and settle to idle.
## The single interruption path every starter goes through, so
## no combination can leave a clip/offset/timer stuck.
func _interrupt_to_idle() -> void:
	if _pivot:
		_pivot.cancel_melee()
		_pivot.cancel_centre_guard()
	last_interrupt_blend = ONESHOT_BLEND_SECS \
		if _anim_state in [AnimState.INSPECT, AnimState.MELEE] else 0.0
	if _anim_state != AnimState.IDLE:
		if _using_ak:
			_play("IDLE", 1.0, last_interrupt_blend)
		elif _mod_rig:
			_mod_rig.force_clip("idle", 1.0, last_interrupt_blend)
	_anim_state = AnimState.IDLE
	_anim_t = 0.0
	_anim_duration = 0.0


## Advance the one-shot timer; expiry settles to IDLE (swap is
## owned by the controller swing, draw by its clip length).
func advance_anim(delta: float) -> void:
	if _anim_state in [AnimState.IDLE, AnimState.SWAP]:
		return
	_anim_t += delta
	if _anim_duration > 0.0 and _anim_t >= _anim_duration:
		_interrupt_to_idle()


## Attachment swap passthrough (modular rig; optic is a real
## separable part on the CAR-15, other slots record state +
## expose slot positions — no fake meshes).
func set_attachment(slot: String, on: bool) -> bool:
	if _using_ak or _mod_rig == null:
		return false
	return _mod_rig.set_attachment(slot, on)

## ONE-HAND draw: push the controller's left-release weight
## into whichever rig is held. Modular rig blends its left IK
## target off the gun; AK rig layers SkeletonIK3D on the
## authored clip. Public so capture/tests driving the pivot
## manually apply the same path as the live game.
func apply_swap_left_release() -> void:
	var release := _pivot.swap_left_release() if _pivot else 0.0
	# FPV mantle plant shares the left-hand release path: plant
	# weight wins over swap release (never both in practice).
	var plant := _pivot.mantle_left_plant() if _pivot else 0.0
	if _mod_rig:
		_mod_rig.swap_left_release = release
		_mod_rig.mantle_left_plant = plant
		if _pivot:
			_mod_rig.mantle_plant_point = _pivot.mantle_left_plant_point()
	if _ak_left_ik and _ak_skel:
		var w := maxf(release, plant)
		_ak_left_ik.interpolation = w
		_ak_left_ik.active = w > 0.001
		if _ak_left_ik.active and _vm_cam:
			# Swap: dropped low-left. Mantle: palm planted on the
			# ledge ahead-left. Both camera space; magnet
			# down-left/back so the elbow stays outside the gun.
			# VM camera transform, not the main camera's: the
			# SubViewport owns its world now, so main-world
			# coordinates (player at map position) would throw
			# the left arm metres off the gun.
			var hand_point := _pivot.mantle_left_plant_point() if plant > release \
				else Vector3(-0.32, -0.46, -0.38)
			_ak_left_ik.target = Transform3D(_vm_cam.global_transform.basis,
				_vm_cam.global_transform * hand_point)
			_ak_left_ik.magnet = _ak_skel.global_transform.affine_inverse() * \
				(_vm_cam.global_transform * Vector3(-0.55, -0.75, -0.55))
			_ak_left_ik.start(true)


func _process(delta: float) -> void:
	if _container:
		_container.visible = visible
	# FOV kick pass-through: movement computes sprint/tac/slide
	# kick, controller adds it to its hip/ADS lerp in the final
	# camera FOV write (fix-all #7).
	if _pivot:
		_pivot.set_fov_kick(_movement.fov_kick if _movement else 0.0)
	# look_delta from actual view-rig rotation (touch drag / mouse / gyro
	# all land there via InputFrame) converted rad -> px equivalent.
	if _movement and _movement.view_rig and _pivot:
		var yaw: float = _movement.view_rig.rotation.y
		var pitch: float = _camera.rotation.x if _camera else 0.0
		var d := Vector2(-angle_difference(_prev_yaw, yaw), -angle_difference(_prev_pitch, pitch)) * 800.0
		_prev_yaw = yaw
		_prev_pitch = pitch
		var look_delta := d if d.length() < 200.0 else Vector2.ZERO
		_pivot.set_stance(_map_stance())
		_pivot.set_slide_lean(_movement.slide_lean)
		_pivot.set_mantle(_movement.state == PlayerMovement.State.MANTLE,
			_movement.mantle_high(), _movement.mantle_progress())
		_pivot.update_viewmodel(delta, look_delta, _movement.move_input, _ads, _movement.is_on_floor())
		look_delta = Vector2.ZERO # reset after pass (spec)
	elif _pivot and _pivot.is_swapping():
		# Swap swing must finish even without movement input.
		_pivot.update_viewmodel(delta, Vector2.ZERO, Vector2.ZERO, false, true)
	advance_anim(delta)
	apply_swap_left_release()
	# No idle crosshair in ADS (iron sight aims), but the SAME node
	# is the hitmarker: a confirmed hit must still flash in ADS.
	if _crosshair == null:
		_crosshair_retry -= delta
		if _crosshair_retry <= 0.0:
			_crosshair_retry = 1.0
			_crosshair = get_tree().root.find_child("Crosshair", true, false) as Control
	if _crosshair:
		var hit_flash: bool = _crosshair.has_method("pop_active") \
			and bool(_crosshair.call("pop_active"))
		_crosshair.visible = not _ads or hit_flash

func _on_fired() -> void:
	# Firing cancels inspect/melee overlay (combat §4; combat
	# already cancels inspect, this keeps state honest anyway).
	# Fire during reload does not clobber the reload state.
	if _anim_state == AnimState.INSPECT:
		_interrupt_to_idle()
	elif _pivot and _pivot.is_melee():
		_pivot.cancel_melee()
		if _anim_state == AnimState.MELEE:
			_anim_state = AnimState.IDLE
	if _using_ak:
		_play("SHOOT")
	elif _mod_rig and _bolt_action and _anim_state not in [AnimState.RELOAD, AnimState.RELOAD_FULL]:
		# Bolt gun: the shot IS the cycle OneShot. Unscope to work
		# the bolt (CoD); combat rpm interval already locks the
		# next shot past bolt_cycle_secs. Cancels inherit
		# ActionCancel (swap/reload/melee interrupt to idle).
		set_ads(false)
		_anim_state = AnimState.BOLT_CYCLE
		_anim_t = 0.0
		_anim_duration = _bolt_cycle_secs
		_mod_rig.force_clip("bolt_cycle",
			_mod_rig.clip_length("bolt_cycle") / maxf(_bolt_cycle_secs, 0.1))
	elif _mod_rig:
		_mod_rig.force_clip("shot")
	if _pivot:
		# Visible recoil (Iron Rift look): spring impulse big enough
		# to read on screen, clamped in the controller so sustained
		# auto fire cannot walk the gun off-frame.
		var pose_mult: float = _movement.recoil_pose_mult(_ads) \
			if _movement != null else 1.0
		_pivot.add_shot_recoil(shot_visual_scale(_recoil_scale(), _ads, pose_mult))

func set_ads(on: bool) -> void:
	_ads = on
	if _pivot:
		_pivot.set_aiming(on)

func is_ads() -> bool:
	return _ads

func play_reload(duration: float) -> void:
	_interrupt_to_idle() # interrupts inspect/melee/draw
	set_ads(false)
	_anim_state = AnimState.RELOAD
	_anim_t = 0.0
	_anim_duration = maxf(duration, 0.1)
	if _using_ak:
		_play("RELOAD1", 2.23 / _anim_duration)
		if _pivot:
			_pivot.start_centre_guard(AK_GUARD_RELOAD_POS,
				AK_GUARD_RELOAD_ROT, _anim_duration)
	elif _mod_rig:
		_mod_rig.force_clip("reload",
			_mod_rig.clip_length("reload") / _anim_duration)

func play_reload_full(duration: float = -1.0) -> void:
	_interrupt_to_idle()
	set_ads(false)
	_anim_state = AnimState.RELOAD_FULL
	_anim_t = 0.0
	if _using_ak:
		_anim_duration = maxf(duration, 0.1)
		_play("RELOAD2", 3.47 / _anim_duration)
		if _pivot:
			_pivot.start_centre_guard(AK_GUARD_RELOAD_POS,
				AK_GUARD_RELOAD_ROT, _anim_duration)
	elif _mod_rig:
		var d := duration if duration > 0.0 else _mod_rig.clip_length("reload_full")
		_anim_duration = maxf(d, 0.1)
		_mod_rig.force_clip("reload_full",
			_mod_rig.clip_length("reload_full") / _anim_duration)

func cancel_reload() -> void:
	if is_reloading_anim():
		_interrupt_to_idle()


## Pump rack OneShot (pump shotgun cycle, combat-owned timing):
## forend + left hand rack back/forward on the modular rig.
## Interrupts inspect/melee overlay; a reload/swap in flight owns
## the gun and the pump presentation is dropped (combat cancels
## the pump action itself through the ActionCancel table).
func play_pump(duration: float) -> void:
	if _using_ak or _mod_rig == null:
		return
	if is_reloading_anim() or _anim_state == AnimState.SWAP:
		return
	if _anim_state == AnimState.INSPECT or _anim_state == AnimState.MELEE:
		_interrupt_to_idle()
	_anim_state = AnimState.PUMP
	_anim_t = 0.0
	_anim_duration = maxf(duration, 0.1)
	_mod_rig.force_clip("pump",
		_mod_rig.clip_length("pump") / _anim_duration)


func cancel_pump() -> void:
	if _anim_state == AnimState.PUMP:
		_interrupt_to_idle()


func is_pumping_anim() -> bool:
	return _anim_state == AnimState.PUMP


## Tube shell reload: the rig's shell_reload clip loops once per
## shell (speed = clip / shell_secs) for the whole feed duration
## combat computed; expiry/cancel settles to idle like reload.
func play_shell_reload(duration: float, shell_secs: float) -> void:
	_interrupt_to_idle()
	set_ads(false)
	_anim_state = AnimState.RELOAD
	_anim_t = 0.0
	_anim_duration = maxf(duration, 0.1)
	if _mod_rig and not _using_ak:
		_mod_rig.force_clip("shell_reload",
			_mod_rig.clip_length("shell_reload")
			/ maxf(shell_secs, 0.05))

func play_inspect() -> float:
	_interrupt_to_idle() # interrupts reload/melee/draw
	set_ads(false)
	_anim_state = AnimState.INSPECT
	_anim_t = 0.0
	if _using_ak:
		_play("INSPEC", 1.0, ONESHOT_BLEND_SECS)
		_anim_duration = _clip_len("INSPEC", 4.63)
		if _pivot:
			_pivot.start_centre_guard(AK_GUARD_INSPECT_POS,
				AK_GUARD_INSPECT_ROT, _anim_duration)
		return _anim_duration
	if _mod_rig:
		_mod_rig.force_clip("inspect", 1.0, ONESHOT_BLEND_SECS)
		_anim_duration = _mod_rig.clip_length("inspect")
		return _anim_duration
	_anim_state = AnimState.IDLE
	return 0.0

func cancel_inspect() -> void:
	if _anim_state == AnimState.INSPECT:
		_interrupt_to_idle()

## Melee butt-strike: interrupts inspect/draw, cancels ADS,
## swings in the lower-right quadrant (controller offset),
## returns to hip exactly. Table MELEE row: melee MASKS reload
## (combat §3) and swap — swing overlays, the reload/draw
## clip+state keep running and end on their original schedule.
## (Was: melee during SWAP stomped AnimState.SWAP to MELEE, so
## swap_finished could no longer settle the draw to IDLE.)
func play_melee(duration: float = 0.6) -> void:
	set_ads(false)
	var dur := clampf(duration, 0.2, 1.2)
	if is_reloading_anim() or _anim_state == AnimState.SWAP \
			or _anim_state == AnimState.PUMP:
		if _pivot:
			_pivot.start_melee(dur) # overlay only; reload/swap/pump owns state
		return
	_interrupt_to_idle()
	_anim_state = AnimState.MELEE
	_anim_t = 0.0
	_anim_duration = dur
	if _pivot:
		_pivot.start_melee(dur)

func play_pickup_reach() -> void:
	if _pivot and _pivot.has_method("play_pickup_reach"):
		_pivot.play_pickup_reach()

func cancel_melee() -> void:
	if _pivot:
		_pivot.cancel_melee()
	if _anim_state == AnimState.MELEE:
		_interrupt_to_idle()

## Weapon switch: every kind runs the modular procedural rig;
## every other gun runs on the modular part-rig. Controller hip/
## ADS framing is per-rig (AK74U tuned rotation vs modular level
## barrel-line geometry); stance/spring/bob stay shared.
## In-game swap (combat.swap_weapon -> weapon_changed): equip the
## new gun's rig/parts. set_weapon plays the draw itself.
func _on_weapon_changed(kind: int) -> void:
	var res: Resource = null
	if _combat != null:
		res = _combat.tuned_resources.get(kind, null)
	if res == null:
		res = GunData.load_for_kind(kind)
	# In-game swap swings from the back (Patrick 2026-12-13);
	# loadout equip (set_weapon direct) stays instant.
	set_weapon(res, true)

func _resolve_vid(res: Resource) -> String:
	var vid := "mega_ak"
	if res != null:
		# Null-safe: WeaponResource lacked viewmodel_id until
		# 2026-12-13 and String(null) aborted set_weapon before
		# rig visibility changed (AK held forever). Fall back to
		# the GunData for the resource's weapon_id kind.
		var raw: Variant = res.get("viewmodel_id")
		if raw != null and String(raw) != "":
			vid = String(raw)
		else:
			var kind_raw: Variant = res.get("weapon_id")
			if kind_raw != null:
				var gun := GunData.load_for_kind(int(kind_raw))
				if gun != null and gun.viewmodel_id != "":
					vid = gun.viewmodel_id
	return vid

func _swap_duration_for(res: Resource) -> float:
	var raw: Variant = res.get("swap_time_secs") if res != null else null
	if raw == null and res != null:
		raw = res.get("draw_secs")
	return clampf(float(raw) if raw != null else 0.58, 0.5, 0.65)

## Animated swap FROM THE BACK: current gun slings over shoulder
## behind back, rig/parts swap hidden (swap_midpoint), new gun
## comes from behind back over shoulder into ready.
## ADS cancelled; firing locked by combat SWAPPING state for the
## same duration. Instant path for loadout/first equip.
func set_weapon(res: Resource, animate := false) -> void:
	# Swap/draw interrupts inspect/melee/reload cleanly, and a
	# second swap call mid-swap re-targets instead of stacking.
	_interrupt_to_idle()
	if animate and _pivot != null and _resolve_vid(res) != _weapon_id:
		_pending_weapon = res
		set_ads(false)
		_anim_state = AnimState.SWAP
		_anim_t = 0.0
		_anim_duration = _swap_duration_for(res)
		_pivot.start_swap(_anim_duration)
		return
	_pending_weapon = null
	if _pivot:
		_pivot.cancel_swap()
	_equip_weapon(res)

func _on_swap_midpoint() -> void:
	if _pending_weapon != null:
		var res := _pending_weapon
		_pending_weapon = null
		_equip_weapon(res, false)

func is_swapping() -> bool:
	return _pivot != null and _pivot.is_swapping()

## True when a rig subtree has at least one mesh that would draw
## (every ancestor from the rig down is visible). Local chain only:
## the variant itself is hidden in the menu, which must not read
## as a broken rig.
static func rig_has_visible_mesh(root: Node) -> bool:
	if root == null:
		return false
	var stack: Array = [[root, true]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var n: Node = entry[0]
		var chain_visible: bool = bool(entry[1]) \
			and (not (n is Node3D) or (n as Node3D).visible)
		if chain_visible and n is MeshInstance3D:
			return true
		for c in n.get_children():
			stack.append([c, chain_visible])
	return false

## The modular rig built for real (gun + arms meshes present).
## Fix-all 2026-12-15 root cause of "only AK shows, switch =
## empty hand": in the APK the modular guns' imported scenes fail
## to load (their extracted textures were never shipped — see
## test_fixall_input_hud_weapon), so the rig built EMPTY and this
## equip showed an empty rig. Desktop masked it: the raw .glb on
## disk loads via GLTFDocument. Never show an empty hand again:
## fall back to the AK rig (visible gun) and error loudly. The
## real fix is shipping the gun textures; this is the safety net.
func modular_rig_ok() -> bool:
	return _mod_rig != null \
		and _mod_rig.find_children("*", "MeshInstance3D", true, false).size() > 0

func _equip_weapon(res: Resource, with_draw := true) -> void:
	var vid := _resolve_vid(res)
	_weapon_id = vid
	var bolt_raw: Variant = res.get("bolt_action") if res != null else null
	_bolt_action = bool(bolt_raw) if bolt_raw != null else false
	var cycle_raw: Variant = res.get("bolt_cycle_secs") if res != null else null
	if cycle_raw != null and float(cycle_raw) > 0.1:
		_bolt_cycle_secs = float(cycle_raw)
	# Mega low5k retrofit (2026-12-21, Patrick wiring order):
	# mega_ak is a modular procedural class base like every other
	# gun. _using_ak (AK74U external rig, grip do-not-alter) only
	# becomes true on the empty-modular-rig fallback below.
	_using_ak = false
	if _ak_rig:
		_ak_rig.visible = _using_ak
	if _mod_rig:
		_mod_rig.visible = not _using_ak
		_mod_rig.active = not _using_ak
		if not _using_ak:
			var shown: bool = _mod_rig.set_weapon_viewmodel(vid)
			if not shown or not rig_has_visible_mesh(_mod_rig):
				push_error("[CodVM] modular gun '%s' has no visible mesh "
					% vid + "(model failed to load in this build?) — "
					+ "falling back to AK rig instead of an empty hand")
				_using_ak = true
				_mod_rig.visible = false
				_mod_rig.active = false
				if _ak_rig:
					_ak_rig.visible = true
	if _pivot:
		# Per-gun ADS raise (gun-feel dig 2026-12-20): GunData
		# ads_time_secs was data-only; the spring ran one speed for
		# every gun. smooth_damp time = 2/ads_speed, so invert it:
		# AK 0.28s raises slower than Glock 0.20s, as tuned.
		var ads_raw: Variant = res.get("ads_time_secs") if res != null else null
		if ads_raw != null and float(ads_raw) > 0.05:
			_pivot.ads_speed = clampf(2.0 / float(ads_raw), 4.0, 16.0)
		# Per-weapon ADS world FOV (WZ feel pass 2026-12-21):
		# GunData.ads_fov was data-only on the live path — every
		# gun zoomed to the controller's fixed 55. Now AK 52 /
		# MP5 55 / pistols 57 (resources/guns/*.tres); camera FOV
		# only, viewmodel framing/grips untouched.
		var ads_fov_raw: Variant = res.get("ads_fov") if res != null else null
		if ads_fov_raw != null and float(ads_fov_raw) > 5.0:
			_pivot.ads_world_fov = clampf(float(ads_fov_raw), 12.0, 80.0) # scope zoom: bolt 18 / marksman 26
		var prof: Dictionary = VmSpec.ACTIVE_PIVOT_PROFILES[
			VmSpec.profile_key_for(vid)]
		_pivot.hip_position = prof["hip_pos"]
		_pivot.hip_rotation_deg = prof["hip_rot"]
		_pivot.ads_position = prof["ads_pos"]
		_pivot.ads_rotation_deg = prof["ads_rot"]
		# Derived-pose data per weapon class (sway/bob/breathing/
		# strafe scales + recoil Curve decay); authored GunData
		# curve wins when present. No per-weapon code/clips.
		var cat_raw: Variant = res.get("category") if res != null else null
		var cls := _WPS.class_base_data(int(cat_raw) if cat_raw != null else 0)
		cls["breathing_scale"] = float(cls["breathing"]) / 0.004
		# Gunsmith sway (stock/grip/scope): ratio vs stock scales the
		# class pose sway; stock guns read 1.0, feel unchanged.
		var sway_raw: Variant = res.get("sway_mult") if res != null else null
		if sway_raw != null:
			cls["sway"] = float(cls["sway"]) * clampf(float(sway_raw), 0.3, 2.0)
		var curve_raw: Variant = res.get("recoil_curve") if res != null else null
		if curve_raw != null:
			cls["recoil_curve"] = curve_raw
		_pivot.set_weapon_pose_data(cls)
	# Gunsmith visual attachments on the modular rig hardpoints
	# (AK74U fallback: stats only, authored grip untouched).
	if _mod_rig != null and not _using_ak:
		var att_raw: Variant = res.get("attachment_ids") if res != null else null
		_mod_rig.apply_gunsmith_attachments(
			att_raw if att_raw is Dictionary else {})
	# Camo finish for this kind (matte = exact stock black).
	var kind_raw: Variant = res.get("weapon_id") if res != null else null
	var camo_id := String(camo_by_kind.get(
		int(kind_raw) if kind_raw != null else -1, WeaponCamo.DEFAULT_ID))
	_camo_applied_id = camo_id
	if camo_id != WeaponCamo.DEFAULT_ID:
		if _using_ak and _ak_rig != null:
			WeaponCamo.apply_to_root(_ak_rig, camo_id)
		elif _mod_rig != null:
			WeaponCamo.apply_to_meshes(_mod_rig.gun_meshes(), camo_id)
	if with_draw:
		_play_draw()
	else:
		# Animated swap: the controller swing IS the draw.
		# Playing the draw clip too stacked two draw motions
		# (below-right rise + over-shoulder swing) and stomped
		# AnimState.SWAP with DRAW. Idle clip, state stays SWAP
		# until swap_finished settles it.
		if _using_ak:
			_play("IDLE")
		elif _mod_rig:
			_mod_rig.force_clip("idle")

func get_ads_sensitivity_multiplier() -> float:
	return 0.75

## Garbaj 13-state -> StanceState (on transitions; polled each frame,
## set_stance is cheap and blend handles smoothing).
func _map_stance() -> ViewmodelController.StanceState:
	if _movement == null:
		return ViewmodelController.StanceState.IDLE_WALK
	if _movement.current_pose == PlayerMovement.Pose.DIVE:
		return ViewmodelController.StanceState.DIVE
	match _movement.state:
		PlayerMovement.State.SPRINT:
			return ViewmodelController.StanceState.SPRINT
		PlayerMovement.State.TAC_SPRINT:
			return ViewmodelController.StanceState.TAC_SPRINT
		PlayerMovement.State.SLIDE:
			return ViewmodelController.StanceState.SLIDE
		PlayerMovement.State.MANTLE:
			return ViewmodelController.StanceState.MANTLE
		PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
			return ViewmodelController.StanceState.CROUCH
		PlayerMovement.State.PRONE:
			return ViewmodelController.StanceState.PRONE
		_:
			return ViewmodelController.StanceState.IDLE_WALK
