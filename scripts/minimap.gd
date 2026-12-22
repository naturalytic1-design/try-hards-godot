## Minimap — radar/minimap + ping markers (Patrick 2026-12-17, #2).
##
## North-up top-down of the container yard (56 x 36 m): cover
## footprints from ArenaNeon.LAYOUT, self as a facing arrow, teammates always
## shown (blue), enemies ONLY while revealed (red) — firing reveals
## you for REVEAL_SECS (main connects every bot/remote combat's
## `fired` to reveal()). Ping markers are cyan diamonds that pulse
## and expire (no yellow, Patrick 2026-12-21). BO6 pass: cover
## reads by height — tall/full cover solid, low crouch cover dim,
## overhead high ground outlined — over rust-west / blue-east base
## tints matching the yard paint. Pure Control drawing, 15 Hz;
## no textures,
## no placeholders. HUD-editor movable/resizable via the MINIMAP
## layout key (FeelHudLayout), like every other HUD element.
##
## UAV streak (Wave 3): set_uav(true) runs a rotating sweep — an
## enemy blip lights as the sweep passes its bearing from map centre
## and fades over UAV_BLIP_SECS (classic COD recon). Advanced UAV
## shows every enemy continuously with a facing tick. RewardLayer
## owns the timer; this node only renders the state it is given.
class_name Minimap
extends Control

const REVEAL_SECS := 2.5 # firing reveals you this long (CODM-style)
const PING_COLOR := Color(0.1, 0.9, 1.0, 1.0) # cyan, never yellow
const TALL_COVER_COLOR := Color(0.92, 0.60, 0.30, 0.85) # full cover
const LOW_COVER_COLOR := Color(0.10, 0.62, 0.80, 0.42) # crouch cover, cyan family
const HIGH_GROUND_COLOR := Color(0.55, 0.85, 1.0, 0.9) # overhead outline
const PING_SECS := 5.0
const REDRAW_HZ := 15.0
const UAV_SWEEP_SECS := 4.0 # one full sweep revolution
const UAV_BLIP_SECS := 2.2 # blip fade after the sweep passes

enum Kind { SELF, TEAMMATE, ENEMY }

## Per-map data (BO6 wave 3 second map): bounds + cover layout,
## injected via set_map(); defaults are the Container Yard.
var _bounds := Vector2(ArenaNeon.BOUNDS_HALF_X, ArenaNeon.BOUNDS_HALF_Z)
var _layout: Array = ArenaNeon.LAYOUT

func set_map(def: Dictionary) -> void:
	_bounds = def.get("bounds", _bounds)
	_layout = def.get("layout", _layout)
	queue_redraw()

var _actors: Dictionary = {} # id -> {node, kind, reveal_until, alive_fn}
var _pings: Array = [] # {pos: Vector3, until: float, label: String}
var _redraw_acc := 0.0
var _time := 0.0
var _uav_active := false
var _uav_advanced := false
var _sweep_angle := 0.0 # radians, 0 = north, clockwise

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true # UAV sweep wedge must not spill past the map
	custom_minimum_size = Vector2(340, 219)

## Register/update an actor. node is any Node3D (player/bot/remote);
## yaw comes from node rotation (view rig for self via set_self_yaw).
func set_actor(id: String, node: Node3D, kind: int) -> void:
	var a: Dictionary = _actors.get(id, {})
	a["node"] = node
	a["kind"] = kind
	if not a.has("reveal_until"):
		a["reveal_until"] = -1.0
	_actors[id] = a

func remove_actor(id: String) -> void:
	_actors.erase(id)

func clear_actors() -> void:
	_actors.clear()

var _self_yaw := 0.0
func set_self_yaw(yaw: float) -> void:
	_self_yaw = yaw

## Rotate-with-player (BO6 wave 3, CODM parity): false = north-up
## (the shipped behaviour, byte-identical drawing); true = the map
## rotates so the player's facing is always up. Settings-owned;
## TouchUI applies it from TryHardsSettings.minimap_rotate.
var rotate_with_player := false:
	set(value):
		rotate_with_player = value
		queue_redraw()

## Screen-space rotation applied to map points in rotate mode.
## Facing dir north-up is (-sin yaw, -cos yaw); rotating points by
## +yaw brings that dir to straight up (verified in tests).
func map_rotation() -> float:
	return _self_yaw if rotate_with_player else 0.0

func _rotated(pt: Vector2) -> Vector2:
	var a := map_rotation()
	if a == 0.0:
		return pt
	return size / 2.0 + (pt - size / 2.0).rotated(a)

