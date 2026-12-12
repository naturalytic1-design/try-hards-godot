## ChafmereMain — Try Hards Chafmere variant (Patrick order
## 2026-12-12): chafmere/Godot4-FPS-Template code/systems
## (Chaff Games, MIT — Player_Controller/) REPLACE our player /
## weapon / movement code; OUR assets stay inside it: neon map
## (neosearch CC-BY, ArenaNeon), CAR-15 (hungdo CC-BY) held by
## OUR DJMaesen CC-BY arms/hands (TryHardsFpvBsRig, Phase 4
## Blender poses/IK), our audio, our touch icons/layout.
## Kenney Blaster Kit example models are NOT shipped (licence not
## stated in template files) — replaced by the CAR-15 + hands rig.
## Modes (menu): TRAINING solo vs patrol target dummies; HOST/JOIN
## LAN WiFi multiplayer (variant/net_lan.gd, ENet 7777, discovery
## broadcast 7778, room code = encoded host IP). Chafmere core
## (controller, weapon state machine, projectile) runs unmodified;
## everything in variant/ is integration around it.
extends Node3D

const PlayerScript := preload(
	"res://Player_Controller/scripts/Player_Character/player_character.gd")
const HudScript := preload(
	"res://Player_Controller/scripts/Player_Character/HUD.gd")
const WsmScript := preload(
	"res://Player_Controller/scripts/Weapon_State_Machine/Weapon_State_Machine.gd")
## Hip framing from Phase 4 (scripts/viewmodel.gd), tightened for
## this variant's plain camera (no viewmodel-FOV shader). ADS pose
## solved empirically on rendered captures: front sight post on the
## crosshair (out/chafmere/ads.png). The previous ADS pose left the
## gun low-right with the sight off-centre.
const HIP_POS := Vector3(0.10, -0.10, -0.38)
const HIP_ROT := Vector3(0.40, 0.16, 0.14)
const ADS_POS := Vector3(-0.01, -0.07, -0.45)
const MAX_HP := 100.0
const RESPAWN_SECS := 2.5

enum Mode { MENU, TRAINING, LAN }

var player: CharacterBody3D
var camera: Camera3D
var rig: TryHardsFpvBsRig
var rig_root: Node3D # pose node (hip/ADS tween target)
var wsm: Node3D
var weapon_anim: AnimationPlayer
var net: ChafmereNet
var menu: ChafmereMenu
var touch: ChafmereTouchControls

var _mode: int = Mode.MENU
var _ads := false
var _ads_blend := 0.0
var _shot_audio: AudioStreamPlayer
var _reload_audio: AudioStreamPlayer
var _targets: Array[TargetDummy] = []
var _score := 0
var _local_hp := MAX_HP
var _local_dead := false
var _avatars: Dictionary = {} # peer_id -> ChafmereRemotePlayer
var _hp_by_peer: Dictionary = {} # host only
var _dead_by_peer: Dictionary = {} # host only
var _sync_timer := 0.0
var _health_label: Label
var _score_label: Label
var _banner_label: Label
var _killfeed_label: Label
var _death_label: Label
var _test_role := ""
var _test_t := 0.0
var _test_stage := 0
var _test_remote_start := Vector3.INF
var _test_remote_moved := 0.0

func _ready() -> void:
	_ensure_input_actions()
	_build_environment()
	ArenaNeon.build_arena(self)
	_build_targets()
	_build_player()
	_build_touch()
	_build_net()
	_build_menu()
	_set_playing(false)
	_set_targets_active(false)
	print("[ChafmereMain] ready rig_active=", rig.active)
	_handle_args()

func _handle_args() -> void:
	# Test/capture entry points: --training, --host, --join=IP,
	# --net-test-host, --net-test-client (loopback LAN proof).
	for arg in OS.get_cmdline_user_args():
		if arg == "--training":
			start_training()
		elif arg == "--host":
			_on_host_pressed()
		elif arg.begins_with("--join="):
			_on_join_ip(arg.trim_prefix("--join="))
		elif arg == "--net-test-host":
			_test_role = "host"
			_on_host_pressed()
		elif arg.begins_with("--capture"):
			_run_capture(arg.trim_prefix("--capture=").trim_prefix("--capture"))
		elif arg == "--net-test-client":
			_test_role = "client"
			_on_join_ip("127.0.0.1")

func _ensure_input_actions() -> void:
	# Chafmere input actions (its project.godot), created at runtime
	# so our project.godot input map stays untouched on this branch.
	var keys := {
		"left": KEY_A, "right": KEY_D, "up": KEY_W, "down": KEY_S,
		"Reload": KEY_R, "Drop_Weapon": KEY_G, "Melee": KEY_F,
		"crouch": KEY_C, "lean_left": KEY_Q, "lean_right": KEY_E,
		"sprint": KEY_SHIFT, "walk": KEY_CTRL,
	}
	for action in keys.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = keys[action]
		InputMap.action_add_event(action, ev)
	var mouse := {"Shoot": MOUSE_BUTTON_LEFT,
		"Secondary_Fire": MOUSE_BUTTON_RIGHT,
		"WeaponUp": MOUSE_BUTTON_WHEEL_UP,
		"WeaponDown": MOUSE_BUTTON_WHEEL_DOWN}
	for action in mouse.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var ev := InputEventMouseButton.new()
		ev.button_index = mouse[action]
		InputMap.action_add_event(action, ev)

