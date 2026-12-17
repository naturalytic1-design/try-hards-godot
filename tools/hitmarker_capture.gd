extends Control
## Patrick 2026-12-17 hit-confirmation proof: crosshair "+" idle ->
## morph -> X/star body/headshot/kill + damage numbers + ELIMINATED
## on dark and bright backgrounds, plus swap-cache timing.
## Run: xvfb-run -a godot --path . res://tools/hitmarker_capture.tscn
const OUT := "res://out/hitmarker/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var dark := ColorRect.new()
	dark.color = Color(0.10, 0.12, 0.16)
	dark.size = Vector2(960, 1080)
	add_child(dark)
	var bright := ColorRect.new()
	bright.color = Color(0.62, 0.78, 0.94)
	bright.position = Vector2(960, 0)
	bright.size = Vector2(960, 1080)
	add_child(bright)
	# Row 1: idle "+" then mid-morph. Rows 2-4: X/star variants.
	var rows := [
		["IDLE +", -1, 0.0],
		["BODY 10", 0, 10.0],
		["HEADSHOT 20", 1, 20.0],
		["KILL 20", 2, 20.0],
	]
	for side in 2:
		for i in rows.size():
			var centre := Vector2(480.0 + side * 960.0, 150.0 + i * 260.0)
			var hm := Hitmarker.new()
			hm.position = centre - hm.size / 2.0
			hm.scale = Vector2.ONE * 2.4
			add_child(hm)
			if i == 0:
				pass # idle "+"
			else:
				hm.set_variant(i == 2, i == 3)
				hm.hit_pulse(true)
				var dn := FeelDamageNumbers.new()
				add_child(dn)
				dn.show_damage_number(centre + Vector2(120, -10), rows[i][2], i == 3, i == 2)
			var tag := Label.new()
			tag.text = rows[i][0]
			tag.add_theme_font_size_override("font_size", 30)
			tag.add_theme_color_override("font_color",
				Color.WHITE if side == 0 else Color(0.05, 0.08, 0.12))
			tag.position = centre + Vector2(-300, -20)
			add_child(tag)
	var fx := EffectsManager.new()
	add_child(fx)
	fx.kill_confirm()
	var rig := TryHardsFpvBsRig.new()
	add_child(rig)
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for i in 10:
		rig.set_weapon_viewmodel("madson_d9")
		rig.set_weapon_viewmodel("colt_1911")
		rig.set_weapon_viewmodel("car15")
	var swap_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0
	print("[hitmarker-capture] repeat swap avg ms: ", swap_ms,
		" pose_loads=", rig.perf_pose_loads, " library_bakes=", rig.perf_library_bakes)
	rig.queue_free()
	for i in 8:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + "hitmarker-variants.png")
	print("[hitmarker-capture] saved ", OUT, "hitmarker-variants.png")
	get_tree().quit()
