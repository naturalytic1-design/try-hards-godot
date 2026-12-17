extends Control
## Morph/pulse sequence frames -> out/hitmarker/frames/*.png
## (ffmpeg assembles hitmarker-morph.mp4). Idle + -> body hits ->
## headshot -> kill -> settle back to +.
const OUT := "res://out/hitmarker/frames/"
var frame := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.16, 0.20)
	bg.size = Vector2(1920, 1080)
	add_child(bg)
	var hm := Hitmarker.new()
	hm.position = Vector2(960, 540) - hm.size / 2.0
	hm.scale = Vector2.ONE * 5.0
	add_child(hm)
	var dn := FeelDamageNumbers.new()
	add_child(dn)
	var shoot := func() -> void:
		var img := get_viewport().get_texture().get_image()
		img = img.get_region(Rect2i(480, 180, 960, 720))
		img.save_png(OUT + "f%03d.png" % frame)
		frame += 1
	# Idle + (0.3s), body hits x3, headshot, kill, settle.
	for i in 9:
		await get_tree().process_frame
		shoot.call()
	for hit in [[10.0, false, false], [10.0, false, false], [20.0, true, false], [20.0, false, true]]:
		hm.set_variant(hit[1], hit[2])
		hm.hit_pulse()
		dn.show_damage_number(Vector2(1080, 470), hit[0], hit[2], hit[1])
		for i in 12:
			await get_tree().process_frame
			shoot.call()
	hm.clear_hit()
	for i in 15:
		await get_tree().process_frame
		shoot.call()
	print("[hitmarker-video] frames=", frame)
	get_tree().quit()
