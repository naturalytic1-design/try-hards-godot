extends SceneTree
## Phase 3 FPV validator: honest, state-specific, mesh-contact based.
##
## The old validator false-passed reloads: it checked only that the
## left support blend was 0 and the magazine/charging handle had
## moved, while palm_contact_errors() always measured the left palm
## against the handguard. This validator instead:
##  - steps clips in real time (no seek+settle masking),
##  - names every interaction weight (support/magazine/transit,
##    grip/charge/transit),
##  - measures palm-bone error against the CURRENT moving target,
##  - measures actual skinned hand mesh vs weapon mesh
##    (point-to-triangle, patch counts, behind-plane diagnostic),
##  - checks contact-before-motion, hand-follows-part, release and
##    return phases, plus negative checks (hand actually left),
##  - reports PASS / FAIL / UNVERIFIED. Penetration is UNVERIFIED:
##    CAR-15 part shells are open/duplicated, so signed distance is
##    not reliable; behind-plane depth is diagnostic only.
## Run: xvfb-run godot --path . --script tools/fpv_validate.gd

const OUT := "/home/hatch/workspace/try-hards-godot/out/fpv-repair/ik-validation.json"
const DT := 1.0 / 60.0

var rig: TryHardsFpvBsRig
var gun_root: Node3D
var checks: Array = []
var states: Dictionary = {}
var timeline: Array = []


func _init() -> void:
	_run()


func _run() -> void:
	var root: Window = get_root()
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	cam.fov = 77
	cam.current = true
	root.add_child(cam)
	gun_root = Node3D.new()
	root.add_child(gun_root)
	rig = TryHardsFpvBsRig.new()
	gun_root.add_child(rig)
	await process_frame
	await process_frame
	rig.set_process(false)

	# State-specific samples, each stepped through its own clip.
	await _state("idle", "idle", 1.0, 0.72, "hip")
	await _state("walking", "walk", 1.0, 0.30, "hip")
	await _state("running", "run", 1.0, 0.30, "hip")
	await _state("ads", "idle", 1.0, 0.72, "ads")
	await _state("firing", "shot", 1.0, 0.10, "hip")
	await _state("sprint", "run", 1.0, 0.30, "sprint")
	await _reload_timeline("tactical", "reload", 2.3)
	await _reload_timeline("empty", "reload_full", 2.8)
	_evaluate()

	var summary := {"pass": 0, "fail": 0, "unverified": 0}
	for c in checks:
		summary[c["status"].to_lower()] += 1
	var report := {
		"tool": "tools/fpv_validate.gd (Phase 3)",
		"rig_active": rig.active,
		"summary": summary,
		"states": states,
		"timeline": timeline,
		"checks": checks,
		"root_cause": "Old validator checked left support blend==0 plus mag_offset/charge state only; palm_contact_errors always measured left palm to handguard, so 0.2622/0.3925 m reload values were distance from handguard and were ignored. No magazine/charging-handle hand geometry was measured.",
	}
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	for c in checks:
		print("CHECK ", c["name"], " ", c["status"], " ", c["detail"])
	print("SUMMARY pass=%d fail=%d unverified=%d" % [
		summary["pass"], summary["fail"], summary["unverified"]])
	print("VALIDATION DONE -> ", OUT)
	quit(1 if summary["fail"] > 0 else 0)


func _apply_pose(pose: String) -> void:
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


func _state(name: String, clip: String, speed: float, seconds: float, pose: String) -> void:
	_apply_pose(pose)
	rig.force_clip(clip, speed)
	var steps := int(seconds / DT)
	for i in steps:
		rig.advance(DT)
		if i % 30 == 29:
			await process_frame
	states[name] = _measure(name, clip, seconds)


