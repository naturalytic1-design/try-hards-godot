## One-shot migration generator (Step 3): writes resources/guns/*.tres
## from the pre-Step-3 tuned values (weapon_defs + WeaponResource +
## WeaponTuning). Run headless:
##   godot --headless --path . --script tools/gen_gun_data.gd
## The .tres files are the source of truth afterwards; edit them,
## not this script. Kept in repo as the migration record.
extends SceneTree

func _falloff(per_10m: float) -> PackedVector2Array:
	var t := PackedVector2Array()
	for d in [0.0, 10.0, 20.0, 30.0, 45.0, 60.0, 100.0]:
		t.append(Vector2(d, pow(per_10m, d / 10.0)))
	return t

func _init() -> void:
	var shot: AudioStream = load("res://audio/shot.ogg")
	var reload: AudioStream = load("res://audio/reload.ogg")

	var ak := GunData.new()
	ak.gun_id = "ak47"
	ak.display_name = "AK"
	ak.category = GunData.Category.AR
	ak.fire_modes = [GunData.FireMode.AUTO, GunData.FireMode.BURST, GunData.FireMode.SEMI]
	ak.rpm = 600.0
	ak.burst_count = 3
	ak.mag_size = 30
	ak.reload_tactical_secs = 2.3
	ak.reload_empty_secs = 2.9
	ak.ads_time_secs = 0.28
	ak.swap_time_secs = 0.5
	ak.sprint_out_time_secs = 0.18
	ak.base_damage = 34.0
	ak.falloff_table = _falloff(0.98)
	ak.headshot_mult = 4.0
	ak.penetration_depth_m = 0.20
	ak.recoil_pattern_pitch_deg = PackedFloat32Array(
		[0.42, 0.48, 0.52, 0.50, 0.46, 0.42, 0.40, 0.38, 0.36, 0.35])
	ak.recoil_pattern_yaw_deg = PackedFloat32Array(
		[0.02, 0.05, 0.08, 0.10, 0.08, 0.04, -0.02, -0.06, -0.08, -0.06])
	ak.viewmodel_kick_rot = Vector3(0.05, 0.02, 0)
	ak.hip_spread_deg = 0.25
	ak.ads_spread_deg = 0.075
	ak.movement_penalty_deg = 4.25
	ak.jump_penalty_deg = 8.75
	ak.crouch_spread_mult = 0.7
	ak.bloom_per_shot_deg = 0.12
	ak.bloom_max_deg = 2.5
	ak.projectile_speed_mps = 650.0
	ak.fire_near = shot
	ak.fire_far = shot
	ak.fire_pitch = 0.95
	ak.reload_steps = [reload]

	var mp5 := GunData.new()
	mp5.gun_id = "mp5"
	mp5.display_name = "MP5"
	mp5.category = GunData.Category.SMG
	mp5.fire_modes = [GunData.FireMode.AUTO, GunData.FireMode.BURST]
	mp5.rpm = 800.0
	mp5.burst_count = 3
	mp5.mag_size = 30
	mp5.reload_tactical_secs = 2.0
	mp5.reload_empty_secs = 2.6
	mp5.ads_time_secs = 0.24
	mp5.swap_time_secs = 0.4
	mp5.sprint_out_time_secs = 0.15
	mp5.base_damage = 24.0
	mp5.falloff_table = _falloff(0.85)
	mp5.headshot_mult = 3.0
	mp5.penetration_depth_m = 0.05
	mp5.recoil_pattern_pitch_deg = PackedFloat32Array(
		[0.26, 0.30, 0.32, 0.30, 0.28, 0.26, 0.24, 0.23])
	mp5.recoil_pattern_yaw_deg = PackedFloat32Array(
		[0.01, 0.03, 0.04, 0.03, 0.01, -0.02, -0.03, -0.02])
	mp5.viewmodel_kick_rot = Vector3(0.035, 0.015, 0)
	mp5.hip_spread_deg = 0.45
	mp5.ads_spread_deg = 0.135
	mp5.movement_penalty_deg = 1.35
	mp5.jump_penalty_deg = 5.55
	mp5.crouch_spread_mult = 0.75
	mp5.bloom_per_shot_deg = 0.08
	mp5.bloom_max_deg = 2.0
	mp5.bloom_recovery_deg_per_sec = 3.5
	mp5.sway_amount = 0.85
	mp5.projectile_speed_mps = 420.0
	mp5.fire_near = shot
	mp5.fire_far = shot
	mp5.fire_pitch = 1.05
	mp5.reload_steps = [reload]

	var glock := GunData.new()
	glock.gun_id = "glock"
	glock.display_name = "Glock"
	glock.category = GunData.Category.PISTOL
	glock.fire_modes = [GunData.FireMode.SEMI]
	glock.rpm = 60.0 / 0.13
	glock.mag_size = 20
	glock.reload_tactical_secs = 1.6
	glock.reload_empty_secs = 2.2
	glock.ads_time_secs = 0.20
	glock.swap_time_secs = 0.3
	glock.sprint_out_time_secs = 0.12
	glock.base_damage = 22.0
	glock.falloff_table = _falloff(0.88)
	glock.headshot_mult = 3.2
	glock.penetration_depth_m = 0.05
	glock.recoil_pattern_pitch_deg = PackedFloat32Array([0.30, 0.32])
	glock.recoil_pattern_yaw_deg = PackedFloat32Array([0.02, -0.02])
	glock.viewmodel_kick_rot = Vector3(0.025, 0.01, 0)
	glock.hip_spread_deg = 0.45
	glock.ads_spread_deg = 0.135
	glock.movement_penalty_deg = 1.35
	glock.jump_penalty_deg = 5.55
	glock.crouch_spread_mult = 0.75
	glock.bloom_per_shot_deg = 0.15
	glock.bloom_max_deg = 1.5
	glock.bloom_recovery_deg_per_sec = 4.0
	glock.sway_amount = 0.7
	glock.projectile_speed_mps = 360.0
	glock.fire_near = shot
	glock.fire_far = shot
	glock.fire_pitch = 1.15
	glock.reload_steps = [reload]

	DirAccess.make_dir_recursive_absolute("res://resources/guns")
	for pair in [[ak, "ak47"], [mp5, "mp5"], [glock, "glock"]]:
		var g: GunData = pair[0]
		var errs := g.validate()
		if not errs.is_empty():
			push_error("gen_gun_data: %s invalid: %s" % [pair[1], errs])
			quit(1)
			return
		var err := ResourceSaver.save(g, "res://resources/guns/%s.tres" % pair[1])
		print("gen_gun_data: ", pair[1], " save err=", err)
		if err != OK:
			quit(1)
			return
	quit(0)
