extends Node3D
## TPV anim audit A (2026-12-24): sprint/jump/slide BlendSpace foot
## sliding, pops, speed matching. Drives CharacterAnimation through
## drive_remote at GAME speeds with the body actually translating,
## records stance-foot world velocity (slide), max per-frame joint
## delta (pop), pelvis height, and slide lead-foot direction vs
## travel. Saves contact frames to out/tpv-anim-dec24-a/frames/.
## Usage: xvfb-run godot --path . --resolution 960x540 \
##   res://tools/tpv_anim_audit_dec24.tscn
const SharedAnimLibraries := preload("res://scripts/shared_anim_libraries.gd")
const STEP := 1.0 / 60.0
var anim: CharacterAnimation
var body: Node3D
var cam: Camera3D
var tag: Label
var frame := 0
var out_dir := "res://out/tpv-anim-dec24-a/"
var bones := {}
var prev_local := {}
var seg_name := ""
var stance_slide_sum := 0.0
var stance_n := 0
var stance_max := 0.0
var pop_max := 0.0
var pop_steady := 0.0
var pop_bone := ""
var pelvis_min := 99.0
var pelvis_max := 0.0
var prev_foot_world := {}

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir + "frames"))
	_build_set()
	body = Node3D.new(); add_child(body)
	anim = CharacterAnimation.new(); body.add_child(anim)
	anim.setup(load("res://assets/characters/character-ual-standard.glb"),
		SharedAnimLibraries.shared_library("extra"), null)
	nosnap = "nosnap" in OS.get_cmdline_user_args()
	anim.set_manual_advance_step(STEP)
	anim.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for b in ["pelvis", "Head", "foot_l", "foot_r", "ball_l", "ball_r"]:
		bones[b] = anim.skeleton.find_bone(b)
	print("AUDIT bones=", bones)
	for clip in ["fresh/Sprint_Fresh", "fresh/TacSprint_Fresh", "fresh/Jump_InPlace",
			"fresh/Jump_Running", "fresh/BunnyHop_Sideways", "fresh/Slide_Fresh",
			"fresh/Slide_Sustain_Fresh", "fresh/Slide_Recover_Fresh",
			"shooter/bs_rifle_run", "shooter/bs_walk", "bs8fix/WZ_Sprint_Right",
			"bs8fix/WZ_Slide_Left", "bs8fix/WZ_Slide_Backward", "wz/jump_land_light"]:
		if anim.anim_player.has_animation(clip):
			var a := anim.anim_player.get_animation(clip)
			print("AUDIT clip ", clip, " len=", snappedf(a.length, 0.001), " loop=", a.loop_mode)
		else:
			print("AUDIT clip MISSING ", clip)
	var layer := CanvasLayer.new(); add_child(layer)
	tag = Label.new(); tag.position = Vector2(20, 14)
	tag.add_theme_font_size_override("font_size", 30)
	tag.add_theme_color_override("font_color", Color.WHITE)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_x", 2)
	tag.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(tag)
	_run()

func _build_set() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.19, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.9
	we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0); sun.shadow_enabled = true; add_child(sun)
	for i in range(-40, 41):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.35, 0.4) if i % 2 == 0 else Color(0.24, 0.27, 0.32)
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, 0.02, 10.0); box.material = mat
		stripe.mesh = box; stripe.position = Vector3(i * 0.5, -0.01, 0)
		add_child(stripe)
	var sb := StaticBody3D.new(); add_child(sb)
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new(); sb.add_child(cs)
	cam = Camera3D.new(); cam.fov = 42; cam.current = true; add_child(cam)

func _bone_world(b: String) -> Vector3:
	return anim.skeleton.global_transform * anim.skeleton.get_bone_global_pose(bones[b]).origin

func _reset_stats(name: String) -> void:
	seg_name = name
	stance_slide_sum = 0.0; stance_n = 0; stance_max = 0.0
	pop_max = 0.0; pop_steady = 0.0; pop_bone = ""; pelvis_min = 99.0; pelvis_max = 0.0
	prev_local.clear(); prev_foot_world.clear()

func _report(extra := "") -> void:
	var mean_slide := stance_slide_sum / maxf(stance_n, 1)
	print("AUDIT seg=", seg_name, " stance_slide_mean_mps=", snappedf(mean_slide, 0.001),
		" stance_slide_max_mps=", snappedf(stance_max, 0.001), " stance_n=", stance_n,
		" pop_max_m_per_frame=", snappedf(pop_max, 0.001), " pop_steady=", snappedf(pop_steady, 0.001), " pop_bone=", pop_bone,
		" pelvis_y=[", snappedf(pelvis_min, 0.001), ",", snappedf(pelvis_max, 0.001), "] ", extra)

