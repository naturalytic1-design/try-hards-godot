extends Node3D
## Mega AR/pistol low5k FPV capture (2026-12-21 retrofit): drives
## real CodVmVariant, equips each class base from GunData, stills
## hip + ADS, prints palm-contact errors + sight px-from-centre.
## Run windowed (not --headless): godot --path . tools/mega_ar_pistol_capture.tscn
var variant: CodVmVariant
var pivot: ViewmodelController
var cam: Camera3D
const OUT := "res://out/mega-ar-pistol/"
const FPS := 15.0
const GUNS := [
	[WeaponDefs.WeaponKind.MEGA_AR, "mega_ar"],
	[WeaponDefs.WeaponKind.AK, "mega_ak"],
	[WeaponDefs.WeaponKind.SHORT_CARBINE, "short_carbine"],
	[WeaponDefs.WeaponKind.SERVICE_PISTOL, "service_pistol"],
]

func snap(still_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + still_name + ".png")
	print("still ", still_name)

func run(secs: float, aim: bool) -> void:
	for i in int(secs * FPS):
		pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, Vector2.ZERO, aim, true)
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		await get_tree().process_frame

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
		print("MEASURE ", tag, " ", hp, " px_from_centre=", px)
	print("MEASURE ", tag, " palm_errors=", rig.palm_contact_errors())

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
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
	var wall := MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(12, 6, 0.1)
	wall.mesh = wb
	wall.position = Vector3(0, 0, -8)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.35, 0.38, 0.42)
	wall.material_override = wm
	add_child(wall)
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
	variant._mod_rig.auto_advance = false
	variant._mod_rig.set_process(false)
	for spec in GUNS:
		var gun := GunData.load_for_kind(spec[0])
		variant.set_weapon(gun)
		await run(1.2, false)
		measure(spec[1] + "_hip")
		await snap(spec[1] + "_hip")
		variant.set_ads(true)
		await run(1.2, true)
		measure(spec[1] + "_ads")
		await snap(spec[1] + "_ads")
		variant.set_ads(false)
		await run(0.5, false)
	print("CAPTURE DONE")
	get_tree().quit()
