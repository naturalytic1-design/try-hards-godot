extends SceneTree
## ROUND 3 (Stream D) — framing probe: exact barrel-line / tac-diagonal
## measurement through the SHIPPED path (real main.tscn, auto-PLAY,
## demo_stick drives walk + tac sprint). Prints per-frame, 720p-scaled:
##   - muzzle tip screen pos vs crosshair (dx/dy, 720p px)
##   - TRUE barrel line: muzzle + muzzle+0.5m along the gun-root -Z axis,
##     projected; line angle (deg) and line y extrapolated to centre-x
##     -> line offset below crosshair (720p px). This is the judge's
##     criterion 9 measure, but with exact 3D points instead of visual
##     grounding, so bob phase and point-picking noise are removed.
##   - TAC visual diagonal: muzzle -> butt (rearmost-lowest corner of
##     the Mega AK AABB in gun-root space), angle in deg. Judge's
##     criterion 8 measure.
##   - hand marker fracs (must stay 0.04..0.96) + vest px (torso detector)
## Run:
##   xvfb-run -a --server-args="-screen 0 1280x720x24" \
##     ~/workspace/tools/Godot_v4.7.2-stable_linux.x86_64 \
##     --path ~/workspace/try-hards-fpv-feel --resolution 1280x720 \
##     -s res://tools/r3_framing_probe.gd
## Frames land in out/r3-framing/{idle,walk,tac}_f####.png

const OUT_DIR := "out/r3-framing"

var _main: Node
var _movement
var _vm
var _touch_ui
var _camera: Camera3D
var _menu: Node

var _frame := 0
var _phase := "wire"
var _phase_frame := 0
var _played := false
var _landed_wait := 0
var _wired := false
var _butt_local := Vector3.ZERO # gun-root-space butt point (from AK AABB)
var _butt_found := false
var _tac_measures := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var scene: PackedScene = load("res://main.tscn")
	_main = scene.instantiate()
	root.add_child(_main)


func _wire() -> bool:
	_movement = _main.get("_movement")
	_vm = _main.get("_viewmodel")
	_touch_ui = _main.get("_touch_ui")
	_menu = _main.get("_menu")
	if _movement != null and _movement.view_rig != null:
		_camera = _movement.view_rig.get_node_or_null("Camera3D")
	if _menu == null or _movement == null or _vm == null or _touch_ui == null:
		return false
	_wired = true
	print("[r3-framing] wired; camera=%s" % str(_camera != null))
	_find_butt()
	_set_phase("boot")
	return true


func _find_butt() -> void:
	# Butt = centre of the rearmost face of the stock mesh (the visual
	# point the judge picks), in gun-root space. Dump every Mega AK mesh
	# AABB once so the stock mesh can be identified by name/extent.
	var mega: Node = _vm.get("_mega_ak") as Node
	if mega == null:
		print("[r3-framing] butt: _mega_ak null")
		return
	var gun_root: Node3D = _vm.get("_gun_root") as Node3D
	var best_z := -1e9
	var best_mesh := ""
	for mi in mega.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var aabb: AABB = inst.get_aabb()
		var xf: Transform3D = gun_root.global_transform.affine_inverse() * inst.global_transform
		var lo := xf * aabb.position
		var hi := xf * (aabb.position + aabb.size)
		var cz := maxf(lo.z, hi.z)
		print("[r3-framing] mesh %-28s aabb gun-root x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]" % [
			inst.name, minf(lo.x, hi.x), maxf(lo.x, hi.x), minf(lo.y, hi.y), maxf(lo.y, hi.y), minf(lo.z, hi.z), cz])
		if cz > best_z:
			best_z = cz
			best_mesh = inst.name
			# Centre of the rearmost face (x/y centre of this mesh's AABB).
			_butt_local = Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, cz)
	_butt_found = true
	print("[r3-framing] butt mesh=%s gun-root-space=%s" % [best_mesh, str(_butt_local)])


func _set_phase(p: String) -> void:
	_phase = p
	_phase_frame = 0
	print("[r3-framing] phase=%s" % p)