func _snap() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out_dir + "frames/f%04d.png" % frame)
	frame += 1

## One segment: phases = [[secs, state, speed, dir], ...]; body
## translates at speed along dir; optional jump arc height.
var nosnap := false
func _segment(name: String, phases: Array, jump_h := 0.0, snap_every := 6) -> void:
	if nosnap: snap_every = 0
	tag.text = name
	_reset_stats(name)
	body.position = Vector3.ZERO
	var step_i := 0
	var air_t := 0.0
	var air_total := 0.0
	for ph in phases:
		if int(ph[1]) == CharacterAnimation.RemoteState.JUMP:
			air_total += float(ph[0])
	for ph in phases:
		var steps := int(float(ph[0]) / STEP)
		for i in steps:
			var state: int = ph[1]
			var speed: float = ph[2]
			var dir: Vector2 = ph[3]
			anim.drive_remote(speed, state, false, dir)
			anim.anim_tree.advance(STEP)
			anim.pump_modifiers()
			if dir.length() > 0.01 and speed > 0.0:
				body.position += Vector3(-dir.x, 0, dir.y).normalized() * speed * STEP
			if state == CharacterAnimation.RemoteState.JUMP and jump_h > 0.0:
				air_t += STEP
				var u := clampf(air_t / maxf(air_total, 0.01), 0.0, 1.0)
				body.position.y = jump_h * 4.0 * u * (1.0 - u)
			elif state != CharacterAnimation.RemoteState.JUMP:
				body.position.y = 0.0
			# --- metrics (after pose + body move for this step) ---
			var pelvis := _bone_world("pelvis")
			pelvis_min = minf(pelvis_min, pelvis.y - body.position.y)
			pelvis_max = maxf(pelvis_max, pelvis.y - body.position.y)
			for b in ["pelvis", "Head", "foot_l", "foot_r"]:
				var local := _bone_world(b) - body.position
				if prev_local.has(b):
					var d: float = local.distance_to(prev_local[b])
					if d > pop_max:
						pop_max = d; pop_bone = b
					if step_i > 60 and d > pop_steady:
						pop_steady = d
				prev_local[b] = local
			for b in ["foot_l", "foot_r"]:
				var w := _bone_world(b)
				if prev_foot_world.has(b) and w.y - body.position.y < 0.12 \
						and state == CharacterAnimation.RemoteState.MOVE and step_i > 30:
					var v: Vector3 = (w - prev_foot_world[b]) / STEP
					if absf(v.y) < 0.6:
						var slide := Vector2(v.x, v.z).length()
						stance_slide_sum += slide; stance_n += 1
						stance_max = maxf(stance_max, slide)
				prev_foot_world[b] = w
			if state == CharacterAnimation.RemoteState.SLIDE and i in [18, 48]:
				var pel := _bone_world("pelvis")
				print("AUDIT midslide seg=", seg_name, " slide_step=", i,
					" pelvis_y=", snappedf(pel.y, 0.001),
					" foot_l_off=", str((_bone_world("foot_l") - pel).snapped(Vector3(0.01,0.01,0.01))),
					" foot_r_off=", str((_bone_world("foot_r") - pel).snapped(Vector3(0.01,0.01,0.01))),
					" head_off=", str((_bone_world("Head") - pel).snapped(Vector3(0.01,0.01,0.01))),
					" anim_rot_y_deg=", snappedf(rad_to_deg(anim.rotation.y), 1.0),
					" slide_dir=", str(anim.current_slide_dir()))
			cam.global_position = body.global_position + Vector3(3.2, 1.3, 0.6)
			cam.look_at(body.global_position + Vector3(0, 0.85, 0), Vector3.UP)
			if snap_every > 0 and step_i % snap_every == 0:
				await _snap()
			step_i += 1
	# Slide orientation read: lead foot offset from pelvis vs travel.
	var extra := ""
	if seg_name.begins_with("SLIDE"):
		var pelvis := _bone_world("pelvis")
		var fl := _bone_world("foot_l") - pelvis
		var fr := _bone_world("foot_r") - pelvis
		extra = "foot_l_off=%s foot_r_off=%s anim_rot_y_deg=%.0f slide_dir=%s" % [
			str(fl.snapped(Vector3(0.01, 0.01, 0.01))),
			str(fr.snapped(Vector3(0.01, 0.01, 0.01))),
			rad_to_deg(anim.rotation.y), str(anim.current_slide_dir())]
	_report(extra)


