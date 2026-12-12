extends SceneTree
## FPV IK validator (Patrick Phase 1+2 combined system): automated
## validation of fpv_bs_rig.gd across states. Emits JSON to
## out/fpv-repair/ik-validation.json. Checks: palm contact error,
## reach margin (shoulder->wrist vs l1+l2), elbow bend angle, elbow
## screen position vs gun silhouette, index-to-trigger, blend ratios,
## finger-rotation accumulation (solve twice -> identical pose),
## unreachable targets, mag seat/offset, charge rack state.
## Run: xvfb-run godot --path . --script tools/fpv_validate.gd

const OUT := "/home/hatch/workspace/try-hards-godot/out/fpv-repair/ik-validation.json"

func _init() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	cam.fov = 77
	cam.current = true
	root.add_child(cam)
	var gun_root := Node3D.new()
	gun_root.position = TryHardsViewmodel.HIP_POS
	gun_root.rotation = TryHardsViewmodel.HIP_ROT_EULER
	root.add_child(gun_root)
	var rig := TryHardsFpvBsRig.new()
	gun_root.add_child(rig)
	await process_frame
	await process_frame
	var report := {"tool": "tools/fpv_validate.gd", "rig_active": rig.active,
		"states": {}, "checks": []}
	var states := [
		["idle", "idle", 0.3, "hip"], ["walk", "walk", 0.25, "hip"],
		["run", "run", 0.25, "hip"], ["ads", "idle", 0.3, "ads"],
		["firing", "shot", 0.15, "hip"],
		["tactical_reload", "reload", 0.5, "hip"],
		["empty_reload_rack", "reload_full", 0.92, "hip"],
		["sprint", "run", 0.25, "sprint"],
	]
	for st in states:
		_apply_pose(gun_root, st[3])
		rig.force_clip(st[1])
		rig.player.pause()
		var len := rig.clip_length(st[1])
		if len > 0.0:
			rig.player.seek(len * float(st[2]), true)
		for i in 20:
			rig._solve(1.0 / 60.0)
			await process_frame
		report["states"][st[0]] = _measure(rig, gun_root)
	# Finger accumulation: solving repeatedly with no clip change must
	# be idempotent (poses set from rest every frame).
	_apply_pose(gun_root, "hip")
	rig.force_clip("idle")
	rig.player.pause()
	rig.player.seek(0.3, true)
	for i in 60: # settle smoothing convergence first
		rig._solve(1.0 / 60.0)
	var snap1 := _pose_snapshot(rig)
	for i in 30:
		rig._solve(1.0 / 60.0)
	var snap2 := _pose_snapshot(rig)
	var max_drift := 0.0
	for i in snap1.size():
		max_drift = maxf(max_drift, (snap1[i] as Vector3).distance_to(snap2[i]))
	report["finger_accumulation_max_drift_m"] = max_drift
	# Bone lengths from transformed skeleton vs solver constants.
	report["bone_lengths"] = {
		"L": [rig._l1["L"], rig._l2["L"]], "R": [rig._l1["R"], rig._l2["R"]]}
	_evaluate(report)
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	for c in report["checks"]:
		print("CHECK ", c["name"], " ", "PASS" if c["pass"] else "FAIL", " ", c["detail"])
	print("VALIDATION DONE -> ", OUT)
	quit(0)

func _apply_pose(gun_root: Node3D, pose: String) -> void:
	match pose:
		"ads":
			gun_root.position = TryHardsViewmodel.ADS_POS
			gun_root.rotation = TryHardsViewmodel.ADS_ROT_EULER
		"sprint":
			gun_root.position = TryHardsViewmodel.HIP_POS + Vector3(0, -0.9, 0)
			gun_root.rotation = TryHardsViewmodel.HIP_ROT_EULER + Vector3(0.3, 0, 0)
		_:
			gun_root.position = TryHardsViewmodel.HIP_POS
			gun_root.rotation = TryHardsViewmodel.HIP_ROT_EULER

func _vm_frac(wp: Vector3) -> Vector2:
	var th := tan(deg_to_rad(77.0 * 0.5))
	var asp := 1280.0 / 720.0
	return Vector2(0.5 + (wp.x / -wp.z) / (th * asp) * 0.5,
		0.5 - (wp.y / -wp.z) / th * 0.5)

