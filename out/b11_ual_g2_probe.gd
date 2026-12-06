## UAL G2 probe (BUILD 11 Stream B, Stage 1): is the frozen look bad
## clips, or a drive that doesn't advance gait phase — answered on the
## UAL rig. Plays the UAL Sprint/Walk clips directly (no tree yet) at
## sprint rate and samples thigh angles 0.3 s apart, per 0.3 s window.
## Run: godot --headless --path . res://out/b11_ual_g2_probe.tscn
extends Node

const UAL1 := "res://assets/characters/character-ual-standard.glb"

func _thigh_deg(skel: Skeleton3D, bone: String) -> Vector2:
	var idx := skel.find_bone(bone)
	var e: Vector3 = skel.get_bone_global_pose(idx).basis.get_euler()
	return Vector2(rad_to_deg(e.x), rad_to_deg(e.y))

func _run_clip(skel: Skeleton3D, player: AnimationPlayer, clip: String, rate: float, seconds: float) -> void:
	var anim: Animation = player.get_animation(clip)
	var length: float = anim.length
	player.play(clip)
	print("[UAL-G2] === %s rate=%.2f len=%.2f ===" % [clip, rate, length])
	var dt := 1.0 / 60.0
	var t := 0.0
	var sim_t := 0.0
	var samples: Array = [] # [sim_t, thigh_l.x, thigh_r.x, pelvis_y, foot_l_y]
	while sim_t < seconds:
		player.seek(fmod(t, length), true)
		var tl := _thigh_deg(skel, "thigh_l")
		var tr := _thigh_deg(skel, "thigh_r")
		var pelvis_y: float = skel.get_bone_global_pose(skel.find_bone("pelvis")).origin.y
		var foot_y: float = skel.get_bone_global_pose(skel.find_bone("foot_l")).origin.y
		samples.append([sim_t, tl.x, tr.x, pelvis_y, foot_y])
		t += dt * rate
		sim_t += dt
	# Per-0.3s-window thigh range.
	var win := 0.3
	var wstart := 0.0
	while wstart < seconds:
		var lo_l := 1e9
		var hi_l := -1e9
		var lo_r := 1e9
		var hi_r := -1e9
		var n := 0
		for s in samples:
			if s[0] >= wstart and s[0] < wstart + win:
				lo_l = minf(lo_l, s[1])
				hi_l = maxf(hi_l, s[1])
				lo_r = minf(lo_r, s[2])
				hi_r = maxf(hi_r, s[2])
				n += 1
		if n > 0:
			print("[UAL-G2] window %.1f-%.1f: thighL range %.1f deg, thighR range %.1f deg (n=%d)" % [wstart, wstart + win, hi_l - lo_l, hi_r - lo_r, n])
		wstart += win
	# 0.3 s-apart spot deltas (the showcase sampling).
	for base in [0.0, 0.3, 0.6, 0.9, 1.2]:
		var a := -1
		var b := -1
		for i in range(samples.size()):
			if a < 0 and samples[i][0] >= base:
				a = i
			if b < 0 and samples[i][0] >= base + 0.3:
				b = i
		if a >= 0 and b >= 0:
			print("[UAL-G2] 0.3s-apart t=%.1f->%.1f: thighL d=%.1f thighR d=%.1f pelvis d=%.2f" % [base, base + 0.3, absf(samples[b][1] - samples[a][1]), absf(samples[b][2] - samples[a][2]), absf(samples[b][3] - samples[a][3])])
	# Full-cycle thigh range over one loop.
	var lo := 1e9
	var hi := -1e9
	var flo := 1e9
	var fhi := -1e9
	for s in samples:
		lo = minf(lo, s[1])
		hi = maxf(hi, s[1])
		flo = minf(flo, s[4])
		fhi = maxf(fhi, s[4])
	print("[UAL-G2] full-run thighL range %.1f deg, footL lift %.2f m" % [hi - lo, fhi - flo])

func _ready() -> void:
	var rig_scene: PackedScene = ResourceLoader.load(UAL1) as PackedScene
	if rig_scene == null:
		print("[UAL-G2] LOAD FAILED")
		get_tree().quit(1)
		return
	var inst: Node = rig_scene.instantiate()
	add_child(inst)
	var skel: Skeleton3D = null
	var player: AnimationPlayer = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if skel == null and n is Skeleton3D:
			skel = n
		if player == null and n is AnimationPlayer:
			player = n
		for ch in n.get_children():
			stack.append(ch)
	player.play("Sprint")
	_run_clip(skel, player, "Sprint", 1.45, 2.0)
	_run_clip(skel, player, "Sprint", 1.0, 2.0)
	_run_clip(skel, player, "Walk", 1.0, 2.0)
	print("[UAL-G2] DONE")
	get_tree().quit()
