extends SceneTree

const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
## Measure TPS gun-in-hands: hand bone origins vs rifle prop grip /
## handguard / muzzle world points per state. Run:
## godot --headless --path . -s tools/tps_grip_probe.gd
var anim: CharacterAnimation
var body: Node3D

func _init() -> void:
	body = Node3D.new()
	root.add_child(body)
	anim = CharacterAnimation.new()
	body.add_child(anim)
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var extra: AnimationLibrary = SharedAnimLibraries.shared_library("extra")
	anim.setup(rig_scene, extra, null)
	var rig: Node = anim.get_child(0)
	if rig is Node3D:
		(rig as Node3D).rotation.y = PI
	anim.set_manual_advance_step(1.0 / 30.0)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_run()

func _bone(n: String) -> Vector3:
	var sk: Skeleton3D = anim.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin

func _marker(n: String) -> Vector3:
	var m: Node3D = anim.get("_" + n + "_marker")
	return m.global_position if m else Vector3(999, 999, 999)

func _report(label: String) -> void:
	# settle bone attachments
	await process_frame
	await process_frame
	var hr := _bone("hand_r")
	var hl := _bone("hand_l")
	var grip := _marker("grip")
	var fore := _marker("foregrip")
	var muz := _marker("muzzle")
	var head := _bone("Head")
	print("[GRIPPROBE] %s R->grip=%.3f L->fore=%.3f spread=%.3f muzzle_dir=%s hr=%s hl=%s grip=%s fore=%s muz=%s head_y=%.2f" % [
		label, hr.distance_to(grip), hl.distance_to(fore), hr.distance_to(hl),
		str((muz - grip).normalized().snapped(Vector3.ONE * 0.01)),
		str(hr.snapped(Vector3.ONE * 0.01)), str(hl.snapped(Vector3.ONE * 0.01)),
		str(grip.snapped(Vector3.ONE * 0.01)), str(fore.snapped(Vector3.ONE * 0.01)),
		str(muz.snapped(Vector3.ONE * 0.01)), head.y])

func _drive(label: String, speed: float, state: int, ads: bool, dir: Vector2, secs: float = 2.0) -> void:
	var steps := int(secs * 30.0)
	for i in steps:
		anim.drive_remote(speed, state, ads, dir)
		anim.anim_tree.advance(1.0 / 30.0)
		anim.pump_modifiers()
	await _report(label)

func _run() -> void:
	await process_frame
	var M := CharacterAnimation.RemoteState.MOVE
	var I := CharacterAnimation.RemoteState.IDLE
	await _drive("idle", 0.0, I, false, Vector2(0, 1))
	await _drive("walk", 2.0, M, false, Vector2(0, 1))
	await _drive("run", 5.5, M, false, Vector2(0, 1))
	await _drive("strafe_l", 3.0, M, false, Vector2(-1, 0))
	await _drive("strafe_r", 3.0, M, false, Vector2(1, 0))
	await _drive("ads_idle", 0.0, I, true, Vector2(0, 1))
	await _drive("ads_walk", 2.0, M, true, Vector2(0, 1))
	await _drive("ads_strafe_l", 2.0, M, true, Vector2(-1, 0))
	await _drive("ads_back", 2.0, M, true, Vector2(0, -1))
	# reload
	for i in 90:
		anim.drive_remote(0.0, I, true)
		if i == 5:
			anim.play_reload(true)
		anim.anim_tree.advance(1.0 / 30.0)
		anim.pump_modifiers()
		if i == 45:
			await _report("reload_mid")
	await _report("reload_end")
	var sk: Skeleton3D = anim.skeleton
	var b := sk.global_transform.basis * sk.get_bone_global_pose(sk.find_bone("hand_r")).basis
	print("[GRIPPROBE] hand_r basis x=", b.x.snapped(Vector3.ONE*0.01), " y=", b.y.snapped(Vector3.ONE*0.01), " z=", b.z.snapped(Vector3.ONE*0.01))
	print("[GRIPPROBE] DONE")
	quit()
