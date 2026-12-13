extends Node3D
## Weapon-switch proof (Patrick 2026-12-13: changing guns still
## held only AK). Drives REAL paths: loadout equip (WeaponResource
## via main._apply_loadout shape) + combat.swap_weapon() signal.
## Neon map, hip, labelled. Frames+stills out/weapon-switch/.
var frame := 0
var pivot: ViewmodelController
var variant: CodVmVariant
var combat: PlayerCombat
var label: Label
const FPS := 30.0
var out := "res://out/weapon-switch/"

func snap(still_name := "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "frames/f%04d.png" % frame)
	if still_name != "":
		img.save_png(out + still_name + ".png")
		print("still ", still_name)
	frame += 1

func run(secs: float, still_at := -1.0, still_name := "") -> void:
	var steps := int(secs * FPS)
	for i in steps:
		var t := float(i) / FPS
		pivot.update_viewmodel(1.0 / FPS, Vector2.ZERO, Vector2.ZERO, false, true)
		variant.apply_swap_left_release()
		if variant._mod_rig and variant._mod_rig.visible:
			variant._mod_rig.advance(1.0 / FPS)
		var sn := still_name if (still_at >= 0.0 and t >= still_at) else ""
		if sn != "":
			still_name = ""
		await snap(sn)

func show_gun(text: String, slug: String) -> void:
	label.text = text
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	pivot.ads_weight = 0.0
	if variant._mod_rig:
		variant._mod_rig.auto_advance = false
		variant._mod_rig.set_process(false)
		if variant._mod_rig.visible:
			variant._mod_rig.force_clip("idle")
	print("SHOW ", text, " weapon_id=", variant._weapon_id,
		" ak_vis=", variant._ak_rig.visible, " mod_vis=", variant._mod_rig.visible,
		" mod_gun=", variant._mod_rig.weapon_viewmodel_id)
	await run(1.15, 0.85, slug + "-hip")

func equip_loadout(primary: int, secondary: int) -> void:
	var loadout := Loadout.new()
	loadout.primary_kind = primary
	loadout.secondary_kind = secondary
	combat.apply_loadout(loadout)
	# exactly main._apply_loadout's viewmodel hand-off
	variant.tuned_resources = combat.tuned_resources.duplicate()
	variant.set_weapon(combat.tuned_resources[combat.current_weapon])

func _ready() -> void:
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
	ArenaNeon.build_arena(self)
	var cam := Camera3D.new()
	cam.fov = 90
	cam.near = 0.05
	var spawn: Vector3 = ArenaNeon.get_spawn_points()[0]
	cam.position = spawn + Vector3(0, 1.6, 0)
	cam.rotation.y = ArenaNeon.get_spawn_yaws()[0]
	add_child(cam)
	cam.current = true
	combat = PlayerCombat.new()
	add_child(combat)
	variant = CodVmVariant.new()
	cam.add_child(variant)
	variant.setup(combat, null, null, cam)
	variant.set_process(false)
	pivot = variant._pivot
	pivot.set_process(false)
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	var cross := Label.new()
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
	equip_loadout(WeaponDefs.WeaponKind.AK, WeaponDefs.WeaponKind.GLOCK)
	await show_gun("AK74U HIP", "ak74u")
	# Animated from-the-back swaps AK -> D9 -> CAR-15 -> 1911
	# (Patrick 2026-12-13: swing from the back, not on the spot).
	for step in [
		[WeaponDefs.WeaponKind.GLOCK, "RIGHT HAND ONLY FROM BACK -> MADSON D9", "madson-d9"],
		[WeaponDefs.WeaponKind.MP5, "RIGHT HAND ONLY FROM BACK -> CAR-15", "car15"],
		[WeaponDefs.WeaponKind.COLT1911, "RIGHT HAND ONLY FROM BACK -> COLT 1911", "colt-1911"],
		[WeaponDefs.WeaponKind.AK, "RIGHT HAND ONLY FROM BACK -> AK74U", "ak74u-back"],
	]:
		label.text = step[1]
		variant.set_weapon(WeaponResource.load_for_kind(step[0]), true)
		await show_gun(step[1], step[2])
	print("frames ", frame)
	print("CAPTURE DONE weapon-switch")
	get_tree().quit()