func _reload_timeline(kind: String, clip: String, duration: float) -> void:
	_apply_pose("hip")
	rig.force_clip(clip, 1.0 / duration)
	var phases := [0.0, 0.08, 0.13, 0.14, 0.16, 0.22, 0.24, 0.38, 0.48, 0.54, 0.62, 0.64, 0.70, 0.76, 0.78, 0.80, 0.85, 0.86, 0.87, 0.925, 0.94, 0.95, 0.955, 0.97, 1.0]
	var step := 0
	var total_steps := int(duration / DT)
	for frac in phases:
		var target_step := int(round(float(frac) * total_steps))
		while step < target_step:
			rig.advance(DT)
			step += 1
			if step % 30 == 0:
				await process_frame
		var label := "%s_%.3f" % [kind, frac]
		var m := _measure(label, clip, float(frac) * duration)
		m["kind"] = kind
		m["fraction"] = frac
		states[label] = m
		timeline.append(m)


func _measure(label: String, clip: String, clip_time: float) -> Dictionary:
	var weights := rig.interaction_weights()
	var targets := rig.interaction_targets()
	var mesh := rig.mesh_contact_metrics(_mesh_keys_for(label))
	return {
		"label": label,
		"clip": clip,
		"clip_time_s": clip_time,
		"weights": weights,
		"palm_error_right_grip_m": rig.palm_error_to("R", "right_grip"),
		"palm_error_right_charge_m": rig.palm_error_to("R", "right_charge"),
		"palm_error_left_support_m": rig.palm_error_to("L", "left_support"),
		"palm_error_left_magazine_m": rig.palm_error_to("L", "left_magazine"),
		"palm_rig_l": _v3(rig.palm_rig_pos("L")),
		"palm_rig_r": _v3(rig.palm_rig_pos("R")),
		"target_left_magazine": _v3(targets.get("left_magazine", Vector3.ZERO)),
		"target_right_charge": _v3(targets.get("right_charge", Vector3.ZERO)),
		"mag_offset": _v3(rig.mag_offset),
		"mag_offset_m": rig.mag_offset.length(),
		"charge_offset": _v3(rig.charge_offset),
		"charge_offset_m": rig.charge_offset.length(),
		"mesh": mesh,
		"muzzle_frac": _v2(_vm_frac(rig.hardpoints["HP_tip"].global_position)),
		"sight_frac": _v2(_vm_frac(rig.hardpoints["HP_sight"].global_position)),
		"wrist_frac_l": _v2(_vm_frac(gun_root.global_transform * rig.wrist_rig_pos("L"))),
		"wrist_frac_r": _v2(_vm_frac(gun_root.global_transform * rig.wrist_rig_pos("R"))),
		"elbow_frac_l": _v2(_vm_frac(gun_root.global_transform * rig.elbow_rig_pos("L"))),
		"elbow_frac_r": _v2(_vm_frac(gun_root.global_transform * rig.elbow_rig_pos("R"))),
	}


func _mesh_keys_for(label: String) -> Array:
	var support := ["L_palm->handguard", "L_point->handguard",
		"L_middle->handguard", "L_ring->handguard", "L_pink->handguard",
		"L_thumb->handguard", "R_palm->grip", "R_point->grip",
		"R_middle->grip", "R_ring->grip", "R_pink->grip",
		"R_thumb->grip", "R_point->trigger"]
	# Mesh sampling is expensive in GDScript; sample representative
	# states. Walking/running share rig-space contact with idle and
	# are checked by weights + palm-bone targets + renders.
	if label in ["idle", "ads", "firing"]:
		return support
	if label in ["tactical_0.220", "tactical_0.540", "empty_0.480"]:
		return ["L_palm->magazine", "L_point->magazine",
			"L_middle->magazine", "L_ring->magazine", "L_pink->magazine",
			"L_thumb->magazine", "L_palm->handguard", "R_palm->grip"]
	if label in ["empty_0.925"]:
		return ["R_palm->charge", "R_point->charge", "R_middle->charge",
			"R_ring->charge", "R_pink->charge", "R_thumb->charge",
			"R_palm->grip", "L_palm->handguard"]
	return []


func _vm_frac(wp: Vector3) -> Vector2:
	var th := tan(deg_to_rad(77.0 * 0.5))
	var asp := 1280.0 / 720.0
	if wp.z >= -0.01:
		return Vector2(9, 9)
	return Vector2(0.5 + (wp.x / -wp.z) / (th * asp) * 0.5,
		0.5 - (wp.y / -wp.z) / th * 0.5)


