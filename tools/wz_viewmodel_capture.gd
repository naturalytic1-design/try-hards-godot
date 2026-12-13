extends Node3D
## Warzone-style viewmodel before/after capture (Patrick 2026-12-13).
## Per gun: hip -> look sway -> ADS transition -> sprint stance -> reload.
## Tag via --tag=before|after. Frames+stills in out/wz-viewmodel/<tag>/.
var frame := 0
var pivot: ViewmodelController
var variant: CodVmVariant
var cross: Label
var cam: Camera3D
var label: Label
var tag := "before"
const FPS := 15.0
var out := ""

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(out + still_name + ".png")
		print("still ", still_name)
	frame += 1

func run(secs: float, aim: bool, still_at := -1.0, still_name := "",
		sway := false, move := Vector2.ZERO) -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		var look := Vector2.ZERO
		if sway:
			look = Vector2(sin(t * 3.2) * 14.0, cos(t * 2.6) * 8.0)
		pivot.update_viewmodel(1.0 / FPS, look, move, aim, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		cross.visible = not aim and pivot.ads_weight < 0.5
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "":
			still_name = ""
		await snap(sn)

func measure(gun: String, state: String) -> void:
	print("MEASURE ", tag, " ", gun, " ", state,
		" pivot_pos=", pivot.position, " pivot_rot=", pivot.rotation_degrees,
		" ads_w=", pivot.ads_weight)
	if variant._mod_rig and variant._mod_rig.visible:
		var rig := variant._mod_rig
		var fov := pivot.hip_viewmodel_fov if state == "hip" else pivot.ads_viewmodel_fov
		var tan_half := tan(deg_to_rad(fov * 0.5))
		var pts := {}
		for hp in ["HP_sight", "HP_tip", "HP_barrel_base"]:
			if rig.hardpoints.has(hp):
				var world: Vector3 = (rig.hardpoints[hp] as Marker3D).global_position
				var c: Vector3 = cam.global_transform.affine_inverse() * world
				pts[hp] = Vector2(c.x / -c.z / (tan_half * 16.0 / 9.0),
					-c.y / -c.z / tan_half) * Vector2(640.0, 360.0)
				print("MEASURE ", tag, " ", gun, " ", state, " ", hp,
					" px_from_centre=", pts[hp])
		if pts.has("HP_barrel_base") and pts.has("HP_tip"):
			var a: Vector2 = pts["HP_barrel_base"]
			var b: Vector2 = pts["HP_tip"]
			if (b - a).length() > 0.01:
				print("MEASURE ", tag, " ", gun, " ", state, " bore_line_px=",
					absf((b - a).cross(-a)) / (b - a).length())
		print("MEASURE ", tag, " ", gun, " ", state,
			" palm_errors=", rig.palm_contact_errors())

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	out = "res://out/wz-viewmodel/" + tag + "/"
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out + "frames"))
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
	for spec in [[Vector3(-4, 1, -10), Color(0.1, 0.8, 0.9)],
			[Vector3(4, 1.5, -12), Color(0.9, 0.2, 0.6)],
			[Vector3(0, 0, -8), Color(0.95, 0.75, 0.1)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3, 3, 1)
		mi.mesh = bm
		mi.position = spec[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		add_child(mi)
	cam = Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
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
	label.add_theme_font_size_override("font_size", 44)
	label.position = Vector2(30, 20)
	hud.add_child(label)
	for i in 8:
		await get_tree().process_frame
	for spec in [["AK74U", "mega_ak"], ["CAR-15", "car15"],
			["Madson D9", "madson_d9"], ["Colt 1911", "colt_1911"]]:
		var gd := GunData.new()
		gd.viewmodel_id = spec[1]
		variant.set_weapon(gd)
		pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
		pivot.ads_weight = 0.0
		if variant._mod_rig:
			variant._mod_rig.auto_advance = false
			variant._mod_rig.set_process(false)
			variant._mod_rig.force_clip("idle")
		var slug: String = spec[0].to_lower().replace(" ", "-")
		label.text = tag.to_upper() + "  " + spec[0] + "  HIP"
		await run(0.8, false, 0.5, slug + "-hip")
		measure(spec[0], "hip")
		label.text = tag.to_upper() + "  " + spec[0] + "  SWAY"
		await run(1.2, false, -1.0, "", true, Vector2(0, -1))
		label.text = tag.to_upper() + "  " + spec[0] + "  ADS"
		await run(1.0, true, 0.7, slug + "-ads")
		measure(spec[0], "ads")
		label.text = tag.to_upper() + "  " + spec[0] + "  SPRINT"
		pivot.set_stance(ViewmodelController.StanceState.SPRINT)
		await run(1.0, false, 0.7, slug + "-sprint", false, Vector2(0, -1))
		pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
		if variant._mod_rig and variant._mod_rig.visible:
			label.text = tag.to_upper() + "  " + spec[0] + "  RELOAD"
			variant._mod_rig.force_clip("reload")
			await run(1.6, false, 0.9, slug + "-reload")
			variant._mod_rig.force_clip("idle")
	print("frames ", frame)
	print("CAPTURE DONE ", tag)
	get_tree().quit()