func _measure(rig: TryHardsFpvBsRig, gun_root: Node3D) -> Dictionary:
	var palm := rig.palm_contact_errors()
	var gun_xf := Transform3D(Basis.from_euler(rig.clip_rot), rig.clip_pos)
	var out := {
		"palm_error_r_m": palm.x, "palm_error_l_m": palm.y,
		"left_blend": rig.left_blend(),
		"left_charge_blend": rig.left_charge_blend,
		"mag_offset_m": rig.mag_offset.length(),
		"index_tip_to_trigger_m": rig.fingertip_distance(
			"R", "point", gun_xf * TryHardsFpvBsRig.HP_TRIGGER),
		"muzzle_frac": _v2(_vm_frac(rig.hardpoints["HP_tip"].global_position)),
		"sight_frac": _v2(_vm_frac(rig.hardpoints["HP_sight"].global_position)),
	}
	for side in ["L", "R"]:
		var arm_i: int = rig._bones[side + ("_arm_02" if side == "L" else "_arm_025")]
		var elb_i: int = rig._bones[side + ("_elbow_03" if side == "L" else "_elbow_026")]
		var shoulder: Vector3 = rig._bone_rig_xf(arm_i).origin
		var elbow: Vector3 = rig.elbow_rig_pos(side)
		var wrist: Vector3 = rig.wrist_rig_pos(side)
		var reach_max: float = rig._l1[side] + rig._l2[side]
		out["reach_margin_" + side.to_lower() + "_m"] = reach_max - shoulder.distance_to(wrist)
		out["elbow_bend_deg_" + side.to_lower()] = rad_to_deg(
			(elbow - shoulder).angle_to(wrist - elbow))
		out["elbow_frac_" + side.to_lower()] = _v2(
			_vm_frac(gun_root.global_transform * elbow))
		out["wrist_frac_" + side.to_lower()] = _v2(
			_vm_frac(gun_root.global_transform * wrist))
	return out

func _v2(v: Vector2) -> Array:
	return [v.x, v.y]

func _pose_snapshot(rig: TryHardsFpvBsRig) -> Array:
	var pts: Array = []
	for i in rig.skeleton.get_bone_count():
		pts.append(rig._bone_rig_xf(i).origin)
	return pts

func _evaluate(report: Dictionary) -> void:
	var checks: Array = report["checks"]
	var s: Dictionary = report["states"]
	for state in ["idle", "walk", "run", "ads", "firing"]:
		var m: Dictionary = s[state]
		checks.append({"name": state + "_palm_contact", "pass":
			m["palm_error_r_m"] < 0.005 and m["palm_error_l_m"] < 0.005,
			"detail": "R=%.4f L=%.4f m" % [m["palm_error_r_m"], m["palm_error_l_m"]]})
		checks.append({"name": state + "_reach", "pass":
			m["reach_margin_l_m"] > -0.001 and m["reach_margin_r_m"] > -0.001,
			"detail": "margin L=%.3f R=%.3f m" % [m["reach_margin_l_m"], m["reach_margin_r_m"]]})
		checks.append({"name": state + "_index_trigger", "pass":
			m["index_tip_to_trigger_m"] < 0.03,
			"detail": "%.3f m" % m["index_tip_to_trigger_m"]})
	var hip: Dictionary = s["idle"]
	checks.append({"name": "hip_muzzle_band", "pass":
		hip["muzzle_frac"][0] >= 0.45 and hip["muzzle_frac"][0] <= 0.50
		and hip["muzzle_frac"][1] >= 0.40 and hip["muzzle_frac"][1] <= 0.45,
		"detail": str(hip["muzzle_frac"])})
	var ads: Dictionary = s["ads"]
	checks.append({"name": "ads_sight_centre", "pass":
		absf(ads["sight_frac"][0] - 0.5) < 0.01 and absf(ads["sight_frac"][1] - 0.5) < 0.01,
		"detail": str(ads["sight_frac"])})
	var tac: Dictionary = s["tactical_reload"]
	checks.append({"name": "tactical_reload_hand_on_mag", "pass":
		tac["left_blend"] < 0.05 and tac["mag_offset_m"] > 0.08,
		"detail": "blend=%.2f mag_offset=%.3f" % [tac["left_blend"], tac["mag_offset_m"]]})
	var emp: Dictionary = s["empty_reload_rack"]
	checks.append({"name": "empty_reload_rack", "pass":
		emp["left_blend"] < 0.05 and emp["left_charge_blend"] > 0.9,
		"detail": "blend=%.2f charge=%.2f" % [emp["left_blend"], emp["left_charge_blend"]]})
	checks.append({"name": "no_finger_accumulation", "pass":
		report["finger_accumulation_max_drift_m"] < 0.001,
		"detail": "drift=%.5f m" % report["finger_accumulation_max_drift_m"]})