func _v2(v: Vector2) -> Array:
	return [v.x, v.y]


func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _check(name: String, ok: bool, detail: String) -> void:
	checks.append({"name": name, "status": "PASS" if ok else "FAIL",
		"detail": detail})


func _unverified(name: String, detail: String) -> void:
	checks.append({"name": name, "status": "UNVERIFIED", "detail": detail})


func _mesh(m: Dictionary, key: String) -> Dictionary:
	return m.get("mesh", {}).get(key, {"available": false})


func _palm_contact(m: Dictionary, key: String) -> bool:
	var d := _mesh(m, key)
	return d.get("available", false) and d["min_m"] <= 0.004 \
		and d["patch_3mm"] >= 3 and d["patch_5mm"] >= 10


func _finger_contact(m: Dictionary, key: String) -> bool:
	var d := _mesh(m, key)
	return d.get("available", false) and d["min_m"] <= 0.004 \
		and d["patch_5mm"] >= 2


func _contact_detail(m: Dictionary, keys: Array) -> String:
	var parts := []
	for key in keys:
		var d := _mesh(m, key)
		if d.get("available", false):
			parts.append("%s min=%.4f patch3=%d patch5=%d behind95=%.4f" % [
				key, d["min_m"], d["patch_3mm"], d["patch_5mm"], d["behind_p95_m"]])
		else:
			parts.append(key + " UNAVAILABLE")
	return "; ".join(parts)


