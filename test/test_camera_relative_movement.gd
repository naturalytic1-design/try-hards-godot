## Camera-relative movement — the local player's BODY never rotates
## (main.gd spawns it at rotation ZERO; look input yaws the view rig
## alone), so the stick must be read against the view rig's global
## yaw. Before the fix wish_dir used transform.basis (identity for
## the player): turn the camera 90/180 deg, push stick-up, and the
## player still ran world -Z. Same bug in the slide-direction
## fallback, the mantle probe rays, and the animation blend
## direction (a camera-forward run after a turn read as a strafe).
##
## Sign conventions (Godot): yaw +90 deg about Y turns forward (-Z)
## to -X and right (+X) to -Z; yaw 180 turns forward to +Z.
extends GutTest

var _floor: StaticBody3D

func before_each() -> void:
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	_floor.add_child(shape)
	add_child_autofree(_floor)

func after_each() -> void:
	_floor = null

## PlayerMovement wired like main.gd: body at rotation ZERO, view
## rig (yaw/pitch) + camera as children.
func _make_movement() -> PlayerMovement:
	var m := PlayerMovement.new()
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	m.add_child(shape)
	var rig := Node3D.new()
	rig.name = "ViewRig"
	rig.position = Vector3(0.0, GameConfig.STAND_VIEW_HEIGHT, 0.0)
	m.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	m.view_rig = rig
	add_child_autofree(m)
	return m

func _step(m: PlayerMovement, frames: int) -> void:
	for i in range(frames):
		m._physics_process(1.0 / 60.0)

## Turn the camera to `yaw`, push `stick` for a second, and return
## [horizontal velocity dir, displacement] for direction asserts.
func _push(yaw: float, stick: Vector2) -> Array:
	var m := _make_movement()
	await get_tree().physics_frame # settle on the floor
	m.view_rig.rotation.y = yaw
	var from: Vector3 = m.global_position
	m.move_input = stick
	_step(m, 60)
	var vel := Vector3(m.velocity.x, 0.0, m.velocity.z)
	assert_gt(vel.length(), 4.0, "setup: actually moving at run speed (%.2f m/s)" % vel.length())
	return [vel.normalized(), m.global_position - from]

func _assert_dir(got: Vector3, want: Vector3, label: String) -> void:
	assert_gt(got.normalized().dot(want), 0.99,
		"%s: direction %s should be %s" % [label, str(got.normalized()), str(want)])

func test_forward_follows_camera_yaw_90() -> void:
	var r: Array = await _push(PI / 2.0, Vector2(0.0, 1.0))
	_assert_dir(r[0], Vector3(-1.0, 0.0, 0.0), "yaw +90 stick-up velocity")
	_assert_dir(r[1], Vector3(-1.0, 0.0, 0.0), "yaw +90 stick-up displacement")

func test_forward_follows_camera_yaw_180() -> void:
	var r: Array = await _push(PI, Vector2(0.0, 1.0))
	_assert_dir(r[0], Vector3(0.0, 0.0, 1.0), "yaw 180 stick-up velocity")
	_assert_dir(r[1], Vector3(0.0, 0.0, 1.0), "yaw 180 stick-up displacement")

func test_forward_follows_camera_yaw_minus_90() -> void:
	var r: Array = await _push(-PI / 2.0, Vector2(0.0, 1.0))
	_assert_dir(r[0], Vector3(1.0, 0.0, 0.0), "yaw -90 stick-up velocity")

func test_strafe_right_follows_camera_yaw_90() -> void:
	# Camera right at yaw +90 is world -Z.
	var r: Array = await _push(PI / 2.0, Vector2(1.0, 0.0))
	_assert_dir(r[0], Vector3(0.0, 0.0, -1.0), "yaw +90 strafe-right velocity")
	_assert_dir(r[1], Vector3(0.0, 0.0, -1.0), "yaw +90 strafe-right displacement")

func test_strafe_left_follows_camera_yaw_180() -> void:
	# Camera left at yaw 180 is world +X.
	var r: Array = await _push(PI, Vector2(-1.0, 0.0))
	_assert_dir(r[0], Vector3(1.0, 0.0, 0.0), "yaw 180 strafe-left velocity")

