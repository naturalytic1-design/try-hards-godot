## Chafmere variant integration tests: room-code codec, ADS pose
## maths, dummy death/respawn, shader sign fix present.
extends GutTest

func before_all() -> void:
	# Preload so pre-existing script warnings in our rig scripts are
	# attributed to setup, not to whichever test loads them first.
	load("res://variant/chafmere_main.tscn")

func test_room_code_roundtrip() -> void:
	for ip in ["192.168.1.5", "10.0.0.23", "172.16.4.200", "192.168.43.1"]:
		var code := ChafmereNet.ip_to_code(ip)
		assert_eq(code.length(), 7, "code length for " + ip)
		assert_eq(ChafmereNet.code_to_ip(code), ip, "roundtrip " + ip)
		assert_eq(ChafmereNet.code_to_ip(code.to_lower()), ip,
			"lowercase accepted " + ip)

func test_room_code_rejects_garbage() -> void:
	assert_eq(ChafmereNet.code_to_ip(""), "")
	assert_eq(ChafmereNet.code_to_ip("ABC"), "")
	assert_eq(ChafmereNet.code_to_ip("!!!!!!!"), "")

func test_ads_sight_on_camera_axis() -> void:
	# Optic axis in rig space (fpv_bs_rig HP_SIGHT y=0.175); ADS pose
	# must put it at camera y=0, x=0 so the sight picture is centred.
	var main_script := load("res://variant/chafmere_main.gd")
	assert_almost_eq(main_script.ADS_POS.x, 0.0, 0.02)
	# Empirically solved on rendered captures (out/chafmere/ads.png):
	# sight post on the crosshair at this pose, no VM-FOV shader here.
	assert_between(main_script.ADS_POS.y, -0.10, -0.04)
	assert_true(main_script.HIP_POS.x > 0.0, "hip gun offset right")

func test_dummy_dies_and_respawns() -> void:
	var dummy := TargetDummy.new()
	add_child_autofree(dummy)
	await wait_frames(2)
	dummy.Hit_Successful(34.0)
	assert_almost_eq(dummy.health, 66.0, 0.01)
	dummy.Hit_Successful(200.0)
	assert_true(dummy.health <= 0.0)
	assert_eq(dummy.collision_layer, 1) # deferred disable lands later
	await wait_frames(3)
	assert_eq(dummy.collision_layer, 0, "dead dummy not hittable")
	dummy._process(3.1) # fast-forward respawn timer
	assert_almost_eq(dummy.health, 100.0, 0.01)
	assert_eq(dummy.collision_layer, 1)

func test_viewmodel_shader_sign_fix() -> void:
	var text := FileAccess.get_file_as_string(
		"res://shaders/viewmodel_fov.gdshader")
	assert_true(text.contains("abs(f_world)"),
		"3c10be1 upside-down fix present")
	assert_true(text.contains("hint_default_white"))

func test_lan_host_damage_death_respawn() -> void:
	# Sandbox blocks UDP send (EPERM), so ENet loopback cannot run
	# here; this exercises the host-authoritative LAN logic through
	# the same handlers/RPC-local path a real peer triggers.
	var scene: Node = load("res://variant/chafmere_main.tscn").instantiate()
	add_child_autofree(scene)
	await wait_frames(5)
	scene.net.is_host = true
	scene.net.is_online = true
	scene._start_lan("test host")
	scene._on_peer_connected(4242)
	assert_true(scene._avatars.has(4242), "remote avatar created")
	assert_eq(scene._hp_by_peer[4242], 100.0)
	scene._on_damage_request(4242, 34.0, 1)
	assert_eq(scene._hp_by_peer[4242], 66.0)
	scene._on_damage_request(4242, 200.0, 1)
	assert_true(scene._dead_by_peer[4242], "peer dead at 0 hp")
	assert_eq(scene._score, 1, "killer score via health broadcast")
	scene._on_remote_state(4242, Vector3(3, 0, 3), 1.0, 0.0)
	await wait_seconds(3.0)
	assert_false(scene._dead_by_peer[4242], "respawned after timer")
	assert_eq(scene._hp_by_peer[4242], 100.0)
	scene._on_peer_disconnected(4242)
	await wait_frames(2)
	assert_false(scene._avatars.has(4242), "avatar removed on leave")

func test_training_dummy_hitscan_kill() -> void:
	var scene: Node = load("res://variant/chafmere_main.tscn").instantiate()
	add_child_autofree(scene)
	await wait_frames(5)
	scene.start_training()
	var dummy: TargetDummy = scene._targets[0]
	dummy.patrol_range = 0.0
	dummy.position = Vector3(-12, 0, 0)
	dummy._home = dummy.position
	scene.player.global_position = Vector3(-18, 0.2, 0)
	scene.player.set("camera_rotation", Vector2(PI / 2.0, 0.15))
	scene.player.rotation = Vector3(0, -PI / 2.0, 0)
	(scene.player.get_node("Camera") as Node3D).rotation = \
		Vector3(-0.15, 0, 0)
	get_tree().root.size = Vector2i(1920, 1080)
	await wait_seconds(1.0)
	for i in 4:
		scene.wsm.shoot()
		await wait_seconds(0.25)
	assert_true(dummy.health <= 0.0 or scene._score >= 1,
		"dummy killed by hitscan, hp=%s score=%s"
		% [dummy.health, scene._score])
