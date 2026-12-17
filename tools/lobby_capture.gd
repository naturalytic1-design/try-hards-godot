## Lobby capture (Patrick 2026-12-17): training + LAN states.
extends Node

func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/lobby"))
	var m := MenuController.new()
	add_child(m)
	await get_tree().create_timer(3.5).timeout
	await RenderingServer.frame_post_draw
	_save("res://out/lobby/lobby-training.png")
	m.select_mode(MenuController.LobbyMode.LAN)
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	_save("res://out/lobby/lobby-lan.png")
	print("LOBBY_CAPTURE_DONE")
	get_tree().quit()

func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(path))
