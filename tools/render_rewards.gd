## Render proof for the Wave 3 reward layer (medals / announcer /
## streak pill / UAV minimap / scoreboard). Run windowed under Xvfb:
##   xvfb-run -a godot --resolution 1920x1080 -s tools/render_rewards.gd
## Writes out/rewards-hud.png + out/rewards-scoreboard.png.
## Backdrop is a drawn dusk yard (gradient sky, container silhouettes,
## ground) so the HUD is judged against a game-like frame, not void.
extends SceneTree

class Backdrop:
	extends Control
	func _draw() -> void:
		# dusk sky gradient
		for i in 48:
			var t := float(i) / 48.0
			var col := Color(0.05, 0.08, 0.14).lerp(Color(0.45, 0.28, 0.20), pow(t, 1.6))
			draw_rect(Rect2(0, size.y * 0.62 * t, size.x, size.y * 0.62 / 48.0 + 1), col)
		# distant container silhouettes
		var cols := [Color(0.10, 0.16, 0.22), Color(0.30, 0.14, 0.10),
			Color(0.12, 0.20, 0.16), Color(0.22, 0.20, 0.24)]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var x := -40.0
		var ci := 0
		while x < size.x:
			var w := rng.randf_range(220.0, 420.0)
			var h := rng.randf_range(120.0, 300.0)
			var base := size.y * 0.62
			draw_rect(Rect2(x, base - h, w, h), cols[ci % cols.size()])
			for rib in range(1, int(w / 26.0)):
				draw_line(Vector2(x + rib * 26.0, base - h + 6),
					Vector2(x + rib * 26.0, base - 6), Color(0, 0, 0, 0.25), 3.0)
			x += w + rng.randf_range(6.0, 60.0)
			ci += 1
		# ground
		draw_rect(Rect2(0, size.y * 0.62, size.x, size.y * 0.38), Color(0.13, 0.12, 0.11))
		for i in 9:
			var y := size.y * (0.64 + 0.045 * i)
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.30), 2.0)
		# crosshair
		var c := size / 2.0
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * 14, c + d * 30, Color(1, 1, 1, 0.9), 3.0)
		draw_circle(c, 2.5, Color(1, 1, 1, 0.9))

var _frame := 0
var _hud: RewardHud
var _board: Scoreboard
var _mm: Minimap

func _initialize() -> void:
	root.size = Vector2i(1920, 1080)
	var bg := Backdrop.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	# minimap top-left with UAV sweep live + actors + ping
	_mm = Minimap.new()
	_mm.position = Vector2(48, 120)
	_mm.size = Vector2(380, 244)
	root.add_child(_mm)
	var mk := func(pos: Vector3, kind: int, id: String) -> void:
		var n := Node3D.new()
		n.position = pos
		root.add_child(n)
		_mm.set_actor(id, n, kind)
	mk.call(Vector3(-6, 0, 8), Minimap.Kind.SELF, "local")
	_mm.set_self_yaw(-0.6)
	mk.call(Vector3(14, 0, -10), Minimap.Kind.ENEMY, "bot-1")
	mk.call(Vector3(-18, 0, -6), Minimap.Kind.ENEMY, "bot-2")
	mk.call(Vector3(4, 0, 12), Minimap.Kind.ENEMY, "bot-3")
	_mm.set_uav(true)
	_mm.add_ping(Vector3(10, 0, -2))
	for i in 30:
		_mm._process(0.05)

	var feed := KillFeed.new()
	feed.position = Vector2(48, 392)
	feed.size = Vector2(560, 260)
	feed.setup(1.0)
	root.add_child(feed)
	feed.add_kill("YOU", "VIPER", true)
	feed.add_kill("HAVOC", "ROOK", false)

	_hud = RewardHud.new()
	_hud.setup(1.0)
	root.add_child(_hud)
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.show_announcer("TRIPLE KILL", "3 rapid kills")
	_hud.show_medal("triple_kill", "TRIPLE KILL", "3 rapid kills", 75, 1)
	_hud.show_popup(125, "ELIMINATION")
	_hud.show_popup(100, "ELIMINATION")
	_hud.set_banked("UAV")
	_hud.set_streak(3, "ADVANCED_UAV", 5)
	_hud.advance_time(0.45)

	_board = Scoreboard.new()
	_board.setup(1.0)
	root.add_child(_board)
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.set_rows([
		{"id": "local", "name": "YOU", "is_bot": false, "kills": 8, "deaths": 3},
		{"id": "bot-1", "name": "VIPER", "is_bot": true, "kills": 7, "deaths": 5},
		{"id": "bot-2", "name": "HAVOC", "is_bot": true, "kills": 6, "deaths": 6},
		{"id": "bot-3", "name": "ROOK", "is_bot": true, "kills": 4, "deaths": 7},
		{"id": "bot-4", "name": "SABLE", "is_bot": true, "kills": 2, "deaths": 8},
	], "local")
	_board.set_header("FREE FOR ALL", "2:41", 10, 3)

func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 12:
		_save("res://out/rewards-hud.png")
		_board.set_open(true)
		_board.advance_time(1.0)
	elif _frame == 24:
		_save("res://out/rewards-scoreboard.png")
		return true
	return false

func _save(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	print("RENDER ", path, " err=", err, " size=", img.get_size())
