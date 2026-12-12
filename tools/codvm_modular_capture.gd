extends Node3D
## CoD VM + modular part-rig capture: drives real CodVmVariant +
## ViewmodelController. AK slot = AK74U external rig; CAR-15/D9/1911
## = modular DJMaesen part-rig. Writes stills + 15 fps frames.
var frame := 0
var pivot: ViewmodelController
var variant: CodVmVariant
var cross: Label
var cam: Camera3D
var wall: MeshInstance3D
const FPS := 15.0
const OUT := "res://out/codvm-modular/"

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(OUT + still_name + ".png")
		print("still ", still_name)
	frame += 1

## Run controller + modular rig for secs; still_at seconds in.
func run(secs: float, look: Vector2, move: Vector2, aim: bool,
		still_at := -1.0, still_name := "") -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		pivot.update_viewmodel(1.0 / FPS, look, move, aim, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		cross.visible = not aim
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "":
			still_name = ""
		await snap(sn)

func measure(tag: String) -> void:
	var rig := variant._mod_rig
	var fov := pivot.hip_viewmodel_fov if pivot.ads_weight < 0.5 \
		else pivot.ads_viewmodel_fov
	var tan_half := tan(deg_to_rad(fov * 0.5))
	for hp in ["HP_sight", "HP_tip"]:
		var world: Vector3 = (rig.hardpoints[hp] as Marker3D).global_position
		var c: Vector3 = cam.global_transform.affine_inverse() * world
		var px := Vector2(c.x / -c.z / (tan_half * 16.0 / 9.0),
			-c.y / -c.z / tan_half) * Vector2(640.0, 360.0)
		print("MEASURE ", tag, " ", hp, " cam=", c, " px_from_centre=", px,
			" dist=", px.length())
	print("MEASURE ", tag, " palm_errors=", rig.palm_contact_errors(),
		" pivot_pos=", pivot.position, " pivot_rot_deg=", pivot.rotation_degrees)

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(OUT + "frames"))
	var root := Node3D.new()
	add_child(root)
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
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	root.add_child(sun)
	for spec in [[Vector3(-4, 1, -10), Color(0.1, 0.8, 0.9)],
			[Vector3(4, 1.5, -12), Color(0.9, 0.2, 0.6)],
			[Vector3(0, 0.5, -8), Color(0.2, 0.2, 0.25)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3, 3, 1)
		mi.mesh = bm
		mi.position = spec[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		mi.material_override = m
		root.add_child(mi)
	# wall 0.3 m ahead for the wall-clip still (hidden until then)
	wall = MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(4, 4, 0.1)
	wall.mesh = wb
	wall.position = Vector3(0, 0, -0.35)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.45, 0.3, 0.2)
	wall.material_override = wm
	wall.visible = false
	root.add_child(wall)
	cam = Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
	root.add_child(cam)
	cam.current = true
	variant = CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(null, null, null, cam)
	variant.set_process(false)
	pivot = variant._pivot
	pivot.set_process(false)
	variant._mod_rig.auto_advance = false
	variant._mod_rig.set_process(false)
	var hud := CanvasLayer.new()
	hud.layer = 10
	root.add_child(hud)
	cross = Label.new()
	cross.name = "Crosshair"
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 36)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-12, -24)
	hud.add_child(cross)
	for i in 8:
		await get_tree().process_frame
	print("HIERARCHY gun_parts=", variant._mod_rig.gun_parts.get_path(),
		" bone=", variant._mod_rig.weapon_attachment.bone_name,
		" left_ik=", variant._mod_rig.left_arm_ik.root_bone, "->",
		variant._mod_rig.left_arm_ik.tip_bone,
		" marker_parent=", variant._mod_rig.left_hand_grip_marker.get_parent().name)
	# AK74U slot (untouched external rig)
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.AK))
	await run(0.8, Vector2.ZERO, Vector2.ZERO, false, 0.6, "01-ak74u-hip")
	# CAR-15 modular
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5))
	await run(0.8, Vector2.ZERO, Vector2.ZERO, false)
	variant._mod_rig.force_clip("idle")
	await run(0.7, Vector2.ZERO, Vector2.ZERO, false, 0.5, "02-car15-hip")
	measure("car15-hip")
	await run(0.8, Vector2(14, 0), Vector2.ZERO, false, 0.35, "03-car15-sway")
	await run(0.8, Vector2(-14, 0), Vector2(1, -1), false, 0.45, "04-car15-strafe-bob")
	await run(0.6, Vector2.ZERO, Vector2(0, -1), false, 0.4, "05-car15-walk-bob")
	await run(1.0, Vector2.ZERO, Vector2.ZERO, true, 0.85, "06-car15-ads")
	measure("car15-ads")
	pivot.add_recoil_impulse(Vector3(0.002, 0.003, 0.025),
		Vector3(2.2, 0.5, 0.8))
	variant._mod_rig.force_clip("shot")
	await run(0.5, Vector2.ZERO, Vector2.ZERO, true, 0.1, "07-car15-ads-fire")
	await run(0.7, Vector2.ZERO, Vector2.ZERO, false)
	variant._mod_rig.force_clip("idle")
	variant.play_reload(2.3)
	await run(2.3, Vector2.ZERO, Vector2.ZERO, false, 1.15, "08-car15-reload-tactical")
	variant._mod_rig.force_clip("idle")
	await run(0.4, Vector2.ZERO, Vector2.ZERO, false)
	variant.play_reload_full(2.6)
	await run(2.6, Vector2.ZERO, Vector2.ZERO, false, 2.35, "09-car15-reload-empty-rack")
	variant._mod_rig.force_clip("idle")
	await run(0.4, Vector2.ZERO, Vector2.ZERO, false)
	print("OPTIC_OFF ", variant.set_attachment("optic", false))
	await run(0.6, Vector2.ZERO, Vector2.ZERO, false, 0.4, "10-car15-optic-off")
	print("OPTIC_ON ", variant.set_attachment("optic", true))
	await run(0.6, Vector2.ZERO, Vector2.ZERO, false, 0.4, "11-car15-optic-on")
	pivot.set_stance(ViewmodelController.StanceState.SPRINT)
	await run(0.9, Vector2.ZERO, Vector2(0, -1), false, 0.65, "12-car15-sprint")
	pivot.set_stance(ViewmodelController.StanceState.SLIDE)
	await run(0.9, Vector2.ZERO, Vector2(0, -1), false, 0.65, "13-car15-slide")
	pivot.set_stance(ViewmodelController.StanceState.CROUCH)
	await run(0.8, Vector2.ZERO, Vector2.ZERO, false, 0.6, "14-car15-crouch")
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	await run(0.6, Vector2.ZERO, Vector2.ZERO, false)
	wall.visible = true
	await run(0.5, Vector2.ZERO, Vector2.ZERO, false, 0.3, "15-car15-wallclip-0.3m")
	wall.visible = false
	# Madson D9 (GLOCK slot)
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.GLOCK))
	await run(0.8, Vector2.ZERO, Vector2.ZERO, false)
	variant._mod_rig.force_clip("idle")
	await run(0.7, Vector2.ZERO, Vector2.ZERO, false, 0.5, "16-d9-hip")
	measure("d9-hip")
	await run(1.0, Vector2.ZERO, Vector2.ZERO, true, 0.85, "17-d9-ads")
	measure("d9-ads")
	await run(0.6, Vector2.ZERO, Vector2.ZERO, false)
	# Colt 1911
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.COLT1911))
	await run(0.8, Vector2.ZERO, Vector2.ZERO, false)
	variant._mod_rig.force_clip("idle")
	await run(0.7, Vector2.ZERO, Vector2.ZERO, false, 0.5, "18-1911-hip")
	measure("1911-hip")
	print("frames ", frame)
	print("CAPTURE DONE")
	get_tree().quit()
