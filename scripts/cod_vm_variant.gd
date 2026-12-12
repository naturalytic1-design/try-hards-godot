## CoD VM variant (Patrick 2026-12-12): separate side-render variant.
## Replaces TryHardsViewmodel node; same interface combat/main use.
## Tree: CanvasLayer(5) > SubViewportContainer(full rect, stretch,
## mouse ignore) > SubViewport(transparent, always, input local false)
## > ViewModelCamera(FOV52, near .01, layer2 only) > ViewModelPivot
## (viewmodel_controller.gd) > AK74U rig (layer2, shadows off).
## Main camera cull mask excludes layer 2. No crosshair in ADS.
class_name CodVmVariant
extends Node3D

const AK_PATH := "res://assets/viewmodel/ak74u-viewmodel.glb"
const RIG_OFFSET := Vector3(-0.095, -1.42, 0.0) # rig authored y~1.45

var muzzle: Node3D
var eject_port: Marker3D
var tuned_resources: Dictionary = {}
var hip_fov_override := -1.0

var _combat: PlayerCombat
var _movement: PlayerMovement
var _camera: Camera3D
var _pivot: ViewmodelController
var _container: SubViewportContainer
var _player: AnimationPlayer
var _prev_yaw := 0.0
var _prev_pitch := 0.0
var _crosshair: Control
var _ads := false

func setup(combat: PlayerCombat, movement: PlayerMovement, _feel: Resource, camera: Camera3D) -> void:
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
		_combat.weapon_changed.connect(func(_k): _play("DRAW"))
	_play("DRAW")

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
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	_container.add_child(vp)
	var vm_cam := Camera3D.new()
	vm_cam.name = "ViewModelCamera"
	vm_cam.fov = 52.0
	vm_cam.near = 0.01
	vm_cam.cull_mask = 2
	vm_cam.current = true
	vp.add_child(vm_cam)
	# fill light so hands read (layer 2 only via light cull mask)
	var fill := OmniLight3D.new()
	fill.light_energy = 0.55
	fill.omni_range = 1.6
	fill.position = Vector3(0, 0.12, -0.45)
	fill.light_cull_mask = 2
	vm_cam.add_child(fill)
	_pivot = ViewmodelController.new()
	_pivot.name = "ViewModelPivot"
	_pivot.main_camera = _camera
	_pivot.player_body = _movement
	vm_cam.add_child(_pivot)
	var rig := TryHardsViewmodel.load_glb_scene(AK_PATH)
	if rig == null:
		push_error("[CodVM] AK74U rig failed to load")
		return
	rig.name = "WeaponAndArmsRig"
	rig.position = RIG_OFFSET
	_pivot.add_child(rig)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.layers = 2
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Diagnostic attachment points (Patrick 2026-12-12): right-hand
	# BoneAttachment3D + WeaponGripOffset, left foregrip marker. The AK
	# rig is ONE skin (hands+gun authored together) so the gun is NOT
	# reparented to the hand and no SkeletonIK3D is layered on — that
	# separation was exactly what twisted our old two-rig viewmodel.
	var skel := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel:
		var ba := BoneAttachment3D.new()
		ba.name = "RightHandAttachment"
		ba.bone_name = "mixamorig7:RightHand_023"
		skel.add_child(ba)
		var grip := Node3D.new()
		grip.name = "WeaponGripOffset"
		ba.add_child(grip)
		var ba2 := BoneAttachment3D.new()
		ba2.name = "ForegripMarker"
		ba2.bone_name = "mixamorig7:LeftHand_05"
		skel.add_child(ba2)
	_player = rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player:
		_player.animation_finished.connect(func(a):
			if a in ["SHOOT", "DRAW", "RELOAD1", "RELOAD2", "INSPEC"]:
				_play("IDLE"))

func _play(clip: String, speed := 1.0) -> void:
	if _player and _player.has_animation(clip):
		_player.play(clip, -1.0, speed)
		_player.seek(0.0, true)

func _process(delta: float) -> void:
	if _container:
		_container.visible = visible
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
		_pivot.update_viewmodel(delta, look_delta, _movement.move_input, _ads, _movement.is_on_floor())
		look_delta = Vector2.ZERO # reset after pass (spec)
	# no crosshair in ADS (iron sight aims)
	if _crosshair == null:
		_crosshair = get_tree().root.find_child("Crosshair", true, false) as Control
	if _crosshair:
		_crosshair.visible = not _ads

func _on_fired() -> void:
	_play("SHOOT")
	if _pivot:
		_pivot.add_recoil_impulse(
			Vector3(randf_range(-0.004, 0.004), 0.003, 0.025),
			Vector3(2.2, randf_range(-1.1, 1.1), randf_range(-1.5, 1.5)))

func set_ads(on: bool) -> void:
	_ads = on
	if _pivot:
		_pivot.set_aiming(on)

func is_ads() -> bool:
	return _ads

func play_reload(duration: float) -> void:
	_play("RELOAD1", 2.23 / maxf(duration, 0.1))

func play_reload_full(duration: float = -1.0) -> void:
	_play("RELOAD2", 3.47 / maxf(duration, 0.1))

func play_inspect() -> float:
	_play("INSPEC")
	return 4.63

func cancel_inspect() -> void:
	_play("IDLE")

func set_weapon(_res: Resource) -> void:
	_play("DRAW")

func get_ads_sensitivity_multiplier() -> float:
	return 0.75

## Garbaj 13-state -> StanceState (on transitions; polled each frame,
## set_stance is cheap and blend handles smoothing).
func _map_stance() -> ViewmodelController.StanceState:
	if _movement == null:
		return ViewmodelController.StanceState.IDLE_WALK
	match _movement.state:
		PlayerMovement.State.SPRINT:
			return ViewmodelController.StanceState.SPRINT
		PlayerMovement.State.TAC_SPRINT:
			return ViewmodelController.StanceState.TAC_SPRINT
		PlayerMovement.State.SLIDE:
			return ViewmodelController.StanceState.SLIDE
		PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
			return ViewmodelController.StanceState.CROUCH
		PlayerMovement.State.PRONE:
			return ViewmodelController.StanceState.PRONE
		_:
			return ViewmodelController.StanceState.IDLE_WALK
