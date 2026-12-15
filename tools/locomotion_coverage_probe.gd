extends Node3D
## Locomotion coverage probe (Animation Shopee set audit, Patrick
## 2026-12-15): measure every locomotion clip actually wired (or
## banked) on the real UAL rig — duration, root/pelvis travel
## (root-motion check), implied ground speed (step x cadence +
## stance-foot contact speed), first-vs-last pose gap (loop connect),
## pelvis height. Run:
##   godot --headless --path . res://tools/locomotion_coverage_probe.tscn
const LIBS := {
	"extra": "res://assets/characters/ual_library.res",
	"kevin": "res://assets/characters/kevin_library_ual.res",
	"shooter": "res://assets/characters/basic_shooter_library_ual.res",
	"rifle": "res://assets/characters/rifle_library_ual.res",
}
# clip -> travel axis in rig space (UAL faces +Z): 2=Z fwd/back, 0=X strafe
const CLIPS := {
	"kevin/kevin_military_idle": 2,
	"shooter/bs_walk": 2,
	"shooter/bs_rifle_run": 2,
	"shooter/bs_walk_back": 2,
	"shooter/bs_run_back": 2,
	"shooter/bs_strafe_left": 0,
	"shooter/bs_strafe_right": 0,
	"shooter/bs_strafe_run_left": 0,
	"shooter/bs_strafe_run_right": 0,
	"shooter/bs_aim_idle": 2,
	"shooter/bs_turn_left": 2,
	"shooter/bs_turn_right45": 2,
	"shooter/bs_jump": 2,
	"shooter/bs_reload": 2,
	"kevin/kevin_run_forward": 2,
	"kevin/kevin_run_left": 0,
	"kevin/kevin_run_right": 0,
	"extra/Idle": 2,
	"extra/Walk": 2,
	"extra/Jog_Fwd": 2,
	"extra/Sprint": 2,
	"extra/strafe_left": 0,
	"extra/strafe_right": 0,
	"extra/Crouch_Idle": 2,
	"extra/Crouch_Fwd": 2,
}
var player: AnimationPlayer
var skel: Skeleton3D

func _pose_snapshot() -> Dictionary:
	var quats := {}
	for i in range(skel.get_bone_count()):
		var bn: String = skel.get_bone_name(i)
		if bn.contains("index") or bn.contains("middle") or bn.contains("ring") or bn.contains("pinky") or bn.contains("thumb") or bn.contains("leaf"):
			continue
		quats[i] = skel.get_bone_global_pose(i).basis.get_rotation_quaternion()
	return {
		"quats": quats,
		"pelvis": skel.get_bone_global_pose(skel.find_bone("pelvis")).origin,
		"foot_l": skel.get_bone_global_pose(skel.find_bone("foot_l")).origin,
		"foot_r": skel.get_bone_global_pose(skel.find_bone("foot_r")).origin,
	}

func _ready() -> void:
	var rig_scene: PackedScene = load("res://assets/characters/character-ual-standard.glb")
	var rig: Node = rig_scene.instantiate()
	add_child(rig)
	player = rig.get_node("AnimationPlayer") as AnimationPlayer
	for lib_name in LIBS:
		if ResourceLoader.exists(LIBS[lib_name]):
			player.add_animation_library(lib_name, load(LIBS[lib_name]))
	# find skeleton
	var stack: Array = [rig]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skel = n
		for c in n.get_children():
			stack.append(c)
	print("[LIB] bones=", skel.get_bone_count(), " pelvis=", skel.find_bone("pelvis"),
		" foot_l=", skel.find_bone("foot_l"), " foot_r=", skel.find_bone("foot_r"),
		" root=", skel.find_bone("root"))
	for lib_name in player.get_animation_library_list():
		var names: Array = []
		for a in player.get_animation_library(lib_name).get_animation_list():
			names.append(a)
		names.sort()
		print("[LIB] ", lib_name, " (", names.size(), "): ", ", ".join(names))
	for clip in CLIPS:
		_measure(clip, CLIPS[clip])
	# loop-seam search: t in (0.3dur, dur] whose pose best matches t=0
	for clip in ["shooter/bs_rifle_run", "shooter/bs_strafe_left", "shooter/bs_run_back"]:
		player.play(clip); player.seek(0.0, true)
		var base := _pose_snapshot()
		var dur: float = player.get_animation(clip).length
		var best_t := dur; var best_gap := 999.0
		for i in range(30, 201):
			var t := dur * float(i) / 200.0
			player.seek(t, true)
			var snap := _pose_snapshot()
			var g := _gap(base, snap)
			if g < best_gap: best_gap = g; best_t = t
		print("[SEAM] ", clip, " best_loop_t=", snappedf(best_t,0.001), "/", dur, " mean_gap=", snappedf(best_gap,0.1))
	# turn clips: pelvis yaw first->last
	for clip in ["shooter/bs_turn_left", "shooter/bs_turn_right45"]:
		player.play(clip); player.seek(0.0, true)
		var y0: float = skel.get_bone_global_pose(skel.find_bone("pelvis")).basis.get_euler().y
		player.seek(player.get_animation(clip).length - 0.001, true)
		var y1: float = skel.get_bone_global_pose(skel.find_bone("pelvis")).basis.get_euler().y
		print("[TURN] ", clip, " pelvis_yaw_deg ", snappedf(rad_to_deg(y0),1), " -> ", snappedf(rad_to_deg(y1),1))
	# cross-clip first-frame pose connects (transition starts)
	var pairs := [["kevin/kevin_military_idle","shooter/bs_walk"],["shooter/bs_walk","shooter/bs_rifle_run"],["shooter/bs_rifle_run","kevin/kevin_run_forward"],["kevin/kevin_military_idle","shooter/bs_turn_left"],["kevin/kevin_military_idle","shooter/bs_turn_right45"],["shooter/bs_walk","shooter/bs_walk_back"],["extra/Crouch_Idle","extra/Crouch_Fwd"],["shooter/bs_aim_idle","shooter/bs_walk"]]
	for pair in pairs:
		player.play(pair[0]); player.seek(0.0, true)
		var a := _pose_snapshot()
		player.play(pair[1]); player.seek(0.0, true)
		var b := _pose_snapshot()
		print("[CONNECT] ", pair[0], " -> ", pair[1], " mean_gap=", snappedf(_gap(a,b),1), " pelvis_dy=", snappedf(absf(a["pelvis"].y-b["pelvis"].y),3))
	get_tree().quit()

