extends Node
## Flagship lobby / loadout / LAN-lobby capture at phone size
## 1600x720 (20:9 landscape, 2026-12-22).
## Usage: godot --path . tools/ui_lobby_capture_dec22.tscn -- --outdir=/abs/dir --tag=after
func _ready() -> void:
	var outdir := "/tmp/ui-lobby-capture"
	var tag := "after"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--outdir="):
			outdir = a.trim_prefix("--outdir=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(outdir)
	get_window().size = Vector2i(1600, 720)
	var m := MenuController.new()
	add_child(m)
	m.progress = TryHardsProgress.new()
	await get_tree().create_timer(3.5).timeout
	await RenderingServer.frame_post_draw
	_save(outdir.path_join("lobby-%s.png" % tag))
	m._on_loadout_pressed()
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	_save(outdir.path_join("loadout-%s.png" % tag))
	m._loadout_ui.visible = false
	m._menu_layer.visible = false
	m._lobby_ui.show_lobby([
		{"name": "YOU", "is_host": true},
		{"name": "OPERATOR-2", "is_host": false},
		{"name": "OPERATOR-3", "is_host": false},
	], true, "HOST MATCH")
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	_save(outdir.path_join("lan-lobby-%s.png" % tag))
	print("UI_LOBBY_CAPTURE_DONE ", tag)
	get_tree().quit()

func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
