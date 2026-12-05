## TryHardsViewmodel — first-person gun + camera-feel driver.
##
## The viewmodel node itself is placed under the FPS Camera3D by main.gd
## (PlayerMovement also holds it as @export viewmodel and lowers it on tac
## sprint / slide). The procedural gun (boxes/cylinders built in code,
## NO copied art — see below) lives under _gun_root.
##
## RESEARCH CHECKLIST — which item feeds which part (for
## .100x/animation-checklist.md):
## - COBRA FPS Feelkit (Feel_Arcade.tres, MIT): the FeelPreset numbers —
##   hip_fov 80 / ads_fov 60 / ads_fov_lerp_speed 16 / recoil_scale 0.7 /
##   shake_scale 0.5 / ads_sensitivity_multiplier 0.75. Sway amplitude is
##   derived from shake_scale (COBRA has no separate sway field).
## - Jeh3no Godot-simple-FPS-weapon-system (MIT): WeaponResource group
##   layout (scripts/weapon_resource.gd); two-phase procedural camera
##   recoil here (add_recoil / _recoil_target -> _recoil_current, kick
##   then recover, base_rot_speed 7 / target_rot_speed 8).
## - BoomerShooter (Player.gd): sprint FOV x1.15 and ADS FOV x0.7 shape —
##   we use the absolute COBRA/Bukkbeek ADS FOV (60) instead of the
##   multiplier, and the sprint widen is owned by PlayerMovement's kick
##   (see FOV split below), NOT re-applied here. fps_arms.gd fire/reload
##   state shape informed flash() / set_weapon().
## - gdquest-demos godot-4-FPS-arms (code MIT, art CC-BY-NC-SA 4.0):
##   the SubViewport + own-camera viewmodel structure, and the arms-view
##   sway-from-angular-velocity pattern. ART NEVER COPIED: no .glb, no
##   textures from that repo are used; our gun is procedural boxes.
## - Bukkbeek GodotFPS-Template weapon.gd: focused_aim_fov 60 and the
##   standard/focused aim-position pair (hip_pos / ads_pos here).
## - Finding 4 (movement feel): sprint widens FOV + adds headbob, ADS
##   narrows FOV + lowers sensitivity (per-weapon multiplier via
##   get_ads_sensitivity_multiplier()).
##
## RENDERING PATH — CHOSEN: camera-child (default), SubViewport optional.
## The gun is a normal child of the FPS camera (via this node) with the
## main camera's near plane pulled to 0.05 in setup(). Why not the
## SubViewport path by default: the project renders on gl_compatibility
## (mobile renderer), main.gd currently has no HUD SubViewportContainer to
## display a viewport texture, and a missing container would make the gun
## silently invisible — the worst failure for Stage 1. Camera-child needs
## zero extra wiring and is always visible. Trade-off, accepted: at
## point-blank range the gun can clip into a wall (it sits ~0.5 m in front
## of the camera, so this is rare). To switch later, set render_mode to
## SUBVIEWPORT: the viewmodel builds the SubViewport + own camera in code
## (BoomerShooter/gdquest pattern) and main.gd displays
## get_viewport_texture() in a SubViewportContainer.
##
## FOV OWNERSHIP SPLIT — read before touching camera.fov anywhere:
## PlayerMovement._update_fov_and_roll() still writes camera.fov every
## physics frame (DEFAULT_FOV 80 + kick: +5 sprint / +8 tac / +10 slide).
## That file is NOT modified. This viewmodel is the SINGLE owner of the
## ADS state and the FINAL camera.fov writer: in _process() (which runs
## after the physics step each frame) it recomputes fov from scratch as
## lerpf(hip_fov, ads_fov, ads_blend) + a kick MIRROR — the same
## GameConfig kick constants, derived from the same movement state, at the
## same FOV_KICK_RATE. PlayerMovement's write is overwritten in the same
## frame, so the two never visibly fight and the numbers stay identical.
## The BoomerShooter sprint x1.15 widen is NOT applied here: it is the
## same effect as PlayerMovement's +5/+8/+10 kick, and applying both
## would double-widen the FOV on sprint.
##
## Other rules: NO sound (no AudioStreamPlayers anywhere in this file).
## Muzzle flash is a pooled mesh quad, NOT GPUParticles — particles
## silently fail on the Compatibility renderer. No Unity / CODM code or art.
class_name TryHardsViewmodel
extends Node3D

