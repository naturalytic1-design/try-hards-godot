## UAL clip landmark probe (BUILD 11 Stream B): pelvis-height trajectory
## for the clips the tree needs numbers for — Death01 (trim), Crouch_Fwd
## / Crouch_Idle (crouch height), Slide_Start/Slide/Slide_Exit (slide
## height), ClimbUp_1m (climb rise), LayToIdle (prone end height),
## Jump_Start/Jump/Jump_Land (air time). Run headless.
extends Node

const UAL1 := "res://assets/characters/character-ual-standard.glb"
const UAL2 := "res://assets/characters/character-ual2-standard.glb"

func _probe(skel: Skeleton3D, player: AnimationPlayer, clip: String) -> void:
	var anim: Animation = player.get_animation(clip)
	if anim == null:
		print("[UAL-LAND] %s: MISSING" % clip)
		return
	var length: float = anim.length
	player.play(clip)
	var pelvis_idx := skel.find_bone("pelvis")
	var hand_r_idx := skel.find_bone("hand_r")
	var hand_l_idx := skel.find_bone("hand_l")
	var n := 10
	var line := "[UAL-LAND] %-14s len=%.2f pelvis_y:" % [clip, length]
	var min_y := 1e9
	var max_y := -1e9
	var end_y := 0.0
	for i in range(n + 1):
		var t: float = length * float(i) / float(n)
		player.seek(t, true)
		var y: float = skel.get_bone_global_pose(pelvis_idx).origin.y
		min_y = minf(min_y, y)
		max_y = maxf(max_y, y)
		if i == n:
			end_y = y
		line += " %.2f" % y
	print(line)
	var hr: Vector3 = skel.get_bone_global_pose(hand_r_idx).origin
	var hl: Vector3 = skel.get_bone_global_pose(hand_l_idx).origin
	print("[UAL-LAND] %-14s pelvis min=%.2f max=%.2f end=%.2f | end hands R(%.2f,%.2f,%.2f) L(%.2f,%.2f,%.2f)" % [clip, min_y, max_y, end_y, hr.x, hr.y, hr.z, hl.x, hl.y, hl.z])

func _ready() -> void:
	for spec in [[UAL1, ["Death01", "Crouch_Fwd", "Crouch_Idle", "Jump_Start", "Jump", "Jump_Land", "Sprint", "Walk"]], [UAL2, ["Slide_Start", "Slide", "Slide_Exit", "ClimbUp_1m", "LayToIdle"]]]:
		var path: String = spec[0]
		var rig_scene: PackedScene = ResourceLoader.load(path) as PackedScene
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
		print("[UAL-LAND] === %s ===" % path)
		for clip in spec[1]:
			_probe(skel, player, String(clip))
		inst.queue_free()
	print("[UAL-LAND] DONE")
	get_tree().quit()