## Stance contact slide (ball bone, middle-50% of stance, cm/step) —
## same method as test_animation_layers._measure_foot_slide, extended
## to strafe/diag/tac. Local bone pos + body travel at game speed.
func _foot_slide(label: String, speed: float, dir: Vector2, rate_override := 0.0) -> void:
	var M := CharacterAnimation.RemoteState.MOVE
	body.position = Vector3.ZERO
	for i in 90:
		anim.drive_remote(speed, M, false, dir)
		if rate_override > 0.0:
			anim.anim_tree.set("parameters/Alive/TimeScale/scale", rate_override)
			anim.anim_tree.set("parameters/Alive/SprintTimeScale/scale", rate_override)
			anim.anim_tree.set("parameters/Alive/TacTimeScale/scale", rate_override)
		anim.anim_tree.advance(STEP); anim.pump_modifiers()
	var samples: Array = []
	for i in 240:
		anim.drive_remote(speed, M, false, dir)
		if rate_override > 0.0:
			anim.anim_tree.set("parameters/Alive/TimeScale/scale", rate_override)
			anim.anim_tree.set("parameters/Alive/SprintTimeScale/scale", rate_override)
			anim.anim_tree.set("parameters/Alive/TacTimeScale/scale", rate_override)
		anim.anim_tree.advance(STEP); anim.pump_modifiers()
		samples.append([float(i) * STEP,
			anim.skeleton.get_bone_global_pose(bones["ball_l"]).origin,
			anim.skeleton.get_bone_global_pose(bones["ball_r"]).origin])
	var travel := Vector2(-dir.x, dir.y).normalized() * speed # skeleton-local: -x=right, +z=fwd
	var slides: Array[float] = []
	var slide_vels: Array[float] = []
	var stance_secs_list: Array[float] = []
	for side in [1, 2]:
		var min_y := 999.0
		for row in samples:
			min_y = minf(min_y, (row[side] as Vector3).y)
		var stance_start := -1
		for i in range(samples.size()):
			var in_stance: bool = (samples[i][side] as Vector3).y < min_y + 0.05
			if in_stance and stance_start < 0:
				stance_start = i
			elif (not in_stance or i == samples.size() - 1) and stance_start >= 0:
				var stance_end: int = i - 1 if not in_stance else i
				var count: int = stance_end - stance_start + 1
				if count >= 3:
					var a: int = stance_start + count / 4
					var b: int = stance_end - count / 4
					if b > a:
						var pa: Vector3 = samples[a][side]
						var pb: Vector3 = samples[b][side]
						var ta: float = samples[a][0]
						var tb: float = samples[b][0]
						var wa := Vector2(pa.x, pa.z) + travel * ta
						var wb := Vector2(pb.x, pb.z) + travel * tb
						var stance_secs: float = samples[stance_end][0] - samples[stance_start][0]
						slides.append(wa.distance_to(wb) / (tb - ta) * stance_secs)
						slide_vels.append((wb - wa).dot(travel.normalized()) / (tb - ta))
						stance_secs_list.append(stance_secs)
				stance_start = -1
	var total := 0.0
	for v in slides: total += v
	var mean_cm := (total / maxf(slides.size(), 1)) * 100.0 if not slides.is_empty() else -1.0
	var sv := 0.0
	for v in slide_vels: sv += v
	var ss := 0.0
	for v in stance_secs_list: ss += v
	print("AUDIT footslide signed_vel_mps=", snappedf(sv / maxf(slide_vels.size(), 1), 0.01),
		" stance_secs=", snappedf(ss / maxf(stance_secs_list.size(), 1), 0.001))
	print("AUDIT footslide ", label, " speed=", speed, " dir=", str(dir),
		" cm_per_step=", snappedf(mean_cm, 0.1), " segments=", slides.size(),
		" step_rate=", snappedf(anim.current_step_rate(), 0.01),
		" sprint_pos=", str(anim.current_sprint_pos().snapped(Vector2(0.01, 0.01))))


