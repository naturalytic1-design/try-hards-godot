# Fix the ADS roll: the rendered gun is the computed gun reflected
# through screen centre (pixel-diff of the hide renders proves it) —
# a 180-degree roll error. The sight line is on the axis (roll does
# not move points on the axis, which is why the sight measured "0.9px"
# while the gun was upside down). Compose a 180-degree rotation about
# the camera axis onto the current ADS_ROT and print the new euler
# plus predicted screen positions of the key anchors.
# Run: xvfb-run -a godot --path . -s res://tools/probe_ads_rollfix.gd --rendering-driver opengl3
extends SceneTree


func _init() -> void:
	var cur := Vector3(0.594234, 3.109865, -0.382114)
	var r_cur := Basis.from_euler(cur)
	# 180 deg about the camera forward axis (+z == -z for 180 deg).
	var r_fix := Basis(Vector3(0, 0, 1), PI) * r_cur
	var e_new: Vector3 = r_fix.get_euler()
	print("ROLLFIX current_euler=%s (deg %s)" % [str(cur), str(Vector3(rad_to_deg(cur.x), rad_to_deg(cur.y), rad_to_deg(cur.z)))])
	print("ROLLFIX new_euler=%s (deg %s)" % [str(e_new), str(Vector3(rad_to_deg(e_new.x), rad_to_deg(e_new.y), rad_to_deg(e_new.z)))])
	# Verify: apply r_fix to the gun-root-local anchors (from
	# probe_ads_skin) and project. ADS_POS is unchanged (the sight
	# sits on the axis, and a roll about the axis does not move it).
	var ads_pos := Vector3(-0.241, -0.151, -0.344)
	var anchors := {
		"rear": Vector3(-0.299205, 0.113161, 0.051648),
		"front": Vector3(-0.344051, 0.246044, 0.25887),
		"muzzle": Vector3(-0.36278, 0.315519, 0.440125),
		"hand": Vector3(-0.241794, -0.033605, 0.102743),
	}
	for k in anchors.keys():
		var w: Vector3 = ads_pos + r_fix * (anchors[k] as Vector3)
		print("ROLLFIX %s world=%s screen=%s" % [k, str(w), str(_screen(w))])
	print("ROLLFIX DONE")
	quit(0)


func _screen(w: Vector3) -> Vector2:
	# VM_FOV 77 projection (same as vm_screen_frac).
	var f: float = 1.0 / tan(deg_to_rad(77.0) * 0.5)
	var aspect: float = 1920.0 / 1080.0
	var ndc_x: float = (w.x / -w.z) / (f * aspect)
	var ndc_y: float = (w.y / -w.z) / f
	return Vector2(0.5 + 0.5 * ndc_x, 0.5 - 0.5 * ndc_y)