func _build_environment() -> void:
	# Same environment as the main game (scripts/main.gd): procedural
	# sky + sky ambient. The variant previously used a dark blue
	# background + blue ambient + a SECOND sun on top of ArenaNeon's
	# sun, which rendered the glossy neon-blue map as flat solid blue.
	# ArenaNeon already adds the one warm sun; do not add another.
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.55, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.6)
	sky_mat.ground_bottom_color = Color(0.2, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.55)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	we.environment = env
	add_child(we)

func _build_targets() -> void:
	var spots := [Vector3(0, 0, -8), Vector3(-8, 0, -4), Vector3(8, 0, -4),
		Vector3(-14, 0, 4), Vector3(14, 0, 4), Vector3(-6, 0, 6)]
	for i in spots.size():
		var t := TargetDummy.new()
		t.position = spots[i]
		t.patrol_axis = Vector3.RIGHT if i % 2 == 0 else Vector3.FORWARD
		t.killed.connect(_on_dummy_killed)
		add_child(t)
		_targets.append(t)

func _set_targets_active(active: bool) -> void:
	for t in _targets:
		t.visible = active
		t.set_process(active)
		t.collision_layer = 1 if active else 0

func _on_dummy_killed(_dummy: TargetDummy) -> void:
	_score += 1
	_update_score_label()
	_killfeed_label.text = "Dummy down!  Score %d" % _score

func _spawn_pose(index: int) -> Array:
	var spawns := ArenaNeon.get_spawn_points()
	var yaws := ArenaNeon.get_spawn_yaws()
	var i := index % spawns.size()
	return [spawns[i] + Vector3.UP * 0.2, yaws[i]]