## Firing reveals you: enemy blip shows (and refreshes) for secs.
func reveal(id: String, secs: float = REVEAL_SECS) -> void:
	if _actors.has(id):
		_actors[id]["reveal_until"] = _time + secs
		queue_redraw()

## UAV streak state from RewardLayer (timer lives there).
func set_uav(active: bool, advanced: bool = false) -> void:
	_uav_active = active
	_uav_advanced = active and advanced
	queue_redraw()

func uav_active() -> bool:
	return _uav_active

func uav_advanced() -> bool:
	return _uav_active and _uav_advanced

func sweep_angle() -> float:
	return _sweep_angle

func is_revealed(id: String) -> bool:
	if not _actors.has(id):
		return false
	return _time < float(_actors[id].get("reveal_until", -1.0))

## Would this actor draw right now? Self/teammate always, enemy only
## while revealed. Dead actors (health<=0 via node.health if present)
## never draw.
func actor_visible(id: String) -> bool:
	if not _actors.has(id):
		return false
	var a: Dictionary = _actors[id]
	var node: Node = a.get("node")
	if node == null or not is_instance_valid(node):
		return false
	if "health" in node and float(node.health) <= 0.0:
		return false
	if int(a.get("kind", Kind.ENEMY)) == Kind.ENEMY:
		if _uav_active and _uav_advanced:
			return true
		return is_revealed(id)
	return true

func add_ping(world_pos: Vector3, label: String = "") -> void:
	_pings.append({"pos": world_pos, "until": _time + PING_SECS, "label": label})
	while _pings.size() > 4:
		_pings.pop_front()
	queue_redraw()

func ping_count() -> int:
	return _pings.size()

## World (x,z) -> minimap px, north-up (no rotation), per-map
## bounds (map2). North (-z) is up, east (+x) right. UAV bearing
## math uses this form: the sweep is north-referenced regardless
## of display rotation (camo-settings minimap rotation).
func world_to_map_north(world_pos: Vector3) -> Vector2:
	var u := clampf((world_pos.x + _bounds.x) / (2.0 * _bounds.x), 0.0, 1.0)
	var v := clampf((world_pos.z + _bounds.y) / (2.0 * _bounds.y), 0.0, 1.0)
	return Vector2(u * size.x, v * size.y)

## World (x,z) -> minimap px as drawn (rotation applied).
func world_to_map(world_pos: Vector3) -> Vector2:
	return _rotated(world_to_map_north(world_pos))

func _process(delta: float) -> void:
	_time += delta
	if _uav_active and not _uav_advanced:
		var prev := _sweep_angle
		_sweep_angle = fmod(_sweep_angle + TAU * delta / UAV_SWEEP_SECS, TAU)
		# Light every enemy whose bearing the sweep just crossed.
		for id in _actors:
			var a: Dictionary = _actors[id]
			if int(a.get("kind", Kind.ENEMY)) != Kind.ENEMY:
				continue
			var node: Node = a.get("node")
			if node == null or not is_instance_valid(node):
				continue
			var at := world_to_map_north((node as Node3D).global_position)
			var rel := at - size / 2.0
			if rel.length() < 4.0:
				continue
			# bearing: 0 = north (up), clockwise to match sweep
			var bearing := fmod(atan2(rel.x, -rel.y) + TAU, TAU)
			var crossed := (prev < bearing and bearing <= _sweep_angle) \
				or (_sweep_angle < prev and (bearing > prev or bearing <= _sweep_angle))
			if crossed:
				a["reveal_until"] = _time + UAV_BLIP_SECS
				_actors[id] = a
	_redraw_acc += delta
	# Expire pings in place (B2: was a fresh Array allocation
	# every _process frame, pings or not).
	for i in range(_pings.size() - 1, -1, -1):
		if _time >= float(_pings[i]["until"]):
			_pings.remove_at(i)
	if _redraw_acc >= 1.0 / REDRAW_HZ:
		_redraw_acc = 0.0
		queue_redraw()

func _blip() -> float:
	return maxf(5.0, size.x * 0.02)

