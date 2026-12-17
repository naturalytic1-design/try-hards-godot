extends Node
## Minimap proof capture: self arrow, teammate, firing-revealed
## enemy, hidden enemy (absent), ping diamond, cover footprints.
## xvfb-run -a godot --path . --resolution 960x540 res://tools/minimap_capture.tscn
func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.10, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title := Label.new()
	title.text = "MINIMAP: white=self  blue=teammate  red=enemy revealed by firing  yellow=ping"
	title.position = Vector2(30, 20)
	title.add_theme_font_size_override("font_size", 22)
	add_child(title)
	var mm := Minimap.new()
	mm.position = Vector2(60, 70)
	mm.size = Vector2(840, 420)
	add_child(mm)
	var mk := func(pos: Vector3) -> Node3D:
		var n := Node3D.new()
		n.position = pos
		add_child(n)
		return n
	mm.set_actor("self", mk.call(Vector3(4.5, 0, 10)), Minimap.Kind.SELF)
	mm.set_self_yaw(0.42)
	mm.set_actor("mate", mk.call(Vector3(-14, 0, 4)), Minimap.Kind.TEAMMATE)
	mm.set_actor("foe_fired", mk.call(Vector3(12, 0, -6)), Minimap.Kind.ENEMY)
	mm.set_actor("foe_hidden", mk.call(Vector3(-18, 0, -8)), Minimap.Kind.ENEMY)
	mm.reveal("foe_fired")
	mm.add_ping(Vector3(0, 0, -2))
	for i in range(8):
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out/minimap/"))
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/minimap/minimap.png")
	print("[minimap-capture] saved, foe_fired visible=", mm.actor_visible("foe_fired"),
		" foe_hidden visible=", mm.actor_visible("foe_hidden"))
	get_tree().quit()
