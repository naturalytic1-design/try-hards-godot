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
## no placeholders. HUD-editor movable/resizable via the MINIMAP
## layout key (FeelHudLayout), like every other HUD element.
class_name Minimap
extends Control

const REVEAL_SECS := 2.5 # firing reveals you this long (CODM-style)
const PING_COLOR := Color(0.1, 0.9, 1.0, 1.0) # cyan, never yellow
const TALL_COVER_COLOR := Color(0.92, 0.60, 0.30, 0.85) # full cover
const LOW_COVER_COLOR := Color(0.92, 0.60, 0.30, 0.38) # crouch cover
const HIGH_GROUND_COLOR := Color(0.55, 0.85, 1.0, 0.9) # overhead outline
const PING_SECS := 5.0
const REDRAW_HZ := 15.0

enum Kind { SELF, TEAMMATE, ENEMY }

var _actors: Dictionary = {} # id -> {node, kind, reveal_until, alive_fn}
var _pings: Array = [] # {pos: Vector3, until: float, label: String}
var _redraw_acc := 0.0
var _time := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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

## Firing reveals you: enemy blip shows (and refreshes) for secs.
func reveal(id: String, secs: float = REVEAL_SECS) -> void:
	if _actors.has(id):
		_actors[id]["reveal_until"] = _time + secs
		queue_redraw()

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
		return is_revealed(id)
	return true

func add_ping(world_pos: Vector3, label: String = "") -> void:
	_pings.append({"pos": world_pos, "until": _time + PING_SECS, "label": label})
	while _pings.size() > 4:
		_pings.pop_front()
	queue_redraw()

func ping_count() -> int:
	return _pings.size()

## World (x,z) -> minimap px. North (-z) is up, east (+x) right.
func world_to_map(world_pos: Vector3) -> Vector2:
	var u := clampf((world_pos.x + ArenaNeon.BOUNDS_HALF_X) / (2.0 * ArenaNeon.BOUNDS_HALF_X), 0.0, 1.0)
	var v := clampf((world_pos.z + ArenaNeon.BOUNDS_HALF_Z) / (2.0 * ArenaNeon.BOUNDS_HALF_Z), 0.0, 1.0)
	return Vector2(u * size.x, v * size.y)

func _process(delta: float) -> void:
	_time += delta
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

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.02, 0.05, 0.09, 0.72))
	# Base identity tints (match the yard ground paint).
	var base_w := 6.4 / (2.0 * ArenaNeon.BOUNDS_HALF_X) * size.x
	draw_rect(Rect2(0, 0, base_w, size.y), Color(0.80, 0.32, 0.20, 0.20))
	draw_rect(Rect2(size.x - base_w, 0, base_w, size.y), Color(0.20, 0.42, 0.85, 0.20))
	# Cover footprints by height (BO6 pass): tall = solid, low =
	# dim (crouch cover), overhead = outlined high ground. The old
	# single orange made a 1.0 m barrier read like a container.
	for b in ArenaNeon.LAYOUT:
		var c: Vector3 = b["pos"]
		var s: Vector3 = b["size"]
		var centre := world_to_map(Vector3(c.x, 0.0, c.z))
		var w := s.x / (2.0 * ArenaNeon.BOUNDS_HALF_X) * size.x
		var h := s.z / (2.0 * ArenaNeon.BOUNDS_HALF_Z) * size.y
		var rot := deg_to_rad(float(b.get("rot", 0.0)))
		var top := c.y + s.y * 0.5
		var overhead := String(b.get("kind", "solid")) != "solid"
		var col := HIGH_GROUND_COLOR if overhead else \
			(TALL_COVER_COLOR if top >= 1.7 else LOW_COVER_COLOR)
		var pts := PackedVector2Array()
		for corner in [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)]:
			# Map y is +z (south), so a Godot +Y rotation reads
			# mirrored on the map: rotate by -rot.
			pts.append(centre + (corner / 2.0).rotated(-rot))
		if overhead:
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), col, 2.0)
		else:
			draw_colored_polygon(pts, col)
	draw_rect(rect, Color(0.4, 0.85, 1.0, 0.9), false, 2.0)
	# North marker.
	draw_string(get_theme_default_font(), Vector2(size.x / 2.0 - 5.0, 16.0), "N",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.7, 0.95, 1.0, 0.95))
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
				dir = Vector2(-sin(_self_yaw), -cos(_self_yaw))
				var side := Vector2(-dir.y, dir.x)
				var pts := PackedVector2Array([
					at + dir * _blip() * 1.8, at - dir * _blip() * 1.1 + side * _blip(),
					at - dir * _blip() * 1.1 - side * _blip()])
				draw_colored_polygon(pts, Color.WHITE)
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]),
					Color(0, 0, 0, 0.8), 1.5)
			Kind.TEAMMATE:
				draw_circle(at, _blip(), Color(0.3, 0.65, 1.0, 1.0))
				draw_arc(at, _blip(), 0, TAU, 20, Color.WHITE, 1.5)
			Kind.ENEMY:
				var left := clampf((float(a["reveal_until"]) - _time) / REVEAL_SECS, 0.0, 1.0)
				draw_circle(at, _blip() * 1.1, Color(1.0, 0.2, 0.15, 0.35 + 0.65 * left))
				draw_arc(at, _blip() * 1.1, 0, TAU, 20, Color(1, 1, 1, left), 1.5)
