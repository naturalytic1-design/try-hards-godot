extends Node3D
## BO6 modes2 capture (Kill Confirmed + Gun Game). Args after --:
## lobby|kc|gg. Saves a small jpg to the wave renders folder so the
## lobby grid + mode HUDs can be judged against the 8/10 bar.
const OUT_DIR := "/home/hatch/workspace/bo6-wave3/renders"

func _ready() -> void:
	var mode := "lobby"
	for a in OS.get_cmdline_user_args():
		if a in ["lobby", "kc", "gg"]:
			mode = a
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	if mode == "lobby":
		var menu := MenuController.new()
		add_child(menu)
		for i in 30:
			await get_tree().process_frame
		menu.select_game_mode(MatchController.GameMode.KILL_CONFIRMED)
		for i in 10:
			await get_tree().process_frame
	else:
		var gfx: GDScript = load("res://scripts/graphics_aaa.gd")
		add_child(gfx.make_world_environment())
		ArenaNeon.build_arena(self)
		gfx.apply_level(2)
		var cam := Camera3D.new()
		cam.fov = 75.0
		cam.position = Vector3(13.0, 4.5, 13.0)
		add_child(cam)
		cam.look_at(Vector3(-4.0, 0.5, -3.0), Vector3.UP)
		cam.current = true
		var mc := MatchController.new()
		add_child(mc)
		mc.set_game_mode(MatchController.GameMode.KILL_CONFIRMED
			if mode == "kc" else MatchController.GameMode.GUN_GAME)
		mc.add_local_player("YOU")
		mc.start_match()
		var ui := TouchUI.new()
		add_child(ui)
		for i in 5:
			await get_tree().process_frame
		if mode == "kc":
			mc.team_scores[1] = 23
			mc.team_scores[2] = 19
			# Three live tags in frame: enemy (confirm), friendly
			# (deny), enemy further down the lane.
			var spots := [Vector3(8.0, 0, 9.0), Vector3(1.0, 0, 7.0),
				Vector3(-6.0, 0, 9.0)]
			var teams := [2, 1, 2]
			for i in range(spots.size()):
				var tag := KillTag.new()
				add_child(tag)
				tag.set_tag({"id": i + 1, "team": teams[i],
					"position": spots[i]}, 1)
				mc.kc_tags.append({"id": i + 1, "team": teams[i],
					"victim_id": "", "position": spots[i],
					"expires_at": 999.0})
		else:
			mc._set_gg_level("local", 6)
			mc._set_gg_level("bot-1", 9)
		ui.set_objective(mc.get_objective_state(), 1)
		for i in 25:
			await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	var path := "%s/modes-%s.jpg" % [OUT_DIR, mode]
	img.save_jpg(path, 0.82)
	print("MODES CAPTURE ", mode, " ", path)
	get_tree().quit()