enum RenderMode { CAMERA_CHILD, SUBVIEWPORT }

## Which rendering path to use. CAMERA_CHILD is the default (see header).
@export var render_mode: RenderMode = RenderMode.CAMERA_CHILD
## Muzzle tip of the procedural gun; PlayerCombat uses it for grenades.
## Built in code in _ready(); main.gd reads it as viewmodel.muzzle.
@export var muzzle: Node3D

const HIP_POS := Vector3(0.30, -0.30, -0.68) # Hip: further right/down/
# back than 0.28/-0.24/-0.55 — the old spot let the gun dominate the
# bottom-right quarter (pass-2-before), and the first pull-back
# (0.30/-0.27/-0.62) was not perceptible as a fix (Pass 2 answer).
const ADS_POS := Vector3(0.0, -0.08, -0.45)
const FLASH_POOL_SIZE := 4
const FLASH_VISIBLE_SECS := 0.05
const RECOIL_BASE_SPEED := 7.0
const RECOIL_TARGET_SPEED := 8.0
const RECOIL_MAX_PITCH := 0.25
const BOB_BASE_AMPLITUDE := 0.022 # was 0.008 (8 mm) — invisible on a phone; the gun barely moved when walking, so the game read as having no animation at all

var _combat: PlayerCombat
var _movement: PlayerMovement
var _feel: FeelPreset
var _camera: Camera3D
var _weapon: WeaponResource
var hip_fov_override := -1.0 # Depth 2 settings: >= 0 wins over the feel preset's hip_fov

var _gun_root: Node3D
var _barrel: MeshInstance3D
var _muzzle_brake: MeshInstance3D
var _magazine: MeshInstance3D
var _stock: MeshInstance3D
var _handguard: MeshInstance3D
var _receiver_mesh: BoxMesh

var _viewport: SubViewport
var _vp_root: Node3D
var _vp_camera: Camera3D

var _ads_want := false
var _ads_blend := 0.0
var _fov_kick := 0.0
var _recoil_target := Vector3.ZERO
var _recoil_current := Vector3.ZERO
var _bob_phase := 0.0
var _bob_offset := Vector3.ZERO
var _sway_rot := Vector3.ZERO
var _look_vel := Vector2.ZERO
var _prev_rig_rot := Vector3.ZERO
var _flash_pool: Array[MeshInstance3D] = []
var _flash_timers: Array[float] = []
var _flash_next := 0


func _ready() -> void:
	_build_gun()
	_build_flash_pool()
	_apply_render_mode()


func setup(combat: PlayerCombat, movement: PlayerMovement, feel: FeelPreset, camera: Camera3D) -> void:
	_combat = combat
	_movement = movement
	_feel = feel
	_camera = camera
	if _combat != null and not _combat.fired.is_connected(_on_combat_fired):
		_combat.fired.connect(_on_combat_fired)
	if _camera != null and render_mode == RenderMode.CAMERA_CHILD:
		# Camera-child path: pull the near plane in so the gun (0.5 m out)
		# never near-clips. SubViewport mode leaves the main camera alone.
		_camera.near = 0.05
	if _weapon == null:
		var ak: WeaponResource = load("res://resources/weapons/ak47.tres") as WeaponResource
		if ak != null:
			set_weapon(ak)
	_apply_render_mode()


func set_weapon(res: WeaponResource) -> void:
	_weapon = res
	if _gun_root == null or res == null:
		return
	_apply_weapon_shape(res)


func set_ads(on: bool) -> void:
	_ads_want = on


func is_ads() -> bool:
	return _ads_blend > 0.5


## Look/aim sensitivity multiplier for the touch/mouse look code:
## the current weapon's ADS multiplier (0.75), falling back to the feel
## preset, then the COBRA default. Returns 1.0 when not ADS.
func get_ads_sensitivity_multiplier() -> float:
	if not _ads_want:
		return 1.0
	if _weapon != null:
		return _weapon.ads_sensitivity_multiplier
	if _feel != null:
		return _feel.ads_sensitivity_multiplier
	return 0.75


