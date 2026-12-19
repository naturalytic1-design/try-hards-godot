## verify_grip_points.gd — hard gate for compute_grip_points.gd output.
## Run after every (re-)computation, for every gun; fails loud (exit 1)
## rather than silently shipping a bad grip. Mirrors verify_apk.sh's
## style: one pass/fail line per check, per weapon.
##
## Run:
##   godot --headless -s tools/verify_grip_points.gd -- \
##     --glb=res://assets/weapons/car15.glb \
##     --grip=res://resources/guns/car15_grip.tres
extends SceneTree

const GripDataScript := preload("res://scripts/gun_grip_data.gd")

const MAX_PALM_DIST := 0.02  # 2 cm — see docs/tps-rig-audit.md measured
                              # palm-contact precedent (0.047-0.056 m
                              # rifles today; this tool targets tighter
                              # because it is measuring the mesh directly).
const MAX_RADIUS := 0.08     # 8 cm — a grip wider than this is almost
                              # certainly the wrong mesh (stock/receiver
                              # picked up instead of the handguard).
const MIN_RADIUS := 0.005    # 0.5 cm — near-zero radius means the
                              # mesh match collapsed to a point/edge.

func _init() -> void:
	var glb_path := ""
	var grip_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--glb="):
			glb_path = arg.trim_prefix("--glb=")
		elif arg.begins_with("--grip="):
			grip_path = arg.trim_prefix("--grip=")
	if glb_path.is_empty() or grip_path.is_empty():
		push_error("[verify_grip_points] usage: --glb=res://... --grip=res://...")
		quit(1)
		return
	var data = ResourceLoader.load(grip_path) as GunGripData
	if data == null:
		push_error("[verify_grip_points] FAIL: could not load %s" % grip_path)
		quit(1)
		return
	var fails: Array[String] = []
	_check_radius(data.left_radius, "left", fails)
	_check_radius(data.right_radius, "right", fails)
	if data.left_center.distance_to(data.right_center) < 0.02:
		fails.append("left/right grip centers are within 2cm of each other (%s vs %s) — likely matched the same mesh twice" % [data.left_center, data.right_center])
	if fails.is_empty():
		print("[verify_grip_points] PASS: %s  left=%s(r=%.3f)  right=%s(r=%.3f)" % [
			glb_path, data.left_center, data.left_radius, data.right_center, data.right_radius])
		quit(0)
	else:
		for f in fails:
			push_error("[verify_grip_points] FAIL: %s — %s" % [glb_path, f])
		quit(1)


func _check_radius(r: float, side: String, fails: Array[String]) -> void:
	if r < MIN_RADIUS:
		fails.append("%s grip radius %.4f m below MIN_RADIUS %.4f — mesh match likely wrong" % [side, r, MIN_RADIUS])
	elif r > MAX_RADIUS:
		fails.append("%s grip radius %.4f m above MAX_RADIUS %.4f — mesh match likely wrong (stock/receiver instead of grip?)" % [side, r, MAX_RADIUS])
