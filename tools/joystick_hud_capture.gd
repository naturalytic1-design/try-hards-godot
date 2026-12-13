extends SceneTree
func _init() -> void:
	root.size = Vector2i(1920, 1080)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.1, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var touch := TouchUI.new()
	root.add_child(touch)
	await process_frame
	await process_frame
	# Thumb down-left, dragged up: base under thumb, tip offset.
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = Vector2(320, 820)
	touch._joystick._input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(320, 700)
	touch._joystick._input(drag)
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://out/joystick/hud-joystick.png")
	print("saved stick=", touch._stick, " output=", touch._joystick.get("output"))
	quit()
