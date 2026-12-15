extends Node3D
## FPV polish before/after capture (Patrick 2026-12-15): one
## continuous sequence, same for before and after. All 4 guns
## hip/ADS, CAR-15 sprint/tac/slide/dive, tactical vs empty
## reload, animated swap. Frames + stills + MEASURE lines
## (hardpoint px from centre at 1280x720, rig identity).
## Usage: godot --path . tools/fpv_polish_capture.tscn -- --out=before
var frame := 0
var pivot: ViewmodelController
var variant: CodVmVariant
var cross: Label
var cam: Camera3D
var label: Label
const FPS := 9.0
var out := "res://out/fpv-polish/before/"
var cam_home := Vector3.ZERO
var cam_yaw := 0.0

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(out + "frames/f%04d.jpg" % frame, 0.75)
	if still_name != "":
		img.save_png(out + still_name + ".png")
		print("still ", still_name)
	frame += 1

func run(secs: float, aim: bool, still_at := -1.0, still_name := "",
		move := Vector2.ZERO) -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, move, aim, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		if variant._player and variant._ak_rig and variant._ak_rig.visible:
			variant._player.advance(1.0 / FPS)
		variant.advance_anim(1.0 / FPS)
		variant.apply_swap_left_release()
		cross.visible = not aim and pivot.ads_weight < 0.5
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "":
			still_name = ""
		await snap(sn)

func equip(kind: int) -> void:
	variant.set_weapon(GunData.load_for_kind(kind))
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	pivot.ads_weight = 0.0
	if variant._mod_rig:
		variant._mod_rig.auto_advance = false
		variant._mod_rig.set_process(false)
		variant._mod_rig.force_clip("idle")
	if variant._player:
		variant._player.callback_mode_process = \
			AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		variant._play("IDLE")