## Jeh3no two-phase procedural recoil: kick the target, then recover.
## `amount` is the current weapon's recoil Vector3
## (pitch_kick, yaw_random_range, roll_random_range); it is scaled by the
## feel preset's recoil_scale (COBRA 0.7). Called automatically from the
## combat `fired` signal; the coordinator may also call it directly.
func add_recoil(amount: Vector3) -> void:
	var scale: float = _feel.recoil_scale if _feel != null else 1.0
	_recoil_target += Vector3(
		amount.x * scale,
		randf_range(-amount.y, amount.y) * scale,
		randf_range(-amount.z, amount.z) * scale
	)
	_recoil_target.x = clampf(_recoil_target.x, -RECOIL_MAX_PITCH, RECOIL_MAX_PITCH)


## Show one muzzle-flash quad for a single shot. Called automatically
## from the combat `fired` signal.
func flash() -> void:
	if _flash_pool.is_empty():
		return
	var idx: int = _flash_next
	var quad: MeshInstance3D = _flash_pool[idx]
	_flash_next = (_flash_next + 1) % FLASH_POOL_SIZE
	quad.visible = true
	quad.rotation.z = randf() * TAU
	var s: float = randf_range(0.8, 1.3)
	quad.scale = Vector3(s, s, 1.0)
	_flash_timers[idx] = FLASH_VISIBLE_SECS


## Viewport texture for the main scene to display (SUBVIEWPORT mode only):
## main.gd puts it in a SubViewportContainer. Null in CAMERA_CHILD mode.
func get_viewport_texture() -> Texture2D:
	if _viewport == null:
		return null
	return _viewport.get_texture()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_update_ads_blend(delta)
	_update_fov(delta)
	_update_recoil(delta)
	_update_bob(delta)
	_update_sway(delta)
	_update_flash(delta)
	_update_gun_transform()
	_sync_subviewport_camera()


func _on_combat_fired() -> void:
	if _weapon != null:
		add_recoil(_weapon.recoil)
	flash()


# --- FOV: viewmodel is the final writer (see header split) ---

func _update_ads_blend(delta: float) -> void:
	var rate: float = _feel.ads_fov_lerp_speed if _feel != null else 16.0
	_ads_blend = move_toward(_ads_blend, 1.0 if _ads_want else 0.0, rate * delta)


func _update_fov(delta: float) -> void:
	if _camera == null:
		return
	# Mirror of PlayerMovement._update_fov_and_roll's kick, from the same
	# GameConfig constants and the same movement state.
	var target_kick := 0.0
	if _movement != null:
		if _movement.current_pose == PlayerMovement.Pose.SLIDE:
			target_kick = GameConfig.FOV_KICK_SLIDE_DEG
		elif _movement.is_tac_sprinting:
			target_kick = GameConfig.FOV_KICK_TAC_DEG
		elif _movement.speed > GameConfig.RUN_SPEED * 0.9:
			target_kick = GameConfig.FOV_KICK_SPRINT_DEG
	_fov_kick = move_toward(_fov_kick, target_kick, GameConfig.FOV_KICK_RATE * delta)
	var hip: float = hip_fov_override if hip_fov_override >= 0.0 else (_feel.hip_fov if _feel != null else GameConfig.DEFAULT_FOV)
	var ads: float = _feel.ads_fov if _feel != null else 60.0
	if _weapon != null:
		ads = _weapon.ads_fov
	_camera.fov = lerpf(hip, ads, _ads_blend) + _fov_kick


# --- Recoil: Jeh3no two-phase (target decays, current chases target) ---

