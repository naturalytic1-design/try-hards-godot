extends CharacterBody3D
class_name TryHardsPlayer
## Warzone movement port: walk 4.8 / sprint 5.5 / tac sprint 7.0 m/s (GameConfig numbers).
## Double-tap forward = tac sprint. Demo mode auto-walks so headless runs can prove
## movement + animation without input.

const WALK_SPEED := 4.8
const SPRINT_SPEED := 5.5
const TAC_SPEED := 7.0
const ACCEL := 24.0
const GRAVITY := 29.0
const DOUBLE_TAP_WINDOW_MS := 300

var demo_mode := false
var demo_t := 0.0

var rig: Node3D
var anim: AnimationPlayer
var current_anim := ""

var _last_forward_press_ms := -10000
var _tac_active := false
var _facing := 0.0

func _ready() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	rig = rig_scene.instantiate()
	# UAL rigs face +Z (toes point +Z, verified 2026-12-06); the body
	# faces -Z, so turn the mesh around or the camera sees the
	# character's front while it walks away.
	rig.rotation.y = PI
	add_child(rig)
	anim = rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		print("RIG OK clips=", anim.get_animation_list().size(),
			" walk=", anim.has_animation("Walk Forward"),
			" run=", anim.has_animation("Running"),
			" sprint=", anim.has_animation("Sprint"),
			" idle=", anim.has_animation("Idle"))
		_play("Idle")
	else:
		push_error("RIG FAIL: no AnimationPlayer in character-cinevva-wz-adjusted.glb")

func current_anim_name() -> String:
	return current_anim

func _play(name: String) -> void:
	if anim == null or name == current_anim:
		return
	if not anim.has_animation(name):
		push_warning("RIG FAIL: missing animation " + name)
		return
	anim.play(name)
	current_anim = name

func _physics_process(delta: float) -> void:
	var input_dir := Vector3.ZERO
	var speed := WALK_SPEED

	if demo_mode:
		demo_t += delta
		# Cycle walk -> sprint -> tac sprint every 4 s, turning slowly.
		var phase := int(demo_t / 4.0) % 3
		speed = [WALK_SPEED, SPRINT_SPEED, TAC_SPEED][phase]
		input_dir = Vector3.FORWARD
		# Turn steadily; spin fast when wedged against a wall so the demo
		# escapes instead of walking into it for the whole phase.
		var turn := 0.9
		if Vector2(velocity.x, velocity.z).length() < 1.0 and demo_t > 1.0:
			turn = 2.5
		rotate_y(turn * delta)
	else:
		var fwd := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
		var back := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
		var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
		var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
		if fwd and not back:
			var now_ms := Time.get_ticks_msec()
			if now_ms - _last_forward_press_ms < DOUBLE_TAP_WINDOW_MS:
				_tac_active = true
			_last_forward_press_ms = now_ms
		elif not fwd:
			_tac_active = false
		input_dir = Vector3(
			(1.0 if right else 0.0) - (1.0 if left else 0.0),
			0.0,
			(1.0 if back else 0.0) - (1.0 if fwd else 0.0)
		)
		if _tac_active:
			speed = TAC_SPEED
		elif Input.is_physical_key_pressed(KEY_SHIFT):
			speed = SPRINT_SPEED

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5

	var wish := Vector3.ZERO
	if input_dir.length() > 0.1:
		wish = (global_transform.basis * input_dir.normalized()) * speed
		if not demo_mode:
			# Keyboard: smooth the facing toward the move direction.
			_facing = lerp_angle(_facing, atan2(-wish.x, -wish.z), 12.0 * delta)
			rotation.y = _facing
		else:
			# Demo: rotate_y already turned us; keep _facing in sync instead
			# of lerping, or the lerp undoes most of the turn and the player
			# wedges in a corner.
			_facing = rotation.y
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * delta)
	move_and_slide()

	var planar := Vector2(velocity.x, velocity.z).length()
	if planar < 0.5:
		_play("Idle")
	elif planar < 5.0:
		_play("Walk Forward")
	elif planar < 6.0:
		_play("Running")
	else:
		_play("Sprint")
