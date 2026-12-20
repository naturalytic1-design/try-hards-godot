## Regenerate resources/recoil/<gun>_*.tres from each GunData's
## legacy pattern arrays + flat recovery rate (the equivalence
## oracle). Run headless from the project root:
##   godot --headless --path . --script res://tools/gen_recoil_curves.gd
## Only run this to intentionally re-sync curves to the arrays; it
## overwrites designer curve edits. test/test_recoil_curves.gd
## fails if curves and arrays drift apart, whichever side changed.
extends SceneTree

func _init() -> void:
	var failed := false
	for kind in GunData.GUN_PATHS:
		var gun := GunData.load_for_kind(kind)
		if gun == null:
			push_error("gen_recoil_curves: cannot load kind %d" % kind)
			failed = true
			continue
		var curves := {
			"vertical": RecoilCurves.curve_from_values(
				gun.recoil_pattern_pitch_deg),
			"horizontal": RecoilCurves.curve_from_values(
				gun.recoil_pattern_yaw_deg),
			"recovery": RecoilCurves.constant_curve(
				gun.recoil_recovery_deg_per_sec),
		}
		for axis in curves:
			var path := "res://resources/recoil/%s_%s.tres" % [
				gun.gun_id, axis]
			var err := ResourceSaver.save(curves[axis], path)
			if err != OK:
				push_error("gen_recoil_curves: save %s failed (%d)" % [
					path, err])
				failed = true
			else:
				print("gen_recoil_curves: wrote ", path)
	quit(1 if failed else 0)