func _update_recoil(delta: float) -> void:
	# Exponential damp weights (1 - exp(-speed * delta)): framerate
	# independent and never overshoot, unlike a raw speed * delta lerp
	# weight — a hitch frame (large delta) must never invert the recoil.
	var w_target: float = 1.0 - exp(-RECOIL_BASE_SPEED * delta)
	var w_current: float = 1.0 - exp(-RECOIL_TARGET_SPEED * delta)
	_recoil_target = _recoil_target.lerp(Vector3.ZERO, w_target)
	_recoil_current = _recoil_current.lerp(_recoil_target, w_current)
	if _camera != null:
		# The camera node's own local rotation is the recoil layer; the
		# view_rig above it still owns yaw/pitch/roll from the look code.
		_camera.rotation = _recoil_current


# --- Headbob: ground movement only, zero while ADS or airborne ---

func _update_bob(delta: float) -> void:
	var moving := false
	if _movement != null and _movement.is_on_floor() and not _ads_want:
		moving = _movement.speed > 0.5
	if moving:
		_bob_phase += delta * _movement.speed * 1.4
		var amp: float = BOB_BASE_AMPLITUDE * clampf(_movement.speed / GameConfig.RUN_SPEED, 0.0, 1.3)
		_bob_offset = Vector3(cos(_bob_phase) * amp * 0.6, sin(_bob_phase * 2.0) * amp, 0.0)
	else:
		_bob_offset = _bob_offset.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))


# --- Sway: gun lags behind look input (gdquest angular-velocity pattern) ---

func _update_sway(delta: float) -> void:
	var rig_rot := Vector3.ZERO
	var have_rig := false
	if _movement != null and _movement.view_rig != null:
		rig_rot = _movement.view_rig.rotation
		have_rig = true
	if have_rig:
		var d := Vector2(
			wrapf(rig_rot.y - _prev_rig_rot.y, -PI, PI),
			wrapf(rig_rot.x - _prev_rig_rot.x, -PI, PI)
		)
		_prev_rig_rot = rig_rot
		# Smoothed angular velocity (rad/s).
		_look_vel = _look_vel.lerp(d / delta, 1.0 - exp(-12.0 * delta))
	else:
		_look_vel = _look_vel.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * delta))
	# Amplitude from the feel preset (COBRA shake_scale; COBRA has no
	# separate sway field). ADS damps sway to a quarter.
	var sway_scale: float = _feel.shake_scale if _feel != null else 0.5
	if _ads_want:
		sway_scale *= 0.25
	var target := Vector3(
		clampf(_look_vel.y * 0.02, -0.05, 0.05) * sway_scale,
		clampf(-_look_vel.x * 0.02, -0.05, 0.05) * sway_scale,
		0.0
	)
	_sway_rot = _sway_rot.lerp(target, 1.0 - exp(-10.0 * delta))


func _update_gun_transform() -> void:
	if _gun_root == null:
		return
	_gun_root.position = HIP_POS.lerp(ADS_POS, _ads_blend) + _bob_offset
	_gun_root.rotation = _sway_rot


func _update_flash(delta: float) -> void:
	for i in _flash_pool.size():
		if _flash_timers[i] > 0.0:
			_flash_timers[i] -= delta
			if _flash_timers[i] <= 0.0:
				_flash_pool[i].visible = false


# --- Rendering paths ---

func _apply_render_mode() -> void:
	if _gun_root == null:
		return
	if render_mode == RenderMode.SUBVIEWPORT:
		_build_subviewport()
		if _vp_root != null and _gun_root.get_parent() != _vp_root:
			_gun_root.get_parent().remove_child(_gun_root)
			_vp_root.add_child(_gun_root)
			_gun_root.position = HIP_POS
			_gun_root.rotation = Vector3.ZERO
	else:
		if _gun_root.get_parent() != self:
			_gun_root.get_parent().remove_child(_gun_root)
			add_child(_gun_root)
			_gun_root.position = HIP_POS
			_gun_root.rotation = Vector3.ZERO


func _build_subviewport() -> void:
	if _viewport != null:
		return
	_viewport = SubViewport.new()
	_viewport.name = "ViewmodelViewport"
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var vp_size := Vector2i(1152, 648)
	if is_inside_tree():
		var rect_size: Vector2 = get_viewport().get_visible_rect().size
		if rect_size.x > 0.0 and rect_size.y > 0.0:
			vp_size = Vector2i(rect_size)
	_viewport.size = vp_size
	add_child(_viewport)
	_vp_root = Node3D.new()
	_vp_root.name = "Root"
	_viewport.add_child(_vp_root)
	_vp_camera = Camera3D.new()
	_vp_camera.name = "ViewmodelCamera"
	_vp_camera.current = true
	_vp_camera.near = 0.05
	_vp_camera.fov = GameConfig.DEFAULT_FOV
	_vp_root.add_child(_vp_camera)


