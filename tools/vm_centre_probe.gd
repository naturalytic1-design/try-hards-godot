extends Node3D
## Protected-centre probe (Patrick guide): renders the REAL
## CodVmVariant against a solid green background (no world geometry,
## no crosshair) and measures the viewmodel's actual rendered pixel
## bounds per animation state — skinned meshes included, unlike AABB
## math. Reports bounds as screen fractions plus intrusion pixel
## counts for candidate protected rects around the crosshair.
## ADS is exempt from intrusion (sight belongs on axis); its sight
## hardpoint projection is reported instead.
## Run: xvfb-run -a godot --path . tools/vm_centre_probe.tscn
## Stills -> out/vm-centre/ (clean; overlay drawn by caller).
const OUT := "res://out/vm-centre/"
const W := 1280
const H := 720
const DT := 1.0 / 20.0
# Candidate protected rects (x0,y0,x1,y1) in screen fractions.
const RECTS := {
	"A_44_56_40_60": Rect2(0.44, 0.40, 0.12, 0.20),
	"B_46_54_43_57": Rect2(0.46, 0.43, 0.08, 0.14),
	"C_44_56_36_56": Rect2(0.44, 0.36, 0.12, 0.20),
	"D_protected": Rect2(0.44, 0.38, 0.12, 0.18), # ViewmodelController.PROTECTED_CENTRE
}
var cam: Camera3D
var variant: CodVmVariant
var pivot: ViewmodelController
var _still_at := -1.0
var _still_name := ""
var _cur := {}
var _label := ""

func _ready() -> void:
	get_window().size = Vector2i(W, H)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 1, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.9, 0.9)
	env.ambient_light_energy = 1.0
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	add_child(sun)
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
	if variant._player:
		variant._player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for i in 6:
		await get_tree().process_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for spec in [["ak", WeaponDefs.WeaponKind.AK],
			["car15", WeaponDefs.WeaponKind.MP5],
			["d9", WeaponDefs.WeaponKind.GLOCK],
			["1911", WeaponDefs.WeaponKind.COLT1911]]:
		if only == "" or only == spec[0]:
			await _weapon_suite(spec[0], spec[1])
	if only != "" and only != "swap":
		print("PROBE DONE")
		get_tree().quit()
		return
	# Swap both ways (controller swing + midpoint equip + draw clip).
	variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.AK))
	await _run("swap_ak_to_car15", 1.1, false, 0.30, "swap-mid")
	await _run("swap_car15_to_ak", 1.1, false, 0.30, "swap-back-mid")
	print("PROBE DONE")
	get_tree().quit()

func _weapon_suite(tag: String, kind: int) -> void:
	variant.set_weapon(GunData.load_for_kind(kind))
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	await _run(tag + "_draw", 0.8, false, 0.25, tag + "-draw")
	variant._play("IDLE")
	if variant._mod_rig.visible:
		variant._mod_rig.force_clip("idle")
	await _run(tag + "_hip_idle", 0.6, false, 0.4, tag + "-hip")
	_measure_hip(tag)
	await _run(tag + "_ads", 1.2, true, 1.0, tag + "-ads")
	_measure_sight(tag)
	await _run(tag + "_ads_out", 0.6, false)
	variant.play_inspect()
	await _run(tag + "_inspect", 3.4, false, 1.6, tag + "-inspect")
	variant._play("IDLE")
	if variant._mod_rig.visible:
		variant._mod_rig.force_clip("idle")
	await _run(tag + "_settle", 0.4, false)
	variant.play_reload(2.3)
	await _run(tag + "_reload", 2.4, false, 1.1, tag + "-reload")
	variant.play_reload_full(2.6)
	await _run(tag + "_reload_full", 2.7, false, 2.3, tag + "-reload-full")
	variant._play("IDLE")
	if variant._mod_rig.visible:
		variant._mod_rig.force_clip("idle")
	await _run(tag + "_settle2", 0.4, false)
	for stance in [ViewmodelController.StanceState.SPRINT,
			ViewmodelController.StanceState.TAC_SPRINT,
			ViewmodelController.StanceState.SLIDE,
			ViewmodelController.StanceState.CROUCH,
			ViewmodelController.StanceState.PRONE]:
		pivot.set_stance(stance)
		await _run(tag + "_stance_" + str(stance), 0.8, false, 0.6,
			tag + "-stance" + str(stance))
	pivot.set_stance(ViewmodelController.StanceState.IDLE_WALK)
	await _run(tag + "_stance_back", 0.6, false)
	if variant.has_method("play_melee"):
		variant.play_melee(0.6)
		await _run(tag + "_melee", 0.8, false, 0.3, tag + "-melee")
	else:
		print("MELEE ", tag, " no play_melee on CodVmVariant")

