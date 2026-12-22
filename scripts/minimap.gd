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
const PING_COLOR := Color(1.0, 0.48, 0.08, 1.0) # twin orange diamond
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
	custom_minimum_size = Vector2(274, 274)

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
	# Twin circular minimap (reference): dark translucent disc,
	# grey-blue building footprints, thin white rim, white player
	# arrow, orange enemy dot, white teammate chevrons.
	var centre := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 2.0
	var disc := PackedVector2Array()
	for i in 64:
		var a := TAU * float(i) / 64.0
		disc.append(centre + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(disc, Color(0.03, 0.04, 0.05, 0.78))
	# Faint survey grid, chord-clipped to the disc.
	var grid_col := Color(1, 1, 1, 0.05)
	for i in range(1, 6):
		var gx := size.x * float(i) / 6.0
		var dx := gx - centre.x
		if absf(dx) < radius:
			var dy := sqrt(radius * radius - dx * dx)
			draw_line(Vector2(gx, centre.y - dy), Vector2(gx, centre.y + dy), grid_col, 1.0)
	for i in range(1, 4):
		var gy := size.y * float(i) / 4.0
		var dy := gy - centre.y
		if absf(dy) < radius:
			var dx := sqrt(radius * radius - dy * dy)
			draw_line(Vector2(centre.x - dx, gy), Vector2(centre.x + dx, gy), grid_col, 1.0)
	# Cover footprints as pale building shapes, clipped to the disc.
	for b in _layout:
		if not bool(b.get("minimap", true)):
			continue
		var c: Vector3 = b["pos"]
		var s: Vector3 = b["size"]
		var at := world_to_map(Vector3(c.x, 0.0, c.z))
		var w := s.x / (2.0 * _bounds.x) * size.x
		var h := s.z / (2.0 * _bounds.y) * size.y
		var rot := deg_to_rad(float(b.get("rot", 0.0)))
		var top := c.y + s.y * 0.5
		var overhead := String(b.get("kind", "solid")) != "solid"
		var col := Color(0.50, 0.58, 0.66, 0.45) if overhead else \
			(Color(0.46, 0.55, 0.64, 0.62) if top >= 1.7 else Color(0.38, 0.47, 0.56, 0.38))
		var pts := PackedVector2Array()
		for corner in [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)]:
			pts.append(at + (corner / 2.0).rotated(-rot + map_rotation()))
		for clipped in Geometry2D.intersect_polygons(pts, disc):
			if overhead:
				var loop := (clipped as PackedVector2Array).duplicate()
				if loop.size() > 0:
					loop.append(loop[0])
					draw_polyline(loop, col, 1.5, true)
			else:
				draw_colored_polygon(clipped, col)
				var loop := (clipped as PackedVector2Array).duplicate()
				if loop.size() > 0:
					loop.append(loop[0])
					draw_polyline(loop, Color(1, 1, 1, 0.28), 1.0, true)
	# UAV sweep wedge under the blips, inside the disc.
	if _uav_active and not _uav_advanced:
		var wedge := PackedVector2Array([centre])
		for i in 13:
			var ang := _sweep_angle + map_rotation() - 0.55 + 0.55 * float(i) / 12.0
			wedge.append(centre + Vector2(sin(ang), -cos(ang)) * radius)
		draw_colored_polygon(wedge, Color(1.0, 0.48, 0.08, 0.12))
		draw_line(centre, centre + Vector2(sin(_sweep_angle + map_rotation()), -cos(_sweep_angle + map_rotation())) * radius,
			Color(1.0, 0.48, 0.08, 0.8), 2.0)
	# Rim: thin white ring + faint outer arc (reference double rim).
	draw_arc(centre, radius, 0, TAU, 72, Color(1, 1, 1, 0.75), 2.0, true)
	draw_arc(centre, radius + 5.0, -2.4, -0.4, 40, Color(1, 1, 1, 0.35), 1.5, true)
	if _uav_active:
		var uav_text := "ADV UAV" if _uav_advanced else "UAV"
		draw_string(TryHardsUiKit.DISPLAY_FONT_BOLD,
			centre + Vector2(-radius * 0.62, -radius * 0.72),
			uav_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1.0, 0.48, 0.08, 1.0))
	# Pings: orange diamond marker (compass twin language).
	for p in _pings:
		var at := _clamp_to_disc(world_to_map(p["pos"]), centre, radius)
		var pulse := 1.0 + 0.3 * sin(_time * 6.0)
		var r := maxf(7.0, size.x * 0.03) * pulse
		draw_colored_polygon(PackedVector2Array([
			at + Vector2(0, -r), at + Vector2(r * 0.72, 0),
			at + Vector2(0, r), at + Vector2(-r * 0.72, 0)]),
			Color(1.0, 0.48, 0.08, 1.0))
	# Actors.
	for id in _actors:
		if not actor_visible(String(id)):
			continue
		var a: Dictionary = _actors[id]
		var node: Node3D = a["node"]
		var at := _clamp_to_disc(world_to_map(node.global_position), centre, radius)
		match int(a["kind"]):
			Kind.SELF:
				var dir := Vector2(-sin(_self_yaw), -cos(_self_yaw)).rotated(map_rotation())
				var side := Vector2(-dir.y, dir.x)
				var bl := _blip()
				var pts := PackedVector2Array([
					at + dir * bl * 3.4, at - dir * bl * 1.9 + side * bl * 1.7,
					at - dir * bl * 1.1, at - dir * bl * 1.9 - side * bl * 1.7])
				draw_colored_polygon(pts, Color.WHITE)
				var loop := pts.duplicate()
				loop.append(pts[0])
				draw_polyline(loop, Color(0, 0, 0, 0.55), 1.5, true)
			Kind.TEAMMATE:
				var tr := _blip() * 1.5
				for k in 2:
					var y := -tr * 0.7 + float(k) * tr * 0.85
					draw_polyline(PackedVector2Array([
						at + Vector2(-tr, y + tr * 0.7), at + Vector2(0, y),
						at + Vector2(tr, y + tr * 0.7)]),
						Color(1, 1, 1, 0.95), maxf(2.0, tr * 0.32), true)
			Kind.ENEMY:
				var left := clampf((float(a["reveal_until"]) - _time) / REVEAL_SECS, 0.0, 1.0)
				if _uav_active and _uav_advanced:
					left = 1.0
				var er := _blip() * 1.15
				draw_arc(at, er * 1.9, 0, TAU, 28,
					Color(1.0, 0.42, 0.05, 0.75 * left + 0.2), 2.0, true)
				draw_circle(at, er, Color(1.0, 0.42, 0.05, 0.55 + 0.45 * left))
				if _uav_active and _uav_advanced:
					var yaw := (node as Node3D).global_rotation.y
					var dir := Vector2(-sin(yaw), -cos(yaw)).rotated(map_rotation())
					draw_line(at, at + dir * _blip() * 2.4, Color(1.0, 0.42, 0.05, 1.0), 2.5)

func _clamp_to_disc(pt: Vector2, centre: Vector2, radius: float) -> Vector2:
	var rel := pt - centre
	if rel.length() > radius - 10.0:
		rel = rel.normalized() * (radius - 10.0)
	return centre + rel
