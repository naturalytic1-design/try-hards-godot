## WorldModel heading yaw — camera-relative fix follow-up.
##
## The local player's BODY never rotates (look yaws the view rig;
## CharacterAnimation.drive() yaws the MESH node to the camera
## heading). The WorldModel is a sibling of the mesh under that
## unrotated body, so without an explicit sync its own frame — and
## the Hitboxes node under it — kept facing world -Z while the
## mesh faced the camera. The capsules themselves are snapped to
## skeleton-global bone poses in Hitboxes.update_now(), so they
## already tracked the mesh; the parent frame did not, and any
## present/future local-space consumer (or a refresh-order change)
## would read a -Z body. The owner WorldModel must yaw to the
## mesh/camera heading; bots and remotes must NOT (their body
## node carries the heading, so a WorldModel yaw would double it).
extends GutTest

const RIG_PATH := "res://assets/characters/character-ual-standard.glb"

## Local-player wiring, mirroring main.gd: PlayerMovement body at
## rotation ZERO, view rig child, CharacterAnimation sibling,
## WorldModel sibling with is_owner=true.
func _make_local() -> Dictionary:
	var m := PlayerMovement.new()
	m.name = "Player"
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
	var anim := CharacterAnimation.new()
	anim.name = "CharacterAnimation"
	m.add_child(anim)
	anim.setup(load(RIG_PATH), null, null)
	(anim.get_child(0) as Node3D).rotation.y = PI # UAL faces +Z
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	m.character_anim = anim
	var wm := WorldModel.new()
	wm.name = "WorldModel"
	m.add_child(wm)
	wm.setup(anim, m, m, true)
	m.world_model = wm
	return {"m": m, "anim": anim, "wm": wm}

## Bot/remote wiring: plain body that DOES carry the heading,
## WorldModel is_owner=false (bot_controller / player_sync).
func _make_body_relative() -> Dictionary:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	add_child_autofree(body)
	var anim := CharacterAnimation.new()
	body.add_child(anim)
	anim.setup(load(RIG_PATH), null, null)
	(anim.get_child(0) as Node3D).rotation.y = PI
	anim.anim_tree.process_callback = AnimationTree.ANIMATION_PROCESS_PHYSICS
	var wm := WorldModel.new()
	wm.name = "WorldModel"
	body.add_child(wm)
	wm.setup(anim, body, body, false)
	return {"body": body, "anim": anim, "wm": wm}

## Horizontal left-right axis of the hitbox set (left thigh minus
## right thigh — hip pivots, so the axis is the pelvis lateral
## line and does not swing with the limbs or twist with the
## rifle-idle torso): rotates with the body's heading, whatever
## the authored sign convention is.
func _hitbox_axis(wm: WorldModel) -> Vector3:
	wm.hitboxes.update_now()
	var l: Vector3 = wm.hitboxes.box_for_bone("thigh_l").global_position
	var r: Vector3 = wm.hitboxes.box_for_bone("thigh_r").global_position
	var axis := Vector3(l.x - r.x, 0.0, l.z - r.z)
	assert_gt(axis.length(), 0.1, "setup: thigh hitboxes apart (%.3f m)" % axis.length())
	return axis.normalized()

func _settle(frames: int = 30) -> void:
	for i in frames:
		await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame

func test_owner_world_model_yaws_to_camera_heading() -> void:
	var rig := _make_local()
	var m: PlayerMovement = rig["m"]
	var anim: CharacterAnimation = rig["anim"]
	var wm: WorldModel = rig["wm"]
	await _settle()
	var axis0 := _hitbox_axis(wm)
	# Turn the camera +90 deg; body stays unrotated, mesh yaws.
	m.view_rig.rotation.y = PI / 2.0
	for i in 10:
		anim.drive(m)
	await _settle(60)
	assert_almost_eq(m.rotation.y, 0.0, 0.001, "setup: body never rotates")
	assert_almost_eq(anim.rotation.y, PI / 2.0, 0.01,
		"setup: mesh yaws to camera heading")
	assert_almost_eq(wm.rotation.y, PI / 2.0, 0.01,
		"owner WorldModel yaws to camera heading (not stuck at world -Z)")
	assert_almost_eq(wm.global_rotation.y, PI / 2.0, 0.01,
		"owner WorldModel global yaw is the camera yaw")
	assert_almost_eq(wm.hitboxes.global_rotation.y, PI / 2.0, 0.01,
		"Hitboxes node frame faces the camera heading")
	# Capsules ride the turned mesh: left-right axis rotated +90.
	var want: Vector3 = Basis(Vector3.UP, PI / 2.0) * axis0
	var got := _hitbox_axis(wm)
	assert_gt(got.dot(want), 0.9,
		"hitbox left-right axis rotated with heading (got %s want %s)" % [got, want])
	# And a further turn to 180 keeps tracking, no stale -Z frame.
	m.view_rig.rotation.y = PI
	for i in 10:
		anim.drive(m)
	await _settle(60)
	assert_almost_eq(absf(wrapf(wm.global_rotation.y - PI, -PI, PI)), 0.0, 0.01,
		"owner WorldModel tracks camera to 180 deg")
	want = Basis(Vector3.UP, PI) * axis0
	got = _hitbox_axis(wm)
	assert_gt(got.dot(want), 0.9,
		"hitbox axis at 180 deg (got %s want %s)" % [got, want])

func test_owner_yaw_is_relative_to_body() -> void:
	# Body yawed 30 deg, camera global yaw 120 deg: drive() sets
	# mesh_yaw = 90 deg relative to the body, and the WorldModel
	# (same parent) must take that relative yaw — global 120.
	var rig := _make_local()
	var m: PlayerMovement = rig["m"]
	var anim: CharacterAnimation = rig["anim"]
	var wm: WorldModel = rig["wm"]
	m.rotation.y = deg_to_rad(30.0)
	m.view_rig.rotation.y = deg_to_rad(90.0) # global 120
	await _settle()
	for i in 10:
		anim.drive(m)
	await _settle(60)
	assert_almost_eq(wm.rotation.y, deg_to_rad(90.0), 0.01,
		"owner WorldModel yaw is body-relative mesh yaw")
	assert_almost_eq(wm.global_rotation.y, deg_to_rad(120.0), 0.01,
		"owner WorldModel global yaw is the camera yaw")

func test_bot_remote_world_model_stays_body_relative() -> void:
	# Remote-style: body carries snapshot yaw, mesh node unrotated.
	# WorldModel must stay at local yaw 0 or the heading doubles.
	var rig := _make_body_relative()
	var body: CharacterBody3D = rig["body"]
	var anim: CharacterAnimation = rig["anim"]
	var wm: WorldModel = rig["wm"]
	await _settle()
	var axis0 := _hitbox_axis(wm)
	body.rotation.y = PI / 2.0
	for i in 10:
		anim.drive_remote(0.0, CharacterAnimation.RemoteState.IDLE)
	await _settle(60)
	assert_almost_eq(wm.rotation.y, 0.0, 0.001,
		"remote WorldModel local yaw stays 0 (body carries heading)")
	assert_almost_eq(wm.global_rotation.y, PI / 2.0, 0.01,
		"remote WorldModel global yaw is the body yaw, not doubled")
	var want: Vector3 = Basis(Vector3.UP, PI / 2.0) * axis0
	var got := _hitbox_axis(wm)
	assert_gt(got.dot(want), 0.9,
		"remote hitbox axis follows body yaw (got %s want %s)" % [got, want])
	# Bot-style pre-fold state: mesh node carries rig-local yaw
	# while the body has not folded it yet. A non-owner WorldModel
	# must still not copy the mesh yaw (the fold moves the body,
	# and drive() then resets mesh yaw to ~0).
	anim.rotation.y = 0.4
	await _settle(5)
	assert_almost_eq(wm.rotation.y, 0.0, 0.001,
		"bot WorldModel never copies mesh yaw (no double heading)")