func _measure(tag: String) -> void:
	var img: Image = root.get_texture().get_image()
	var w := 0
	var h := 0
	if img != null and not img.is_empty():
		w = img.get_width()
		h = img.get_height()
		var path := "%s/%s_f%04d.png" % [OUT_DIR, tag, _phase_frame]
		img.save_png(path)
	# NOTE: stretch mode is canvas_items/expand, so unproject_position
	# returns coordinates in the 1920x1080 canvas space while the saved
	# image is the 1280x720 window. All unproject math must use the
	# camera viewport's visible rect, NOT the image size.
	var vs: Vector2 = _camera.get_viewport().get_visible_rect().size
	var k := 720.0 / float(vs.y) if vs.y > 0 else 0.0
	var cx := float(vs.x) * 0.5
	var cy := float(vs.y) * 0.5
	# Muzzle tip + barrel axis (exact 3D points through the real camera).
	var muzzle_node: Node3D = _vm.get("muzzle") as Node3D
	var gun_root: Node3D = _vm.get("_gun_root") as Node3D
	var m2 := Vector2.ZERO
	var a2 := Vector2.ZERO
	var m_tip := Vector2.ZERO
	var line_off_720 := 0.0
	var axis_deg := 0.0
	if muzzle_node != null and gun_root != null and _camera != null:
		var mp: Vector3 = muzzle_node.global_position
		var dir: Vector3 = gun_root.global_transform.basis * Vector3(0.0, 0.0, -1.0)
		m_tip = _camera.unproject_position(mp)
		m2 = m_tip
		a2 = _camera.unproject_position(mp + dir * 0.5)
		var d: Vector2 = a2 - m2
		axis_deg = rad_to_deg(atan2(d.y, d.x))
		# Line through m2,a2 extrapolated to centre-x.
		var t := 0.0
		if absf(d.x) > 0.001:
			t = (cx - m2.x) / d.x
		var y_at_cx := m2.y + d.y * t
		line_off_720 = (y_at_cx - cy) * k
	# Muzzle tip vs crosshair.
	var tip_dx_720 := (m_tip.x - cx) * k
	var tip_dy_720 := (m_tip.y - cy) * k
	# Tac visual diagonal muzzle -> butt.
	var diag_deg := 0.0
	var butt_scr := Vector2.ZERO
	if _butt_found and gun_root != null and _camera != null:
		var bp: Vector3 = gun_root.global_transform * _butt_local
		butt_scr = _camera.unproject_position(bp)
		var bd: Vector2 = butt_scr - m_tip
		diag_deg = rad_to_deg(atan2(bd.y, bd.x))
	# Hands.
	var fracs: Array = _vm.hand_screen_fracs(_camera)
	var frac_txt := ""
	var hands_ok := true
	for f in fracs:
		frac_txt += "(%.2f,%.2f) " % [f.x, f.y]
		if f.x < 0.04 or f.x > 0.96 or f.y < 0.04 or f.y > 0.96:
			hands_ok = false
	# Vest (torso detector, same thresholds as the round-2 torso probe).
	var vest_count := 0
	var vest_top := h
	if img != null and not img.is_empty():
		var x0 := int(w * 0.35)
		var x1 := int(w * 0.65)
		var y0 := int(h * 0.80)
		for y in range(y0, h, 2):
			for x in range(x0, x1, 2):
				var c := img.get_pixel(x, y)
				var mx := maxf(c.r, maxf(c.g, c.b))
				var mn := minf(c.r, minf(c.g, c.b))
				var bright := (c.r + c.g + c.b) / 3.0
				if (mx - mn) < 0.09 and bright > 0.35 and bright < 0.55:
					vest_count += 1
					if y < vest_top:
						vest_top = y
	var vest_top_1080 := -1.0
	if vest_count > 0:
		vest_top_1080 = float(vest_top) * 1080.0 / float(h)
	var speed := -1.0
	var tac_blend := -1.0
	var bob_y := 0.0
	if _movement != null:
		speed = _movement.speed
	if _vm != null:
		tac_blend = _vm.get("_tac_blend")
		bob_y = _vm._bob_offset.y
	print("[r3-framing] %s f=%d speed=%.2f tac=%.2f bob_y=%.4f | muzzle_tip dx=%.0f dy=%.0f (720p, +dy=below) | barrel_line off=%.0f axis=%.1fdeg | tac_diag=%.1fdeg butt=(%.0f,%.0f) | hands ok=%s %s| vest_px=%d top1080=%.0f" % [
		tag, _phase_frame, speed, tac_blend, bob_y,
		tip_dx_720, tip_dy_720, line_off_720, axis_deg, diag_deg, butt_scr.x, butt_scr.y,
		str(hands_ok), frac_txt, vest_count, vest_top_1080])


func _process(delta: float) -> bool:
	_frame += 1
	_phase_frame += 1
	if not _wired:
		if _frame > 600:
			print("[r3-framing] ERROR: Main._ready never wired")
			return true
		if _wire():
			pass
		else:
			return false
	match _phase:
		"boot":
			if _frame >= 30 and not _played:
				_played = true
				_menu.on_play_pressed()
				_set_phase("wait_land")
		"wait_land":
			if _movement != null and _movement.is_on_floor():
				_set_phase("settle")
			_landed_wait += 1
			if _landed_wait > 600:
				print("[r3-framing] ERROR: player never landed")
				return true
		"settle":
			if _phase_frame >= 120:
				_set_phase("idle")
		"idle":
			if _phase_frame == 5:
				_measure("idle")
			if _phase_frame >= 10:
				_touch_ui.demo_mode = true
				_touch_ui.demo_stick = Vector2(0.0, 1.2)
				_set_phase("tac")
		"tac":
			# Measure early and often: tac stamina is ~3 s and the
			# player reaches the north wall fast at 7 m/s.
			if _phase_frame % 2 == 0:
				var tb: float = _vm.get("_tac_blend")
				var sp: float = _movement.speed
				if tb > 0.9 and sp > 6.0:
					_measure("tac")
					_tac_measures += 1
			if _phase_frame % 10 == 0:
				print("[r3-framing] tac dbg f=%d tac_blend=%.2f speed=%.2f is_tac=%s stamina=%.2f pos=%s" % [
					_phase_frame, _vm.get("_tac_blend"), _movement.speed,
					str(_movement.is_tac_sprinting), _movement.get("stamina") if _movement.get("stamina") != null else -1.0,
					str(_movement.global_position)])
			if _phase_frame >= 60 or _tac_measures >= 6:
				_touch_ui.demo_stick = Vector2.ZERO
				_set_phase("stop")
		"stop":
			if _phase_frame >= 30:
				# Teleport back to spawn so the walk phase starts in
				# open ground (tac sprint already carried the player
				# ~14 m north toward the wall).
				_movement.global_position = Vector3(0.0, 1.2, 27.0)
				_movement.velocity = Vector3.ZERO
				if _movement.view_rig != null:
					_movement.view_rig.rotation = Vector3.ZERO
				_touch_ui.demo_stick = Vector2(0.0, 0.87)
				_set_phase("walk")
		"walk":
			if _phase_frame % 6 == 0:
				_measure("walk")
			if _phase_frame >= 60:
				_touch_ui.demo_mode = false
				_touch_ui.demo_stick = Vector2.ZERO
				print("[r3-framing] DONE tac_measures=%d" % _tac_measures)
				return true
		_:
			pass
	return false