func _teleport_local(index: int) -> void:
	var pose := _spawn_pose(index)
	player.global_position = pose[0]
	player.velocity = Vector3.ZERO
	# chafmere camera_look applies rotation.y = -camera_rotation.x,
	# so seed camera_rotation with the negated yaw or the first look
	# input flips the player 180 degrees from the spawn facing.
	player.set("camera_rotation", Vector2(-float(pose[1]), 0.0))
	player.rotation = Vector3(0.0, float(pose[1]), 0.0)
	var cam_pivot := player.get_node("Camera") as Node3D
	cam_pivot.rotation = Vector3.ZERO

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player_Character"
	player.set_script(PlayerScript)
	# Collision capsule (chafmere body). Layer 2 so the hitscan ray
	# mask still sees world/avatars (layer 1) without self-hits.
	player.collision_layer = 2
	player.collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	player.add_child(col)
	# Camera chain: Camera -> LeanPivot -> MainCamera (chafmere).
	var cam_pivot := Node3D.new()
	cam_pivot.name = "Camera"
	cam_pivot.unique_name_in_owner = true
	cam_pivot.position.y = 1.62
	player.add_child(cam_pivot)
	var lean := Node3D.new()
	lean.name = "LeanPivot"
	cam_pivot.add_child(lean)
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 72.0
	camera.near = 0.01
	lean.add_child(camera)
	# Weapons manager (chafmere state machine) under the camera.
	wsm = Node3D.new()
	wsm.name = "Weapons_Manager"
	wsm.set_script(WsmScript)
	camera.add_child(wsm)
	var models := Node3D.new()
	models.name = "Weapons_Models"
	wsm.add_child(models)
	# OUR hands + CAR-15 inside chafmere's weapon rig. Pose node
	# (hip/ADS) -> anim node (weapon clip offsets) -> rig, so a
	# shoot/reload clip can never drag the gun out of ADS back to
	# the hip position (the old absolute-position clips did).
	rig_root = Node3D.new()
	rig_root.name = "TryHardsHandsCar15"
	rig_root.position = HIP_POS
	rig_root.basis = Basis.from_euler(HIP_ROT, EULER_ORDER_YXZ)
	models.add_child(rig_root)
	var anim_node := Node3D.new()
	anim_node.name = "TryHardsAnim"
	rig_root.add_child(anim_node)
	rig = TryHardsFpvBsRig.new()
	anim_node.add_child(rig)
	weapon_anim = AnimationPlayer.new()
	weapon_anim.name = "AnimationPlayer"
	models.add_child(weapon_anim)
	weapon_anim.add_animation_library("", _weapon_library())
	var bullet_point := Marker3D.new()
	bullet_point.name = "BulletPoint"
	bullet_point.unique_name_in_owner = true
	bullet_point.position = Vector3(0, 0, -0.6)
	wsm.add_child(bullet_point)
	var melee := ShapeCast3D.new()
	melee.name = "Melee_Hitbox"
	var ms := SphereShape3D.new()
	ms.radius = 0.4
	melee.shape = ms
	melee.target_position = Vector3(0, 0, -1.2)
	wsm.add_child(melee)
	# HUD (chafmere HUD.gd node contract) + our labels.
	var canvas := CanvasLayer.new()
	canvas.name = "CanvasLayer"
	canvas.set_script(HudScript)
	player.add_child(canvas)
	_build_hud_nodes(canvas)
	# Timers + collision shapecasts chafmere exports expect.
	var sprint_timer := Timer.new()
	sprint_timer.name = "SprintTimer"
	sprint_timer.one_shot = true
	player.add_child(sprint_timer)
	sprint_timer.timeout.connect(player._on_sprint_timer_timeout)
	var coyote := Timer.new()
	coyote.name = "CoyoteTimer"
	coyote.one_shot = true
	player.add_child(coyote)
	coyote.timeout.connect(player._on_coyote_timer_timeout)
	var crouch_cast := _shapecast(Vector3(0, 1.0, 0), Vector3(0, 0.6, 0))
	player.add_child(crouch_cast)
	var lean_l := _shapecast(Vector3(-0.4, 1.4, 0), Vector3(-0.5, 0, 0))
	player.add_child(lean_l)
	var lean_r := _shapecast(Vector3(0.4, 1.4, 0), Vector3(0.5, 0, 0))
	player.add_child(lean_r)
	# Character AnimationTree: crouch/lean blends (original anims).
	var char_anim := AnimationPlayer.new()
	char_anim.name = "CharacterAnimationPlayer"
	player.add_child(char_anim)
	char_anim.add_animation_library("", _character_library())
	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = _blend_tree()
	tree.anim_player = NodePath("../CharacterAnimationPlayer")
	player.add_child(tree)
	# Wire chafmere exports.
	player.set("main_camera", camera)
	player.set("animation_tree", tree)
	player.set("crouch_collision", crouch_cast)
	player.set("left_lean_collision", lean_l)
	player.set("right_lean_collision", lean_r)
	player.set("sprint_timer", sprint_timer)
	player.set("coyote_timer", coyote)
	# Weapon resource: our CAR-15 stats on chafmere's resource.
	var slot := WeaponSlot.new()
	slot.weapon = _car15_resource()
	slot.current_ammo = 30
	slot.reserve_ammo = 120
	wsm.set("animation_player", weapon_anim)
	wsm.set("melee_hitbox", melee)
	wsm.set("max_weapons", 2)
	var stack: Array[WeaponSlot] = [slot]
	wsm.set("weapon_stack", stack)
	# Unique-name owners for chafmere %Camera / %BulletPoint lookups.
	cam_pivot.owner = player
	wsm.owner = player
	bullet_point.owner = player
	add_child(player)
	camera.current = true
	_teleport_local(6) # south-mid neon spawn, facing centre
	# HUD signal wiring (chafmere names) after ready cascade, then
	# re-emit initial state so labels populate.
	wsm.weapon_changed.connect(canvas._on_weapons_manager_weapon_changed)
	wsm.update_ammo.connect(canvas._on_weapons_manager_update_ammo)
	wsm.update_weapon_stack.connect(
		canvas._on_weapons_manager_update_weapon_stack)
	wsm.add_signal_to_hud.connect(
		canvas._on_weapons_manager_add_signal_to_hud)
	wsm.connect_weapon_to_hud.connect(
		canvas._on_weapons_manager_connect_weapon_to_hud)
	wsm.hit_successfull.connect(canvas._on_weapons_manager_hit_successfull)
	weapon_anim.animation_started.connect(_on_weapon_anim_started)
	# wsm._ready already called enter() (stack was set before
	# add_child); calling it again queues a second pick_up clip
	# that blocks firing until it finishes.
	wsm.update_weapon_stack.emit(wsm.weapon_stack)
	# Our audio.
	_shot_audio = _audio("res://audio/shot.ogg")
	_reload_audio = _audio("res://audio/reload.ogg")
	rig.play_clip("draw")

