# Seek-scan the SMG Reload_fast clip: when is the mag out, and is
# the left hand on it — so the reload staging lift can be timed to
# the CLIP's mag-out (not the procedural trapezoid, which runs on a
# different schedule).
#
# Method: freeze the AnimationPlayer (speed_scale=0) and SEEK the
# clip directly, one sample per 0.1 s of clip time. This is immune
# to headless time dilation (a real-time sample loop under llvmpipe
# only lands 3-4 frames across a 2.3 s reload, and it timed out
# twice). Distances are skeleton-space, so they do not depend on
# the gun-root transform.
#
# Facts the scan must respect (measured 2026-12-11):
# - The clip is 3.95 s long at 1x (95 frames @ 24 fps), but a combat
#   reload only lasts 2.3 s and play_reload() does NOT rescale the
#   clip — so only the first 58% of the clip ever plays in-game.
#   Clip time == _reload_t (1:1) while the reload runs.
# - The Pmag bone is "Pmag_061" — find_bone("Pmag") returns -1 and
#   get_bone_global_pose(-1) errors (the first probe run measured
#   garbage because of this).
extends SceneTree

const OUT_DIR := "/home/hatch/workspace/try-hards-godot/out/smg-direct"


func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	var wenv := WorldEnvironment.new()
	wenv.environment = env
	root.add_child(wenv)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = false
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 90.0
	cam.near = 0.01
	cam.far = 20.0
	cam.current = true
	root.add_child(cam)
	var vm_script: Script = load("res://scripts/viewmodel.gd")
	var feel_script: Script = load("res://scripts/feel_preset.gd")
	var vm: Node = vm_script.new()
	cam.add_child(vm)
	for i in 10:
		await process_frame
	vm.setup(null, null, feel_script.new(), cam)
	for i in 10:
		await process_frame
	var skel: Skeleton3D = vm.get("_smg_skel")
	var player: AnimationPlayer = vm.get("_smg_player")
	var pmag_idx: int = skel.find_bone("Pmag_061")
	var hand_l_idx: int = skel.find_bone("Hand_L_016")
	var hand_r_idx: int = skel.find_bone("Hand_R_00")
	if pmag_idx < 0 or hand_l_idx < 0 or hand_r_idx < 0:
		print("RELOADSCAN ERR bone lookup failed pmag=%d hand_l=%d hand_r=%d" % [pmag_idx, hand_l_idx, hand_r_idx])
		quit(1)
		return
	var clip: Animation = player.get_animation("Rig|KDW_Reload_fast")
	print("RELOADSCAN clip_len=%.2fs" % clip.length)
	# Rest pose: mag position + hand-on-mag distance at rest.
	player.play("Rig|KDW_DPose_Idle")
	player.seek(0.82, true)
	await process_frame
	await process_frame
	player.speed_scale = 0.0
	var pmag_rest: Vector3 = skel.get_bone_global_pose(pmag_idx).origin
	var hand_l_rest: Vector3 = skel.get_bone_global_pose(hand_l_idx).origin
	print("RELOADSCAN rest hand_L_to_Pmag=%.3f" % hand_l_rest.distance_to(pmag_rest))
	# Seek-scan the reload clip.
	player.speed_scale = 0.0
	player.play("Rig|KDW_Reload_fast")
	var c := 0.0
	while c <= clip.length + 0.001:
		player.seek(minf(c, clip.length), true)
		await process_frame
		await process_frame
		var pmag: Vector3 = skel.get_bone_global_pose(pmag_idx).origin
		var hand_l: Vector3 = skel.get_bone_global_pose(hand_l_idx).origin
		var hand_r: Vector3 = skel.get_bone_global_pose(hand_r_idx).origin
		var exc: float = pmag.distance_to(pmag_rest)
		print("RELOADSCAN clip_t=%.2f hand_L_to_Pmag=%.3f mag_excursion=%.3f hand_R_to_Pmag=%.3f" % [
			c, hand_l.distance_to(pmag), exc, hand_r.distance_to(pmag)])
		c += 0.1
	print("RELOADSCAN DONE")
	quit(0)
