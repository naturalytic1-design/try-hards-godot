## LobbyStage — the lobby character stage (Patrick 2026-12-17 redo:
## "a lobby doesn't have a map"). Real 3D character centre stage in
## its own SubViewport world: studio backdrop, podium, rim light,
## idle animation, holding the loadout primary. Drag to rotate.
## No map, no BG picture. MSAA/scaling/screen-AA stay OFF (black-
## screen lesson; FXAA is a Compatibility no-op). Lighting is baked-
## style: shadowless lights + a fake contact blob, no shadow map.
class_name LobbyStage
extends SubViewportContainer

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"
const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")

var _viewport: SubViewport
var _body: Node3D
var _anim: CharacterAnimation
var _world_model: WorldModel
var _weapon_id := ""
var _yaw := 0.35
var _dragging := false
var _built := false

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _build() -> void:
	if _built:
		return
	_built = true
	_viewport = SubViewport.new()
	_viewport.name = "LobbyViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED # explicit: no AA path on the transparent lobby viewport
	_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_viewport.scaling_3d_scale = 1.0
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE # lobby must not render behind gameplay
	add_child(_viewport)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Warm neutral to match the late-afternoon arena sky
	# (visual3-sky); the old blue-grey read as a different game.
	env.ambient_light_color = Color(0.74, 0.69, 0.62)
	env.ambient_light_energy = 0.52
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	_viewport.add_child(we)

	# Key light front-left, orange rim from behind-right, cool fill.
	# All shadowless: the key used to cast the game's only realtime
	# shadow map (PSSM default, 2048 atlas) for a menu turntable —
	# the contact blob on the podium grounds the character instead,
	# same baked-lighting language as the arena/blob shadows.
	_add_light(Vector3(-42, -32, 0), Color(1.0, 0.90, 0.78), 1.65) # warm key, arena sun family
	_add_light(Vector3(-18, 145, 0), Color(1.0, 0.42, 0.10), 0.70) # rim kept under 0.9: that blew the lobby gun pink-white
	_add_light(Vector3(-25, 55, 0), Color(0.55, 0.70, 1.0), 0.70)
	_add_light(Vector3(-12, 8, 0), Color(0.92, 0.95, 1.0), 0.45) # camera fill: face/gun read

	# Podium: dark disc + emissive orange ring (studio, not a map).
	var podium := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.58
	cyl.bottom_radius = 0.66
	cyl.height = 0.09
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.055, 0.065, 0.085)
	pm.metallic = 0.35
	pm.roughness = 0.5
	cyl.material = pm
	podium.mesh = cyl
	podium.position.y = -0.045
	_viewport.add_child(podium)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.545
	torus.outer_radius = 0.585
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.30, 0.0)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.30, 0.0)
	rm.emission_energy_multiplier = 1.0
	torus.material = rm
	ring.mesh = torus
	ring.position.y = 0.005
	_viewport.add_child(ring)
	# Fake contact shadow under the character (replaces the key
	# light's realtime shadow map; podium top is y=0).
	var blob := MeshInstance3D.new()
	blob.name = "ContactBlob"
	var blob_plane := PlaneMesh.new()
	blob_plane.size = Vector2(0.95, 0.95)
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_mat.albedo_color = Color(0, 0, 0, 0.38)
	blob_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	blob_plane.material = blob_mat
	blob.mesh = blob_plane
	blob.position.y = 0.012
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(blob)

	# Halo ring behind the operator (CoD operator-plate read):
	# thin emissive torus, static — the character sways inside it.
	var halo := MeshInstance3D.new()
	halo.name = "OperatorHalo"
	var halo_torus := TorusMesh.new()
	halo_torus.inner_radius = 0.765
	halo_torus.outer_radius = 0.775
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(1.0, 0.30, 0.0)
	hm.emission_enabled = true
	hm.emission = Color(1.0, 0.30, 0.0)
	hm.emission_energy_multiplier = 0.30
	halo_torus.material = hm
	halo.mesh = halo_torus
	halo.position = Vector3(0, 1.00, 0.72)
	halo.visible = false # twin lobby: no halo ring in reference
	halo.rotation_degrees = Vector3(90, 0, 0)
	_viewport.add_child(halo)

	# Character: real rig + idle + outfit + loadout gun in hands.
	_body = Node3D.new()
	_body.name = "LobbyCharacter"
	_body.rotation.y = _yaw
	_viewport.add_child(_body)
	_anim = CharacterAnimation.new()
	_anim.name = "CharacterAnimation"
	_body.add_child(_anim)
	var rig_scene: PackedScene = load(RIG_PATH)
	var extra := SharedAnimLibraries.shared_library("extra")
	_anim.setup(rig_scene, extra, null)
	var rig: Node = _anim.get_child(0)
	if rig is Node3D:
		(rig as Node3D).rotation.y = PI # UAL faces +Z, body faces -Z
	_world_model = WorldModel.new()
	_world_model.name = "WorldModel"
	_body.add_child(_world_model)
	_world_model.setup(_anim, _body, null, false)
	if _weapon_id != "":
		_world_model.set_weapon_id(_weapon_id)

	var cam := Camera3D.new()
	cam.name = "LobbyCamera"
	cam.fov = 30.0
	cam.position = Vector3(0, 1.36, -3.02) # character faces -Z
	cam.current = true
	_viewport.add_child(cam)
	cam.look_at(Vector3(0, 1.00, 0), Vector3.UP)

func _add_light(rot_deg: Vector3, color: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = rot_deg
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = false # baked-style lobby: no realtime shadow map
	_viewport.add_child(l)

## Loadout primary in the character's hands; call on lobby rebuild.
func set_weapon(gun_id: String) -> void:
	_weapon_id = gun_id
	if _world_model != null and gun_id != "":
		_world_model.set_weapon_id(gun_id)

func character_visible() -> bool:
	return _body != null and _body.visible

func _process(_delta: float) -> void:
	if _anim != null and visible:
		_anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	if _body != null and not _dragging:
		# Slow turntable sway, settles back toward the hero angle.
		_yaw = lerpf(_yaw, 0.35 + sin(Time.get_ticks_msec() / 2400.0) * 0.10, 0.02)
		_body.rotation.y = _yaw

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_dragging = (event as InputEventScreenTouch).pressed
	elif event is InputEventScreenDrag and _dragging:
		_yaw += (event as InputEventScreenDrag).relative.x * 0.012
		if _body != null:
			_body.rotation.y = _yaw
	elif event is InputEventMouseButton:
		_dragging = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _dragging:
		_yaw += (event as InputEventMouseMotion).relative.x * 0.012
		if _body != null:
			_body.rotation.y = _yaw
