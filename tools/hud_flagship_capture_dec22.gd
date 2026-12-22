extends Node
## Flagship HUD render proof (Patrick 2026-12-22): full in-game HUD
## populated like a live match — minimap+UAV+ping, kill feed, medal,
## announcer, score popup, streak pill, pickup list, health/ammo,
## touch cluster, joystick pushed up — over the loading backdrop.
## Run (windowed under Xvfb): godot --path . tools/hud_flagship_capture_dec22.tscn
## Output: res://out/ui-hud-dec22/hud.png (+ hud-hit.png hitmarker state)
func _ready() -> void:
	get_window().size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://out/ui-hud-dec22"))
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	var bg := TextureRect.new()
	var bg_img := Image.load_from_file(
		ProjectSettings.globalize_path("res://assets/ui/loading_bg.jpg"))
	bg.texture = ImageTexture.create_from_image(bg_img)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate = Color(0.72, 0.76, 0.82)
	bg_layer.add_child(bg)
	# Loot near the player so the pickup list shows real rows.
	var gun := WeaponPickup.new()
	gun.setup(WeaponDefs.WeaponKind.MP5, 24, 90)
	add_child(gun)
	gun.global_position = Vector3(0.8, 0, -0.6)
	var plate := ArmourPlatePickup.new()
	plate.one_shot = true
	add_child(plate)
	plate.global_position = Vector3(-1.1, 0, -0.9)
	var equip := EquipmentPickup.new()
	equip.one_shot = true
	add_child(equip)
	equip.global_position = Vector3(0.2, 0, -2.6)
	var combat := PlayerCombat.new()
	add_child(combat)
	combat.global_position = Vector3.ZERO
	var ui := TouchUI.new()
	add_child(ui)
	for i in 6:
		await get_tree().process_frame
	ui.combat = combat
	ui._on_health_changed(72.0)
	ui._on_ammo_changed(18, 30)
	ui._weapon_label.text = "MP5 • AUTO"
	ui._score_label.text = "KILLS 7  •  DEATHS 2"
	ui.set_timer(247.0)
	ui._objective_label.text = "HARDPOINT  42 — 35  •  HILL LIVE"
	ui._objective_label.visible = true
	ui.kill_feed_add("YOU", "RAZOR", true)
	ui.kill_feed_add("NOVA-7", "TALON", false)
	ui.kill_feed_add("YOU", "KORVAX", false)
	ui.reward_announcer("DOUBLE ELIMINATION", "Two down — keep pushing")
	ui.reward_medal("double_kill", "DOUBLE KILL", "Two eliminations in quick succession", 200, 1)
	ui.reward_hud.show_popup(100, "HEADSHOT")
	ui.reward_hud.show_popup(50, "ELIMINATION")
	ui.reward_hud.set_streak(2, "UAV", 1)
	# Minimap actors: self + teammate + revealed enemy + ping + UAV.
	var self_node := Node3D.new()
	add_child(self_node)
	self_node.global_position = Vector3(-4, 0, 3)
	var mate := Node3D.new()
	add_child(mate)
	mate.global_position = Vector3(6, 0, -2)
	var foe := Node3D.new()
	add_child(foe)
	foe.global_position = Vector3(12, 0, -8)
	ui.minimap.set_actor("self", self_node, Minimap.Kind.SELF)
	ui.minimap.set_actor("mate", mate, Minimap.Kind.TEAMMATE)
	ui.minimap.set_actor("foe", foe, Minimap.Kind.ENEMY)
	ui.minimap.set_self_yaw(0.6)
	ui.minimap.reveal("foe", 99.0)
	ui.minimap.set_uav(true, false)
	ui.minimap.add_ping(Vector3(16, 0, 6), "")
	ui._pickup_list.refresh(combat)
	# Joystick pushed up-forward like a sprinting thumb.
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.pressed = true
	press.position = Vector2(300, 830)
	ui._on_aim_gui_input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(345, 725)
	ui._on_aim_gui_input(drag)
	for i in 8:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://out/ui-hud-dec22/hud.png")
	print("HUD CAPTURE ", img.get_size(), " pickup_rows=", ui._pickup_list.entry_count())
	# Second state: kill hitmarker morph at centre.
	ui.show_hit_feedback(34.0, true, true)
	for i in 3:
		await get_tree().process_frame
	img = get_viewport().get_texture().get_image()
	img.save_png("res://out/ui-hud-dec22/hud-hit.png")
	print("HUD HIT CAPTURE done")
	get_tree().quit()