func _sync_subviewport_camera() -> void:
	if _viewport == null or _vp_root == null or _vp_camera == null:
		return
	if _camera == null:
		return
	# The viewport root copies the main camera, so the gun (a child of the
	# root at hip/ADS offsets) sits in front of the viewport camera exactly
	# as it would in front of the main camera.
	_vp_root.global_transform = _camera.global_transform
	_vp_camera.fov = _camera.fov


# --- Procedural gun (boxes/cylinders only — no copied art) ---

func _build_gun() -> void:
	_gun_root = Node3D.new()
	_gun_root.name = "GunRoot"
	_gun_root.position = HIP_POS
	add_child(_gun_root)
	var metal := StandardMaterial3D.new()
	# Gunmetal, dark enough to read against the pale ground and sky
	# (round-6 F3: the 0.55 metal rendered as a pale slab that washed
	# out against both — the gun is the object the player stares at
	# for the whole match). Round-2's 0.32 went near-black in shadow
	# because metallic was high; metallic is LOW now (0.25) and a
	# small emission lifts the shadowed faces, so this dark value
	# reads as gunmetal, not a black slab.
	metal.albedo_color = Color(0.28, 0.30, 0.34)
	metal.roughness = 0.5
	metal.metallic = 0.25
	metal.metallic_specular = 0.5
	metal.emission_enabled = true
	metal.emission = Color(0.09, 0.10, 0.11)
	var polymer := StandardMaterial3D.new()
	polymer.albedo_color = Color(0.38, 0.40, 0.44)
	polymer.roughness = 0.9
	polymer.emission_enabled = true
	polymer.emission = Color(0.10, 0.10, 0.11)
	# Dark polymer (round-5 F3): the small parts (trigger, guard, grip,
	# handguard, foregrip, ejection port) use this so they read as
	# separate pieces against the light receiver metal. Defined here
	# (before the handguard) because the handguard uses it.
	var dark_polymer := StandardMaterial3D.new()
	dark_polymer.albedo_color = Color(0.14, 0.14, 0.16)
	dark_polymer.roughness = 0.9
	dark_polymer.emission_enabled = true
	dark_polymer.emission = Color(0.04, 0.04, 0.05)
	# Receiver (kept so set_weapon can shorten it per weapon).
	_receiver_mesh = BoxMesh.new()
	_receiver_mesh.size = Vector3(0.07, 0.09, 0.42)
	var receiver := MeshInstance3D.new()
	receiver.name = "Receiver"
	receiver.mesh = _receiver_mesh
	receiver.material_override = metal
	_gun_root.add_child(receiver)
	# Handguard: ROUND (cylinder), not a box — the box handguard was the
	# most visible "blocky" slab on the gun (Patrick: the character/gun
	# looks blocky). A round handguard reads as a rifle part, not a plank.
	_handguard = MeshInstance3D.new()
	_handguard.name = "Handguard"
	var hg := CylinderMesh.new()
	hg.top_radius = 0.032
	hg.bottom_radius = 0.032
	hg.height = 0.2
	hg.radial_segments = 16
	_handguard.mesh = hg
	_handguard.material_override = dark_polymer
	_handguard.rotation.x = PI / 2.0
	_handguard.position = Vector3(0.0, 0.0, -0.22)
	_gun_root.add_child(_handguard)
	# Round-5 F3: the handguard is now a clear STEP down from the
	# receiver (narrower, shorter, dark polymer vs light metal) so the
	# two read as separate pieces at the hip angle instead of one slab.
	# Foregrip: a short vertical grip under the handguard (dark
	# polymer), angled slightly forward — a visible part on the
	# underside that breaks the flat profile.
	var foregrip := _box(Vector3(0.04, 0.09, 0.05), Vector3(0.0, -0.07, -0.24), dark_polymer)
	foregrip.rotation.x = 0.15
	foregrip.name = "Foregrip"
	_gun_root.add_child(foregrip)
	# Ejection-port slot: a dark recessed box on the LEFT side of the
	# receiver (the face the player sees at the hip angle — the gun
	# sits right of the camera at HIP_POS x +0.30 with zero rotation,
	# so the camera sees the -x face). Round-1 fresh eyes: it was on
	# the RIGHT (+x) face, which faces away from the camera, so the
	# one detail that says "rifle" instead of "plank" could never be
	# seen — and the old comment claimed the opposite.
	var port := _box(Vector3(0.006, 0.03, 0.09), Vector3(-0.036, 0.01, -0.08), dark_polymer)
	port.name = "EjectionPort"
	_gun_root.add_child(port)
	# Barrel (cylinder along -Z) + muzzle at its tip. Thinner (0.014)
	# Round-5 F3: the barrel metal is now DARK (0.25) against the light
	# receiver (0.55) — the old bright barrel (0.65) was barely
	# brighter than the receiver, so the two blended into one slab.
	# A dark barrel reads as a separate piece; the muzzle brake and
	# rings share it, so the far end reads too.
	var barrel_metal := StandardMaterial3D.new()
	barrel_metal.albedo_color = Color(0.25, 0.26, 0.28)
	barrel_metal.roughness = 0.35
	barrel_metal.metallic = 0.35
	barrel_metal.emission_enabled = true
	barrel_metal.emission = Color(0.08, 0.08, 0.09)
	_barrel = MeshInstance3D.new()
	_barrel.name = "Barrel"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.014
	cyl.bottom_radius = 0.014
	cyl.height = 0.24
	cyl.radial_segments = 12
	_barrel.mesh = cyl
	_barrel.material_override = barrel_metal
	_barrel.rotation.x = PI / 2.0
	_barrel.position = Vector3(0.0, 0.015, -0.33)
	_gun_root.add_child(_barrel)
	# Muzzle brake: a slightly wider short cylinder at the barrel tip,
	# so the far end reads as a muzzle, not a cut-off plank.
	_muzzle_brake = MeshInstance3D.new()
	_muzzle_brake.name = "MuzzleBrake"
	var brake := CylinderMesh.new()
	brake.top_radius = 0.022
	brake.bottom_radius = 0.022
	brake.height = 0.05
	brake.radial_segments = 12
	_muzzle_brake.mesh = brake
	_muzzle_brake.material_override = barrel_metal
	_muzzle_brake.rotation.x = PI / 2.0
	_muzzle_brake.position = Vector3(0.0, 0.015, -0.44)
	_gun_root.add_child(_muzzle_brake)
	# Trigger + trigger guard (were missing — the gun had no trigger).
	# Round-3 F4: the small parts use a DARK polymer so they read as
	# separate pieces against the now-light metal — at the hip angle
	# the mid-grey polymer vanished into the receiver. (The material
	# is defined above, before the handguard, which also uses it.)
	var trigger := _box(Vector3(0.012, 0.035, 0.015), Vector3(0.0, -0.06, 0.05), dark_polymer)
	trigger.name = "Trigger"
	_gun_root.add_child(trigger)
	var guard := _box(Vector3(0.05, 0.008, 0.08), Vector3(0.0, -0.085, 0.05), dark_polymer)
	guard.name = "TriggerGuard"
	_gun_root.add_child(guard)
	# Grip, magazine, stock, sights.
	var grip := _box(Vector3(0.05, 0.13, 0.06), Vector3(0.0, -0.09, 0.12), dark_polymer)
	grip.rotation.x = 0.35
	grip.name = "Grip"
	_gun_root.add_child(grip)
	# Round-6 F3: the magazine is dark polymer now, not mid-grey — a
	# clear dark slab under the receiver, so the mag silhouette reads
	# as a separate piece instead of blending into the receiver.
	_magazine = _box(Vector3(0.045, 0.17, 0.08), Vector3(0.0, -0.11, -0.05), dark_polymer)
	_magazine.name = "Magazine"
	_magazine.rotation.x = 0.12
	_gun_root.add_child(_magazine)
	_stock = _box(Vector3(0.06, 0.08, 0.16), Vector3(0.0, -0.005, 0.27), polymer)
	_stock.name = "Stock"
	_gun_root.add_child(_stock)
	# Top rail (round-3 F4): a thin bright bar along the receiver top —
	# an edge highlight that separates the receiver from the handguard
	# and gives the gun a readable spine at the hip angle.
	var rail := _box(Vector3(0.025, 0.015, 0.40), Vector3(0.0, 0.052, -0.02), barrel_metal)
	rail.name = "TopRail"
	_gun_root.add_child(rail)
	# Muzzle-brake rings (round-3 F4): two thin rings around the brake
	# so the far end reads as a brake with slots, not a plain cylinder.
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.name = "BrakeRing%d" % i
		var rcyl := CylinderMesh.new()
		rcyl.top_radius = 0.025
		rcyl.bottom_radius = 0.025
		rcyl.height = 0.008
		rcyl.radial_segments = 12
		ring.mesh = rcyl
		ring.material_override = barrel_metal
		ring.rotation.x = PI / 2.0
		ring.position = Vector3(0.0, 0.015, -0.425 - float(i) * 0.02)
		_gun_root.add_child(ring)
	# Front sight: lowered to y=0.055 so its base touches the barrel
	# top (was 0.07 — it floated 0.012 above the barrel and read as a
	# stray post, Pass 2 answer minor 3).
	var front_sight := _box(Vector3(0.012, 0.05, 0.012), Vector3(0.0, 0.055, -0.36), metal)
	front_sight.name = "FrontSight"
	_gun_root.add_child(front_sight)
	var rear_sight := _box(Vector3(0.05, 0.03, 0.02), Vector3(0.0, 0.06, 0.12), metal)
	rear_sight.name = "RearSight"
	_gun_root.add_child(rear_sight)
	muzzle = Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0.0, 0.015, -0.46)
	_gun_root.add_child(muzzle)