func _gap(a: Dictionary, b: Dictionary) -> float:
	var sum_ang := 0.0
	for i in a["quats"]:
		sum_ang += rad_to_deg(2.0 * acos(clampf(absf((a["quats"][i] as Quaternion).dot(b["quats"][i])), 0.0, 1.0)))
	return sum_ang / maxi(a["quats"].size(), 1)

func _measure(clip: String, axis: int) -> void:
	if not player.has_animation(clip):
		print("[CLIP] ", clip, " MISSING")
		return
	var anim: Animation = player.get_animation(clip)
	var dur: float = anim.length
	player.play(clip)
	player.seek(0.0, true)
	var first := _pose_snapshot()
	# sample foot-relative-to-pelvis along travel axis + stance contact speed
	var hz := 120
	var steps := maxi(int(dur * hz), 2)
	var rel_l: Array = []
	var rel_r: Array = []
	var contact_speeds: Array = []
	var prev_fl := Vector3.ZERO
	var prev_fr := Vector3.ZERO
	var pelvis_min_y := 99.0
	var pelvis_max_y := -99.0
	for i in range(steps + 1):
		var t := dur * float(i) / float(steps)
		player.seek(t, true)
		var pelvis: Vector3 = skel.get_bone_global_pose(skel.find_bone("pelvis")).origin
		var fl: Vector3 = skel.get_bone_global_pose(skel.find_bone("foot_l")).origin
		var fr: Vector3 = skel.get_bone_global_pose(skel.find_bone("foot_r")).origin
		pelvis_min_y = minf(pelvis_min_y, pelvis.y)
		pelvis_max_y = maxf(pelvis_max_y, pelvis.y)
		rel_l.append((fl - pelvis)[axis])
		rel_r.append((fr - pelvis)[axis])
		if i > 0:
			var dt := dur / float(steps)
			# stance foot: low foot moving backward relative to pelvis;
			# its ground-relative speed should be ~0 when body travels
			# at native speed, so |d(rel)/dt| estimates native speed.
			for pair in [[fl, prev_fl], [fr, prev_fr]]:
				var foot: Vector3 = pair[0]
				var drel: float = ((foot - pelvis) - (pair[1] - pelvis))[axis] / dt
				if foot.y < 0.14 and absf(drel) > 0.2:
					contact_speeds.append(absf(drel))
		prev_fl = fl
		prev_fr = fr
	player.seek(dur - 0.001, true)
	var last := _pose_snapshot()
	# first-vs-last pose gap
	var sum_ang := 0.0
	var max_ang := 0.0
	var max_bone := ""
	for i in first["quats"]:
		var d: float = rad_to_deg(2.0 * acos(clampf(absf((first["quats"][i] as Quaternion).dot(last["quats"][i])), 0.0, 1.0)))
		sum_ang += d
		if d > max_ang:
			max_ang = d
			max_bone = skel.get_bone_name(i)
	var mean_ang: float = sum_ang / maxi(first["quats"].size(), 1)
	# step x cadence: peaks of rel offset (foot strike = max forward
	# offset; for strafe/back the sign flips but peaks still count)
	var strikes := 0
	var separations: Array = []
	for rel in [rel_l, rel_r]:
		for i in range(1, rel.size() - 1):
			if rel[i] > rel[i - 1] and rel[i] >= rel[i + 1] and rel[i] > 0.05:
				strikes += 1
				var other: Array = rel_r if rel == rel_l else rel_l
				separations.append(absf(rel[i] - other[i]))
	var step_len := 0.0
	if not separations.is_empty():
		var s := 0.0
		for v in separations:
			s += v
		step_len = s / separations.size()
	var cadence: float = float(strikes) / dur if dur > 0.0 else 0.0
	contact_speeds.sort()
	var contact_med := 0.0
	if not contact_speeds.is_empty():
		contact_med = contact_speeds[contact_speeds.size() / 2]
	var pelvis_travel: Vector3 = last["pelvis"] - first["pelvis"]
	print("[CLIP] %-32s dur=%.2fs loop=%d pelvis_y=%.2f..%.2f root_travel_xz=%.3fm (%.3f m/s) step=%.2fm cad=%.2f/s step_speed=%.2f contact_med=%.2f pose_gap mean=%.1fdeg max=%.1fdeg(%s) pelvis_dy=%.3f foot_d=%.2f/%.2f" % [
		clip, dur, anim.loop_mode, pelvis_min_y, pelvis_max_y,
		Vector2(pelvis_travel.x, pelvis_travel.z).length(),
		Vector2(pelvis_travel.x, pelvis_travel.z).length() / maxf(dur, 0.01),
		step_len, cadence, step_len * cadence, contact_med,
		mean_ang, max_ang, max_bone, pelvis_travel.y,
		(first["foot_l"] as Vector3).distance_to(last["foot_l"]),
		(first["foot_r"] as Vector3).distance_to(last["foot_r"])])