func _audio(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	add_child(p)
	return p

func _shapecast(pos: Vector3, target: Vector3) -> ShapeCast3D:
	var s := ShapeCast3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	s.shape = shape
	s.position = pos
	s.target_position = target
	s.enabled = true
	s.collision_mask = 1
	return s

func _build_hud_nodes(canvas: CanvasLayer) -> void:
	var overlay := TextureRect.new()
	overlay.name = "Overlay"
	overlay.visible = false
	canvas.add_child(overlay)
	var debug := VBoxContainer.new()
	debug.name = "debug_hud"
	canvas.add_child(debug)
	var names := [["CurrentWeapon", "CAR-15"], ["CurrentAmmo", "30 / 120"],
		["WeaponStack", "CAR-15"]]
	for i in names.size():
		var h := HBoxContainer.new()
		h.name = "HBoxContainer" if i == 0 else "HBoxContainer%d" % (i + 1)
		debug.add_child(h)
		var label := Label.new()
		label.name = names[i][0]
		label.text = names[i][1]
		label.add_theme_font_size_override("font_size", 36)
		h.add_child(label)
	var hit := Label.new()
	hit.name = "HitSight"
	hit.text = "X"
	hit.add_theme_font_size_override("font_size", 44)
	hit.set_anchors_preset(Control.PRESET_CENTER)
	hit.visible = false
	canvas.add_child(hit)
	var hit_timer := Timer.new()
	hit_timer.name = "HitSightTimer"
	hit_timer.wait_time = 0.25
	hit_timer.one_shot = true
	hit.add_child(hit_timer)
	hit_timer.timeout.connect(canvas._on_hit_sight_timer_timeout)
	# Crosshair drawn at the exact viewport centre.
	var cross := Control.new()
	cross.name = "Crosshair"
	cross.set_anchors_preset(Control.PRESET_FULL_RECT)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(func() -> void:
		var c := cross.size * 0.5
		var col := Color(1, 1, 1, 0.9)
		cross.draw_line(c + Vector2(-18, 0), c + Vector2(-6, 0), col, 3.0)
		cross.draw_line(c + Vector2(6, 0), c + Vector2(18, 0), col, 3.0)
		cross.draw_line(c + Vector2(0, -18), c + Vector2(0, -6), col, 3.0)
		cross.draw_line(c + Vector2(0, 6), c + Vector2(0, 18), col, 3.0)
		cross.draw_circle(c, 2.5, col))
	canvas.add_child(cross)
	var sprint := HSlider.new()
	sprint.name = "SprintBar"
	sprint.min_value = 0
	sprint.max_value = 100
	sprint.value = 100
	sprint.custom_minimum_size = Vector2(300, 24)
	sprint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	sprint.position = Vector2(40, -60)
	canvas.add_child(sprint)
	_health_label = _hud_label(canvas, "HealthLabel", "HP 100",
		Control.PRESET_BOTTOM_LEFT, Vector2(40, -130), 44)
	_score_label = _hud_label(canvas, "ScoreLabel", "",
		Control.PRESET_TOP_RIGHT, Vector2(-420, 24), 36)
	_banner_label = _hud_label(canvas, "BannerLabel", "",
		Control.PRESET_CENTER_TOP, Vector2(-500, 18), 32)
	_banner_label.custom_minimum_size = Vector2(1000, 50)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_killfeed_label = _hud_label(canvas, "KillfeedLabel", "",
		Control.PRESET_CENTER_TOP, Vector2(-500, 120), 36)
	_killfeed_label.custom_minimum_size = Vector2(1000, 50)
	_killfeed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_label = _hud_label(canvas, "DeathLabel", "",
		Control.PRESET_CENTER, Vector2(-400, -60), 64)
	_death_label.custom_minimum_size = Vector2(800, 120)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_label.visible = false

func _hud_label(canvas: CanvasLayer, node_name: String, text: String,
		preset: Control.LayoutPreset, pos: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.set_anchors_preset(preset)
	label.position = pos
	canvas.add_child(label)
	return label

func _update_score_label() -> void:
	if _mode == Mode.TRAINING:
		_score_label.text = "Dummies down: %d" % _score
	elif _mode == Mode.LAN:
		_score_label.text = "Kills: %d" % _score

func _car15_resource() -> ChafmereWeaponResource:
	var w := ChafmereWeaponResource.new()
	w.weapon_name = "CAR-15"
	w.pick_up_animation = "pick_up"
	w.shoot_animation = "shoot"
	w.reload_animation = "reload"
	w.change_animation = "change"
	w.drop_animation = "change"
	w.out_of_ammo_animation = "reload"
	w.melee_animation = "melee"
	w.has_ammo = true
	w.magazine = 30
	w.max_ammo = 240
	w.damage = 34
	w.melee_damage = 55.0
	w.auto_fire = true
	w.fire_range = 200
	w.can_be_dropped = false
	w.weapon_spray = load(
		"res://Player_Controller/Spawnable_Objects/SprayProfiles/spray_profile_1.tscn")
	w.projectile_to_load = load(
		"res://Player_Controller/Spawnable_Objects/Projectiles_To_Load/basic_hitscan_projectile.tscn")
	return w

func _weapon_library() -> AnimationLibrary:
	# Original rig-offset motions (zero-based, under the pose node);
	# the hands rig plays its Phase 4 clips in sync.
	var lib := AnimationLibrary.new()
	lib.add_animation("pick_up", _rig_anim(0.6,
		[Vector3(0, -0.22, 0.12), Vector3.ZERO]))
	lib.add_animation("shoot", _rig_anim(0.11,
		[Vector3.ZERO, Vector3(0, 0.012, 0.03), Vector3.ZERO]))
	lib.add_animation("reload", _rig_anim(2.3,
		[Vector3.ZERO, Vector3(0, -0.05, 0.05), Vector3.ZERO]))
	lib.add_animation("change", _rig_anim(0.4,
		[Vector3.ZERO, Vector3(0, -0.25, 0.1)]))
	lib.add_animation("melee", _rig_anim(0.5,
		[Vector3.ZERO, Vector3(0, 0.05, -0.25), Vector3.ZERO]))
	return lib

func _rig_anim(length: float, positions: Array) -> Animation:
	var a := Animation.new()
	a.length = length
	var track := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(track, NodePath("TryHardsHandsCar15/TryHardsAnim"))
	for i in positions.size():
		var t := length * float(i) / float(maxi(positions.size() - 1, 1))
		a.position_track_insert_key(track, t, positions[i])
	return a

func _character_library() -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	lib.add_animation("stand", _cam_anim(Vector3(0, 1.62, 0), 0.0, true))
	lib.add_animation("crouch", _cam_anim(Vector3(0, 1.05, 0), 0.0, true))
	lib.add_animation("lean_left", _cam_anim(Vector3(-0.45, 0, 0), 0.28, false))
	lib.add_animation("lean_right", _cam_anim(Vector3(0.45, 0, 0), -0.28, false))
	lib.add_animation("lean_reset", _cam_anim(Vector3.ZERO, 0.0, false))
	return lib

func _cam_anim(pos: Vector3, roll: float, absolute: bool) -> Animation:
	var a := Animation.new()
	a.length = 0.1
	a.loop_mode = Animation.LOOP_LINEAR
	var pt := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pt, NodePath("Camera" if absolute else "Camera/LeanPivot"))
	a.position_track_insert_key(pt, 0.0, pos)
	var rt := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(rt, NodePath("Camera/LeanPivot"))
	a.rotation_track_insert_key(rt, 0.0,
		Quaternion(Vector3(0, 0, 1), roll))
	return a

func _blend_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var crouch := AnimationNodeBlend3.new()
	tree.add_node("Crouch_Blend", crouch, Vector2(-400, 0))
	tree.add_node("air", _anim_node("crouch"), Vector2(-650, -160))
	tree.add_node("crouch_reset", _anim_node("stand"), Vector2(-650, 0))
	tree.add_node("ground", _anim_node("crouch"), Vector2(-650, 160))
	tree.connect_node("Crouch_Blend", 0, "air")
	tree.connect_node("Crouch_Blend", 1, "crouch_reset")
	tree.connect_node("Crouch_Blend", 2, "ground")
	var lean_blend := AnimationNodeBlend3.new()
	tree.add_node("lean_blend", lean_blend, Vector2(-400, 320))
	tree.add_node("lean_left", _anim_node("lean_left"), Vector2(-650, 200))
	tree.add_node("lean_reset", _anim_node("lean_reset"), Vector2(-650, 320))
	tree.add_node("lean_right", _anim_node("lean_right"), Vector2(-650, 440))
	tree.connect_node("lean_blend", 0, "lean_left")
	tree.connect_node("lean_blend", 1, "lean_reset")
	tree.connect_node("lean_blend", 2, "lean_right")
	var left_col := AnimationNodeBlend2.new()
	tree.add_node("left_collision_blend", left_col, Vector2(-150, 200))
	tree.add_node("lean_left_collision", _anim_node("lean_reset"),
		Vector2(-400, 520))
	tree.connect_node("left_collision_blend", 0, "lean_blend")
	tree.connect_node("left_collision_blend", 1, "lean_left_collision")
	var right_col := AnimationNodeBlend2.new()
	tree.add_node("right_collision_blend", right_col, Vector2(-150, 400))
	tree.add_node("lean_right_collision", _anim_node("lean_reset"),
		Vector2(-400, 640))
	tree.connect_node("right_collision_blend", 0, "left_collision_blend")
	tree.connect_node("right_collision_blend", 1, "lean_right_collision")
	var add := AnimationNodeAdd2.new()
	tree.add_node("lean", add, Vector2(80, 160))
	tree.connect_node("lean", 0, "Crouch_Blend")
	tree.connect_node("lean", 1, "right_collision_blend")
	tree.connect_node("output", 0, "lean")
	return tree

func _anim_node(anim: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = anim
	return n

func _build_touch() -> void:
	touch = ChafmereTouchControls.new()
	touch.player = player
	touch.ads_changed.connect(_on_ads_changed)
	add_child(touch)

func _on_ads_changed(held: bool) -> void:
	_ads = held

func _update_ads(delta: float) -> void:
	# Manual blend (no tween): pose node lerps hip<->ADS, sight axis
	# lands on the camera axis at blend 1 (ADS_POS maths above).
	_ads_blend = move_toward(_ads_blend, 1.0 if _ads else 0.0,
		delta / 0.18)
	var t := _ads_blend
	rig_root.position = HIP_POS.lerp(ADS_POS, t)
	rig_root.basis = Basis.from_euler(HIP_ROT, EULER_ORDER_YXZ).slerp(
		Basis.IDENTITY, t)
	camera.fov = lerpf(72.0, 52.0, t)

func _on_weapon_anim_started(anim_name: StringName) -> void:
	match String(anim_name):
		"shoot":
			rig.force_clip("shot", 1.0)
			_shot_audio.play()
			if _mode == Mode.LAN and net.is_online:
				net.send_shot(camera.global_position,
					-camera.global_transform.basis.z)
		"reload":
			rig.play_clip("reload",
				rig.clip_length("reload") / 2.3)
			_reload_audio.play()
		"pick_up":
			rig.play_clip("draw")

# --- menu / modes ---------------------------------------------------------
func _build_menu() -> void:
	menu = ChafmereMenu.new()
	add_child(menu)
	menu.training_pressed.connect(start_training)
	menu.host_pressed.connect(_on_host_pressed)
	menu.join_ip_pressed.connect(_on_join_ip)
	menu.join_code_pressed.connect(_on_join_code)

func _set_playing(playing: bool) -> void:
	player.set_physics_process(playing)
	player.set_process_input(playing)
	wsm.set_process_input(playing)
	wsm.set_process_unhandled_key_input(playing)
	touch.visible = playing
	if playing:
		if not DisplayServer.is_touchscreen_available():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func start_training() -> void:
	_mode = Mode.TRAINING
	_score = 0
	_local_hp = MAX_HP
	_local_dead = false
	_health_label.text = "HP 100"
	_banner_label.text = "TRAINING — shoot the patrol dummies"
	_update_score_label()
	_set_targets_active(true)
	menu.visible = false
	_teleport_local(6)
	_set_playing(true)
	rig.play_clip("draw")

func _start_lan(banner: String) -> void:
	_mode = Mode.LAN
	_score = 0
	_local_hp = MAX_HP
	_local_dead = false
	_health_label.text = "HP 100"
	_banner_label.text = banner
	_update_score_label()
	_set_targets_active(false)
	menu.visible = false
	_set_playing(true)
	rig.play_clip("draw")

func _on_host_pressed() -> void:
	if net.host_game() == OK:
		_hp_by_peer[1] = MAX_HP
		_dead_by_peer[1] = false
		_teleport_local(0)
		_start_lan("HOST  code %s  IP %s — same WiFi to join"
			% [net.room_code, net.local_ip])

func _on_join_ip(ip: String) -> void:
	menu.set_status("Joining %s …" % ip.strip_edges())
	net.join_game(ip)

func _on_join_code(code: String) -> void:
	menu.set_status("Joining by code …")
	net.join_by_code(code)

# --- LAN ------------------------------------------------------------------
func _build_net() -> void:
	net = ChafmereNet.new()
	net.name = "NetLan"
	add_child(net)
	net.status.connect(func(text: String) -> void:
		if menu.visible:
			menu.set_status(text)
		print("[Net] ", text))
	net.discovered.connect(func(hosts: Array) -> void:
		menu.set_discovered(hosts))
	net.joined_ok.connect(func() -> void:
		_teleport_local(1)
		_start_lan("LAN — connected to host"))
	net.join_failed.connect(func(reason: String) -> void:
		menu.set_status(reason))
	net.remote_state.connect(_on_remote_state)
	net.damage_request.connect(_on_damage_request)
	net.health_update.connect(_on_health_update)
	net.respawn_event.connect(_on_respawn_event)
	net.shot_fx.connect(_on_shot_fx)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	net.start_discovery_listen()

func _on_peer_connected(peer_id: int) -> void:
	print("[Net] peer connected ", peer_id)
	_ensure_avatar(peer_id)
	if net.is_host:
		_hp_by_peer[peer_id] = MAX_HP
		_dead_by_peer[peer_id] = false
		var spawn_index := (1 + _avatars.size()) % 8
		# Tell everyone where the new player spawns + their health.
		net.broadcast_respawn(peer_id, spawn_index)
		net.broadcast_health(peer_id, MAX_HP, false, 0)
		_killfeed_label.text = "Player %d joined" % peer_id

func _on_peer_disconnected(peer_id: int) -> void:
	print("[Net] peer disconnected ", peer_id)
	if _avatars.has(peer_id):
		(_avatars[peer_id] as Node).queue_free()
		_avatars.erase(peer_id)
	_hp_by_peer.erase(peer_id)
	_dead_by_peer.erase(peer_id)

func _ensure_avatar(peer_id: int) -> ChafmereRemotePlayer:
	if peer_id == multiplayer.get_unique_id():
		return null
	if _avatars.has(peer_id):
		return _avatars[peer_id]
	var avatar := ChafmereRemotePlayer.new()
	avatar.peer_id = peer_id
	avatar.display_name = "HOST" if peer_id == 1 else "P%d" % peer_id
	avatar.hit.connect(func(victim: int, damage: float) -> void:
		net.request_damage(victim, damage))
	add_child(avatar)
	_avatars[peer_id] = avatar
	return avatar

func _on_remote_state(peer_id: int, pos: Vector3, yaw: float,
		pitch: float) -> void:
	var avatar := _ensure_avatar(peer_id)
	if avatar != null:
		avatar.set_pose(pos, yaw, pitch)
	if _test_role == "host":
		if _test_remote_start == Vector3.INF:
			_test_remote_start = pos
		_test_remote_moved = maxf(_test_remote_moved,
			pos.distance_to(_test_remote_start))

func _on_damage_request(victim_id: int, amount: float,
		attacker_id: int) -> void:
	# Host only (net guarantees). Host owns all health.
	if not _hp_by_peer.has(victim_id) or _dead_by_peer.get(victim_id, false):
		return
	_hp_by_peer[victim_id] = maxf(float(_hp_by_peer[victim_id]) - amount, 0.0)
	var dead := float(_hp_by_peer[victim_id]) <= 0.0
	_dead_by_peer[victim_id] = dead
	print("[Net] damage victim=%d hp=%.0f dead=%s attacker=%d"
		% [victim_id, _hp_by_peer[victim_id], dead, attacker_id])
	net.broadcast_health(victim_id, _hp_by_peer[victim_id], dead,
		attacker_id if dead else 0)
	if dead:
		var victim := victim_id
		get_tree().create_timer(RESPAWN_SECS).timeout.connect(func() -> void:
			if not net.is_host or not _hp_by_peer.has(victim):
				return
			_hp_by_peer[victim] = MAX_HP
			_dead_by_peer[victim] = false
			net.broadcast_respawn(victim, randi() % 8)
			net.broadcast_health(victim, MAX_HP, false, 0))

func _on_health_update(peer_id: int, hp: float, dead: bool,
		killer_id: int) -> void:
	if peer_id == multiplayer.get_unique_id():
		_local_hp = hp
		_health_label.text = "HP %d" % int(ceil(hp))
		if dead and not _local_dead:
			_local_dead = true
			_death_label.text = "YOU DIED\nrespawning…"
			_death_label.visible = true
			wsm.set_process_input(false)
		elif not dead and _local_dead:
			_local_dead = false
			_death_label.visible = false
			if _mode == Mode.LAN:
				wsm.set_process_input(true)
	else:
		var avatar := _ensure_avatar(peer_id)
		if avatar != null:
			avatar.set_dead(dead)
	if dead:
		var victim_name := "YOU" if peer_id == multiplayer.get_unique_id() \
			else ("HOST" if peer_id == 1 else "P%d" % peer_id)
		var killer_name := "YOU" if killer_id == multiplayer.get_unique_id() \
			else ("HOST" if killer_id == 1 else "P%d" % killer_id)
		_killfeed_label.text = "%s  ✕  %s" % [killer_name, victim_name]
		if killer_id == multiplayer.get_unique_id() \
				and peer_id != multiplayer.get_unique_id():
			_score += 1
			_update_score_label()
		print("[Net] health_update peer=%d hp=%.0f dead=%s killer=%d"
			% [peer_id, hp, dead, killer_id])

func _on_respawn_event(peer_id: int, spawn_index: int) -> void:
	print("[Net] respawn peer=%d spawn=%d" % [peer_id, spawn_index])
	if peer_id == multiplayer.get_unique_id():
		if _mode == Mode.LAN:
			_teleport_local(spawn_index)
	else:
		var avatar := _ensure_avatar(peer_id)
		if avatar != null:
			var pose := _spawn_pose(spawn_index)
			avatar.set_pose(pose[0], pose[1], 0.0)
			avatar.set_dead(false)

func _on_shot_fx(_peer_id: int, from_pos: Vector3, dir: Vector3) -> void:
	# Tracer + positional shot sound for a remote player's shot.
	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.02, 0.02, 14.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.4)
	mesh.material = mat
	tracer.mesh = mesh
	add_child(tracer)
	tracer.global_position = from_pos + dir * 7.0 + Vector3.DOWN * 0.1
	if dir.length() > 0.01:
		tracer.look_at(from_pos + dir * 14.0, Vector3.UP)
	var audio := AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://audio/shot.ogg"):
		audio.stream = load("res://audio/shot.ogg")
	add_child(audio)
	audio.global_position = from_pos
	audio.play()
	get_tree().create_timer(0.09).timeout.connect(tracer.queue_free)
	get_tree().create_timer(1.0).timeout.connect(audio.queue_free)

func _process(delta: float) -> void:
	_update_ads(delta)
	# Loco clips from chafmere movement state.
	if rig != null and rig.active and _mode != Mode.MENU:
		var clip := rig.current_clip()
		if clip not in ["shot", "reload", "draw"]:
			var speed := Vector2(player.velocity.x,
				player.velocity.z).length()
			if speed > 5.0:
				if clip != "run":
					rig.play_clip("run")
			elif speed > 0.5:
				if clip != "walk":
					rig.play_clip("walk")
			elif clip != "idle":
				rig.play_clip("idle")
	# Fall-out-of-world reset (3c10be1 spawn fix, variant side):
	# back to a neon-slab spawn facing centre, never the void.
	if _mode != Mode.MENU and player.global_position.y < -5.0:
		_teleport_local(randi() % 8)
	# LAN position sync at 15 Hz.
	if _mode == Mode.LAN and net.is_online:
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = 1.0 / 15.0
			var cam_pivot := player.get_node("Camera") as Node3D
			net.send_state(player.global_position, player.rotation.y,
				cam_pivot.rotation.x)
	if _test_role != "":
		_run_net_test(delta)

# --- loopback LAN proof (two headless instances) ---------------------------
func _run_net_test(delta: float) -> void:
	_test_t += delta
	if _test_role == "host":
		if _test_stage == 0 and _test_t > 0.5:
			_test_stage = 1
			player.global_position = Vector3(0, 0.2, 0)
			player.set("camera_rotation", Vector2.ZERO)
			player.rotation = Vector3.ZERO
			print("NETTEST host ready code=", net.room_code)
		elif _test_stage == 1 and _local_dead:
			_test_stage = 2
			print("NETTEST host died remote_moved=%.2f" % _test_remote_moved)
		elif _test_stage == 2 and not _local_dead:
			print("NETTEST host respawned PASS moved=%.2f" % _test_remote_moved)
			get_tree().quit(0 if _test_remote_moved > 0.5 else 2)
		elif _test_t > 40.0:
			print("NETTEST host TIMEOUT stage=", _test_stage)
			get_tree().quit(3)
	else: # client
		if _test_stage == 0 and net.is_online and _test_t > 1.0:
			_test_stage = 1
			_test_t = 0.0
			player.global_position = Vector3(-2, 0.2, 6)
			player.set("camera_rotation", Vector2.ZERO)
			player.rotation = Vector3.ZERO
			Input.action_press("right") # strafe-sync proof
			print("NETTEST client joined, strafing")
		elif _test_stage == 1 and _test_t > 1.2:
			_test_stage = 2
			_test_t = 0.0
			Input.action_release("right")
			# Face the host avatar at origin, aim slightly down.
			player.global_position = Vector3(0, 0.2, 6)
			player.velocity = Vector3.ZERO
			player.set("camera_rotation", Vector2(0, 0.12))
			player.rotation = Vector3.ZERO
			(player.get_node("Camera") as Node3D).rotation = \
				Vector3(-0.12, 0, 0)
			var ev := InputEventAction.new()
			ev.action = "Shoot"
			ev.pressed = true
			Input.parse_input_event(ev)
			Input.action_press("Shoot")
			print("NETTEST client firing at host")
		elif _test_stage == 2 and _score >= 1:
			_test_stage = 3
			Input.action_release("Shoot")
			print("NETTEST client kill confirmed score=", _score)
		elif _test_stage == 3 and _test_t > 4.0:
			print("NETTEST client PASS")
			get_tree().quit(0)
		elif _test_t > 40.0:
			print("NETTEST client TIMEOUT stage=", _test_stage)
			get_tree().quit(3)


# --- capture mode (xvfb): menu/map/hip/ads/firing/reload stills --------
func _run_capture(outdir: String) -> void:
	if outdir == "":
		outdir = "res://out/chafmere"
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(outdir))
	await get_tree().process_frame
	for i in 60:
		await get_tree().process_frame
	await _capture_shot(outdir, "menu")
	start_training()
	# Stand south-mid facing north so a patrol dummy is in frame.
	player.global_position = Vector3(10, 0.2, 9)
	player.velocity = Vector3.ZERO
	player.set("camera_rotation", Vector2(-0.152, 0))
	player.rotation = Vector3(0, 0.152, 0)
	(player.get_node("Camera") as Node3D).rotation = Vector3.ZERO
	for i in 60:
		await get_tree().process_frame
	await _capture_shot(outdir, "hip")
	_on_ads_changed(true)
	for i in 60:
		await get_tree().process_frame
	print("[Capture] ads_blend=", _ads_blend, " rig_pos=", rig_root.position)
	await _capture_shot(outdir, "ads")
	_on_ads_changed(false)
	for i in 40:
		await get_tree().process_frame
	_capture_act("Shoot", true)
	for i in 10:
		await get_tree().process_frame
	await _capture_shot(outdir, "firing")
	_capture_act("Shoot", false)
	_capture_act("Reload", true)
	await get_tree().process_frame
	_capture_act("Reload", false)
	for i in 40:
		await get_tree().process_frame
	await _capture_shot(outdir, "reload")
	player.global_position = Vector3(-20, 7, 10)
	player.set("camera_rotation", Vector2(1.05, 0.38))
	player.rotation = Vector3(0, -1.05, 0)
	(player.get_node("Camera") as Node3D).rotation = Vector3(-0.38, 0, 0)
	for i in 30:
		await get_tree().process_frame
	await _capture_shot(outdir, "map")
	print("CAPTURE DONE")
	get_tree().quit(0)

func _capture_shot(outdir: String, shot_name: String) -> void:
	await get_tree().process_frame
	var path := ProjectSettings.globalize_path(
		"%s/%s.png" % [outdir, shot_name])
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", shot_name)

func _capture_act(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