func _evaluate() -> void:
	for state in ["idle", "walking", "running", "ads", "firing"]:
		var m: Dictionary = states[state]
		var w: Dictionary = m["weights"]
		_check(state + "_interaction_weights",
			w["left_support"] > 0.95 and w["right_grip"] > 0.95,
			"support=%.2f grip=%.2f" % [w["left_support"], w["right_grip"]])
		_check(state + "_palm_bone_targets",
			m["palm_error_left_support_m"] < 0.005
			and m["palm_error_right_grip_m"] < 0.005,
			"L_support=%.4f R_grip=%.4f m" % [
				m["palm_error_left_support_m"], m["palm_error_right_grip_m"]])
		if state in ["walking", "running"]:
			_unverified(state + "_mesh_palm_contact",
				"Rig-space contact sampled at idle/ads/firing; walk/run checked by interaction weights, palm-bone targets and renders.")
			continue
		_check(state + "_mesh_palm_contact",
			_palm_contact(m, "L_palm->handguard")
			and _palm_contact(m, "R_palm->grip"),
			_contact_detail(m, ["L_palm->handguard", "R_palm->grip"]))
		_check(state + "_mesh_finger_wrap",
			_finger_contact(m, "L_middle->handguard")
			and _finger_contact(m, "L_ring->handguard")
			and _finger_contact(m, "R_middle->grip")
			and _finger_contact(m, "R_ring->grip")
			and _finger_contact(m, "R_pink->grip"),
			_contact_detail(m, ["L_middle->handguard", "L_ring->handguard",
				"R_middle->grip", "R_ring->grip", "R_pink->grip"]))
		_check(state + "_index_trigger_mesh",
			_finger_contact(m, "R_point->trigger"),
			_contact_detail(m, ["R_point->trigger"]))
	var hip: Dictionary = states["idle"]
	_check("hip_framing_muzzle_band",
		hip["muzzle_frac"][0] >= 0.45 and hip["muzzle_frac"][0] <= 0.50
		and hip["muzzle_frac"][1] >= 0.40 and hip["muzzle_frac"][1] <= 0.45,
		"muzzle_frac=%s wristL=%s wristR=%s" % [
			str(hip["muzzle_frac"]), str(hip["wrist_frac_l"]), str(hip["wrist_frac_r"])])
	var ads: Dictionary = states["ads"]
	_check("ads_sight_centre",
		absf(ads["sight_frac"][0] - 0.5) < 0.01
		and absf(ads["sight_frac"][1] - 0.5) < 0.01,
		"sight_frac=%s" % str(ads["sight_frac"]))
	var sprint: Dictionary = states["sprint"]
	_check("sprint_gun_below_frame",
		sprint["muzzle_frac"][1] > 1.0 and sprint["sight_frac"][1] > 1.0,
		"muzzle=%s sight=%s" % [str(sprint["muzzle_frac"]), str(sprint["sight_frac"])])

	_evaluate_reload("tactical", 0.76)
	_evaluate_reload("empty", 0.62)

	# Empty reload right-hand rack phases.
	var contact: Dictionary = states["empty_0.850"]
	var pulled: Dictionary = states["empty_0.925"]
	var released: Dictionary = states["empty_0.950"]
	var end: Dictionary = states["empty_1.000"]
	_check("empty_right_hand_charge_contact",
		contact["weights"]["right_charge"] > 0.95
		and contact["weights"]["right_grip"] < 0.05
		and contact["weights"]["left_support"] > 0.95
		and contact["palm_error_right_charge_m"] < 0.005
		and contact["charge_offset_m"] < 0.002,
		"charge_w=%.2f grip_w=%.2f support_w=%.2f palm_err=%.4f charge_offset=%.4f" % [
			contact["weights"]["right_charge"], contact["weights"]["right_grip"],
			contact["weights"]["left_support"], contact["palm_error_right_charge_m"],
			contact["charge_offset_m"]])
	_check("empty_right_hand_charge_mesh",
		_palm_contact(pulled, "R_palm->charge")
		and (_finger_contact(pulled, "R_point->charge")
			or _finger_contact(pulled, "R_middle->charge")
			or _finger_contact(pulled, "R_thumb->charge")),
		_contact_detail(pulled, ["R_palm->charge", "R_point->charge",
			"R_middle->charge", "R_thumb->charge"]))
	_check("empty_charge_pulled_with_hand",
		pulled["weights"]["right_charge"] > 0.95
		and pulled["charge_offset"][2] > 0.045
		and pulled["palm_error_right_charge_m"] < 0.005
		and _palm_contact(pulled, "R_palm->charge"),
		"charge_w=%.2f offset_z=%.4f palm_err=%.4f; %s" % [
			pulled["weights"]["right_charge"], pulled["charge_offset"][2],
			pulled["palm_error_right_charge_m"],
			_contact_detail(pulled, ["R_palm->charge"])])
	var hand_move := _arr_v3(pulled["palm_rig_r"]) - _arr_v3(contact["palm_rig_r"])
	var target_move := _arr_v3(pulled["target_right_charge"]) - _arr_v3(contact["target_right_charge"])
	_check("empty_hand_follows_charging_handle",
		hand_move.distance_to(target_move) < 0.012,
		"hand_move=%s target_move=%s diff=%.4f m" % [
			str(hand_move), str(target_move), hand_move.distance_to(target_move)])
	_check("empty_charge_release_and_return",
		released["weights"]["right_transit"] > 0.5
		and end["weights"]["right_grip"] > 0.95
		and end["weights"]["left_support"] > 0.95
		and end["charge_offset_m"] < 0.002
		and end["mag_offset_m"] < 0.002
		and end["palm_error_right_grip_m"] < 0.005
		and end["palm_error_left_support_m"] < 0.005,
		"release_transit=%.2f end_grip=%.2f end_support=%.2f offsets mag=%.4f charge=%.4f" % [
			released["weights"]["right_transit"], end["weights"]["right_grip"],
			end["weights"]["left_support"], end["mag_offset_m"], end["charge_offset_m"]])

	_unverified("mesh_penetration_signed",
		"CAR-15 parts are open/duplicated shells; unsigned mesh distance proves proximity, behind-plane depth is diagnostic only. Manual visual approval still required.")
	_unverified("manual_visual_anatomy",
		"Wrist/finger/thumb naturalness, sleeve cuff and Warzone-style presentation require Patrick visual approval from renders/video; automated contact does not prove polish.")


