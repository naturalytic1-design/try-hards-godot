# Verify the Dec 11 viewmodel fixes (audit + Blood Strike) on renders:
# ADS sight on the crosshair, reload mag staged at mid-frame, sprint
# gun below the frame. Saves ads.png / reload.png / sprint.png and
# prints the measurements (all through vm_screen_frac, viewmodel FOV).
# Run: xvfb-run -a godot --path . -s res://tools/verify_smg_fixes.gd --rendering-driver opengl3
extends SceneTree

const OUT_DIR := "/home/hatch/workspace/try-hards-godot/out/smg-direct"
const SIGHT_SKEL := Vector3(-0.067369, 0.140009, 0.179157) # rear sight top, skeleton space (probe_smg_meshes)
const STEP := 1.0 / 60.0


func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1920, 1080)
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
	var movement: Node = load("res://scripts/player_movement.gd").new()
	# NOT added to the tree: its _process would recompute
	# is_tac_sprinting from input and overwrite the flag we set.
	# The viewmodel only reads its vars (speed, is_tac_sprinting,
	# view_rig, current_pose), which work fine off-tree.
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0.0, 0.9, 0.0)
	movement.add_child(shape)
	for i in 10:
		await process_frame
	vm.setup(null, movement, feel_script.new(), cam)
	for i in 10:
		await process_frame
	var skel: Skeleton3D = vm.get("_smg_skel")
	var pbody_idx: int = vm.get("_smg_pbody_idx")
	# True rest PBody pose (reset the bones before any clip moves them).
	skel.reset_bone_poses()
	var pbody_rest: Transform3D = skel.get_bone_global_pose(pbody_idx)
	# Idle-mid, frozen (the hip baseline for every state below).
	vm.set("_smg_clip", "")
	vm.get("_smg_player").play("Rig|KDW_DPose_Idle")
	vm.get("_smg_player").seek(0.82)
	vm.get("_smg_player").speed_scale = 0.0
	for i in 40:
		await process_frame
		vm._process(STEP)

	# Sight offset in gun-root space (for ADS_POS tuning): the sight
	# is rigidly attached to the gun, so ADS_POS must place the gun
	# root at (-sight_offset.x, -sight_offset.y, z) to centre it.
	var sight_w_hip: Vector3 = skel.global_transform * ((skel.get_bone_global_pose(pbody_idx) * pbody_rest.affine_inverse()) * SIGHT_SKEL)
	var gun_root: Node3D = vm.get("_gun_root")
	var muzzle_node: Node3D = vm.get("muzzle")
	print("VERIFYFIXES HIP: sight_gunroot=%s muzzle_gunroot=%s" % [
		str(gun_root.to_local(sight_w_hip)), str(muzzle_node.position)])
	# --- ADS: sight on the crosshair, gun low in frame ---
	vm.set_ads(true)
	for i in 40:
		await process_frame
		vm._process(STEP)
	# SKINNED sights (2026-12-11): PBody-delta bone math does NOT match
	# the rendered gun on this rig (broken IBMs) — the old _sight_screen
	# put the marker at centre while the visible sight was off-screen.
	# Measure the sights the way the renderer does (skinning formula).
	var skinned: Dictionary = _skinned_sights(vm, skel)
	var sight: Vector2 = skinned["rear_screen"]
	var sight_f: Vector2 = skinned["front_screen"]
	var muzzle: Node3D = muzzle_node
	var ms_ads: Vector2 = vm.vm_screen_frac(cam, muzzle.global_position)
	var sight_px: float = Vector2((sight.x - 0.5) * 1920.0, (sight.y - 0.5) * 1080.0).length()
	var sight_f_px: float = Vector2((sight_f.x - 0.5) * 1920.0, (sight_f.y - 0.5) * 1080.0).length()
	print("VERIFYFIXES ADS: sight=(%.3f, %.3f) sight_off_cross=%.1fpx front=(%.3f, %.3f) front_off_cross=%.1fpx muzzle=(%.3f, %.3f) hands=%s" % [
		sight.x, sight.y, sight_px, sight_f.x, sight_f.y, sight_f_px, ms_ads.x, ms_ads.y, str(_hand_centre(vm, cam, skel))])
	_save(root, "ads.png")
	vm.set_ads(false)
	for i in 20:
		await process_frame
		vm._process(STEP)

	# --- Reload mid-frame (t=0.5): mag staged, hand on mag ---
	# Do NOT manually call vm._process here: the engine already calls
	# it once per frame, and a manual call would advance _reload_t at
	# 2x while the AnimationPlayer (driven by the engine) advances
	# 1x, desyncing the clip from the timer. Just await frames and
	# read the actual _reload_t.
	# The HIP section froze the player (speed_scale=0) at idle-mid —
	# restore it here, or the reload clip never advances and the
	# skeleton stays at rest (hand_L_to_Pmag 0.340) while _reload_t
	# runs on: that is what the last two verify runs measured.
	vm.get("_smg_player").speed_scale = 1.0
	vm.play_reload(2.3)
	for i in 200:
		await process_frame
		if float(vm.get("_reload_t")) >= 1.15:
			break
	vm.get("_smg_player").speed_scale = 0.0
	for i in 3:
		await process_frame
	var pmag: Vector3 = _bone_world(skel, "Pmag_061")
	var hand_l: Vector3 = _bone_world(skel, "Hand_L_016")
	var mag_screen: Vector2 = vm.vm_screen_frac(cam, pmag)
	var hl_mag: float = hand_l.distance_to(pmag)
	print("VERIFYFIXES RELOAD: mag_screen=(%.3f, %.3f) hand_L_to_Pmag=%.3f hands=%s muzzle=%s" % [
		mag_screen.x, mag_screen.y, hl_mag, str(_hand_centre(vm, cam, skel)), str(vm.vm_screen_frac(cam, muzzle.global_position))])
	_save(root, "reload.png")
	vm.get("_smg_player").speed_scale = 1.0
	vm.set("_reloading", false)
	vm.set("_reload_t", 0.0)
	for i in 20:
		await process_frame
		vm._process(STEP)

	# --- Sprint: gun below the frame ---
	movement.set("is_tac_sprinting", true)
	for i in 40:
		await process_frame
		vm._process(STEP)
	var hc_sprint: Vector2 = _hand_centre(vm, cam, skel)
	var ms_sprint: Vector2 = vm.vm_screen_frac(cam, muzzle.global_position)
	print("VERIFYFIXES SPRINT: hands=%s muzzle=%s sprint_blend=%.2f tac_blend=%.2f" % [
		str(hc_sprint), str(ms_sprint), float(vm.get("_sprint_blend")), float(vm.get("_tac_blend"))])
	_save(root, "sprint.png")
	print("VERIFYFIXES DONE")
	quit(0)