## Axis-aligned map rect as a (possibly rotated) polygon.
func _draw_map_rect(rect: Rect2, col: Color) -> void:
	if map_rotation() == 0.0:
		draw_rect(rect, col)
		return
	var pts := PackedVector2Array()
	for corner in [rect.position, rect.position + Vector2(rect.size.x, 0),
			rect.position + rect.size, rect.position + Vector2(0, rect.size.y)]:
		pts.append(_rotated(corner))
	draw_colored_polygon(pts, col)

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	# Cut-corner plate (flagship frame): bottom-right corner sliced.
	var cut := minf(26.0, size.y * 0.16)
	var plate := PackedVector2Array([
		Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y - cut),
		Vector2(size.x - cut, size.y), Vector2(0, size.y)])
	draw_colored_polygon(plate, Color(0.012, 0.03, 0.05, 0.82))
	# Faint survey grid under the cover blocks.
	var grid_col := Color(0.35, 0.75, 0.95, 0.10)
	for i in range(1, 6):
		var gx := size.x * float(i) / 6.0
		draw_line(Vector2(gx, 4), Vector2(gx, size.y - 4), grid_col, 1.0)
	for i in range(1, 4):
		var gy := size.y * float(i) / 4.0
		draw_line(Vector2(4, gy), Vector2(size.x - 4, gy), grid_col, 1.0)
	# Base identity tints (match the yard ground paint).
	var base_w := 6.4 / (2.0 * _bounds.x) * size.x
	_draw_map_rect(Rect2(0, 0, base_w, size.y), Color(0.80, 0.32, 0.20, 0.20))
	_draw_map_rect(Rect2(size.x - base_w, 0, base_w, size.y), Color(0.20, 0.42, 0.85, 0.20))
	# Cover footprints by height (BO6 pass): tall = solid, low =
	# dim (crouch cover), overhead = outlined high ground. The old
	# single orange made a 1.0 m barrier read like a container.
	for b in _layout:
		if not bool(b.get("minimap", true)):
			continue # roof furniture / crane beams: clutter, not cover
		var c: Vector3 = b["pos"]
		var s: Vector3 = b["size"]
		var centre := world_to_map(Vector3(c.x, 0.0, c.z))
		var w := s.x / (2.0 * _bounds.x) * size.x
		var h := s.z / (2.0 * _bounds.y) * size.y
		var rot := deg_to_rad(float(b.get("rot", 0.0)))
		var top := c.y + s.y * 0.5
		var overhead := String(b.get("kind", "solid")) != "solid"
		var col := HIGH_GROUND_COLOR if overhead else \
			(TALL_COVER_COLOR if top >= 1.7 else LOW_COVER_COLOR)
		var pts := PackedVector2Array()
		for corner in [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)]:
			# Map y is +z (south), so a Godot +Y rotation reads
			# mirrored on the map: rotate by -rot. Display rotation
			# (rotate-with-player) turns the whole footprint.
			pts.append(centre + (corner / 2.0).rotated(-rot + map_rotation()))
		if overhead:
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), col, 2.0)
		else:
			draw_colored_polygon(pts, col)
	# UAV sweep wedge under the blips.
	if _uav_active and not _uav_advanced:
		var centre := size / 2.0
		var radius := size.length() / 2.0
		var wedge := PackedVector2Array([centre])
		for i in 13:
			var ang := _sweep_angle + map_rotation() - 0.55 + 0.55 * float(i) / 12.0
			wedge.append(centre + Vector2(sin(ang), -cos(ang)) * radius)
		draw_colored_polygon(wedge, Color(0.0, 0.90, 1.0, 0.10))
		draw_line(centre, centre + Vector2(sin(_sweep_angle + map_rotation()), -cos(_sweep_angle + map_rotation())) * radius,
			Color(0.0, 0.90, 1.0, 0.75), 2.0)
	# Frame: hairline loop + bright corner brackets + bottom ruler ticks.
	var frame_col := Color(0.0, 0.90, 1.0, 1.0) if _uav_active else Color(0.35, 0.80, 1.0, 0.85)
	var loop := plate.duplicate()
	loop.append(plate[0])
	draw_polyline(loop, Color(frame_col, 0.45), 1.5, true)
	var bl := 30.0
	draw_polyline(PackedVector2Array([Vector2(1, bl), Vector2(1, 1), Vector2(bl, 1)]), frame_col, 3.5, true)
	draw_polyline(PackedVector2Array([Vector2(size.x - bl, 1), Vector2(size.x - 1, 1),
		Vector2(size.x - 1, bl)]), frame_col, 3.5, true)
	draw_polyline(PackedVector2Array([Vector2(1, size.y - bl), Vector2(1, size.y - 1),
		Vector2(bl, size.y - 1)]), frame_col, 3.5, true)
	for i in range(1, 12):
		var tx := size.x * float(i) / 12.0
		var th := 9.0 if i % 3 == 0 else 5.0
		draw_line(Vector2(tx, size.y - 2), Vector2(tx, size.y - 2 - th),
			Color(0.45, 0.85, 1.0, 0.55), 1.5)
	if _uav_active:
		var uav_text := "ADV UAV" if _uav_advanced else "UAV"
		draw_rect(Rect2(6, 6, 12 + uav_text.length() * 11, 24), Color(0.0, 0.10, 0.14, 0.85))
		draw_rect(Rect2(6, 6, 4, 24), Color(1.0, 0.36, 0.04, 1.0))
		draw_string(TryHardsUiKit.DISPLAY_FONT_BOLD, Vector2(16.0, 24.0),
			uav_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.0, 0.90, 1.0, 1.0))
	# North marker (rides the map rotation in rotate mode).
	var north_at := _rotated(Vector2(size.x / 2.0, 12.0))
	north_at.x = clampf(north_at.x, 8.0, size.x - 14.0)
	north_at.y = clampf(north_at.y, 14.0, size.y - 6.0)
	draw_colored_polygon(PackedVector2Array([
		north_at + Vector2(-11, -11), north_at + Vector2(11, -11),
		north_at + Vector2(11, 7), north_at + Vector2(4, 13),
		north_at + Vector2(-11, 13)]), Color(0.01, 0.03, 0.05, 0.88))
	draw_string(TryHardsUiKit.DISPLAY_FONT_BOLD, north_at + Vector2(-5.0, 6.0), "N",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1.0, 0.45, 0.10, 1.0))
	# Pings: pulsing cyan diamonds.
	for p in _pings:
		var at := world_to_map(p["pos"])
		var pulse := 1.0 + 0.35 * sin(_time * 6.0)
		var r := maxf(7.0, size.x * 0.026) * pulse
		var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0),
			at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r)])
		draw_polyline(pts, PING_COLOR, 3.0)
		draw_circle(at, 3.0, PING_COLOR)
	# Actors.
	for id in _actors:
		if not actor_visible(String(id)):
			continue
		var a: Dictionary = _actors[id]
		var node: Node3D = a["node"]
		var at := world_to_map(node.global_position)
		match int(a["kind"]):
			Kind.SELF:
				# Facing arrow: yaw 0 = facing -z (north/up).
				var dir := Vector2(sin(_self_yaw), -cos(_self_yaw))
				# Godot forward for yaw: (-sin(yaw), -cos(yaw)) in xz;
				# map x=east, y=south, so screen dir = (-sin, -cos)... 
				dir = Vector2(-sin(_self_yaw), -cos(_self_yaw)).rotated(map_rotation())
				var side := Vector2(-dir.y, dir.x)
				var pts := PackedVector2Array([
					at + dir * _blip() * 1.8, at - dir * _blip() * 1.1 + side * _blip(),
					at - dir * _blip() * 1.1 - side * _blip()])
				draw_arc(at, _blip() * 2.3, 0, TAU, 28, Color(0.0, 0.85, 1.0, 0.55), 1.5, true)
				draw_colored_polygon(pts, Color.WHITE)
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]),
					Color(0, 0, 0, 0.8), 1.5)
			Kind.TEAMMATE:
				# Chevron blip: teammates read as direction, not dots.
				var tr := _blip() * 1.35
				draw_colored_polygon(PackedVector2Array([
					at + Vector2(0, -tr), at + Vector2(tr * 0.85, tr * 0.8),
					at + Vector2(0, tr * 0.25), at + Vector2(-tr * 0.85, tr * 0.8)]),
					Color(0.15, 0.75, 1.0, 1.0))
			Kind.ENEMY:
				var left := clampf((float(a["reveal_until"]) - _time) / REVEAL_SECS, 0.0, 1.0)
				if _uav_active and _uav_advanced:
					left = 1.0
				# Diamond blip with a fading halo ring as the reveal dies.
				var er := _blip() * 1.3
				draw_arc(at, er * (1.7 - 0.7 * left), 0, TAU, 24,
					Color(1.0, 0.25, 0.15, 0.45 * left), 1.5, true)
				draw_colored_polygon(PackedVector2Array([
					at + Vector2(0, -er), at + Vector2(er, 0),
					at + Vector2(0, er), at + Vector2(-er, 0)]),
					Color(1.0, 0.22, 0.14, 0.45 + 0.55 * left))
				if _uav_active and _uav_advanced:
					# facing tick: advanced UAV shows where they look
					var yaw := (node as Node3D).global_rotation.y
					var dir := Vector2(-sin(yaw), -cos(yaw)).rotated(map_rotation())
					draw_line(at, at + dir * _blip() * 2.2, Color(1.0, 0.2, 0.15, 1.0), 2.5)