func measure(tag: String) -> void:
	var using_ak: bool = variant._using_ak
	var rig_name := "AK74U-external" if using_ak else "modular-DJMaesen"
	var meshes := 0
	var rig: Node = variant._ak_rig if using_ak else variant._mod_rig
	if rig:
		meshes = rig.find_children("*", "MeshInstance3D", true, false).size()
	print("MEASURE ", tag, " rig=", rig_name, " meshes=", meshes,
		" pivot_pos=", pivot.position, " pivot_rot=", pivot.rotation_degrees,
		" vm_fov=", pivot.current_vm_fov(), " world_fov=", cam.fov,
		" ads_w=", pivot.ads_weight)
	if using_ak or variant._mod_rig == null:
		return
	var fov := pivot.current_vm_fov()
	var tan_half := tan(deg_to_rad(fov * 0.5))
	var pts := {}
	for hp in ["HP_tip", "HP_sight", "HP_sight_front", "HP_barrel_base"]:
		var world: Vector3 = variant._mod_rig.hardpoints[hp].global_position
		var vm_cam := pivot.get_parent() as Camera3D
		var c: Vector3 = vm_cam.global_transform.affine_inverse() * world
		var px := Vector2(640.0 + (c.x / -c.z) / (tan_half * 16.0 / 9.0) * 640.0,
			360.0 - (c.y / -c.z) / tan_half * 360.0)
		pts[hp] = px
		print("MEASURE ", tag, " ", hp, " px=", px,
			" offset_from_centre=", px - Vector2(640, 360))
	var a: Vector2 = pts["HP_barrel_base"]
	var b: Vector2 = pts["HP_tip"]
	if (b - a).length() > 0.01:
		print("MEASURE ", tag, " bore_line_dist_px=",
			absf((b - a).cross(Vector2(640, 360) - a)) / (b - a).length())
	print("MEASURE ", tag, " palm_errors=", variant._mod_rig.palm_contact_errors())

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://out/fpv-polish/" + a.trim_prefix("--out=") + "/"
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(out + "frames"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.15, 0.3, 0.55)
	mat.ground_bottom_color = Color(0.05, 0.05, 0.1)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	add_child(sun)
	ArenaNeon.build_arena(self)
	var spawns := ArenaNeon.get_spawn_points()
	var yaws := ArenaNeon.get_spawn_yaws()
	cam = Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
	cam_home = spawns[0] + Vector3(0, 1.62, 0)
	cam_yaw = yaws[0]
	cam.position = cam_home
	cam.rotation.y = cam_yaw
	add_child(cam)
	cam.current = true
	variant = CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	pivot = variant._pivot
	pivot.set_process(false)
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	cross = Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 36)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-12, -24)
	hud.add_child(cross)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 40)
	label.position = Vector2(30, 20)
	hud.add_child(label)
	for i in 10:
		await get_tree().process_frame
	for spec in [["AK74U", WeaponDefs.WeaponKind.AK, "ak74u"],
			["CAR-15", WeaponDefs.WeaponKind.MP5, "car15"],
			["Madson D9", WeaponDefs.WeaponKind.GLOCK, "d9"],
			["Colt 1911", WeaponDefs.WeaponKind.COLT1911, "1911"]]:
		equip(spec[1])
		label.text = spec[0] + "  HIP"
		await run(0.9, false, 0.65, spec[2] + "-hip")
		measure(spec[2] + "-hip")
		label.text = spec[0] + "  ADS"
		await run(1.1, true, 0.8, spec[2] + "-ads")
		measure(spec[2] + "-ads")
		await run(0.5, false)
	# CAR-15 movement presentation
	equip(WeaponDefs.WeaponKind.MP5)
	label.text = "CAR-15  SPRINT"
	pivot.set_stance(ViewmodelController.StanceState.SPRINT)
	await run(1.0, false, 0.75, "car15-sprint", Vector2(0, -1))
	label.text = "CAR-15  TAC SPRINT"
	pivot.set_stance(ViewmodelController.StanceState.TAC_SPRINT)
	await run(1.0, false, 0.75, "car15-tac", Vector2(0, -1))
	label.text = "CAR-15  SLIDE"
	pivot.set_stance(ViewmodelController.StanceState.SLIDE)
	cam.position = cam_home + Vector3(0, -0.55, 0)
	cam.rotation.z = deg_to_rad(7.0)
	await run(1.0, false, 0.75, "car15-slide", Vector2(0, -1))
	label.text = "CAR-15  DIVE"
	# Dive has no StanceState yet (before) / DIVE stance (after);
	# drive whichever exists so the same tool runs both sides.
	var dive_stance: int = ViewmodelController.StanceState.get(
		"DIVE", ViewmodelController.StanceState.PRONE)
	pivot.set_stance(dive_stance as ViewmodelController.StanceState)
	cam.position = cam_home + Vector3(0, -1.05, 0)
	cam.rotation.z = 0.0
	cam.rotation.x = deg_to_rad(-6.0)
	await run(1.0, false, 0.75, "car15-dive", Vector2(0, -1))
	cam.position = cam_home
	cam.rotation = Vector3(0, cam_yaw, 0)
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	await run(0.6, false)
	# Reloads: tactical vs empty, CAR-15 then AK
	label.text = "CAR-15  RELOAD TACTICAL"
	variant.play_reload(2.0)
	await run(2.1, false, 1.1, "car15-reload-tac")
	label.text = "CAR-15  RELOAD EMPTY"
	variant.play_reload_full(2.6)
	await run(2.7, false, 2.35, "car15-reload-empty")
	equip(WeaponDefs.WeaponKind.AK)
	await run(0.7, false)
	label.text = "AK74U  RELOAD TACTICAL"
	variant.play_reload(2.3)
	await run(2.4, false, 1.2, "ak74u-reload-tac")
	label.text = "AK74U  RELOAD EMPTY"
	variant.play_reload_full(2.9)
	await run(3.0, false, 2.6, "ak74u-reload-empty")
	# Animated swap AK -> CAR-15 -> 1911
	label.text = "SWAP  AK -> CAR-15"
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5), true)
	await run(1.3, false, 0.35, "swap-ak-car15")
	label.text = "SWAP  CAR-15 -> 1911"
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.COLT1911), true)
	await run(1.3, false, 0.35, "swap-car15-1911")
	label.text = "Colt 1911  HIP"
	await run(0.8, false, 0.6, "1911-after-swap")
	print("frames ", frame)
	print("CAPTURE DONE")
	get_tree().quit()