## Skinned sight positions (rear + front tops of Object_93), screen fracs.
## PBody-delta bone math does NOT reproduce this rig's rendered mesh
## (broken IBMs) — the sight LINE must be measured by skinning, the
## way the renderer does it. See tools/probe_ads_skin.gd.
func _skinned_sights(vm: Node, skel: Skeleton3D) -> Dictionary:
	var rig: Node = vm.get("_smg_rig")
	var mi93: MeshInstance3D = _find_named(rig, "Object_93") as MeshInstance3D
	if mi93 == null:
		return {"rear_screen": Vector2(-1, -1), "front_screen": Vector2(-1, -1)}
	var rear_w: Vector3 = _skin_top(mi93, skel, -0.02, 0.30)
	var front_w: Vector3 = _skin_top(mi93, skel, 0.30, 0.62)
	return {
		"rear_screen": _screen_frac(vm, rear_w),
		"front_screen": _screen_frac(vm, front_w),
	}


## Highest (max y, rest skeleton space) vertex of mi in z range [z0, z1),
## skinned with the LIVE bone poses, returned in world space.
func _skin_top(mi: MeshInstance3D, skel: Skeleton3D, z0: float, z1: float) -> Vector3:
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var skel_xf: Transform3D = skel.global_transform
	var skel_inv: Transform3D = skel_xf.affine_inverse()
	var best_idx: int = -1
	var best_y: float = -1e9
	for i in verts.size():
		var p: Vector3 = skel_inv * mi.global_transform * verts[i]
		if p.z >= z0 and p.z < z1 and p.y > best_y:
			best_y = p.y
			best_idx = i
	if best_idx < 0:
		return Vector3.ZERO
	var v: Vector3 = verts[best_idx]
	var skin: Skin = mi.skin
	var acc: Vector3 = Vector3.ZERO
	var wsum: float = 0.0
	if skin != null:
		for k in 4:
			var w: float = weights[best_idx * 4 + k]
			if w <= 0.0:
				continue
			var bind: int = bones[best_idx * 4 + k]
			if bind < 0 or bind >= skin.get_bind_count():
				continue
			var b: int = skin.get_bind_bone(bind)
			if b < 0:
				continue
			var ibm: Transform3D = skin.get_bind_pose(bind)
			acc += (skel.get_bone_global_pose(b) * ibm * v) * w
			wsum += w
	if wsum <= 0.0:
		return mi.global_transform * v
	return skel_xf * (acc / wsum)


func _find_named(n: Node, target: String) -> Node:
	if n == null:
		return null
	if str(n.name) == target:
		return n
	for c in n.get_children():
		var r: Node = _find_named(c, target)
		if r != null:
			return r
	return null


func _screen_frac(vm: Node, world_pos: Vector3) -> Vector2:
	var cam: Camera3D = vm.get("_camera") as Camera3D
	if cam == null:
		cam = vm.get_parent() as Camera3D
	return vm.vm_screen_frac(cam, world_pos)


func _hand_centre(vm: Node, cam: Camera3D, skel: Skeleton3D) -> Vector2:
	var hr: Vector3 = _bone_world(skel, "Hand_R_00")
	var hl: Vector3 = _bone_world(skel, "Hand_L_016")
	var a: Vector2 = vm.vm_screen_frac(cam, hr)
	var b: Vector2 = vm.vm_screen_frac(cam, hl)
	return Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)


func _bone_world(skel: Skeleton3D, bone_name: String) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone_name)).origin


func _save(root: Window, fname: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("VERIFYFIXES ERR capture null for " + fname)
		return
	var err: Error = img.save_png(OUT_DIR + "/" + fname)
	print("VERIFYFIXES saved " + fname + " err=%d" % err)
