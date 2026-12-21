extends Node
## Lobby / loadout / match-end capture at phone size 1600x720
## (20:9 landscape, BO6 wave 3 lobby pass 2026-12-21).
## Usage: godot --path . tools/lobby_loadout_capture_dec21.tscn -- --outdir=/abs/dir --tag=before
func _ready() -> void:
	var outdir := "/tmp/lobby-capture"
	var tag := "before"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--outdir="):
			outdir = a.trim_prefix("--outdir=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(outdir)
	get_window().size = Vector2i(1600, 720)
	var m := MenuController.new()
	add_child(m)
	# Real progression object (fresh save state) so the player card,
	# missions and loadout strip render their real first-run data.
	m.progress = TryHardsProgress.new()
	await get_tree().create_timer(3.5).timeout
	await RenderingServer.frame_post_draw
	_save(outdir.path_join("lobby-%s.png" % tag))
	m._on_loadout_pressed()
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	_save(outdir.path_join("loadout-%s.png" % tag))
	m._loadout_ui.visible = false
	# Match-end with a full 10-row team table + real-format
	# progression block (same strings _progression_text emits).
	m._build_match_end()
	var rows: Array = [
		{"name": "YOU", "kills": 18, "deaths": 7},
		{"name": "BOT-2", "kills": 14, "deaths": 11},
		{"name": "BOT-5", "kills": 12, "deaths": 9},
		{"name": "BOT-1", "kills": 11, "deaths": 13},
		{"name": "BOT-7", "kills": 9, "deaths": 10},
		{"name": "BOT-3", "kills": 8, "deaths": 12},
		{"name": "BOT-9", "kills": 6, "deaths": 14},
		{"name": "BOT-4", "kills": 5, "deaths": 9},
	]
	m.match_end_ui.show_match_end("YOU", rows, true,
		"DEATHS 7  •  ACCURACY 42%",
		"+640 XP  •  LV 4 OPERATOR  •  XP 320/900\nKILLS +360  •  WIN +150  •  MVP +130\nMEDALS: VICTOR  •  MVP  •  RAMPAGE\nLEVEL UP! LV 4  •  UNLOCKED: MP5")
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	_save(outdir.path_join("results-%s.png" % tag))
	print("LOBBY_LOADOUT_CAPTURE_DONE ", tag)
	get_tree().quit()

func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