func _apply_weapon_shape(res: WeaponResource) -> void:
	# Placeholder proportions per weapon (a proper per-weapon mesh rebuild
	# is a later pass). AK: long barrel, long tilted mag, stock. MP5:
	# shorter barrel/mag, stock. Glock: pistol — no stock/handguard,
	# short barrel and mag.
	var barrel_len := 0.24
	var mag_len := 0.17
	var show_stock := true
	var show_handguard := true
	match res.weapon_id:
		WeaponDefs.WeaponKind.MP5:
			barrel_len = 0.16
			mag_len = 0.13
		WeaponDefs.WeaponKind.GLOCK:
			barrel_len = 0.10
			mag_len = 0.11
			show_stock = false
			show_handguard = false
	(_barrel.mesh as CylinderMesh).height = barrel_len
	_barrel.position = Vector3(0.0, 0.015, -(0.21 + barrel_len / 2.0))
	# The muzzle brake follows the barrel tip (per weapon).
	if _muzzle_brake != null:
		_muzzle_brake.position = Vector3(0.0, 0.015, -(0.21 + barrel_len) + 0.01)
	(_magazine.mesh as BoxMesh).size = Vector3(0.045, mag_len, 0.08)
	_magazine.position = Vector3(0.0, -(0.03 + mag_len / 2.0), -0.05)
	_stock.visible = show_stock
	_handguard.visible = show_handguard
	if muzzle != null:
		muzzle.position = Vector3(0.0, 0.015, -(0.21 + barrel_len) - 0.02)


func _build_flash_pool() -> void:
	if muzzle == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.15)
	mat.emission_energy_multiplier = 2.5
	for i in FLASH_POOL_SIZE:
		var quad := MeshInstance3D.new()
		quad.name = "Flash%d" % i
		var qm := QuadMesh.new()
		qm.size = Vector2(0.16, 0.16)
		quad.mesh = qm
		quad.material_override = mat
		quad.position = Vector3(0.0, 0.0, -0.02)
		quad.visible = false
		muzzle.add_child(quad)
		_flash_pool.append(quad)
		_flash_timers.append(0.0)


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	return mi
