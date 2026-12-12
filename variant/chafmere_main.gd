## ChafmereMain — Try Hards Chafmere variant (Patrick order
## 2026-12-12): chafmere/Godot4-FPS-Template code/systems
## (Chaff Games, MIT — Player_Controller/) REPLACE our player /
## weapon / movement code; OUR assets stay inside it: neon map
## (neosearch CC-BY, ArenaNeon), CAR-15 (hungdo CC-BY) held by
## OUR DJMaesen CC-BY arms/hands (TryHardsFpvBsRig, Phase 4
## Blender poses/IK), our audio, our touch icons/layout.
## Kenney Blaster Kit example models are NOT shipped (licence not
## stated in template files) — replaced by the CAR-15 + hands rig.
## No bots/match loop in chafmere and none ported in this build:
## shootable TargetDummy practice targets only, named plainly.
extends Node3D

const PlayerScript := preload(
	"res://Player_Controller/scripts/Player_Character/player_character.gd")
const HudScript := preload(
	"res://Player_Controller/scripts/Player_Character/HUD.gd")
const WsmScript := preload(
	"res://Player_Controller/scripts/Weapon_State_Machine/Weapon_State_Machine.gd")
const HIP_POS := Vector3(0.10, -0.17, -0.52)
const HIP_ROT := Vector3(0.10, 0.16, 0.08)
const ADS_POS := Vector3(0.0, -0.105, -0.46)

var player: CharacterBody3D
var camera: Camera3D
var rig: TryHardsFpvBsRig
var rig_root: Node3D
var wsm: Node3D
var weapon_anim: AnimationPlayer
var _ads := false
var _shot_audio: AudioStreamPlayer
var _reload_audio: AudioStreamPlayer

func _ready() -> void:
	_ensure_input_actions()
	_build_environment()
	ArenaNeon.build_arena(self)
	_build_targets()
	_build_player()
	_build_touch()
	print("[ChafmereMain] ready rig_active=", rig.active)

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
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.8)
	env.ambient_light_energy = 0.9
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-30), 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

func _build_targets() -> void:
	var spots := [Vector3(0, 0, -8), Vector3(-8, 0, -4), Vector3(8, 0, -4),
		Vector3(-14, 0, 4), Vector3(14, 0, 4), Vector3(0, 0, 8)]
	for p in spots:
		var t := TargetDummy.new()
		t.position = p
		add_child(t)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player_Character"
	player.set_script(PlayerScript)
	player.position = Vector3(-18, 0.2, 0)
	player.rotation.y = -PI / 2.0 # face arena centre (+X)
	# Collision capsule (chafmere body).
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
	# OUR hands + CAR-15 inside chafmere's weapon rig.
	rig_root = Node3D.new()
	rig_root.name = "TryHardsHandsCar15"
	rig_root.position = HIP_POS
	rig_root.basis = Basis.from_euler(HIP_ROT, EULER_ORDER_YXZ)
	models.add_child(rig_root)
	rig = TryHardsFpvBsRig.new()
	rig_root.add_child(rig)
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
	# HUD (chafmere HUD.gd node contract) + our crosshair label.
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
	wsm.enter()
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
	var cross := Label.new()
	cross.name = "Crosshair"
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 40)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-14, -30)
	canvas.add_child(cross)
	var sprint := HSlider.new()
	sprint.name = "SprintBar"
	sprint.min_value = 0
	sprint.max_value = 100
	sprint.value = 100
	sprint.custom_minimum_size = Vector2(300, 24)
	sprint.position = Vector2(40, 1000)
	canvas.add_child(sprint)
	var title := Label.new()
	title.name = "VariantLabel"
	title.text = "TRY HARDS — CHAFMERE VARIANT"
	title.add_theme_font_size_override("font_size", 30)
	title.position = Vector2(420, 30)
	canvas.add_child(title)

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
	# Original simple rig-root motions; the hands rig plays its own
	# Phase 4 clips (shot/reload/draw) in sync via animation_started.
	var lib := AnimationLibrary.new()
	lib.add_animation("pick_up", _rig_anim(0.6,
		[Vector3(0.05, -0.35, -0.3), HIP_POS]))
	lib.add_animation("shoot", _rig_anim(0.11,
		[HIP_POS, HIP_POS + Vector3(0, 0.012, 0.03), HIP_POS]))
	lib.add_animation("reload", _rig_anim(2.3,
		[HIP_POS, HIP_POS + Vector3(0, -0.05, 0.05), HIP_POS]))
	lib.add_animation("change", _rig_anim(0.4,
		[HIP_POS, Vector3(0.05, -0.4, -0.3)]))
	lib.add_animation("melee", _rig_anim(0.5,
		[HIP_POS, HIP_POS + Vector3(0, 0.05, -0.25), HIP_POS]))
	return lib

func _rig_anim(length: float, positions: Array) -> Animation:
	var a := Animation.new()
	a.length = length
	var track := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(track, NodePath("TryHardsHandsCar15"))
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
	var touch := ChafmereTouchControls.new()
	touch.player = player
	touch.ads_changed.connect(_on_ads_changed)
	add_child(touch)

func _on_ads_changed(held: bool) -> void:
	_ads = held
	var target := ADS_POS if held else HIP_POS
	var rot := Vector3.ZERO if held else HIP_ROT
	var tween := create_tween().set_parallel(true)
	tween.tween_property(rig_root, "position", target, 0.18)
	tween.tween_property(rig_root, "basis",
		Basis.from_euler(rot, EULER_ORDER_YXZ), 0.18)
	tween.tween_property(camera, "fov", 50.0 if held else 72.0, 0.18)

func _on_weapon_anim_started(anim_name: StringName) -> void:
	match String(anim_name):
		"shoot":
			rig.force_clip("shot", 1.0)
			_shot_audio.play()
		"reload":
			rig.play_clip("reload",
				rig.clip_length("reload") / 2.3)
			_reload_audio.play()
		"pick_up":
			rig.play_clip("draw")

func _process(_delta: float) -> void:
	# Loco clips from chafmere movement state.
	if rig == null or not rig.active:
		return
	var clip := rig.current_clip()
	if clip in ["shot", "reload", "draw"]:
		return
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if speed > 5.0:
		if clip != "run":
			rig.play_clip("run")
	elif speed > 0.5:
		if clip != "walk":
			rig.play_clip("walk")
	elif clip != "idle":
		rig.play_clip("idle")