func _evaluate_reload(kind: String, seated_frac: float) -> void:
	var release: Dictionary = states[kind + "_0.140"]
	var contact: Dictionary = states[kind + "_0.220"]
	var out: Dictionary = states[kind + "_0.540"] if kind == "tactical" else states[kind + "_0.480"]
	var seated: Dictionary = states["%s_%.3f" % [kind, seated_frac]]
	var end: Dictionary = states[kind + "_1.000"]
	_check(kind + "_release_before_mag_moves",
		release["weights"]["left_transit"] > 0.95
		and release["weights"]["left_support"] < 0.05
		and release["mag_offset_m"] < 0.002,
		"transit=%.2f support=%.2f mag_offset=%.4f" % [
			release["weights"]["left_transit"], release["weights"]["left_support"],
			release["mag_offset_m"]])
	_check(kind + "_mag_contact_before_motion",
		contact["weights"]["left_magazine"] > 0.95
		and contact["palm_error_left_magazine_m"] < 0.005
		and contact["mag_offset_m"] < 0.002
		and _palm_contact(contact, "L_palm->magazine"),
		"mag_w=%.2f palm_err=%.4f mag_offset=%.4f; %s" % [
			contact["weights"]["left_magazine"],
			contact["palm_error_left_magazine_m"], contact["mag_offset_m"],
			_contact_detail(contact, ["L_palm->magazine"])])
	_check(kind + "_mag_out_hand_attached",
		out["weights"]["left_magazine"] > 0.95
		and out["weights"]["right_grip"] > 0.95
		and out["palm_error_left_magazine_m"] < 0.005
		and out["mag_offset_m"] > 0.12
		and _palm_contact(out, "L_palm->magazine")
		and _mesh(out, "L_palm->handguard")["min_m"] > 0.015,
		"mag_w=%.2f grip_w=%.2f palm_err=%.4f mag_offset=%.4f; %s" % [
			out["weights"]["left_magazine"], out["weights"]["right_grip"],
			out["palm_error_left_magazine_m"], out["mag_offset_m"],
			_contact_detail(out, ["L_palm->magazine", "L_palm->handguard"])])
	_check(kind + "_mag_finger_interaction",
		_finger_contact(out, "L_middle->magazine")
		and _finger_contact(out, "L_ring->magazine")
		and (_finger_contact(out, "L_point->magazine")
			or _finger_contact(out, "L_thumb->magazine")),
		_contact_detail(out, ["L_point->magazine", "L_middle->magazine",
			"L_ring->magazine", "L_thumb->magazine"]))
	var hand_move := _arr_v3(out["palm_rig_l"]) - _arr_v3(contact["palm_rig_l"])
	var target_move := _arr_v3(out["target_left_magazine"]) - _arr_v3(contact["target_left_magazine"])
	_check(kind + "_hand_follows_magazine",
		hand_move.distance_to(target_move) < 0.012,
		"hand_move=%s target_move=%s diff=%.4f m" % [
			str(hand_move), str(target_move), hand_move.distance_to(target_move)])
	var remove_dir := _arr_v3(out["mag_offset"]).normalized()
	_check(kind + "_mag_removal_direction",
		remove_dir.dot(TryHardsFpvBsRig.MAG_REMOVE_DIR.normalized()) > 0.85,
		"offset=%s dir=%s expected=%s" % [
			str(out["mag_offset"]), str(remove_dir),
			str(TryHardsFpvBsRig.MAG_REMOVE_DIR)])
	_check(kind + "_mag_seated_with_hand",
		seated["weights"]["left_magazine"] > 0.95
		and seated["mag_offset_m"] < 0.002
		and seated["palm_error_left_magazine_m"] < 0.005,
		"mag_w=%.2f mag_offset=%.4f palm_err=%.4f" % [
			seated["weights"]["left_magazine"], seated["mag_offset_m"],
			seated["palm_error_left_magazine_m"]])
	if kind == "tactical":
		_check(kind + "_return_to_support",
			end["weights"]["left_support"] > 0.95
			and end["weights"]["right_grip"] > 0.95
			and end["mag_offset_m"] < 0.002
			and end["palm_error_left_support_m"] < 0.005
			and end["palm_error_right_grip_m"] < 0.005,
			"support=%.2f grip=%.2f mag_offset=%.4f" % [
				end["weights"]["left_support"], end["weights"]["right_grip"],
				end["mag_offset_m"]])


func _arr_v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
