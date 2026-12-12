extends SceneTree
## Diagnostic probe: actual skinned hand mesh vs weapon mesh contact.
## Run: xvfb-run godot --path . --script tools/fpv_contact_probe.gd

const RigScript := preload("res://scripts/fpv_bs_rig.gd")

var rig: Node3D


func _init() -> void:
	_run()


func _run() -> void:
	rig = RigScript.new()
	root.add_child(rig)
	await process_frame
	await process_frame
	var only := OS.get_environment("ONLY")
	for spec in [
		["idle", "idle", 0.0],
		["tactical_contact", "reload", 0.24],
		["tactical_mag_out", "reload", 0.54],
		["tactical_seated", "reload", 0.78],
		["empty_mag_out", "reload_full", 0.48],
		["empty_charge_contact", "reload_full", 0.87],
		["empty_charge_pulled", "reload_full", 0.925],
	]:
		if only != "" and spec[0] != only:
			continue
		rig.force_clip(spec[1])
		rig.player.pause()
		rig.player.seek(float(spec[2]), true)
		for i in 12:
			rig._solve(1.0 / 60.0)
			await process_frame
		for side in ["L", "R"]:
			var wrist: Vector3 = rig.wrist_rig_pos(side)
			var palm: Vector3 = rig.palm_rig_pos(side)
			print("BONES ", spec[0], " ", side, " wrist=", wrist, " palm=", palm,
				" palm-wrist=", palm - wrist)
			for finger in ["thumb", "point", "middle", "ring", "pink"]:
				var pts := []
				for j in range(1, 5):
					for i in rig.skeleton.get_bone_count():
						if rig.skeleton.get_bone_name(i).begins_with("%s_%s%d_" % [side, finger, j]):
							pts.append(rig._bone_rig_xf(i).origin)
							break
				print("  ", side, "_", finger, " ", pts)
		print("CUFF ", rig._cuff_local)
		print("ANATOMY ", rig.anatomy_metrics())
		print("POSE_DATA loaded=", rig.pose_data_loaded)
		print("\nSTATE ", spec[0], " weights=", rig.interaction_weights(),
			" palm_errors=", rig.palm_contact_errors(),
			" mag_offset=", rig.mag_offset, " charge_offset=", rig.charge_offset)
		if OS.get_environment("SKIP_METRICS") == "1":
			continue
		var metrics: Dictionary = rig.mesh_contact_metrics()
		for key in metrics.keys():
			var m: Dictionary = metrics[key]
			if not m.get("available", false):
				print("  ", key, " UNAVAILABLE")
				continue
			print("  %-22s min=%.4f p10=%.4f patch3=%d patch5=%d behind95=%.4f pen95=%.4f penmax=%.4f pen2mm=%d parity=%d/%d" % [
				key, m["min_m"], m["p10_m"], m["patch_3mm"], m["patch_5mm"],
				m["behind_p95_m"], m.get("pen_p95_m", -1.0), m.get("pen_max_m", -1.0),
				m.get("pen_count_2mm", -1), m.get("parity_inside", -1), m.get("parity_checked", -1)])
	quit(0)