## Clip-alone contact native at rate 1.0: stance ball velocity in
## skeleton-local space (no tree, no IK, no body travel). The
## step-match rate that plants the foot is game_speed / this.
func _clip_contact(clip: String) -> void:
	if not anim.anim_player.has_animation(clip):
		print("AUDIT contact MISSING ", clip); return
	anim.anim_tree.active = false
	anim.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.anim_player.play(clip)
	var samples: Array = []
	for i in 360:
		anim.anim_player.advance(STEP)
		samples.append([float(i) * STEP,
			anim.skeleton.get_bone_global_pose(bones["ball_l"]).origin,
			anim.skeleton.get_bone_global_pose(bones["ball_r"]).origin,
			anim.skeleton.get_bone_global_pose(bones["foot_l"]).origin,
			anim.skeleton.get_bone_global_pose(bones["pelvis"]).origin])
	anim.anim_player.stop()
	for idx in [1, 3, 4]:
		var lo := Vector3(99, 99, 99)
		var hi := Vector3(-99, -99, -99)
		for row in samples:
			var v: Vector3 = row[idx]
			lo = lo.min(v); hi = hi.max(v)
		print("AUDIT range ", clip, " bone_idx=", idx, " span=", str((hi - lo).snapped(Vector3(0.01,0.01,0.01))),
			" y=[", snappedf(lo.y,0.01), ",", snappedf(hi.y,0.01), "]")
	anim.anim_tree.active = true
	var vels: Array[float] = []
	var vels_x: Array[float] = []
	var stances: Array[float] = []
	for side in [1, 2]:
		var min_y := 999.0
		for row in samples:
			min_y = minf(min_y, (row[side] as Vector3).y)
		var stance_start := -1
		for i in range(samples.size()):
			var in_stance: bool = (samples[i][side] as Vector3).y < min_y + 0.05
			if in_stance and stance_start < 0:
				stance_start = i
			elif (not in_stance or i == samples.size() - 1) and stance_start >= 0:
				var stance_end: int = i - 1 if not in_stance else i
				var count: int = stance_end - stance_start + 1
				if count >= 4:
					var a: int = stance_start + count / 4
					var b: int = stance_end - count / 4
					if b > a:
						var pa: Vector3 = samples[a][side]
						var pb: Vector3 = samples[b][side]
						var dt: float = samples[b][0] - samples[a][0]
						vels.append((pb.z - pa.z) / dt)
						vels_x.append((pb.x - pa.x) / dt)
						stances.append(samples[stance_end][0] - samples[stance_start][0])
				stance_start = -1
	var vz := 0.0
	for v in vels: vz += v
	var vx := 0.0
	for v in vels_x: vx += v
	var st := 0.0
	for v in stances: st += v
	var n := maxf(vels.size(), 1)
	print("AUDIT contact ", clip, " len=", snappedf(anim.anim_player.get_animation(clip).length, 0.001),
		" stance_vel_z=", snappedf(vz / n, 0.01), " stance_vel_x=", snappedf(vx / n, 0.01),
		" stance_secs=", snappedf(st / n, 0.001), " segments=", vels.size())


## Ankle stance velocity at rate 1 (foot_l/foot_r, y near min):
## contact native for step matching. Ball pivots at toe-off and
## over-reads; ankle span/stance is the plant speed.
func _clip_ankle(clip: String) -> void:
	if not anim.anim_player.has_animation(clip):
		return
	anim.anim_tree.active = false
	anim.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.anim_player.play(clip)
	var samples: Array = []
	for i in 360:
		anim.anim_player.advance(STEP)
		samples.append([float(i) * STEP,
			anim.skeleton.get_bone_global_pose(bones["foot_l"]).origin,
			anim.skeleton.get_bone_global_pose(bones["foot_r"]).origin])
	anim.anim_player.stop()
	anim.anim_tree.active = true
	for side in [1, 2]:
		var min_y := 999.0
		for row in samples:
			min_y = minf(min_y, (row[side] as Vector3).y)
		var vels: Array[Vector2] = []
		var stances: Array[float] = []
		var stance_start := -1
		for i in range(samples.size()):
			var in_stance: bool = (samples[i][side] as Vector3).y < min_y + 0.04
			if in_stance and stance_start < 0:
				stance_start = i
			elif (not in_stance or i == samples.size() - 1) and stance_start >= 0:
				var stance_end: int = i - 1 if not in_stance else i
				var count: int = stance_end - stance_start + 1
				if count >= 5:
					var a: int = stance_start + count / 4
					var b: int = stance_end - count / 4
					if b > a:
						var pa: Vector3 = samples[a][side]
						var pb: Vector3 = samples[b][side]
						var dt: float = samples[b][0] - samples[a][0]
						vels.append(Vector2((pb.x - pa.x) / dt, (pb.z - pa.z) / dt))
						stances.append(samples[stance_end][0] - samples[stance_start][0])
				stance_start = -1
		var mv := Vector2.ZERO
		for v in vels: mv += v
		var ms := 0.0
		for v in stances: ms += v
		var n := maxf(vels.size(), 1)
		print("AUDIT ankle ", clip, " side=", side, " vel_xz=", str((mv / n).snapped(Vector2(0.01,0.01))),
			" stance_secs=", snappedf(ms / n, 0.001), " segments=", vels.size())

