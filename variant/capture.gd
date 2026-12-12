extends SceneTree
## Chafmere variant capture: hip / ADS / firing / reload stills.
## Run: xvfb-run godot --path . --script variant/capture.gd
## Env: OUTDIR=path

var _out := "/home/hatch/workspace/try-hards-chafmere/out/chafmere"

func _init() -> void:
	if OS.get_environment("OUTDIR") != "":
		_out = OS.get_environment("OUTDIR")
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().size = Vector2i(1920, 1080)
	var scene: Node = load("res://variant/chafmere_main.tscn").instantiate()
	get_root().add_child(scene)
	for i in 150:
		await process_frame
	await _shot("hip")
	scene._on_ads_changed(true)
	for i in 40:
		await process_frame
	await _shot("ads")
	scene._on_ads_changed(false)
	for i in 30:
		await process_frame
	_act("Shoot", true)
	for i in 12:
		await process_frame
	await _shot("firing")
	_act("Shoot", false)
	_act("Reload", true)
	await process_frame
	_act("Reload", false)
	for i in 40:
		await process_frame
	await _shot("reload")
	print("CAPTURE DONE")
	quit(0)

func _shot(name: String) -> void:
	await process_frame
	get_root().get_texture().get_image().save_png(
		"%s/%s.png" % [_out, name])
	print("SHOT ", name)

func _act(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