func test_backpedal_follows_camera_yaw_90() -> void:
	var r: Array = await _push(PI / 2.0, Vector2(0.0, -1.0))
	_assert_dir(r[0], Vector3(1.0, 0.0, 0.0), "yaw +90 stick-down velocity")

func test_pitch_and_roll_do_not_tilt_movement() -> void:
	# Yaw-only basis: looking steeply up with slide roll on the rig
	# must not pitch the wish direction into the ground/sky.
	var m := _make_movement()
	await get_tree().physics_frame
	m.view_rig.rotation = Vector3(deg_to_rad(60.0), PI / 2.0, deg_to_rad(10.0))
	m.move_input = Vector2(0.0, 1.0)
	_step(m, 60)
	_assert_dir(Vector3(m.velocity.x, 0.0, m.velocity.z),
		Vector3(-1.0, 0.0, 0.0), "pitched/rolled camera stick-up")
	assert_almost_eq(m.speed, GameConfig.RUN_SPEED, 0.3,
		"full horizontal run speed while looking up (no pitch bleed)")

func test_global_yaw_wins_over_body_and_rig_local() -> void:
	# Bot-style split: body yawed +90, rig counter-yawed -90, so the
	# camera's GLOBAL yaw is 0 and stick-up must run world -Z —
	# neither the body basis (-X) nor the rig-local basis (+X).
	var m := _make_movement()
	await get_tree().physics_frame
	m.rotation.y = PI / 2.0
	m.view_rig.rotation.y = -PI / 2.0
	m.move_input = Vector2(0.0, 1.0)
	_step(m, 60)
	_assert_dir(Vector3(m.velocity.x, 0.0, m.velocity.z),
		Vector3(0.0, 0.0, -1.0), "body+90 rig-90 stick-up")

func test_look_delta_turn_then_forward_same_frame() -> void:
	# A 90 deg look turn delivered in the frame (producer path)
	# applies before the wish direction is read: pushing forward
	# in that same frame already moves along the new heading.
	var m := _make_movement()
	await get_tree().physics_frame
	# look_delta.x positive = turn right (yaw -= x); -PI/2 => yaw +90.
	var frame := InputFrame.new(1, Vector2(0.0, 1.0), Vector2(-PI / 2.0, 0.0))
	m.enqueue_input(frame)
	for i in range(59):
		m.enqueue_input(InputFrame.new(i + 2, Vector2(0.0, 1.0)))
	_step(m, 60)
	assert_almost_eq(m.view_rig.rotation.y, PI / 2.0, 0.001, "look turn applied")
	_assert_dir(Vector3(m.velocity.x, 0.0, m.velocity.z),
		Vector3(-1.0, 0.0, 0.0), "forward after same-frame 90 deg turn")

func test_slide_fallback_is_camera_forward() -> void:
	# Neutral-stick slide entry (coasting): direction falls back to
	# camera forward, not the identity body basis.
	var m := _make_movement()
	await get_tree().physics_frame
	m.view_rig.rotation.y = PI / 2.0
	m._start_slide(Vector3.ZERO)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "slide started")
	_assert_dir(Vector3(m.velocity.x, 0.0, m.velocity.z),
		Vector3(-1.0, 0.0, 0.0), "slide fallback direction at yaw +90")

func test_slide_coast_entry_keeps_camera_heading() -> void:
	# End-to-end: sprint camera-forward at yaw +90, release the
	# stick, tap crouch — the slide continues along -X.
	var m := _make_movement()
	await get_tree().physics_frame
	m.view_rig.rotation.y = PI / 2.0
	m.move_input = Vector2(0.0, 1.0)
	_step(m, 90)
	assert_gt(m.speed, GameConfig.SLIDE_MIN_SPEED, "setup: sprinting before slide")
	m.move_input = Vector2.ZERO
	m.crouch_pressed = true
	_step(m, 2)
	assert_eq(m.current_pose, PlayerMovement.Pose.SLIDE, "coast slide started")
	_assert_dir(Vector3(m.velocity.x, 0.0, m.velocity.z),
		Vector3(-1.0, 0.0, 0.0), "coast slide direction at yaw +90")

