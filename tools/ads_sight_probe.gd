extends Node3D
## ADS sight-axis probe: mean/min/max HP_sight camera-space
## position over a full idle-breathing cycle at MOD_ADS_POS,
## per modular weapon. Sight belongs on axis (x=y=0) on average
## with small breathing excursion.
func _ready() -> void:
	for vid in ["car15", "madson_d9", "colt_1911"]:
		var root := Node3D.new()
		root.position = CodVmVariant.MOD_ADS_POS
		add_child(root)
		var rig := TryHardsFpvBsRig.new()
		rig.position = CodVmVariant.MOD_RIG_OFFSET
		root.add_child(rig)
		rig.auto_advance = false
		rig.set_process(false)
		rig.set_weapon_viewmodel(vid)
		rig.force_clip("idle")
		var sum := Vector3.ZERO
		var mn := Vector3(9, 9, 9)
		var mx := Vector3(-9, -9, -9)
		var n := 0
		for i in 24: # 2.4 s idle cycle, sampled every 0.1 s
			for j in 6:
				rig.advance(1.0 / 60.0)
			await get_tree().physics_frame
			await get_tree().physics_frame
			rig.advance(0.0)
			var p: Vector3 = rig.hardpoints["HP_sight"].global_position
			sum += p
			mn = mn.min(p)
			mx = mx.max(p)
			n += 1
		print("ADS_SIGHT ", vid, " mean=", sum / n, " min=", mn, " max=", mx)
		root.queue_free()
	get_tree().quit()