func _run() -> void:
	var I := CharacterAnimation.RemoteState.IDLE
	var M := CharacterAnimation.RemoteState.MOVE
	var SL := CharacterAnimation.RemoteState.SLIDE
	var J := CharacterAnimation.RemoteState.JUMP
	for i in 30:
		anim.drive_remote(0.0, I)
		anim.anim_tree.advance(STEP); anim.pump_modifiers()
	for clip in ["shooter/bs_walk", "shooter/bs_rifle_run", "fresh/Sprint_Fresh",
			"fresh/TacSprint_Fresh", "bs8fix/WZ_Sprint_Right",
			"bs8fix/WZ_Sprint_Diagonal_Fwd_Right", "shooter/bs_strafe_run_right",
			"shooter/bs_run_back", "shooter/bs_strafe_right"]:
		_clip_ankle(clip)
	if "noik" in OS.get_cmdline_user_args():
		anim.perf_lod_tier = 2
		print("AUDIT foot IK disabled via perf_lod_tier=2")
	_foot_slide("walk-fwd", 4.8, Vector2(0, 1))
	_foot_slide("sprint-fwd", 5.5, Vector2(0, 1))
	_foot_slide("tac-fwd", 7.0, Vector2(0, 1))
	_foot_slide("sprint-strafeR", 5.5, Vector2(1, 0))
	_foot_slide("sprint-diagFR", 5.5, Vector2(0.707, 0.707))
	_foot_slide("walk-strafeR", 4.8, Vector2(1, 0))
	_foot_slide("run-back", 4.8, Vector2(0, -1))
	if "footonly" in OS.get_cmdline_user_args():
		print("AUDIT DONE footonly"); get_tree().quit(); return
	await _segment("WALK 4.8 FWD", [[2.0, M, 4.8, Vector2(0, 1)]])
	await _segment("SPRINT 5.5 FWD", [[2.0, M, 5.5, Vector2(0, 1)]])
	await _segment("TAC 7.0 FWD", [[2.0, M, 7.0, Vector2(0, 1)]])
	await _segment("SPRINT 5.5 STRAFE R", [[2.0, M, 5.5, Vector2(1, 0)]])
	await _segment("SPRINT 5.5 DIAG FR", [[2.0, M, 5.5, Vector2(0.707, 0.707)]])
	await _segment("IDLE->SPRINT->IDLE", [[0.6, I, 0.0, Vector2(0, 1)],
		[1.6, M, 5.5, Vector2(0, 1)], [1.2, I, 0.0, Vector2(0, 1)]])
	await _segment("SPRINT FWD->STRAFE R INSTANT", [[1.2, M, 5.5, Vector2(0, 1)],
		[1.2, M, 5.5, Vector2(1, 0)]])
	await _segment("SPRINT STRAFE R->L INSTANT", [[1.2, M, 5.5, Vector2(1, 0)],
		[1.2, M, 5.5, Vector2(-1, 0)]])
	await _segment("JUMP RUNNING 5.5", [[0.8, M, 5.5, Vector2(0, 1)],
		[0.72, J, 5.5, Vector2(0, 1)], [1.0, M, 5.5, Vector2(0, 1)]], 0.55)
	await _segment("JUMP INPLACE", [[0.6, I, 0.0, Vector2(0, 1)],
		[0.72, J, 0.0, Vector2(0, 1)], [1.0, I, 0.0, Vector2(0, 1)]], 0.55)
	await _segment("SLIDE FWD 7.15->4.4", [[0.8, M, 5.5, Vector2(0, 1)],
		[0.48, SL, 7.15, Vector2(0, 1)], [0.47, SL, 5.2, Vector2(0, 1)],
		[1.0, M, 5.5, Vector2(0, 1)]])
	await _segment("SLIDE LEFT", [[0.8, M, 5.5, Vector2(0, 1)],
		[0.95, SL, 6.0, Vector2(-1, 0)], [1.0, M, 4.8, Vector2(0, 1)]])
	await _segment("SLIDE BACK", [[0.8, M, 5.5, Vector2(0, 1)],
		[0.95, SL, 6.0, Vector2(0, -1)], [1.0, M, 4.8, Vector2(0, 1)]])
	await _segment("SLIDE DIAG FR", [[0.8, M, 5.5, Vector2(0, 1)],
		[0.95, SL, 6.0, Vector2(0.707, 0.707)], [1.0, M, 5.5, Vector2(0, 1)]])
	print("AUDIT DONE frames=", frame)
	get_tree().quit()