## Hip alignment: muzzle/bore + sight offset from centre in px
## at 1280x720 (target: tip +65 px right, below centre, bore
## line through crosshair). Modular rig hardpoints; AK has no
## hardpoint, so its muzzle is read off the still by eye.
func _measure_hip(tag: String) -> void:
	if not variant._mod_rig.visible:
		print("HIP_ALIGN ", tag, " no hardpoint (AK authored rig)")
		return
	var fov := pivot.hip_viewmodel_fov
	var tan_half := tan(deg_to_rad(fov * 0.5))
	var pts := {}
	for hp in ["HP_tip", "HP_sight", "HP_sight_front", "HP_barrel_base"]:
		var world: Vector3 = variant._mod_rig.hardpoints[hp].global_position
		var c: Vector3 = cam.global_transform.affine_inverse() * world
		var frac := Vector2(0.5 + (c.x / -c.z) / (tan_half * 16.0 / 9.0) * 0.5,
			0.5 - (c.y / -c.z) / tan_half * 0.5)
		pts[hp] = frac * Vector2(W, H)
		var off: Vector2 = pts[hp] - Vector2(W, H) * 0.5
		print("HIP_ALIGN ", tag, " ", hp, " frac=", frac,
			" offset_px=", off, " dist=", off.length())
	var a: Vector2 = pts["HP_barrel_base"]
	var b: Vector2 = pts["HP_tip"]
	var bore_dist: float = absf((b - a).cross(Vector2(W, H) * 0.5 - a)) / (b - a).length()
	print("HIP_ALIGN ", tag, " bore_line_dist_px=", bore_dist)

func _measure_sight(tag: String) -> void:
	var fov := pivot.ads_viewmodel_fov
	var tan_half := tan(deg_to_rad(fov * 0.5))
	if variant._mod_rig.visible and variant._mod_rig.hardpoints.has("HP_sight"):
		var world: Vector3 = variant._mod_rig.hardpoints["HP_sight"].global_position
		var c: Vector3 = cam.global_transform.affine_inverse() * world
		var frac := Vector2(0.5 + (c.x / -c.z) / (tan_half * 16.0 / 9.0) * 0.5,
			0.5 - (c.y / -c.z) / tan_half * 0.5)
		print("SIGHT ", tag, " frac=", frac, " cam=", c, " fov=", fov)
	else:
		print("SIGHT ", tag, " no hardpoint (AK authored rig) pivot=",
			pivot.position, " rot=", pivot.rotation_degrees)

func _run(label: String, secs: float, aim: bool, still_at := -1.0,
		still_name := "") -> void:
	_label = label
	_cur = {"minx": 1.0, "miny": 1.0, "maxx": 0.0, "maxy": 0.0,
		"frames": 0}
	for r in RECTS:
		_cur[r] = 0
		_cur[r + "_maxframe"] = 0
	if label == "swap_ak_to_car15":
		variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.MP5), true)
	elif label == "swap_car15_to_ak":
		variant.set_weapon(GunData.load_for_kind(WeaponDefs.WeaponKind.AK), true)
	var steps := int(secs / DT)
	var shot := false
	for i in steps:
		var t := float(i) * DT
		pivot.update_viewmodel(DT, Vector2.ZERO, Vector2.ZERO, aim, true)
		if variant._mod_rig.visible:
			variant._mod_rig.advance(DT)
		if variant._player and variant._ak_rig.visible:
			variant._player.advance(DT)
		variant.advance_anim(DT)
		variant.apply_swap_left_release()
		await get_tree().process_frame
		_analyse()
		if still_name != "" and not shot and t >= still_at:
			shot = true
			var img := get_viewport().get_texture().get_image()
			img.save_png(OUT + still_name + ".png")
	print("BOUNDS ", label,
		" x=[%.3f,%.3f] y=[%.3f,%.3f]" % [_cur.minx, _cur.maxx, _cur.miny, _cur.maxy],
		" intrA_max=", _cur["A_44_56_40_60_maxframe"],
		" intrB_max=", _cur["B_46_54_43_57_maxframe"],
		" intrC_max=", _cur["C_44_56_36_56_maxframe"],
		" intrD_max=", _cur["D_protected_maxframe"],
		" frames=", _cur.frames)

func _analyse() -> void:
	var img := get_viewport().get_texture().get_image()
	img.resize(W / 4, H / 4, Image.INTERPOLATE_NEAREST)
	var data := img.get_data()
	var fmt := img.get_format()
	var bpp := 4 if fmt == Image.FORMAT_RGBA8 else 3
	var minx := W / 4
	var miny := H / 4
	var maxx := -1
	var maxy := -1
	var counts := {}
	for r in RECTS:
		counts[r] = 0
	# Step 2 px: bounds/intrusion within 2 px, 4x faster.
	for y in range(0, H / 4):
		var row := y * (W / 4) * bpp
		for x in range(0, W / 4):
			var o := row + x * bpp
			var r8 := data[o]
			var g8 := data[o + 1]
			var b8 := data[o + 2]
			# Background is pure green; VM pixel = not green-dominant.
			if g8 > 200 and r8 < 90 and b8 < 90:
				continue
			if x < minx: minx = x
			if x > maxx: maxx = x
			if y < miny: miny = y
			if y > maxy: maxy = y
			var fx := float(x) / (W / 4)
			var fy := float(y) / (H / 4)
			for rn in RECTS:
				var rect: Rect2 = RECTS[rn]
				if rect.has_point(Vector2(fx, fy)):
					counts[rn] += 16 # sampled px -> full-res estimate
	if maxx < 0:
		return
	_cur.minx = minf(_cur.minx, float(minx) / (W / 4))
	_cur.maxx = maxf(_cur.maxx, float(maxx) / (W / 4))
	_cur.miny = minf(_cur.miny, float(miny) / (H / 4))
	_cur.maxy = maxf(_cur.maxy, float(maxy) / (H / 4))
	_cur.frames += 1
	for rn in RECTS:
		_cur[rn] += counts[rn]
		_cur[rn + "_maxframe"] = maxi(_cur[rn + "_maxframe"], counts[rn])