## Ledge whose front face sits 0.6 m along `dir` from the origin
## (same construction as the -Z ledge in test_movement_phase2,
## rotated to face the player).
func _add_ledge_toward(dir: Vector3, height: float = 1.0) -> void:
	var body := StaticBody3D.new()
	var pillar := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(4.0, height, 2.0)
	pillar.shape = pbox
	pillar.position = Vector3(0.0, height / 2.0, -0.6 - 1.0)
	body.add_child(pillar)
	var slab := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(4.0, 0.08, 2.3)
	slab.shape = sbox
	slab.position = Vector3(0.0, height - 0.04, -0.3 - 1.15)
	body.add_child(slab)
	# Rotate the -Z ledge so its face is along `dir`:
	# yaw for forward dir is atan2(-dir.x, -dir.z).
	body.rotation.y = atan2(-dir.x, -dir.z)
	add_child_autofree(body)

func test_mantle_probes_camera_forward() -> void:
	# Ledge only along camera forward (-X at yaw +90): mantle must
	# find it. The old body-basis probe looked along world -Z.
	_add_ledge_toward(Vector3(-1.0, 0.0, 0.0))
	var m := _make_movement()
	await get_tree().physics_frame
	await get_tree().physics_frame # space state picks up the ledge
	m.view_rig.rotation.y = PI / 2.0
	assert_true(m._try_mantle(), "mantle finds the ledge the camera faces")
	assert_lt(m._mantle_to.x, -0.5, "climb target is along camera forward (-X)")

func test_mantle_ignores_ledge_behind_camera_heading() -> void:
	# Ledge along world -Z but camera turned +90 (facing -X): the
	# old probe would mantle into it; the camera probe must not.
	_add_ledge_toward(Vector3(0.0, 0.0, -1.0))
	var m := _make_movement()
	await get_tree().physics_frame
	await get_tree().physics_frame
	m.view_rig.rotation.y = PI / 2.0
	assert_false(m._try_mantle(), "no mantle toward a ledge the camera is not facing")

func _make_anim() -> CharacterAnimation:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	assert_not_null(rig_scene, "the rig GLB loads")
	# No extra library passed: setup() loads the merged UAL library
	# (ual_library.res) itself on the UAL rig.
	var anim := CharacterAnimation.new()
	add_child_autofree(anim)
	anim.setup(rig_scene, null, null)
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	return anim

func test_animation_blend_is_camera_relative() -> void:
	# Camera yaw +90, velocity along camera forward (-X): the 2D
	# blend must read FORWARD (0, +speed), not strafe-left, and the
	# mesh node must yaw to face the camera heading.
	var anim := _make_anim()
	var m := _make_movement()
	m.view_rig.rotation.y = PI / 2.0
	m.velocity = Vector3(-GameConfig.RUN_SPEED, 0.0, 0.0)
	m.speed = GameConfig.RUN_SPEED
	for i in range(60):
		anim.drive(m)
	var v: Vector2 = anim.current_blend_vector()
	assert_almost_eq(v.y, GameConfig.RUN_SPEED, 0.3,
		"camera-forward run blends on the forward axis (got %s)" % str(v))
	assert_almost_eq(v.x, 0.0, 0.3, "no strafe component on a forward run")
	assert_almost_eq(anim.rotation.y, PI / 2.0, 0.01,
		"mesh yaws to the camera heading")

func test_animation_strafe_is_camera_relative() -> void:
	# Camera yaw +90, velocity along camera right (-Z): blend must
	# read strafe-right (+speed, 0).
	var anim := _make_anim()
	var m := _make_movement()
	m.view_rig.rotation.y = PI / 2.0
	m.velocity = Vector3(0.0, 0.0, -GameConfig.RUN_SPEED)
	m.speed = GameConfig.RUN_SPEED
	for i in range(60):
		anim.drive(m)
	var v: Vector2 = anim.current_blend_vector()
	assert_almost_eq(v.x, GameConfig.RUN_SPEED, 0.3,
		"camera-right strafe blends on the strafe axis (got %s)" % str(v))
	assert_almost_eq(v.y, 0.0, 0.3, "no forward component on a pure strafe")
