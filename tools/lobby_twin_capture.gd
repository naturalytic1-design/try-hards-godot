extends Node
## Lobby twin capture at the reference size 2048x1152.
## Selects the Shipment/Domination card (as a player tap would) so
## the queued state matches the reference frame.
## Usage: godot --path . tools/lobby_twin_capture.tscn -- --out=/abs/file.png
func _ready() -> void:
	var out := "/tmp/lobby-twin.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	get_window().size = Vector2i(2048, 1152)
	var m := MenuController.new()
	add_child(m)
	m.progress = TryHardsProgress.new()
	await get_tree().create_timer(0.5).timeout
	m.select_map(MapCatalog.MapId.CONTAINER_YARD)
	m.select_game_mode(MatchController.GameMode.DOMINATION)
	await get_tree().create_timer(3.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out)
	print("LOBBY_TWIN_CAPTURE_DONE ", out, " ", img.get_size())
	get_tree().quit()
